import Foundation

/// The foot of the screen, where the bottom bar stands (owner, 2026-12-24): there is nothing behind the bar. The ground itself deepens
/// towards the foot in its own colour, so slowly that no edge shows, and what the page carries fades out before it reaches the bar.
/// The numbers are the shader's too (`groundFoot` in `LivingGround.metal`).
enum LivingFoot {
    /// The ground begins to deepen this far above the foot of the screen.
    static let room: Double = 540
    /// Slowly at first: where words still stand, the ground is nearly as it was.
    static let bend: Double = 2.7
    /// How much the patches of light and shade calm down on the way.
    static let hush: Double = 0.9

    /// Points above the safe area: the middle of the bar's signs, where the page has faded out whole, where it begins to fade.
    static let middle: CGFloat = 34
    static let gone: CGFloat = 74
    static let whole: CGFloat = 142
    /// The same on a cream page, whose own buttons stand close above the bar (`FASpacing.tabBarInset`).
    static let creamWhole: CGFloat = 106

    /// How much of the foot's colour lies in the ground, 0 to 1, `up` points above the foot of the screen.
    static func share(_ up: Double) -> Double { pow(min(1, max(0, 1 - up / room)), bend) }

    /// What is left of the patches there.
    static func calm(_ up: Double) -> Double { 1 - hush * share(up).squareRoot() }
}
