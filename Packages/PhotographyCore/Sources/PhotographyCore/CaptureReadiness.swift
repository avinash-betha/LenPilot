import Foundation

public enum AnalysisLimits {
    /// Source-image age, not inference completion time. Expired observations never authorize capture.
    public static let maxObservationAge: Double = 0.8
}

public enum CaptureReadiness {
    public static func permitsWholeScene(_ mode: PhotographyMode) -> Bool {
        [.landscape, .nature, .beach, .sunset, .architecture, .indoor, .outdoor, .night, .street].contains(mode)
    }

    /// The quality estimate remains unchanged. Balanced capture checks measured essentials;
    /// the optional score target also requires the user's selected aesthetic score.
    public static func waitingReason(now: TimeInterval, frame: FrameAnalysis?, score: PhotoQualityScore?, policy: CapturePolicy) -> String? {
        let p = policy.validated()
        guard let f = frame, let score else { return "Waiting for camera measurements" }
        let elapsed = now - f.timestamp
        guard elapsed.isFinite, elapsed >= 0, elapsed <= p.maxFrameAge else { return "Waiting for a fresh camera frame" }
        if let blocker = score.blockers.first { return blocker }
        if f.selectedID != nil && f.primary == nil { return "Selected subject is not visible" }
        guard let stability = f.stability else { return "Stability measurement unavailable" }
        if stability.score < p.stability { return "Hold steady" }
        if (f.primary != nil || f.scene.mode.expectsPeople),
           !f.observationAge.isFinite || f.observationAge + elapsed >= AnalysisLimits.maxObservationAge {
            return "Vision observations are stale"
        }
        if p.goal == .qualityTarget {
            if score.confidence < p.confidence { return "Waiting for more reliable quality measurements" }
            if score.value < p.threshold { return "Quality score is below your target; adjust framing or choose Clear & steady in Settings" }
            return nil
        }
        guard f.primary != nil || permitsWholeScene(f.scene.mode) else { return "Frame a subject or choose a scene mode" }
        if let subject = f.primary, subject.confidence < p.confidence { return "Waiting for a reliable subject detection" }
        var required = ["Lighting", "Focus", "Stability"]
        if f.primary != nil { required += ["Visibility", "Composition"] }
        let metrics = required.compactMap { name in score.metrics.first { $0.name == name } }
        guard metrics.count == required.count else { return "Waiting for camera measurements" }
        let weight = metrics.reduce(0) { $0 + $1.weight }
        guard weight > 0, metrics.reduce(0, { $0 + $1.confidence * $1.weight }) / weight >= p.confidence else {
            return "Waiting for more reliable quality measurements"
        }
        if f.focusAdjusting { return "Focus is adjusting" }
        if f.measurements.sharpness < 0.2 { return "Insufficient visible detail to confirm focus" }
        if f.measurements.lighting.score < 0.45 || f.measurements.lighting.backlit { return "Turn the subject toward the light" }
        if let composition = metrics.first(where: { $0.name == "Composition" }), composition.value < 0.35 {
            return "Bring the subject closer to the composition target" }
        return nil
    }
}

public enum HorizonEvidence {
    /// Gravity projected onto the screen; undefined when the phone points nearly straight up/down.
    /// Wrap to the nearest portrait/landscape orientation, without using attitude.roll as a level.
    public static func level(gravityX: Double, gravityY: Double) -> Double? {
        guard gravityX.isFinite, gravityY.isFinite, hypot(gravityX, gravityY) > 0.35 else { return nil }
        let angle = atan2(gravityX, -gravityY)
        return atan2(sin(angle * 4), cos(angle * 4)) / 4
    }
    public static func confirmedAngle(_ frame: FrameAnalysis) -> Double? {
        guard [.landscape, .nature, .beach, .sunset].contains(frame.scene.mode),
              frame.observationAge < AnalysisLimits.maxObservationAge,
              let angle = frame.horizon, angle.isFinite, (frame.horizonConfidence ?? 0) >= 0.8,
              let stability = frame.stability, stability.score >= 0.8, let level = stability.levelRoll,
              abs(abs(angle) - abs(level)) < 0.04 else { return nil }
        return angle
    }
}
