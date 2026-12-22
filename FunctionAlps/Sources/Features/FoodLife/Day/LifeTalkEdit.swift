import Foundation

/// Putting right what Orbi understood, and writing only the parts that were told.
enum LifeTalkEdit {
    /// Moves one time of the `reference` day on every day the words were about. A meal is found by its name and a session by
    /// its kind, because the days need not hold them in the same order.
    static func move(_ part: LifeDayPart, to minute: Int, reference: Int, days: [Int], in life: FoodLife) -> FoodLife {
        let shown = life.day(weekday: reference)
        var life = life
        for weekday in Set(days).union([reference]) {
            guard let own = twin(of: part, from: shown, in: life.day(weekday: weekday)) else { continue }
            life = LifeDayEdit.change(weekday, in: life) { $0 = LifeDayEdit.move(own, to: minute, in: $0) }
        }
        return life
    }

    static func remove(_ part: LifeDayPart, reference: Int, days: [Int], in life: FoodLife) -> FoodLife {
        let shown = life.day(weekday: reference)
        var life = life
        for weekday in Set(days).union([reference]) {
            guard let own = twin(of: part, from: shown, in: life.day(weekday: weekday)) else { continue }
            life = LifeDayEdit.change(weekday, in: life) { $0 = LifeDayEdit.remove(own, from: $0) }
        }
        return life
    }

    private static func twin(of part: LifeDayPart, from shown: LifeDay, in day: LifeDay) -> LifeDayPart? {
        switch part {
        case .wake, .bed: return part
        case .workStart, .workEnd: return LifeDayEdit.isWorkDay(day) ? part : nil
        case .meal(let i):
            guard shown.meals.indices.contains(i) else { return nil }
            let slot = shown.meals[i].slot
            let nth = shown.meals[..<i].filter { $0.slot == slot }.count
            let same = day.meals.indices.filter { day.meals[$0].slot == slot }
            return same.indices.contains(nth) ? .meal(same[nth]) : nil
        case .training(let i):
            guard shown.training.indices.contains(i) else { return nil }
            let kind = shown.training[i].kind
            let nth = shown.training[..<i].filter { $0.kind == kind }.count
            let same = day.training.indices.filter { day.training[$0].kind == kind }
            return same.indices.contains(nth) ? .training(same[nth]) : nil
        // The talk does not ask about the small moments, so it never moves them.
        case .moment: return nil
        }
    }

    /// `stored` with only the parts told in this talk: what another page saved in the meantime stays.
    static func merge(_ told: [LifeTopic], from talk: FoodLife, into stored: FoodLife) -> FoodLife {
        var parts: Set<LifePart> = []
        for topic in told {
            switch topic {
            case .sleep: parts.insert(.sleep)
            case .work: parts.insert(.work)
            case .meals: parts.formUnion([.meals, .places])
            case .training: parts.insert(.training)
            case .household: parts.insert(.household)
            case .kitchen: parts.insert(.kitchen)
            case .coffee: parts.insert(.coffee)
            case .cooking, .budget: break
            }
        }
        var next = stored.taking(parts, from: talk)
        // These two are whole here: the talk may set the batch cooking day too.
        if told.contains(.cooking) { next.cooking = talk.cooking }
        if told.contains(.budget) { next.budget = talk.budget }
        if told.contains(.training), let food = talk.trainingFood { next.trainingFood = food }
        return next
    }
}
