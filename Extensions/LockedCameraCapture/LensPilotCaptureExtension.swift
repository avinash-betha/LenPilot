import AVFoundation
import AVKit
import LockedCameraCapture
import Observation
import SwiftUI
import PhotographyCore

@main struct LensPilotCaptureExtension: LockedCameraCaptureExtension {
    var body: some LockedCameraCaptureExtensionScene {
        LockedCameraCaptureUIScene { session in LockedCaptureScreen(session: session) }
    }
}

@MainActor @Observable private final class LockedCaptureModel {
    let camera = CameraService(frames: FrameAnalyzer())
    var busy = false
    var active = false
    var message = ""
    var count = 0
    func start() async { do { try await camera.start(); active = true } catch { message = error.localizedDescription } }
    func stop() async { active = false; await camera.stop() }
    func capture(session: LockedCameraCaptureSession) {
        guard active, !busy else { return }; busy = true
        Task {
            defer { busy = false }
            do {
                let payload = try await camera.capture(CaptureRequest())
                let directory = session.sessionContentURL
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let url = directory.appendingPathComponent(UUID().uuidString + "." + payload.processedExtension)
                try payload.processed.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
                count += 1; message = "Captured. Open LensPilot to review and save."
            } catch { message = error.localizedDescription }
        }
    }
}

private struct LockedCaptureScreen: View {
    let session: LockedCameraCaptureSession
    @State private var model = LockedCaptureModel()
    @Environment(\.scenePhase) private var phase
    var body: some View {
        ZStack {
            LockedPreview(camera: model.camera, enabled: model.active && !model.busy) { model.capture(session: session) }.ignoresSafeArea()
            VStack {
                Text("LENSPILOT · LOCKED CAMERA").font(.caption.monospaced()).tracking(2).padding().background(.black.opacity(0.5), in: Capsule())
                Spacer()
                Text(model.message).font(.caption).padding().background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                HStack {
                    Text("\(model.count) photos").font(.caption).frame(maxWidth: .infinity)
                    Button { model.capture(session: session) } label: { Circle().fill(.white).frame(width: 70, height: 70).padding(5).overlay(Circle().stroke(.white, lineWidth: 2)) }
                        .disabled(model.busy || !model.active).accessibilityLabel("Take photograph")
                    Button("Open app") {
                        Task {
                            do { await model.stop(); try await session.openApplication(for: NSUserActivity(activityType: NSUserActivityTypeLockedCameraCapture)) }
                            catch { model.message = "Unlock to open LensPilot, or continue capturing."; await model.start() }
                        }
                    }.frame(maxWidth: .infinity)
                }.padding(30)
            }.foregroundStyle(.white)
        }.background(.black).preferredColorScheme(.dark)
            .task { await model.start() }
            .onChange(of: phase) { _, p in Task { if p == .active { await model.start() } else { await model.stop() } } }
            .onDisappear { Task { await model.stop() } }
    }
}

private final class LockedPreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    var shutter: (() -> Void)?
    var orientation: ((CGFloat) -> Void)?
    var interaction: AVCaptureEventInteraction?
    override init(frame: CGRect) {
        super.init(frame: frame)
        let interaction = AVCaptureEventInteraction { [weak self] event in if event.phase == .ended { self?.shutter?() } }
        self.interaction = interaction; addInteraction(interaction)
        preview?.videoGravity = .resizeAspectFill
    }
    required init?(coder: NSCoder) { return nil }
    override func layoutSubviews() {
        super.layoutSubviews()
        let angle: CGFloat
        switch window?.windowScene?.interfaceOrientation { case .landscapeLeft: angle = 180; case .landscapeRight: angle = 0; default: angle = 90 }
        if let c = preview?.connection, c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
        orientation?(angle)
    }
}
private struct LockedPreview: UIViewRepresentable {
    let camera: CameraService
    let enabled: Bool
    let shutter: () -> Void
    func makeUIView(context: Context) -> LockedPreviewView {
        let view = LockedPreviewView(); view.preview?.session = camera.session
        view.shutter = shutter; view.orientation = { camera.orientation(angle: $0) }; return view
    }
    func updateUIView(_ view: LockedPreviewView, context: Context) { view.shutter = shutter; view.interaction?.isEnabled = enabled }
}
