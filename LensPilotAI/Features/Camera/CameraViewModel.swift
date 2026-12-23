import AVFoundation
import Observation
import SwiftData
import UIKit
import PhotographyCore

@MainActor @Observable final class CameraViewModel {
    let settings: AppSettings
    let frames = FrameAnalyzer()
    let processing = ImageProcessingPipeline()
    let files = CaptureFileStore()
    let voice = VoiceGuidanceService()
    let context: ModelContext
    private(set) var camera: CameraService
    let spatial: SpatialScanService
    var spatialMode = false
    private var pendingSpatialScan = false
    var captureTrigger: CaptureTrigger = .quality
    private var expressionConfirmation = ExpressionConfirmation()
    private var expressionsReady = false
    var capabilities = CameraCapabilities()
    var frame: FrameAnalysis?
    var quality: PhotoQualityScore?
    var guidance: GuidanceRecommendation?
    var issue: String?
    var cameraLaunchID = UUID()
    var active = false
    var visible = true
    var busy = false
    var starting = false
    var countdown: Int?
    var captureState: CaptureState = .idle
    var autoCaptureReason: String? = "Waiting for camera measurements"
    /// Armed capture always shows its actual gate instead of an unrelated aesthetic suggestion.
    var displayGuidance: GuidanceRecommendation? {
        guard settings.values.autoCapture else { return guidance }
        let ready = [.ready, .countdown].contains(captureState)
        let text: String
        if ready { text = "Ready to capture" }
        else {
            switch autoCaptureReason ?? "" {
            case "Vision observations are stale", "Waiting for a fresh camera frame": text = "Hold your frame while the camera updates"
            case "Insufficient visible detail to confirm focus": text = "Tap your subject to focus or find more light"
            case "Stability measurement unavailable": text = "Motion sensing is unavailable; restart the camera or use the shutter"
            case "Extreme exposure": text = "Find more even light"
            case "Wait until every visible face has a reliable readiness measurement": text = "Keep everyone's face clearly visible"
            default: text = autoCaptureReason ?? "Hold steady for the capture countdown"
            }
        }
        let reason = settings.values.capturePolicy.goal == .clearAndSteady
            ? "Clear & steady: focus, light and stability come first. Composition tips are optional."
            : "Quality score target: waiting for your selected score and reliable measurements."
        return GuidanceRecommendation(type: ready ? .ready : .steady, priority: 100, confidence: 1,
            instruction: text, reason: reason, metric: "Capture status", expires: (frame?.timestamp ?? 0) + 1)
    }
    var review: CaptureRecord?
    var records: [CaptureRecord] = []
    var sequenceResults: [CaptureRecord] = []
    var showBestShots = false
    var bestShotMode = false
    var flash = false
    var torch = false
    var zoom = 1.0
    var locked = false
    var latency = 0.0
    var droppedFrames = 0
    var analysisHz = 0.0
    var poseTemplate: PoseTemplate = .casual
    var poseEnabled = false
    var poseTip = ""
    var reference: ReferencePhotoTemplate?
    var referenceURL: URL?
    var referenceImage: UIImage?
    var referenceOpacity = 0.25
    var referenceMode: ReferenceMode = .combined
    var similarity: Double?
    var angleEngine = AngleFinderEngine()
    var scanning = false
    var returningToAngle = false
    var angleThumbnails: [UUID: UIImage] = [:]
    var solo = false
    var shootTheme: PhotoshootTheme = .travel
    var shootSteps: [PhotoshootStep] = []
    var shootIndex = 0
    var shootID: UUID?
    var preferences = PhotographyPreferenceEngine()
    var bracket = false
    var multiFrame = false
    var suggestedLens: CameraLens?
    var statusMessage: String?
    var manualTimerSeconds = 0
    private var decisions = PhotographyDecisionEngine()
    private var qualityFilter = TemporalQualityFilter()
    private var rawQuality: PhotoQualityScore?
    private var capture = AutoCaptureController()
    private var gesture = GestureGate()
    private var timer: Task<Void, Never>?
    private var captureTask: Task<Void, Never>?
    private var referenceTask: Task<Void, Never>?
    private var lastFrameTime: TimeInterval = 0
    private var generation = 0
    private var isSequenceCancelled = false
    private var lastSpokenCountdown: Int?
    private var observers: [NSObjectProtocol] = []
    private var gestureArmed = false
    private var autoWasEnabled = false
    private var manualCountdownTask: Task<Void, Never>?
    #if targetEnvironment(simulator)
    let simulated = true
    private var simulator: SimulatorFrameSource?
    #else
    let simulated = false
    #endif

    init(context: ModelContext, settings: AppSettings) {
        self.context = context; self.settings = settings
        spatial = SpatialScanService(frames: frames)
        camera = CameraService(frames: frames)
        spatial.onIssue = { [weak self] message in Task { @MainActor in self?.issue = message; await self?.stopSpatialScan() } }
        camera.onCapabilities = { [weak self] value in Task { @MainActor in
            guard let self else { return }
            self.capabilities = value
            if !value.formats.contains(self.settings.values.format) {
                self.settings.values.format = value.formats.contains(.heif) ? .heif : .jpeg
                self.statusMessage = "The previous format is unavailable on this lens. A supported processed format was selected."
            }
        } }
        camera.onIssue = { [weak self] message in Task { @MainActor in
            guard let self else { return }
            self.issue = message
            if message != nil { self.active = false; self.cancelAutomatic() }
            else if self.visible { self.active = true }
        } }
        frames.onFrame = { [weak self] frame, elapsed, dropped in Task { @MainActor in self?.receive(frame, latency: elapsed, dropped: dropped) } }
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.angleThumbnails.removeAll(); self?.statusMessage = "Memory is limited. Angle thumbnails were cleared." }
        })
        loadRecords(); loadPreferences(); restoreShoot()
    }
    deinit { timer?.cancel(); captureTask?.cancel(); referenceTask?.cancel(); manualCountdownTask?.cancel(); observers.forEach { NotificationCenter.default.removeObserver($0) } }

    func start() async {
        while starting {
            try? await Task.sleep(for:.milliseconds(20))
            if !visible || Task.isCancelled { return }
        }
        guard visible, !active, !starting, !spatialMode, settings.values.onboarded else { return }
        starting = true; issue = nil; frame = nil; quality = nil
        let gen = generation
        defer { starting = false }
        do {
            #if targetEnvironment(simulator)
            if simulator == nil { simulator = SimulatorFrameSource(frames: frames) }
            simulator?.start()
            #else
            try await camera.start()
            #endif
            guard gen == generation, visible else { await camera.stop(); return }
            active = true
            runTimer()
            await recoverOrphans()
            await cleanupHistory()
        } catch { issue = error.localizedDescription; active = false }
    }
    func suspend() async {
        generation += 1; active = false; visible = false; torch = false
        if spatialMode { spatial.stop(); spatialMode = false }
        cancelAutomatic(); captureTask?.cancel(); isSequenceCancelled = true
        timer?.cancel(); timer = nil; voice.stop()
        #if targetEnvironment(simulator)
        simulator?.stop()
        #endif
        await camera.stop()
        guidance = nil; decisions.reset(); frames.reset()
    }
    func resume() async {
        visible = true
        if pendingSpatialScan { pendingSpatialScan = false; await startSpatialScan() }
        else { await start() }
    }
    func pauseForSheet() {
        visible = false; cancelAutomatic(); voice.stop(); scanning = false
        frames.setThumbnailsEnabled(false)
        Task { await suspend() }
    }
    private func runTimer() {
        timer?.cancel()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { break }
                self?.tick()
            }
        }
    }
    private func receive(_ input: FrameAnalysis, latency: Double, dropped: Int) {
        guard active, visible, !busy, manualCountdownTask == nil else { return }
        var f = input
        spatial.subject(f.primary?.region)
        if settings.values.mode != .automatic { f.scene.mode = settings.values.mode }
        if lastFrameTime > 0, f.timestamp > lastFrameTime { analysisHz = 0.8 * analysisHz + 0.2 / (f.timestamp - lastFrameTime) }
        lastFrameTime = f.timestamp
        frame = f; self.latency = latency; droppedFrames = dropped
        let framingReference = [.combined,.composition,.framing].contains(referenceMode) ? reference : nil
        let target = framingReference.flatMap { ReferencePhotographyEngine.compatibleAspect($0,frame:f) ? $0.subject?.center : nil }
        var raw = PhotoQualityEngine.evaluate(f, style: settings.values.composition,compositionTarget:target)
        if let framingReference, !ReferencePhotographyEngine.compatibleAspect(framingReference,frame:f) { raw.blockers.append("Reference aspect ratio differs; use matching framing or manual capture") }
        rawQuality = raw; quality = qualityFilter.update(raw, at: f.timestamp)
        suggestedLens = LensAdvisor.recommend(frame: f, capabilities: capabilities)
        if settings.values.assistance {
            let correction = poseEnabled ? PoseDirectorService.correction(subject: f.primary, template: poseTemplate) : nil
            guidance = decisions.decide(f, style: settings.values.composition, mirrored: capabilities.front, pose: correction, reference:framingReference)
            if !settings.values.autoCapture, let guidance { voice.guidance(guidance, settings: settings.values) }
            if !simulated && !spatialMode { camera.adapt(frame: f) }
        } else { guidance = nil; if !settings.values.autoCapture { voice.stop() } }
        if let reference { similarity = ReferencePhotographyEngine.similarity(reference, frame: f, mode: referenceMode) }
        if f.observationAge > 0.5 { expressionConfirmation = ExpressionConfirmation(); expressionsReady = captureTrigger == .quality }
        else { expressionsReady = captureTrigger == .quality || expressionConfirmation.update(subjects:f.subjects,trigger:captureTrigger,now:f.timestamp) }
        if scanning, let data = f.thumbnail, let quality, let candidate = angleEngine.observe(frame: f, quality: quality) {
            if let image = UIImage(data:data) { angleThumbnails[candidate.id] = image }
            if angleEngine.candidates.count == 24 { angleThumbnails = angleThumbnails.filter { id, _ in angleEngine.candidates.contains { $0.id == id } } }
            statusMessage = "Sampled \(angleEngine.candidates.count) observed views · best \(Int(angleEngine.best?.quality ?? candidate.quality))"
        }
        if solo, !gestureArmed, gesture.update(visible: f.gesture && f.observationAge <= 0.5, at: f.timestamp) {
            gestureArmed = true
            setAutomatic(true)
            statusMessage = "Open palm confirmed. Hold your pose for the readiness countdown."
        }
    }
    private func tick() {
        guard active, visible, !busy, manualCountdownTask == nil else { return }
        if ProcessInfo.processInfo.thermalState == .critical && settings.values.autoCapture {
            cancelAutomatic(); statusMessage = "iPhone temperature is high. Automatic capture paused; let the device cool."; return
        }
        capture.policy = settings.values.capturePolicy
        if autoWasEnabled != settings.values.autoCapture {
            autoWasEnabled = settings.values.autoCapture; capture.setEnabled(autoWasEnabled)
        }
        let now = ProcessInfo.processInfo.systemUptime
        var readyScore = rawQuality
        if captureTrigger != .quality && !expressionsReady { readyScore?.blockers.append("Waiting for a confirmed smile or open-eye group readiness") }
        if capture.update(now: now, active: active && visible && !spatialMode, frame: frame, score: readyScore) { beginCapture(automatic: true) }
        captureState = capture.state
        autoCaptureReason = capture.waitingReason
        countdown = capture.deadline.map { max(1, Int(ceil($0 - now))) }
        if settings.values.autoCapture, countdown == nil, !busy, let displayGuidance {
            voice.guidance(displayGuidance, settings: settings.values)
        }
        if let countdown, countdown != lastSpokenCountdown, settings.values.voice {
            voice.stop()
            voice.speak(String(countdown), language: settings.values.language)
        }
        lastSpokenCountdown = countdown
    }
    func setAutomatic(_ enabled: Bool) { settings.values.autoCapture = enabled; autoWasEnabled = enabled; expressionConfirmation = ExpressionConfirmation(); expressionsReady = false; frames.setCaptureArmed(enabled); capture.setEnabled(enabled); captureState = capture.state; autoCaptureReason = capture.waitingReason; countdown = nil; voice.stop() }
    func cancelAutomatic() { settings.values.autoCapture = false; autoWasEnabled = false; expressionConfirmation = ExpressionConfirmation(); expressionsReady = false; frames.setCaptureArmed(false); manualCountdownTask?.cancel(); manualCountdownTask = nil; capture.cancel(); captureState = capture.state; autoCaptureReason = nil; countdown = nil; gestureArmed = false }
    func cancelSequence() { isSequenceCancelled = true; cancelAutomatic(); captureTask?.cancel() }
    func manualCapture() {
        guard !busy, !spatialMode else { return }
        guard manualCountdownTask == nil else { return }
        if manualTimerSeconds > 0 {
            cancelAutomatic()
            guard active, visible else { return }
            let seconds = manualTimerSeconds
            captureState = .countdown; countdown = seconds
            manualCountdownTask = Task { [weak self] in
                guard let self else { return }
                do {
                    for remaining in stride(from: seconds, through: 1, by: -1) {
                        try Task.checkCancellation()
                        guard self.active && self.visible else { return }
                        self.countdown = remaining
                        if self.settings.values.voice { self.voice.speak(String(remaining), language: self.settings.values.language) }
                        try await Task.sleep(for: .seconds(1))
                    }
                    self.manualCountdownTask = nil; self.countdown = nil
                    guard self.capture.beginManual(active: self.active && self.visible) else { return }
                    self.beginCapture(automatic: false)
                } catch { self.countdown = nil; self.manualCountdownTask = nil }
            }
            return
        }
        guard capture.beginManual(active: active && visible) else { return }
        beginCapture(automatic: false)
    }
    private func beginCapture(automatic: Bool) {
        guard !busy else { return }
        if simulated { issue = "Simulator analysis uses labeled fixtures. High-resolution capture requires a physical iPhone."; capture.fail(at: ProcessInfo.processInfo.systemUptime); return }
        busy = true; captureState = .capturing; countdown = nil; isSequenceCancelled = false
        let options = settings.values, currentMode = frame?.scene.mode ?? .generic
        let request = CaptureRequest(format: options.format, flash: flash, depth: true, maximumResolution: options.maximumResolution,
            lowLight: (frame?.measurements.lighting.mean ?? 0.5) < 0.2, moving: currentMode.allowsMotion, bracket: bracket)
        let count = bestShotMode || multiFrame ? max(3, min(5, options.sequenceLength)) : 1
        captureTask = Task { [weak self] in
            guard let self else { return }
            var produced: [CaptureRecord] = []
            defer { self.busy = false; self.frames.setCapturing(false); self.captureTask = nil }
            do {
                for _ in 0..<count {
                    try Task.checkCancellation()
                    guard self.visible && !self.isSequenceCancelled else { break }
                    try await self.files.preflight()
                    let payload = try await self.camera.capture(request)
                    self.frames.setCapturing(true)
                    // An already-exposed photograph is preserved even if cancellation arrives in flight.
                    self.capture.processing(); self.captureState = .processing
                    let record = try await self.ingest(payload, mode: currentMode)
                    produced.append(record)
                    if self.isSequenceCancelled || Task.isCancelled { break }
                }
                if self.multiFrame, produced.count >= 3, let first = produced.first {
                    let merged = try await self.processing.merge(urls: produced.map(CapturePaths.original), output: CapturePaths.merged(first.id), exposureBracket: false)
                    first.merged = merged
                    self.statusMessage = merged ? "Registered frames blended. Originals are preserved." : "Frame alignment was uncertain. Original capture retained."
                }
                self.sequenceResults = self.rank(produced)
                self.capture.complete(at: ProcessInfo.processInfo.systemUptime); self.captureState = .completed
                self.setAutomatic(false)
                if options.haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                if !produced.isEmpty {
                    self.completeShootStep()
                    if count == 1 { self.review = produced.first } else { self.showBestShots = true }
                }
                try self.context.save(); self.loadRecords()
            } catch {
                self.capture.fail(at: ProcessInfo.processInfo.systemUptime)
                if !(error is CancellationError) { self.issue = error.localizedDescription }
                self.sequenceResults = self.rank(produced); self.loadRecords()
            }
        }
    }
    private func ingest(_ payload: PhotoPayload, mode: PhotographyMode) async throws -> CaptureRecord {
        let staged = try await files.stage(payload)
        if let warning = payload.warning { statusMessage = warning }
        let score = try? await processing.score(url: staged.original, mode: mode, style: settings.values.composition)
        var adjustment = PhotoAdjustment(); adjustment.profile = settings.values.profile; adjustment.strength = settings.values.autoEnhance ? settings.values.strength : 0
        let record = CaptureRecord(id: staged.id, fileExtension: staged.fileExtension, hasRAW: staged.raw, score: score, adjustment: adjustment, sessionID: shootID)
        if let depth = payload.depth {
            // The scene-wide native estimate avoids mixing sensor-depth and upright-subject coordinates.
            let measuredDepth = DepthIntelligenceService.measure(depth, subject: nil)
            record.depthData = try? JSONEncoder().encode(measuredDepth)
        }
        // Save the durable original's record before optional processing so failures remain recoverable.
        context.insert(record); try context.save()
        do {
            try await processing.thumbnail(original: staged.original, output: CapturePaths.thumbnail(staged.id))
            if !staged.brackets.isEmpty {
                record.merged = try await processing.merge(urls: staged.brackets, output: CapturePaths.merged(staged.id), exposureBracket: true)
            }
            try await processing.render(original: staged.original, adjustment: adjustment, output: CapturePaths.preview(staged.id), preview: true,
                baseOverride: record.merged ? CapturePaths.merged(staged.id) : nil)
        } catch { statusMessage = "Original preserved. Enhancement can be retried in the editor." }
        try context.save()
        return record
    }
    func save(_ record: CaptureRecord, original: Bool, enhanced: Bool, adjustment: PhotoAdjustment) async throws {
        guard original || enhanced else { throw CameraError.capture("Choose an original or enhanced photograph to save.") }
        var urls: [URL] = []
        if original { urls.append(CapturePaths.original(record)) }
        if enhanced {
            try await processing.render(original: CapturePaths.original(record), adjustment: adjustment, output: CapturePaths.derivative(record.id),
                baseOverride: record.merged ? CapturePaths.merged(record.id) : nil)
            urls.append(CapturePaths.derivative(record.id))
        }
        let raw = original && record.hasRAW ? CapturePaths.directory(record.id).appendingPathComponent("original.dng") : nil
        try await PhotoLibraryExporter.save(urls: urls, rawPair: raw)
        record.saved = true
        if original { record.originalExported = true }
        record.adjustment = adjustment; try context.save()
        learn(adjustment)
    }
    func delete(_ record: CaptureRecord) async throws {
        let id = record.id
        try await files.remove(id); sequenceResults.removeAll { $0.id == id }; context.delete(record); try context.save(); loadRecords()
    }
    func deleteAllHistory() async throws {
        for record in records { try await files.remove(record.id); context.delete(record) }
        try context.delete(model: ShootRecord.self)
        try context.save(); records = []; review = nil; sequenceResults = []; shootSteps = []; shootID = nil
        removeReference()
    }
    func loadRecords() {
        do { records = try context.fetch(FetchDescriptor<CaptureRecord>(sortBy: [SortDescriptor(\.created, order: .reverse)])) }
        catch { issue = "Local capture history could not be loaded." }
    }
    private func cleanupHistory() async {
        let days = settings.values.retentionDays
        guard days > 0 else { return }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        // Automatic cleanup only removes previously exported files; unsaved originals require explicit deletion.
        for record in records where record.originalExported && record.created < cutoff {
            do { try await delete(record) } catch { statusMessage = "Some exported temporary files could not be cleaned up." }
        }
    }
    private func recoverOrphans() async {
        do {
            for staged in try await files.orphans(known: Set(records.map(\.id))) {
                let record = CaptureRecord(id: staged.id, fileExtension: staged.fileExtension, hasRAW: staged.raw,
                    score: nil, adjustment: PhotoAdjustment())
                context.insert(record); try context.save()
                try? await processing.thumbnail(original: staged.original, output: CapturePaths.thumbnail(record.id))
            }
            loadRecords()
        } catch { statusMessage = "Some original captures are awaiting local-history recovery." }
    }
    private func rank(_ items: [CaptureRecord]) -> [CaptureRecord] {
        let scored = items.compactMap { record -> (CaptureRecord, PhotoQualityScore)? in record.score.map { (record, $0) } }
        let ranked = BestShotSelector.ranked(scored.map { $0.1 }).map { scored[$0].0 }
        return ranked + items.filter { $0.score == nil }
    }
    func switchCamera() async {
        if let lens = capabilities.lenses.first(where: { $0.front != capabilities.front }) { await selectLens(lens.id) }
    }
    func selectLens(_ id: String) async {
        cancelAutomatic(); frame = nil; quality = nil; decisions.reset()
        do { try await camera.switchLens(id: id); zoom = 1; locked = false }
        catch { issue = error.localizedDescription }
    }
    func chooseMode(_ mode: PhotographyMode) { settings.values.mode = mode; decisions.reset(); cancelAutomatic() }
    func loadReference(data: Data) async {
        referenceTask?.cancel()
        referenceTask = Task { [weak self] in
            guard let self else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("reference-\(UUID().uuidString).image")
            defer { try? FileManager.default.removeItem(at: url) }
            do {
                try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
                let template = try await self.processing.reference(url: url)
                let printHandle = try? await self.processing.featurePrint(url: url)
                guard !Task.isCancelled else { try? FileManager.default.removeItem(at: url); return }
                let preview = url.deletingPathExtension().appendingPathExtension("jpg")
                try await self.processing.thumbnail(original: url, output: preview, maximum: 1600)
                try? FileManager.default.removeItem(at: url)
                guard !Task.isCancelled else { try? FileManager.default.removeItem(at: preview); return }
                self.removeReference(); self.referenceURL = preview; self.referenceImage = UIImage(contentsOfFile: preview.path); self.reference = template
                self.frames.setReference(printHandle)
            } catch { self.issue = "The reference photograph could not be analyzed." }
        }
        await referenceTask?.value
    }
    func removeReference() {
        if let referenceURL { try? FileManager.default.removeItem(at: referenceURL) }
        reference = nil; referenceURL = nil; referenceImage = nil; similarity = nil
        frames.setReference(nil)
    }
    func startAngleScan() { cancelAutomatic(); angleEngine.reset(); angleThumbnails = [:]; frames.setThumbnailsEnabled(true); scanning = true; returningToAngle = false }
    func finishAngleScan() { scanning = false; frames.setThumbnailsEnabled(false); returningToAngle = angleEngine.best != nil }
    func startSpatialScan() async {
        while starting {
            try? await Task.sleep(for:.milliseconds(20))
            if !visible || Task.isCancelled { return }
        }
        guard visible else { return }
        guard !simulated, SpatialScanService.supported else { issue = "Spatial scanning requires a supported physical iPhone."; return }
        generation += 1; spatialMode = true; cancelAutomatic(); await camera.stop()
        visible = true; active = true; startAngleScan()
        do { try spatial.start(); runTimer() } catch { issue = error.localizedDescription; await stopSpatialScan() }
    }
    func requestSpatialScan() { pendingSpatialScan = true; cameraLaunchID = UUID() }
    func stopSpatialScan() async {
        guard spatialMode else { return }
        spatial.stop(); spatialMode = false; scanning = false; returningToAngle = false
        active = false; frames.reset()
        if visible { await start() }
    }
    func toggleSolo() {
        solo.toggle(); cancelAutomatic(); gesture = GestureGate()
        if solo { settings.values.capturePolicy.countdown = 3; settings.values.voice = true; poseEnabled = true; poseTemplate = .tripod }
    }
    func startShoot(theme: PhotoshootTheme) {
        shootTheme = theme; shootID = UUID(); shootSteps = PhotoshootDirector.plan(theme); shootIndex = 0
        if theme == .monochrome { settings.values.profile = .monochrome }
        applyShootStep(); persistShoot()
    }
    func applyShootStep() {
        guard shootSteps.indices.contains(shootIndex) else { return }
        let step = shootSteps[shootIndex]
        chooseMode(step.mode); settings.values.composition = step.composition; poseTip = step.pose; poseEnabled = true
    }
    func createCreativeShoot(theme: PhotoshootTheme) async {
        let plan = await LocalCreativeAssistant.plan(theme:theme,enabled:settings.values.localCreativeAI)
        shootTheme = theme; shootID = UUID(); shootSteps = plan; shootIndex = 0; applyShootStep(); persistShoot(); cameraLaunchID = UUID()
    }
    func endShoot() {
        do {
            if let record = try context.fetch(FetchDescriptor<ShootRecord>()).first(where: { $0.id == shootID }) { record.ended = true; try context.save() }
            shootSteps = []; shootID = nil; poseEnabled = false
        } catch { issue = "Photoshoot progress could not be saved." }
    }
    private func completeShootStep() {
        guard shootSteps.indices.contains(shootIndex) else { return }
        shootSteps[shootIndex].completed = true
        if shootIndex + 1 < shootSteps.count { shootIndex += 1; applyShootStep() }
        persistShoot()
    }
    func persistShoot() {
        guard let shootID, let data = try? JSONEncoder().encode(shootSteps) else { return }
        do {
            if let record = try context.fetch(FetchDescriptor<ShootRecord>()).first(where: { $0.id == shootID }) { record.stepsData = data }
            else { context.insert(ShootRecord(id: shootID, theme: shootTheme.rawValue, stepsData: data)) }
            try context.save()
        } catch { issue = "Photoshoot progress could not be saved." }
    }
    private func restoreShoot() {
        guard let record = try? context.fetch(FetchDescriptor<ShootRecord>(sortBy: [SortDescriptor(\.created, order: .reverse)])).first,
              !record.ended, let steps = try? JSONDecoder().decode([PhotoshootStep].self, from: record.stepsData), steps.contains(where: { !$0.completed }) else { return }
        shootID = record.id; shootSteps = steps; shootIndex = steps.firstIndex(where: { !$0.completed }) ?? 0
        shootTheme = PhotoshootTheme(rawValue: record.theme) ?? .travel
    }
    private func loadPreferences() {
        if let record = try? context.fetch(FetchDescriptor<PreferenceRecord>()).first,
           let value = try? JSONDecoder().decode(PhotographyPreferenceEngine.self, from: record.data) { preferences = value }
    }
    private func learn(_ adjustment: PhotoAdjustment) {
        guard settings.values.personalization else { return }
        preferences.record(choice: "style:" + adjustment.profile.rawValue)
        preferences.record(choice: "strength", value: adjustment.strength)
        preferences.record(choice: "temperature", value: adjustment.temperature)
        preferences.record(choice: "saturation", value: adjustment.saturation)
        preferences.record(choice: "contrast", value: adjustment.contrast)
        preferences.record(choice: "aspect", value: adjustment.cropAspect)
        preferences.record(choice: "mode:" + settings.values.mode.rawValue)
        preferences.record(choice: "composition:" + settings.values.composition.rawValue)
        do {
            let data = try JSONEncoder().encode(preferences)
            if let record = try context.fetch(FetchDescriptor<PreferenceRecord>()).first { record.data = data }
            else { context.insert(PreferenceRecord(data: data)) }
            try context.save()
        } catch { statusMessage = "The photograph saved, but preferences could not be updated." }
    }
    func resetPreferences() throws {
        try context.delete(model: PreferenceRecord.self); try context.save(); preferences = PhotographyPreferenceEngine()
    }
}
