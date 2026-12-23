import SwiftUI
import PhotographyCore

struct PhotoReviewScreen: View {
    @Bindable var model: CameraViewModel
    let record: CaptureRecord
    @Environment(\.dismiss) private var dismiss
    @State private var adjustment = PhotoAdjustment()
    @State private var original: UIImage?
    @State private var enhanced: UIImage?
    @State private var comparison = 0.5
    @State private var scale = 1.0
    @State private var previousScale = 1.0
    @State private var working = false
    @State private var message: String?
    @State private var error: String?
    @State private var confirmDelete = false
    @State private var shareURL: URL?
    @State private var initialized = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    comparisonPreview
                    HStack {
                        Text("Original"); Slider(value: $comparison, in: 0...1).accessibilityLabel("Before and after comparison"); Text("Enhanced")
                    }.font(.caption).foregroundStyle(.secondary).padding(.horizontal)
                    if let score = record.score {
                        HStack { Label("Quality estimate", systemImage: "circle.dotted"); Spacer(); Text("\(Int(score.value)) / 100") }.font(.caption).padding(.horizontal)
                    }
                    if record.merged { Label("Registered blend available · originals preserved", systemImage: "square.3.layers.3d").font(.caption2).foregroundStyle(Color.lpGreen) }
                    if let data = record.depthData, let depth = try? JSONDecoder().decode(DepthMetrics.self, from: data), let meters = depth.backgroundMeters {
                        Text("Native scene depth median: \(meters, specifier: "%.1f") m · confidence \(Int(depth.confidence * 100))%")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        Text("MAKE IT YOURS").font(.caption2.weight(.semibold)).tracking(2).foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(EnhancementProfile.allCases) { profile in
                                    Button { adjustment.profile = profile } label: {
                                        Text(LocalizedStringKey(profile.rawValue.capitalized)).font(.caption).padding(.horizontal, 15).padding(.vertical, 10)
                                            .foregroundStyle(adjustment.profile == profile ? .black : .white)
                                            .background(adjustment.profile == profile ? Color.lpGreen : Color.lpPanel, in: Capsule())
                                    }
                                }
                            }
                        }
                        valueSlider("Enhancement strength", value: $adjustment.strength, range: 0...1, format: "%.2f")
                        if record.hasRAW { Toggle("Develop original RAW with Core Image", isOn: $adjustment.developRAW) }
                        DisclosureGroup("Light and color") {
                            valueSlider("Exposure", value: $adjustment.exposure, range: -2...2, format: "%.2f EV")
                            valueSlider("Contrast", value: $adjustment.contrast, range: 0.5...1.5, format: "%.2f")
                            valueSlider("Saturation", value: $adjustment.saturation, range: 0...1.8, format: "%.2f")
                            valueSlider("Highlights", value: $adjustment.highlights, range: 0...1, format: "%.2f")
                            valueSlider("Shadows", value: $adjustment.shadows, range: 0...1, format: "%.2f")
                            valueSlider("Temperature", value: $adjustment.temperature, range: 3000...10000, format: "%.0f K")
                            valueSlider("Tint", value: $adjustment.tint, range: -100...100, format: "%.0f")
                            valueSlider("Luminance sharpening", value: $adjustment.sharpness, range: 0...0.8, format: "%.2f")
                        }
                        DisclosureGroup("Framing and background") {
                            Button("Suggest a subject-preserving crop") {
                                Task {
                                    do {
                                        guard let crop = try await model.processing.suggestCrop(original:CapturePaths.original(record)) else { error = "A confident subject-preserving crop could not be found."; return }
                                        adjustment.cropRegion = crop; adjustment.cropAspect = 0; adjustment.straighten = 0; adjustment.correctDocumentPerspective = false
                                    } catch { self.error = error.localizedDescription }
                                }
                            }
                            if adjustment.cropRegion != nil { Button("Remove suggested crop") { adjustment.cropRegion = nil } }
                            Toggle("Flatten a detected document", isOn: $adjustment.correctDocumentPerspective)
                            Picker("Center crop", selection: $adjustment.cropAspect) {
                                Text("Original ratio").tag(0.0); Text("Square").tag(1.0); Text("4:5").tag(0.8); Text("3:4").tag(0.75); Text("16:9").tag(16.0/9)
                            }
                            valueSlider("Straighten", value: $adjustment.straighten, range: -0.2...0.2, format: "%.3f rad")
                            valueSlider("Person background blur", value: $adjustment.blur, range: 0...20, format: "%.1f")
                            Toggle("Use embedded native depth when reliable", isOn:$adjustment.useNativeDepth)
                            Text("Blur needs a reliable person mask. Crop and straighten intentionally change output dimensions. Other adjustments keep native resolution.").font(.caption2).foregroundStyle(.secondary)
                        }
                        Button("Reset adjustments") { adjustment = PhotoAdjustment(); adjustment.strength = 0 }
                    }.padding(20).background(Color.lpPanel, in: RoundedRectangle(cornerRadius: 22)).padding(.horizontal)
                    VStack(spacing: 12) {
                        if working { ProgressView("Preparing full-resolution photograph…") }
                        Button { save(original: model.settings.values.saveOriginal, enhanced: model.settings.values.saveEnhanced) } label: {
                            Label("Save to Photos", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity).padding(.vertical, 8)
                        }.buttonStyle(.borderedProminent).tint(.lpGreen).foregroundStyle(.black)
                        HStack {
                            Button("Save original") { save(original: true, enhanced: false) }
                            Spacer()
                            Button("Save enhanced") { save(original: false, enhanced: true) }
                            Spacer()
                            Button("Save both") { save(original: true, enhanced: true) }
                        }.font(.caption)
                        Button { prepareShare() } label: { Label("Share enhanced photograph", systemImage: "square.and.arrow.up") }.padding(.top, 4)
                        Button("Delete this local capture", role: .destructive) { confirmDelete = true }.font(.caption).padding(.top, 10)
                        Text("Your original is always preserved until you delete this local capture. Photos library items are never deleted by LensPilot.").font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.padding(.horizontal, 22).padding(.bottom, 24).disabled(working)
                }
            }
            .navigationTitle("Your photograph").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { persist(); dismiss() }.disabled(working) } }
            .task {
                guard !initialized else { return }
                adjustment = record.adjustment
                do {
                    let url = CapturePaths.directory(record.id).appendingPathComponent("before-preview.jpg")
                    try await model.processing.thumbnail(original: CapturePaths.original(record), output: url, maximum: 1600)
                    original = UIImage(contentsOfFile: url.path)
                } catch { self.error = error.localizedDescription }
                initialized = true
            }
            .task(id: adjustment) {
                guard initialized else { return }
                await renderPreview()
            }
            .onChange(of: initialized) { _, ready in if ready { Task { await renderPreview() } } }
            .alert("Saved", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") { message = nil } } message: { Text(message ?? "") }
            .alert("Could not complete this action", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
            .confirmationDialog("Delete the original, edits and RAW file from this app?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete local capture", role: .destructive) { Task { do { try await model.delete(record); dismiss() } catch { self.error = error.localizedDescription } } }
            }
            .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) { if let shareURL { ShareSheet(url: shareURL) } }
        }.preferredColorScheme(.dark).tint(.lpGreen).interactiveDismissDisabled(working)
    }
    private var comparisonPreview: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                if let original { Image(uiImage: original).resizable().scaledToFit() }
                if let enhanced {
                    Image(uiImage: enhanced).resizable().scaledToFit()
                        .mask(alignment: .leading) { Rectangle().frame(width: proxy.size.width * comparison) }
                    Rectangle().fill(.white.opacity(0.85)).frame(width: 1).position(x: proxy.size.width * comparison, y: proxy.size.height / 2)
                }
            }.scaleEffect(scale).clipped()
                .gesture(MagnifyGesture().onChanged { scale = bounded(previousScale * $0.magnification, 1...5) }.onEnded { _ in previousScale = scale })
                .onTapGesture(count: 2) { scale = 1; previousScale = 1 }
        }.frame(height: 390).clipped().accessibilityLabel("Original and enhanced photograph. Pinch to zoom; double tap to reset.")
    }
    private func renderPreview() async {
        do {
            try await Task.sleep(for: .milliseconds(180))
            try Task.checkCancellation()
            try await model.processing.render(original: CapturePaths.original(record), adjustment: adjustment, output: CapturePaths.preview(record.id), preview: true,
                baseOverride: record.merged ? CapturePaths.merged(record.id) : nil)
            try Task.checkCancellation()
            enhanced = UIImage(contentsOfFile: CapturePaths.preview(record.id).path)
            persist()
        } catch is CancellationError {} catch { self.error = error.localizedDescription }
    }
    private func persist() { record.adjustment = adjustment; do { try model.context.save() } catch { self.error = "Your changes could not be stored. The original is preserved." } }
    private func save(original: Bool, enhanced: Bool) {
        working = true
        Task {
            defer { working = false }
            do { try await model.save(record, original: original, enhanced: enhanced, adjustment: adjustment); message = "Saved to your Photos library." }
            catch { self.error = error.localizedDescription }
        }
    }
    private func prepareShare() {
        working = true
        Task {
            defer { working = false }
            do {
                try await model.processing.render(original: CapturePaths.original(record), adjustment: adjustment, output: CapturePaths.derivative(record.id),
                    baseOverride: record.merged ? CapturePaths.merged(record.id) : nil)
                shareURL = CapturePaths.derivative(record.id)
            } catch { self.error = error.localizedDescription }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
