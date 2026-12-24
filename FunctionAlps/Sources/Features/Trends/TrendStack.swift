import Foundation

/// How high a signal opened on Trends stands, in points (approved mockup, 2026-12-24): the small days, the curve with nearly two thirds of the
/// room, one small line of words, free space and one row with the two ways on. The same for every signal, however quiet its days are.
enum TrendStack {
    /// What an opened signal took at first.
    static let first: CGFloat = 321
    /// What the finger gets; the eye sees less of it, so its neighbours come closer.
    static let touch: CGFloat = 44
    /// How much of the free part of a row, above the days and below the two ways on, goes into the space between the cards.
    static let air: CGFloat = 4
    /// The curve begins a little under the capsule of the days.
    static let under: CGFloat = 8

    /// Over the edge's line, for a figure; between the edge and the lowest place; under it, for a figure and the light.
    static let over: CGFloat = 20
    static let span: CGFloat = 146
    static let foot: CGFloat = 16
    static let curve: CGFloat = over + span + foot

    static let words: CGFloat = 12
    /// DM Sans takes 1.302 of its size for a line.
    static let wordLine: CGFloat = 12 * 1.302
    /// Between the curve and the words, and between the words and what the finger gets under them.
    static let gap: CGFloat = 4

    /// The whole of it.
    static func height(_ line: TrendLine) -> CGFloat {
        touch - air + (line.logged > 0 ? curve - under : 0) + gap + wordLine + touch - air
    }
}
