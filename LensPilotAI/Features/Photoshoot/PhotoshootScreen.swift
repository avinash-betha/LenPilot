import SwiftUI
import PhotographyCore

struct PhotoshootScreen: View {
    @Bindable var model: CameraViewModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Create a shot list") {
                    Picker("Theme", selection: $model.shootTheme) { ForEach(PhotoshootTheme.allCases) { Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0) } }
                    Button("Start a new photoshoot") { model.startShoot(theme: model.shootTheme); dismiss() }
                }
                if !model.shootSteps.isEmpty {
                    Section("Your photoshoot") {
                        ProgressView(value: Double(model.shootSteps.filter(\.completed).count), total: Double(model.shootSteps.count))
                        ForEach(Array(model.shootSteps.enumerated()), id: \.element.id) { index, step in
                            Button {
                                model.shootIndex = index; model.applyShootStep(); dismiss()
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: step.completed ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.lpGreen)
                                    VStack(alignment: .leading, spacing: 5) { Text(step.title).foregroundStyle(.white); Text(step.instruction).font(.caption).foregroundStyle(.secondary); Text(step.pose).font(.caption2).foregroundStyle(Color.lpAmber) }
                                }.padding(.vertical, 5)
                            }
                        }
                        Button("End photoshoot") { model.shootSteps = []; model.shootID = nil; model.poseEnabled = false; dismiss() }
                    }
                }
            }.navigationTitle("Photoshoot director").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark).tint(.lpGreen)
    }
}
