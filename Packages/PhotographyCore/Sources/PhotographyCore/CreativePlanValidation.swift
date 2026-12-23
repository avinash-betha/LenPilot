import Foundation

public enum CreativePlanValidation {
    public static func safeText(_ text: String, maxLength: Int = 240) -> Bool {
        let t = text.trimmingCharacters(in:.whitespacesAndNewlines)
        let forbidden = ["cliff", "traffic", "nude", "ugly", "slim", "skin color", "climb", "password", "upload", "api key"]
        return t.count >= 5 && t.count <= maxLength && !t.lowercased().contains("http") && !forbidden.contains { t.lowercased().contains($0) }
    }
    public static func valid(_ steps: [PhotoshootStep]) -> Bool {
        (3...8).contains(steps.count) && Set(steps.map { $0.title.lowercased() }).count == steps.count && steps.allSatisfy {
            safeText($0.title,maxLength:70) && safeText($0.instruction) && safeText($0.pose) && $0.mode != .automatic
        }
    }
}
public func decodePreservingDefaults<T: Codable>(_ type: T.Type, data: Data, defaults: T) throws -> T {
    var merged = (try JSONSerialization.jsonObject(with:JSONEncoder().encode(defaults))) as? [String:Any] ?? [:]
    guard let saved = try JSONSerialization.jsonObject(with:data) as? [String:Any] else { return try JSONDecoder().decode(type,from:data) }
    merged.merge(saved) { _,new in new }
    return try JSONDecoder().decode(type,from:JSONSerialization.data(withJSONObject:merged))
}
