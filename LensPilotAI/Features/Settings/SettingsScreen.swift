import SwiftUI
import PhotographyCore

struct SettingsScreen: View {
    @Bindable var model: CameraViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    var body: some View {
        @Bindable var settings = model.settings
        NavigationStack {
            Form {
                Section("Photography assistant") {
                    Toggle("Intelligent guidance", isOn: $settings.values.assistance)
                    Toggle("Composition grid", isOn: $settings.values.grid)
                    Toggle("Haptic feedback", isOn: $settings.values.haptics)
                    Picker("Default mode", selection: $settings.values.mode) { ForEach(PhotographyMode.allCases) { Text(LocalizedStringKey($0.title)).tag($0) } }
                    Picker("Composition", selection: $settings.values.composition) { ForEach(CompositionStyle.allCases) { Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0) } }
                }
                Section("Capture readiness") {
                    Picker("Auto capture goal", selection: $settings.values.capturePolicy.goal) {
                        ForEach(CaptureGoal.allCases) { Text(LocalizedStringKey($0.title)).tag($0) }
                    }
                    Text("Clear & steady captures after focus, usable light, subject framing and stability checks. Quality score target also waits for the selected score; aesthetic estimates can keep it waiting.").font(.caption).foregroundStyle(.secondary)
                    if settings.values.capturePolicy.goal == .qualityTarget {
                        valueSlider("Quality threshold", value: $settings.values.capturePolicy.threshold, range: 65...98, format: "%.0f / 100")
                    }
                    valueSlider("Stability window", value: $settings.values.capturePolicy.stableDuration, range: 0.3...3, format: "%.1f s")
                    valueSlider("Countdown", value: $settings.values.capturePolicy.countdown, range: 1...10, format: "%.0f s")
                    valueSlider("Cooldown", value: $settings.values.capturePolicy.cooldown, range: 1...10, format: "%.0f s")
                    Text("Auto capture is enabled explicitly in the viewfinder and resets when the camera is hidden. Manual capture always remains available.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Voice guidance") {
                    Toggle("Speak guidance", isOn: $settings.values.voice)
                    Picker("Language", selection: $settings.values.language) { Text("English").tag("en"); Text("తెలుగు").tag("te") }
                    if model.settings.values.language == "te" && !model.voice.teluguAvailable { Text("A Telugu system voice is not installed. Visual Telugu guidance remains available; install a voice in iOS Accessibility settings where supported.").font(.caption).foregroundStyle(Color.lpAmber) }
                    valueSlider("Speaking rate", value: $settings.values.speakingRate, range: 0.3...0.6, format: "%.2f")
                    valueSlider("Minimum guidance interval", value: $settings.values.guidanceInterval, range: 2...15, format: "%.0f s")
                }
                Section("Capture quality") {
                    Picker("File format", selection: $settings.values.format) { ForEach(model.capabilities.formats) { Text($0.rawValue.uppercased()).tag($0) } }
                    Toggle("Maximum native resolution in good light", isOn: $settings.values.maximumResolution)
                    Text("Available formats depend on the active lens. Dim light and subject motion favor a suitable smaller native output. RAW includes a separate processed photograph.").font(.caption).foregroundStyle(.secondary)
                    Toggle("Enhance automatically", isOn: $settings.values.autoEnhance)
                    Picker("Default style", selection: $settings.values.profile) { ForEach(EnhancementProfile.allCases) { Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0) } }
                    valueSlider("Enhancement strength", value: $settings.values.strength, range: 0...1, format: "%.2f")
                    Toggle("Save original by default", isOn: $settings.values.saveOriginal)
                    Toggle("Save enhanced by default", isOn: $settings.values.saveEnhanced)
                }
                Section("On this iPhone") {
                    NavigationLink("Personalization") { PersonalizationScreen(model: model) }
                    NavigationLink("Privacy and storage") { PrivacyScreen(model: model) }
                    Toggle("On-device creative pose suggestions", isOn: $settings.values.localCreativeAI).disabled(!LocalCreativeAssistant.available)
                    Text(LocalCreativeAssistant.available ? "Apple's on-device language model is available. It can suggest pose wording; camera decisions stay deterministic." : "Creative variations need an available on-device Apple Intelligence model. All photography tools work without it.").font(.caption).foregroundStyle(.secondary)
                    #if DEBUG
                    NavigationLink("Camera diagnostics") { DiagnosticsScreen(model: model) }
                    #endif
                }
                Section {
                    Button("Reset settings", role: .destructive) { confirmReset = true }
                    Text("LensPilot AI · Your Personal AI Photographer\nOffline by design. Made for your point of view.").font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.vertical, 12)
                }
            }.navigationTitle("Settings").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Reset photography settings?", isPresented: $confirmReset, titleVisibility: .visible) { Button("Reset settings", role: .destructive) { model.settings.reset(); model.cancelAutomatic() } }
        }.preferredColorScheme(.dark).tint(.lpGreen)
    }
}

struct PersonalizationScreen: View {
    @Bindable var model: CameraViewModel
    @State private var confirmReset = false
    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section {
                Toggle("Learn from my saved photographs", isOn: $settings.values.personalization)
                Text("Lightweight statistics remember styles and adjustments you choose. No face recognition or identity history is stored.").font(.caption).foregroundStyle(.secondary)
                if let style = model.preferences.favorite(prefix: "style:") { LabeledContent("Most saved style", value: String(style.dropFirst(6)).capitalized) }
                Button("Use learned style and strength") {
                    if let style = model.preferences.favorite(prefix: "style:"), let profile = EnhancementProfile(rawValue: String(style.dropFirst(6))) { model.settings.values.profile = profile }
                    if let strength = model.preferences.statistics["strength"] { model.settings.values.strength = unit(strength.mean) }
                }.disabled(!model.settings.values.personalization || model.preferences.choices.isEmpty)
            }
            Section("Your local preferences") {
                ForEach(model.preferences.choices.keys.sorted(), id: \.self) { key in LabeledContent(key, value: "\(model.preferences.choices[key] ?? 0) selections") }
                if model.preferences.choices.isEmpty { Text("Preferences appear after you save edited photographs.").foregroundStyle(.secondary) }
            }
            Button("Reset learned preferences", role: .destructive) { confirmReset = true }
        }.navigationTitle("Personalization")
            .confirmationDialog("Clear learned preferences?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Clear preferences", role: .destructive) { do { try model.resetPreferences() } catch { model.issue = error.localizedDescription } }
            }
    }
}

struct PrivacyScreen: View {
    @Bindable var model: CameraViewModel
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var message: String?
    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section("Private by design") {
                Label("Analysis runs on this iPhone", systemImage: "iphone")
                Label("No accounts, ads or analytics", systemImage: "hand.raised")
                Label("No cloud AI or external requests", systemImage: "network.slash")
                Text("PhotosPicker gives access only to the reference you select. Photos permission is requested only when saving. Microphone and location permissions are never requested.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Local storage") {
                LabeledContent("Local captures", value: "\(model.records.count)")
                Picker("Clean exported captures after", selection: $settings.values.retentionDays) { Text("Keep until deleted").tag(0); Text("1 day").tag(1); Text("7 days").tag(7); Text("30 days").tag(30) }
                Text("Automatic cleanup removes only already-exported local captures. Unsaved originals stay until you explicitly delete them. Removing local history never deletes anything from Photos.").font(.caption).foregroundStyle(.secondary)
                Button("Delete local photography history", role: .destructive) { confirmDelete = true }.disabled(deleting)
                if deleting { ProgressView() }
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
        }.navigationTitle("Privacy and storage")
            .confirmationDialog("Delete all local original captures, RAW files, edits, references and photoshoot history?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete local history", role: .destructive) {
                    deleting = true
                    Task { defer { deleting = false }; do { try await model.deleteAllHistory(); message = "Local photography history deleted." } catch { message = error.localizedDescription } }
                }
            }
    }
}

struct DiagnosticsScreen: View {
    let model: CameraViewModel
    var body: some View {
        List {
            Section("Camera capabilities") {
                ForEach(model.capabilities.lenses) { lens in LabeledContent(lens.name, value: "\(Int(lens.fieldOfView))° FOV") }
                LabeledContent("Formats", value: model.capabilities.formats.map(\.rawValue).joined(separator: ", "))
                ForEach(model.capabilities.dimensions, id: \.self) { Text($0) }
                LabeledContent("Depth output", value: model.capabilities.depth ? "Available" : "Unavailable")
                LabeledContent("Exposure bracket", value: model.capabilities.bracketing ? "Available" : "Unavailable")
                LabeledContent("Current ISO", value: String(format: "%.0f", model.capabilities.iso))
                LabeledContent("Current shutter", value: String(format: "%.5f s", model.capabilities.shutter))
            }
            Section("Last active session") {
                LabeledContent("Auto capture goal", value: model.settings.values.capturePolicy.goal.title)
                LabeledContent("Capture state", value: model.captureState.rawValue)
                LabeledContent("Waiting reason", value: model.autoCaptureReason ?? "None")
                LabeledContent("Analysis frequency", value: String(format: "%.1f Hz", model.analysisHz))
                LabeledContent("Vision latency", value: String(format: "%.0f ms", model.latency * 1000))
                LabeledContent("Dropped analysis frames", value: "\(model.droppedFrames)")
                LabeledContent("Thermal state", value: thermalDescription)
                LabeledContent("Low power mode", value: ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off")
                LabeledContent("Provider", value: "Local Vision + measured rules")
                LabeledContent("Creative model", value: LocalCreativeAssistant.available ? "On-device model available" : "Deterministic templates")
                Text("Preview FPS, memory peak and capture timing require Instruments on a physical device. No benchmark is inferred from analysis frequency.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Diagnostics")
    }
    private var thermalDescription: String {
        switch ProcessInfo.processInfo.thermalState { case .nominal: return "Nominal"; case .fair: return "Fair"; case .serious: return "Serious"; case .critical: return "Critical"; @unknown default: return "Unknown" }
    }
}
