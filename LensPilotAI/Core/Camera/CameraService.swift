import AVFoundation
import CoreMedia
import ImageIO
import OSLog
import PhotographyCore

/// All session/device mutations and capture state live on `queue`.
final class CameraService: NSObject, CameraServicing, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "ai.lenspilot.camera", qos: .userInitiated)
    private let output = AVCapturePhotoOutput()
    private let video = AVCaptureVideoDataOutput()
    private var input: AVCaptureDeviceInput?
    private var delegates: [Int64: PhotoDelegate] = [:]
    private var configured = false
    private var wantsRunning = false
    private var angle: CGFloat = 90
    private var observers: [NSObjectProtocol] = []
    private var lastAdaptive: TimeInterval = 0
    private var manual = false
    private var focusLocked = false
    private var lastFocus: CGPoint?
    private let log = Logger(subsystem: "ai.lenspilot", category: "Camera")
    let frames: FrameAnalyzer
    var onCapabilities: (@Sendable (CameraCapabilities) -> Void)?
    var onIssue: (@Sendable (String?) -> Void)?

    init(frames: FrameAnalyzer) {
        self.frames = frames
        super.init()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVCaptureSessionWasInterrupted, object: session, queue: nil) { [weak self] _ in
            self?.onIssue?("Camera interrupted. Capture is paused until the camera becomes available.")
            self?.frames.setActive(false)
        })
        observers.append(center.addObserver(forName: .AVCaptureSessionInterruptionEnded, object: session, queue: nil) { [weak self] _ in
            self?.queue.async { [weak self] in self?.recover() }
        })
        observers.append(center.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: nil) { [weak self] _ in
            self?.queue.async { [weak self] in self?.recover() }
        })
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }

    func start() async throws {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        var granted = status == .authorized
        if status == .notDetermined { granted = await AVCaptureDevice.requestAccess(for: .video) }
        guard granted else { throw CameraError.permission }
        try await perform {
            self.wantsRunning = true
            if !self.configured { try self.configure() }
            if !self.session.isRunning { self.session.startRunning() }
            self.frames.setActive(true)
            self.onIssue?(nil)
        }
    }
    func stop() async {
        _ = try? await perform {
            self.wantsRunning = false
            self.frames.setActive(false)
            if let device = self.input?.device, device.hasTorch, device.isTorchAvailable {
                do { try device.lockForConfiguration(); device.torchMode = .off; device.unlockForConfiguration() }
                catch { self.log.debug("Torch reset unavailable while stopping session") }
            }
            if self.session.isRunning { self.session.stopRunning() }
        }
    }
    private func recover() {
        guard wantsRunning else { return }
        if !session.isRunning { session.startRunning() }
        frames.setActive(session.isRunning)
        onIssue?(session.isRunning ? nil : "Camera recovery failed. Tap Retry.")
    }

    private var devices: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera,
            .builtInTelephotoCamera, .builtInTrueDepthCamera], mediaType: .video, position: .unspecified).devices
    }
    private func configure() throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { throw CameraError.unavailable }
        let newInput = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(newInput), session.canAddOutput(output), session.canAddOutput(video) else { throw CameraError.configuration }
        session.addInput(newInput); input = newInput
        session.addOutput(output)
        video.alwaysDiscardsLateVideoFrames = true
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        video.setSampleBufferDelegate(frames, queue: frames.queue)
        session.addOutput(video)
        configureOutput(device)
        configured = true
    }
    private func configureOutput(_ device: AVCaptureDevice) {
        output.maxPhotoQualityPrioritization = .quality
        output.isAppleProRAWEnabled = output.isAppleProRAWSupported
        output.isDepthDataDeliveryEnabled = output.isDepthDataDeliverySupported
        let dimensions = device.activeFormat.supportedMaxPhotoDimensions
        if let maxDimensions = dimensions.max(by: { Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height) }) {
            output.maxPhotoDimensions = maxDimensions
        }
        for control in session.controls { session.removeControl(control) }
        if session.supportsControls {
            let zoom = AVCaptureSystemZoomSlider(device: device)
            if session.canAddControl(zoom) { session.addControl(zoom) }
            let exposure = AVCaptureSystemExposureBiasSlider(device: device)
            if session.canAddControl(exposure) { session.addControl(exposure) }
        }
        updateConnections()
        frames.setDevice(device)
        publishCapabilities()
    }
    func switchLens(id: String) async throws {
        try await perform {
            guard self.delegates.isEmpty else { throw CameraError.busy }
            guard let device = self.devices.first(where: { $0.uniqueID == id }), let old = self.input else { throw CameraError.unavailable }
            let replacement = try AVCaptureDeviceInput(device: device)
            self.session.beginConfiguration()
            defer { self.session.commitConfiguration() }
            self.session.removeInput(old)
            guard self.session.canAddInput(replacement) else { self.session.addInput(old); throw CameraError.configuration }
            self.session.addInput(replacement); self.input = replacement
            self.manual = false; self.focusLocked = false; self.lastFocus = nil
            self.frames.reset()
            self.configureOutput(device)
        }
    }
    func orientation(angle: CGFloat) {
        queue.async { [weak self] in
            guard let self, self.angle != angle else { return }
            self.angle = angle; self.updateConnections(); self.frames.reset()
        }
    }
    private func updateConnections() {
        // Analysis pixels are physically rotated upright, never mirrored. Preview mirrors separately.
        if let c = video.connection(with: .video), c.isVideoRotationAngleSupported(angle) {
            c.videoRotationAngle = angle
            if c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = false }
        }
        if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(angle) {
            c.videoRotationAngle = angle
            if c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = false }
        }
    }
    func zoom(_ value: Double) {
        mutate { d in
            d.videoZoomFactor = CGFloat(bounded(value, Double(d.minAvailableVideoZoomFactor)...min(8, Double(d.maxAvailableVideoZoomFactor))))
        }
    }
    func focus(_ point: CGPoint, lock: Bool = false) {
        queue.async { [weak self] in
            guard let self, let d = self.input?.device else { return }
            do {
                try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
                self.focusLocked = lock
                let p = CGPoint(x: min(1, max(0, point.x)), y: min(1, max(0, point.y)))
                if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = p }
                if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = p }
                let f: AVCaptureDevice.FocusMode = lock ? .locked : .continuousAutoFocus
                let e: AVCaptureDevice.ExposureMode = lock ? .locked : .continuousAutoExposure
                if d.isFocusModeSupported(f) { d.focusMode = f }
                if d.isExposureModeSupported(e) { d.exposureMode = e }
            } catch { self.onIssue?(error.localizedDescription) }
        }
    }
    func exposureBias(_ value: Double) {
        queue.async { [weak self] in
            guard let self, let d = self.input?.device else { return }
            do {
                try d.lockForConfiguration(); defer { d.unlockForConfiguration() }; self.manual = true
                d.setExposureTargetBias(Float(bounded(value, Double(d.minExposureTargetBias)...Double(d.maxExposureTargetBias))), completionHandler: nil)
            } catch { self.onIssue?(error.localizedDescription) }
        }
    }
    func torch(_ enabled: Bool) { mutate { d in if d.hasTorch && d.isTorchAvailable { d.torchMode = enabled ? .on : .off } } }
    func manualExposure(iso: Double, seconds: Double) {
        queue.async { [weak self] in
            guard let self, let d = self.input?.device, d.isExposureModeSupported(.custom) else { return }
            do {
                try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
                self.manual = true
                let duration = bounded(seconds, CMTimeGetSeconds(d.activeFormat.minExposureDuration)...CMTimeGetSeconds(d.activeFormat.maxExposureDuration))
                d.setExposureModeCustom(duration: CMTime(seconds: duration, preferredTimescale: 1_000_000_000),
                    iso: Float(bounded(iso, Double(d.activeFormat.minISO)...Double(d.activeFormat.maxISO))), completionHandler: nil)
                self.publishCapabilities()
            } catch { self.onIssue?(error.localizedDescription) }
        }
    }
    func whiteBalance(temperature: Double, tint: Double) {
        mutate { d in
            guard d.isWhiteBalanceModeSupported(.locked) else { return }
            var gains = d.deviceWhiteBalanceGains(for: .init(temperature: Float(bounded(temperature, 3000...10000)), tint: Float(bounded(tint, -100...100))))
            gains.redGain = min(d.maxWhiteBalanceGain, max(1, gains.redGain))
            gains.greenGain = min(d.maxWhiteBalanceGain, max(1, gains.greenGain))
            gains.blueGain = min(d.maxWhiteBalanceGain, max(1, gains.blueGain))
            d.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
        }
    }
    func returnToAuto() {
        queue.async { [weak self] in
            guard let self, let d = self.input?.device else { return }
            do {
                try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
                self.manual = false; self.focusLocked = false
                if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
                d.setExposureTargetBias(0, completionHandler: nil)
                self.publishCapabilities()
            } catch { self.onIssue?(error.localizedDescription) }
        }
    }
    func adapt(frame: FrameAnalysis) {
        queue.async { [weak self] in
            guard let self, !self.manual, !self.focusLocked, self.delegates.isEmpty,
                  let d = self.input?.device, frame.timestamp - self.lastAdaptive > 1.5 else { return }
            self.lastAdaptive = frame.timestamp
            do {
                try d.lockForConfiguration(); defer { d.unlockForConfiguration() }
                let bias: Float = frame.measurements.lighting.highlights > 0.08 ? -0.6 : 0
                if abs(d.exposureTargetBias - bias) > 0.2 {
                    d.setExposureTargetBias(min(d.maxExposureTargetBias, max(d.minExposureTargetBias, bias)), completionHandler: nil)
                }
                if frame.scene.mode == .sports && d.isExposureModeSupported(.custom) {
                    let seconds = max(CMTimeGetSeconds(d.activeFormat.minExposureDuration), min(1/500, CMTimeGetSeconds(d.exposureDuration)))
                    let multiplier = CMTimeGetSeconds(d.exposureDuration) / max(0.000001, seconds)
                    d.setExposureModeCustom(duration: CMTime(seconds: seconds, preferredTimescale: 1_000_000_000),
                        iso: min(d.activeFormat.maxISO, max(d.activeFormat.minISO, d.iso * Float(multiplier))), completionHandler: nil)
                } else if d.isExposureModeSupported(.continuousAutoExposure) && d.exposureMode != .continuousAutoExposure {
                    d.exposureMode = .continuousAutoExposure
                }
                if let subject = frame.primary, subject.confidence > 0.7, d.isFocusPointOfInterestSupported {
                    // Frame is upright; convert to sensor coordinates for AVCaptureDevice points.
                    let p = self.sensorPoint(subject.region.center)
                    if self.lastFocus == nil || hypot(p.x - (self.lastFocus?.x ?? 0), p.y - (self.lastFocus?.y ?? 0)) > 0.08 {
                        d.focusPointOfInterest = p
                        if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                        self.lastFocus = p
                    }
                }
                self.publishCapabilities()
            } catch { self.log.error("Adaptive configuration failed") }
        }
    }
    private func sensorPoint(_ p: Point) -> CGPoint {
        switch Int(angle) {
        case 90: return CGPoint(x: p.y, y: 1 - p.x)
        case 180: return CGPoint(x: 1 - p.x, y: 1 - p.y)
        case 270: return CGPoint(x: 1 - p.y, y: p.x)
        default: return CGPoint(x: p.x, y: p.y)
        }
    }
    private func mutate(_ action: @escaping (AVCaptureDevice) throws -> Void) {
        queue.async { [weak self] in
            guard let self, let d = self.input?.device else { return }
            do { try d.lockForConfiguration(); defer { d.unlockForConfiguration() }; try action(d) }
            catch { self.onIssue?(error.localizedDescription) }
        }
    }
    private func publishCapabilities() {
        guard let d = input?.device else { return }
        var c = CameraCapabilities()
        c.lenses = devices.map { CameraLens(id: $0.uniqueID, name: $0.localizedName, front: $0.position == .front, fieldOfView: $0.activeFormat.videoFieldOfView) }
        c.activeID = d.uniqueID; c.front = d.position == .front
        c.formats = [.jpeg]
        if output.availablePhotoCodecTypes.contains(.hevc) { c.formats.append(.heif) }
        if output.availableRawPhotoPixelFormatTypes.contains(where: { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) { c.formats.append(.raw) }
        if output.isAppleProRAWSupported { c.formats.append(.proRAW) }
        c.dimensions = d.activeFormat.supportedMaxPhotoDimensions.map { "\($0.width) × \($0.height)" }
        c.maxZoom = min(8, Double(d.maxAvailableVideoZoomFactor))
        c.minISO = Double(d.activeFormat.minISO); c.maxISO = Double(d.activeFormat.maxISO)
        c.minShutter = CMTimeGetSeconds(d.activeFormat.minExposureDuration); c.maxShutter = CMTimeGetSeconds(d.activeFormat.maxExposureDuration)
        c.flash = d.hasFlash; c.torch = d.hasTorch; c.depth = output.isDepthDataDeliverySupported
        c.bracketing = output.maxBracketedCapturePhotoCount >= 3
        c.manualExposure = d.isExposureModeSupported(.custom); c.manualWhiteBalance = d.isWhiteBalanceModeSupported(.locked)
        c.iso = Double(d.iso); c.shutter = CMTimeGetSeconds(d.exposureDuration)
        onCapabilities?(c)
    }
    func capture(_ request: CaptureRequest) async throws -> PhotoPayload {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self else { continuation.resume(throwing: CameraError.unavailable); return }
                do {
                    guard self.wantsRunning, self.session.isRunning else { throw CameraError.inactive }
                    guard self.delegates.isEmpty else { throw CameraError.busy }
                    let settings = try self.photoSettings(request)
                    let delegate = PhotoDelegate { result in
                        self.queue.async {
                            self.delegates.removeValue(forKey: settings.uniqueID)
                            self.frames.setCapturing(false)
                            continuation.resume(with: result)
                        }
                    }
                    self.delegates[settings.uniqueID] = delegate
                    self.frames.setCapturing(true)
                    self.output.capturePhoto(with: settings, delegate: delegate)
                    self.queue.asyncAfter(deadline: .now() + 30) { [weak self, weak delegate] in
                        guard self?.delegates[settings.uniqueID] != nil else { return }
                        delegate?.abort(CameraError.capture("Photo capture timed out. Retry the photograph."))
                    }
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
    private func photoSettings(_ r: CaptureRequest) throws -> AVCapturePhotoSettings {
        guard let d = input?.device else { throw CameraError.unavailable }
        let codec: AVVideoCodecType = r.format == .heif && output.availablePhotoCodecTypes.contains(.hevc) ? .hevc : .jpeg
        let settings: AVCapturePhotoSettings
        if r.bracket && output.maxBracketedCapturePhotoCount >= 3 && !r.moving && r.format != .raw && r.format != .proRAW {
            let exposures = [-1.0, 0.0, 1.0].map { AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings(exposureTargetBias: Float($0)) }
            settings = AVCapturePhotoBracketSettings(rawPixelFormatType: 0, processedFormat: [AVVideoCodecKey: codec], bracketedSettings: exposures)
        } else if r.format == .raw || r.format == .proRAW {
            guard let pixel = output.availableRawPhotoPixelFormatTypes.first(where: {
                AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) == (r.format == .proRAW)
            }) else { throw CameraError.format }
            settings = AVCapturePhotoSettings(rawPixelFormatType: pixel, processedFormat: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        } else { settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: codec]) }
        let supported = d.activeFormat.supportedMaxPhotoDimensions.sorted { Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height) }
        // Prefer a moderate native output in dim/moving scenes; never invent a dimension.
        if let dimensions = (r.maximumResolution && !r.lowLight && !r.moving ? supported.last : supported.first) {
            settings.maxPhotoDimensions = dimensions
        }
        settings.photoQualityPrioritization = settings is AVCapturePhotoBracketSettings ? .balanced : .quality
        if !(settings is AVCapturePhotoBracketSettings), d.hasFlash, output.supportedFlashModes.contains(.on) {
            settings.flashMode = r.flash ? .on : .off
        }
        settings.isDepthDataDeliveryEnabled = r.depth && output.isDepthDataDeliveryEnabled && !(settings is AVCapturePhotoBracketSettings) && r.format != .raw && r.format != .proRAW
        if settings.isDepthDataDeliveryEnabled { settings.embedsDepthDataInPhoto = true }
        return settings
    }
    private func perform<T>(_ operation: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try operation() }) }
        }
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let lock = NSLock()
    private var processed: [Data] = []
    private var raw: Data?
    private var depth: AVDepthData?
    private var metadata: [String: Any] = [:]
    private var fileExtension = "jpg"
    private var issue: Error?
    private var completion: ((Result<PhotoPayload, Error>) -> Void)?
    init(completion: @escaping (Result<PhotoPayload, Error>) -> Void) { self.completion = completion }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        lock.lock(); defer { lock.unlock() }
        guard completion != nil else { return }
        if let error { issue = error; return }
        guard let data = photo.fileDataRepresentation() else { issue = CameraError.capture("No photograph data was returned."); return }
        if photo.isRawPhoto { raw = data }
        else {
            processed.append(data); depth = photo.depthData; metadata = photo.metadata
            fileExtension = "jpg"
            // Determine container from its signature instead of relying on optional EXIF dictionaries.
            if data.count > 12, String(data: data[4..<12], encoding: .ascii)?.contains("ftyp") == true { fileExtension = "heic" }
        }
    }
    func abort(_ error: Error) {
        lock.lock(); let callback = completion; completion = nil
        let recovered = processed.first.map { PhotoPayload(warning:"Capture ended early. The returned original was preserved; inspect it before saving.",processed:$0,processedExtension:fileExtension,raw:raw,depth:depth,metadata:metadata,brackets:processed) }
        lock.unlock()
        if let recovered { callback?(.success(recovered)) } else { callback?(.failure(error)) }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        lock.lock()
        guard let callback = completion else { lock.unlock(); return }; completion = nil
        let result: Result<PhotoPayload, Error>
        if processed.isEmpty { result = .failure(error ?? issue ?? CameraError.capture("No processed photograph was returned.")) }
        else { result = .success(PhotoPayload(warning:(error ?? issue) != nil ? "Capture reported an error. The returned original was preserved for review." : nil,processed: processed[processed.count / 2], processedExtension: fileExtension,
            raw: raw, depth: depth, metadata: metadata, brackets: processed.count > 1 ? processed : [])) }
        lock.unlock(); callback(result)
    }
}
