import Foundation

// A told workout, changed with a finger: pure, so that the card only draws it.
extension OrbiWorkoutLog.Exercise {
    static let mostSets = 20

    /// "3 × 8 × 60 kg", "3 × 40 s", "2 km"; each set when they differ: "8 × 60 kg, 6 × 65 kg". What was not said is a dash.
    var line: String {
        if let detail, !detail.isEmpty { return detail.map(Self.words).joined(separator: ", ") }
        var parts: [String] = []
        if let sets { parts.append(String(sets)) } else if reps != nil || weightKg != nil { parts.append("–") }
        if let reps { parts.append(String(reps)) } else if sets != nil, seconds == nil, distanceM == nil { parts.append("–") }
        if let seconds { parts.append(Self.time(seconds)) }
        if let distanceM { parts.append(Self.distance(distanceM)) }
        if let weightKg { parts.append(Self.kilos(weightKg)) }
        return parts.joined(separator: " × ")
    }

    private static func words(_ set: OrbiWorkoutLog.Set) -> String {
        [set.reps.map(String.init), set.seconds.map(time), set.weightKg.map(kilos)].compactMap { $0 }.joined(separator: " × ")
    }

    static func kilos(_ kg: Double) -> String { (kg == kg.rounded() ? String(Int(kg)) : String(format: "%.1f", kg)) + " kg" }
    static func time(_ seconds: Int) -> String { seconds >= 60 ? (seconds % 60 == 0 ? "\(seconds / 60) min" : Countdown.clock(seconds)) : "\(seconds) s" }
    static func distance(_ metres: Double) -> String { metres >= 1000 ? (metres / 1000).formatted(.number.precision(.fractionLength(0...1))) + " km" : "\(Int(metres)) m" }

    /// Lasts rather than counts: rowing, a run.
    var isLong: Bool { distanceM != nil || (seconds ?? 0) >= 300 || (sets == nil && reps == nil && seconds != nil) }

    /// The sets one by one, all alike at first.
    mutating func part() {
        guard detail == nil else { return }
        detail = Array(repeating: OrbiWorkoutLog.Set(reps: reps, weightKg: weightKg, seconds: seconds), count: max(1, sets ?? 1))
    }

    /// One more, as the last one.
    mutating func addSet() {
        if var all = detail {
            guard all.count < Self.mostSets else { return }
            all.append(all.last ?? OrbiWorkoutLog.Set(reps: reps, weightKg: weightKg, seconds: seconds))
            detail = all
            sets = all.count
        } else {
            sets = min(Self.mostSets, (sets ?? 0) + 1)
        }
    }

    mutating func removeSet(_ index: Int? = nil) {
        if var all = detail {
            guard all.count > 1 else { return }
            if let index { if all.indices.contains(index) { all.remove(at: index) } } else { all.removeLast() }
            detail = all
            sets = all.count
        } else {
            sets = max(1, (sets ?? 1) - 1)
        }
    }

    /// Steps of a bar and its plates; small ones for small weights.
    static func step(_ kg: Double) -> Double { kg < 10 ? 1 : 2.5 }
    static func heavier(_ kg: Double?) -> Double { min(500, (kg ?? 0) + step(kg ?? 0)) }
    /// Nothing under zero: without a weight again.
    static func lighter(_ kg: Double?) -> Double? {
        guard let kg else { return nil }
        let less = kg - step(kg - 0.1)
        return less > 0 ? less : nil
    }
}
