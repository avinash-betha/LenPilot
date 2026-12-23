import SwiftUI
import PhotographyCore

struct PhotographyToolsScreen: View {
    @Bindable var model: CameraViewModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        @Bindable var settings = model.settings
        NavigationStack {
            List {
                Section("Understand your frame") {
                    NavigationLink { QualityPanel(model: model) } label: { Label("Live quality measurements", systemImage: "chart.bar.xaxis") }
                    NavigationLink { ManualCameraScreen(model: model) } label: { Label("Manual camera controls", systemImage: "dial.medium") }
                    Picker("Photography mode", selection: $settings.values.mode) {
                        ForEach(PhotographyMode.allCases) { Text(LocalizedStringKey($0.title)).tag($0) }
                    }
                    Picker("Composition", selection: $settings.values.composition) {
                        ForEach(CompositionStyle.allCases) { Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0) }
                    }
                }
                Section("Direct your photograph") {
                    NavigationLink { PoseScreen(model: model) } label: { Label("Pose director", systemImage: "figure.stand") }
                    NavigationLink { ReferenceScreen(model: model) } label: { Label("Recreate a reference", systemImage: "photo.on.rectangle.angled") }
                    NavigationLink { AngleScreen(model: model) } label: { Label("Explore camera angles", systemImage: "viewfinder") }
                    NavigationLink { PhotoshootScreen(model: model) } label: { Label("Guided photoshoot", systemImage: "list.number") }
                    Toggle("Solo tripod photographer", isOn: Binding(get: { model.solo }, set: { _ in model.toggleSolo() }))
                    if model.solo { Text("Hold an open palm for one second to arm capture. A visible countdown follows only when measurements are ready. Voice can be muted from the camera toolbar.").font(.caption).foregroundStyle(.secondary) }
                }
                Section("Capture a sequence") {
                    Picker("Automatic capture trigger", selection: $model.captureTrigger) {
                        Text("Measured quality").tag(CaptureTrigger.quality); Text("Smile and quality").tag(CaptureTrigger.smile); Text("Group eyes open and quality").tag(CaptureTrigger.groupReady)
                    }
                    Text("Expression triggers use native face detection with a continuous confirmation interval. Poor visibility keeps capture waiting; physical-device accuracy testing is still required.").font(.caption).foregroundStyle(.secondary)
                    Picker("Manual shutter timer", selection: $model.manualTimerSeconds) { Text("Off").tag(0); Text("3 seconds").tag(3); Text("5 seconds").tag(5); Text("10 seconds").tag(10) }
                    Toggle("Best shot selection", isOn: $model.bestShotMode)
                    Toggle("Registered low-light blend", isOn: $model.multiFrame)
                    Toggle("Exposure bracket", isOn: $model.bracket).disabled(!model.capabilities.bracketing)
                    Picker("Sequence length", selection: $settings.values.sequenceLength) { Text("3 photos").tag(3); Text("5 photos").tag(5) }
                    Text("Sequences preserve every original. Blending rejects uncertain alignment or moving subjects. Bracketing is available only on compatible camera configurations.").font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    if model.busy { Button("Cancel remaining captures", role: .destructive) { model.cancelSequence() } }
                    Button("Return to camera") { dismiss() }.frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Photography tools").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.tint(.lpGreen).preferredColorScheme(.dark)
    }
}

struct QualityPanel: View {
    let model: CameraViewModel
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        Text(model.quality.map { "\(Int($0.value))" } ?? "—").font(.system(size: 64, weight: .light, design: .rounded))
                        Text("/ 100 estimated").foregroundStyle(.secondary)
                    }
                    Text("Last visible camera frame. This estimate combines measured signals; it does not guarantee artistic quality.").font(.caption).foregroundStyle(.secondary)
                    if let q = model.quality { LabeledContent("Measurement confidence", value: "\(Int(q.confidence * 100))%") }
                }
                Section("Available measurements") {
                    ForEach(model.quality?.metrics ?? []) { metric in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack { Text(LocalizedStringKey(metric.name)); Spacer(); Text("\(Int(metric.value * 100))").monospacedDigit() }
                            ProgressView(value: metric.value).tint(.lpGreen)
                            Text("Confidence \(Int(metric.confidence * 100))%").font(.caption2).foregroundStyle(.secondary)
                        }.padding(.vertical, 5)
                    }
                    if model.quality == nil { Text("Open the camera to collect measurements.") }
                }
                if let f = model.frame {
                    Section("Exposure and scene") {
                        LabeledContent("Detected mode", value: f.scene.mode.title)
                        LabeledContent("Luminance", value: String(format: "%.2f", f.measurements.lighting.mean))
                        LabeledContent("Highlight clipping", value: String(format: "%.1f%%", f.measurements.lighting.highlights * 100))
                        LabeledContent("Shadow clipping", value: String(format: "%.1f%%", f.measurements.lighting.shadows * 100))
                        LabeledContent("Noise proxy", value: String(format: "%.3f", f.measurements.lighting.noise))
                        Text("Noise and focus are thumbnail estimates. Brightness is not calibrated illumination.").font(.caption).foregroundStyle(.secondary)
                        HistogramView(bins: f.measurements.lighting.histogram).frame(height: 80)
                    }
                }
                if let blockers = model.quality?.blockers, !blockers.isEmpty {
                    Section("Automatic capture is waiting for") { ForEach(blockers, id: \.self) { Label(LocalizedStringKey($0), systemImage: "pause.circle").foregroundStyle(Color.lpAmber) } }
                }
            }.navigationTitle("Quality estimate").navigationBarTitleDisplayMode(.inline)
        }.preferredColorScheme(.dark)
    }
}

struct HistogramView: View {
    let bins: [Double]
    var body: some View {
        Canvas { context, size in
            let maximum = max(0.001, bins.max() ?? 0)
            for (i, value) in bins.enumerated() {
                let x = Double(i) / Double(max(1, bins.count)) * size.width
                let height = value / maximum * size.height
                context.fill(Path(CGRect(x: x, y: size.height - height, width: max(1, size.width / Double(max(1, bins.count))), height: height)), with: .color(.lpGreen.opacity(0.8)))
            }
        }.accessibilityLabel("Luminance histogram from shadows to highlights")
    }
}

struct ManualCameraScreen: View {
    @Bindable var model: CameraViewModel
    @State private var iso = 100.0
    @State private var shutter = 1.0 / 125
    @State private var exposure = 0.0
    @State private var temperature = 6500.0
    @State private var tint = 0.0
    var body: some View {
        Form {
            Section("Exposure") {
                Text("Changes are applied to the camera. Return to the viewfinder to inspect the result.").font(.caption).foregroundStyle(.secondary)
                valueSlider("Exposure compensation", value: $exposure, range: -2...2, format: "%.1f EV")
                    .onChange(of: exposure) { _, v in model.camera.exposureBias(v) }
                if model.capabilities.manualExposure {
                    valueSlider("ISO", value: $iso, range: max(1, model.capabilities.minISO)...max(2, model.capabilities.maxISO), format: "%.0f")
                    valueSlider("Shutter seconds", value: $shutter, range: max(0.00001, model.capabilities.minShutter)...max(0.00002, min(1, model.capabilities.maxShutter)), format: "%.5f s")
                    Button("Apply manual exposure") { model.camera.manualExposure(iso: iso, seconds: shutter) }
                }
                Toggle("Torch", isOn: $model.torch).disabled(!model.capabilities.torch).onChange(of: model.torch) { _, v in model.camera.torch(v) }
            }
            if model.capabilities.manualWhiteBalance {
                Section("White balance") {
                    valueSlider("Temperature", value: $temperature, range: 3000...10000, format: "%.0f K")
                    valueSlider("Tint", value: $tint, range: -100...100, format: "%.0f")
                    Button("Apply white balance") { model.camera.whiteBalance(temperature: temperature, tint: tint) }
                }
            }
            Section {
                Button("Return all camera settings to auto") { model.camera.returnToAuto(); model.locked = false; exposure = 0 }
                Text("Tap the viewfinder to focus. Touch and hold to lock focus and exposure. Lens changes clear manual exposure.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Manual controls")
            .onAppear { iso = max(model.capabilities.minISO, model.capabilities.iso); shutter = max(model.capabilities.minShutter, model.capabilities.shutter) }
    }
}

func valueSlider(_ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>, format: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        HStack { Text(title); Spacer(); Text(String(format: format, value.wrappedValue)).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
        Slider(value: value, in: range).accessibilityLabel(title)
    }.padding(.vertical, 4)
}
