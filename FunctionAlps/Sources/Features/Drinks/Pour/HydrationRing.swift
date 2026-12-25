import SwiftUI

/// The small halo beside the sentence: a full turn is water. Milk runs half a turn further, wine leaves it open. A strong alcohol turns the other
/// way, in a warm colour, with an arrow that leads out: the opposite sign, also without its colour.
struct HydrationRing: View {
    let state: DrinkHydration
    @ScaledMetric(relativeTo: .subheadline) private var side: CGFloat = 30
    /// 0 to 1: the line draws itself when the drink changes.
    @State private var drawn: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HydrationTurn(state: state, drawn: drawn, colours: state == .dehydrates ? HydrationSign.warm : HydrationSign.water)
            .frame(width: side, height: side)
            .onAppear { draw() }
            .onChange(of: state) { _, _ in draw() }
            .accessibilityHidden(true)
    }

    private func draw() {
        guard !reduceMotion else { drawn = 1; return }
        drawn = 0
        withAnimation(.easeOut(duration: 0.7)) { drawn = 1 }
    }
}

private struct HydrationTurn: View, Animatable {
    let state: DrinkHydration
    var drawn: Double
    let colours: [Color]

    nonisolated var animatableData: Double {
        get { drawn }
        set { drawn = newValue }
    }

    var body: some View {
        let state = self.state, drawn = self.drawn, colours = self.colours
        Canvas { context, size in
            let ink = GraphicsContext.Shading.linearGradient(Gradient(colors: colours), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height))
            HydrationSign.draw(context, state: state, middle: CGPoint(x: size.width / 2, y: size.height / 2), radius: Double(size.width) * 0.285, line: Double(size.width) * 0.1, ink: ink, drawn: drawn)
        }
    }
}

/// The sign itself, for the halo and for the small rings of the drinks page.
enum HydrationSign {
    static let water = [Color(hex: 0xB4F1FF), Color(hex: 0x3FBBFF), Color(hex: 0x2A7BFF)]
    static let warm = [Color(hex: 0xFFE0A3), Color(hex: 0xFF9D4D), Color(hex: 0xF0553A)]

    static func draw(_ context: GraphicsContext, state: DrinkHydration, middle: CGPoint, radius: Double, line: Double, ink: GraphicsContext.Shading, drawn: Double = 1) {
        let pen = StrokeStyle(lineWidth: CGFloat(line), lineCap: .round, lineJoin: .round)

        // From the top, `turns` of the circle; below zero against the clock.
        func arc(_ turns: Double, _ radius: Double) -> Path {
            var path = Path()
            let steps = max(2, Int(abs(turns) * 72))
            for i in 0...steps {
                let angle: Double = Double(i) / Double(steps) * turns * 2 * .pi
                let point = CGPoint(x: Double(middle.x) + sin(angle) * radius, y: Double(middle.y) - cos(angle) * radius)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            return path
        }

        context.stroke(arc(1, radius), with: .color(Color.white.opacity(0.2)), style: pen)
        switch state {
        case .like: context.stroke(arc(drawn, radius), with: ink, style: pen)
        case .less: context.stroke(arc(0.72 * drawn, radius), with: ink, style: pen)
        case .longer:
            context.stroke(arc(min(1, drawn * 1.5), radius), with: ink, style: pen)
            if drawn > 2.0 / 3 { context.stroke(arc((drawn * 1.5 - 1), radius + line * 1.55), with: ink, style: pen) }
        case .dehydrates:
            let turns: Double = -0.62 * drawn
            context.stroke(arc(turns, radius), with: ink, style: pen)
            // The head of the arrow, at the end of the line and turned outwards.
            let angle: Double = turns * 2 * .pi
            let tip = CGPoint(x: Double(middle.x) + sin(angle) * radius, y: Double(middle.y) - cos(angle) * radius)
            let along: Double = angle + .pi
            var head = Path()
            for turn in [-0.72, 0.72] {
                let back: Double = along + .pi + turn
                head.move(to: tip)
                head.addLine(to: CGPoint(x: Double(tip.x) + cos(back) * line * 2.6, y: Double(tip.y) + sin(back) * line * 2.6))
            }
            if drawn > 0.4 { context.stroke(head, with: ink, style: pen) }
        }
    }
}

/// The halo and its sentence, in the type of the line under it, with the way to where it comes from.
struct HydrationLine: View {
    let state: DrinkHydration
    /// False for who does not drink it: then nothing is said about it.
    let alcohol: Bool
    @State private var about = false

    var body: some View {
        HStack(spacing: 10) {
            HydrationRing(state: state)
            Text(DrinkWords.hydration(state)).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
            Button { about = true } label: {
                Image(systemName: "info.circle").font(.system(size: 15, weight: .regular)).opacity(0.86)
                    .frame(width: 44, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "drinks.hydration.about.a11y", defaultValue: "Where this comes from"))
            Spacer(minLength: 0)
        }
        .sheet(isPresented: $about) { HydrationAbout(alcohol: alcohol).offGround() }
    }
}

/// What was measured, by whom, and what is our own reading of it.
struct HydrationAbout: View {
    let alcohol: Bool
    private static let maughan = URL(string: "https://doi.org/10.3945/ajcn.115.114769")
    private static let polhuis = URL(string: "https://doi.org/10.3390/nu9070660")

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                FuelHeading(String(localized: "drinks.hydration.about", defaultValue: "How a drink hydrates"))
                words(String(localized: "drinks.hydration.about.average", defaultValue: "Next to the same amount of water, on average. It is not a measurement of you."))
                words(!alcohol ? String(localized: "drinks.hydration.about.longer.dry", defaultValue: "Milk and drinks for oral rehydration stay longer: about one and a half times what stays of water after two hours. Coffee, tea, cola, orange juice and a sports drink did not differ from water.")
                    : String(localized: "drinks.hydration.about.longer", defaultValue: "Milk and drinks for oral rehydration stay longer: about one and a half times what stays of water after two hours. Coffee, tea, cola, orange juice, a sports drink and lager did not differ from water."))
                source(String(localized: "drinks.hydration.source.maughan", defaultValue: "Maughan and colleagues, 2016, 72 men"), Self.maughan)
                if alcohol {
                    words(String(localized: "drinks.hydration.about.alcohol", defaultValue: "Wine made men of 60 to 75 pass a little more water for a few hours than the same wine without alcohol. Spirits at 35 percent took a little more water out in the first two hours than the glass brought in. After four hours little of it was left, and over the whole day no difference was found."))
                    source(String(localized: "drinks.hydration.source.polhuis", defaultValue: "Polhuis and colleagues, 2017, 20 men"), Self.polhuis)
                    words(String(localized: "drinks.hydration.about.ours", defaultValue: "We say “a little less” from about 8 percent of alcohol and “dehydrates” from 35 percent. Between the strengths that were measured, that is our reading. The day’s total leaves out wine and anything stronger."))
                }
            }
            .padding(24)
            .padding(.top, 8)
            .steadyWidth()
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func words(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func source(_ name: String, _ url: URL?) -> some View {
        if let url {
            Link(destination: url) {
                Text(name).font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green).underline()
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .padding(.top, -12)
        }
    }
}
