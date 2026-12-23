import AVFoundation
import UIKit
import PhotographyCore

@MainActor final class VoiceGuidanceService {
    private let speech = AVSpeechSynthesizer()
    private var lastID = ""
    private var lastTime: TimeInterval = -.infinity
    private var lastReady = false
    func stop() { speech.stopSpeaking(at: .immediate) }
    func guidance(_ recommendation: GuidanceRecommendation, settings: SettingsValues) {
        let now = ProcessInfo.processInfo.systemUptime
        let ready = recommendation.type == .ready
        if ready && !lastReady && settings.haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        lastReady = ready
        guard settings.voice, recommendation.id != lastID || now - lastTime > 20,
              now - lastTime >= max(2, settings.guidanceInterval), !speech.isSpeaking else { return }
        let text = GuidanceLocalization.text(recommendation.instruction, language: settings.language)
        speak(text, language: settings.language, rate: settings.speakingRate)
        lastID = recommendation.id; lastTime = now
    }
    func speak(_ text: String, language: String, rate: Double = 0.45) {
        // Never speak English text with a Telugu voice when no translation exists.
        let telugu = text.unicodeScalars.contains { (0x0C00...0x0C7F).contains(Int($0.value)) }
        let voiceLanguage = language == "te" && telugu ? "te-IN" : "en-US"
        guard let voice = AVSpeechSynthesisVoice(language: voiceLanguage) else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = Float(bounded(rate, 0.3...0.6))
        speech.speak(utterance)
    }
    var teluguAvailable: Bool { AVSpeechSynthesisVoice.speechVoices().contains { $0.language.hasPrefix("te") } }
}

enum GuidanceLocalization {
    static let telugu: [String: String] = [
        "Hold steady": "కెమెరాను స్థిరంగా ఉంచండి",
        "Aim the camera right": "కెమెరాను కుడివైపు తిప్పండి",
        "Aim the camera left": "కెమెరాను ఎడమవైపు తిప్పండి",
        "Aim the camera upward": "కెమెరాను పైకి తిప్పండి",
        "Aim the camera downward": "కెమెరాను కిందికి తిప్పండి",
        "Step backward": "ఒక అడుగు వెనక్కి వెళ్లండి",
        "Ready to capture": "ఫోటో తీయడానికి సిద్ధంగా ఉంది",
        "Straighten the horizon": "కెమెరాను నిటారుగా ఉంచండి",
        "Turn the subject toward the light": "వ్యక్తిని వెలుతురు వైపు తిరగమని చెప్పండి",
        "Find more light and hold steady": "వెలుతురు ఉన్న చోట కెమెరాను స్థిరంగా ఉంచండి",
        "Wait for the subject to settle": "వ్యక్తి స్థిరంగా ఉండే వరకు వేచి ఉండండి",
        "Try a simpler background": "సరళమైన నేపథ్యాన్ని ఎంచుకోండి",
        "Choose your frame": "మీ ఫ్రేమ్‌ను ఎంచుకోండి",
        "Relax and level your shoulders": "భుజాలను సడలించి సమంగా ఉంచండి",
        "Leave space below your feet": "పాదాల కింద కొంత స్థలం ఉంచండి",
        "Reframe away from bright highlights": "ప్రకాశవంతమైన భాగాలు తగ్గేలా ఫ్రేమ్ మార్చండి"
    ]
    static func text(_ key: String, language: String) -> String {
        if language == "te", let text = telugu[key] { return text }
        let bundle = Bundle.main.path(forResource:language,ofType:"lproj").flatMap(Bundle.init(path:)) ?? .main
        return NSLocalizedString(key,bundle:bundle,comment:"Photography guidance")
    }
}
