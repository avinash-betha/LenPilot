import Foundation

public enum ImageMathematics {
    /// Linear-time, bounded thumbnail analysis. Samples must be normalized luminance in row-major order.
    public static func measure(luma: [Float], width: Int, height: Int, subject: Region? = nil,
                               rgb: [Double] = [0, 0, 0]) -> ImageMeasurements? {
        guard width >= 3, height >= 3, width <= 4096, height <= 4096,
              luma.count == width * height, luma.allSatisfy({ $0.isFinite }) else { return nil }
        var histogram = [Double](repeating: 0, count: 256)
        var sum = 0.0, squared = 0.0, subjectSum = 0.0, backgroundSum = 0.0
        var subjectCount = 0.0, backgroundCount = 0.0, edges = 0.0, bgEdges = 0.0, bgEdgeCount = 0.0
        var lapSum = 0.0, lapSquare = 0.0, lapCount = 0.0, noiseSum = 0.0, noiseCount = 0.0
        var symmetryDifference = 0.0, leftMass = 0.0, rightMass = 0.0, edgeFrame = 0.0, edgeFrameCount = 0.0
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x, value = unit(Double(luma[i]))
                histogram[min(255, Int(value * 255))] += 1; sum += value; squared += value * value
                symmetryDifference += abs(value - Double(luma[y * width + (width - 1 - x)]))
                if x < width / 2 { leftMass += value } else { rightMass += value }
                let inside = subject?.contains(Point(x: Double(x) / Double(width), y: Double(y) / Double(height))) ?? false
                if inside { subjectSum += value; subjectCount += 1 }
                else { backgroundSum += value; backgroundCount += 1 }
                if x > 0 && y > 0 && x < width - 1 && y < height - 1 {
                    let left = Double(luma[i - 1]), right = Double(luma[i + 1])
                    let top = Double(luma[i - width]), bottom = Double(luma[i + width])
                    let gradient = hypot(right - left, bottom - top) / 2
                    let edge = gradient > 0.09 ? 1.0 : 0.0
                    edges += edge
                    if x < width / 12 || x > width * 11 / 12 || y < height / 12 || y > height * 11 / 12 { edgeFrame += edge; edgeFrameCount += 1 }
                    if !inside { bgEdges += edge; bgEdgeCount += 1 }
                    let lap = left + right + top + bottom - 4 * value
                    lapSum += lap; lapSquare += lap * lap; lapCount += 1
                    if gradient < 0.025 { noiseSum += abs(lap); noiseCount += 1 }
                }
            }
        }
        let n = Double(luma.count), mean = sum / n
        let lighting = LightingMetrics(mean: mean, contrast: sqrt(max(0, squared / n - mean * mean)),
            highlights: histogram[250...255].reduce(0, +) / n, shadows: histogram[0...5].reduce(0, +) / n,
            subjectMean: subjectCount > 0 ? subjectSum / subjectCount : nil,
            backgroundMean: subject != nil && backgroundCount > 0 ? backgroundSum / backgroundCount : nil,
            noise: noiseCount > 0 ? noiseSum / noiseCount : 0, histogram: histogram.map { $0 / n })
        // A thumbnail-scale heuristic; not calibrated MTF or a physical noise measurement.
        let variance = max(0, lapSquare / lapCount - pow(lapSum / lapCount, 2))
        var result = ImageMeasurements(lighting: lighting, sharpness: unit(sqrt(variance) * 5),
            edgeDensity: edges / lapCount, backgroundEdges: subject != nil && bgEdgeCount > 0 ? bgEdges / bgEdgeCount : nil,
            red: rgb.count == 3 ? rgb[0] : 0, green: rgb.count == 3 ? rgb[1] : 0, blue: rgb.count == 3 ? rgb[2] : 0)
        result.symmetry = unit(1 - symmetryDifference / n)
        result.visualBalance = unit(1 - abs(leftMass - rightMass) / max(0.001, leftMass + rightMass))
        result.edgeDistraction = edgeFrameCount > 0 ? edgeFrame / edgeFrameCount : nil
        return result
    }
}
