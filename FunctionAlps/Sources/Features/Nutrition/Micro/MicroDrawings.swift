import SwiftUI

// Small drawings of the food pages: a structure that draws itself in, the white line on a colour, a nutrient's own mark.

/// A vitamin's or fatty acid's structure, drawing itself in once.
struct MicroMolecule: View {
    let nutrientKey: String
    var color: Color = .white
    var lineScale: CGFloat = 1
    var delay: Double = 0.2
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0

    var body: some View {
        MoleculeView(nutrientKey: nutrientKey, color: color, lineScale: lineScale, drawn: reduceMotion ? 1 : drawn)
            .task {
                guard drawn == 0 else { return }
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                withAnimation(.easeInOut(duration: 1.6)) { drawn = 1 }
            }
            .allowsHitTesting(false)
    }
}

/// The white line on a coloured tile.
struct MicroWhiteBar: View {
    let fraction: Double
    var height: CGFloat = 6
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.24))
                if fraction > 0 {
                    Capsule().fill(Color.white).frame(width: max(height, geo.size.width * CGFloat(min(1, fraction) * shown)))
                }
            }
        }
        .frame(height: height)
        .mountFill($shown, duration: 1.4)
        .accessibilityHidden(true)
    }
}

/// A nutrient small, on the sheet: its own model in its family's colour.
struct MicroMark: View {
    let reading: MicroReading

    var body: some View {
        NutrientModelView(nutrientKey: reading.nutrient.key, ink: .family(family))
    }

    private var family: NutrientFamily {
        switch reading.nutrient.groupKey {
        case .vitamins: .vitamins
        case .minerals: .minerals
        case .fattyAcids: .fattyAcids
        }
    }
}
