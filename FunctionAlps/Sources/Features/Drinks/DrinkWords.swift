import Foundation

/// The words and amounts of the drinks pages. Every figure says "about"; none is called much or little.
enum DrinkWords {
    static var title: String { String(localized: "drinks.title", defaultValue: "Drinks") }

    static func group(_ group: DrinkGroup) -> String {
        switch group {
        case .water: String(localized: "drinks.group.water", defaultValue: "Water")
        case .coffee: String(localized: "pill.coffee", defaultValue: "Coffee")
        case .mate: String(localized: "drinks.group.mate", defaultValue: "Maté")
        case .tea: String(localized: "drinks.group.tea", defaultValue: "Tea")
        case .energy: String(localized: "drinks.group.energy", defaultValue: "Energy drinks")
        case .soft: String(localized: "drinks.group.soft", defaultValue: "Soft drinks")
        case .juice: String(localized: "drinks.group.juice", defaultValue: "Juice")
        case .milk: String(localized: "drinks.group.milk", defaultValue: "Milk and plant drinks")
        case .alcohol: String(localized: "pill.alcohol", defaultValue: "Alcohol")
        case .other: String(localized: "drinks.group.other", defaultValue: "Other")
        }
    }

    /// In the row over the drinks: one or two short words.
    static func tab(_ tab: DrinkTab) -> String {
        switch tab {
        case .coffee: group(.coffee)
        case .tea: group(.tea)
        case .mate: group(.mate)
        case .water: group(.water)
        case .juice: group(.juice)
        case .other: group(.other)
        case .milk: String(localized: "drinks.group.milk.short", defaultValue: "Milk")
        case .energy: String(localized: "drinks.group.energy.short", defaultValue: "Energy")
        case .soft: String(localized: "drinks.group.soft.short", defaultValue: "Sodas")
        case .beerWine: String(localized: "drinks.tab.beerWine", defaultValue: "Beer & wine")
        case .cocktails: String(localized: "drinks.tab.cocktails", defaultValue: "Cocktails")
        case .strong: String(localized: "drinks.tab.strong", defaultValue: "Shots & spirits")
        }
    }

    static func hydration(_ state: DrinkHydration) -> String {
        switch state {
        case .longer: String(localized: "drinks.hydration.longer", defaultValue: "Hydrates longer than water")
        case .like: String(localized: "drinks.hydration.like", defaultValue: "Hydrates like water")
        case .less: String(localized: "drinks.hydration.less", defaultValue: "Hydrates a little less than water")
        case .dehydrates: String(localized: "drinks.hydration.dehydrates", defaultValue: "Dehydrates")
        }
    }

    /// "3.4 g of protein"
    static func protein(_ g: Double) -> String {
        let amount = figure(g)
        return String(localized: "drinks.protein", defaultValue: "\(amount) g of protein")
    }

    static var whichOne: String { String(localized: "drinks.name.which", defaultValue: "Which one?") }

    /// "Espresso added", then "2 added".
    static func added(_ name: String, _ count: Int) -> String {
        count > 1 ? String(localized: "drinks.added.many", defaultValue: "\(count) added") : String(localized: "drinks.added", defaultValue: "\(name) added")
    }

    static var waterToday: String { String(localized: "drinks.hydration.today", defaultValue: "Hydration today") }
    static var waterYesterday: String { String(localized: "drinks.hydration.yesterday", defaultValue: "Hydration yesterday") }
    static var now: String { String(localized: "drinks.time.now", defaultValue: "Now") }
    static var today: String { String(localized: "day.today", defaultValue: "Today") }
    static var yesterday: String { String(localized: "day.yesterday", defaultValue: "Yesterday") }

    /// ("1.17", "l"): the day's sum moves with every glass.
    static func exact(_ ml: Int) -> (value: String, unit: String) {
        guard ml >= 1000 else { return (String(ml), "ml") }
        return ((Double(ml) / 1000).formatted(.number.precision(.fractionLength(0...2))), "l")
    }

    /// The size in words; an unknown one has only its amount.
    static func size(_ key: String) -> String? {
        switch key {
        case "ristretto": String(localized: "drinks.size.ristretto", defaultValue: "Ristretto")
        case "shot": String(localized: "drinks.size.shot", defaultValue: "Single")
        case "small": String(localized: "drinks.size.small", defaultValue: "Small")
        case "cup": String(localized: "drinks.size.cup", defaultValue: "Cup")
        case "mug": String(localized: "drinks.size.mug", defaultValue: "Mug")
        case "glass": String(localized: "drinks.size.glass", defaultValue: "Glass")
        case "large": String(localized: "drinks.size.large", defaultValue: "Large")
        case "can": String(localized: "drinks.size.can", defaultValue: "Can")
        case "bottle": String(localized: "drinks.size.bottle", defaultValue: "Bottle")
        case "double": String(localized: "drinks.size.double", defaultValue: "Double")
        case "pint": String(localized: "drinks.size.pint", defaultValue: "Half a litre")
        case "gourd": String(localized: "drinks.size.gourd", defaultValue: "Gourd")
        case "thermos": String(localized: "drinks.size.thermos", defaultValue: "Thermos")
        default: nil
        }
    }

    static func ml(_ ml: Int) -> String { "\(ml) ml" }

    static func size(_ size: DrinkSize) -> String {
        guard let word = self.size(size.key) else { return ml(size.ml) }
        return word + " · " + ml(size.ml)
    }

    // MARK: The drinks page

    static func category(_ one: DrinkButton.Category) -> String {
        switch one {
        case .coffee: group(.coffee)
        case .water: group(.water)
        case .soft: String(localized: "drinks.category.soft", defaultValue: "Soft")
        case .alcohol: group(.alcohol)
        }
    }

    /// For VoiceOver: the first button holds more than coffee.
    static func categoryLong(_ one: DrinkButton.Category) -> String {
        one == .coffee ? String(localized: "drinks.category.coffee.long", defaultValue: "Coffee, tea and energy drinks") : category(one)
    }

    static var noAlcohol: String { String(localized: "drinks.alcohol.no", defaultValue: "I don't drink alcohol") }

    /// "1.7 l", also "0.3 l": the counters stand side by side.
    static func litres(_ ml: Int) -> String { (Double(ml) / 1000).formatted(.number.precision(.fractionLength(0...1))) + " l" }
    static func mg(_ mg: Double) -> String { Int(mg.rounded()).formatted() + " mg" }
    static func g(_ g: Double) -> String { figure(g.rounded()) + " g" }

    static func time(_ drink: Drink, calendar: Calendar = .current) -> String { DialClock.text(DrinkLogic.minute(of: drink.takenAt, calendar: calendar)) }

    static func effect(_ effect: DrinkTimeline.Effect) -> String {
        switch effect {
        case .until(let time): DrinkEffectWords.until(time)
        case .half(let time): DrinkEffectWords.half(time)
        case .water(let state): DrinkEffectWords.hydration(state)
        }
    }

    /// "8 drinks that hydrate, 1.7 l. 4 with caffeine, 273 mg. 3 with alcohol, 40 g."
    static func counted(_ counts: DrinkCounts) -> String {
        func number(_ count: Int, _ dose: String) -> String { "\(count), \(dose)" }
        var lines = [group(.water) + ": " + number(counts.water.number, litres(Int(counts.water.dose)))]
        if let caffeine = counts.caffeine { lines.append(String(localized: "drinks.caffeine", defaultValue: "Caffeine") + ": " + number(caffeine.number, mg(caffeine.dose))) }
        if let alcohol = counts.alcohol { lines.append(group(.alcohol) + ": " + number(alcohol.number, g(alcohol.dose))) }
        return lines.joined(separator: ". ")
    }

    /// "5 × Red wine, 00:24, until about 16:30"
    static func spoken(_ one: DrinkTimeline.Group, _ timeline: DrinkTimeline) -> String {
        let name = (one.count > 1 ? "\(one.count) × " : "") + one.last.name(french: Kitchen.french)
        return ([name, time(one.last), timeline.effect(one.last).map(effect)] as [String?]).compactMap { $0 }.joined(separator: ", ")
    }

    /// "14:25 · 40 ml · 80 mg of caffeine": for several, their hours from the first to the last, and all of them together.
    static func facts(_ one: DrinkTimeline.Group, calendar: Calendar = .current) -> String {
        let first = time(one.drinks[0], calendar: calendar), last = time(one.last, calendar: calendar)
        var parts = [first == last ? first : first + " – " + last, ml(one.drinks.reduce(0) { $0 + $1.ml })]
        let caffeine = one.drinks.reduce(0) { $0 + ($1.caffeineMg ?? 0) }, alcohol = one.drinks.reduce(0) { $0 + ($1.alcoholG ?? 0) }
        if one.kind != .alcohol, let shots = one.last.espressos, shots > 0 { parts.append(espressos(one.drinks.reduce(0) { $0 + ($1.espressos ?? 0) })) }
        if one.kind == .caffeine { parts.append(self.caffeine(caffeine)) }
        if one.kind == .alcohol {
            let grams = figure(alcohol)
            parts.append(String(localized: "drinks.about.alcohol", defaultValue: "about \(grams) g of alcohol"))
        }
        return parts.joined(separator: " · ")
    }

    private static func figure(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 10 ? 0...1 : 0...0)))
    }

    static func caffeine(_ mg: Double) -> String {
        let amount = figure(mg.rounded())
        return String(localized: "drinks.about.caffeine", defaultValue: "about \(amount) mg of caffeine")
    }

    static func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }

    static func espressos(_ count: Double) -> String {
        let amount = number(count)
        return count < 2
            ? String(localized: "drinks.espresso.one", defaultValue: "\(amount) espresso")
            : String(localized: "drinks.espresso.many", defaultValue: "\(amount) espressos")
    }

    /// The day's late caffeine in one plain sentence, or nothing. The clock's fact first; no amount, no advice.
    static func late(_ day: DrinkDay, calendar: Calendar = .current) -> String? {
        guard let late = day.late, let drink = day.drinks.first(where: { $0.id == late.id }) else { return nil }
        let name = drink.name(french: Kitchen.french), time = DialClock.text(DrinkLogic.minute(of: drink.takenAt, calendar: calendar)), bed = late.bedtime
        guard late.beforeBedMin >= 45 else {
            return String(localized: "drinks.late.close", defaultValue: "\(name) at \(time), around your usual bedtime (\(bed)): some people take longer to fall asleep after it.")
        }
        let hours = Int((Double(late.beforeBedMin) / 60).rounded())
        return String(localized: "drinks.late", defaultValue: "\(name) at \(time), about \(hours) h before your usual bedtime: some people still feel it then.")
    }

    /// "2 coffees · One tea · Water 750 ml": what is not there is left out.
    static func sums(_ sums: DrinkLogic.Sums) -> String {
        var parts: [String] = []
        if sums.coffees > 0 { parts.append(FoodDayCounts.coffees(sums.coffees)) }
        if sums.teas == 1 { parts.append(String(localized: "drinks.teas.one", defaultValue: "One tea")) }
        if sums.teas > 1 { parts.append(String(localized: "drinks.teas.many", defaultValue: "\(sums.teas) teas")) }
        if sums.waterMl > 0 { parts.append(group(.water) + " " + ml(sums.waterMl)) }
        return parts.joined(separator: " · ")
    }

    static var empty: String { String(localized: "drinks.empty", defaultValue: "Nothing yet today") }
}
