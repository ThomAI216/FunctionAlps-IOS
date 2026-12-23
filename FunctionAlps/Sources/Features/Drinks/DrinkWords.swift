import Foundation

/// The words and amounts of the drinks pages. Every figure says "about"; none is called much or little.
enum DrinkWords {
    static var title: String { String(localized: "drinks.title", defaultValue: "Drinks") }

    static func group(_ group: DrinkGroup) -> String {
        switch group {
        case .water: String(localized: "drinks.group.water", defaultValue: "Water")
        case .coffee: String(localized: "pill.coffee", defaultValue: "Coffee")
        case .tea: String(localized: "drinks.group.tea", defaultValue: "Tea")
        case .energy: String(localized: "drinks.group.energy", defaultValue: "Energy drinks")
        case .soft: String(localized: "drinks.group.soft", defaultValue: "Soft drinks")
        case .juice: String(localized: "drinks.group.juice", defaultValue: "Juice")
        case .milk: String(localized: "drinks.group.milk", defaultValue: "Milk and plant drinks")
        case .alcohol: String(localized: "pill.alcohol", defaultValue: "Alcohol")
        case .other: String(localized: "drinks.group.other", defaultValue: "Other")
        }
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
        default: nil
        }
    }

    static func ml(_ ml: Int) -> String { "\(ml) ml" }

    static func size(_ size: DrinkSize) -> String {
        guard let word = self.size(size.key) else { return ml(size.ml) }
        return word + " · " + ml(size.ml)
    }

    /// The day's amount, in litres from one litre on: ("1.2", "l").
    static func amount(_ ml: Int) -> (value: String, unit: String) {
        guard ml >= 1000 else { return (String(ml), "ml") }
        return ((Double(ml) / 1000).formatted(.number.precision(.fractionLength(0...1))), "l")
    }

    static func usual(_ usual: DrinkFavourite, kind: DrinkKind?, french: Bool) -> String {
        let name = usual.label ?? kind?.name(french: french) ?? ""
        guard let kind, kind.usualMl != usual.ml else { return name }
        return name + " " + ml(usual.ml)
    }

    private static func figure(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 10 ? 0...1 : 0...0)))
    }

    static func caffeine(_ mg: Double) -> String {
        let amount = figure(mg.rounded())
        return String(localized: "drinks.about.caffeine", defaultValue: "about \(amount) mg of caffeine")
    }

    static func aboutMg(_ mg: Double) -> String {
        let amount = figure(mg.rounded())
        return String(localized: "drinks.about.mg", defaultValue: "about \(amount) mg")
    }

    static func aboutG(_ g: Double) -> String {
        let amount = figure(g)
        return String(localized: "drinks.about.g", defaultValue: "about \(amount) g")
    }

    /// "250 ml · about 80 mg of caffeine"
    static func line(_ drink: Drink) -> String {
        guard let mg = drink.caffeineMg, mg >= 1 else { return ml(drink.ml) }
        return ml(drink.ml) + " · " + caffeine(mg)
    }

    static func unknown(_ count: Int) -> String {
        count == 1
            ? String(localized: "drinks.unknown.one", defaultValue: "One of them has no caffeine figure, so it is not in this number.")
            : String(localized: "drinks.unknown.many", defaultValue: "\(count) of them have no caffeine figure, so they are not in this number.")
    }

    /// What the drawing shows, for VoiceOver.
    static func spoken(_ day: DrinkDay?) -> String {
        guard let day, !day.drinks.isEmpty else { return empty }
        let total = amount(day.totalMl)
        let sum = total.value + " " + total.unit
        guard day.caffeineMg >= 1 else { return sum }
        return sum + ", " + caffeine(day.caffeineMg)
    }

    static var empty: String { String(localized: "drinks.empty", defaultValue: "Nothing yet today") }
}
