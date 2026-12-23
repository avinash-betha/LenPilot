import SwiftUI
import PhotosUI
import PhotographyCore

struct ReferenceScreen: View {
    @Bindable var model: CameraViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selection: PhotosPickerItem?
    @State private var loading = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let image = model.referenceImage {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 300).frame(maxWidth: .infinity)
                    } else { ContentUnavailableView("Find a little inspiration", systemImage: "photo.on.rectangle.angled", description: Text("Choose a photograph to compare framing, visible pose and color on your iPhone.")) }
                    PhotosPicker(selection: $selection, matching: .images, photoLibrary: .shared()) { Label("Choose reference photograph", systemImage: "photo") }
                    if loading { ProgressView("Analyzing on this iPhone…") }
                }
                if model.reference != nil {
                    Section("Overlay and matching") {
                        if let reference = model.reference, let frame = model.frame, !ReferencePhotographyEngine.compatibleAspect(reference,frame:frame) {
                            Text("The reference aspect ratio differs. Match its crop to the camera for reliable movement arrows; pose, color and visual comparisons can still help.").font(.caption).foregroundStyle(Color.lpAmber)
                        }
                        Picker("Compare", selection: $model.referenceMode) { ForEach(ReferenceMode.allCases) { Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0) } }
                        valueSlider("Overlay opacity", value: $model.referenceOpacity, range: 0...0.7, format: "%.2f")
                        Text("Dashed landmarks appear only when visible in the selected image. Similarity is a feature estimate across different scenes, not an exact reconstruction.").font(.caption).foregroundStyle(.secondary)
                        Button("Remove reference", role: .destructive) { model.removeReference() }
                        if let distance = model.frame?.featureDistance { Text("Native visual feature distance: \(distance,specifier:"%.3f") · lower is closer").font(.caption) }
                        Button("Use reference in camera") { model.cameraLaunchID = UUID() }
                    }
                }
            }.navigationTitle("Reference photograph").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onChange(of: selection) { _, item in
            Task {
                loading = true; defer { loading = false }
                do {
                    guard let data = try await item?.loadTransferable(type: Data.self) else { return }
                    await model.loadReference(data: data)
                } catch { model.issue = "The selected photograph could not be opened." }
            }
        }.preferredColorScheme(.dark).tint(.lpGreen)
    }
}
