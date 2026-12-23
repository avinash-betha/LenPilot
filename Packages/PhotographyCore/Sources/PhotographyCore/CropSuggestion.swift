import Foundation

public enum CropSuggestionEngine {
    /// Never removes a confidently detected subject. Unknown visibility abstains instead of proposing a crop.
    public static func suggest(subjects: [SubjectObservation], padding: Double = 0.08) -> Region? {
        let safePadding = bounded(padding,0...0.3)
        let confident = subjects.filter { $0.confidence >= 0.7 }
        guard !confident.isEmpty, confident.count == subjects.count else { return nil }
        let left = max(0,(confident.map(\.region.x).min() ?? 0)-safePadding)
        let top = max(0,(confident.map(\.region.y).min() ?? 0)-safePadding)
        let right = min(1,(confident.map { $0.region.x+$0.region.width }.max() ?? 1)+safePadding)
        let bottom = min(1,(confident.map { $0.region.y+$0.region.height }.max() ?? 1)+safePadding)
        let crop = Region(x:left,y:top,width:right-left,height:bottom-top)
        guard crop.area >= 0.15, crop.width >= 0.25, crop.height >= 0.25, crop.area < 0.95 else { return nil }
        return crop
    }
}
