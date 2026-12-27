import SwiftUI

/// "Your rhythm": today's meals as hills and movement as thin orange bands. A tap opens the rhythm.
struct HubRhythmCard: View {
    /// Nil until the member's week is known.
    let today: FoodDay?
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.push(.foodLife(.rhythm)) } label: {
            VStack(alignment: .leading, spacing: 10) {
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
                if let today { RhythmDayCurve(day: today, labelled: true).frame(height: 176) }
            }
            .fuelGroundCard(.night)
        }
        .buttonStyle(.plain)
    }
}

/// "Your kitchen": the hob, the few figures, and the kitchen's pages.
struct HubKitchenCard: View {
    let life: FoodLife
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "hub.kitchen", defaultValue: "Your kitchen")).font(FATypography.display(27, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            line(LifeSummary.household(life) ?? LifeSummary.title(.household), .household)
            line(life.cooking.map { DialWords.duration($0.weekdayMinutes) } ?? LifeSummary.title(.cooking), .prep)
            line(LifeSummary.budget(life) ?? LifeSummary.title(.budget), .budget)
            VStack(spacing: 0) {
                row(String(localized: "life.hub.pantry", defaultValue: "What is at home"), .pantry)
                row(String(localized: "life.hub.recipes", defaultValue: "Recipes"), .recipes)
                row(String(localized: "life.hub.menu", defaultValue: "Eating out"), .menu)
            }
            .frame(maxWidth: 200)
            .padding(.top, 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottomTrailing) {
            FineArt(.hob).frame(width: 244, height: 244).offset(x: 128, y: 40)
        }
        .fuelGroundCard(.digest)
    }

    private func line(_ text: String, _ page: FoodLifePage) -> some View {
        Button { router.push(.foodLife(page)) } label: {
            Text(text).font(FATypography.sans(15, relativeTo: .callout)).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 32, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
