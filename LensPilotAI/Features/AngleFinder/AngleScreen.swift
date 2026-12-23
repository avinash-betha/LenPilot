import SwiftUI
import PhotographyCore

struct AngleScreen: View {
    @Bindable var model: CameraViewModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Image(systemName: "viewfinder").font(.system(size: 60, weight: .ultraLight)).foregroundStyle(Color.lpGreen).frame(maxWidth: .infinity).padding(30)
                    Text("Find your strongest observed view").font(.title2)
                    Text("Move slowly around your subject. LensPilot samples measured composition, lighting and visibility. It can compare only the views you show it.")
                    Text("Orientation guidance cannot recover your physical position. Compare the framing when returning to an earlier view.").font(.caption).foregroundStyle(.secondary)
                    Button("Start angle scan") { model.startAngleScan(); model.cameraLaunchID = UUID() }.buttonStyle(.borderedProminent).tint(.lpGreen).foregroundStyle(.black)
                    if SpatialScanService.supported {
                        Button("Start spatial and depth scan") { model.requestSpatialScan() }
                        Text("Spatial scanning temporarily owns the rear camera. LiDAR distances appear only on supported hardware. Finish scanning and return to photo mode for full-resolution capture.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let best = model.angleEngine.best {
                    Section("Observed candidates") {
                        if let image = model.angleThumbnails[best.id] { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 260).frame(maxWidth: .infinity) }
                        LabeledContent("Strongest estimate", value: "\(Int(best.quality)) / 100")
                        LabeledContent("Sampled viewpoints", value: "\(model.angleEngine.candidates.count)")
                        Button("Guide me toward this orientation") { model.returningToAngle = true; dismiss() }
                        ForEach(model.angleEngine.candidates) { candidate in
                            HStack {
                                if let image = model.angleThumbnails[candidate.id] { Image(uiImage: image).resizable().scaledToFill().frame(width: 48, height: 60).clipped().clipShape(RoundedRectangle(cornerRadius: 6)) }
                                Image(systemName: candidate.id == best.id ? "star.fill" : "circle"); Text("Yaw \(Int(candidate.yaw * 180 / .pi))°"); Spacer(); Text("\(Int(candidate.quality))").monospacedDigit()
                            }
                        }
                    }
                }
            }.navigationTitle("Angle finder").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark).tint(.lpGreen)
    }
}
