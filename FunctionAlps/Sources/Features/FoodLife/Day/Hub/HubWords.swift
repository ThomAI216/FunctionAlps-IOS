import SwiftUI

/// The words and colours of the day page's cards.
extension DayPreset {
    var title: String {
        switch self {
        case .walk: String(localized: "hub.preset.walk", defaultValue: "Walk")
        case .snack: String(localized: "hub.preset.snack", defaultValue: "Exercise snack")
        case .breath: String(localized: "life.moment.breath", defaultValue: "Breathing")
        case .quiet: String(localized: "hub.preset.quiet", defaultValue: "Quiet moment")
        case .journal: String(localized: "life.moment.journal", defaultValue: "Journal")
        case .sport: String(localized: "hub.preset.sport", defaultValue: "Sport")
        }
    }

    var symbol: String {
        switch self {
        case .walk: "figure.walk"
        case .snack: "bolt"
        case .breath: "wind"
        case .quiet: "sun.max"
        case .journal: "book"
        case .sport: "dumbbell"
        }
    }

    var tint: Color {
        switch self {
        case .walk: DialTint.color(.training)
        case .snack: Color(hex: 0xFFA860)
        case .breath: DialTint.color(.calm)
        case .quiet: Color(hex: 0xBE96FF)
        case .journal: DialTint.color(.writing)
        case .sport: Color(hex: 0xFF6E40)
        }
    }
}

extension DayShare.Kind {
    var title: String {
        switch self {
        case .sleep: DialWords.kind(.sleep)
        case .meals: DialWords.kind(.meal)
        case .digesting: DialWords.kind(.digesting)
        case .work: DialWords.kind(.work)
        case .movement: String(localized: "life.dial.movement", defaultValue: "Movement")
        case .forYou: String(localized: "hub.share.forYou", defaultValue: "For you")
        }
    }

    var tint: Color {
        switch self {
        case .sleep: DialTint.color(.sleep)
        case .meals: DialTint.color(.meal)
        case .digesting: Color(hex: 0xFFB260)
        case .work: DialTint.color(.work)
        case .movement: DialTint.color(.training)
        case .forYou: DialTint.color(.calm)
        }
    }
}

/// A quiet pill on a colour card.
struct HubPill: View {
    let title: String
    var on = false
    let action: () -> Void

    var body: some View { FuelChip(title: title, on: on, onDeep: true, action: action) }
}

/// Seven weekdays to choose from, with the usual groups.
struct HubWeekdays: View {
    @Binding var chosen: Set<Int>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            WeekdayStrip(on: chosen, onDeep: true) { weekday in
                if chosen.contains(weekday) { chosen.remove(weekday) } else { chosen.insert(weekday) }
            }
            FuelFlow {
                HubPill(title: String(localized: "hub.days.weekdays", defaultValue: "Weekdays")) { chosen = [1, 2, 3, 4, 5] }
                HubPill(title: String(localized: "hub.days.weekend", defaultValue: "Weekend")) { chosen = [6, 7] }
                HubPill(title: String(localized: "life.days.every", defaultValue: "Every day")) { chosen = [1, 2, 3, 4, 5, 6, 7] }
            }
        }
    }
}
