import SwiftUI

/// "Your day so far", the first card of Food (approved picture `OwnFood`, 2026-12-23) and, on Trends, the one above the food scores: how
/// many meals the day holds and their energy, the five instruments with what they brought, and the way to the camera. Wherever it is
/// touched it opens the day's page; from there one goes on to a nutrient. Only "Your targets" and the camera keep a touch of their own.
/// Its ground is a neutral grey glass, so that each drawing keeps its own colour on both pages (owner, 2026-12-24).
struct FoodDayCard: View {
    /// Today's meals.
    let meals: [MealLog]
    let profile: MemberProfile?
    let onScan: () -> Void

    private static let radius: CGFloat = 34

    @Environment(AppRouter.self) private var router
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dynamicTypeSize) private var typeSize

    private var counts: FoodDayCounts { FoodDayCounts(drinks: dependencies.drinks.clockToday, supplements: dependencies.supplements.rows()) }
    private var title: String { String(localized: "coach.card.today", defaultValue: "Your day so far") }
    private var energy: String? { FoodDayEnergy.line(FoodDayTotals(meals: meals).kcal, target: profile?.targetCalories) }
    /// Known, and without the weight, height and age that the targets are worked out from.
    private var lacksBody: Bool { profile.map { !$0.hasBodyData } ?? false }

    var body: some View {
        let shares = FuelShare.all(meals: meals, profile: profile)
        VStack(alignment: .leading, spacing: 18) {
            // Only shown: the touch goes through to the button behind, and VoiceOver reads that one.
            VStack(alignment: .leading, spacing: 18) {
                words
                FuelInstrumentRow(shares: shares, large: true).padding(.horizontal, -6)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            targets
            FuelButton(title: FoodScanTop.scan(at: HomeClock.hour()), onDeep: true, action: onScan)
        }
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { wholeCard(shares) }
        .groundPane(radius: Self.radius, grey: true)
        .accessibilityElement(children: .contain)
        // On Trends nobody else reads them.
        .task { if dependencies.drinks.today == nil { await dependencies.drinks.load() } }
        .task { if case .idle = dependencies.supplements.phase { await dependencies.supplements.load() } }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// As large as the card, behind what it shows and behind the two touches of their own.
    private func wholeCard(_ shares: [FuelShare]) -> some View {
        Button { router.push(.macros) } label: {
            Color.clear.contentShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
        }
        .buttonStyle(FoodDayPress(radius: Self.radius))
        .accessibilityLabel(spoken)
        .accessibilityValue(shares.map(\.spoken).joined(separator: ". "))
        .accessibilitySortPriority(1)
    }

    private var spoken: String {
        let lines: [String] = [title, FoodScanTop.count(meals.count), energy ?? ""] + counts.spoken
        return lines.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Text(title).font(FATypography.display(27, relativeTo: .title2)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if !typeSize.isAccessibilitySize { FoodDaySigns(counts: counts) }
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
            }
            Text(FoodScanTop.count(meals.count)).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.9)
            if let energy {
                Text(energy).font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit().opacity(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Very large words leave them no room beside the title.
            if typeSize.isAccessibilitySize, !counts.isEmpty { FoodDaySigns(counts: counts).padding(.top, 6) }
        }
        .multilineTextAlignment(.leading)
    }

    /// One quiet line, 44 points high to the finger and less to the eye.
    private var targets: some View {
        NavigationLink(value: Route.nutritionTargets) {
            HStack(spacing: 4) {
                Text(lacksBody ? String(localized: "rhythm.setTargets", defaultValue: "Set my targets") : String(localized: "life.week.targets", defaultValue: "Your targets"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -14)
    }
}

/// The card has nothing of its own to dim under the finger: it lightens a little.
private struct FoodDayPress: ButtonStyle {
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.white.opacity(configuration.isPressed ? 0.07 : 0))
        }
    }
}
