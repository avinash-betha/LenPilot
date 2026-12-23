import Foundation
import PhotographyCore
#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable struct CreativePhotographyTip {
    @Guide(description: "One concise, safe photography pose suggestion under 160 characters, without judging appearance.")
    var suggestion: String
}
@available(iOS 26.0, *) @Generable struct CreativeShotIdea {
    var title: String
    var instruction: String
    var pose: String
    var mode: String
    var composition: String
}
@available(iOS 26.0, *) @Generable struct CreativeShootPlan { var shots: [CreativeShotIdea] }
#endif

enum LocalCreativeAssistant {
    static func plan(theme: PhotoshootTheme, enabled: Bool) async -> [PhotoshootStep] {
        let fallback = PhotoshootDirector.plan(theme)
        guard enabled, available else { return fallback }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            do {
                let session = LanguageModelSession(instructions:"Create six distinct, safe photography ideas. Never suggest dangerous locations, evaluate appearance, or request private data. Use mode values portrait, fullBody, couple, group, landscape, food, product, headshot. Composition values thirds, centered, golden, negativeSpace. Each title, instruction and pose must be concise.")
                let response = try await session.respond(to:"Create a \(theme.rawValue) photoshoot plan.",generating:CreativeShootPlan.self)
                var steps: [PhotoshootStep] = []
                for shot in response.content.shots {
                    guard let mode = PhotographyMode(rawValue:shot.mode), let composition = CompositionStyle(rawValue:shot.composition) else { return fallback }
                    steps.append(PhotoshootStep(title:shot.title,instruction:shot.instruction,pose:shot.pose,mode:mode,composition:composition))
                }
                return CreativePlanValidation.valid(steps) ? steps : fallback
            } catch { return fallback }
        }
        #endif
        return fallback
    }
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
