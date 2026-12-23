import Foundation

public enum CaptureState: String, Codable, Sendable {
    case idle, analyzing, guiding, ready, countdown, capturing, processing, completed, cooldown, cancelled, error
}
public struct CapturePolicy: Codable, Sendable {
    public var threshold: Double = 85
    public var confidence: Double = 0.7
    public var stability: Double = 0.8
    public var stableDuration: Double = 0.7
    public var countdown: Double = 1
    public var cooldown: Double = 3
    public var maxFrameAge: Double = 0.4
    public init() {}
    public func validated() -> Self {
        var p = self
        p.threshold = bounded(threshold, 50...100); p.confidence = bounded(confidence, 0.5...1)
        p.stability = bounded(stability, 0.5...1); p.stableDuration = bounded(stableDuration, 0.3...5)
        p.countdown = bounded(countdown, 0...10); p.cooldown = bounded(cooldown, 1...30)
        p.maxFrameAge = bounded(maxFrameAge, 0.1...0.8)
        return p
    }
}

/// Mutated only by its owning actor (MainActor in the app). Time is injected for deterministic tests.
public struct AutoCaptureController: Sendable {
    public private(set) var state: CaptureState = .idle
    public private(set) var deadline: TimeInterval?
    private var stableSince: TimeInterval?
    private var completedAt: TimeInterval?
    private var enabled = false
    public var policy = CapturePolicy()
    public init() {}
    public mutating func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        if ![.capturing, .processing].contains(state) { state = enabled ? .analyzing : .idle; deadline = nil; stableSince = nil }
    }
    public mutating func cancel() {
        enabled = false; deadline = nil; stableSince = nil
        if ![.capturing, .processing].contains(state) { state = .cancelled }
    }
    public mutating func beginManual(active: Bool) -> Bool {
        guard active, ![.capturing, .processing].contains(state) else { return false }
        state = .capturing; deadline = nil; stableSince = nil; return true
    }
    public mutating func processing() { if state == .capturing { state = .processing } }
    public mutating func complete(at now: TimeInterval) { state = .completed; completedAt = now; stableSince = nil }
    public mutating func fail(at now: TimeInterval) { state = .error; completedAt = now; deadline = nil; stableSince = nil }
    /// Returns true exactly once at the capture transition. Rechecks freshness during countdown.
    public mutating func update(now: TimeInterval, active: Bool, frame: FrameAnalysis?, score: PhotoQualityScore?) -> Bool {
        guard ![.capturing, .processing].contains(state) else { return false }
        let p = policy.validated()
        if let completedAt, now - completedAt < p.cooldown { state = .cooldown; return false }
        guard enabled, active else { state = .idle; deadline = nil; stableSince = nil; return false }
        guard let frame, let score, now >= frame.timestamp, now - frame.timestamp <= p.maxFrameAge,
              score.value >= p.threshold, score.confidence >= p.confidence, score.blockers.isEmpty,
              let stability = frame.stability, stability.score >= p.stability else {
            state = .guiding; stableSince = nil; deadline = nil; return false
        }
        if stableSince == nil { stableSince = now; state = .analyzing }
        guard now - (stableSince ?? now) >= p.stableDuration else { return false }
        if deadline == nil { state = .ready; deadline = now + p.countdown }
        guard let deadline else { return false }
        if now < deadline { state = .countdown; return false }
        state = .capturing; self.deadline = nil; return true
    }
}

public struct GestureGate: Sendable {
    private var heldSince: TimeInterval?
    private var firedAt: TimeInterval = -.infinity
    public init() {}
    public mutating func update(visible: Bool, at now: TimeInterval) -> Bool {
        guard visible else { heldSince = nil; return false }
        if heldSince == nil { heldSince = now }
        guard now - (heldSince ?? now) >= 1, now - firedAt >= 5 else { return false }
        firedAt = now; heldSince = nil; return true
    }
}

public enum BestShotSelector {
    public static func ranked(_ scores: [PhotoQualityScore]) -> [Int] {
        scores.indices.sorted {
            let left = scores[$0], right = scores[$1]
            let l = left.value * left.confidence - Double(left.blockers.count) * 5
            let r = right.value * right.confidence - Double(right.blockers.count) * 5
            return l == r ? $0 < $1 : l > r
        }
    }
}
