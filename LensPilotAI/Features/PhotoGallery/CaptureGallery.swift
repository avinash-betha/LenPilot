import SwiftUI

struct CaptureGallery: View {
    @Bindable var model: CameraViewModel
    var candidatesOnly = false
    @Environment(\.dismiss) private var dismiss
    @State private var selected: CaptureRecord?
    private var records: [CaptureRecord] { candidatesOnly ? model.sequenceResults : model.records }
    var body: some View {
        NavigationStack {
            Group {
                if records.isEmpty {
                    ContentUnavailableView("Your photographs live here", systemImage: "square.stack", description: Text("Capture a photograph to review, edit and save it. Everything stays on this iPhone."))
                } else {
                    ScrollView {
                        if candidatesOnly { Text("Ranked using available detail, exposure and composition signals. Compare each photograph before saving.").font(.caption).foregroundStyle(.secondary).padding() }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                            ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                                Button { selected = record } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ZStack(alignment: .topLeading) {
                                            Group {
                                                if let image = UIImage(contentsOfFile: CapturePaths.thumbnail(record.id).path) { Image(uiImage: image).resizable().scaledToFill() }
                                                else { Rectangle().fill(Color.lpPanel).overlay(Image(systemName: "photo")) }
                                            }.frame(height: 200).clipped().clipShape(RoundedRectangle(cornerRadius: 14))
                                            if candidatesOnly && index == 0 { Label("Recommended", systemImage: "star.fill").font(.system(size: 9)).padding(8).background(Color.lpGreen, in: Capsule()).foregroundStyle(.black).padding(8) }
                                        }
                                        HStack {
                                            Text(record.created, style: .time).font(.caption).foregroundStyle(.secondary)
                                            Spacer()
                                            if record.saved { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.lpGreen) }
                                            Text(record.score.map { "\(Int($0.value))" } ?? "—").font(.caption.monospacedDigit())
                                        }
                                    }
                                }.buttonStyle(.plain)
                            }
                        }.padding()
                    }
                }
            }.navigationTitle(candidatesOnly ? "Choose your best shot" : "Local photographs")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .sheet(item: $selected) { PhotoReviewScreen(model: model, record: $0) }
        }.preferredColorScheme(.dark).tint(.lpGreen)
    }
}
