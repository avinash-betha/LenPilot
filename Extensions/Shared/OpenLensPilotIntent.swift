import AppIntents
import Foundation

extension Notification.Name { static let lensPilotOpenCamera = Notification.Name("LensPilot.openCamera") }

struct OpenLensPilotIntent: CameraCaptureIntent {
    static let title: LocalizedStringResource = "Open LensPilot camera"
    static let description = IntentDescription("Capture a photograph locally with LensPilot.")
    @MainActor func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .lensPilotOpenCamera, object: nil)
        return .result()
    }
}
