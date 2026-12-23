import SwiftUI

// The sections of a nutrient page: the week, what brought it, where to find it, recipes, its neighbours.

/// Seven capsules against a dashed target. A day without a value stays empty and is said as "No data": never a zero.
struct MicroWeek: View {
    let tint: FuelTint
    let unit: String
    let target: Double?
    /// The line is the official reference, not the practice's target.
    var isReference = false
    let series: [(day: Date, value: Double?)]
    @ScaledMetric(relativeTo: .caption) private var columnHeight: CGFloat = 132
    @State private var shown: Double = 0

    private var values: [Double] { series.compactMap(\.value) }
    /// Room above the highest day for its number.
    private var ceiling: Double { MicroTrend.ceiling(values, target: target) * 1.08 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                FuelHeading(String(localized: "home.week.title", defaultValue: "Your week"))
                if let direction = MicroTrend.direction(values) {
                    Text(word(direction)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).fixedSize()
                }
            }
            columns
            if values.isEmpty { MicroCaption(MicroWords.noData) } else { MicroCaption(caption) }
        }
    }

    private var caption: String {
        let mean: Double = values.reduce(0, +) / Double(max(1, values.count))
        let amount = MicroAmount.text(mean, unit: unit)
        let average: String = values.count == series.count
            ? String(localized: "micros.week.average", defaultValue: "\(amount) a day on average.")
            : String(localized: "micros.week.average.some", defaultValue: "\(amount) a day on average, on the days with data.")
        guard target != nil else { return average }
        return average + " " + (isReference
            ? String(localized: "nutrient.week.reference", defaultValue: "The dashed line is the official reference.")
            : String(localized: "micros.week.target", defaultValue: "The dashed line is your target."))
    }

    private func word(_ direction: MicroTrend.Direction) -> String {
        switch direction {
        case .up: String(localized: "micros.trend.up", defaultValue: "Improving this week")
        case .down: String(localized: "micros.trend.down", defaultValue: "Trending down")
        case .stable: String(localized: "micros.trend.stable", defaultValue: "Stable this week")
        }
    }

    private var columns: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(Array(series.enumerated()), id: \.offset) { index, point in
                column(point.day, value: point.value, isToday: index == series.count - 1)
            }
        }
        .overlay(alignment: .top) { targetLine }
        .mountFill($shown, duration: 1.2)
    }

    private func column(_ day: Date, value: Double?, isToday: Bool) -> some View {
        let weekday = day.formatted(.dateTime.weekday(.wide))
        let spoken: String = value.map { MicroAmount.text($0, unit: unit) } ?? MicroWords.noData
        return VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                Capsule().fill(Color(hex: 0x1A1A16, opacity: 0.06))
                if let value { fill(value, isToday: isToday) }
            }
            .frame(width: 28, height: columnHeight)
            .overlay(alignment: .bottom) {
                if isToday, let value { todayValue(value) }
            }
            Text(day.formatted(.dateTime.weekday(.narrow)))
                .font(FATypography.sans(13, isToday ? .semibold : .regular, relativeTo: .caption))
                .foregroundStyle(isToday ? HomeTheme.day.ink : HomeTheme.day.muted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(weekday), \(spoken)")
    }

    private func height(_ value: Double) -> CGFloat { columnHeight * CGFloat(min(1, value / ceiling)) }

    private func fill(_ value: Double, isToday: Bool) -> some View {
        let full: CGFloat = max(value > 0 ? 6 : 0, height(value))
        return LinearGradient(stops: tint.stops, startPoint: .bottom, endPoint: .top)
            .frame(width: 28, height: full * CGFloat(shown))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isToday ? 1 : 0.62)
    }

    private func todayValue(_ value: Double) -> some View {
        Text(MicroAmount.number(value)).font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
            .fixedSize()
            .offset(y: -height(value) - 3)
            .opacity(shown)
    }

    @ViewBuilder private var targetLine: some View {
        if let target {
            MicroDashedLine()
                .stroke(Color(hex: 0x1A1A16, opacity: 0.38), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                .frame(height: 1.5)
                .offset(y: columnHeight * CGFloat(1 - target / ceiling))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct MicroDashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// The member's own meals that carried it: today's, or this week's while today has none.
struct MicroBroughtBy: View {
    let unit: String
    let today: [MicroContribution]
    let week: [MicroContribution]

    private var shown: [MicroContribution] { today.isEmpty ? week : today }

    var body: some View {
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                FuelHeading(today.isEmpty
                    ? String(localized: "micros.brought.week", defaultValue: "What brought it this week")
                    : String(localized: "micros.brought.today", defaultValue: "What brought it today"))
                ForEach(shown) { row($0) }
            }
        }
    }

    private func row(_ item: MicroContribution) -> some View {
        NavigationLink(value: Route.meal(item.meal.id)) {
            HStack(spacing: 14) {
                MealThumb(meal: item.meal, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.foods.isEmpty ? item.meal.displayName : item.foods.joined(separator: ", "))
                        .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).lineLimit(2)
                    Text(moment(item.meal)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Text(NutrientAmount.text(item.amount, unit: unit)).font(FATypography.sans(16, relativeTo: .body)).monospacedDigit()
                    .foregroundStyle(HomeTheme.day.ink).lineLimit(1).fixedSize()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func moment(_ meal: MealLog) -> String {
        let when: String = today.isEmpty
            ? meal.loggedAt.formatted(.dateTime.weekday(.wide))
            : Format.time(meal.loggedAt)
        guard let type = meal.mealType?.localizedName else { return when }
        return "\(type), \(when)"
    }
}

/// The catalogue's foods, each with what one portion brings and how much of the day that covers.
struct MicroWhereToFind: View {
    let nutrient: NutrientCatalog.Nutrient
    let target: Double?

    var body: some View {
        let portions = MicroPortion.list(nutrient, target: target)
        if !portions.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                FuelHeading(String(localized: "micros.where.title", defaultValue: "Where to find it"))
                ForEach(portions) { row($0) }
                if portions.contains(where: { $0.share != nil }) {
                    MicroCaption(String(localized: "micros.where.caption", defaultValue: "The line shows how much of your day one portion covers."))
                }
            }
        }
    }

    private func row(_ portion: MicroPortion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(portion.food).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(portion.amountText).monospacedDigit().multilineTextAlignment(.trailing)
            }
            .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            if let share = portion.share {
                FuelLine(fraction: share, tint: FuelTint(group: nutrient.groupKey), height: 8, onDeep: false)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(portion))
    }

    private func spoken(_ portion: MicroPortion) -> String {
        let base = "\(portion.food), \(portion.amountText)"
        guard let share = portion.share else { return base }
        let percent = Int((share * 100).rounded())
        return base + ", " + String(localized: "micros.where.share", defaultValue: "\(percent) percent of your day")
    }
}

/// Recipes that carry it. The page hands them over once they are read, so an empty or failing answer shows nothing at all.
struct MicroRecipes: View {
    let nutrient: NutrientCatalog.Nutrient
    let recipes: [RecipeSuggestion]

    var body: some View {
        if !recipes.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(String(localized: "micros.recipes.title", defaultValue: "Recipes that bring it"))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(recipes) { card($0) }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.horizontal, -20)
            }
        }
    }

    private func card(_ recipe: RecipeSuggestion) -> some View {
        NavigationLink(value: Route.recipe(recipe.id)) {
            VStack(alignment: .leading, spacing: 8) {
                picture(recipe)
                    .frame(width: 208, height: 136)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                Text(recipe.title).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).lineLimit(2)
                Text(details(recipe)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            .multilineTextAlignment(.leading)
            .frame(width: 208, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func picture(_ recipe: RecipeSuggestion) -> some View {
        Color.clear
            .overlay {
                if let path = recipe.imagePath, RecipePhoto.canShow(path) {
                    RecipePhoto(path: path)
                } else {
                    FuelGround(nutrient.groupKey.look)
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func details(_ recipe: RecipeSuggestion) -> String {
        var parts: [String] = []
        if let amount = recipe.nutrientAmount {
            let text = MicroAmount.text(amount, unit: nutrient.shortUnit)
            parts.append(String(localized: "micros.recipes.amount", defaultValue: "\(text) a portion"))
        }
        if let minutes = recipe.totalMinutes { parts.append(String(localized: "library.minutes", defaultValue: "\(minutes) min")) }
        return parts.joined(separator: ", ")
    }
}

/// The others of the same group, lowest today first.
struct MicroNeighbours: View {
    let nutrient: NutrientCatalog.Nutrient
    let day: MicroDay

    private var others: [MicroReading] {
        MicroDay.lowFirst(day.readings(in: nutrient.groupKey)).filter { $0.nutrient.key != nutrient.key }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 20) {
                    ForEach(others) { neighbour($0) }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
        }
    }

    private var title: String {
        switch nutrient.groupKey {
        case .vitamins: String(localized: "micros.others.vitamins", defaultValue: "Other vitamins")
        case .minerals: String(localized: "micros.others.minerals", defaultValue: "Other minerals")
        case .fattyAcids: String(localized: "micros.others.omegas", defaultValue: "Other omegas and choline")
        }
    }

    private func neighbour(_ reading: MicroReading) -> some View {
        NavigationLink(value: Route.microNutrient(reading.nutrient.key)) {
            VStack(spacing: 6) {
                MicroMark(reading: reading).frame(width: 88, height: 64)
                Text(reading.nutrient.shortName).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                Text(reading.percent.map { "\($0)%" } ?? reading.emptyWord ?? MicroWords.noData)
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
            .multilineTextAlignment(.center)
            .frame(width: 100)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.spoken)
        .accessibilityAddTraits(.isButton)
    }
}
