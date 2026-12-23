import CoreImage
import Vision

/// Immutable observation shared only for distance computation; never used as a persistent identity embedding.
final class FeaturePrintHandle: @unchecked Sendable {
    let observation: VNFeaturePrintObservation
    init(_ observation: VNFeaturePrintObservation) { self.observation = observation }
    static func make(image: CIImage) throws -> FeaturePrintHandle? {
        let request = VNGenerateImageFeaturePrintRequest()
        try VNImageRequestHandler(ciImage: image, orientation: .up, options: [:]).perform([request])
        return request.results?.first.map(FeaturePrintHandle.init)
    }
    func distance(to image: CIImage) throws -> Double? {
        guard let current = try Self.make(image: image) else { return nil }
        var value: Float = 0
        try observation.computeDistance(&value, to: current.observation)
        return value.isFinite ? Double(value) : nil
    }
}
