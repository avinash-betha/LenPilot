import SwiftUI
import PhotographyCore

struct CameraOverlays: View {
    let model: CameraViewModel
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if model.settings.values.grid {
                Path { p in
                    for fraction in [1.0/3, 2.0/3] {
                        p.move(to: CGPoint(x: size.width * fraction, y: 0)); p.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
                        p.move(to: CGPoint(x: 0, y: size.height * fraction)); p.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
                    }
                }.stroke(.white.opacity(0.23), lineWidth: 0.5)
            }
            if let f = model.frame {
                let imageSize = Point(x: Double(f.width), y: Double(f.height)), viewSize = Point(x: size.width, y: size.height)
                if model.settings.values.composition == .leadingLines, let structure = f.structure {
                    Path { path in
                        for line in structure.lines where line.confidence > 0.55 {
                            let a = PreviewGeometry.display(line.start,image:imageSize,view:viewSize,mirrored:model.capabilities.front)
                            let b = PreviewGeometry.display(line.end,image:imageSize,view:viewSize,mirrored:model.capabilities.front)
                            path.move(to:CGPoint(x:a.x,y:a.y)); path.addLine(to:CGPoint(x:b.x,y:b.y))
                        }
                    }.stroke(Color.lpAmber.opacity(0.5),lineWidth:1)
                }
                ForEach(f.subjects) { subject in
                    let top = PreviewGeometry.display(Point(x: subject.region.x, y: subject.region.y), image: imageSize, view: viewSize, mirrored: model.capabilities.front)
                    let bottom = PreviewGeometry.display(Point(x: subject.region.x + subject.region.width, y: subject.region.y + subject.region.height), image: imageSize, view: viewSize, mirrored: model.capabilities.front)
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(subject.id == f.primary?.id ? Color.lpGreen : .white.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: subject.kind == .salient ? [5, 5] : []))
                        .frame(width: abs(bottom.x - top.x), height: abs(bottom.y - top.y))
                        .position(x: (bottom.x + top.x) / 2, y: (bottom.y + top.y) / 2)
                    if model.poseEnabled { skeleton(subject.landmarks, image: imageSize, view: viewSize).stroke(Color.lpGreen.opacity(0.7), lineWidth: 2) }
                }
                if let template = model.reference, ReferencePhotographyEngine.compatibleAspect(template,frame:f), let subject = template.subject {
                    let center = PreviewGeometry.display(subject.center, image: imageSize, view: viewSize, mirrored: model.capabilities.front)
                    Image(systemName: "scope").font(.system(size: 30, weight: .ultraLight)).foregroundStyle(Color.lpAmber).position(x: center.x, y: center.y)
                    skeleton(template.landmarks, image: imageSize, view: viewSize).stroke(Color.lpAmber, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                }
                if let horizon = HorizonEvidence.confirmedAngle(f) {
                    HStack(spacing: 6) {
                        Image(systemName: abs(horizon) < 0.035 ? "checkmark" : "level")
                        Text(String(format: "%.1f°", horizon * 180 / .pi)).monospacedDigit()
                    }
                    .font(.caption).padding(8).background(.black.opacity(0.5), in: Capsule())
                    .position(x: size.width / 2, y: size.height * 0.7)
                }
            }
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
    private func skeleton(_ joints: [String: Point], image: Point, view: Point) -> Path {
        let bones = [("neck", "leftShoulder"), ("neck", "rightShoulder"), ("leftShoulder", "leftElbow"),
            ("leftElbow", "leftWrist"), ("rightShoulder", "rightElbow"), ("rightElbow", "rightWrist"),
            ("neck", "root"), ("root", "leftHip"), ("root", "rightHip"), ("leftHip", "leftKnee"),
            ("leftKnee", "leftAnkle"), ("rightHip", "rightKnee"), ("rightKnee", "rightAnkle")]
        return Path { p in
            for (a, b) in bones {
                guard let first = joints[a], let second = joints[b] else { continue }
                let start = PreviewGeometry.display(first, image: image, view: view, mirrored: model.capabilities.front)
                let end = PreviewGeometry.display(second, image: image, view: view, mirrored: model.capabilities.front)
                p.move(to: CGPoint(x: start.x, y: start.y)); p.addLine(to: CGPoint(x: end.x, y: end.y))
            }
        }
    }
}
