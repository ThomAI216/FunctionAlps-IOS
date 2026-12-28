import Foundation

/// Whether somebody speaks near the phone, told by what stands out of the room and not by a fixed level: a fan, a café or a road is the room's own sound, and the
/// voice is what rises over it. Numbers only, in decibels (0 the loudest); no sound is kept. Pure: fed by the microphone, or by a test.
struct SpeechGate: Sendable, Equatable {
    /// One look at the room.
    static let step = 0.1
    /// The room is what is left in the short gaps of the last seconds: a voice has them, between its words and inside them; a fan has none.
    static let window = 40
    /// Below this a room is simply quiet. A cleaned sound has nothing at all between two words.
    static let quietest = -58.0, loudest = -24.0
    /// How far over the room a voice begins, and where it is no longer one.
    static let over = 9.0, under = 5.0
    /// Two looks in a row: a door or a cup is no voice.
    static let onset = 2
    /// The gap between two words is no end.
    static let hang = 6
    /// Between the room and a voice close by.
    static let reach = 28.0

    /// What one recording is doing.
    enum Phase: Sendable, Equatable {
        /// Nobody has spoken yet.
        case waiting
        case speaking
        /// They spoke, and have rested long enough.
        case over
        /// As long as a recording may be, whatever is heard.
        case tooLong
    }

    /// Seconds of sound so far.
    private(set) var clock = 0.0
    private(set) var room = SpeechGate.quietest
    private(set) var speaking = false
    /// When a voice was heard last.
    private(set) var latest: Double?
    /// How loud the voice is now, 0…1: a steady noise is nothing.
    private(set) var loudness = 0.0
    /// The quietest instant of each look.
    private var dips: [Double] = []
    private var dip = 0.0
    private var loud = 0
    private var low = 0
    private var power = 0.0
    private var time = 0.0

    mutating func hear(decibels: Double, seconds: Double) {
        guard seconds > 0 else { return }
        let level: Double = decibels.isFinite ? min(0, max(-100, decibels)) : -100
        power += pow(10, level / 10) * seconds
        time += seconds
        clock += seconds
        dip = min(dip, level)
        while time >= Self.step - 0.0001 {
            let mean: Double = power / time
            look(10 * log10(max(mean, 1e-10)))
            power = max(0, power - mean * Self.step)
            time = max(0, time - Self.step)
            dip = time > 0.0001 ? level : 0
        }
        loudness = min(1, max(0, (level - room - Self.under) / Self.reach))
    }

    private mutating func look(_ level: Double) {
        dips.append(min(dip, level))
        if dips.count > Self.window { dips.removeFirst() }
        let sorted = dips.sorted()
        // In the first second the quietest instant is the room: they may speak from the start.
        let rank: Int = sorted.count <= 10 ? 0 : sorted.count / 5
        room = min(Self.loudest, max(Self.quietest, sorted[rank]))
        loud = level > room + Self.over ? loud + 1 : 0
        low = level < room + Self.under ? low + 1 : 0
        if loud >= Self.onset { speaking = true }
        if low >= Self.hang { speaking = false }
        if speaking, low == 0 { latest = clock }
    }

    /// Somebody near spoke in the last `seconds`. With nothing measured yet nobody is doubted.
    func heard(within seconds: Double) -> Bool {
        guard clock > 0 else { return true }
        guard let latest else { return false }
        return clock - latest <= seconds
    }

    /// Where a recording stands: over after `rest` seconds without a voice, and never longer than `most`.
    func phase(rest: Double, most: Double) -> Phase {
        if clock >= most { return .tooLong }
        guard let latest else { return .waiting }
        return speaking || clock - latest < rest ? .speaking : .over
    }
}

/// The last moments of a voice as a row of bars, 0…1, the newest at the end.
struct VoiceWave: Sendable, Equatable {
    static let step = 0.07
    static let kept = 64

    private(set) var bars: [Double] = []
    private var peak = 0.0
    private var time = 0.0

    /// Each bar is the loudest moment of its instant.
    mutating func add(_ level: Double, seconds: Double) {
        guard seconds > 0 else { return }
        peak = max(peak, min(1, max(0, level)))
        time += seconds
        guard time >= Self.step else { return }
        // A sound that comes in long pieces goes on at the same pace.
        for _ in 0..<min(4, Int(time / Self.step)) { bars.append(peak) }
        if bars.count > Self.kept { bars.removeFirst(bars.count - Self.kept) }
        time = 0
        peak = 0
    }

    /// The newest `count`, with silence before the first sound.
    static func row(_ bars: [Double], count: Int) -> [Double] {
        guard count > 0 else { return [] }
        let last = bars.suffix(count)
        return Array(repeating: 0, count: count - last.count) + last
    }

    /// The same row standing still (reduced motion): it only breathes with the voice, highest in the middle.
    static func still(_ level: Double, count: Int) -> [Double] {
        guard count > 0 else { return [] }
        let middle: Double = Double(count - 1) / 2
        return (0..<count).map { place in
            let away: Double = middle == 0 ? 0 : abs(Double(place) - middle) / middle
            return min(1, max(0, level)) * (1 - 0.75 * away)
        }
    }
}
