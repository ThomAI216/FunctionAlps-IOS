import Foundation

/// How high a signal opened on Trends stands, in points (owner, 2026-12-24, on build 103: about 80 % of the 321 it had at first, the curve in
/// the middle of it and its ups and downs clearly seen, even one step): the small days with the average at the right, the sentences under the
/// average, the curve, and one row with the two ways on. Every signal takes the same height, however quiet its days are.
enum TrendStack {
    /// What an opened signal took at first.
    static let first: CGFloat = 321
    /// What the finger gets; the eye sees less of it, so its neighbours come closer.
    static let touch: CGFloat = 44
    /// How much of the free part of a row, above the days and below the two ways on, goes into the space between the cards.
    static let air: CGFloat = 4
    /// The sentences begin a little under the capsule.
    static let under: CGFloat = 8
    static let words: CGFloat = 12
    /// DM Sans takes 1.302 of its size for a line.
    static let wordLine: CGFloat = 12 * 1.302

    /// Room over the best day, for its figure, and under the lowest one, for the light under the line.
    static let over: CGFloat = 28
    static let foot: CGFloat = 20
    /// Between the best and the lowest day of a lively stretch. A quieter one takes less of it, and stands in the middle.
    static let lively: CGFloat = 104
    static let curve: CGFloat = over + lively + foot

    /// The free space between the curve and the two ways on.
    static let below: CGFloat = 8

    static func over(_ line: TrendLine) -> CGFloat { over + spare(line) / 2 }
    static func foot(_ line: TrendLine) -> CGFloat { foot + spare(line) / 2 }
    private static func spare(_ line: TrendLine) -> CGFloat { lively * CGFloat(1 - line.liveliness) }

    /// The whole of it, with so many lines of words.
    static func height(_ line: TrendLine, lines: Int) -> CGFloat {
        let head: CGFloat = touch - air - under + wordLine * CGFloat(lines)
        let ways: CGFloat = below + touch - air
        return head + (line.logged > 0 ? curve : 0) + ways
    }
}
