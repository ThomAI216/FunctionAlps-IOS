import Foundation
import Observation

/// What the drinks screen holds: which drink stands in the middle, how far it is filled, when it was drunk, and what was added in this visit.
/// The words and the pictures ask it; the sums are `DrinkShelf`, `DrinkLevel`, `DrinkUsual` and `DrinkHydration`.
@MainActor
@Observable
final class DrinkPourModel {
    let service: DrinksService
    /// Empty until the list has come: the screen may open before it (`open()`).
    private(set) var shelf = DrinkShelf([])
    let looks: DrinkLooks
    /// One they had, opened to be changed.
    let editing: Drink?
    private let editedDay: String
    /// The drink it opens on, from a button or "Again"; else their usual one.
    private let first: DrinkFavourite?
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
    /// What the member calls a shot, by the key it belongs to.
    private var names: [String: String] = [:]

    var day: String
    /// Minutes of the drink's day (`DrinkNight`: 1464 is 00:24); nil = now.
    var minute: Int?
    /// Added since the screen opened, for the count and the way back.
    private(set) var added: [Drink] = []
    private(set) var saving = false
    /// Tapped and not written yet: a second tap never waits for the first.
    private var waiting: [Waiting] = []

    private struct Waiting {
        let draft: DrinkDraft
        let day: String
        let name: String
    }

    init(service: DrinksService, day: String, via: DrinkDraft.Via = .app, editing: Drink? = nil, first: DrinkFavourite? = nil, looks: DrinkLooks = .bundled) {
        self.service = service
        self.looks = looks
        self.editing = editing
        self.via = via
        self.first = first
        // One that an older app wrote under another day goes to the day it belongs to.
        self.day = editing.map { DrinkNight.day(of: $0.takenAt) } ?? day
        editedDay = day
        level = DrinkLevel(sizes: [])
        if let editing { minute = DrinkNight.minute(of: editing.takenAt) } else if day != service.todayKey { minute = 12 * 60 }   // another day has no "now"
        settle()
    }

    // MARK: The list

    /// What the screen can show. Without a drink there is no glass: water is only drawn when it is water.
    enum Stand: Equatable { case ready, waiting, failed(String) }
    private var problem: String?
    var stand: Stand {
        if kind != nil || own != nil { return .ready }
        return problem.map(Stand.failed) ?? .waiting
    }

    /// Waits for the list where the screen opened before it, or asks for it again, and then opens as it would have with it.
    func open() async {
        guard stand != .ready else { return }
        problem = nil
        await service.load()
        // One of their own was named meanwhile: that one stays.
        if own != nil { shelf = DrinkShelf(offered) } else { settle() }
        guard stand != .ready else { return }
        if case .failed(let message) = service.phase { problem = message } else { problem = AppError.notFound.userMessage }
    }

    /// Without what they do not drink, but always with the one that is opened.
    private var offered: [DrinkKind] { service.offered(also: editing?.key ?? first?.key) }

    /// Which drink stands there first.
    private func settle() {
        shelf = DrinkShelf(offered)
        // One without a key was never of the list.
        guard !shelf.kinds.isEmpty || (editing != nil && editing?.key == nil) else { return }
        if let editing {
            chosen[editing.key ?? ""] = (editing.ml, editing.servings)
            if let key = editing.key { names[key] = editing.label }
            if let at = shelf.index(of: editing.key) { index = at } else { own = editing.label ?? editing.name(french: Kitchen.french) }
        } else {
            if let usual = first ?? service.usualNow, let key = usual.key {
                chosen[key] = (usual.ml, usual.servings)
                index = shelf.index(of: key) ?? 0
            }
            for usual in service.favourites { if let key = usual.key, DrinkNaming.open.contains(key), let label = usual.label { names[key] = label } }
        }
        fill()
    }

    // MARK: Which one

    var kind: DrinkKind? { own == nil && shelf.contains(index) ? shelf.kinds[index] : nil }
    var name: String { own ?? kind.map(name) ?? "" }
    private func name(_ kind: DrinkKind) -> String { names[kind.key] ?? kind.name(french: Kitchen.french) }

    /// "Shot" may be a tequila. Not while a saved drink is changed: the server keeps the name it was written with.
    var canName: Bool { editing == nil && kind.map { DrinkNaming.open.contains($0.key) } == true }
    var given: String? { kind.flatMap { names[$0.key] } }
    func call(_ text: String) {
        guard let key = kind?.key else { return }
        names[key] = DrinkNaming.clean(text)
    }

    func look(_ kind: DrinkKind) -> DrinkLooks.Look? { looks.look(key: DrinkNaming.lookKey(kind.key, name: names[kind.key]), group: kind.group) }
    /// The one in the middle, also when it is their own.
    var look: DrinkLooks.Look? { kind.map { look($0) } ?? looks.look(key: nil, group: nil) }

    /// Grams of protein in the glass; nil where it is not worth a word.
    var protein: Double? { kind?.protein.map { $0 * Double(ml) / 100 }.flatMap { $0 >= 0.5 ? $0 : nil } }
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

    var tab: DrinkTab? { kind.map(shelf.tab) }

    func choose(_ tab: DrinkTab) {
        guard self.tab != tab, let start = shelf.start(of: tab, usual: service.favourites, free: service.takesNoCaffeine) else { return }
        choose(start)
    }

    /// Found by its name although it was left out: from then on it stands among the others.
    func choose(found kind: DrinkKind) {
        if shelf.index(of: kind.key) == nil { shelf = DrinkShelf(service.offered(also: kind.key)) }
        guard let at = shelf.index(of: kind.key) else { return }
        own = nil
        index = at
        fill()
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
        return DrinkNight.date(day: day, minute: minute, now: service.now())
    }

    func turnDay() {
        day = today ? service.yesterdayKey : service.todayKey
        if !today, minute == nil { minute = 12 * 60 }
        if today, let minute { self.minute = min(minute, DrinkNight.minute(of: service.now())) }
    }

    func backToNow() {
        day = service.todayKey
        minute = nil
    }

    // MARK: Saving

    /// Saves the change of a drink they had.
    func change() async -> Bool {
        guard let editing, !saving else { return false }
        saving = true
        defer { saving = false }
        let same = ml == editing.ml && servings == editing.servings
        return await service.update(editing, ml: ml, servings: same ? nil : servings, at: at ?? editing.takenAt, day: editedDay, to: day)
    }

    /// Adds what stands there, once more with each tap. It counts at once and is written behind, one after the other; what the server refuses
    /// leaves the count again.
    func add() {
        waiting.append(Waiting(draft: DrinkDraft(key: kind?.key, label: own ?? given, ml: ml, servings: servings, at: at, via: via), day: day, name: name))
        guard !saving else { return }
        saving = true
        Task {
            while let next = waiting.first {
                let known = Set((service.days[next.day]?.drinks ?? []).map(\.id))
                guard await service.add([next.draft], day: next.day) else {
                    waiting = []
                    break
                }
                added += (service.days[next.day]?.drinks ?? []).filter { drink in !known.contains(drink.id) && drink.key == next.draft.key }.suffix(1)
                if !waiting.isEmpty { waiting.removeFirst() }
            }
            saving = false
        }
    }

    func remove() async -> Bool {
        guard let editing else { return false }
        return await service.remove(editing)
    }

    /// The last one goes again. The first in the row is already on its way to the server: it is taken back once it is there.
    func undo() async {
        if waiting.count > 1 { waiting.removeLast(); return }
        for _ in 0..<100 where saving { try? await Task.sleep(for: .milliseconds(50)) }
        guard let last = added.last, await service.remove(last) else { return }
        added.removeAll { $0.id == last.id }
    }

    /// Added in this visit, and the name of the last one.
    var tally: (name: String, count: Int)? {
        let count = added.count + waiting.count
        guard count > 0 else { return nil }
        return (waiting.last?.name ?? added.last?.name(french: Kitchen.french) ?? "", count)
    }

    /// The day it goes to, as far as it is known.
    var total: Int? { service.days[day].map { DrinkHydration.total($0.drinks) } }
    var facts: String? { service.days[day].map { DrinkWords.sums(DrinkLogic.sums($0)) }.flatMap { $0.isEmpty ? nil : $0 } }
}
