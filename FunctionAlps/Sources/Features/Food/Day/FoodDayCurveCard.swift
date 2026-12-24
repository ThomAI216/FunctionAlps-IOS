import SwiftUI

/// Today hour by hour, on the day's page (owner, 2026-12-24): the food day's drawing with its digestion, and under it, on the same hours,
/// the caffeine as it leaves the body and the supplements at the time they were taken. It reads what it shows and follows every change.
struct FoodDayCurveSection: View {
    /// Today's meals.
    let meals: [MealLog]

    static let anchor = "macros.curve"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "food.curve.title", defaultValue: "Your day, hour by hour"))
            FoodDayLive(meals: meals) { picture, lanes in
                VStack(alignment: .leading, spacing: 14) {
                    FoodDayCurveCard(picture: picture, lanes: lanes)
                    FoodDayCurveNotes(lanes: lanes)
                }
            }
        }
        .id(Self.anchor)
    }
}

private struct FoodDayCurveCard: View {
    let picture: FoodDayPicture
    let lanes: FoodDayLanes

    private static let drawing: CGFloat = 200

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            FoodDayDrawing(picture: picture).frame(height: Self.drawing)
            FoodDayLanesDrawing(picture: picture, lanes: lanes, inset: FoodDayPainter.inset(Double(Self.drawing)))
            if picture.nothingEaten { FoodDayQuiet().padding(.horizontal, 20).padding(.top, 14) }
            legend.padding(.horizontal, 20).padding(.top, 16)
        }
        .padding(.top, 12).padding(.bottom, 20)
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ground }
        .clipShape(shape)
        .fuelClock()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FoodDayWords.spoken(picture))
        .accessibilityValue(lanes.spoken)
    }

    /// A soft shade at the foot, where the orange would swallow the bands and the small names.
    private var ground: some View {
        FuelGround(.foodDay).overlay {
            LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: Color.black.opacity(0.36), location: 0.72)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        }
    }

    private var legend: some View {
        FlowLayout(spacing: 9) {
            if !picture.nothingEaten {
                key(FoodDayInk.meal, String(localized: "life.dial.meals", defaultValue: "Meals"))
                key(FoodDayInk.digestion, String(localized: "marker.digestion", defaultValue: "Digestion"))
            }
            if picture.hasAmounts {
                key(FoodDayInk.protein, String(localized: "macros.protein", defaultValue: "Protein"))
                key(FoodDayInk.carbs, String(localized: "macros.carbs", defaultValue: "Carbs"))
                key(FoodDayInk.fat, String(localized: "macros.fats", defaultValue: "Fats"))
            }
            if !lanes.cups.isEmpty { key(FoodDayInk.caffeine, String(localized: "drinks.caffeine", defaultValue: "Caffeine")) }
            if !lanes.pills.isEmpty { key(FoodDayInk.supplement, String(localized: "supp.plan.title", defaultValue: "Supplements")) }
            if picture.meals.contains(where: { $0.state == .coming }) { planned }
        }
    }

    /// The dashed hill of a meal still to come.
    private var planned: some View {
        HStack(spacing: 5) {
            HStack(spacing: 2.5) {
                ForEach(0..<3, id: \.self) { _ in Capsule().fill(FoodDayInk.color(FoodDayInk.meal, 0.7)).frame(width: 2.5, height: 2) }
            }
            .frame(width: 12)
            Text(String(localized: "clientplan.programme.planned", defaultValue: "Planned")).font(FATypography.sans(12.5, relativeTo: .caption))
        }
    }

    private func key(_ colour: FoodDayInk.RGB, _ word: String) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(FoodDayInk.color(colour)).frame(width: 12, height: 3)
            Text(word).font(FATypography.sans(12.5, relativeTo: .caption))
        }
    }
}

/// Where the bands come from: said once, small, under the card. No advice.
private struct FoodDayCurveNotes: View {
    let lanes: FoodDayLanes

    private var lines: [String] {
        var lines: [String] = []
        if lanes.cups.contains(where: { $0.mg != nil }) {
            lines.append(String(localized: "food.curve.caffeine", defaultValue: "Caffeine: on average, half of it has left the body after about 4 hours, from 2 to 8 depending on the person (EFSA, 2015). The band shows that average, not a measurement."))
        }
        if !lanes.pills.isEmpty {
            lines.append(String(localized: "food.curve.supplements", defaultValue: "Supplements: a band only where our team has approved how long one acts."))
            if lanes.hasBands { lines.append(String(localized: "supp.wheel.bodies", defaultValue: "These times are approximate: every body is different.")) }
        }
        return lines
    }

    var body: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines, id: \.self) { line in
                    Text(line).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
