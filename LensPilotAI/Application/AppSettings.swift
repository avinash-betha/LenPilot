import Foundation
import Observation
import PhotographyCore

struct SettingsValues: Codable, Sendable {
    var assistance = true
    var autoCapture = false
    var capturePolicy = CapturePolicy()
    var voice = false
    var language = "en"
    var speakingRate = 0.45
    var haptics = true
    var guidanceInterval = 5.0
    var grid = true
    var mode: PhotographyMode = .automatic
    var composition: CompositionStyle = .thirds
    var profile: EnhancementProfile = .natural
    var autoEnhance = true
    var strength = 0.5
    var format: CaptureFormat = .heif
    var maximumResolution = false
    var saveOriginal = true
    var saveEnhanced = true
    var sequenceLength = 3
    var personalization = true
    var retentionDays = 7
    var localCreativeAI = false
    var onboarded = false
}

@MainActor @Observable final class AppSettings {
    var values: SettingsValues { didSet { persist() } }
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        values = defaults.data(forKey: "settings.v1").flatMap { try? decodePreservingDefaults(SettingsValues.self,data:$0,defaults:SettingsValues()) } ?? SettingsValues()
        // Automatic capture requires a new explicit opt-in for every launch.
        values.autoCapture = false
    }
    func reset() {
        let onboarded = values.onboarded
        values = SettingsValues(); values.onboarded = onboarded
    }
    private func persist() {
        if let data = try? JSONEncoder().encode(values) { defaults.set(data, forKey: "settings.v1") }
    }
}
