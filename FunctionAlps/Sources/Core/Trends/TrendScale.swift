import Foundation

/// Where the days, the average, the goal and the end line of an opened signal stand (approved mockup, 2026-12-24).
///
/// The best there is (10; for stress the calmest, 1) is a dotted line at the edge. The average stands as high as it is good to read: a high
/// one high, a low one low, with no zero shown. Around it the days keep one large scale, so that one step is seen as a rise or a drop;
/// what lies between them and the edge is drawn closer together. The figures written beside the days are always the real ones.
/// Drawing only: nothing here reads a value. 0 is the top, `span` the bottom.
struct TrendScale: Sendable, Equatable {
    /// The largest step between two neighbouring values, in points.
    static let step: Double = 30

    let span: Double
    /// 10, 100, or the longest night when it is longer than ten hours; 1 for stress, whose goal lies below.
    let edge: Double
    let low: Bool
    private let unit: Double
    private let middle: Double
    private let middleY: Double
    private let best: Double
    private let least: Double
    private let pace: Double

    /// nil when no day is logged.
    init?(_ line: TrendLine, low: Bool, span: Double) {
        let unit: Double = line.unit == .outOfHundred ? 10 : 1
        let days: [Double] = line.values.compactMap { $0.map { $0 / unit } }
        guard let best = days.max(), let least = days.min() else { return nil }
        let middle: Double = days.reduce(0, +) / Double(days.count)
        let share: Double = min(0.86, max(0.16, middle * 0.086 - 0.015))
        let middleY: Double = span * (1 - share)
        var pace: Double = Self.step
        // Room for the edge's own line and for the figures.
        if best > middle { pace = min(pace, (middleY - (low ? 0 : 16)) / (best - middle)) }
        if middle > least { pace = min(pace, (span - middleY - (low ? 18 : 14)) / (middle - least)) }
        self.span = span
        self.low = low
        self.unit = unit
        self.middle = middle
        self.middleY = middleY
        self.best = best
        self.least = least
        self.pace = pace
        edge = (low ? min(1, least) : max(10, best)) * unit
    }

    func y(_ value: Double) -> Double {
        let v: Double = value / unit, end: Double = edge / unit
        let plain: Double = middleY - (v - middle) * pace
        if !low, v > best, end > best { return max(0, (middleY - (best - middle) * pace) * (1 - (v - best) / (end - best))) }
        if low, v < least, end < least {
            let floor: Double = middleY + (middle - least) * pace
            return min(span, floor + (span - floor) * (least - v) / (least - end))
        }
        return min(span, max(0, plain))
    }

    /// The labels at the left keep this far from each other and stay beside their line where they can. In the order given.
    static func apart(_ ys: [Double], gap: Double = 16, bottom: Double) -> [Double] {
        let order: [Int] = ys.indices.sorted { ys[$0] < ys[$1] }
        var out = ys
        var before: Double = -.infinity
        for i in order {
            out[i] = max(ys[i], before + gap)
            before = out[i]
        }
        var limit: Double = bottom
        for i in order.reversed() {
            out[i] = min(out[i], limit)
            limit = out[i] - gap
        }
        return out
    }

    /// Whether a day's figure stands over its dot: over it from the average up, under it below, unless a line runs there and the other side is free.
    static func over(_ value: Double, average: Double, y: Double, reach: Double, lines: [Double]) -> Bool {
        let first: Bool = value >= average
        func crossed(_ up: Bool) -> Bool { lines.contains { abs($0 - (up ? y - reach : y + reach)) < 7 } }
        return crossed(first) && !crossed(!first) ? !first : first
    }
}

/// What the member and the practice agreed a signal should come to: an approved, patient-visible goal of the care plan (`care_plan_goals`)
/// that names its signal. In the numbers the member reads: 1 to 10, stress as tension, sleep in hours, digestion out of 100.
struct SignalGoal: Sendable, Equatable {
    let signal: TrendSignal
    let value: Double
    let hours: Bool

    /// nil for a figure that cannot be one of this signal: nothing is drawn then.
    init?(signal: String?, target: Double?, unit: String?) {
        guard let signal = signal.flatMap(TrendSignal.init(rawValue:)), let target else { return nil }
        let hours: Bool = signal == .sleep && (unit ?? "").lowercased().hasPrefix("h")
        let value: Double = signal == .digestion && target <= 10 ? target * 10 : target
        let fits: ClosedRange<Double> = hours ? 3...14 : (signal == .digestion ? 10...100 : 1...10)
        guard fits.contains(value) else { return nil }
        self.signal = signal
        self.value = value
        self.hours = hours
    }

    /// Stress is the one signal that is better low.
    func reached(by average: Double) -> Bool { signal.isStress ? average <= value : average >= value }

    /// "8" · "8.5"
    var text: String { value == value.rounded() ? TrendsFormat.whole(value) : TrendsFormat.oneDecimal(value) }
}

extension TrendsEngine.Page {
    /// The goal of a signal, when it is told in what its line shows (hours of sleep are no mark out of ten).
    func goal(_ signal: TrendSignal) -> SignalGoal? {
        let unit = line(signal).unit
        return goals.first { $0.signal == signal && $0.hours == (unit == .hours) }
    }

    /// The one small line under an opened signal's curve.
    func shortSentence(_ signal: TrendSignal) -> String {
        let reached: Bool = goal(signal).flatMap { goal in line(signal).average.map(goal.reached) } ?? false
        return TrendSentence.short(for: signal, goodness: series(signal)?.values ?? [], reached: reached)
    }
}
