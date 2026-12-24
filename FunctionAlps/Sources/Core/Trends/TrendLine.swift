import Foundation

// What the Trends page draws and reads out for a signal (approved mockup, 2026-12-22): the same numbers and words as the
// signal's card on Home. Counting, averaging and formatting only. Pure: no clock, no I/O.

extension TrendSignal {
    /// The signal's card, colours and words.
    var kind: SignalKind {
        switch self {
        case .sleep: .sleep
        case .energy: .energy
        case .focus: .focus
        case .mood: .mood
        case .stress: .stress
        case .digestion: .digestion
        }
    }

    init?(_ kind: SignalKind) { self.init(rawValue: kind.rawValue) }
}

extension TrendsEngine {
    /// A stored 0–100 marker as the step of 1…10 the cards are drawn from (stress stays calm here).
    static func step(_ marker: Double) -> Int { FeelingValues.step(Int(marker.rounded())) ?? 1 }

    /// The number the member reads for a marker, the same as on Home: digestion out of 100, stress as tension, the rest out of 10.
    static func reading(_ signal: TrendSignal, marker: Double) -> Double {
        signal == .digestion ? Double(step(marker) * 10) : Double(signal.kind.shown(step(marker)))
    }

    static func word(_ signal: TrendSignal, marker: Double) -> String { SignalText.word(signal.kind, step(marker)) }

    /// The signal whose last days fell furthest below its own window, by the sentence's own rule; nil when none did.
    /// The page opens it by itself: it is the one with something to say.
    static func fallen(_ series: [TrendSignal: Series]) -> TrendSignal? {
        let falls: [(signal: TrendSignal, drop: Double)] = TrendSignal.allCases.compactMap { signal in
            guard let s = series[signal], TrendSentence.classify(s.values) == .dipped, let average = s.average,
                  let recent = mean(Array(s.values.suffix(TrendSentence.recentDays))) else { return nil }
            return (signal, average - recent)
        }
        return falls.max { $0.drop < $1.drop }?.signal
    }
}

extension TrendsEngine.Page {
    func sentenceLines(_ signal: TrendSignal) -> [String] { TrendSentence.lines(for: signal, goodness: series(signal)?.values ?? []) }

    /// Today's meals as Food counts them, from what the page already read.
    var mealsToday: [MealLog] { food.first { $0.day == today }?.meals.compactMap(\.log) ?? [] }
}

/// One curve over the window's days, with the figures written beside it.
struct TrendLine: Sendable, Equatable {
    enum Unit: Sendable, Equatable { case outOfTen, outOfHundred, hours }

    let days: [String]
    /// As the member reads them; nil = not logged that day.
    let values: [Double?]
    /// The 1…10 score each day is coloured by, nil where the line has one colour.
    let scores: [Double?]
    let unit: Unit
    let average: Double?
    let previousAverage: Double?

    var last: Int? { values.lastIndex { $0 != nil } }
    var logged: Int { values.compactMap { $0 }.count }

    /// The scale: 1 to 10 for what is out of 10, else a little around the days.
    var range: ClosedRange<Double> {
        let present = values.compactMap { $0 }
        guard let low = present.min(), let high = present.max() else { return 1...10 }
        switch unit {
        case .outOfTen: return 1...10
        case .outOfHundred: return (low - 4)...(high + 4)
        case .hours: return min(4, low)...max(10, high)
        }
    }

    func fraction(_ value: Double) -> Double { (value - range.lowerBound) / (range.upperBound - range.lowerBound) }

    /// The lowest and the best day.
    private var ends: (low: Double, high: Double)? {
        let present = values.compactMap { $0 }
        guard let low = present.min(), let high = present.max() else { return nil }
        return (low, high)
    }

    /// How much of the curve's room they take, 0 to 1: a step is one out of ten, ten points or an hour.
    var liveliness: Double {
        guard let ends else { return 0 }
        let steps: Double = (ends.high - ends.low) / (unit == .outOfHundred ? 10 : 1)
        // One step alone takes half of the room, so that it is seen as a rise or a drop; three take all of it.
        return steps <= 1 ? steps / 2 : min(1, 0.5 + (steps - 1) / 4)
    }

    /// Where a day stands between the lowest one (0) and the best (1): the low band of an opened signal has no empty scale under its days.
    func share(_ value: Double) -> Double {
        guard let ends, ends.high > ends.low else { return 0 }
        return (value - ends.low) / (ends.high - ends.low)
    }

    /// "8" · "80" · "7.4": a day beside its dot.
    func dayText(_ value: Double) -> String { unit == .hours ? TrendsFormat.oneDecimal(value) : TrendsFormat.whole(value) }

    /// "4.8" · "75" · "7.2 h"
    func averageText(_ value: Double) -> String {
        switch unit {
        case .outOfTen: TrendsFormat.oneDecimal(value)
        case .outOfHundred: TrendsFormat.whole(value)
        case .hours: TrendsFormat.oneDecimal(value) + " h"
        }
    }

    /// "Average 4.8, 4.4 the 14 days before"
    var averageLine: String {
        guard let average else { return String(localized: "trends.noData", defaultValue: "Nothing logged in this period yet") }
        let now = averageText(average)
        guard let previousAverage else { return String(localized: "trends.average.only", defaultValue: "Average \(now)") }
        let before = averageText(previousAverage)
        return String(localized: "trends.average.both", defaultValue: "Average \(now), \(before) the \(days.count) days before")
    }

    /// The curve in words, for VoiceOver: the average, then every logged day with its figure. "Average 72. Mon 9: 70, Tue 10: 74"
    var spoken: String {
        let logged: [String] = zip(days, values).compactMap { day, value in
            value.map { TrendsFormat.dayLabel(day) + ": " + dayText($0) + (unit == .hours ? " h" : "") }
        }
        return logged.isEmpty ? averageLine : averageLine + ". " + logged.joined(separator: ", ")
    }

    /// The runs of days that follow each other, as indexes: the line is whole inside a run and only hinted between two.
    var runs: [[Int]] {
        var out: [[Int]] = []
        for i in values.indices where values[i] != nil {
            if let end = out.last?.last, end == i - 1 { out[out.count - 1].append(i) } else { out.append([i]) }
        }
        return out
    }
}

extension TrendLine {
    /// The lightest ground a coloured line stands on in Trends: at the ring's foot, and in the dark close around the line.
    static let navy = SignalRGB(hex: 0x26457A)

    /// The colour of a day: how good it was, in its card's own tones, by the scale the cards and the ring take theirs from
    /// (`SignalPalette`): the lower the redder. `score` is 1…10 with higher = better, so a tense day (little calm) is a red one.
    /// Lifted towards white only as far as it needs to stand out from the navy.
    static func tone(_ kind: SignalKind, score: Double) -> SignalRGB {
        SignalPalette.line(kind, score: score, standingOn: navy, contrast: 3).to
    }

    /// How steep the curve is at each point, as the harmonic mean of the steps on both sides: flat at a peak, and never so steep
    /// that the line would pass a day it goes through.
    static func slopes(_ ys: [Double]) -> [Double] {
        ys.indices.map { i in
            guard i > 0, i < ys.count - 1 else { return 0 }
            let before = ys[i] - ys[i - 1], after = ys[i + 1] - ys[i]
            return before * after <= 0 ? 0 : 2 * before * after / (before + after)
        }
    }
}

extension TrendsEngine.Page {
    /// A signal's curve, or the functional score's (nil). Sleep counts hours when the nights are known.
    func line(_ signal: TrendSignal?) -> TrendLine {
        guard let signal else {
            return TrendLine(days: days, values: score.values, scores: days.map { _ in nil }, unit: .outOfHundred,
                             average: score.average, previousAverage: score.previousAverage)
        }
        let s = series(signal)
        let markers: [Double?] = s?.values ?? days.map { _ in nil }
        if signal == .sleep, sleep.hasNights {
            let hours = sleep.hours
            let scores: [Double?] = zip(markers, hours).map { marker, slept in
                guard let slept else { return nil }
                return SignalPalette.nightScore(marker.map { Double(TrendsEngine.step($0)) } ?? 7, hours: slept)
            }
            return TrendLine(days: days, values: hours, scores: scores, unit: .hours, average: sleep.averageHours, previousAverage: sleep.previousAverageHours)
        }
        func read(_ values: [Double?]) -> [Double?] { values.map { $0.map { TrendsEngine.reading(signal, marker: $0) } } }
        return TrendLine(days: days, values: read(markers), scores: markers.map { $0.map { Double(TrendsEngine.step($0)) } },
                         unit: signal == .digestion ? .outOfHundred : .outOfTen,
                         average: TrendsEngine.mean(read(markers)), previousAverage: TrendsEngine.previousMean(read(s?.previousValues ?? [])))
    }

    /// The newest answers of the score's day, as the ring draws them.
    var ringValues: FeelingValues {
        var out = FeelingValues()
        for chip in score.chips { out[chip.signal.kind] = chip.marker.map(TrendsEngine.step) }
        return out
    }

    // MARK: A signal's days, one by one

    /// One day of a signal's page: its number, its word, and what the member wrote or logged beside it.
    struct SignalDay: Sendable, Equatable, Identifiable {
        let day: String
        /// 1…10, nil when only a night or a meal is known.
        let step: Int?
        let reading: String
        let word: String
        let notes: [String]
        var meals: [TrendsEngine.FoodMeal] = []
        var id: String { day }
    }

    /// Newest first; a day with nothing of this signal is left out.
    func signalDays(_ signal: TrendSignal) -> [SignalDay] {
        let gut = signal == .digestion ? Dictionary(digestion.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a }) : [:]
        let markers = series(signal)?.values ?? []
        return days.indices.reversed().compactMap { i -> SignalDay? in
            let day = days[i]
            var marker = markers.indices.contains(i) ? markers[i] : nil
            var notes: [String] = []
            var meals: [TrendsEngine.FoodMeal] = []
            if signal == .sleep, sleep.entries.indices.contains(i), let night = sleep.entries[i] { notes = Self.nightNotes(night) }
            if let entry = gut[day] {
                marker = marker ?? entry.headline
                notes = Self.digestionNotes(entry)
                meals = entry.meals
            }
            let pills = TrendsEngine.pillWords(signal, moments: index.moments[day]).prefix(4).joined(separator: ", ")
            if !pills.isEmpty { notes.append(pills) }
            if marker == nil && notes.isEmpty && meals.isEmpty { return nil }
            return SignalDay(day: day, step: marker.map(TrendsEngine.step),
                             reading: marker.map { TrendsFormat.whole(TrendsEngine.reading(signal, marker: $0)) } ?? "–",
                             word: marker.map { TrendsEngine.word(signal, marker: $0) } ?? "", notes: notes, meals: meals)
        }
    }

    /// "7 h 02 asleep, Oura" · "23:05 → 06:50, 1–2×"
    private static func nightNotes(_ night: TrendsEngine.SleepEntry) -> [String] {
        var out: [String] = []
        if let minutes = night.minutes {
            let kind = night.asleepMin != nil
                ? String(localized: "trends.sleep.asleep", defaultValue: "asleep")
                : String(localized: "trends.sleep.inBed", defaultValue: "in bed")
            let slept = "\(TrendsFormat.hours(minutes: minutes)) \(kind)"
            out.append(night.fromDevice ? "\(slept), \(night.source)" : slept)
        }
        var clock: [String] = []
        if night.bedTime != nil, night.wakeTime != nil { clock.append(TrendsFormat.bedToWake(bed: night.bedTime, wake: night.wakeTime)) }
        if let band = night.wakeBand {
            let times = TrendsFormat.wakeLabel(band)
            clock.append(String(localized: "trends.sleep.woke", defaultValue: "woke \(times)"))
        }
        if !clock.isEmpty { out.append(clock.joined(separator: ", ")) }
        return out
    }

    /// "Stool 1× · Type 4" · "Ticked: gas, bloating"
    private static func digestionNotes(_ day: TrendsEngine.DigestionDay) -> [String] {
        var stool: [String] = []
        if let times = day.stoolFrequency { stool.append("\(times)×") }
        if let type = day.bristol { stool.append(String(localized: "trends.digestion.type", defaultValue: "Type \(type)")) }
        var out: [String] = []
        if !stool.isEmpty {
            let joined = stool.joined(separator: " · ")
            out.append(String(localized: "trends.digestion.stool", defaultValue: "Stool \(joined)"))
        }
        if !day.symptoms.isEmpty {
            let list = day.symptoms.joined(separator: ", ")
            out.append(String(localized: "trends.digestion.ticked", defaultValue: "Ticked: \(list)"))
        }
        return out
    }
}
