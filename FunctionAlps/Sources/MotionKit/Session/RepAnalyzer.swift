import Foundation

/// One moment of the movement: the angles, and the signal that rises towards the far end of a rep.
struct MotionSample: Equatable, Sendable {
    let time: TimeInterval
    let work: Double
    let angles: SideAngles
}

/// What one repetition looked like. Seconds and degrees, no opinion.
struct RepMeasure: Equatable, Sendable, Codable, Identifiable {
    /// 1, 2, 3…
    let id: Int
    /// Session time of the start of the rep.
    let start: TimeInterval
    /// Down in a squat, up from the chair in a sit-to-stand.
    let outSeconds: Double
    /// At the far end: the bottom of a squat, standing in a sit-to-stand.
    let holdSeconds: Double
    /// Back to where the rep began.
    let backSeconds: Double
    let maxKneeBend: Double
    let maxTrunkLean: Double

    var end: TimeInterval { start + outSeconds + holdSeconds + backSeconds }

    enum CodingKeys: String, CodingKey {
        case id, start
        case outSeconds = "out_s", holdSeconds = "hold_s", backSeconds = "back_s"
        case maxKneeBend = "max_knee_bend_deg", maxTrunkLean = "max_trunk_lean_deg"
    }
}

/// Cuts a recorded signal into the repetitions the detector counted and times each of them. Runs once, after the
/// set, on the unsmoothed samples: a centred average has no lag, unlike the live filter.
///
/// Where a slow movement begins and ends cannot be read off a noisy signal, but its 5 % and 95 % crossings can. Each
/// phase is timed between those and lengthened for the two ends left out. By how much depends on the movement's shape,
/// read from its middle half: a movement that eases in and out spends 71 % of its time between the crossings, a steady
/// one 90 %.
enum RepAnalyzer {
    static let edge = 0.05

    /// `counted`: when each rep was counted, in order.
    static func measure(_ raw: [MotionSample], counted: [TimeInterval]) -> [RepMeasure] {
        let samples = smooth(raw)
        // The far end of each rep lies between the previous count and its own.
        let peaks: [Int?] = counted.indices.map { i in
            let from = i == 0 ? -Double.infinity : counted[i - 1]
            return samples.indices.filter { samples[$0].time > from && samples[$0].time <= counted[i] }
                .max { samples[$0].work < samples[$1].work }
        }
        return counted.indices.compactMap { i in
            guard let peak = peaks[i] else { return nil }
            let previous = i == 0 ? samples.startIndex : (peaks[i - 1] ?? samples.startIndex)
            let next = i + 1 < peaks.count ? (peaks[i + 1] ?? samples.endIndex - 1) : samples.endIndex - 1
            return rep(i + 1, samples, from: previous, peak: peak, to: next)
        }
    }

    private static func rep(_ id: Int, _ s: [MotionSample], from: Int, peak: Int, to: Int) -> RepMeasure? {
        guard from < peak, peak < to else { return nil }
        let restBefore = rest(s[from...peak]), restAfter = rest(s[peak...to])
        guard s[peak].work > max(restBefore, restAfter) else { return nil }
        // The far end, likewise: the middle of the samples near it, not the one the camera overshot.
        let near = max(restBefore, restAfter) + 0.9 * (s[peak].work - max(restBefore, restAfter))
        let reached = s[from...to].map(\.work).filter { $0 >= near }.sorted()
        let top = reached[reached.count * 3 / 4]
        guard top - restBefore > 10, top - restAfter > 10 else { return nil }
        func level(_ rest: Double, _ share: Double) -> Double { rest + share * (top - rest) }

        let start = (from...peak).last { s[$0].work <= level(restBefore, edge) } ?? from
        let end = (peak...to).first { s[$0].work <= level(restAfter, edge) } ?? to
        let arrive = (start...peak).first { s[$0].work >= level(restBefore, 1 - edge) } ?? peak
        let leave = (peak...end).last { s[$0].work >= level(restAfter, 1 - edge) } ?? peak
        let rise = (start...arrive).first { s[$0].work >= level(restBefore, 0.25) } ?? start
        let risen = (start...arrive).first { s[$0].work >= level(restBefore, 0.75) } ?? arrive
        let fall = (leave...end).first { s[$0].work <= level(restAfter, 0.75) } ?? leave
        let fallen = (leave...end).first { s[$0].work <= level(restAfter, 0.25) } ?? end
        let out = widened(s[start].time, s[arrive].time, middle: s[risen].time - s[rise].time)
        let back = widened(s[leave].time, s[end].time, middle: s[fallen].time - s[fall].time)
        let during = s[start...end]
        return RepMeasure(
            id: id, start: out.from, outSeconds: out.to - out.from, holdSeconds: max(0, back.from - out.to),
            backSeconds: back.to - back.from,
            maxKneeBend: during.map(\.angles.kneeBend).max() ?? 0,
            maxTrunkLean: during.map(\.angles.trunkLean).max() ?? 0
        )
    }

    /// The signal at rest: its tenth percentile, since the single lowest sample is only the largest error.
    private static func rest(_ part: ArraySlice<MotionSample>) -> Double {
        let sorted = part.map(\.work).sorted()
        return sorted[sorted.count / 10]
    }

    /// The whole phase from its two crossings. `middle` is the time spent between 25 % and 75 %.
    private static func widened(_ a: TimeInterval, _ b: TimeInterval, middle: TimeInterval) -> (from: TimeInterval, to: TimeInterval) {
        guard b > a else { return (a, b) }
        // middle ÷ crossing time: 0.467 for a movement that eases (stretch 1.40), 0.556 for a steady one (1.11).
        let steadiness = min(1, max(0, (middle / (b - a) - 0.467) / (0.556 - 0.467)))
        let stretch = 1.40 - 0.29 * steadiness
        let extra = (b - a) * (stretch - 1) / 2
        return (a - extra, b + extra)
    }

    /// Mean over the samples within 0.1 s either side.
    static func smooth(_ raw: [MotionSample], window: TimeInterval = 0.1) -> [MotionSample] {
        var low = 0, high = 0
        return raw.indices.map { i in
            while raw[low].time < raw[i].time - window { low += 1 }
            while high + 1 < raw.count, raw[high + 1].time <= raw[i].time + window { high += 1 }
            let near = raw[low...high], n = Double(near.count)
            func mean(_ value: (MotionSample) -> Double) -> Double { near.reduce(0) { $0 + value($1) } / n }
            return MotionSample(time: raw[i].time, work: mean(\.work),
                                angles: SideAngles(kneeBend: mean(\.angles.kneeBend), hipBend: mean(\.angles.hipBend),
                                                   trunkLean: mean(\.angles.trunkLean)))
        }
    }
}
