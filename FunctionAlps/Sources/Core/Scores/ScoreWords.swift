import Foundation

/// Cuts the approved sentences of the scores into what a page shows large and what stands small under it. The copy keeps its
/// parts apart with " · "; no word is added or dropped.
enum ScoreWords {
    private static let mark = " · "

    /// "Add a legume · lentils, chickpeas or beans lift…": the act, then its reason.
    static func tip(_ text: String) -> (act: String, reason: String?) {
        guard let cut = text.range(of: mark) else { return (text, nil) }
        return (String(text[..<cut.lowerBound]), capitalized(String(text[cut.upperBound...])))
    }

    /// "We've seen that when… · seen 7 times (80% consistent).": the observation, then how often it was seen.
    static func observation(_ text: String) -> (said: String, evidence: String?) {
        guard let cut = text.range(of: mark, options: .backwards) else { return (text, nil) }
        return (String(text[..<cut.lowerBound]), capitalized(String(text[cut.upperBound...])))
    }

    /// An aside between two marks reads as one in a large sentence: "fat sources · olive oil, nuts · are…" → "fat sources (olive oil, nuts) are…".
    static func flowing(_ text: String) -> String {
        let parts = text.components(separatedBy: mark)
        guard parts.count == 3 else { return text }
        return "\(parts[0]) (\(parts[1])) \(parts[2])"
    }

    private static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
}
