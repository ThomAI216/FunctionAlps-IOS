import SwiftUI

// The plan pages' look: the cream sheet (`fuelSheet`, `FuelScene`), a deep moving colour field for the cards that lead
// (`planDeep`), quiet glass for the rest (`fuelPane`) and serif headings (`FuelHeading`).

/// A large card on a deep colour field, white on top. A light veil keeps the words readable over the bright glows.
struct PlanDeepCard: ViewModifier {
    let look: FuelGround.Look

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        content
            .foregroundStyle(Color.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                FuelGround(look).overlay { Color.black.opacity(0.14).allowsHitTesting(false) }
            }
            .clipShape(shape)
            .contentShape(shape)
    }
}

extension View {
    func planDeep(_ look: FuelGround.Look) -> some View { modifier(PlanDeepCard(look: look)) }
}

/// The thin line between two rows.
struct PlanRule: View {
    var onDeep = false

    var body: some View {
        Rectangle().fill(onDeep ? Color.white.opacity(0.18) : HomeTheme.day.green.opacity(0.14))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// The chevron at the end of a row that opens something.
struct PlanChevron: View {
    var symbol = "chevron.right"
    var onDeep = false

    var body: some View {
        Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
            .foregroundStyle(onDeep ? Color.white.opacity(0.85) : HomeTheme.day.muted)
            .accessibilityHidden(true)
    }
}
