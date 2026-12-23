import AVFoundation
import CoreImage
import OSLog
import Vision
import ImageIO
import UniformTypeIdentifiers
import PhotographyCore

/// One bounded basic worker and one bounded heavy worker; camera preview has its own native path.
final class FrameAnalyzer: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "ai.lenspilot.measurements", qos: .userInitiated)
    private let heavyQueue = DispatchQueue(label: "ai.lenspilot.vision", qos: .userInitiated)
    private let lock = NSLock()
    private var active = false, capturing = false, heavyBusy = false, deliveryPending = false
    private var generation = 0
    private var device: AVCaptureDevice?
    private var cache = VisionSnapshot()
    private var tracker = SubjectTrackingService()
    private var scene = SceneStabilizer()
    private var lastBasic: TimeInterval = 0, lastHeavy: TimeInterval = 0, lastClassification: TimeInterval = 0
    private var previousSubject: (UUID, Point, TimeInterval)?
    private var lastSubjectSpeed: Double?
    private let measurements = PixelMeasurements()
    private let heavyMeasurements = PixelMeasurements()
    private var referencePrint: FeaturePrintHandle?
    private var spatialPose: SpatialPose?
    private var spatialDepth: DepthMetrics?
    let motion = MotionService()
    var onFrame: (@Sendable (FrameAnalysis, Double, Int) -> Void)?
    private var dropped = 0
    private var latency = 0.0
    // Accessed exclusively on heavyQueue, independently of basic frame measurement.
    private var sequence = VNSequenceRequestHandler()
    private var objectTrackers: [(SubjectObservation, VNTrackObjectRequest)] = []
    private var trackingGeneration = -1
    private var thumbnailsEnabled = false
    private var captureArmed = false
    private var lastThumbnail: TimeInterval = 0

    func setActive(_ value: Bool) {
        lock.lock(); active = value; generation += 1; cache = VisionSnapshot(); lock.unlock()
        if value { motion.start() } else { motion.stop() }
    }
    func setCapturing(_ value: Bool) { lock.lock(); capturing = value; lock.unlock() }
    func setThumbnailsEnabled(_ value: Bool) { lock.lock(); thumbnailsEnabled = value; lock.unlock() }
    func setCaptureArmed(_ value: Bool) { lock.lock(); captureArmed = value; lock.unlock() }
    func setReference(_ value: FeaturePrintHandle?) { lock.lock(); referencePrint = value; generation += 1; cache.featureDistance = nil; lock.unlock() }
    func setSpatial(pose: SpatialPose?, depth: DepthMetrics?) { lock.lock(); spatialPose = pose; spatialDepth = depth; lock.unlock() }
    func setDevice(_ d: AVCaptureDevice) { lock.lock(); device = d; lock.unlock() }
    func reset() {
        lock.lock(); generation += 1; cache = VisionSnapshot(); lock.unlock()
        queue.async { [weak self] in self?.tracker.reset(); self?.scene = SceneStabilizer(); self?.previousSubject = nil; self?.lastSubjectSpeed = nil }
    }
    func select(_ point: Point) { queue.async { [weak self] in self?.tracker.select(at: point) } }
    func captureOutput(_ output: AVCaptureOutput, didDrop sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) { dropped += 1 }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        analyze(pixel)
    }
    /// Simulator-only caller supplies a labeled bundled fixture, never a production substitute for capture.
    func analyze(_ pixel: CVPixelBuffer) {
        autoreleasepool {
            let now = ProcessInfo.processInfo.systemUptime
            lock.lock()
            let running = active, isCapturing = capturing, gen = generation, busy = heavyBusy
            let snapshot = cache, camera = device, pending = deliveryPending, armed = captureArmed
            let reference = referencePrint, spatial = spatialPose, depth = spatialDepth
            lock.unlock()
            guard running, !isCapturing, !pending, onFrame != nil else { return }
            let thermal = ProcessInfo.processInfo.thermalState
            let constrained = ProcessInfo.processInfo.isLowPowerModeEnabled || thermal == .serious || thermal == .critical
            let interval = thermal == .critical ? 0.5 : constrained ? 0.2 : 0.1
            guard now - lastBasic >= interval else { return }; lastBasic = now
            let image = CIImage(cvPixelBuffer: pixel)
            if !busy, now - lastHeavy >= (constrained && !armed ? 1 : 0.3) {
                lastHeavy = now
                let classify = now - lastClassification >= (constrained ? 3 : 1.2)
                if classify { lastClassification = now }
                lock.lock(); heavyBusy = true; lock.unlock()
                heavyQueue.async { [weak self] in
                    guard let self else { return }
                    let start = ProcessInfo.processInfo.systemUptime
                    defer { self.lock.lock(); self.heavyBusy = false; self.lock.unlock() }
                    do {
                        // Bound live inference work. Normalized boxes still refer to the original aspect.
                        // Preview and full-resolution AVCapturePhoto output are unaffected.
                        let scale = min(1, 960 / max(image.extent.width, image.extent.height))
                        let analysisImage = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                        var result = try VisionAnalysis.analyze(analysisImage, classify: classify, hands: !constrained)
                        if classify {
                            result.structure = self.heavyMeasurements.measure(analysisImage, subject: result.subjects.max { $0.region.area < $1.region.area }?.region, includeGeometry: true)?.structure
                            result.structure?.reflectiveSurfaceConfidence = result.reflectiveSurfaceConfidence
                            result.featureDistance = try reference?.distance(to: image)
                        }
                        if self.trackingGeneration != gen {
                            self.trackingGeneration = gen; self.sequence = VNSequenceRequestHandler(); self.objectTrackers = []
                        }
                        if result.subjects.isEmpty, !self.objectTrackers.isEmpty {
                            let requests = self.objectTrackers.map { $0.1 }
                            try self.sequence.perform(requests, on: pixel, orientation: .up)
                            for (previous, request) in self.objectTrackers {
                                guard let observation = request.results?.first as? VNDetectedObjectObservation, observation.confidence > 0.65 else { continue }
                                // Tracking preserves a box, not stale pose or facial-readiness measurements.
                                result.subjects.append(SubjectObservation(id: previous.id, kind: previous.kind,
                                    region: VisionAnalysis.region(observation.boundingBox), confidence: Double(observation.confidence)))
                                request.inputObservation = observation
                            }
                        } else {
                            self.objectTrackers = Array(result.subjects.prefix(4)).map { subject in
                                let r = subject.region
                                let observation = VNDetectedObjectObservation(boundingBox: CGRect(x: r.x, y: 1 - r.y - r.height, width: r.width, height: r.height))
                                let request = VNTrackObjectRequest(detectedObjectObservation: observation); request.trackingLevel = .accurate
                                return (subject, request)
                            }
                        }
                        result.timestamp = now
                        self.lock.lock(); defer { self.lock.unlock() }
                        guard self.active, self.generation == gen else { return }
                        if !classify { result.scene = self.cache.scene; result.structure = self.cache.structure; result.featureDistance = self.cache.featureDistance }
                        self.cache = result
                        self.latency = ProcessInfo.processInfo.systemUptime - start
                    } catch {
                        // A failed inference never turns into synthetic results; cached observations expire.
                        Logger(subsystem: "ai.lenspilot", category: "Vision").debug("Frame inference unavailable")
                    }
                }
            }
            let fresh = now - snapshot.timestamp < AnalysisLimits.maxObservationAge
            let subjects = tracker.update(fresh ? snapshot.subjects : [])
            let primary: SubjectObservation?
            if let selected = tracker.selectedID { primary = subjects.first { $0.id == selected } }
            else { primary = subjects.max { $0.region.area < $1.region.area } }
            guard let measured = measurements.measure(image, subject: primary?.region) else { return }
            var stability = motion.snapshot()
            if let primary, let previousSubject, previousSubject.0 == primary.id, snapshot.timestamp > previousSubject.2 {
                lastSubjectSpeed = primary.region.center.distance(to: previousSubject.1) / (snapshot.timestamp - previousSubject.2)
            }
            stability?.subjectSpeed = lastSubjectSpeed
            if let primary { previousSubject = (primary.id, primary.region.center, snapshot.timestamp) }
            else { previousSubject = nil; lastSubjectSpeed = nil }
            let sceneResult = scene.update(snapshot.scene)
            var frame = FrameAnalysis(timestamp: now, scene: sceneResult, subjects: subjects, selectedID: tracker.selectedID,
                measurements: measured, stability: stability, horizon: fresh ? snapshot.horizon : nil,
                gesture: fresh && snapshot.gesture, focusAdjusting: camera?.isAdjustingFocus ?? true,
                width: CVPixelBufferGetWidth(pixel), height: CVPixelBufferGetHeight(pixel))
            frame.observationAge = max(0, now - snapshot.timestamp)
            frame.horizonConfidence = fresh ? snapshot.horizonConfidence : nil
            frame.structure = fresh ? snapshot.structure : nil; frame.featureDistance = snapshot.featureDistance
            frame.spatial = spatial; frame.depth = depth
            lock.lock(); let wantsThumbnail = thumbnailsEnabled; lock.unlock()
            if wantsThumbnail && now - lastThumbnail >= 0.6 {
                lastThumbnail = now
                let scale = 320 / max(image.extent.width, image.extent.height)
                let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                if let cg = measurements.context.createCGImage(small, from: small.extent) {
                    let data = NSMutableData()
                    if let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) {
                        CGImageDestinationAddImage(destination, cg, [kCGImageDestinationLossyCompressionQuality as String: 0.8] as CFDictionary)
                        if CGImageDestinationFinalize(destination) { frame.thumbnail = data as Data }
                    }
                }
            }
            lock.lock(); deliveryPending = true; let elapsed = latency; lock.unlock()
            let droppedCount = dropped
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.lock.lock(); let deliver = self.active && self.generation == gen; self.deliveryPending = false; self.lock.unlock()
                if deliver { self.onFrame?(frame, elapsed, droppedCount) }
            }
        }
    }
}
