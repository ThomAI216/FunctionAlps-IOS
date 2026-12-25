import SwiftUI

/// The drinks as large glasses, the last one first, with their hour and what they do; the others by sliding sideways.
struct DrinkStrip: View {
    let timeline: DrinkTimeline
    let service: DrinksService
    @Binding var chosen: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(timeline.groups.reversed()) { group in one(group) }
            }
            .padding(.horizontal, 12)
        }
        .frame(minHeight: 148)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func one(_ group: DrinkTimeline.Group) -> some View {
        let drink = group.last
        return Button { chosen = chosen == group.id ? nil : group.id } label: {
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 2) {
                    if let glass = service.glass(drink) { DrinkGlass(look: glass.look, place: glass.place, unit: 0.262) }
                    if group.count > 1 { Text(verbatim: "×\(group.count)").font(FATypography.sans(15, .medium, relativeTo: .subheadline)) }
                }
                .frame(minHeight: 72, alignment: .bottom)
                Text(drink.name(french: Kitchen.french)).font(FATypography.sans(13, .semibold, relativeTo: .footnote)).padding(.top, 6)
                Text(DrinkWords.time(drink)).font(FATypography.sans(12, relativeTo: .caption)).monospacedDigit().opacity(0.92)
                if let effect = timeline.effect(drink) {
                    Text(DrinkWords.effect(effect)).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(DrinkInk.word(effect))
                        .frame(minHeight: 30, alignment: .top)
                }
            }
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .frame(width: 78)
            .frame(maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DrinkWords.spoken(group, timeline))
        .accessibilityHint(String(localized: "drinks.row.hint", defaultValue: "Change the amount or the time, or remove it"))
        .accessibilityAddTraits(chosen == group.id ? [.isButton, .isSelected] : .isButton)
    }
}
