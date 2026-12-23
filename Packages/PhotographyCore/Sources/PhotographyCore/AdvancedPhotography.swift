import Foundation

public enum PoseTemplate: String, CaseIterable, Identifiable, Sendable {
    case headshot, casual, fullBody, cinematic, travel, coupleStanding, coupleWalking, group, sitting, fitness, fashion, tripod
    public var id: String { rawValue }
    public var instruction: String {
        switch self {
        case .headshot: return "Turn your shoulders slightly and look toward the camera."
        case .casual: return "Relax your shoulders and let your hands rest naturally."
        case .fullBody: return "Shift your weight onto one foot and leave space around your feet."
        case .cinematic: return "Turn toward the light and look just past the camera."
        case .travel: return "Stand beside the scene and leave room for your surroundings."
        case .coupleStanding: return "Stand close together and turn slightly toward each other."
        case .coupleWalking: return "Walk slowly together and look toward each other."
        case .group: return "Arrange in a shallow arc so every face is visible."
        case .sitting: return "Sit forward comfortably and relax your hands."
        case .fitness: return "Use a balanced stance and keep your shoulders relaxed."
        case .fashion: return "Angle your shoulders and leave a little space between your arms and torso."
        case .tripod: return "Stand on your mark, face the camera and hold your pose."
        }
    }
}
public enum PoseDirectorService {
    public static func correction(subject: SubjectObservation?, template: PoseTemplate) -> String? {
        guard let subject, subject.confidence >= 0.7,
              let left = subject.landmarks["leftShoulder"], let right = subject.landmarks["rightShoulder"] else { return nil }
        if abs(left.y - right.y) > 0.09 { return "Relax and level your shoulders" }
        if template == .fullBody, subject.region.y + subject.region.height > 0.97 { return "Leave space below your feet" }
        return nil
    }
}

public enum ReferencePhotographyEngine {
    public static func compatibleAspect(_ reference: ReferencePhotoTemplate, frame: FrameAnalysis) -> Bool {
        guard reference.aspect > 0,frame.width > 0,frame.height > 0 else { return false }
        return abs(log(reference.aspect/(Double(frame.width)/Double(frame.height)))) < 0.12
    }
    /// Missing features are omitted, not filled with invented matches.
    public static func similarity(_ ref: ReferencePhotoTemplate, frame: FrameAnalysis, mode: ReferenceMode) -> Double? {
        var terms: [(Double, Double)] = []
        if (mode == .composition || mode == .framing) && !compatibleAspect(ref,frame:frame) { return nil }
        if compatibleAspect(ref,frame:frame), let a = ref.subject, let b = frame.primary?.region {
            if mode == .composition || mode == .combined { terms.append((unit(1 - a.center.distance(to: b.center) / 0.7), 0.35)) }
            if mode == .framing || mode == .combined {
                terms.append((unit(1 - abs(a.width - b.width) - abs(a.height - b.height)), 0.2))
            }
        }
        if mode == .pose || mode == .combined, let subject = frame.primary, !ref.landmarks.isEmpty {
            // Normalize skeletons within each subject box for translation/scale invariance.
            if let r = ref.subject, r.width > 0, r.height > 0, subject.region.width > 0, subject.region.height > 0 {
                let distances = ref.landmarks.compactMap { name, a -> Double? in
                    guard let b = subject.landmarks[name] else { return nil }
                    let na = Point(x: (a.x - r.x) / r.width, y: (a.y - r.y) / r.height)
                    let nb = Point(x: (b.x - subject.region.x) / subject.region.width, y: (b.y - subject.region.y) / subject.region.height)
                    return na.distance(to: nb)
                }
                if distances.count >= 4 { terms.append((unit(1 - distances.reduce(0, +) / Double(distances.count)), 0.25)) }
            }
        }
        if (mode == .color || mode == .combined), ref.palette.count == 3 {
            let m = frame.measurements
            let distance = zip(ref.palette, [m.red, m.green, m.blue]).reduce(0) { $0 + abs($1.0 - $1.1) } / 3
            terms.append((unit(1 - distance), 0.1))
            terms.append((unit(1 - abs(ref.lighting - m.lighting.mean)), 0.1))
        }
        let total = terms.reduce(0) { $0 + $1.1 }
        if mode == .visual { return frame.featureDistance.map { exp(-max(0,$0)) } }
        if mode == .combined, let distance = frame.featureDistance {
            let measured = terms.reduce(0) { $0 + $1.0 * $1.1 }
            return (measured + exp(-max(0,distance)) * 0.15) / (total + 0.15)
        }
        return total > 0 ? terms.reduce(0) { $0 + $1.0 * $1.1 } / total : nil
    }
}

public struct AngleFinderEngine: Sendable {
    public private(set) var candidates: [AngleCandidate] = []
    private var lastSample: TimeInterval = -.infinity
    public init() {}
    public mutating func reset() { candidates = []; lastSample = -.infinity }
    @discardableResult public mutating func observe(frame: FrameAnalysis, quality: PhotoQualityScore) -> AngleCandidate? {
        guard let motion = frame.stability, motion.score > 0.5, quality.confidence > 0.6,
              frame.timestamp - lastSample >= 0.6 else { return nil }
        lastSample = frame.timestamp
        var c = AngleCandidate(yaw: motion.yaw, pitch: motion.pitch, quality: quality.value, timestamp: frame.timestamp)
        c.spatial = frame.spatial
        if candidates.count >= 24 { candidates.removeFirst() }
        candidates.append(c); return c
    }
    public var best: AngleCandidate? { candidates.max { $0.quality < $1.quality } }
    public func returnInstruction(yaw: Double, pitch: Double) -> String? {
        guard let best else { return nil }
        let delta = PreviewGeometry.wrappedAngle(best.yaw - yaw)
        if abs(delta) > 0.07 { return delta > 0 ? "Rotate toward the sampled view on the left" : "Rotate toward the sampled view on the right" }
        if abs(best.pitch - pitch) > 0.07 { return best.pitch > pitch ? "Tilt upward toward the sampled view" : "Tilt downward toward the sampled view" }
        return "Orientation matches the sampled view; compare the framing overlay"
    }
}

public enum PhotoshootTheme: String, CaseIterable, Identifiable, Sendable {
    case cinematic, professional, travel, casual, fashion, couple, group, social, nature, product, food, monochrome
    public var id: String { rawValue }
}
public enum PhotoshootDirector {
    public static func plan(_ theme: PhotoshootTheme) -> [PhotoshootStep] {
        let scene: PhotographyMode
        switch theme {
        case .couple: scene = .couple; case .group: scene = .group; case .nature: scene = .landscape
        case .product: scene = .product; case .food: scene = .food; case .professional: scene = .headshot
        default: scene = .portrait
        }
        let human = scene.expectsPeople
        var steps = [
            PhotoshootStep(title: "Set the scene", instruction: "Make a wide frame with space for the surroundings.",
                pose: human ? "Stand to one side and relax your shoulders." : "Keep the main subject away from the edges.", mode: scene, composition: .thirds),
            PhotoshootStep(title: "The signature", instruction: "Move closer for a clear, balanced view.",
                pose: human ? "Turn slightly toward the light." : "Choose the clearest side of the subject.", mode: scene, composition: .centered),
            PhotoshootStep(title: "A new perspective", instruction: "Try a lower viewpoint while keeping vertical lines straight.",
                pose: human ? "Keep your hands relaxed and shift your weight." : "Avoid a distracting background.", mode: scene, composition: .golden),
            PhotoshootStep(title: "The detail", instruction: "Move closer to a meaningful detail; keep focus steady.",
                pose: human ? "Look just past the camera." : "Use natural light to reveal texture.", mode: scene, composition: .negativeSpace),
            PhotoshootStep(title: "A quiet moment", instruction: "Use a different background and leave breathing room.",
                pose: human ? "Take a breath and hold a comfortable pose." : "Simplify the frame around your subject.", mode: scene, composition: .thirds),
            PhotoshootStep(title: "Your creative frame", instruction: "Use a doorway, branches or foreground to frame the subject.",
                pose: human ? "Choose the pose you liked most." : "Keep the main detail clearly visible.", mode: scene, composition: .centered)
        ]
        let instructions = ThemeShotGuidance.instructions(theme)
        for index in steps.indices { steps[index].instruction = instructions[index] }
        return steps
    }
}

public struct PreferenceStatistic: Codable, Sendable {
    public var count: Int = 0
    public var mean: Double = 0
    public init() {}
    public mutating func add(_ value: Double) {
        guard value.isFinite else { return }
        // Bounded effective history permits preferences to evolve.
        count = min(1000, count + 1); mean += (value - mean) / Double(count)
    }
}
public struct PhotographyPreferenceEngine: Codable, Sendable {
    public var choices: [String: Int] = [:]
    public var statistics: [String: PreferenceStatistic] = [:]
    public init() {}
    public mutating func record(choice: String, value: Double? = nil) {
        choices[choice, default: 0] = min(1_000_000, choices[choice, default: 0] + 1)
        if let value { statistics[choice, default: PreferenceStatistic()].add(value) }
    }
    public func favorite(prefix: String) -> String? {
        choices.filter { $0.key.hasPrefix(prefix) }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.first?.key
    }
}
