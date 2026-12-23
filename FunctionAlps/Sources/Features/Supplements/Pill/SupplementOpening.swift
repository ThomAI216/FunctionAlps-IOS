import SwiftUI

/// The top of one supplement's page: its pill opens on what it really contains. Without a known composition the pill stays closed,
/// as nothing may come out that is not in it. Words stand below the drawing, never in its way.
struct SupplementOpening: View {
    let supplement: Supplement

    /// The title wraps after some eighteen letters of the serif.
    static func titleLines(_ name: String) -> Int { min(3, max(1, (name.count + 17) / 18)) }

    var body: some View {
        let keys = SupplementContents.keys(supplement).filter { !MoleculeDriftCast.inside([$0]).items.isEmpty }
        if keys.isEmpty {
            CapsuleInstrument(ingredients: supplement.product?.facts.count ?? 0).frame(height: 118).padding(.vertical, 14)
        } else {
            PillOpeningView(cast: .inside(keys), zone: 270, titleLines: Self.titleLines(supplement.name))
        }
    }
}
