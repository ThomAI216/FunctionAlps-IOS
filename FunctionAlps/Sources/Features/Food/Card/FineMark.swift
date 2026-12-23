import SwiftUI

/// A small sign on a card, moving on the card's one clock (`fuelClock`); still with Reduce Motion, off screen and in the background.
struct FineMark: View {
    enum Drawing: Equatable {
        case sign(MealSign, tips: [Color])
        case felt(FineFelt)
    }

    let drawing: Drawing
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    /// A sign in its ink on a meal's ground.
    init(_ sign: MealSign, on ground: MealGround) {
        let tips: [Color] = sign == .plants ? MealInk.plantTips.map { Color(MealInk.on($0, ground)) } : []
        drawing = .sign(sign, tips: tips)
        tint = Color(MealInk.on(MealInk.tint(sign), ground))
    }

    init(_ felt: FineFelt, tint: Color = .white) {
        drawing = .felt(felt)
        self.tint = tint
    }

    var body: some View {
        FuelFrames(moving: !reduceMotion && onScreen && scenePhase == .active) { date in
            canvas(at: reduceMotion ? FineArt.restingTime : date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000))
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func canvas(at time: Double) -> some View {
        let drawing = self.drawing
        let tint = self.tint
        return Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            let brush = FineBrush(context: context, tint: tint, size: size, t: time)
            switch drawing {
            case .sign(let sign, let tips): FineSigns.draw(sign, with: brush, tips: tips)
            case .felt(let felt): FineFelts.draw(felt, with: brush)
            }
        }
    }
}
