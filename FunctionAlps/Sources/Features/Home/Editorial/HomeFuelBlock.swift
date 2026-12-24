import SwiftUI

/// "Fuel today" (owner, 2026-12-23): the food day drawn in small, then protein, carbs, fats, fibre and micronutrients, each filled to its
/// share, with the caffeine and the supplements under it on the same hours. The drawing opens Food, each instrument its page, the glass pill the camera.
struct HomeFuelBlock: View {
    let scanTitle: String
    /// Today's meals.
    let meals: [MealLog]
    let profile: MemberProfile?
    /// Nutrients today's ticked supplements brought: said beside the food, never counted in it. 0 = nothing to say.
    var supplementNutrients = 0
    let onScan: () -> Void
    @Environment(AppRouter.self) private var router

    private static let drawing: CGFloat = 112

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The drawing reaches up behind the title's foot, never over the pill's touch.
            header.zIndex(1)
            day.padding(.top, -12)
            FuelInstrumentRow(shares: FuelShare.all(meals: meals, profile: profile)) { router.push($0.route) }
                .padding(.horizontal, 12).padding(.top, 4)
            if supplementNutrients > 0 { HomeSupplementsLine(count: supplementNutrients).padding(.horizontal, 18).padding(.top, 10) }
        }
        .padding(.top, 10).padding(.bottom, 16)
        .foregroundStyle(Color.white)
        .background { FuelGround(.foodDay) }
        .modifier(DeepCardRim())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                title.fixedSize()
                Spacer(minLength: 0)
                FuelScanPill(title: scanTitle, action: onScan)
            }
            // A long word for the meal, or large text: the title goes above.
            VStack(alignment: .leading, spacing: 6) {
                title
                FuelScanPill(title: scanTitle, action: onScan).padding(.leading, -8)
            }
            .padding(.top, 8).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 20).padding(.trailing, 12)
    }

    private var title: some View {
        Text(String(localized: "home.fuel.title", defaultValue: "Fuel today")).font(FATypography.display(22, relativeTo: .title2))
            .accessibilityAddTraits(.isHeader)
    }

    private var day: some View {
        FoodDayLive(meals: meals) { picture, lanes in
            Button { router.tab = .food } label: {
                VStack(alignment: .leading, spacing: 0) {
                    FoodDayDrawing(picture: picture).frame(height: Self.drawing)
                    // The same lanes and hours as on the day's page; nothing drunk or taken yet: the drawing alone, as before.
                    if !lanes.hours.isEmpty { FoodDayLanesDrawing(picture: picture, lanes: lanes, inset: FoodDayPainter.inset(Double(Self.drawing)), small: true) }
                    if picture.nothingEaten { FoodDayQuiet().padding(.horizontal, 14).padding(.vertical, 6) }
                }
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(FoodDayWords.spoken(picture))
            .accessibilityValue(lanes.spoken)
            .accessibilityHint(String(localized: "home.fuel.openHint", defaultValue: "Opens Food"))
            .accessibilityAddTraits(.isButton)
        }
    }
}

/// "Scan lunch" in clear glass with white words, for a deep ground.
struct FuelScanPill: View {
    let title: String
    let action: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "camera").font(.system(size: 15, weight: .medium)).accessibilityHidden(true)
                Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).lineLimit(1)
            }
            .foregroundStyle(Color.white)
            .padding(.leading, 13).padding(.trailing, 16)
            .frame(minHeight: 44)
            .background { glass }
            .overlay { rim }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var glass: some View {
        if reduceTransparency {
            Capsule().fill(Color(hex: 0x1D5B4C))
        } else {
            ZStack {
                // The dark form of the material stays clear on the green; the light one turns milky under white words.
                Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(0.55)
                Capsule().fill(LinearGradient(colors: [Color.white.opacity(0.28), Color.white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
    }

    private var rim: some View {
        Capsule()
            .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.6), Color.white.opacity(0.26)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            .allowsHitTesting(false)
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
