import Foundation
import PhotographyCore
#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable struct CreativePhotographyTip {
    @Guide(description: "One concise, safe photography pose suggestion under 160 characters, without judging appearance.")
    var suggestion: String
}
#endif

enum LocalCreativeAssistant {
    static var available: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.availability == .available }
        #endif
        return false
    }
    static func tip(template: PoseTemplate, enabled: Bool) async -> String {
        let fallback = template.instruction
        guard enabled else { return fallback }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), available {
            do {
                let session = LanguageModelSession(instructions: "Offer safe, respectful photography ideas. Never judge bodies, attractiveness, identity or skin color. Never give camera commands or suggest unsafe positions. Use one short sentence.")
                let response = try await session.respond(to: "Suggest a comfortable \(template.rawValue) photography pose.", generating: CreativePhotographyTip.self)
                let tip = response.content.suggestion.trimmingCharacters(in: .whitespacesAndNewlines)
                let forbidden = ["cliff", "road", "traffic", "nude", "beautiful", "ugly", "slim", "skin color", "climb"]
                if tip.count >= 10, tip.count <= 180, !forbidden.contains(where: { tip.lowercased().contains($0) }) { return tip }
            } catch { return fallback }
        }
        #endif
        return fallback
    }
}
