import AVFoundation
import PhotographyCore

enum DepthIntelligenceService {
    /// Only native metric depth is reported. No uncalibrated monocular distances are invented.
    static func measure(_ depth: AVDepthData, subject: Region?) -> DepthMetrics {
        guard !depth.isDepthDataFiltered || depth.depthDataAccuracy == .absolute else {
            return DepthMetrics(subjectMeters: nil, backgroundMeters: nil, confidence: 0)
        }
        let converted = depth.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
        let pixel = converted.depthDataMap
        CVPixelBufferLockBaseAddress(pixel, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixel, .readOnly) }
        guard depth.depthDataAccuracy == .absolute, let address = CVPixelBufferGetBaseAddress(pixel) else {
            return DepthMetrics(subjectMeters: nil, backgroundMeters: nil, confidence: 0)
        }
        let width = CVPixelBufferGetWidth(pixel), height = CVPixelBufferGetHeight(pixel)
        let stride = CVPixelBufferGetBytesPerRow(pixel) / MemoryLayout<Float>.stride
        let values = address.assumingMemoryBound(to: Float.self)
        var foreground: [Double] = [], background: [Double] = []
        for y in Swift.stride(from: 0, to: height, by: 4) {
            for x in Swift.stride(from: 0, to: width, by: 4) {
                let value = Double(values[y * stride + x])
                guard value.isFinite, value > 0.08, value < 30 else { continue }
                if subject?.contains(Point(x: Double(x) / Double(width), y: Double(y) / Double(height))) == true { foreground.append(value) }
                else { background.append(value) }
            }
        }
        func median(_ items: [Double]) -> Double? { items.count > 20 ? items.sorted()[items.count / 2] : nil }
        return DepthMetrics(subjectMeters: median(foreground), backgroundMeters: median(background),
            confidence: depth.depthDataQuality == .high ? 0.85 : 0.55)
    }
}
