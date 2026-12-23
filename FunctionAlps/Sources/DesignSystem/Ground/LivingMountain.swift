import CoreGraphics
import Foundation

/// Which of Home's three pictures stands at the top, how it lies on a screen 390 wide, and where its foot melts into the ground.
struct LivingMountain: Sendable, Equatable {
    let photo: String
    /// The whole picture's place: it is wider than the screen and starts above it.
    let frame: CGRect
    /// From here to there, in points from the top of the page, whatever the width of the phone: the words around it do not scale.
    let melt: ClosedRange<Double>
    /// The veil that keeps the white words readable.
    let shade: UInt32

    /// Dark hours have the evening's lake; by day the sea of clouds first, then the meadows.
    static func at(_ hour: Double, morning: Bool) -> LivingMountain {
        if LivingHour.isDark(hour) { return evening }
        return morning ? dawn : day
    }

    static let dawn = LivingMountain(photo: "top-morning", frame: CGRect(x: -40, y: -6, width: 500, height: 500), melt: 262...430, shade: 0x0E2228)
    /// It ends before the lake: its shore would draw a straight line.
    static let day = LivingMountain(photo: "top-day", frame: CGRect(x: -66, y: -30, width: 520, height: 520), melt: 232...384, shade: 0x0E2228)
    static let evening = LivingMountain(photo: "checkin-evening", frame: CGRect(x: -6, y: -60, width: 402, height: 603), melt: 238...400, shade: 0x061014)

    /// How much larger than on a screen 390 wide: for a wider phone, and for a top made taller by large words.
    func scale(width: CGFloat, extra: CGFloat) -> CGFloat {
        let tall: CGFloat = (CGFloat(melt.upperBound) + 60 + extra) / frame.maxY
        return max(width / 390, tall)
    }
}
