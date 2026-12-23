import AVFoundation
import AVKit
import SwiftUI
import PhotographyCore

final class PreviewSurface: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    var onFocus: ((CGPoint, CGPoint, Bool) -> Void)?
    var onZoom: ((CGFloat) -> Void)?
    var onShutter: (() -> Void)?
    var onOrientation: ((CGFloat) -> Void)?
    var front = false
    private var lastAngle: CGFloat = -1
    private var events: AVCaptureEventInteraction?
    override init(frame: CGRect) {
        super.init(frame: frame)
        preview?.videoGravity = .resizeAspectFill
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap(_:))))
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(press(_:)))
        addGestureRecognizer(longPress)
        let interaction = AVCaptureEventInteraction { [weak self] event in if event.phase == .ended { self?.onShutter?() } }
        addInteraction(interaction); events = interaction
        isAccessibilityElement = true
        accessibilityLabel = NSLocalizedString("Camera viewfinder. Tap to focus, or use the capture button.", comment: "Viewfinder")
    }
    required init?(coder: NSCoder) { return nil }
    func update(session: AVCaptureSession, front: Bool, enabled: Bool) {
        if preview?.session !== session { preview?.session = session }
        self.front = front; events?.isEnabled = enabled
        orient()
    }
    override func layoutSubviews() { super.layoutSubviews(); orient() }
    private func orient() {
        guard let orientation = window?.windowScene?.interfaceOrientation else { return }
        let angle: CGFloat
        switch orientation { case .landscapeLeft: angle = 180; case .landscapeRight: angle = 0; case .portraitUpsideDown: angle = 270; default: angle = 90 }
        if let connection = preview?.connection {
            if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
            if connection.isVideoMirroringSupported { connection.automaticallyAdjustsVideoMirroring = false; connection.isVideoMirrored = front }
        }
        if lastAngle != angle { lastAngle = angle; onOrientation?(angle) }
    }
    @objc private func tap(_ gesture: UITapGestureRecognizer) {
        let p = gesture.location(in: self)
        onFocus?(preview?.captureDevicePointConverted(fromLayerPoint: p) ?? CGPoint(x: 0.5, y: 0.5), p, false)
    }
    @objc private func press(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        let p = gesture.location(in: self)
        onFocus?(preview?.captureDevicePointConverted(fromLayerPoint: p) ?? CGPoint(x: 0.5, y: 0.5), p, true)
    }
    @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
        onZoom?(gesture.scale); gesture.scale = 1
    }
}

struct CameraPreview: UIViewRepresentable {
    @Bindable var model: CameraViewModel
    func makeUIView(context: Context) -> PreviewSurface {
        let view = PreviewSurface()
        view.onShutter = { model.manualCapture() }
        view.onOrientation = { model.camera.orientation(angle: $0) }
        view.onZoom = { multiplier in model.zoom = bounded(model.zoom * Double(multiplier), 1...max(1, model.capabilities.maxZoom)); model.camera.zoom(model.zoom) }
        view.onFocus = { [weak view] device, display, lock in
            guard let view else { return }
            model.camera.focus(device, lock: lock); model.locked = lock
            if let f = model.frame {
                let point = PreviewGeometry.imagePoint(Point(x: display.x, y: display.y), image: Point(x: Double(f.width), y: Double(f.height)),
                    view: Point(x: view.bounds.width, y: view.bounds.height), mirrored: model.capabilities.front)
                model.frames.select(point)
            }
        }
        return view
    }
    func updateUIView(_ uiView: PreviewSurface, context: Context) {
        uiView.update(session: model.camera.session, front: model.capabilities.front, enabled: model.active && model.visible && !model.busy)
    }
}
