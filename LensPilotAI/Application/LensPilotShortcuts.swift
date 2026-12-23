import AppIntents

struct LensPilotShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenLensPilotIntent(), phrases: ["Take a photo with \(.applicationName)"], shortTitle: "Open camera", systemImageName: "camera.aperture")
    }
}
