import SwiftUI

/// Shown on the plan screen when the member has no published plan but a DRAFT exists: they know a plan is coming,
/// they cannot read it. The stand-in is generic (bars, no words from the draft) and hidden from VoiceOver; the
/// card above it says what is happening.
struct DraftPlanPreparingView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                FuelHeading(String(localized: "plan.draft.title", defaultValue: "Your plan is being prepared"))
                Text(String(localized: "plan.draft.message", defaultValue: "Your care team is finishing your plan. We'll let you know as soon as it's ready."))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            placeholder
        }
    }

    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 18) {
            PlanPlaceholderLines(lines: 3)
            PlanPlaceholderLines(lines: 4)
            PlanPlaceholderLines(lines: 1, chips: true)
        }
        .blur(radius: 7)
        .opacity(0.75)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .fuelPane(radius: 36)
    }
}
