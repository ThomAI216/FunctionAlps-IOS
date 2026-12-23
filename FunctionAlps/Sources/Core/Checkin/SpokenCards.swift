import Foundation

/// Which cards the member's words are about, found on the phone at every word, so the right card is there before any model has read them.
/// It only says WHICH card. Never how it was: "I didn't sleep badly" and "I slept badly" both bring Sleep, and the reading gives the answer.
enum SpokenCards {
    /// The cards in the order they were first spoken of, French or English.
    static func cards(in words: String) -> [SignalKind] {
        let text = CoachGuard.normalise(words)
        return patterns
            .compactMap { kind, pattern in text.range(of: pattern, options: .regularExpression).map { (kind, $0.lowerBound) } }
            .sorted { $0.1 < $1.1 }
            .map { $0.0 }
    }

    // Written without accents and in lower case, as `normalise` leaves the words.
    private static let patterns: [(SignalKind, String)] = [
        (.sleep, #"\b(dormi[rse]?|dors|dort|endormi[rse]?|sommeil|nuits?|reveil\w*|insomni\w*|couchee?|slept|sleep\w*|asleep|nights?|woke|woken|wake|awake|bed)\b"#),
        (.energy, #"\b(energie|energique|fatigue\w*|epuise\w*|creve\w*|vannee?|(suis|sens) (tres |completement |totalement )?videe?|(en|la|ma|pleine) forme|energy|energetic|energi[sz]ed|tired\w*|exhaust\w*|drained|worn out)\b"#),
        (.mood, #"\b(humeur|moral|triste\w*|joyeu\w*|heureu\w*|morose|irritable|enervee?|(suis|sens) (tres |plutot )?contente?|mood|sad|happy|cheerful|grumpy|feeling (down|low)|i feel (down|low))\b"#),
        (.motivation, #"\b(motiv\w*|demotiv\w*|unmotivated)\b"#),
        (.focus, #"\b(concentr\w*|focus\w*|brouillard|embrumee?|foggy|brain fog|clear[ -]?headed)\b"#),
        (.stress, #"\b(stress\w*|tendue?s?|angoiss\w*|anxieu\w*|anxiet\w*|anxious|tense|on edge|(suis|sens|feel) (tres |plutot |very )?calme?)\b"#),
        (.digestion, #"\b(digestion|digere\w*|ventre|ballonn\w*|estomac|transit|constip\w*|diarrhee|nausee\w*|stomach|bloat\w*|digest\w*|belly|gut|diarrhea|nausea|nauseous)\b"#),
    ]
}
