import SwiftUI

/// Micronutrient coverage over 14 days, with today's figure and what it rests on.
struct FoodMicrosPane: View {
    /// 14 days oldest first, nil where no meal carries micros.
    let trend: [Int?]
    let today: MicroCoverage.Overall?
    @State private var fill: Double = 0

    private var spoken: String {
        if let percent = today?.percent {
            return String(localized: "food.micros.a11y", defaultValue: "Micronutrient coverage over 14 days, today \(percent) percent")
        }
        return String(localized: "food.micros.a11y.none", defaultValue: "Micronutrient coverage over 14 days, no data today")
    }

    var body: some View {
        NavigationLink(value: Route.micronutrients) {
            VStack(alignment: .leading, spacing: 0) {
                Text(MicroWords.hubTitle).font(FATypography.sans(16, .medium, relativeTo: .headline))
                Spacer(minLength: 14)
                figures
                Text(MicroWords.pageTitle).font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.leading).padding(.top, 6)
            }
            .padding(20)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 166, alignment: .topLeading)
            .background {
                FuelGround(.micros).overlay(alignment: .topTrailing) {
                    MicroMolecule(nutrientKey: "vitamin_c").frame(width: 230, height: 170).opacity(0.5).offset(x: 34, y: -14)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityValue(basedOn ?? "")
        .accessibilityAddTraits(.isButton)
    }

    private var basedOn: String? {
        guard let today else { return nil }
        return String(localized: "micros.basedOn", defaultValue: "based on \(today.included) of \(today.total) nutrients")
    }

    private var figures: some View {
        HStack(alignment: .bottom, spacing: 12) {
            if let percent = today?.percent {
                MicroNumber(value: "\(percent)", unit: MicroWords.of100, size: 46, unitSize: 15)
            } else {
                Text(MicroWords.noData).font(.system(size: 30, weight: .light))
            }
            Spacer(minLength: 4)
            // Fourteen days of nothing are not worth fourteen marks.
            if trend.contains(where: { $0 != nil }) { bars }
        }
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(trend.enumerated()), id: \.offset) { _, value in bar(value) }
        }
        .frame(height: 40, alignment: .bottom)
        .mountFill($fill)
    }

    @ViewBuilder
    private func bar(_ value: Int?) -> some View {
        if let value {
            let share: CGFloat = CGFloat(min(100, max(0, value))) / 100
            Capsule().fill(Color.white).frame(width: 4, height: max(4, share * 40 * CGFloat(fill)))
        } else {
            Circle().fill(Color.white.opacity(0.4)).frame(width: 4, height: 4)
        }
    }
}
