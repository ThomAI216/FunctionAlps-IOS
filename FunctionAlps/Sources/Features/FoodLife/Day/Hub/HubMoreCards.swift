import SwiftUI

/// "Your rhythm": today's meals as hills and movement as orange bands, with what it is built on underneath.
struct HubRhythmCard: View {
    /// Nil until the member's week is known.
    let today: FoodDay?
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { router.push(.foodLife(.rhythm)) } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "rhythm.title", defaultValue: "Your rhythm")).font(FATypography.display(27, relativeTo: .title2))
                        Text(String(localized: "hub.rhythm.line", defaultValue: "What you eat, around how you move")).font(FATypography.sans(15, relativeTo: .callout))
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let today { RhythmDayCurve(day: today, labelled: true).frame(height: 176) }
            FuelFlow {
                HubPill(title: LifeSummary.title(.sleep)) { router.push(.foodLife(.sleep)) }
                HubPill(title: LifeSummary.title(.work)) { router.push(.foodLife(.work)) }
                HubPill(title: LifeSummary.title(.training)) { router.push(.foodLife(.sport)) }
            }
        }
        .fuelGroundCard(.night)
    }
}

/// "Your kitchen": a sprig, the few figures, and the kitchen's pages.
struct HubKitchenCard: View {
    let life: FoodLife
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "hub.kitchen", defaultValue: "Your kitchen")).font(FATypography.display(27, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            FuelFlow {
                HubPill(title: LifeSummary.household(life) ?? LifeSummary.title(.household)) { router.push(.foodLife(.household)) }
                HubPill(title: life.cooking.map { DialWords.duration($0.weekdayMinutes) } ?? LifeSummary.title(.cooking)) { router.push(.foodLife(.prep)) }
                HubPill(title: LifeSummary.budget(life) ?? LifeSummary.title(.budget)) { router.push(.foodLife(.budget)) }
            }
            VStack(spacing: 0) {
                row(String(localized: "life.hub.pantry", defaultValue: "What is at home"), .pantry)
                row(String(localized: "life.hub.recipes", defaultValue: "Recipes"), .recipes)
                row(String(localized: "life.hub.menu", defaultValue: "Eating out"), .menu)
            }
            .frame(maxWidth: 210)
            .padding(.top, 44)
        }
        .background(alignment: .bottomTrailing) {
            FineArt(.sprig).frame(width: 170, height: 210).offset(x: 10, y: 20)
        }
        .fuelGroundCard(.green)
    }

    private func row(_ title: String, _ page: FoodLifePage) -> some View {
        Button { router.push(.foodLife(page)) } label: {
            HStack {
                Text(title).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            }
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
