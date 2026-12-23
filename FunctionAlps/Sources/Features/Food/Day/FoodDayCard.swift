import SwiftUI

/// The first card of Food (approved picture `OwnFood`, 2026-12-23): how many meals the day holds, the five instruments with what they
/// brought, and the way to the camera. Its colour is the hour's, like the meal cards under it.
struct FoodDayCard: View {
    /// Today's meals.
    let meals: [MealLog]
    let profile: MemberProfile?
    /// The macros of the day, or the targets while body data is missing.
    let onOpen: () -> Void
    let onPart: (FuelShare.Kind) -> Void
    let onScan: () -> Void

    private var title: String { String(localized: "coach.card.today", defaultValue: "Your day so far") }

    var body: some View {
        let hour = HomeClock.hour()
        let ground = FoodScanTop.ground(at: hour)
        VStack(alignment: .leading, spacing: 18) {
            Button(action: onOpen) { words }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title + ". " + FoodScanTop.count(meals.count))
                .accessibilityAddTraits(.isButton)
            FuelInstrumentRow(shares: FuelShare.all(meals: meals, profile: profile), large: true, namesInColour: true, ground: ground, onOpen: onPart)
                .padding(.horizontal, -6)
            FuelButton(title: FoodScanTop.scan(at: hour), onDeep: true, action: onScan)
        }
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { FuelGround(ground.look) }
        .modifier(DeepCardRim(radius: 34))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Text(title).font(FATypography.display(27, relativeTo: .title2)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
            }
            Text(FoodScanTop.count(meals.count)).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.9)
        }
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
    }
}
