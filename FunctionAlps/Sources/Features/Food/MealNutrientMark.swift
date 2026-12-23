import SwiftUI

/// A nutrient's structure or element; its letters, or the bare chain of a fat, when the app has no drawing of it.
struct MealNutrientMark: View {
    let field: String
    let lineScale: CGFloat

    var body: some View {
        let page = MealNutrientKeys.page(field)
        Group {
            if let page, NutrientCatalog.elements[page] != nil || MoleculeData.of(page) != nil {
                MicroMolecule(nutrientKey: page, lineScale: lineScale)
            } else if let letters = MealNutrientKeys.letters[field] {
                GeometryReader { geo in
                    Text(letters).font(.custom("DMSerifDisplay-Regular", fixedSize: min(geo.size.width, geo.size.height) * 0.62))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                MealFatChain().stroke(Color.white, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Carbon after carbon: what every fatty acid is.
private struct MealFatChain: Shape {
    func path(in rect: CGRect) -> Path {
        let step: CGFloat = rect.width / 9
        var path = Path()
        for i in 0...9 {
            let point = CGPoint(x: rect.minX + CGFloat(i) * step, y: rect.midY + (i % 2 == 0 ? step * 0.4 : -step * 0.4))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// A slow float, each at its own pace. The animation belongs to this movement only, so nothing else on the card drifts with it.
struct MealFloat: ViewModifier {
    let seed: Double
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(up ? 3.5 : -3.5))
            .offset(y: up ? -3 : 3)
            .animation(reduceMotion ? nil : .easeInOut(duration: 4 + seed * 0.6).repeatForever(autoreverses: true), value: up)
            .onAppear { if !reduceMotion { up = true } }
    }
}
