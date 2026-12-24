import Foundation

/// The one rule for every drawing of the day (owner, 2026-12-25): what is past is only what was logged. A planned meal counts while its hour
/// is still to come; once it is over and nothing was logged it leaves nothing, no meal and no digestion. Pure: minutes in, meals out.
struct MealTruth: Equatable, Sendable {
    /// How long after its hour a meal nobody logged may still be on the table.
    static let grace = 45

    /// Minutes after the day's midnight; they run on past 1440 for a meal planned after midnight.
    struct Planned: Equatable, Sendable, Identifiable {
        let id: String
        let slot: LifeMeal.Slot
        let minute: Int
    }

    struct Logged: Equatable, Sendable, Identifiable {
        let id: String
        /// Nil = the log does not say which meal it was.
        let slot: LifeMeal.Slot?
        let minute: Int
    }

    /// A logged meal at its real hour, and the planned one it stands for.
    struct Eaten: Equatable, Sendable {
        let meal: Logged
        let instead: Planned?
    }

    /// In the order of the day.
    let eaten: [Eaten]
    /// Still to come, or due less than `grace` ago. Everything else that was planned is in neither list.
    let ahead: [Planned]

    var nothingEaten: Bool { eaten.isEmpty }

    /// `now`, in minutes after the same midnight.
    init(logged: [Logged], planned: [Planned], now: Int, grace: Int = MealTruth.grace) {
        var open = planned
        eaten = logged.sorted { $0.minute < $1.minute }.map { meal in
            guard let index = Self.stands(meal, in: open) else { return Eaten(meal: meal, instead: nil) }
            return Eaten(meal: meal, instead: open.remove(at: index))
        }
        ahead = open.filter { now <= $0.minute + grace }.sorted { $0.minute < $1.minute }
    }

    /// The planned meal a logged one stands for: the same kind of meal around that time, or for a log without a kind the nearest one.
    private static func stands(_ meal: Logged, in open: [Planned]) -> Int? {
        let reach: Int = switch meal.slot {
        case nil: 90
        case .snack?: 150
        default: 300
        }
        return open.indices
            .filter { (meal.slot == nil || open[$0].slot == meal.slot) && abs(open[$0].minute - meal.minute) <= reach }
            .min { abs(open[$0].minute - meal.minute) < abs(open[$1].minute - meal.minute) }
    }
}

extension MealTruth {
    /// Today's meal log. Hand over today's meals only.
    static func logged(_ meals: [MealLog], calendar: Calendar = .current) -> [Logged] {
        meals.map { meal in
            let slot: LifeMeal.Slot? = switch meal.mealType {
            case .breakfast: .breakfast
            case .lunch: .lunch
            case .snack: .snack
            case .dinner: .dinner
            case .other, nil: nil
            }
            let clock = calendar.dateComponents([.hour, .minute], from: meal.loggedAt)
            return Logged(id: meal.id, slot: slot, minute: (clock.hour ?? 0) * 60 + (clock.minute ?? 0))
        }
    }

    /// The member's own meal times, "HH:mm". One before `wake` belongs to the night after: 00:15 is 24:15. Ids: "lunch-0", "snack-1".
    static func planned(_ meals: [(slot: LifeMeal.Slot, at: String)], wake: String) -> [Planned] {
        let up = DialClock.minutes(wake) ?? 0
        var count: [LifeMeal.Slot: Int] = [:]
        return meals.compactMap { meal in
            guard let minute = DialClock.minutes(meal.at) else { return nil }
            let number = count[meal.slot, default: 0]
            count[meal.slot] = number + 1
            return Planned(id: meal.slot.rawValue + "-" + String(number), slot: meal.slot, minute: minute < up ? minute + 1440 : minute)
        }
    }
}
