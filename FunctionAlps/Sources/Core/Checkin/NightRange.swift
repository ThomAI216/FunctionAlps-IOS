import Foundation

/// The night on a straight slider: 20:00 on the left, noon on the right, in steps of five minutes. Pure.
enum NightRange {
    static let start = 20 * 60
    static let span = 16 * 60
    static let step = 5
    /// The two handles never come closer than an hour.
    static let minGap = 60

    enum Handle: Sendable { case bed, wake }

    /// Minutes after 20:00 of a clock time, kept on the slider: an earlier evening sits at its left end, a later noon at its right.
    static func position(_ clock: String?) -> Int? {
        guard let clock, let minutes = SleepSpecials.minutes(clock) else { return nil }
        let after = (minutes - start + 1440) % 1440
        if after <= span { return after }
        return after > (span + 1440) / 2 ? 0 : span
    }

    static func clock(_ position: Int) -> String {
        let minutes = (start + min(span, max(0, position))) % 1440
        return String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    /// A handle dragged to `to`: snapped, inside the slider, and an hour away from the other one.
    static func moved(_ handle: Handle, to: Double, bed: Int, wake: Int) -> (bed: Int, wake: Int) {
        let snapped = Int((to / Double(step)).rounded()) * step
        switch handle {
        case .bed: return (min(max(0, snapped), wake - minGap), wake)
        case .wake: return (bed, max(min(span, snapped), bed + minGap))
        }
    }

    /// How far a night is from the member's own last nights, to five minutes: the larger of the two shifts (going to bed, getting up).
    /// Nil below three nights: that is not yet a usual night.
    static func shift(bed: Int, wake: Int, last nights: [(bed: Int, wake: Int)]) -> Int? {
        guard nights.count >= 3 else { return nil }
        let count = Double(nights.count)
        let usualBed = Double(nights.reduce(0) { $0 + $1.bed }) / count
        let usualWake = Double(nights.reduce(0) { $0 + $1.wake }) / count
        let away = max(abs(Double(bed) - usualBed), abs(Double(wake) - usualWake))
        return Int((away / 5).rounded()) * 5
    }

    static let regularWithin = 30

    /// In bed at half past midnight or later (and before noon): "What kept you up?" is asked first.
    static func isLate(_ bed: String?) -> Bool {
        guard let bed, let minutes = SleepSpecials.minutes(bed) else { return false }
        return minutes >= 30 && minutes < 12 * 60
    }
}
