import Foundation

public enum PreviewGeometry {
    public static func uprightFromSensor(_ p: Point, clockwiseDegrees: Int) -> Point {
        switch ((clockwiseDegrees % 360) + 360) % 360 {
        case 90: return Point(x: 1 - p.y, y: p.x)
        case 180: return Point(x: 1 - p.x, y: 1 - p.y)
        case 270: return Point(x: p.y, y: 1 - p.x)
        default: return p
        }
    }
    /// Vision bottom-left coordinates -> upright image top-left coordinates.
    public static func fromVision(x: Double, y: Double, width: Double, height: Double) -> Region {
        Region(x: x, y: 1 - y - height, width: width, height: height)
    }
    /// Aspect-fill mapping shared by overlays, reference targets and hit testing.
    public static func display(_ p: Point, image: Point, view: Point, mirrored: Bool) -> Point {
        guard image.x > 0, image.y > 0, view.x > 0, view.y > 0 else { return Point(x: 0, y: 0) }
        let scale = max(view.x / image.x, view.y / image.y)
        return Point(x: (mirrored ? 1 - p.x : p.x) * image.x * scale - (image.x * scale - view.x) / 2,
                     y: p.y * image.y * scale - (image.y * scale - view.y) / 2)
    }
    public static func imagePoint(_ p: Point, image: Point, view: Point, mirrored: Bool) -> Point {
        guard image.x > 0, image.y > 0, view.x > 0, view.y > 0 else { return Point(x: 0.5, y: 0.5) }
        let scale = max(view.x / image.x, view.y / image.y)
        let x = (p.x + (image.x * scale - view.x) / 2) / (image.x * scale)
        return Point(x: unit(mirrored ? 1 - x : x), y: unit((p.y + (image.y * scale - view.y) / 2) / (image.y * scale)))
    }
    public static func wrappedAngle(_ value: Double) -> Double { atan2(sin(value), cos(value)) }
}

public struct CompositionMetrics: Sendable {
    public var score: Double; public var target: Point?; public var offset: Point?
    public var confidence: Double; public var criticalCrop: Bool; public var headroom: Double?
}

public enum CompositionAnalyzer {
    public static func analyze(_ frame: FrameAnalysis, style: CompositionStyle) -> CompositionMetrics {
        guard let subject = frame.primary else {
            if let horizon = HorizonEvidence.confirmedAngle(frame) {
                return CompositionMetrics(score: unit(1 - abs(horizon) / 0.25), confidence: frame.horizonConfidence ?? 0, criticalCrop: false)
            }
            return CompositionMetrics(score: 0, confidence: 0, criticalCrop: false)
        }
        let box = subject.region
        // Faces are matched near an upper intersection; full subjects use their center.
        let anchor = box.center
        let target = style.targetPoints.min { anchor.distance(to: $0) < anchor.distance(to: $1) }
        let offset = target.map { Point(x: anchor.x - $0.x, y: anchor.y - $0.y) }
        let distance = target.map { anchor.distance(to: $0) } ?? 0
        let crop = box.x < 0.012 || box.x + box.width > 0.988 || box.y < 0.008 || box.y + box.height > 0.995
        var score = unit(1 - distance / 0.48 - (crop ? 0.18 : 0))
        if style == .symmetry, let symmetry = frame.measurements.symmetry { score = 0.6 * score + 0.4 * symmetry }
        if style == .naturalFraming, let structure = frame.structure { score = 0.7 * score + 0.3 * structure.framingEvidence }
        if style == .leadingLines, let structure = frame.structure, let point = structure.convergence, structure.convergenceConfidence > 0.55 {
            return CompositionMetrics(score: unit(1 - point.distance(to: anchor) / 0.5), target: point, offset: nil,
                confidence: min(subject.confidence,structure.convergenceConfidence), criticalCrop: crop, headroom: box.y)
        }
        return CompositionMetrics(score: score, target: target, offset: offset, confidence: subject.confidence,
                                  criticalCrop: crop && frame.scene.mode == .fullBody,
                                  headroom: subject.kind == .face || subject.kind == .person ? box.y : nil)
    }
}
