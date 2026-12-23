#if targetEnvironment(simulator)
import AVFoundation
import CoreImage
import Foundation
import ImageIO

/// The synthetic fixture is conspicuously labeled in the viewfinder. It never produces a capture.
final class SimulatorFrameSource {
    private let frames: FrameAnalyzer
    private var timer: DispatchSourceTimer?
    private let context = CIContext()
    private var pixel: CVPixelBuffer?
    init(frames: FrameAnalyzer) {
        self.frames = frames
        guard let url = Bundle.main.url(forResource: "SimulatorScene", withExtension: "png"), let image = CIImage(contentsOf: url) else { return }
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, Int(image.extent.width), Int(image.extent.height), kCVPixelFormatType_32BGRA,
            [kCVPixelBufferCGImageCompatibilityKey as String: true, kCVPixelBufferMetalCompatibilityKey as String: true] as CFDictionary, &buffer)
        if status == kCVReturnSuccess, let buffer { context.render(image, to: buffer); pixel = buffer }
    }
    func start() {
        guard timer == nil, let pixel else { return }
        frames.setActive(true)
        let timer = DispatchSource.makeTimerSource(queue: frames.queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(120))
        timer.setEventHandler { [weak self] in self?.frames.analyze(pixel) }
        self.timer = timer; timer.resume()
    }
    func stop() { timer?.cancel(); timer = nil; frames.setActive(false) }
    deinit { timer?.cancel() }
}
#endif
