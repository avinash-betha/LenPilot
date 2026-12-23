import SwiftUI
import PhotographyCore

struct PoseScreen: View {
    @Bindable var model: CameraViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var creating = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Pose guidance", isOn: $model.poseEnabled)
                    Picker("Pose template", selection: $model.poseTemplate) {
                        ForEach(PoseTemplate.allCases) { Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0) }
                    }.onChange(of: model.poseTemplate) { _, _ in model.poseTip = "" }
                    Text(LocalizedStringKey(model.poseTip.isEmpty ? model.poseTemplate.instruction : model.poseTip)).font(.title3).padding(.vertical)
                    Text("Templates are creative suggestions. Live corrections use only confidently visible landmarks. No appearance or identity is evaluated.").font(.caption).foregroundStyle(.secondary)
                }
                if LocalCreativeAssistant.available && model.settings.values.localCreativeAI {
                    Button { Task { creating = true; model.poseTip = await LocalCreativeAssistant.tip(template: model.poseTemplate, enabled: true); creating = false } } label: {
                        if creating { ProgressView() } else { Label("Suggest a variation on device", systemImage: "sparkles") }
                    }.disabled(creating)
                }
                Button("Use this pose") { model.poseEnabled = true; model.cameraLaunchID = UUID() }
            }.navigationTitle("Pose director").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark).tint(.lpGreen)
    }
}
