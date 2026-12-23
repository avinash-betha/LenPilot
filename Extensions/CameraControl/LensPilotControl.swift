import AppIntents
import SwiftUI
import WidgetKit

@main struct LensPilotControlBundle: WidgetBundle {
    var body: some Widget { LensPilotCameraControl() }
}
struct LensPilotCameraControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "ai.lenspilot.open-camera") {
            ControlWidgetButton(action: OpenLensPilotIntent()) { Label("LensPilot", systemImage: "camera.aperture") }
        }
        .displayName("LensPilot camera")
        .description("Open your on-device photography assistant.")
    }
}
