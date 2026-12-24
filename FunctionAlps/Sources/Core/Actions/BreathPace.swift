import Foundation

/// The rhythm of a breathing action, read from the words of its own card: "in for 4, hold 4, out for 6" is what the circle does and what
/// the curve shows. The text is the one source, so the pacer can never say anything else (owner, 2026-12-24). A card that says "at your own
/// pace" and describes no rhythm has none.
struct BreathPace: Hashable, Sendable {
    enum Part: String, Sendable, Hashable {
        case inhale
        /// The short second breath in, on top of the first.
        case topUp
        /// The small gap before it: nobody is told anything there.
        case gap
        case hold, exhale
    }

    struct Beat: Hashable, Sendable {
        let part: Part
        let seconds: Double
        /// The step of the card that says it, from 1; nil when no step does.
        var step: Int? = nil
    }

    let beats: [Beat]

    var cycle: Double { beats.reduce(0) { $0 + $1.seconds } }

    /// Slow and even, for a card that only says "follow the circle": what the circle always did.
    static let steady = BreathPace(beats: [Beat(part: .inhale, seconds: 5), Beat(part: .exhale, seconds: 5)])

    /// Two breaths in, one long breath out: the approved picture's ten seconds.
    static func sigh(inhale: Int? = nil, topUp: Int? = nil, exhale: Int? = nil) -> BreathPace {
        BreathPace(beats: [
            Beat(part: .inhale, seconds: 3, step: inhale), Beat(part: .gap, seconds: 0.4),
            Beat(part: .topUp, seconds: 1, step: topUp), Beat(part: .exhale, seconds: 5.6, step: exhale),
        ])
    }

    // MARK: Where a breath stands

    /// How full the lungs are, 0 to 1, `time` seconds after the start.
    func level(at time: Double) -> Double {
        let top: Double = beats.contains { $0.part == .topUp } ? 0.75 : 1
        var rest: Double = Self.wrap(time, cycle)
        var level: Double = 0
        for beat in beats {
            let target: Double = switch beat.part {
            case .inhale: top
            case .topUp: 1
            case .gap, .hold: level
            case .exhale: 0
            }
            guard rest >= beat.seconds else {
                let u: Double = rest / beat.seconds
                let dip: Double = beat.part == .gap ? 0.04 * sin(u * Double.pi) : 0
                return level + (target - level) * u * u * (3 - 2 * u) - dip
            }
            rest -= beat.seconds
            level = target
        }
        return level
    }

    /// What to do now. The gap belongs to the breath in before it.
    func part(at time: Double) -> Part {
        var rest: Double = Self.wrap(time, cycle)
        var now: Part = beats.first?.part ?? .inhale
        for beat in beats {
            if beat.part != .gap { now = beat.part }
            if rest < beat.seconds { return now }
            rest -= beat.seconds
        }
        return now
    }

    private static func wrap(_ time: Double, _ cycle: Double) -> Double {
        guard cycle > 0, time > 0 else { return 0 }
        return time.truncatingRemainder(dividingBy: cycle)
    }
}

// MARK: - Read from the card

extension BreathPace {
    /// The pace a breathing card's circle keeps. Nil for any other card, and for one that leaves the pace to the member.
    static func guide(_ content: ActionCardContent) -> BreathPace? {
        guard content.kind == .breath else { return nil }
        if let written = written(title: content.title, steps: content.steps) { return written }
        return leavesPace(content.steps) ? nil : steady
    }

    /// The rhythm the words themselves give; nil when they give none.
    static func written(title: String, steps: [String]) -> BreathPace? {
        let plain = steps.map(fold)
        return counted(plain) ?? sighing(plain) ?? titled(fold(title))
    }

    private static let inWords = "breathe in|breath in|inhale|in|inspirez|inspirer|inspire|inspiration"
    private static let outWords = "breathe out|breath out|exhale|out|expirez|expirer|expire|expiration|soufflez"
    private static let holdWords = "hold|pause|retenez|gardez|bloquez|tenez"

    /// Seconds beside the breaths: "in for 4", "hold 7", "expirez pendant 8". A number of minutes, times or breaths is something else.
    private static func counted(_ steps: [String]) -> BreathPace? {
        let other = "min|minutes?|times|fois|breaths?|respirations?|rounds?|tours?|cycles?|%"
        let pattern = "\\b(?:(\(inWords))|(\(outWords))|(\(holdWords)))\\b[^.;:,\\d]{0,40}?(\\d{1,2})(?![\\d.]*\\s*(?:\(other)))"
        var beats: [Beat] = []
        for (index, step) in steps.enumerated() {
            for found in matches(pattern, in: step) {
                guard let count = found[4].flatMap(Double.init), count >= 1, count <= 30 else { continue }
                let part: Part = found[1] != nil ? .inhale : found[2] != nil ? .exhale : .hold
                // One round: it ends where the next breath in begins.
                if part == .inhale, beats.contains(where: { $0.part == .inhale }) { return round(beats) }
                beats.append(Beat(part: part, seconds: count, step: index + 1))
            }
        }
        return round(beats)
    }

    private static func round(_ beats: [Beat]) -> BreathPace? {
        guard beats.first?.part == .inhale, beats.contains(where: { $0.part == .exhale }) else { return nil }
        return BreathPace(beats: beats)
    }

    /// Two breaths in, then a long one out, in words.
    private static func sighing(_ steps: [String]) -> BreathPace? {
        let second = "\\b(?:second|another|seconde|deuxieme|double)\\b[^.]{0,30}(?:breaths? in|inhale|inhalation|inspiration)"
        guard let top = steps.firstIndex(where: { has(second, $0) }) else { return nil }
        guard let out = steps[top...].firstIndex(where: { has("\\b(?:breathe out|long out|exhale|expirez|soufflez)\\b", $0) }) else { return nil }
        let first = steps[...top].firstIndex { has("\\b(?:breathe in|inhale|inspirez|inspirer)\\b", $0) } ?? top
        return sigh(inhale: first + 1, topUp: top + 1, exhale: out + 1)
    }

    /// "4-7-8", or a box of "4×4", in the title of a card whose steps give no numbers.
    private static func titled(_ title: String) -> BreathPace? {
        if let found = matches("\\b(\\d{1,2})-(\\d{1,2})-(\\d{1,2})\\b", in: title).first {
            let counts = found.dropFirst().compactMap { $0.flatMap(Double.init) }
            guard counts.count == 3, counts.allSatisfy({ $0 >= 2 && $0 <= 30 }) else { return nil }
            return BreathPace(beats: [Beat(part: .inhale, seconds: counts[0]), Beat(part: .hold, seconds: counts[1]), Beat(part: .exhale, seconds: counts[2])])
        }
        guard has("\\b(?:box|carree)\\b", title), let side = matches("(\\d{1,2}) ?[x×] ?\\d", in: title).first?[1].flatMap(Double.init), side >= 2 else { return nil }
        return BreathPace(beats: [Part.inhale, .hold, .exhale, .hold].map { Beat(part: $0, seconds: side) })
    }

    private static func leavesPace(_ steps: [String]) -> Bool {
        steps.map(fold).contains {
            has("\\b(?:your own\\b[^.]{0,20}\\bpace|votre (?:propre )?rythme)\\b", $0)
                // "Hold as long as is comfortable": a circle that goes on would say the opposite.
                || has("\\b(?:hold\\b[^.]{0,20}\\bas long as|(?:retenez|tenez)\\b[^.]{0,30}\\b(?:tant que|aussi longtemps))\\b", $0)
        }
    }

    // MARK: Text

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
            .replacingOccurrences(of: "\u{2011}", with: "-").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    private static func has(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    /// Every match with its groups; a group that took no part is nil.
    private static func matches(_ pattern: String, in text: String) -> [[String?]] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let whole = NSRange(text.startIndex..., in: text)
        return expression.matches(in: text, range: whole).map { found in
            (0..<found.numberOfRanges).map { group in Range(found.range(at: group), in: text).map { String(text[$0]) } }
        }
    }
}
