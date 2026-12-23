import SwiftUI

/// The slot for a food's pictogram, 40 pt. The drawn set (`FoodGlyph(name:)`) comes from its own branch: when it lands, it replaces the
/// line drawing of `MealArt` that stands here. Decorative: the row says the food.
struct MealFoodMark: View {
    let item: MealItem
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 40

    /// By energy: a gram of fat weighs more than a gram of the others.
    private var tint: FuelTint {
        let parts: [(tint: FuelTint, kcal: Double)] = [(.protein, (item.proteinG ?? 0) * 4), (.carbs, (item.carbsG ?? 0) * 4), (.fat, (item.fatG ?? 0) * 9)]
        guard let most = parts.max(by: { $0.kcal < $1.kcal }), most.kcal > 0 else { return .fibre }
        return most.tint
    }

    var body: some View {
        let motif = MealArtMotif.of(MealArtInput.Food(name: item.name, category: item.category))
        Canvas { context, size in
            let r: Double = Double(min(size.width, size.height)) * 0.39
            let pen = MealArtPen(context: context).moved(Double(size.width) / 2, Double(size.height) / 2)
            MealArtDrawing(pen: pen, r: r, t: 3, s: 0.4).draw(motif)
        }
        .frame(width: side, height: side)
        .background { Circle().fill(LinearGradient(colors: [tint.deep, tint.main], startPoint: .topLeading, endPoint: .bottomTrailing)) }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
