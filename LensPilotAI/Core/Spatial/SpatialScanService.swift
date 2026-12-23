import ARKit
import AVFoundation
import CoreImage
import ImageIO
import SceneKit
import SwiftUI
import PhotographyCore

/// Exclusive scan owner. The model awaits AVFoundation stop before starting, and pauses AR before resuming capture.
final class SpatialScanService: NSObject, ARSessionDelegate, @unchecked Sendable {
    let session = ARSession()
    private let worker = DispatchQueue(label: "ai.lenspilot.spatial", qos: .userInitiated)
    private let lock = NSLock()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let frames: FrameAnalyzer
    private var running = false, pending = false
    private var degrees = 90
    private var subject: Region?
    private var lastFrame: TimeInterval = 0
    var onIssue: (@Sendable (String) -> Void)?
    static var supported: Bool { ARWorldTrackingConfiguration.isSupported }
    static var supportsDepth: Bool { ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) }
    init(frames: FrameAnalyzer) { self.frames = frames; super.init(); session.delegate = self; session.delegateQueue = worker }
    func orientation(_ angle: Int) { lock.lock(); degrees = angle; lock.unlock() }
    func subject(_ region: Region?) { lock.lock(); subject = region; lock.unlock() }
    func start() throws {
        guard Self.supported else { throw CameraError.capture("Spatial tracking is unavailable on this device.") }
        let configuration = ARWorldTrackingConfiguration()
        if Self.supportsDepth { configuration.frameSemantics.insert(.sceneDepth) }
        lock.lock(); running = true; lock.unlock()
        frames.reset(); frames.setActive(true)
        session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }
    func stop() {
        lock.lock(); running = false; lock.unlock()
        session.pause(); frames.setActive(false); frames.setSpatial(pose: nil, depth: nil)
    }
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        lock.lock()
        let enabled = running && !pending, angle = degrees, region = subject
        if enabled && frame.timestamp - lastFrame >= 0.12 { pending = true; lastFrame = frame.timestamp }
        else { lock.unlock(); return }
        lock.unlock()
        let t = frame.camera.transform
        func v(_ s: SIMD4<Float>) -> Vector3 { Vector3(x: Double(s.x),y: Double(s.y),z: Double(s.z)) }
        let reliable: Bool
        if case .normal = frame.camera.trackingState { reliable = true } else { reliable = false }
        let pose = SpatialPose(position: v(t.columns.3),right: v(t.columns.0),up: v(t.columns.1),backward: v(t.columns.2),reliable: reliable)
        let depth = frame.sceneDepth.map { Self.depth($0, subject: region, degrees: angle) }
        let orientation: CGImagePropertyOrientation = angle == 90 ? .right : angle == 180 ? .down : angle == 270 ? .left : .up
        let image = CIImage(cvPixelBuffer: frame.capturedImage).oriented(orientation)
        var buffer: CVPixelBuffer?
        let result = CVPixelBufferCreate(kCFAllocatorDefault,Int(image.extent.width),Int(image.extent.height),kCVPixelFormatType_32BGRA,
            [kCVPixelBufferMetalCompatibilityKey as String: true] as CFDictionary,&buffer)
        guard result == kCVReturnSuccess, let buffer else { lock.lock(); pending = false; lock.unlock(); return }
        context.render(image,to:buffer)
        frames.queue.async { [weak self] in
            guard let self else { return }
            self.lock.lock(); let active = self.running; self.lock.unlock()
            if active { self.frames.setSpatial(pose: pose,depth: depth); self.frames.analyze(buffer) }
            self.lock.lock(); self.pending = false; self.lock.unlock()
        }
    }
    func session(_ session: ARSession, didFailWithError error: Error) { onIssue?("Spatial tracking stopped. Return to the camera and try again.") }
    func sessionWasInterrupted(_ session: ARSession) { frames.setSpatial(pose: nil,depth:nil); onIssue?("Spatial scanning was interrupted. Start a new scan to establish fresh coordinates.") }
    private static func depth(_ data: ARDepthData, subject: Region?, degrees: Int) -> DepthMetrics {
        let map = data.depthMap, confidence = data.confidenceMap
        CVPixelBufferLockBaseAddress(map,.readOnly)
        if let confidence { CVPixelBufferLockBaseAddress(confidence,.readOnly) }
        defer { CVPixelBufferUnlockBaseAddress(map,.readOnly); if let confidence { CVPixelBufferUnlockBaseAddress(confidence,.readOnly) } }
        guard let address = CVPixelBufferGetBaseAddress(map) else { return DepthMetrics(subjectMeters:nil,backgroundMeters:nil,confidence:0) }
        let width = CVPixelBufferGetWidth(map), height = CVPixelBufferGetHeight(map), row = CVPixelBufferGetBytesPerRow(map)/4
        let values = address.assumingMemoryBound(to:Float.self)
        let c = confidence.flatMap { CVPixelBufferGetBaseAddress($0)?.assumingMemoryBound(to:UInt8.self) }
        let cRow = confidence.map(CVPixelBufferGetBytesPerRow) ?? 0
        var foreground: [Double] = [], background: [Double] = []
        for y in stride(from:0,to:height,by:4) { for x in stride(from:0,to:width,by:4) {
            guard let c, c[y*cRow+x] >= 2 else { continue }
            let d = Double(values[y*row+x]); guard d.isFinite,d > 0.1,d < 20 else { continue }
            let p = PreviewGeometry.uprightFromSensor(Point(x:Double(x)/Double(width),y:Double(y)/Double(height)),clockwiseDegrees:degrees)
            if subject?.contains(p) == true { foreground.append(d) } else { background.append(d) }
        } }
        func median(_ a: [Double]) -> Double? { a.count >= 20 ? a.sorted()[a.count/2] : nil }
        return DepthMetrics(subjectMeters:median(foreground),backgroundMeters:median(background),confidence:foreground.count+background.count >= 50 ? 0.85 : 0)
    }
}

struct SpatialPreview: UIViewRepresentable {
    let service: SpatialScanService
    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView(); view.session = service.session; view.automaticallyUpdatesLighting = false
        view.accessibilityLabel = NSLocalizedString("Spatial scanning viewfinder. Finish the scan before taking a full-resolution photograph.",comment: "Spatial preview")
        return view
    }
    func updateUIView(_ view: ARSCNView, context: Context) {
        let angle: Int
        switch view.window?.windowScene?.interfaceOrientation { case .landscapeRight: angle = 0; case .landscapeLeft: angle = 180; default: angle = 90 }
        service.orientation(angle)
    }
    static func dismantleUIView(_ view: ARSCNView, coordinator: ()) { view.session.pause() }
}
