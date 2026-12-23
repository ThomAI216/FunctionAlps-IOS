import Foundation
import Observation

/// The one check-in page's state: loads the day, holds the answers (`CheckinSheet`), and saves by itself.
/// Every write starts from the server's current row, so a quick answer never wipes a longer one, and each answer goes where it always
/// lived: last night (and the morning's focus) on the MORNING row, the day's feeling in `patient_day_feelings`, the day on the evening row,
/// digestion on the day's gut row.
/// A save is not one write per touch: each submission also records events, so it waits for a long pause, runs one at a time, and is flushed by
/// Done, by leaving the page and by the app going to the background.
@MainActor
@Observable
final class CheckinPageModel {
    enum SaveState: Equatable { case idle, saving, saved, failed(String) }
    enum Phase: Equatable { case loading, ready, failed }

    let kind: CheckinSheet.Kind
    /// `YYYY-MM-DD`: today, or the missed day being caught up.
    let day: String
    let catchingUp: Bool

    private(set) var sheet: CheckinSheet
    private(set) var phase: Phase = .loading
    private(set) var saveState: SaveState = .idle
    /// Something of the moment itself (not digestion alone) reached the server from this page.
    private(set) var checkedIn = false
    /// The night a watch recorded, when one did.
    private(set) var recorded: WearableNight?
    /// False while the clock on the card is only what the watch recorded: it is not written until the member touches the night or says Done.
    private var nightConfirmed = true
    /// The night before this one, offered until the member moves the slider or says "Same as yesterday".
    private(set) var yesterdayNight: (bed: String, wake: String)?
    /// The latest night of the week, for a yesterday without one.
    private var latestNight: (bed: String, wake: String)?
    private var lastNights: [(bed: Int, wake: Int)] = []
    /// What the member usually answers: their own pills come first.
    private(set) var history = PickHistory()
    /// Yesterday's daily check-in is missing: the morning offers to catch it up.
    private(set) var missedYesterday = false
    private(set) var name = ""

    // What the member said
    private(set) var reading = false
    private(set) var readFailed = false
    /// What the words filled, with the answer each was given: Undo takes back only what is still that answer.
    private var fills: [String: Fill] = [:]
    private struct Fill: Equatable { let slider: Double?, picked: [String] }
    private(set) var filled: [String] = []
    private var lastRead = ""

    // While the member talks to Orbi
    /// The cards spoken of, in that order; they stay for the whole talk.
    private(set) var talkCards: [SignalKind] = []
    /// The answer written in advance for what no check-in may read (`SpokenGuard`).
    private(set) var fixedReply: CoachReply?
    /// True when it is not a matter for a check-in at all: Orbi stops listening.
    private(set) var needsAPerson = false
    private var talk: Talk?
    private var talkRead: Task<Void, Never>?
    private struct Talk {
        /// The note as it was before the talk: the words are added to it once, however often they are read.
        let before: String
        var words = "", read = "", reads = 0
    }
    /// A talk is read at its pauses, at most this many times before its end.
    private static let mostReads = 12
    private static let shortest = 6

    /// The morning's answers, shown on the daily check-in until the member moves them or says Done.
    private var carried: [SignalKind: Int] = [:]
    /// How the day moved so far, and the moves not yet written, each at the time it was made.
    private var entries: [DayEntry] = []
    private var moved: [SignalKind: Date] = [:]
    /// The cards that already held an answer when the page opened.
    private(set) var answeredBefore: Set<SignalKind> = []

    private var saved: CheckinSheet
    private var touched = false
    private var wordsOwed = false
    private var debounce: Task<Void, Never>?
    private var writing: Task<Bool, Never>?

    private let checkins: CheckinService
    private let gut: GutService
    private let members: MemberService
    private let auth: AuthService
    private let wearables: WearableService?
    private let pause: Duration

    init(kind: CheckinSheet.Kind, checkins: CheckinService, gut: GutService, members: MemberService, auth: AuthService, wearables: WearableService?,
         yesterday: Bool = false, pause: Duration = .seconds(10)) {
        self.kind = kind
        self.checkins = checkins
        self.gut = gut
        self.members = members
        self.auth = auth
        self.wearables = yesterday ? nil : wearables
        self.pause = pause
        day = yesterday ? checkins.yesterday : checkins.today
        catchingUp = yesterday
        sheet = CheckinSheet(kind: kind)
        saved = CheckinSheet(kind: kind)
    }

    // MARK: Opening

    func load() async {
        phase = .loading
        do {
            let member = try await members.currentMember()
            let id = member.patientId
            name = member.firstName
            async let momentsRead = checkins.moments(patientId: id, day: day)
            async let gutRead = gut.load(patientId: id, day: day)
            let feeling = try await dayFeeling(id)
            let moments = try await momentsRead
            let digestion = try await gutRead
            fill(moments: moments, feeling: feeling, digestion: digestion)
            phase = .ready
            await loadEntries(id)
            await loadNights(id, startedAt: member.profile?.createdAt)
            await loadUsualFeelings(id)
            // The practice sees last night this morning, whether or not it fills the card.
            if let wearables, wearables.isConnected { Task { await wearables.sync() } }
            if let wearables, let night = await wearables.lastNightAnySource(patientId: id) { use(night) }
            else if let wearables, await wearables.mayHaveNight(patientId: id), let night = await wearables.lastNightAfterSync(patientId: id) { use(night) }
        } catch {
            if phase != .ready { phase = .failed }
            await report(error, context: "checkin.load")
        }
    }

    /// The morning needs it; later in the day it only gives the sliders their start, so a failure leaves them waiting.
    private func dayFeeling(_ id: String) async throws -> DayFeeling? {
        if kind == .morning { return try await checkins.dayFeeling(patientId: id, day: day) }
        guard !catchingUp else { return nil }
        do { return try await checkins.dayFeeling(patientId: id, day: day) } catch {
            await report(error, context: "checkin.carry")
            return nil
        }
    }

    private func loadEntries(_ id: String) async {
        guard !catchingUp else { return }
        do { entries = try await checkins.dayEntries(patientId: id) + entries } catch { await report(error, context: "checkin.entries") }
    }

    private func fill(moments: [CheckinMoment], feeling: DayFeeling?, digestion: GutService.State) {
        let morning = CheckinEngine.moment(for: .morning, in: moments)
        let daily = CheckinEngine.moment(for: .evening, in: moments)
        var next = CheckinSheet(kind: kind)
        let own = kind == .morning ? morning : daily
        next.answers = CheckinEngine.answersFromMoment(own)
        next.answers[.sleep] = .empty
        next.catalog = CheckinEngine.catalogPills(from: own)
        next.gut = digestion.today?.answers ?? .blank
        next.redFlags = digestion.today?.redFlags ?? .none
        if next.gut[.reactions]?.specials.reactionsScore == nil {
            let rated = digestion.meals.filter { ISO8601.dayString($0.loggedAt) == digestion.day }.compactMap { digestion.reactions[$0.id] }
            next.gut[.reactions, default: .empty].specials.reactionsScore = GutEngine.mealReactionsScore(rated)
        }
        next.note = (kind == .daily ? digestion.today?.notes : nil) ?? own?.note ?? ""
        if kind == .morning, let feeling {
            next.feeling[.mood] = feeling.mood.map(Double.init)
            next.feeling[.energy] = feeling.energy.map(Double.init)
            next.feeling[.motivation] = feeling.motivation.map(Double.init)
            next.feelingPills = feeling.pills
        }
        var base = next
        if let morning, morning.hasSleep {
            next.night = CheckinEngine.answersFromMoment(morning)[.sleep] ?? .empty
            base.night = next.night
        } else if let daily, daily.hasSleep {
            // An older daily row still holds the night: shown, and moved to the morning row by the next save.
            next.night = CheckinEngine.answersFromMoment(daily)[.sleep] ?? .empty
        }
        sheet = next
        saved = base
        lastRead = next.note
        carried = kind == .daily && !catchingUp ? CheckinSheet.carried(morning: morning, feeling: feeling) : [:]
        answeredBefore = Set(DayCurve.kinds.filter { step($0) != nil })
        #if DEBUG
        showcase()
        #endif
    }

    private func loadNights(_ id: String, startedAt: Date?) async {
        let calendar = Calendar.current
        guard let previous = CheckinDayLabel.previousDay(of: day, calendar: calendar) else { return }
        var since = day, week = day
        for back in 1...PickHistory.days {
            since = CheckinDayLabel.previousDay(of: since, calendar: calendar) ?? since
            if back == 6 { week = since }
        }
        guard let days = try? await checkins.momentsRange(patientId: id, since: since) else { return }
        for (key, moments) in days where key < day { for moment in moments { history.add(moment: moment.pills) } }
        var clocks: [String: (bed: String, wake: String)] = [:]
        for (key, moments) in days where key < day && key >= week {
            if let m = moments.first(where: { $0.sleepBedTime != nil && $0.sleepWakeTime != nil }), let bed = m.sleepBedTime, let wake = m.sleepWakeTime {
                clocks[key] = (bed, wake)
            }
        }
        yesterdayNight = clocks[previous]
        latestNight = clocks.keys.max().flatMap { clocks[$0] }
        lastNights = clocks.values.compactMap { night in
            guard let bed = NightRange.position(night.bed), let wake = NightRange.position(night.wake) else { return nil }
            return (bed, wake)
        }
        if kind == .morning, Self.yesterdayApplies(startedAt: startedAt, today: day) {
            missedYesterday = !CheckinEngine.slotIsDone(days[previous] ?? [], .evening)
        }
    }

    /// The morning's "why" and "what helped" live on their own table. Without them the questions keep their own order.
    private func loadUsualFeelings(_ id: String) async {
        guard kind == .morning, let since = Calendar.current.date(byAdding: .day, value: -PickHistory.days, to: checkins.moment) else { return }
        guard let feelings = try? await checkins.dayFeelings(patientId: id, since: ISO8601.dayString(since)) else { return }
        for feeling in feelings where feeling.day < day { history.add(feeling: feeling.pills) }
    }

    /// False for a member whose profile started today (local day) or later: there is no yesterday to catch up on.
    static func yesterdayApplies(startedAt: Date?, today: String, calendar: Calendar = .current) -> Bool {
        guard let startedAt else { return true }
        return ISO8601.dayString(startedAt, calendar: calendar) < today
    }

    /// A recorded night fills the card unless the member already told theirs.
    private func use(_ night: WearableNight) {
        recorded = night
        guard sheet.bed == nil, sheet.wake == nil, sheet.night.specials.durationMin == nil else { return }
        sheet.apply(night)
        nightConfirmed = false
    }

    // MARK: The day so far

    /// A card's answer: this check-in's, else the morning's.
    func step(_ card: SignalKind) -> Int? { sheet.step(card) ?? carried[card] }

    /// The ring's six answers.
    var values: FeelingValues {
        var out = FeelingValues()
        for card in FeelingValues.order { out[card] = step(card) }
        return out
    }

    /// How a signal moved today, oldest first.
    func trail(_ card: SignalKind) -> [DayEntry] { catchingUp ? [] : DayCurve.trail(entries, card) }

    /// The page opened on an earlier answer that has not moved since: the card says it still can.
    func canMoveAgain(_ card: SignalKind) -> Bool { !catchingUp && answeredBefore.contains(card) && moved[card] == nil }

    // MARK: Answering

    /// The one way an answer changes.
    func edit(_ change: (inout CheckinSheet) -> Void) {
        guard phase == .ready else { return }
        let before = sheet
        change(&sheet)
        noteMoves(from: before)
        if sheet.night != before.night { nightConfirmed = true }
        touched = true
        schedule()
    }

    private func noteMoves(from before: CheckinSheet) {
        guard !catchingUp else { return }
        for card in DayCurve.kinds where sheet.step(card) != before.step(card) {
            moved[card] = sheet.step(card) == nil ? nil : checkins.moment
        }
    }

    /// The paths the member moved by hand on a card: what Orbi never overwrites (`CheckinPageModel+Orbi`).
    private(set) var byHand: Set<String> = []

    func set(_ card: SignalKind, _ step: Int) {
        byHand.insert(CheckinSheet.path(card, kind))
        edit { $0.setStep(card, step) }
    }

    #if DEBUG
    /// The screenshots' answers, put in while the page is still loading; nothing is saved.
    func edit(force: Bool, _ change: (inout CheckinSheet) -> Void) { change(&sheet) }
    func showcaseTalk(_ cards: [SignalKind], filled paths: [String]) { talkCards = cards; filled = paths }
    #endif

    /// The night on the slider: the member's own, else yesterday's (or the latest one) as a proposal.
    var shownNight: (bed: String, wake: String) {
        if let bed = sheet.bed, let wake = sheet.wake { return (bed, wake) }
        return yesterdayNight ?? latestNight ?? ("22:30", "06:30")
    }
    var nightIsTold: Bool { sheet.bed != nil && sheet.wake != nil }
    var isSameAsYesterday: Bool {
        guard nightIsTold, let yesterdayNight else { return false }
        return sheet.bed == yesterdayNight.bed && sheet.wake == yesterdayNight.wake
    }
    /// Minutes away from the member's own last nights; nil until the night is told, or without enough of them.
    var nightShift: Int? {
        guard nightIsTold, let bed = NightRange.position(sheet.bed), let wake = NightRange.position(sheet.wake) else { return nil }
        return NightRange.shift(bed: bed, wake: wake, last: lastNights)
    }

    // MARK: Saving

    private func schedule() {
        debounce?.cancel()
        let pause = self.pause
        debounce = Task { [weak self] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            _ = await self?.flush()
        }
    }

    /// Writes what changed, now. True when nothing is left unsaved. A failure keeps the answers on the page; the next save sends them again.
    @discardableResult
    func flush() async -> Bool {
        debounce?.cancel()
        while let writing { _ = await writing.value }
        guard phase == .ready, touched, due != saved || wordsOwed || !moved.isEmpty else { return true }
        let task = Task { await self.write() }
        writing = task
        return await task.value
    }

    /// What may be written now: the page, without a recorded clock nobody has confirmed.
    private var due: CheckinSheet {
        guard !nightConfirmed else { return sheet }
        var out = sheet
        out.night.specials = saved.night.specials
        return out
    }

    private func write() async -> Bool {
        defer { writing = nil }
        saveState = .saving
        let now = due
        do {
            let id = try await members.currentMember().patientId
            // The day's words also ride with its digestion, so the care team reads them wherever it looks.
            if kind == .daily, now.note != saved.note { wordsOwed = true }
            // Each part is marked saved as it lands, so a failure half-way never sends a part twice. The moment goes first, digestion last.
            try await writeMoments(id, now)
            if now.changesFeeling(from: saved) {
                try await writeFeeling(id, now)
                saved.feeling = now.feeling
                saved.feelingPills = now.feelingPills
                checkedIn = true
            }
            if now.changesDigestion(from: saved) || (wordsOwed && GutEngine.hasAnyAnswer(now.gut)) { try await writeDigestion(id, now) }
            wordsOwed = false
            saved = now
            try await writeEntries(id, now)
            saveState = .saved
            return true
        } catch {
            await report(error, context: "checkin.autosave")
            saveState = .failed((error as? AppError)?.userMessage ?? String(describing: error))
            return false
        }
    }

    /// Each change is one more entry, at the time it was made: the rows above keep only the latest answer.
    private func writeEntries(_ id: String, _ now: CheckinSheet) async throws {
        let due = moved
        let new = due.compactMap { card, at in now.step(card).map { DayEntry(kind: card, step: $0, at: at) } }
            .filter { DayCurve.trail(entries, $0.kind).last?.step != $0.step }
            .sorted { $0.at < $1.at }
        if !new.isEmpty { try await checkins.saveDayEntries(new, patientId: id) }
        entries += new
        for (card, at) in due where moved[card] == at { moved[card] = nil }
    }

    /// `member_submit_checkin` replaces the whole row, so each submission starts from what the row holds now.
    private func writeMoments(_ id: String, _ now: CheckinSheet) async throws {
        let morningChanged = now.changesMorningRow(from: saved), dailyChanged = now.changesDailyRow(from: saved)
        guard morningChanged || dailyChanged else { return }
        let moments = try await checkins.moments(patientId: id, day: day)
        if morningChanged {
            let row = CheckinEngine.moment(for: .morning, in: moments)
            var answers = CheckinEngine.answersFromMoment(row)
            answers[.sleep] = now.night
            if kind == .morning { answers[.energy, default: .empty].sliders["mind"] = now.slider("energy.mind"); answers[.energy]?.pills["worst_dip"] = now.picked("energy.worst_dip"); answers[.stress] = now.answers[.stress] ?? .empty }
            let note = kind == .morning ? now.note : row?.note
            _ = try await checkins.save(slot: .morning, answers: answers, catalogPills: CheckinEngine.catalogPills(from: row), note: note, patientId: id, day: day, clearing: row != nil)
            saved.night = now.night
            if kind == .morning { saved.answers = now.answers; saved.note = now.note }
            checkedIn = true
        }
        if dailyChanged {
            _ = try await checkins.save(slot: .evening, answers: CheckinService.withoutSleep(now.answers), catalogPills: now.catalog, note: now.note, patientId: id, day: day,
                                        clearing: CheckinEngine.moment(for: .evening, in: moments) != nil)
            saved.answers = now.answers
            saved.catalog = now.catalog
            saved.note = now.note
            checkedIn = true
        }
    }

    private func writeFeeling(_ id: String, _ now: CheckinSheet) async throws {
        let mood = now.feeling[.mood], energy = now.feeling[.energy], motivation = now.feeling[.motivation]
        var feeling = DayFeeling(day: day)
        feeling.mood = mood.map { Int($0) }
        feeling.energy = energy.map { Int($0) }
        feeling.motivation = motivation.map { Int($0) }
        feeling.pills = DayFeelingSchema.cleanedPills(now.feelingPills, mood: mood, energy: energy, motivation: motivation)
        feeling.endRule = MorningRules.rule(mood: mood, energy: energy, motivation: motivation).id
        try await checkins.saveDayFeeling(feeling, patientId: id)
    }

    private func writeDigestion(_ id: String, _ now: CheckinSheet) async throws {
        // In the morning the page does not show the day's words, so it hands back the ones already there.
        let notes = kind == .daily ? now.note : try await gut.load(patientId: id, day: day).today?.notes
        _ = try await gut.save(patientId: id, answers: now.gut, notes: notes, redFlags: now.redFlags, day: day, clearing: GutEngine.hasAnyAnswer(saved.gut) || saved.redFlags.any)
    }

    /// Done: what the page shows is what the member confirms, a recorded night and the morning's answers included.
    func finish() async -> Bool {
        if !nightConfirmed { nightConfirmed = true; touched = true }
        let kept = carried.filter { sheet.step($0.key) == nil }
        if !kept.isEmpty { edit { for (card, step) in kept { $0.setStep(card, step) } } }
        return await flush()
    }

    // MARK: "Tell me"

    var hasUnreadWords: Bool {
        let now = sheet.note.trimmingCharacters(in: .whitespacesAndNewlines)
        return now.count >= 12 && now != lastRead.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The cards the words filled ("Heard you").
    var heard: Set<SignalKind> { Set(filled.filter { DayFeelingSchema.Ask(influencePath: $0) == nil }.map(CheckinSheet.card(of:))) }

    /// Orbi was tapped.
    func beginTalk() {
        readFailed = false
        fixedReply = nil
        needsAPerson = false
        talk = Talk(before: sheet.note)
    }

    /// At every word: the card it is about is there at once, before anything has been read.
    func listen(to words: String) { show(SpokenCards.cards(in: words)) }

    private func show(_ cards: [SignalKind]) {
        let offered = Set(CheckinSheet.cards(kind) + CheckinSheet.hidden(kind))
        talkCards += cards.filter { offered.contains($0) && !talkCards.contains($0) }
    }

    /// The member took a breath: the words so far go in the note and are read.
    func pauseTalk(_ words: String) async {
        keep(words)
        guard let talk, talk.reads < Self.mostReads else { return }
        await readTalk()
    }

    func endTalk(_ words: String) async {
        if talk == nil { beginTalk() }
        listen(to: words)
        keep(words)
        await readTalk()
        talk = nil
    }

    private func keep(_ words: String) {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, let talk, talk.words != words else { return }
        self.talk?.words = words
        edit { $0.note = talk.before.isEmpty ? words : talk.before + "\n\n" + words }
    }

    /// One reading at a time; the next one takes everything said meanwhile.
    private func readTalk() async {
        while let running = talkRead { await running.value }
        guard let now = talk, now.words != now.read, now.words.count >= Self.shortest else { return }
        let task = Task {
            defer { talkRead = nil }
            talk?.reads += 1
            // A later sentence may correct what Orbi filled, never what the member moved.
            guard let paths = await fillIn(from: now.words, mine: filled) else { return }
            talk?.read = now.words
            lastRead = sheet.note
            show(paths.map(CheckinSheet.card(of:)))
        }
        talkRead = task
        await task.value
    }

    /// Reads the note the member typed. The words are kept for the care team whatever happens here.
    func readNote() async {
        let note = sheet.note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reading, note.count >= 12 else { return }
        fixedReply = nil
        needsAPerson = false
        if await fillIn(from: note, mine: []) != nil { lastRead = note }
    }

    /// Fills what is still open, and again what words filled before (`mine`) when the member has not touched it since.
    /// The paths filled, nil when the words could not be read.
    private func fillIn(from words: String, mine: [String]) async -> [String]? {
        let screened = SpokenGuard.screen(words)
        if let reason = screened.reason {
            fixedReply = CoachCopy.reply(for: reason)
            needsAPerson = screened.stops
        }
        readFailed = false
        guard screened.words.count >= Self.shortest else { return [] }
        reading = true
        defer { reading = false }
        do {
            let proposal = try await checkins.extractFromNote(screened.words, menu: CheckinSheet.menu(kind))
            var next = sheet
            next.clear(mine.filter { isStillMine($0) && (proposal.sliders[$0] != nil || proposal.pills[$0]?.isEmpty == false) })
            let paths = next.fill(from: proposal)
            guard !paths.isEmpty else { return [] }
            if next != sheet { edit { $0 = next } }
            for path in paths { fills[path] = Fill(slider: next.slider(path), picked: next.picked(path)) }
            filled += paths.filter { !filled.contains($0) }
            return paths
        } catch {
            readFailed = true
            await report(error, context: "checkin.extract")
            return nil
        }
    }

    /// Filled from the words, and still that answer.
    private func isStillMine(_ path: String) -> Bool { fills[path] == Fill(slider: sheet.slider(path), picked: sheet.picked(path)) }

    func undoFill() {
        let paths = filled.filter(isStillMine)
        filled = []
        fills = [:]
        talkCards = []
        guard !paths.isEmpty else { return }
        edit { $0.clear(paths) }
    }

    private func report(_ error: Error, context: StaticString) async {
        guard let error = error as? AppError else {
            Log.data.error("\(context, privacy: .public): \(String(describing: error), privacy: .public)")
            return
        }
        Log.error(error, in: Log.data, context: context)
        if case .unauthorized = error { await auth.handleUnauthorized() }
    }
}
