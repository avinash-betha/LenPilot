import Foundation

public struct FaceExpression: Codable, Sendable {
    public var smiling: Bool
    public var eyesOpen: Bool
    public var confidence: Double
    public init(smiling: Bool, eyesOpen: Bool, confidence: Double) {
        self.smiling = smiling; self.eyesOpen = eyesOpen; self.confidence = unit(confidence)
    }
}
public enum CaptureTrigger: String, CaseIterable, Codable, Sendable, Identifiable {
    case quality, smile, groupReady
    public var id: String { rawValue }
}
public struct LineSegment: Codable, Sendable {
    public var start: Point; public var end: Point; public var confidence: Double
    public init(start: Point, end: Point, confidence: Double) { self.start = start; self.end = end; self.confidence = unit(confidence) }
    public var length: Double { start.distance(to: end) }
    public func distance(to p: Point) -> Double {
        let dx = end.x - start.x, dy = end.y - start.y
        let t = bounded(((p.x - start.x) * dx + (p.y - start.y) * dy) / max(0.00001, dx * dx + dy * dy), 0...1)
        return p.distance(to: Point(x: start.x + t * dx, y: start.y + t * dy))
    }
}
public struct SceneStructureMetrics: Codable, Sendable {
    public var reflectiveSurfaceConfidence: Double? = nil
    public var lines: [LineSegment]
    public var convergence: Point?
    public var convergenceConfidence: Double
    public var framingEvidence: Double
    public var intersectionRisk: Double
    public var verticalTilt: Double?
    public init(lines: [LineSegment], convergence: Point? = nil, convergenceConfidence: Double = 0,
                framingEvidence: Double = 0, intersectionRisk: Double = 0, verticalTilt: Double? = nil) {
        self.lines = lines; self.convergence = convergence; self.convergenceConfidence = unit(convergenceConfidence)
        self.framingEvidence = unit(framingEvidence); self.intersectionRisk = unit(intersectionRisk); self.verticalTilt = verticalTilt
    }
}

/// Bounded Hough line evidence. It identifies geometric structure, not the semantic identity of background objects.
public enum SceneGeometryAnalyzer {
    public static func analyze(luma: [Float], width: Int, height: Int, subject: Region?) -> SceneStructureMetrics? {
        guard width >= 8, height >= 8, width <= 1024, height <= 1024, luma.count == width * height,
              luma.allSatisfy({ $0.isFinite }) else { return nil }
        let angles = 36, buckets = 145, step = 0.02
        var points: [Point] = [], ring = 0.0, ringCount = 0.0, inner = 0.0, innerCount = 0.0
        for y in stride(from: 1, to: height - 1, by: 2) {
            for x in stride(from: 1, to: width - 1, by: 2) {
                let i = y * width + x
                let g = hypot(Double(luma[i + 1] - luma[i - 1]), Double(luma[i + width] - luma[i - width])) / 2
                let p = Point(x: Double(x) / Double(width - 1), y: Double(y) / Double(height - 1))
                if g > 0.1 && points.count < 1500 { points.append(p) }
                if p.x < 0.15 || p.x > 0.85 || p.y < 0.15 || p.y > 0.85 { ring += g > 0.1 ? 1 : 0; ringCount += 1 }
                else { inner += g > 0.1 ? 1 : 0; innerCount += 1 }
            }
        }
        let trig = (0..<angles).map { (cos(Double($0) * .pi / Double(angles)), sin(Double($0) * .pi / Double(angles))) }
        var votes = [Int](repeating: 0, count: angles * buckets)
        for p in points { for a in 0..<angles {
            let rho = p.x * trig[a].0 + p.y * trig[a].1
            let bucket = Int(((rho + 1.44) / step).rounded())
            if (0..<buckets).contains(bucket) { votes[a * buckets + bucket] += 1 }
        } }
        let indices = votes.indices.filter { votes[$0] >= max(10, min(width, height) / 8) }.sorted { votes[$0] > votes[$1] }
        var chosen: [(Int, Int)] = [], lines: [LineSegment] = []
        for index in indices {
            let a = index / buckets, b = index % buckets
            guard !chosen.contains(where: { min(abs($0.0 - a), angles - abs($0.0 - a)) <= 1 && abs($0.1 - b) <= 3 }) else { continue }
            let nx = trig[a].0, ny = trig[a].1, rho = Double(b) * step - 1.44
            var hits: [Point] = []
            if abs(ny) > 0.0001 { for x in [0.0, 1.0] { let y = (rho - nx * x) / ny; if (0...1).contains(y) { hits.append(Point(x: x, y: y)) } } }
            if abs(nx) > 0.0001 { for y in [0.0, 1.0] { let x = (rho - ny * y) / nx; if (0...1).contains(x) { hits.append(Point(x: x, y: y)) } } }
            guard let start = hits.first, let end = hits.max(by: { start.distance(to: $0) < start.distance(to: $1) }), start.distance(to: end) > 0.3 else { continue }
            lines.append(LineSegment(start: start, end: end, confidence: Double(votes[index]) / Double(max(width, height) / 2)))
            chosen.append((a,b)); if lines.count >= 10 { break }
        }
        var best: Point?, bestConfidence = 0.0
        for i in lines.indices { for j in lines.indices where j > i {
            let a = lines[i], b = lines[j]
            let ax = a.end.x - a.start.x, ay = a.end.y - a.start.y, bx = b.end.x - b.start.x, by = b.end.y - b.start.y
            let determinant = ax * by - ay * bx
            guard abs(determinant) > 0.25 else { continue }
            let t = ((b.start.x - a.start.x) * by - (b.start.y - a.start.y) * bx) / determinant
            let p = Point(x: a.start.x + t * ax, y: a.start.y + t * ay)
            guard (0.05...0.95).contains(p.x), (0.05...0.95).contains(p.y) else { continue }
            let c = min(a.confidence,b.confidence) * (subject.map { unit(1 - $0.center.distance(to: p)) } ?? 0.7)
            if c > bestConfidence { best = p; bestConfidence = c }
        } }
        let verticals = lines.filter { abs($0.end.y - $0.start.y) > 0.6 && abs($0.end.x - $0.start.x) < 0.25 }
        let tilt = verticals.isEmpty ? nil : verticals.map { atan2($0.end.x - $0.start.x, $0.end.y - $0.start.y) }.reduce(0,+) / Double(verticals.count)
        let risk = subject.map { box in verticals.filter { $0.distance(to: box.center) < box.width * 0.25 }.map(\.confidence).max() ?? 0 } ?? 0
        let framing = unit((ring / max(1,ringCount) - inner / max(1,innerCount)) * 3)
        return SceneStructureMetrics(lines: lines, convergence: best, convergenceConfidence: bestConfidence,
            framingEvidence: framing, intersectionRisk: risk, verticalTilt: tilt)
    }
    public static func groupCorrection(_ subjects: [SubjectObservation]) -> String? {
        let people = subjects.filter { ($0.kind == .person || $0.kind == .face) && $0.confidence >= 0.7 }
        guard people.count >= 2 else { return nil }
        for i in people.indices { for j in people.indices where j > i {
            if people[i].region.overlap(people[j].region) > 0.15 { return "Leave a little space so every person is visible" }
        } }
        if people.contains(where: { $0.region.x < 0.015 || $0.region.x + $0.region.width > 0.985 }) { return "Step backward to leave room around the group" }
        return nil
    }
}

public struct ExpressionConfirmation: Sendable {
    private var since: TimeInterval?
    public init() {}
    public mutating func update(subjects: [SubjectObservation], trigger: CaptureTrigger, now: TimeInterval) -> Bool {
        let people = subjects.filter { $0.kind == .person || $0.kind == .face }
        let valid = !people.isEmpty && people.allSatisfy {
            guard let e = $0.expression, e.confidence >= 0.7, e.eyesOpen else { return false }
            return trigger != .smile || e.smiling
        } && (trigger != .groupReady || people.count >= 2)
        guard valid else { since = nil; return false }
        if since == nil { since = now }
        return now - (since ?? now) >= 0.7
    }
}
