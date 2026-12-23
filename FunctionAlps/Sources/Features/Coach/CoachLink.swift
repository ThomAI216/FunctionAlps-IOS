import SwiftUI

/// The way into the coach, for the food pages: one light row, "Ask Orbi about your protein". Draws nothing while the
/// feature is off (`CoachFeature`). Topics: `protein`, `carbs`, `fat`, `kcal`, a `NutrientCatalog` key, or nil.
struct CoachLink: View {
    let topic: String?
    @Environment(\.groundInk) private var ground

    var body: some View {
        if CoachFeature.isOn { row }
    }

    private var row: some View {
        NavigationLink(value: Route.nutritionCoach(topic: topic)) {
            HStack(spacing: 12) {
                FAOrbMark(size: 34, tone: ground.orb)
                Text(CoachTopics.linkTitle(topic))
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(ground.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ground.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .fuelPane(radius: 22, padding: 12)
        }
        .buttonStyle(.plain)
    }
}
