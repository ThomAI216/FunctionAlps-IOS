import Foundation

/// A card changed with a finger shows it at once; what is written follows a moment later, once for several taps.
enum OrbiTouched {
    /// What the card holds after this change. Nil: it cannot be told without the service.
    static func result(_ now: OrbiResult, _ change: OrbiAct) -> OrbiResult? {
        switch now {
        case .drinks(let name, let ml, let count): .drinks(name: name, ml: change.ml ?? ml, count: change.count ?? count)
        case .entry(let entry): .entry(entry.updated(with: change))
        default: nil
        }
    }
}

extension OrbiAct {
    /// A field he filled from their habits, not from what they said.
    func isUsual(_ field: String) -> Bool { asUsual.contains(field) }

    /// Touched, or said: it is theirs now.
    func settled(_ change: OrbiAct) -> OrbiAct {
        var out = merging(change)
        var fields: Set<String> = []
        if change.ml != nil { fields.insert("ml") }
        if change.minutes != nil { fields.insert("minutes") }
        if change.at != nil { fields.insert("at") }
        if change.words != nil { fields.insert("words") }
        if change.id != nil { fields.insert("id") }
        out.asUsual.removeAll { fields.contains($0) }
        return out
    }
}
