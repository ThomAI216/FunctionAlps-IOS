import Foundation

/// How high a signal opened on Trends stands, in points (owner, 2026-12-24: "quite thin", everything stacked): the days with the average at
/// the right, the sentences under the average, the curve with hardly any space under it, and one row with the two ways on.
enum TrendStack {
    /// What the finger gets; the eye sees less of it, so its neighbours come closer.
    static let touch: CGFloat = 44
    /// The free part of the days' row above and below their capsule.
    static let air: CGFloat = 10
    /// The sentences begin where the capsule ends.
    static let under: CGFloat = 11
    static let words: CGFloat = 11
    /// DM Sans takes 1.302 of its size for a line.
    static let wordLine: CGFloat = 11 * 1.302

    /// Room over the best day, for its figure, and under the lowest one, for the light under the line.
    static let over: CGFloat = 23
    static let foot: CGFloat = 14
    /// A lively stretch: this far between the best and the lowest day. A quieter one takes less, two equal days nothing.
    static let lively: CGFloat = 34

    /// The two ways on: their words stand close under the curve and close to what follows.
    static let rise: CGFloat = 12

    static func curve(_ line: TrendLine) -> CGFloat { over + lively * CGFloat(line.liveliness) + foot }

    /// The whole of it, with so many lines of words.
    static func height(_ line: TrendLine, lines: Int) -> CGFloat {
        let head: CGFloat = touch - air - under + wordLine * CGFloat(lines)
        let ways: CGFloat = touch - rise - air
        return head + (line.logged > 0 ? curve(line) : 0) + ways
    }
}
