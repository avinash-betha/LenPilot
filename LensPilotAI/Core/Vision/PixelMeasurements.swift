import Accelerate
import CoreImage
import Metal
import PhotographyCore

final class PixelMeasurements: @unchecked Sendable {
    let context: CIContext
    init() {
        if let device = MTLCreateSystemDefaultDevice() { context = CIContext(mtlDevice: device, options: [.cacheIntermediates: false]) }
        else { context = CIContext(options: [.cacheIntermediates: false]) }
    }
    func measure(_ image: CIImage, subject: Region?, includeGeometry: Bool = false) -> ImageMeasurements? {
        guard image.extent.width > 0, image.extent.height > 0 else { return nil }
        let scale = 160 / max(image.extent.width, image.extent.height)
        let sample = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let width = max(3, Int(sample.extent.width)), height = max(3, Int(sample.extent.height))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            if let address = buffer.baseAddress {
                context.render(sample, toBitmap: address, rowBytes: width * 4,
                    bounds: CGRect(x: 0, y: 0, width: width, height: height), format: .RGBA8,
                    colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            }
        }
        var luma = [Float](repeating: 0, count: width * height)
        var red: Float = 0, green: Float = 0, blue: Float = 0
        for i in luma.indices {
            let r = Float(bytes[i * 4]) / 255, g = Float(bytes[i * 4 + 1]) / 255, b = Float(bytes[i * 4 + 2]) / 255
            // CI bitmap storage starts at the lower edge; domain coordinates start at the top.
            let x = i % width, y = i / width
            luma[(height - 1 - y) * width + x] = 0.2126 * r + 0.7152 * g + 0.0722 * b
            red += r; green += g; blue += b
        }
        var mean: Float = 0
        vDSP_meanv(luma, 1, &mean, vDSP_Length(luma.count))
        guard mean.isFinite else { return nil }
        let count = Double(width * height)
        var result = ImageMathematics.measure(luma: luma, width: width, height: height, subject: subject,
            rgb: [Double(red) / count, Double(green) / count, Double(blue) / count])
        if includeGeometry { result?.structure = SceneGeometryAnalyzer.analyze(luma: luma, width: width, height: height, subject: subject) }
        return result
    }
}
