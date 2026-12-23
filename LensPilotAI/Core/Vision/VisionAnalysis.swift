import AVFoundation
import CoreImage
import Vision
import PhotographyCore

struct VisionSnapshot {
    var subjects: [SubjectObservation] = []
    var scene = SceneClassification()
    var horizon: Double?
    var horizonConfidence: Double?
    var gesture = false
    var timestamp: TimeInterval = 0
    var structure: SceneStructureMetrics?
    var featureDistance: Double?
    var reflectiveSurfaceConfidence: Double?
}

enum VisionAnalysis {
    static func analyze(_ image: CIImage, classify: Bool = true, hands: Bool = true) throws -> VisionSnapshot {
        let people = VNDetectHumanRectanglesRequest(); people.upperBodyOnly = false
        let faces = VNDetectFaceLandmarksRequest()
        let faceQuality = VNDetectFaceCaptureQualityRequest()
        let bodies = VNDetectHumanBodyPoseRequest()
        let horizon = VNDetectHorizonRequest()
        let hand = VNDetectHumanHandPoseRequest(); hand.maximumHandCount = 2
        let animals = VNRecognizeAnimalsRequest()
        let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
        let classification = VNClassifyImageRequest()
        var requests: [VNRequest] = [people, faces, faceQuality, bodies, horizon]
        if hands { requests.append(hand) }
        if classify { requests += [classification, animals, saliency] }
        try VNImageRequestHandler(ciImage: image, orientation: .up, options: [:]).perform(requests)
        var snapshot = VisionSnapshot()
        let bodyPoses = bodies.results ?? []
        let foundFaces = faces.results ?? []
        let faceScores = faceQuality.results ?? []
        let detector = foundFaces.isEmpty ? nil : CIDetector(ofType: CIDetectorTypeFace, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        let expressions = detector?.features(in: image, options: [CIDetectorImageOrientation: 1, CIDetectorSmile: true, CIDetectorEyeBlink: true]) as? [CIFaceFeature] ?? []
        func expression(for face: VNFaceObservation) -> FaceExpression? {
            guard face.confidence > 0.75, face.boundingBox.width * image.extent.width >= 80,
                  let left = face.landmarks?.leftEye, let right = face.landmarks?.rightEye,
                  left.pointCount >= 5, right.pointCount >= 5 else { return nil }
            let match = expressions.first { feature in
                let box = CGRect(x: feature.bounds.minX / image.extent.width, y: feature.bounds.minY / image.extent.height,
                    width: feature.bounds.width / image.extent.width, height: feature.bounds.height / image.extent.height)
                return region(box).overlap(region(face.boundingBox)) > 0.35
            }
            guard let match, match.hasLeftEyePosition, match.hasRightEyePosition, match.hasMouthPosition else { return nil }
            return FaceExpression(smiling: match.hasSmile, eyesOpen: !match.leftEyeClosed && !match.rightEyeClosed, confidence: min(0.8,Double(face.confidence)))
        }
        for human in people.results ?? [] where human.confidence >= 0.55 {
            let box = region(human.boundingBox)
            var subject = SubjectObservation(kind: .person, region: box, confidence: Double(human.confidence))
            if let pose = bodyPoses.first(where: { pose in
                guard let root = try? pose.recognizedPoint(.root), root.confidence > 0.4 else { return false }
                return box.contains(Point(x: root.location.x, y: 1 - root.location.y))
            }) { subject.landmarks = landmarks(pose) }
            if let face = foundFaces.first(where: { box.contains(region($0.boundingBox).center) }) {
                subject.faceQuality = faceScores.first(where: { region($0.boundingBox).overlap(region(face.boundingBox)) > 0.4 })?.faceCaptureQuality.map(Double.init)
                subject.expression = expression(for: face)
            }
            snapshot.subjects.append(subject)
        }
        // Face observations become subjects only if a body box does not already contain that face.
        for face in foundFaces where face.confidence > 0.6 {
            let box = region(face.boundingBox)
            if !snapshot.subjects.contains(where: { $0.region.contains(box.center) }) {
                let quality = faceScores.first(where: { region($0.boundingBox).overlap(box) > 0.4 })?.faceCaptureQuality.map(Double.init)
                var subject = SubjectObservation(kind: .face, region: box, confidence: Double(face.confidence), faceQuality: quality)
                subject.expression = expression(for: face); snapshot.subjects.append(subject)
            }
        }
        if classify {
            for animal in animals.results ?? [] where animal.confidence > 0.65 {
                snapshot.subjects.append(SubjectObservation(kind: .animal, region: region(animal.boundingBox), confidence: Double(animal.confidence)))
            }
            if snapshot.subjects.isEmpty, let object = saliency.results?.first?.salientObjects?.max(by: { $0.confidence < $1.confidence }), object.confidence > 0.5 {
                snapshot.subjects = [SubjectObservation(kind: .salient, region: region(object.boundingBox), confidence: Double(object.confidence))]
            }
            snapshot.scene = classifyScene(classification.results ?? [], subjects: snapshot.subjects)
            snapshot.reflectiveSurfaceConfidence = classification.results?.filter { item in
                item.confidence > 0.7 && ["mirror", "reflection"].contains(where: { item.identifier.lowercased().contains($0) })
            }.map { Double($0.confidence) }.max()
        }
        if let h = horizon.results?.first, h.confidence > 0.6 {
            snapshot.horizon = h.angle; snapshot.horizonConfidence = Double(h.confidence)
        }
        snapshot.gesture = hands && (hand.results ?? []).contains(where: openPalm)
        return snapshot
    }
    static func region(_ rect: CGRect) -> Region {
        PreviewGeometry.fromVision(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }
    static func landmarks(_ pose: VNHumanBodyPoseObservation) -> [String: Point] {
        let joints: [(String, VNHumanBodyPoseObservation.JointName)] = [
            ("nose", .nose), ("neck", .neck), ("root", .root),
            ("leftShoulder", .leftShoulder), ("rightShoulder", .rightShoulder),
            ("leftElbow", .leftElbow), ("rightElbow", .rightElbow),
            ("leftWrist", .leftWrist), ("rightWrist", .rightWrist),
            ("leftHip", .leftHip), ("rightHip", .rightHip),
            ("leftKnee", .leftKnee), ("rightKnee", .rightKnee),
            ("leftAnkle", .leftAnkle), ("rightAnkle", .rightAnkle)]
        return Dictionary(uniqueKeysWithValues: joints.compactMap { name, joint in
            guard let p = try? pose.recognizedPoint(joint), p.confidence >= 0.6 else { return nil }
            return (name, Point(x: p.location.x, y: 1 - p.location.y))
        })
    }
    private static func openPalm(_ hand: VNHumanHandPoseObservation) -> Bool {
        guard hand.confidence > 0.7, let wrist = try? hand.recognizedPoint(.wrist), wrist.confidence > 0.7 else { return false }
        let fingers: [(VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName)] = [
            (.indexTip, .indexPIP), (.middleTip, .middlePIP), (.ringTip, .ringPIP), (.littleTip, .littlePIP)]
        return fingers.allSatisfy { tip, pip in
            guard let t = try? hand.recognizedPoint(tip), let p = try? hand.recognizedPoint(pip), t.confidence > 0.7, p.confidence > 0.7 else { return false }
            let td = hypot(t.location.x - wrist.location.x, t.location.y - wrist.location.y)
            let pd = hypot(p.location.x - wrist.location.x, p.location.y - wrist.location.y)
            return td > pd * 1.2
        }
    }
    private static func classifyScene(_ observations: [VNClassificationObservation], subjects: [SubjectObservation]) -> SceneClassification {
        let humans = subjects.filter { $0.kind == .person || $0.kind == .face }
        if !humans.isEmpty {
            let mode: PhotographyMode = humans.count > 2 ? .group : humans.count == 2 ? .couple : .portrait
            return SceneClassification(mode: mode, confidence: humans.map(\.confidence).min() ?? 0, labels: Array(observations.prefix(4).map(\.identifier)))
        }
        let mapping: [(PhotographyMode, [String])] = [
            (.food, ["food", "meal", "dish", "fruit", "dessert"]), (.pet, ["dog", "cat", "animal"]),
            (.beach, ["beach", "coast", "seashore"]), (.sunset, ["sunset", "sunrise"]),
            (.nature, ["mountain", "forest", "flower", "waterfall"]), (.architecture, ["building", "architecture", "skyscraper"]),
            (.document, ["document", "text", "receipt", "page"]), (.sports, ["sport", "athletic", "soccer"]),
            (.landscape, ["landscape", "valley", "lake", "canyon"]), (.street, ["street", "city", "road"]),
            (.indoor, ["indoor", "room", "interior"]), (.outdoor, ["outdoor", "park", "garden"]),
            (.night, ["night", "moon"]), (.product, ["bottle", "watch", "shoe"])]
        for observation in observations.prefix(8) where observation.confidence >= 0.5 {
            let label = observation.identifier.lowercased()
            if let match = mapping.first(where: { $0.1.contains(where: { label.contains($0) }) }) {
                return SceneClassification(mode: match.0, confidence: Double(observation.confidence), labels: Array(observations.prefix(4).map(\.identifier)))
            }
        }
        return SceneClassification(mode: .generic, confidence: 0, labels: Array(observations.prefix(4).map(\.identifier)))
    }
}
