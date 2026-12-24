import Foundation
import Observation

/// What the drinks screen holds: which drink stands in the middle, how far it is filled, when it was drunk, and what was added in this visit.
/// The words and the pictures ask it; the sums are `DrinkShelf`, `DrinkLevel`, `DrinkUsual` and `DrinkHydration`.
@MainActor
@Observable
final class DrinkPourModel {
    let service: DrinksService
    let shelf: DrinkShelf
    let looks: DrinkLooks
    /// One they had, opened to be changed.
    let editing: Drink?
    private let editedDay: String
    private let via: DrinkDraft.Via

    private(set) var index = 0
    /// A drink the list does not know, under the member's own name for it. It stands alone.
    private(set) var own: String?
    private(set) var level: DrinkLevel
    /// 0 to 1 in the vessel.
    private(set) var place = 0.5
    private(set) var ml = 250
    /// The espressos of a coffee; nil for a drink that is not counted that way.
    private(set) var servings: Double?
    /// The size under the finger, once more for each time it falls into one.
    private(set) var clicks = 0
    @ObservationIgnored private var click: Int?
    /// The amounts chosen in this visit, so that sliding there and back loses nothing.
    @ObservationIgnored private var chosen: [String: (ml: Int, servings: Double?)] = [:]

    var day: String
    /// Minutes after midnight; nil = now.
    var minute: Int?
    /// Added since the screen opened, for the count and the way back.
    private(set) var added: [Drink] = []
    private(set) var saving = false

    init(service: DrinksService, day: String, via: DrinkDraft.Via = .app, editing: Drink? = nil, looks: DrinkLooks = .bundled) {
        self.service = service
        self.looks = looks
        self.editing = editing
        self.via = via
        self.day = day
        editedDay = day
        shelf = DrinkShelf(service.catalogue)
        level = DrinkLevel(sizes: [])
        if let editing {
            minute = DrinkLogic.minute(of: editing.takenAt)
            chosen[editing.key ?? ""] = (editing.ml, editing.servings)
            if let at = shelf.index(of: editing.key) { index = at } else { own = editing.label ?? editing.name(french: Kitchen.french) }
        } else {
            // Another day has no "now".
            if day != service.todayKey { minute = 12 * 60 }
            if let usual = service.usualNow, let key = usual.key {
                chosen[key] = (usual.ml, usual.servings)
                index = shelf.index(of: key) ?? 0
            }
        }
        fill()
    }

    // MARK: Which one

    var kind: DrinkKind? { own == nil && shelf.contains(index) ? shelf.kinds[index] : nil }
    var name: String { own ?? kind?.name(french: Kitchen.french) ?? "" }
    var group: DrinkGroup? { kind?.group }
    var hydration: DrinkHydration? { kind.flatMap { Self.hydration($0) } }

    static func hydration(_ kind: DrinkKind) -> DrinkHydration? {
        // Outside the alcohols a missing figure means there is none in it.
        DrinkHydration.of(key: kind.key, percent: kind.alcoholPercent ?? (kind.group == .alcohol ? nil : 0))
    }

    /// Only the drink that is being changed can be seen then, not its neighbours.
    var slides: Bool { editing == nil && own == nil && shelf.kinds.count > 1 }

    func choose(_ next: Int) {
        guard shelf.contains(next), next != index || own != nil else { return }
        own = nil
        index = next
        fill()
    }

    func choose(_ group: DrinkGroup) {
        guard self.group != group, let start = shelf.start(of: group, usual: service.favourites) else { return }
        choose(start)
    }

    func chooseOwn(_ name: String) {
        own = name
        fill()
    }

    /// The amount a drink opens with: what was chosen a moment ago, their usual one, the list's first.
    private func opening(_ kind: DrinkKind?) -> (ml: Int, servings: Double?) {
        if let kept = chosen[kind?.key ?? ""] { return kept }
        guard let kind else { return (DrinkLogic.ownSizes[0].ml, nil) }
        if let usual = service.favourites.first(where: { $0.key == kind.key }) { return (usual.ml, usual.servings ?? natural(usual.ml, kind)) }
        return (kind.usualMl, natural(kind.usualMl, kind))
    }

    private func fill() {
        let start = opening(kind)
        level = DrinkLevel(sizes: kind?.sizes ?? DrinkLogic.ownSizes, ml: start.ml)
        ml = start.ml
        servings = kind?.caffeineMgPerServing == nil ? nil : start.servings
        place = level.place(of: start.ml)
        click = nil
    }

    /// How a neighbour stands beside the middle: filled as it would open.
    func place(of kind: DrinkKind) -> Double {
        if kind.key == self.kind?.key { return place }
        let ml = opening(kind).ml
        return DrinkLevel(sizes: kind.sizes, ml: ml).place(of: ml)
    }

    #if DEBUG
    /// A scene of the showcase opens on its drink, at its hour.
    func show(_ key: String?, minute: Int?) {
        if let at = shelf.index(of: key) { choose(at) }
        if let minute { self.minute = minute }
    }
    #endif

    // MARK: How much

    /// The espressos of the nearest size, as the server counts them too.
    private func natural(_ ml: Int, _ kind: DrinkKind?) -> Double? {
        kind.flatMap { kind in kind.servings(kind.sizes.min { abs($0.ml - ml) < abs($1.ml - ml) }) }
    }

    func pull(to wish: Double) {
        let fallen = level.pulled(to: wish)
        place = fallen.place
        set(ml: fallen.click ?? level.ml(at: fallen.place))
        if fallen.click != click {
            click = fallen.click
            if click != nil { clicks += 1 }
        }
    }

    func step(up: Bool) {
        let next = level.step(ml, up: up)
        place = level.place(of: next)
        set(ml: next)
    }

    private func set(ml next: Int) {
        guard next != ml else { return }
        ml = next
        servings = natural(next, kind)
        chosen[kind?.key ?? ""] = (ml, servings)
    }

    func set(servings count: Double) {
        servings = count
        chosen[kind?.key ?? ""] = (ml, count)
    }

    // MARK: When

    var today: Bool { day == service.todayKey }

    /// Nil = now, by the server's clock.
    private var at: Date? {
        guard let minute else { return nil }
        let clock = Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: service.now()) ?? service.now()
        return DrinkLogic.date(day: day, time: clock, now: service.now())
    }

    func turnDay() {
        day = today ? service.yesterdayKey : service.todayKey
        if !today, minute == nil { minute = 12 * 60 }
        if today, let minute { self.minute = min(minute, DrinkLogic.minute(of: service.now())) }
    }

    func backToNow() {
        day = service.todayKey
        minute = nil
    }

    // MARK: Saving

    /// Adds it once more each time, or saves the change. True when it was written.
    func save() async -> Bool {
        guard !saving else { return false }
        saving = true
        defer { saving = false }
        if let editing {
            let same = ml == editing.ml && servings == editing.servings
            return await service.update(editing, ml: ml, servings: same ? nil : servings, at: at ?? editing.takenAt, day: editedDay, to: day)
        }
        let known = Set((service.days[day]?.drinks ?? []).map(\.id))
        guard await service.add([DrinkDraft(key: kind?.key, label: own, ml: ml, servings: servings, at: at, via: via)], day: day) else { return false }
        added += (service.days[day]?.drinks ?? []).filter { drink in !known.contains(drink.id) && drink.key == kind?.key && !added.contains { $0.id == drink.id } }
        return true
    }

    func remove() async -> Bool {
        guard let editing else { return false }
        return await service.remove(editing)
    }

    func undo() async {
        guard let last = added.last, await service.remove(last) else { return }
        added.removeAll { $0.id == last.id }
    }

    /// "Espresso", 2: the last drink added and how often in a row.
    var tally: (name: String, count: Int)? {
        guard let last = added.last else { return nil }
        let run = added.reversed().prefix { $0.key == last.key && $0.label == last.label }
        return (last.name(french: Kitchen.french), run.count)
    }

    /// The day it goes to, as far as it is known.
    var total: Int? { service.days[day].map { DrinkHydration.total($0.drinks) } }
    var facts: String? { service.days[day].map { DrinkWords.sums(DrinkLogic.sums($0)) }.flatMap { $0.isEmpty ? nil : $0 } }
}
