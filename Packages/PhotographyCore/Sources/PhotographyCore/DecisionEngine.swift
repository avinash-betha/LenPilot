import Foundation

public enum PhotoQualityEngine {
    public static func aggregate(_ metrics: [QualityMetric], expectedWeight: Double = 1,
                                 blockers: [String] = []) -> PhotoQualityScore {
        let valid = metrics.filter { $0.weight > 0 && $0.confidence > 0 }
        let total = valid.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return PhotoQualityScore(value: 0, confidence: 0, metrics: [], blockers: blockers + ["Measurements unavailable"]) }
        let weightedConfidence = valid.reduce(0) { $0 + $1.confidence * $1.weight } / total
        return PhotoQualityScore(value: valid.reduce(0) { $0 + $1.value * $1.weight } / total * 100,
            confidence: weightedConfidence * min(1, total / max(0.001, expectedWeight)), metrics: valid, blockers: blockers)
    }

    public static func evaluate(_ frame: FrameAnalysis, style: CompositionStyle) -> PhotoQualityScore {
        let c = CompositionAnalyzer.analyze(frame, style: style), m = frame.measurements
        var metrics = [QualityMetric("Lighting", value: m.lighting.score, confidence: 0.85, weight: 0.2),
            QualityMetric("Focus", value: frame.focusAdjusting ? 0.2 : m.sharpness, confidence: 0.65, weight: 0.2)]
        var blockers: [String] = []
        if c.confidence > 0 { metrics.append(QualityMetric("Composition", value: c.score, confidence: c.confidence, weight: 0.2)) }
        if let s = frame.stability { metrics.append(QualityMetric("Stability", value: s.score, confidence: 0.9, weight: 0.1)) }
        if let subject = frame.primary {
            metrics.append(QualityMetric("Visibility", value: c.criticalCrop ? 0.4 : 1, confidence: subject.confidence, weight: 0.1))
            if let edges = m.backgroundEdges {
                metrics.append(QualityMetric("Background", value: 1 - unit(edges * 3), confidence: 0.55, weight: 0.1))
            }
            if let faceQuality = subject.faceQuality, frame.scene.mode.expectsPeople {
                metrics.append(QualityMetric("Readiness", value: faceQuality, confidence: 0.8, weight: 0.1))
            }
        }
        if frame.focusAdjusting { blockers.append("Focus is adjusting") }
        if m.sharpness < 0.2 { blockers.append("Insufficient visible detail to confirm focus") }
        if m.lighting.mean < 0.08 || m.lighting.highlights > 0.2 { blockers.append("Extreme exposure") }
        if c.criticalCrop { blockers.append("Subject reaches the frame edge") }
        if frame.scene.mode.expectsPeople && !frame.subjects.contains(where: { $0.kind == .person || $0.kind == .face }) {
            blockers.append("Person not detected")
        }
        if !frame.scene.mode.allowsMotion, (frame.stability?.subjectSpeed ?? 0) > 0.12 { blockers.append("Subject is moving") }
        if frame.stability == nil { blockers.append("Stability measurement unavailable") }
        if frame.observationAge > 0.5 && (frame.primary != nil || frame.scene.mode.expectsPeople) { blockers.append("Vision observations are stale") }
        if c.confidence == 0 { blockers.append("Composition measurement unavailable") }
        if frame.scene.mode == .group && frame.subjects.filter({ $0.kind == .person || $0.kind == .face }).count < 2 {
            blockers.append("Group not detected")
        }
        if frame.scene.mode == .group || frame.scene.mode == .couple {
            let people = frame.subjects.filter { $0.kind == .person || $0.kind == .face }
            if people.count < 2 || people.contains(where: { ($0.faceQuality ?? 0) < 0.55 }) {
                blockers.append("Wait until every visible face has a reliable readiness measurement")
            }
        }
        // Non-portrait scenes do not require facial-readiness metrics.
        let expected = frame.scene.mode.expectsPeople ? 1.0 : (frame.primary == nil ? 0.7 : 0.9)
        return aggregate(metrics, expectedWeight: expected, blockers: blockers)
    }
}

public struct PhotographyDecisionEngine: Sendable {
    private var current: GuidanceRecommendation?
    private var pending: GuidanceType?
    private var pendingSince: TimeInterval = 0
    private var changed: TimeInterval = 0
    public init() {}
    public mutating func reset() { self = Self() }

    public mutating func decide(_ frame: FrameAnalysis, style: CompositionStyle,
                                mirrored: Bool = false, pose: String? = nil) -> GuidanceRecommendation {
        let now = frame.timestamp, c = CompositionAnalyzer.analyze(frame, style: style)
        let quality = PhotoQualityEngine.evaluate(frame, style: style)
        var candidates: [GuidanceRecommendation] = []
        func add(_ type: GuidanceType, _ priority: Int, _ confidence: Double, _ text: String, _ reason: String,
                 _ metric: String, _ direction: Point? = nil, _ magnitude: Double = 0) {
            candidates.append(GuidanceRecommendation(type: type, priority: priority, confidence: confidence,
                instruction: text, reason: reason, direction: direction, magnitude: magnitude,
                metric: metric, expires: now + 1.2))
        }
        if let s = frame.stability, s.score < 0.55 {
            add(.steady, 100, 0.9, "Hold steady", "Device motion can soften this photograph.", "Stability")
        }
        if !frame.scene.mode.allowsMotion, (frame.stability?.subjectSpeed ?? 0) > 0.12 {
            add(.subjectStill, 95, 0.8, "Wait for the subject to settle", "The subject is moving across the frame.", "Motion")
        }
        let l = frame.measurements.lighting
        if l.backlit { add(.light, 90, 0.8, "Turn the subject toward the light", "The background is brighter than the subject.", "Lighting") }
        else if l.mean < 0.15 { add(.light, 90, 0.8, "Find more light and hold steady", "Low light increases noise and blur risk.", "Lighting") }
        else if l.highlights > 0.12 { add(.light, 85, 0.85, "Reframe away from bright highlights", "Bright areas are losing detail.", "Lighting") }
        if c.criticalCrop { add(.backward, 85, c.confidence, "Step backward", "Leave space around the whole subject.", "Visibility") }
        if let angle = frame.horizon, abs(angle) > 0.035 {
            add(angle > 0 ? .counterclockwise : .clockwise, 75, 0.75, "Straighten the horizon",
                "A detected horizontal line is tilted.", "Horizon", nil, abs(angle))
        }
        if let offset = c.offset, c.confidence >= 0.65 {
            // Camera pan moves a stationary subject opposite the pan in an unmirrored rear preview.
            let dx = mirrored ? -offset.x : offset.x
            if abs(dx) > 0.065 {
                add(dx > 0 ? .right : .left, 65, c.confidence,
                    dx > 0 ? "Aim the camera right" : "Aim the camera left",
                    "Align the subject with the selected composition target.", "Composition", Point(x: dx > 0 ? 1 : -1, y: 0), abs(dx))
            } else if abs(offset.y) > 0.07 {
                add(offset.y > 0 ? .down : .up, 65, c.confidence,
                    offset.y > 0 ? "Aim the camera downward" : "Aim the camera upward",
                    "Align the subject vertically with the target.", "Composition", Point(x: 0, y: offset.y > 0 ? 1 : -1), abs(offset.y))
            }
        }
        if let edge = frame.measurements.backgroundEdges, edge > 0.32 {
            add(.background, 45, 0.6, "Try a simpler background", "Many visible edges surround the subject.", "Background")
        }
        if let pose { add(.pose, 55, 0.75, pose, "Based on visible body landmarks.", "Pose") }
        if quality.ready { add(.ready, 10, quality.confidence, "Ready to capture", "Available measurements support a photograph.", "Quality") }
        else { add(.unknown, 0, 1, "Choose your frame", quality.blockers.first ?? "Keep adjusting your composition.", "Quality") }
        let proposed = candidates.filter { $0.confidence >= 0.55 }.max { $0.priority < $1.priority } ?? candidates[candidates.count - 1]
        guard var old = current, old.expires > now else { current = proposed; changed = now; return proposed }
        if proposed.id == old.id { old.expires = now + 1.2; current = old; pending = nil; return old }
        if pending != proposed.type { pending = proposed.type; pendingSince = now }
        // Urgent blockers win immediately; ordinary recommendations must remain consistent.
        if proposed.priority >= 90 || (now - pendingSince >= 0.35 && now - changed >= 0.8) {
            current = proposed; changed = now; pending = nil; return proposed
        }
        return old
    }
}

public struct SceneStabilizer: Sendable {
    private var current = SceneClassification()
    private var pending: PhotographyMode = .generic
    private var count = 0
    public init() {}
    public mutating func update(_ scene: SceneClassification) -> SceneClassification {
        guard scene.confidence >= 0.5 else { return current }
        if pending == scene.mode { count += 1 } else { pending = scene.mode; count = 1 }
        if count >= 3 || current.confidence == 0 { current = scene }
        return current
    }
}

public struct TemporalQualityFilter: Sendable {
    private var value: Double?
    private var lastTime: TimeInterval = 0
    public init() {}
    public mutating func update(_ score: PhotoQualityScore, at time: TimeInterval) -> PhotoQualityScore {
        var result = score
        if let old = value, time >= lastTime, time - lastTime < 1 {
            let alpha = 1 - exp(-(time - lastTime) / 0.25)
            result.value = old + alpha * (score.value - old)
        }
        value = result.value; lastTime = time
        return result
    }
}

public struct SubjectTrackingService: Sendable {
    private var previous: [SubjectObservation] = []
    private var missed: [UUID: Int] = [:]
    public private(set) var selectedID: UUID?
    public init() {}
    public mutating func reset() { previous = []; missed = [:]; selectedID = nil }
    public mutating func select(at p: Point) {
        selectedID = previous.filter { $0.region.contains(p) }.min { $0.region.area < $1.region.area }?.id
    }
    public mutating func update(_ observations: [SubjectObservation]) -> [SubjectObservation] {
        var used = Set<UUID>()
        let result = observations.map { observation -> SubjectObservation in
            var o = observation
            if let match = previous.filter({ $0.kind == o.kind && !used.contains($0.id) })
                .max(by: { $0.region.overlap(o.region) < $1.region.overlap(o.region) }), match.region.overlap(o.region) > 0.18 {
                o.id = match.id; used.insert(match.id)
            }
            return o
        }
        let activeIDs = Set(result.map(\.id))
        let retained = previous.filter { !activeIDs.contains($0.id) }.filter {
            missed[$0.id, default: 0] += 1
            return missed[$0.id, default: 0] <= 10
        }
        for id in activeIDs { missed[id] = 0 }
        previous = result + retained
        missed = missed.filter { key, _ in previous.contains { $0.id == key } }
        // Keep the selected identifier while missing; never silently select a different person.
        return result
    }
}
