#if DEBUG
import SwiftUI

/// The board of the action drawings (approved picture "Les signes des actions"): the fifteen large, then small on the signals' colours.
/// Showcase only (`action-signs`).
struct ActionSignsShowcase: View {
    private static let bands: [(ActionSignal, [ActionSign])] = [
        (.energy, [.water, .light, .protein, .stretch, .cold]), (.sleep, [.bedtime, .screen, .light, .heat, .cold]),
        (.stress, [.breath, .writing, .walk, .bond, .stretch]), (.focus, [.focus, .screen, .breath, .writing, .walk]),
        (.digestion, [.meal, .walk, .water, .protein, .breath]), (.mood, [.bond, .writing, .light, .strength, .walk]),
    ]
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: Self.columns, spacing: 14) {
                    ForEach(ActionSign.allCases, id: \.self) { sign in ActionSignDrawing(sign: sign, ink: sign.tone, size: 58) }
                }
                .padding(.bottom, 10)
                ForEach(Self.bands, id: \.0) { signal, signs in band(signal, signs) }
            }
            .padding(.horizontal, 16).padding(.top, 12)
            .steadyWidth()
        }
        .foregroundStyle(Color.white)
        .background(Color(hex: 0x14182A).ignoresSafeArea())
    }

    private func band(_ signal: ActionSignal, _ signs: [ActionSign]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(signal.label).font(FATypography.sans(14, relativeTo: .footnote))
            LazyVGrid(columns: Self.columns, spacing: 8) {
                ForEach(signs, id: \.self) { sign in ActionSignDrawing(sign: sign, ink: sign.ink(on: signal.theme), size: 44) }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .actionCard(signal.theme)
    }
}
#endif
