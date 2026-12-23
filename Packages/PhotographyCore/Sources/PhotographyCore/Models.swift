import Foundation

public func unit(_ value: Double) -> Double { value.isFinite ? min(1, max(0, value)) : 0 }
public func bounded(_ value: Double, _ range: ClosedRange<Double>) -> Double {
    value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : range.lowerBound
}

public struct Point: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public func distance(to other: Point) -> Double { hypot(x - other.x, y - other.y) }
}

/// Normalized coordinates, origin at top left in the upright, unmirrored image.
public struct Region: Codable, Sendable, Equatable {
    public var x: Double; public var y: Double; public var width: Double; public var height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = unit(x); self.y = unit(y)
        self.width = min(unit(width), 1 - self.x); self.height = min(unit(height), 1 - self.y)
    }
    public var center: Point { Point(x: x + width / 2, y: y + height / 2) }
    public var area: Double { width * height }
    public func contains(_ p: Point) -> Bool { p.x >= x && p.x <= x + width && p.y >= y && p.y <= y + height }
    public func overlap(_ other: Region) -> Double {
        let intersection = max(0, min(x + width, other.x + other.width) - max(x, other.x)) *
            max(0, min(y + height, other.y + other.height) - max(y, other.y))
        return intersection / max(0.000001, area + other.area - intersection)
    }
}

public enum PhotographyMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case automatic, portrait, fullBody, couple, group, selfie, headshot, landscape, nature, beach
    case sunset, food, product, architecture, indoor, outdoor, night, pet, sports, street, macro, document, generic
    public var id: String { rawValue }
    public var title: String {
        switch self { case .automatic: return "Auto"; case .fullBody: return "Full body"; default: return rawValue.capitalized }
    }
    public var expectsPeople: Bool { [.portrait, .fullBody, .couple, .group, .selfie, .headshot].contains(self) }
    public var allowsMotion: Bool { self == .sports || self == .street }
}

public enum CompositionStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case thirds, golden, centered, symmetry, negativeSpace, diagonal, leadingLines, naturalFraming
    public var id: String { rawValue }
    public var targetPoints: [Point] {
        switch self {
        case .thirds: return [Point(x: 1/3, y: 1/3), Point(x: 2/3, y: 1/3), Point(x: 1/3, y: 2/3), Point(x: 2/3, y: 2/3)]
        case .golden: return [Point(x: 0.382, y: 0.382), Point(x: 0.618, y: 0.382)]
        case .negativeSpace: return [Point(x: 0.25, y: 0.5), Point(x: 0.75, y: 0.5)]
        case .diagonal: return [Point(x: 1/3, y: 2/3), Point(x: 2/3, y: 1/3)]
        default: return [Point(x: 0.5, y: 0.5)]
        }
    }
}

public enum SubjectKind: String, Codable, Sendable { case person, face, animal, salient }
public struct SubjectObservation: Codable, Sendable, Identifiable {
    public var id: UUID
    public var kind: SubjectKind
    public var region: Region
    public var confidence: Double
    public var faceQuality: Double?
    public var landmarks: [String: Point]
    public var expression: FaceExpression?
    public init(id: UUID = UUID(), kind: SubjectKind, region: Region, confidence: Double,
                faceQuality: Double? = nil, landmarks: [String: Point] = [:]) {
        self.id = id; self.kind = kind; self.region = region; self.confidence = unit(confidence)
        self.faceQuality = faceQuality.map(unit); self.landmarks = landmarks
    }
}

public struct SceneClassification: Codable, Sendable {
    public var mode: PhotographyMode
    public var confidence: Double
    public var labels: [String]
    public init(mode: PhotographyMode = .generic, confidence: Double = 0, labels: [String] = []) {
        self.mode = mode; self.confidence = unit(confidence); self.labels = labels
    }
}

public struct LightingMetrics: Codable, Sendable {
    public var mean: Double
    public var contrast: Double
    public var highlights: Double
    public var shadows: Double
    public var subjectMean: Double?
    public var backgroundMean: Double?
    public var noise: Double
    public var histogram: [Double]
    public var backlit: Bool {
        guard let subjectMean, let backgroundMean else { return false }
        return backgroundMean - subjectMean > 0.28 && subjectMean < 0.35
    }
    public var score: Double {
        let exposure = 1 - min(1, abs(mean - 0.46) / 0.46)
        return unit(exposure * 0.55 + (1 - min(1, highlights * 8)) * 0.25 + (1 - min(1, shadows * 3)) * 0.2)
    }
}

public struct ImageMeasurements: Codable, Sendable {
    public var lighting: LightingMetrics
    public var sharpness: Double
    public var edgeDensity: Double
    public var backgroundEdges: Double?
    public var red: Double; public var green: Double; public var blue: Double
    public var symmetry: Double? = nil
    public var visualBalance: Double? = nil
    public var edgeDistraction: Double? = nil
    public var structure: SceneStructureMetrics? = nil
}

public struct StabilityMetrics: Codable, Sendable {
    public var score: Double
    public var roll: Double
    public var pitch: Double
    public var yaw: Double
    public var angularSpeed: Double
    public var subjectSpeed: Double?
    public var levelRoll: Double? = nil
    public init(score: Double, roll: Double = 0, pitch: Double = 0, yaw: Double = 0,
                angularSpeed: Double = 0, subjectSpeed: Double? = nil) {
        self.score = unit(score); self.roll = roll; self.pitch = pitch; self.yaw = yaw
        self.angularSpeed = angularSpeed; self.subjectSpeed = subjectSpeed
    }
}

public struct FrameAnalysis: Codable, Sendable {
    public var timestamp: TimeInterval
    public var scene: SceneClassification
    public var subjects: [SubjectObservation]
    public var selectedID: UUID?
    public var measurements: ImageMeasurements
    public var stability: StabilityMetrics?
    public var horizon: Double?
    public var horizonConfidence: Double? = nil
    public var gesture: Bool
    public var focusAdjusting: Bool
    public var width: Int; public var height: Int
    public var observationAge: Double = 0
    public var thumbnail: Data? = nil
    public var structure: SceneStructureMetrics? = nil
    public var depth: DepthMetrics? = nil
    public var spatial: SpatialPose? = nil
    public var featureDistance: Double? = nil
    public var primary: SubjectObservation? {
        if let selectedID { return subjects.first(where: { $0.id == selectedID }) }
        return subjects.max(by: {
            $0.region.area * $0.confidence < $1.region.area * $1.confidence
        })
    }
    public init(timestamp: TimeInterval, scene: SceneClassification, subjects: [SubjectObservation],
                selectedID: UUID? = nil, measurements: ImageMeasurements, stability: StabilityMetrics? = nil,
                horizon: Double? = nil, gesture: Bool = false, focusAdjusting: Bool = false, width: Int, height: Int) {
        self.timestamp = timestamp; self.scene = scene; self.subjects = subjects; self.selectedID = selectedID
        self.measurements = measurements; self.stability = stability; self.horizon = horizon
        self.gesture = gesture; self.focusAdjusting = focusAdjusting; self.width = width; self.height = height
    }
}

public struct QualityMetric: Codable, Sendable, Identifiable {
    public var name: String; public var value: Double; public var confidence: Double; public var weight: Double
    public var id: String { name }
    public init(_ name: String, value: Double, confidence: Double, weight: Double) {
        self.name = name; self.value = unit(value); self.confidence = unit(confidence); self.weight = weight.isFinite ? max(0, weight) : 0
    }
}
public struct PhotoQualityScore: Codable, Sendable {
    public var value: Double
    public var confidence: Double
    public var metrics: [QualityMetric]
    public var blockers: [String]
    public var ready: Bool { blockers.isEmpty && value >= 85 && confidence >= 0.7 }
}
public enum GuidanceType: String, Codable, Sendable {
    case left, right, up, down, closer, backward, clockwise, counterclockwise, steady, subjectStill
    case light, background, pose, lens, ready, unknown
    public var symbol: String {
        switch self {
        case .left: return "arrow.left"; case .right: return "arrow.right"
        case .up: return "arrow.up"; case .down: return "arrow.down"
        case .closer: return "arrow.up.left.and.arrow.down.right"
        case .backward: return "arrow.down.right.and.arrow.up.left"
        case .clockwise: return "arrow.clockwise"; case .counterclockwise: return "arrow.counterclockwise"
        case .ready: return "checkmark.circle.fill"; case .light: return "sun.max"
        case .pose: return "figure.stand"; default: return "hand.raised"
        }
    }
}
public struct GuidanceRecommendation: Codable, Sendable, Identifiable {
    public var id: String { type.rawValue + ":" + instruction }
    public var type: GuidanceType
    public var priority: Int
    public var confidence: Double
    public var instruction: String
    public var reason: String
    public var direction: Point?
    public var magnitude: Double
    public var metric: String
    public var expires: TimeInterval
    public init(type: GuidanceType, priority: Int, confidence: Double, instruction: String,
                reason: String, direction: Point? = nil, magnitude: Double = 0, metric: String,
                expires: TimeInterval) {
        self.type = type; self.priority = priority; self.confidence = unit(confidence)
        self.instruction = instruction; self.reason = reason; self.direction = direction
        self.magnitude = magnitude; self.metric = metric; self.expires = expires
    }
}

public enum EnhancementProfile: String, CaseIterable, Codable, Sendable, Identifiable {
    case natural, professional, cinematic, warm, cool, vibrant, portrait, landscape, night, food, monochrome
    public var id: String { rawValue }
}
public struct PhotoAdjustment: Codable, Sendable, Equatable {
    public var profile: EnhancementProfile = .natural
    public var strength: Double = 0.5
    public var exposure: Double = 0
    public var contrast: Double = 1
    public var saturation: Double = 1
    public var highlights: Double = 1
    public var shadows: Double = 0
    public var temperature: Double = 6500
    public var tint: Double = 0
    public var sharpness: Double = 0.25
    public var straighten: Double = 0
    public var cropAspect: Double = 0
    public var blur: Double = 0
    public var correctDocumentPerspective: Bool = false
    public var developRAW: Bool = false
    public var cropRegion: Region? = nil
    public var useNativeDepth: Bool = true
    public init() {}
    public func validated() -> Self {
        var a = self
        a.strength = unit(strength); a.exposure = bounded(exposure, -2...2)
        a.contrast = bounded(contrast, 0.5...1.5); a.saturation = bounded(saturation, 0...1.8)
        a.highlights = unit(highlights); a.shadows = unit(shadows)
        a.temperature = bounded(temperature, 3000...10000); a.tint = bounded(tint, -100...100)
        a.sharpness = bounded(sharpness, 0...0.8); a.straighten = bounded(straighten, -0.2...0.2)
        a.cropAspect = cropAspect.isFinite && cropAspect >= 0.5 && cropAspect <= 2 ? cropAspect : 0
        a.blur = bounded(blur, 0...20)
        if let r = cropRegion {
            let safe = Region(x:r.x,y:r.y,width:r.width,height:r.height)
            a.cropRegion = safe.area > 0.01 && safe.width > 0.02 && safe.height > 0.02 ? safe : nil
        }
        return a
    }
}

public enum CaptureFormat: String, CaseIterable, Codable, Sendable, Identifiable {
    case heif, jpeg, raw, proRAW
    public var id: String { rawValue }
}

public struct DepthMetrics: Codable, Sendable {
    public var subjectMeters: Double?
    public var backgroundMeters: Double?
    public var confidence: Double
    public init(subjectMeters: Double?, backgroundMeters: Double?, confidence: Double) {
        self.subjectMeters = subjectMeters; self.backgroundMeters = backgroundMeters; self.confidence = unit(confidence)
    }
}
public struct ReferencePhotoTemplate: Codable, Sendable {
    public var subject: Region?
    public var landmarks: [String: Point]
    public var lighting: Double
    public var palette: [Double]
    public var aspect: Double
    public init(subject: Region?, landmarks: [String: Point], lighting: Double, palette: [Double], aspect: Double) {
        self.subject = subject; self.landmarks = landmarks; self.lighting = lighting; self.palette = palette; self.aspect = aspect
    }
}
public enum ReferenceMode: String, CaseIterable, Identifiable, Sendable {
    case combined, composition, pose, framing, color, visual
    public var id: String { rawValue }
}
public struct AngleCandidate: Codable, Sendable, Identifiable {
    public var id = UUID()
    public var yaw: Double; public var pitch: Double; public var quality: Double; public var timestamp: TimeInterval
    public var spatial: SpatialPose? = nil
    public init(yaw: Double, pitch: Double, quality: Double, timestamp: TimeInterval) {
        self.yaw = yaw; self.pitch = pitch; self.quality = quality; self.timestamp = timestamp
    }
}

public struct PhotoshootStep: Codable, Sendable, Identifiable {
    public var id = UUID()
    public var title: String; public var instruction: String; public var pose: String
    public var mode: PhotographyMode; public var composition: CompositionStyle
    public var completed = false
    public init(title: String, instruction: String, pose: String, mode: PhotographyMode, composition: CompositionStyle) {
        self.title = title; self.instruction = instruction; self.pose = pose; self.mode = mode; self.composition = composition
    }
}
