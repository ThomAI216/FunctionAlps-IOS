import Foundation
import Observation
import UserNotifications

/// The member's supplements as one shared, observable value: Home's card, the Plan's list and each supplement's
/// page read the same load. A tick shows at once and is written behind (put back if the write fails); every fresh
/// read re-plans the phone's grouped reminders (`NotificationService` → `SupplementReminders`), so a ticked
/// moment never reminds and a new day's reminders exist before the app is opened.
///
/// Two sources, one list: what the practice prescribed (`supplements()`), then what the member added themselves
/// (`ownSupplements()`, ids `own:<uuid>`). The id decides where a write goes. The member's own never cost the
/// prescribed ones: when only their read fails, the list still shows, with the own ones last seen.
@MainActor
@Observable
final class SupplementService {
    enum Phase: Equatable {
        case idle
        case loading
        case loaded([Supplement])
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    /// A tick the server refused or could not take (shown once on the page, then cleared).
    private(set) var tickError: String?
    /// The member's own supplements could not be read (the prescribed ones could).
    private(set) var ownFailed = false
    /// Moves with every tick and every change of the member's own: what today's supplements brought is read again.
    private(set) var version = 0
    private(set) var dayNutrients: SupplementNutrients?
    /// Every new state of the list, for the widgets.
    @ObservationIgnored var onList: (([Supplement]) -> Void)?
    /// When each supplement is taken and how long it acts, for the wheel of the day.
    private(set) var day: SupplementDay?
    /// The last read of `day` failed and nothing of today is known.
    private(set) var dayFailed = false

    private let backend: any FunctionAlpsBackend
    private let auth: AuthService
    private let notifications: NotificationService
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    @ObservationIgnored private var loading = false
    /// A write landed while a read was running: that read may be older than the write, so it runs once more.
    @ObservationIgnored private var loadAgain = false
    /// Whose list is in memory: another member on this phone never sees it, not even while theirs loads.
    @ObservationIgnored private var loadedFor: String?
    /// The day the member's own were last read.
    @ObservationIgnored private var ownDay: String?
    /// Approved sentences by supplement, once they were read. A failed read leaves no entry: then nothing is claimed.
    private(set) var tips: [String: [SupplementTip]] = [:]
    @ObservationIgnored private let photoURLs = PhotoURLCache()
    /// The web search for a product, kept beyond its page.
    let searches: SupplementSearches
    @ObservationIgnored private var nutrientsRead: (key: String, task: Task<SupplementNutrients?, Never>)?
    @ObservationIgnored private var dayRead: (key: String, task: Task<SupplementDay?, Never>)?

    private enum Key { static let explained = "fa.supplements.reminderExplained" }

    init(backend: any FunctionAlpsBackend, auth: AuthService, notifications: NotificationService,
         defaults: UserDefaults = .standard, now: @escaping @Sendable () -> Date = { Date() }) {
        self.backend = backend
        self.auth = auth
        self.notifications = notifications
        self.defaults = defaults
        self.now = now
        searches = SupplementSearches(defaults: defaults, now: now, member: { auth.currentUserId }, ask: { id in
            do { return try await backend.supplementLookup(id: id) } catch AppError.unauthorized {
                await auth.handleUnauthorized()
                throw AppError.unauthorized
            }
        }, tell: { await notifications.supplementFound() })
    }

    var supplements: [Supplement] {
        if case .loaded(let list) = phase { return list }
        return []
    }

    /// What the practice prescribed, without the member's own.
    var prescribed: [Supplement] { supplements.filter { !$0.isOwn } }

    func supplement(id: String) -> Supplement? { supplements.first { $0.id == id } }

    /// Today's ticks for Home (due today, active), in day order.
    func rows() -> [SupplementLogic.Row] { SupplementLogic.rows(supplements, now: now()) }

    // MARK: Reading

    /// Keeps what is on screen while refreshing; only a first load shows the skeleton.
    func load() async {
        searches.resume()
        guard !loading else { return }
        loading = true
        defer { loading = false }
        repeat {
            loadAgain = false
            await read()
        } while loadAgain
    }

    /// After a write: never settles for a read that was already on its way.
    private func reload() async {
        if loading { loadAgain = true } else { await load() }
    }

    private func read() async {
        if loadedFor != auth.currentUserId {
            loadedFor = auth.currentUserId
            phase = .idle
            dayNutrients = nil
            nutrientsRead = nil
            tips = [:]
            forgetDay()
        }
        if case .loaded = phase {} else { phase = .loading }
        let member = loadedFor
        async let own = readOwn()
        do {
            let prescribed = try await backend.supplements()
            let fresh = await own
            guard loadedFor == member else { return }   // signed out meanwhile: not theirs to see
            ownFailed = fresh == nil
            // The own ones last seen stand in, but only today's: yesterday's ticks are not today's.
            let today = ISO8601.dayString(now())
            let kept = ownDay == today ? supplements.filter(\.isOwn) : []
            if fresh != nil { ownDay = today }
            let list = SupplementLogic.merged(prescribed: prescribed, own: fresh ?? kept)
            phase = .loaded(list)
            await publish(list)
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "supplements.load")
            if case .unauthorized = error { await auth.handleUnauthorized(); return }
            if supplements.isEmpty { phase = .failed(error.userMessage) }
        } catch {
            Log.data.error("supplements.load: \(String(describing: error), privacy: .public)")
            if supplements.isEmpty { phase = .failed(AppError.unknown(detail: String(describing: error)).userMessage) }
        }
    }

    private func publish(_ list: [Supplement]) async {
        onList?(list)
        await notifications.updateSupplements(list)
    }

    /// Signed out: nothing of this member stays in memory.
    func reset() {
        phase = .idle
        tickError = nil
        ownFailed = false
        dayNutrients = nil
        nutrientsRead = nil
        tips = [:]
        forgetDay()
        searches.forget()
        loadedFor = nil
        ownDay = nil
        if loading { loadAgain = auth.currentUserId != nil }
    }

    /// Nil = could not be read; the caller keeps what it had.
    private func readOwn() async -> [Supplement]? {
        do {
            return try await backend.ownSupplements()
        } catch {
            Log.data.error("supplements.own: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    func retry() async { await load() }

    // MARK: Ticking

    /// Ticks (or un-ticks) one moment of today. Optimistic; a failed write puts the supplement back.
    func setTaken(_ taken: Bool, supplementId: String, moment: SupplementMoment) async {
        guard case .loaded(let list) = phase, let index = list.firstIndex(where: { $0.id == supplementId }) else { return }
        let previous = list[index]
        guard previous.isTaken(moment) != taken else { return }
        tickError = nil
        var updated = list
        updated[index] = previous.setting(moment, taken: taken, at: now())
        phase = .loaded(updated)
        await publish(updated)
        do {
            try await write(id: supplementId, moment: moment, taken: taken, day: nil)
            version += 1
            if taken { await notifications.supplementAnswered(moment: moment, day: ISO8601.dayString(now())) }
            await reload()   // the observance and the strip follow the tick
        } catch {
            if case .loaded(var current) = phase, let i = current.firstIndex(where: { $0.id == supplementId }) {
                current[i] = previous
                phase = .loaded(current)
                await publish(current)
            }
            report(error, context: "supplements.tick")
            tickError = (error as? AppError)?.userMessage ?? AppError.unknown(detail: String(describing: error)).userMessage
        }
    }

    func clearTickError() { tickError = nil }

    /// The "Taken" button on a grouped reminder: every supplement of the group, for the day the reminder was for.
    /// Works from a cold start (nothing loaded): the writes go straight to the server, then the list is read.
    func logTaken(_ group: SupplementReminders.Group) async {
        let today = ISO8601.dayString(now())
        for id in group.supplementIds {
            do {
                try await write(id: id, moment: group.moment, taken: true, day: group.day == today ? nil : group.day)
            } catch {
                report(error, context: "supplements.notificationTaken")
            }
        }
        version += 1
        await notifications.supplementAnswered(moment: group.moment, day: group.day)
        await reload()
    }

    /// Ticks made on a widget, for the day they were made. Returns the ones that were written; the others are tried again later.
    func record(_ taken: Bool, ids: [String], moment: SupplementMoment, day: String) async -> Set<String> {
        let today = ISO8601.dayString(now())
        var written: Set<String> = []
        for id in ids {
            do {
                try await write(id: id, moment: moment, taken: taken, day: day == today ? nil : day)
                written.insert(id)
            } catch {
                report(error, context: "supplements.widget")
            }
        }
        guard !written.isEmpty else { return [] }
        version += 1
        if taken { await notifications.supplementAnswered(moment: moment, day: day) }
        await reload()
        return written
    }

    /// The id alone says where a tick goes, so a notification's button works before anything is loaded.
    private func write(id: String, moment: SupplementMoment, taken: Bool, day: String?) async throws {
        if let own = SupplementID.own(id) {
            try await backend.logOwnSupplement(id: own, moment: moment, taken: taken, day: day)
        } else {
            try await backend.logSupplement(planId: id, moment: moment, taken: taken, day: day)
        }
    }

    /// "Later" on a grouped reminder.
    func snooze(_ group: SupplementReminders.Group) async {
        await notifications.snoozeSupplements(moment: group.moment, day: group.day, ids: group.supplementIds)
    }

    private func report(_ error: Error, context: StaticString) {
        guard let appError = error as? AppError else { return }
        Log.error(appError, in: Log.data, context: context)
        if case .unauthorized = appError { Task { await auth.handleUnauthorized() } }
    }

    // MARK: The member's own

    /// What the phone read on a label, or a typed name → the product and its composition.
    func identify(_ question: SupplementQuestion) async throws -> SupplementFinding {
        try await signedIn { try await self.backend.identifySupplement(question) }
    }

    /// Starts a web search for a product: a name or a barcode, never who asks.
    func research(_ question: SupplementResearchQuestion) async throws -> SupplementLookup {
        try await signedIn { try await self.backend.researchSupplement(question) }
    }

    func lookup(id: String) async throws -> SupplementLookup {
        try await signedIn { try await self.backend.supplementLookup(id: id) }
    }

    /// While a page is on screen: reads the list again every twenty seconds as long as a composition is still being searched for, four
    /// minutes at most.
    func followSearches(pause: Duration = .seconds(20)) async {
        for _ in 0..<12 where supplements.contains(where: \.isBeingSearched) {
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            await load()
        }
    }

    /// The approved sentences of these supplements, each read once while the member stays signed in. Quiet when it fails.
    func loadTips(_ ids: [String]) async {
        let member = loadedFor, backend = self.backend
        let missing = ids.filter { tips[$0] == nil }
        let read = await withTaskGroup(of: (String, [SupplementTip]?).self) { group in
            for id in missing { group.addTask { (id, try? await backend.supplementTips(id: id)) } }
            var out: [String: [SupplementTip]] = [:]
            for await (id, found) in group { if let found { out[id] = found } }
            return out
        }
        guard loadedFor == member, !read.isEmpty else { return }
        tips.merge(read) { _, new in new }
    }

    /// Where to read a product's picture, for this member and for an hour.
    func photoURL(path: String) async -> URL? {
        if let known = await photoURLs.url(for: path, now: now()) { return known }
        guard let url = try? await backend.productImageURL(path: path) else { return nil }
        await photoURLs.store(url, for: path, expires: now().addingTimeInterval(3570))
        return url
    }

    /// Adds a supplement (`id` nil) or changes one.
    func save(_ draft: OwnSupplementDraft, id: String? = nil) async throws {
        let own = id.flatMap(SupplementID.own)
        try await signedIn { _ = try await self.backend.putOwnSupplement(id: own, draft: draft) }
        version += 1
        await reload()
    }

    func setStatus(_ status: OwnSupplementStatus, id: String) async throws {
        guard let own = SupplementID.own(id) else { return }
        try await signedIn { try await self.backend.setOwnSupplementStatus(id: own, status: status) }
        version += 1
        // Stopped is gone at once; the read confirms it and takes its reminders away.
        if status == .stopped, case .loaded(let list) = phase { phase = .loaded(list.filter { $0.id != id }) }
        await reload()
    }

    private func signedIn<Value: Sendable>(_ work: @MainActor () async throws -> Value) async throws -> Value {
        do { return try await work() } catch AppError.unauthorized {
            await auth.handleUnauthorized()
            throw AppError.unauthorized
        }
    }

    // MARK: What today's supplements brought

    /// Today's amount of one nutrient from the ticked supplements; nil when nothing is known.
    func nutrientToday(_ key: String) -> SupplementNutrients.Entry? {
        guard let dayNutrients, dayNutrients.day == ISO8601.dayString(now()) else { return nil }
        return dayNutrients.entry(key)
    }

    /// How many nutrients today's ticked supplements brought; 0 while nothing is known.
    var nutrientCountToday: Int {
        guard let dayNutrients, dayNutrients.day == ISO8601.dayString(now()) else { return 0 }
        return dayNutrients.nutrients.filter { $0.amount > 0 }.count
    }

    /// Read once per day and tick, however many lines of a page ask. Quiet when it fails: the line stays away.
    func loadNutrients() async {
        let day = ISO8601.dayString(now())
        let key = "\(auth.currentUserId ?? "")#\(day)#\(version)"
        if let running = nutrientsRead, running.key == key { _ = await running.task.value; return }
        let backend = self.backend
        let task = Task { () -> SupplementNutrients? in
            guard let days = try? await backend.supplementNutrients(from: day, to: day) else { return nil }
            return days.first { $0.day == day } ?? SupplementNutrients(day: day, nutrients: [])
        }
        nutrientsRead = (key, task)
        let answer = await task.value
        guard nutrientsRead?.key == key else { return }
        if let answer { dayNutrients = answer } else { nutrientsRead = nil }
    }

    // MARK: The day on the wheel

    /// Today's supplements with their times; nil while nothing of today is known.
    var today: SupplementDay? { day.flatMap { $0.day == ISO8601.dayString(now()) ? $0 : nil } }

    /// Read once per day and tick, however many wheels ask (`.task(id: version)`). A failed read is asked again by the next one,
    /// and leaves what was known of today in place.
    func loadDay() async {
        let today = ISO8601.dayString(now())
        let key = "\(auth.currentUserId ?? "")#\(today)#\(version)"
        if let running = dayRead, running.key == key { _ = await running.task.value; return }
        let backend = self.backend
        let task = Task { () -> SupplementDay? in
            do { return try await backend.supplementDay(today) } catch {
                Log.data.error("supplements.day: \(String(describing: error), privacy: .public)")
                return nil
            }
        }
        dayRead = (key, task)
        let answer = await task.value
        guard dayRead?.key == key else { return }
        // The day that was asked for, also when the answer does not repeat it.
        if let answer { day = SupplementDay(day: today, taken: answer.taken) } else { dayRead = nil }
        dayFailed = answer == nil && self.today == nil
    }

    private func forgetDay() {
        day = nil
        dayRead = nil
        dayFailed = false
    }

    // MARK: The first-time explanation

    /// Reminders are ON by default, so the only ask is the system's notification permission — explained once, the
    /// first time supplements are shown, and only while the phone has not been asked yet.
    var shouldExplainReminders: Bool {
        #if DEBUG
        if Showcase.isOn { return false }   // a screenshot never opens on the permission explanation
        #endif
        guard !defaults.bool(forKey: Key.explained), notifications.authorization == .notDetermined,
              notifications.prefs.supplementRemindersEnabled else { return false }
        return supplements.contains { $0.isActive && $0.dueToday }
    }

    func markRemindersExplained() { defaults.set(true, forKey: Key.explained) }

    /// "Turn on reminders" on the explanation, or a reminder just switched on: the system prompt, then the plan with the
    /// supplements in it.
    func enableReminders() async {
        markRemindersExplained()
        await notifications.askIfNeeded()
        await notifications.replan(snapshot: nil, wearables: nil)
    }
}
