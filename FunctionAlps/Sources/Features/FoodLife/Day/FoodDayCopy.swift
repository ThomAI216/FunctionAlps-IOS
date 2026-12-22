import Foundation

/// The words of the server's codes about a day. A code this build does not know says nothing.
enum FoodDayCopy {
    static func text(_ note: FoodDayNote) -> String? {
        let amount: Int? = note.value.map { Int($0.rounded()) }
        switch note.code {
        case "carbs_before": return carbsBefore(amount, at: note.at)
        case "protein_after": return proteinAfter(amount, at: note.at)
        case "fuel_during":
            guard let amount else { return String(localized: "life.note.fuelDuring", defaultValue: "During the session: something with carbs, if it is long and hard.") }
            return String(localized: "life.note.fuelDuringAmount", defaultValue: "During the session: up to \(amount) g of carbs an hour, if it is hard.")
        case "water_only": return String(localized: "life.note.waterOnly", defaultValue: "During the session: water. Nothing else is needed for this length.")
        case "long_day_more": return String(localized: "life.note.longDayMore", defaultValue: "It is longer than your usual session, so this day gets more food.")
        case "dinner_moved":
            guard let at = note.at else { return String(localized: "life.note.dinnerMoved", defaultValue: "Dinner moves to fit the day.") }
            return String(localized: "life.note.dinnerMovedAt", defaultValue: "Dinner moves to \(at).")
        case "dinner_late_light": return String(localized: "life.note.dinnerLight", defaultValue: "Dinner is close to bedtime, so it stays light.")
        case "coffee_early":
            guard let at = note.at else { return String(localized: "life.note.coffee", defaultValue: "The last coffee is earlier today, to leave time before bed.") }
            return String(localized: "life.note.coffeeAt", defaultValue: "The last coffee is at \(at), to leave time before bed.")
        case "lunch_box": return String(localized: "life.note.lunchBox", defaultValue: "Lunch comes with you, in a lunchbox.")
        case "lunch_no_fridge": return String(localized: "life.note.lunchNoFridge", defaultValue: "There is no fridge at work, so lunch travels in a cool bag.")
        case "lunch_canteen": return String(localized: "life.note.lunchCanteen", defaultValue: "Lunch is at the canteen. You can scan the menu there.")
        case "guests":
            guard let amount, amount > 1 else { return String(localized: "life.note.guests", defaultValue: "You cook for guests.") }
            return String(localized: "life.note.guestsCount", defaultValue: "Dinner is for \(amount).")
        case "late_meeting":
            guard let at = note.at else { return String(localized: "life.note.lateMeeting", defaultValue: "The meeting is late, so dinner waits for you.") }
            return String(localized: "life.note.lateMeetingAt", defaultValue: "The meeting ends at \(at), so dinner waits for you.")
        default: return changed(note.code)
        }
    }

    private static func carbsBefore(_ amount: Int?, at: String?) -> String {
        guard let amount, let at else { return String(localized: "life.note.carbsBefore", defaultValue: "More of the day's carbs come before training.") }
        return String(localized: "life.note.carbsBeforeAt", defaultValue: "Before training: the meal at \(at) brings \(amount) g of carbs.")
    }

    private static func proteinAfter(_ amount: Int?, at: String?) -> String {
        guard let amount, let at else { return String(localized: "life.note.proteinAfter", defaultValue: "More of the day's protein comes after training.") }
        return String(localized: "life.note.proteinAfterAt", defaultValue: "After training: the meal at \(at) brings \(amount) g of protein.")
    }

    private static func changed(_ code: String) -> String? {
        switch code {
        case "slept_badly": return String(localized: "life.note.sleptBadly", defaultValue: "After a short night: an easier day, not a stricter one.")
        case "eating_out": return String(localized: "life.note.eatingOut", defaultValue: "Enjoy the restaurant. There is nothing to make up for.")
        case "no_time": return String(localized: "life.note.noTime", defaultValue: "Ten minutes in the kitchen, or none.")
        case "travelling": return String(localized: "life.note.travelling", defaultValue: "Food for the road, then meals at the local time.")
        default: return nil
        }
    }

    /// Why the amounts stay the same every day (`FoodDays.reason`).
    static func still(_ reason: String?) -> String {
        switch reason {
        case "practitioner": return String(localized: "life.still.practitioner", defaultValue: "Your practitioner looks at your amounts first. Until then only the times follow your week.")
        case "no_targets": return String(localized: "life.still.noTargets", defaultValue: "There are no targets yet, so there are no amounts to move.")
        case "under_18": return String(localized: "life.still.under18", defaultValue: "Under 18, only the times follow your week. The amounts stay the same.")
        default: return String(localized: "life.still.rhythmOff", defaultValue: "Your amounts are the same every day. They can follow your training, if you want.")
        }
    }
}
