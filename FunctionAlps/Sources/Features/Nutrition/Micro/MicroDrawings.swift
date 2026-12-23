import SwiftUI

// The drawings of the micronutrient pages: structures that draw themselves in, element tiles that fill up.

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

/// A mineral as the periodic table draws it, filling from the bottom with today's share of the target. It takes the width it
/// is given. Decorative: whoever holds it says the name and the share.
struct MicroElementTile: View {
    let nutrientKey: String
    /// Nil = nothing to fill it with (no value today).
    let percent: Int?
    var showsPercent = true
    var delay: Double = 0.2
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    private var level: Double { min(1, max(0, Double(percent ?? 0) / 100)) }

    var body: some View {
        Color.clear
            .aspectRatio(1 / 1.14, contentMode: .fit)
            .overlay { GeometryReader { geo in tile(width: geo.size.width) } }
            .task(id: percent) {
                if reduceMotion {
                    shown = level
                    return
                }
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                withAnimation(.easeOut(duration: 1.5)) { shown = level }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func tile(width: CGFloat) -> some View {
        let k: CGFloat = width / 76
        let shape = RoundedRectangle(cornerRadius: 18 * k, style: .continuous)
        return ZStack {
            LinearGradient(colors: [Color(hex: 0x123F55), Color(hex: 0x1A5E70)], startPoint: UnitPoint(x: 0.4, y: 0), endPoint: UnitPoint(x: 0.6, y: 1))
            MicroLiquid(level: shown)
            letters(k)
        }
        .foregroundStyle(Color.white)
        .clipShape(shape)
    }

    private func letters(_ k: CGFloat) -> some View {
        let element = NutrientCatalog.elements[nutrientKey]
        let small: CGFloat = max(11, 12 * k)
        return ZStack {
            Text(verbatim: element.map { "\($0.number)" } ?? "")
                .font(.system(size: small, weight: .medium))
                .padding(.leading, 9 * k).padding(.top, 7 * k)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Text(verbatim: element?.symbol ?? "")
                .font(.custom("DMSerifDisplay-Regular", fixedSize: 31 * k))
                .offset(y: showsPercent ? -2 * k : 2 * k)
            if showsPercent {
                Text(percent.map { "\($0)%" } ?? MicroWords.noData)
                    .font(.system(size: small, weight: .semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 4 * k).padding(.bottom, 7 * k)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
    }
}

/// The filling itself, with a slow edge. Still with Reduce Motion, off screen, in the background, and when empty or full.
private struct MicroLiquid: View {
    let level: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    private var rests: Bool { reduceMotion || !onScreen || scenePhase != .active || level <= 0 || level >= 1 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: rests)) { timeline in
            let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            MicroLiquidShape(level: level, phase: reduceMotion ? 0 : time * 0.9)
                .fill(LinearGradient(colors: [Color(hex: 0x2A9A9C), Color(hex: 0x5CC4B4)], startPoint: .bottom, endPoint: .top))
                .opacity(0.72)
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
    }
}

/// Everything under a slow wave at `level` (0 to 1 from the bottom).
private struct MicroLiquidShape: Shape {
    var level: Double
    let phase: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard level > 0 else { return path }
        let width = Double(rect.width), height = Double(rect.height)
        let top: Double = height * (1 - min(1, level))
        // No wave on a full tile: it would show an edge that is not there.
        let swell: Double = level >= 1 ? 0 : height * 0.018
        path.move(to: CGPoint(x: 0, y: height))
        let steps = 16
        for i in 0...steps {
            let q: Double = Double(i) / Double(steps)
            let y: Double = top + sin(q * 5.6 + phase) * swell + sin(q * 9.5 - phase * 0.7) * swell * 0.4
            path.addLine(to: CGPoint(x: q * width, y: y))
        }
        path.addLine(to: CGPoint(x: width, y: height))
        path.closeSubpath()
        return path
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

/// A nutrient small, on the sheet: its structure in its group's deep tone, or its element tile.
struct MicroMark: View {
    let reading: MicroReading

    var body: some View {
        if NutrientCatalog.elements[reading.nutrient.key] != nil {
            MicroElementTile(nutrientKey: reading.nutrient.key, percent: reading.percent).frame(width: 52)
        } else {
            MicroMolecule(nutrientKey: reading.nutrient.key, color: ink, lineScale: 1.5)
        }
    }

    /// The omegas' own deep tone is too light for thin lines on cream.
    private var ink: Color {
        reading.nutrient.groupKey == .fattyAcids ? Color(hex: 0x8F4A09) : FuelTint(group: reading.nutrient.groupKey).deep
    }
}
