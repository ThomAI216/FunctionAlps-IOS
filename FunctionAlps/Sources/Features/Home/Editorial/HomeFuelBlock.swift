import SwiftUI

/// The meal scan and, beside it, what today's meals hold against the member's own targets. Without targets only the scan shows.
struct HomeFuelBlock: View {
    let scanTitle: String
    let bars: [HomeFuel.Bar]
    /// Nutrients today's ticked supplements brought: said beside the food, never counted in its bars. 0 = nothing to say.
    var supplementNutrients = 0
    let onScan: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            HomeScanTile(title: scanTitle, fades: !bars.isEmpty, action: onScan)
                .frame(maxWidth: bars.isEmpty ? .infinity : 168)
            if !bars.isEmpty {
                NavigationLink(value: Route.macros) {
                    VStack(alignment: .leading, spacing: 11) {
                        ForEach(bars) { HomeFuelBar(item: $0) }
                        if supplementNutrients > 0 { HomeSupplementsLine(count: supplementNutrients) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 20)
            }
        }
        .frame(height: supplementNutrients > 0 && !bars.isEmpty ? 216 : 196)
        .modifier(HomeDeepCard(look: .food))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// What today's ticked supplements brought, under the food's bars.
struct HomeSupplementsLine: View {
    let count: Int
    var size: CGFloat = 12

    var body: some View {
        Text(count == 1
            ? String(localized: "home.fuel.supplements.one", defaultValue: "Supplements: 1 nutrient")
            : String(localized: "home.fuel.supplements.many", defaultValue: "Supplements: \(count) nutrients"))
            .font(FATypography.sans(size, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.86))
            .lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityLabel(count == 1
                ? String(localized: "home.fuel.supplements.a11y.one", defaultValue: "From your supplements today: 1 nutrient, not counted in the food above")
                : String(localized: "home.fuel.supplements.a11y.many", defaultValue: "From your supplements today: \(count) nutrients, not counted in the food above"))
    }
}

/// One of the food's bars: its name, how much of the member's own target, the colour of its kind. `wide` = in the recipe's card.
struct HomeFuelBar: View {
    let item: HomeFuel.Bar
    var wide = false

    var body: some View {
        VStack(alignment: .leading, spacing: wide ? 7 : 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title).font(FATypography.sans(size, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(wide ? 1 : 0.86))
                Spacer(minLength: 2)
                Text(amount).font(FATypography.sans(size, .semibold, relativeTo: .footnote)).monospacedDigit()
                    .layoutPriority(1)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(wide ? 0.18 : 0.16))
                    if item.fraction > 0 {
                        // The colour spans the whole bar, so a short fill shows only its first tones.
                        LinearGradient(stops: gradient, startPoint: .leading, endPoint: .trailing)
                            .frame(width: max(6, geo.size.width * CGFloat(item.fraction)))
                            .clipShape(Capsule())
                    }
                }
            }
            .frame(height: wide ? 8 : 6)
        }
        .accessibilityElement(children: .combine)
    }

    private var size: CGFloat { wide ? 15 : 13 }

    private var amount: String {
        guard let value = item.value else { return "–" }
        if item.kind == .micros { return "\(value) / 100" }
        return String(localized: "home.fuel.grams", defaultValue: "\(value) / \(item.target) g")
    }

    private var title: String {
        switch item.kind {
        case .protein: String(localized: "macros.protein", defaultValue: "Protein")
        case .carbs: String(localized: "macros.carbs", defaultValue: "Carbs")
        case .fats: String(localized: "macros.fats", defaultValue: "Fats")
        case .fibre: String(localized: "ob.nutrition.i2", defaultValue: "Fibre")
        case .micros: String(localized: "micros.title", defaultValue: "Micronutrients")
        }
    }

    private var gradient: [Gradient.Stop] {
        switch item.kind {
        case .protein: FuelTint.protein.stops
        case .carbs: FuelTint.carbs.stops
        case .fats: FuelTint.fat.stops
        case .fibre: FuelTint.fibre.stops
        case .micros: FuelTint.micros.stops
        }
    }
}

/// The plate with the scan line passing over it. A tap opens the camera. Also the Food tab's scan card.
struct HomeScanTile: View {
    let title: String
    /// The picture melts into the card, toward the bars.
    let fades: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scanning = false

    var body: some View {
        Button(action: action) {
            // One plain surface takes the touch, edge to edge; everything drawn on it lets touches through.
            Color.clear
                .overlay { picture.allowsHitTesting(false) }
                .clipped()
                .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: fades ? 0.72 : 1), .init(color: .black.opacity(fades ? 0 : 1), location: 1)], startPoint: .leading, endPoint: .trailing) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .onAppear {
            guard !reduceMotion, !scanning else { return }
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) { scanning = true }
        }
    }

    private var picture: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Color(hex: 0x1B1A17)
                if let plate = FAMedia.image("plate-demo", ext: "jpg") {
                    Image(uiImage: plate).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                }
                if !reduceMotion { band(geo.size.height) }
                chip(String(localized: "home.scan.chickpeas", defaultValue: "Chickpeas"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.top, 60).padding(.trailing, 44)
                chip(String(localized: "home.scan.avocado", defaultValue: "Avocado"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(.top, 104).padding(.leading, 14)
                LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.7)], startPoint: .top, endPoint: .bottom).frame(height: 62)
                caption
            }
        }
    }

    private var caption: some View {
        HStack {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            Image(systemName: "camera").font(.system(size: 16, weight: .medium)).accessibilityHidden(true)
        }
        .foregroundStyle(Color.white)
        .padding(.leading, 18).padding(.trailing, fades ? 10 : 20).padding(.bottom, 16)
    }

    private func band(_ height: CGFloat) -> some View {
        let glow = Color(hex: 0x9BE0B0)
        return LinearGradient(colors: [glow.opacity(0), glow.opacity(0.28), Color.white.opacity(0.6), glow.opacity(0.28), glow.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: 56)
            .frame(maxHeight: .infinity, alignment: .top)
            .offset(y: scanning ? height - 40 : -30)
            .allowsHitTesting(false)
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(FATypography.sans(11, .semibold, relativeTo: .caption2)).foregroundStyle(FAColor.charcoal)
            .padding(.horizontal, 8).frame(height: 22)
            .background(Color.white.opacity(0.94), in: Capsule())
            .dynamicTypeSize(...DynamicTypeSize.large)
            .allowsHitTesting(false)
    }
}
