import SwiftUI

// The rest of the Trends page (approved mockup, 2026-12-22): the plan, the plates and the ways on. Everything floats on the
// page's cream ground; the only card is the plate with a photo.

// MARK: Your plan

/// Daily actions done against due, one bar a day, then each supplement with the days it was taken.
struct TrendsPlanBlock: View {
    let page: TrendsEngine.Page
    var supplementRows: [TrendsEngine.SupplementRow] = []

    var body: some View {
        let adherence = page.adherence
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "trends.plan.heading", defaultValue: "Your plan"))
            if adherence.due == 0 {
                quiet(String(localized: "trends.plan.empty", defaultValue: "No plan actions were due in this period."))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "\(adherence.done)").font(.system(size: 42, weight: .light)).tracking(-1.5).monospacedDigit()
                    Text(String(localized: "trends.plan.of", defaultValue: "of \(adherence.due) daily actions done"))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .foregroundStyle(HomeTheme.day.ink)
                .accessibilityElement(children: .combine)
                bars(adherence)
            }
            if !supplementRows.isEmpty {
                VStack(spacing: 0) { ForEach(supplementRows) { supplement($0) } }
                    .padding(.top, 2)
                    .id("trends.supplements")
            } else if !page.supplementNames.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(page.supplementNames.joined(separator: ", "))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    quiet(String(localized: "trends.plan.supplements.hint", defaultValue: "Tick them in your plan to see them here."))
                }
            }
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func bars(_ adherence: TrendsEngine.Adherence) -> some View {
        let n = adherence.days.count
        let gap: CGFloat = n >= 28 ? 4 : (n > 7 ? 7 : 14)
        return HStack(alignment: .top, spacing: gap) {
            ForEach(Array(adherence.days.enumerated()), id: \.element.id) { i, day in
                VStack(spacing: 6) {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(HomeTheme.day.tint.opacity(0.1))
                        if day.done > 0, day.due > 0 {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(LinearGradient(stops: [.init(color: Color(hex: 0x96C478), location: 0), .init(color: Color(hex: 0x37714A), location: 0.55), .init(color: Color(hex: 0x1F5138), location: 1)],
                                                     startPoint: .top, endPoint: .bottom))
                                .frame(height: max(8, 70 * CGFloat(day.done) / CGFloat(day.due)))
                        }
                    }
                    .frame(height: 70)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    // Four weeks carry a date every seventh day, wider than its bar.
                    Text(n < 28 ? TrendsFormat.weekdayInitial(day.day) : ((n - 1 - i) % 7 == 0 ? TrendsFormat.dayNumber(day.day) : " "))
                        .font(FATypography.sans(12, i == n - 1 ? .semibold : .regular, relativeTo: .caption))
                        .foregroundStyle(i == n - 1 ? HomeTheme.day.ink : HomeTheme.day.muted)
                        .fixedSize()
                        .frame(width: 8)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "trends.plan.a11y", defaultValue: "Daily actions done: \(adherence.done) of \(adherence.due)"))
    }

    private func supplement(_ row: TrendsEngine.SupplementRow) -> some View {
        let size: CGFloat = row.days.count > 7 ? 9 : 14
        // Four weeks of dots take a line of their own: beside the name they were wider than the screen.
        let long = row.days.count > 14
        let layout = long ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(row.name).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                .lineLimit(2).minimumScaleFactor(0.8)
                .frame(width: long ? nil : 98, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(row.days) { day in dot(SupplementLogic.mark(day), size: size).frame(maxWidth: .infinity) }
            }
            .accessibilityHidden(true)
            Text(row.due > 0 ? String(localized: "trends.supp.count", defaultValue: "\(row.taken) of \(row.due) days") : "")
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: long ? nil : 86, alignment: .trailing)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    /// Full = taken, half = partly, a ring = not taken, a speck = not due that day.
    @ViewBuilder
    private func dot(_ mark: SupplementLogic.DayMark, size: CGFloat) -> some View {
        let green = Color(hex: 0x37714A)
        switch mark {
        case .taken: Circle().fill(green).frame(width: size, height: size)
        case .partial:
            Circle().strokeBorder(green, lineWidth: 1.5)
                .overlay { Circle().trim(from: 0.25, to: 0.75).fill(green) }
                .frame(width: size, height: size)
        case .missed, .pending: Circle().strokeBorder(HomeTheme.day.tint.opacity(0.35), lineWidth: 1.5).frame(width: size, height: size)
        case .notDue: Circle().fill(HomeTheme.day.tint.opacity(0.2)).frame(width: 3, height: 3)
        }
    }
}

// MARK: What you ate, and how you felt

/// The newest plate with a photo, then the meals as lines: when, what, and the member's own word for how it sat. Never a score.
struct TrendsFoodBlock: View {
    let page: TrendsEngine.Page
    @State private var showAll = false

    private static let firstMeals = 5

    private struct Plate: Identifiable {
        let day: String
        let meal: TrendsEngine.FoodMeal
        var id: String { meal.id }
    }

    var body: some View {
        let all = page.food.flatMap { day in day.meals.reversed().map { Plate(day: day.day, meal: $0) } }
        let hero = all.prefix(Self.firstMeals + 1).first { $0.meal.photoPath != nil }
        let rest = all.filter { $0.id != hero?.id }
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "trends.food.title", defaultValue: "What you ate, and how you felt"))
            if all.isEmpty {
                Text(String(localized: "trends.food.empty", defaultValue: "No meals logged in this period yet."))
                    .font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
            }
            if let hero {
                NavigationLink(value: Route.meal(hero.id)) { card(hero) }.buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(showAll ? rest : Array(rest.prefix(Self.firstMeals))) { plate in
                    NavigationLink(value: Route.meal(plate.id)) { row(plate) }.buttonStyle(.plain)
                }
                if rest.count > Self.firstMeals {
                    TrendTextLink(title: showAll
                        ? String(localized: "trends.food.fewerMeals", defaultValue: "Show fewer meals")
                        : String(localized: "trends.food.moreMeals", defaultValue: "Show earlier meals"), chevron: false) { showAll.toggle() }
                }
            }
        }
    }

    private func card(_ plate: Plate) -> some View {
        HStack(spacing: 0) {
            MealPhotoView(path: plate.meal.photoPath, width: 196, height: 148, cornerRadius: 0)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.62), .init(color: .clear, location: 0.98)], startPoint: .leading, endPoint: .trailing) }
            VStack(alignment: .leading, spacing: 5) {
                Text("\(TrendsFormat.relativeDay(plate.day, today: page.today)), \(HealthFormat.clock(plate.meal.time))")
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.78))
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(plate.meal.name).font(FATypography.sans(18, relativeTo: .headline)).lineLimit(3).minimumScaleFactor(0.8)
                TrendFelt(meal: plate.meal, onDeep: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 18)
        }
        .frame(height: 148)
        .modifier(HomeDeepCard(look: .food))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
    }

    private func row(_ plate: Plate) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text(TrendsFormat.relativeDay(plate.day, today: page.today))
                Text(HealthFormat.clock(plate.meal.time)).monospacedDigit()
            }
            .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(width: 76, alignment: .leading)
            Text(plate.meal.name).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            TrendFelt(meal: plate.meal).frame(maxWidth: 126, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// How a meal sat: the member's own words behind a dot. The word is always there, so the colour is never the only sign.
struct TrendFelt: View {
    let meal: TrendsEngine.FoodMeal
    var onDeep = false

    private var tone: ReactionTone {
        for tone in [ReactionTone.strong, .mild, .positive] where meal.tones.contains(tone) { return tone }
        return .neutral
    }

    private var tint: Color {
        switch tone {
        case .positive: Color(hex: onDeep ? 0x8FD69B : 0x37714A)
        case .mild: Color(hex: onDeep ? 0xF5B27A : 0xD98324)
        case .strong: Color(hex: onDeep ? 0xFF8A7A : 0xD9483B)
        case .neutral: (onDeep ? Color.white : HomeTheme.day.muted).opacity(0.4)
        }
    }

    private var words: String {
        meal.words.isEmpty ? String(localized: "trends.meal.noReaction", defaultValue: "no reaction logged") : meal.words.prefix(2).joined(separator: ", ")
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle().fill(tint).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(words).font(FATypography.sans(onDeep ? 14 : 13, relativeTo: .footnote))
                .foregroundStyle(onDeep ? Color.white : HomeTheme.day.ink2)
                .multilineTextAlignment(.leading)
                .lineLimit(2).minimumScaleFactor(0.8)
        }
    }
}

// MARK: The ways on

/// The devices and the patterns the practitioner shared: lines, not cards.
struct TrendsWays: View {
    let page: TrendsEngine.Page

    var body: some View {
        VStack(spacing: 0) {
            ForEach(page.devices) { device in
                NavigationLink(value: Route.trendDevice(device.key)) { line(device.name, status(device)) { mark(device) } }
            }
            NavigationLink(value: Route.trendPatterns) {
                line(String(localized: "trends.patterns.row", defaultValue: "Patterns shared by your practitioner"),
                     String(localized: "trends.patterns.note", defaultValue: "Only what your practitioner has reviewed and shared appears here.")) { EmptyView() }
            }
        }
        .buttonStyle(.plain)
    }

    private func line<Mark: View>(_ title: String, _ detail: String?, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 14) {
            mark()
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(FATypography.sans(17, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                if let detail { Text(detail).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Oura is drawn as its ring; the others keep their own symbol.
    @ViewBuilder
    private func mark(_ device: TrendsEngine.Device) -> some View {
        Group {
            if device.key == "oura" {
                Circle().strokeBorder(HomeTheme.day.ink, lineWidth: 5).shadow(color: Color(hex: 0x16301F, opacity: 0.35), radius: 4, y: 4)
            } else {
                Image(systemName: WearableVendor.sourceSymbol(device.sourceId)).font(.system(size: 20)).foregroundStyle(WearableVendor.sourceTint(device.sourceId))
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }

    private func status(_ device: TrendsEngine.Device) -> String {
        let sync = device.lastSync.map { HealthFormat.clock($0) }
        if device.isAppleHealth {
            guard let sync else { return String(localized: "trends.device.phone", defaultValue: "This iPhone") }
            return String(localized: "trends.device.phoneSync", defaultValue: "This iPhone · last sync \(sync)")
        }
        guard let sync else { return String(localized: "trends.device.connected", defaultValue: "Connected") }
        return String(localized: "trends.device.connectedSync", defaultValue: "Connected · last sync \(sync)")
    }
}
