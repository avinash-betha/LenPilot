import SwiftUI
import PhotosUI
import PhotographyCore

extension Color {
    static let lpGreen = Color(red: 0.67, green: 0.94, blue: 0.68)
    static let lpAmber = Color(red: 1, green: 0.79, blue: 0.45)
    static let lpPanel = Color(red: 0.08, green: 0.09, blue: 0.1)
}
enum CameraPanel: String, Identifiable { case tools, quality, manual, reference, angle, pose, shoot, gallery, settings; var id: String { rawValue } }

struct CameraScreen: View {
    @Bindable var model: CameraViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var panel: CameraPanel?
    @State private var pickerItem: PhotosPickerItem?
    var body: some View {
        GeometryReader { geometry in
            let landscape = geometry.size.width > geometry.size.height
            ZStack {
                Color.black.ignoresSafeArea()
                if model.simulated {
                    Image("SimulatorScene").resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.height).clipped()
                } else if model.spatialMode { SpatialPreview(service: model.spatial).ignoresSafeArea() }
                else { CameraPreview(model: model).ignoresSafeArea() }
                if let image = model.referenceImage {
                    Image(uiImage: image).resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped().scaleEffect(x: model.capabilities.front ? -1 : 1, y: 1).opacity(model.referenceOpacity).allowsHitTesting(false)
                }
                if model.returningToAngle, let best = model.angleEngine.best, let image = model.angleThumbnails[best.id] {
                    Image(uiImage: image).resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.height).clipped().opacity(0.2).allowsHitTesting(false)
                }
                CameraOverlays(model: model).ignoresSafeArea()
                LinearGradient(colors: [.black.opacity(0.7), .clear, .clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
                if landscape {
                    HStack { VStack { topBar; Spacer(); guidanceBanner }.padding(); Spacer(); bottomBar.frame(width: 230).padding() }
                } else {
                    VStack(spacing: 12) { topBar; statusLine; Spacer(); contextBanner; guidanceBanner; bottomBar }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 8)
                }
                if model.starting { ProgressView("Opening camera…").padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16)) }
                if let countdown = model.countdown {
                    VStack(spacing: 20) {
                        Text("\(countdown)").font(.system(size: 96, weight: .light, design: .rounded)).contentTransition(.numericText())
                        Button("Cancel capture") { model.cancelAutomatic() }.buttonStyle(.borderedProminent).tint(.lpAmber).foregroundStyle(.black)
                    }.accessibilityElement(children: .contain)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in Task { if phase == .active && panel == nil && model.review == nil { await model.resume() } else { await model.suspend() } } }
        .onChange(of: panel) { _, value in if value != nil { model.pauseForSheet() } }
        .onChange(of: model.review?.id) { _, id in if id != nil { model.pauseForSheet() } }
        .onChange(of: model.showBestShots) { _, shown in if shown { model.pauseForSheet() } }
        .onChange(of: model.cameraLaunchID) { _, _ in
            panel = nil; model.review = nil; model.showBestShots = false
            if scenePhase == .active { Task { await model.resume() } }
        }
        .sheet(item: $panel, onDismiss: resume) { selected in panelView(selected) }
        .sheet(item: $model.review, onDismiss: resume) { record in PhotoReviewScreen(model: model, record: record) }
        .sheet(isPresented: $model.showBestShots, onDismiss: resume) { CaptureGallery(model: model, candidatesOnly: true) }
        .alert("LensPilot", isPresented: Binding(get: { model.issue != nil }, set: { if !$0 { model.issue = nil } })) {
            Button("Retry") { Task { await model.resume() } }
            Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
            Button("Dismiss", role: .cancel) { model.issue = nil }
        } message: { Text(LocalizedStringKey(model.issue ?? "")) }
    }
    private func resume() { Task { if scenePhase == .active && panel == nil && model.review == nil && !model.showBestShots { await model.resume() } } }
    private var topBar: some View {
        HStack(spacing: 8) {
            icon(model.flash ? "bolt.fill" : "bolt.slash", label: "Flash", selected: model.flash) { model.flash.toggle() }.disabled(!model.capabilities.flash)
            icon("sparkles", label: "Photography assistance", selected: model.settings.values.assistance) { model.settings.values.assistance.toggle() }
            Spacer(minLength: 0)
            VStack(spacing: 1) {
                Text("LENSPILOT").font(.system(size: 13, weight: .semibold, design: .monospaced)).tracking(3)
                Text("YOUR PERSONAL PHOTOGRAPHER").font(.system(size: 7, weight: .medium)).tracking(1.1).foregroundStyle(.white.opacity(0.6))
            }.accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            icon(model.settings.values.voice ? "speaker.wave.2" : "speaker.slash", label: "Voice guidance", selected: model.settings.values.voice) { model.settings.values.voice.toggle(); if !model.settings.values.voice { model.voice.stop() } }
            icon("slider.horizontal.3", label: "Settings") { panel = .settings }
        }
    }
    private var statusLine: some View {
        HStack {
            Label(model.simulated ? "SIMULATED FIXTURE" : "ON DEVICE", systemImage: model.simulated ? "testtube.2" : "iphone.gen3.radiowaves.left.and.right")
                .font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(1.5)
            Spacer()
            if model.locked { Button("AE / AF LOCK") { model.locked = false; model.camera.returnToAuto() }.font(.caption2).foregroundStyle(Color.lpAmber) }
            Button { panel = .quality } label: {
                HStack(spacing: 5) { Image(systemName: "circle.dotted"); Text(model.quality.map { "\(Int($0.value))" } ?? "—").monospacedDigit(); Text("EST.").font(.system(size: 8)) }
                    .font(.system(size: 11, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 7)
                    .background(.black.opacity(0.35), in: Capsule())
            }.accessibilityLabel("Estimated quality. Show measurements.")
        }.foregroundStyle(.white.opacity(0.7))
    }
    @ViewBuilder private var contextBanner: some View {
        if model.scanning {
            HStack { Label("Slowly explore the subject", systemImage: "viewfinder"); Spacer(); Button("Finish") { model.finishAngleScan() } }
                .font(.caption).padding(12).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        } else if model.returningToAngle, let s = model.frame?.stability, let text = model.frame?.spatial.flatMap({ current in model.angleEngine.best?.spatial.flatMap { current.guidance(toward:$0) } }) ?? model.angleEngine.returnInstruction(yaw: s.yaw, pitch: s.pitch) {
            VStack {
                HStack { Text(text); Button("Done") { model.returningToAngle = false } }
                if model.spatialMode { Button("Return to full-resolution photo mode") { Task { await model.stopSpatialScan() } } }
                if let meters = model.frame?.depth?.subjectMeters { Text("Subject distance estimate: \(meters, specifier:"%.1f") m") }
            }.font(.caption).padding(12).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        } else if model.spatialMode {
            VStack {
                Text("Spatial scan · full-resolution capture is paused")
                if let meters = model.frame?.depth?.subjectMeters { Text("Subject distance estimate: \(meters,specifier:"%.1f") m") }
                if let near = model.frame?.depth?.backgroundMeters, near < 0.5 { Text("A nearby surface is close to the camera. Check your surroundings.") }
                Button("Return to full-resolution photo mode") { Task { await model.stopSpatialScan() } }
            }.font(.caption).padding(12).background(.black.opacity(0.65),in:RoundedRectangle(cornerRadius:12))
        } else if model.solo {
            Text("SOLO · Hold an open palm for one second, then hold your pose.").font(.caption).padding(12).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        } else if !model.shootSteps.isEmpty, model.shootSteps.indices.contains(model.shootIndex) {
            let step = model.shootSteps[model.shootIndex]
            VStack(alignment: .leading, spacing: 4) {
                Text("SHOT \(model.shootIndex + 1) / \(model.shootSteps.count) · \(step.title.uppercased())").font(.caption2).tracking(1)
                Text(step.instruction).font(.caption)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        } else if model.reference != nil, let similarity = model.similarity {
            Text("Reference match estimate · \(Int(similarity * 100))%").font(.caption).padding(10).background(.black.opacity(0.6), in: Capsule())
        } else if let message = model.statusMessage {
            HStack {
                Text(message).font(.caption)
                Button { model.statusMessage = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel("Dismiss status")
            }.padding(10).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        } else if let lens = model.suggestedLens {
            Button { Task { await model.selectLens(lens.id) } } label: {
                Label("Try \(lens.name) for this framing", systemImage: "camera.metering.spot").font(.caption).padding(12).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
            }.foregroundStyle(Color.lpAmber)
        } else if model.poseEnabled {
            Text(model.poseTip.isEmpty ? model.poseTemplate.instruction : model.poseTip).font(.caption).padding(12).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        }
    }
    private var guidanceBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: model.displayGuidance?.type.symbol ?? "viewfinder").font(.system(size: 22, weight: .light))
                .frame(width: 38, height: 38).background(.white.opacity(0.08), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(model.displayGuidance.map { GuidanceLocalization.text($0.instruction, language: model.settings.values.language) } ?? "Find your photograph")
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                Text(LocalizedStringKey(model.displayGuidance?.reason ?? "A little direction. Your point of view.")).font(.caption2).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
            }
            Spacer(minLength: 0)
            if model.displayGuidance?.type == .ready { Image(systemName: "checkmark").accessibilityLabel("Ready") }
        }
        .foregroundStyle(model.displayGuidance?.type == .ready ? Color.lpGreen : Color.lpAmber)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.lpPanel.opacity(0.85), in: RoundedRectangle(cornerRadius: 20))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.displayGuidance?.id)
    }
    private var bottomBar: some View {
        VStack(spacing: 17) {
            HStack(spacing: 8) {
                ForEach(model.capabilities.lenses.filter { $0.front == model.capabilities.front }) { lens in
                    Button { Task { await model.selectLens(lens.id) } } label: {
                        Text(lensLabel(lens)).font(.system(size: 11, weight: .medium)).padding(.horizontal, 12).frame(minHeight: 36)
                            .foregroundStyle(lens.id == model.capabilities.activeID ? .black : .white)
                            .background(lens.id == model.capabilities.activeID ? Color.lpGreen : .black.opacity(0.45), in: Capsule())
                    }.accessibilityLabel(lens.name)
                }
                if model.zoom > 1.05 { Text(String(format: "%.1f× digital", model.zoom)).font(.caption2).foregroundStyle(Color.lpAmber) }
            }.disabled(model.busy)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 23) {
                    ForEach([PhotographyMode.automatic, .portrait, .landscape, .night, .food, .sports, .macro]) { mode in
                        Button { model.chooseMode(mode) } label: {
                            VStack(spacing: 6) {
                                Text(LocalizedStringKey(mode.title.uppercased())).font(.system(size: 10, weight: .semibold)).tracking(1.1)
                                Circle().fill(model.settings.values.mode == mode ? Color.lpGreen : .clear).frame(width: 3, height: 3)
                            }.foregroundStyle(model.settings.values.mode == mode ? Color.lpGreen : .white.opacity(0.55)).frame(minHeight: 44)
                        }
                    }
                }.padding(.horizontal, 8)
            }
            HStack {
                Button { panel = .gallery } label: {
                    Group {
                        if let record = model.records.first { LocalThumbnail(url: CapturePaths.thumbnail(record.id)) }
                        else { Image(systemName: "square.stack").font(.title3).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    }.frame(width: 46, height: 54).clipShape(RoundedRectangle(cornerRadius: 11)).overlay(RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(0.35)))
                }.accessibilityLabel("Local photo gallery")
                Spacer()
                Button { model.manualCapture() } label: {
                    ZStack {
                        Circle().stroke(.white.opacity(0.8), lineWidth: 2).frame(width: 80, height: 80)
                        Circle().fill(model.busy ? Color.lpAmber : .white).frame(width: 67, height: 67)
                        if model.busy { ProgressView().tint(.black) }
                    }
                }.disabled(!model.active || model.busy || model.spatialMode).accessibilityLabel("Take photograph").accessibilityIdentifier("shutter")
                Spacer()
                icon("arrow.triangle.2.circlepath.camera", label: "Switch camera") { Task { await model.switchCamera() } }.disabled(model.busy)
            }
            HStack {
                Button { panel = .tools } label: { Label("Tools", systemImage: "square.grid.2x2").font(.caption) }.frame(minHeight: 44)
                Spacer()
                Button { model.setAutomatic(!model.settings.values.autoCapture) } label: {
                    Label(model.settings.values.autoCapture ? "AUTO ON · CANCEL" : "AUTO CAPTURE", systemImage: model.settings.values.autoCapture ? "stop.circle" : "sparkle")
                        .font(.system(size: 9, weight: .semibold)).tracking(1).padding(.horizontal, 13).padding(.vertical, 10)
                        .foregroundStyle(model.settings.values.autoCapture ? Color.black : Color.lpGreen)
                        .background(model.settings.values.autoCapture ? Color.lpGreen : .white.opacity(0.07), in: Capsule())
                }.accessibilityIdentifier("autoCapture")
                Spacer()
                Button { panel = .reference } label: { Label("Reference", systemImage: "photo.on.rectangle.angled").font(.caption) }.frame(minHeight: 44)
            }.foregroundStyle(.white.opacity(0.75))
        }
    }
    private func icon(_ symbol: String, label: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 17, weight: .regular)).frame(width: 44, height: 44).foregroundStyle(selected ? Color.lpGreen : .white) }
            .accessibilityLabel(LocalizedStringKey(label)).accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func lensLabel(_ lens: CameraLens) -> String {
        let sameSide = model.capabilities.lenses.filter { $0.front == lens.front }
        guard let widest = sameSide.max(by: { $0.fieldOfView < $1.fieldOfView }) else { return lens.name }
        // Labels describe physical field of view, not an assumed iPhone focal length.
        if lens.id == widest.id && sameSide.count > 1 { return "WIDE" }
        if lens.fieldOfView < 45 { return "TELE" }
        return "MAIN"
    }
    @ViewBuilder private func panelView(_ panel: CameraPanel) -> some View {
        switch panel {
        case .tools: PhotographyToolsScreen(model: model)
        case .quality: QualityPanel(model: model)
        case .manual: ManualCameraScreen(model: model)
        case .reference: ReferenceScreen(model: model)
        case .angle: AngleScreen(model: model)
        case .pose: PoseScreen(model: model)
        case .shoot: PhotoshootScreen(model: model)
        case .gallery: CaptureGallery(model: model)
        case .settings: SettingsScreen(model: model)
        }
    }
}

struct LocalThumbnail: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Color.lpPanel.overlay(Image(systemName: "photo")) } }
            .task(id: url) { image = UIImage(contentsOfFile: url.path) }
    }
}
