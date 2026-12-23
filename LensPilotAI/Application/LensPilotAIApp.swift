import SwiftUI
import SwiftData
import LockedCameraCapture
import Combine

@main @MainActor struct LensPilotAIApp: App {
    private let storage: Result<ModelContainer, Error>
    init() {
        do {
            let schema = Schema([CaptureRecord.self, PreferenceRecord.self, ShootRecord.self])
            let testing = ProcessInfo.processInfo.arguments.contains("--ui-testing")
            storage = .success(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: testing)]))
        } catch { storage = .failure(error) }
    }
    var body: some Scene {
        WindowGroup {
            switch storage {
            case .success(let container): ApplicationRoot(container: container).modelContainer(container)
            case .failure:
                ContentUnavailableView("Local storage could not open", systemImage: "externaldrive.badge.exclamationmark", description: Text("Restart LensPilot or free device storage and try again. Your capture files have not been deleted."))
                    .preferredColorScheme(.dark)
            }
        }
    }
}

struct ApplicationRoot: View {
    @State private var model: CameraViewModel
    init(container: ModelContainer) {
        let testing = ProcessInfo.processInfo.arguments.contains("--ui-testing")
        let defaults = testing ? (UserDefaults(suiteName: "LensPilot.UITests") ?? .standard) : .standard
        if testing { defaults.removePersistentDomain(forName: "LensPilot.UITests") }
        let settings = AppSettings(defaults: defaults)
        if ProcessInfo.processInfo.arguments.contains("--skip-onboarding") { settings.values.onboarded = true }
        _model = State(initialValue: CameraViewModel(context: container.mainContext, settings: settings))
    }
    var body: some View {
        Group {
            if model.settings.values.onboarded { CameraScreen(model: model) }
            else { OnboardingScreen(model: model) }
        }
        .preferredColorScheme(.dark)
        .environment(\.locale,Locale(identifier:model.settings.values.language))
        .task {
            for await update in LockedCameraCaptureManager.shared.sessionContentUpdates {
                if Task.isCancelled { break }
                switch update {
                case .initial(let urls): for url in urls { await model.importLockedDirectory(url) }
                case .added(let url): await model.importLockedDirectory(url)
                case .removed: break
                @unknown default: break
                }
            }
        }
        .onContinueUserActivity(NSUserActivityTypeLockedCameraCapture) { _ in model.visible = true; model.cameraLaunchID = UUID() }
        .onReceive(NotificationCenter.default.publisher(for: .lensPilotOpenCamera)) { _ in model.cameraLaunchID = UUID() }
    }
}
