import SwiftUI

/// Top right: how many drinks, and how much was in them. One with nothing in it is not shown; water always is.
struct DrinkCounters: View {
    let drinks: [Drink]
    let service: DrinksService

    var body: some View {
        let counts = DrinkCounts(drinks)
        HStack(alignment: .bottom, spacing: 14) {
            counter(counts.water, dose: DrinkWords.litres(Int(counts.water.dose)), ink: DrinkInk.waterWord)
            if let caffeine = counts.caffeine { counter(caffeine, dose: DrinkWords.mg(caffeine.dose), ink: DrinkInk.caffeineWord) }
            if let alcohol = counts.alcohol { counter(alcohol, dose: DrinkWords.g(alcohol.dose), ink: DrinkInk.alcoholWord) }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DrinkWords.counted(counts))
    }

    private func counter(_ count: DrinkCounts.Count, dose: String, ink: Color) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .bottom, spacing: 5) {
                if let glass = service.glass(key: count.key) { DrinkGlass(look: glass.look, place: glass.place, unit: 0.128) }
                Text(verbatim: "\(count.number)").font(FATypography.sans(22, relativeTo: .title3)).monospacedDigit().contentTransition(.numericText())
            }
            .frame(minHeight: 34, alignment: .bottom)
            Text(dose).font(FATypography.sans(13, .semibold, relativeTo: .footnote)).monospacedDigit().foregroundStyle(ink).contentTransition(.numericText())
        }
    }
}
