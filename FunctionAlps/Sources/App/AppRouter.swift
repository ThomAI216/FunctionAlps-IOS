import SwiftUI

/// Type-safe navigation routes. Each tab owns a `NavigationStack` bound to one path.
enum Route: Hashable {
    case profile
    case settings
    case meal(String)
    case checkin(MomentSlot)
    /// The check-in by the clock: the morning's or the day's.
    case feel
    /// Yesterday's daily check-in, caught up on.
    case checkinYesterday
    /// The whole day behind Home's Actions and Supplements pills.
    case todayActions(supplementsFirst: Bool)
    case track(String)
    case read(String)
    /// One Foundation Track day's reads, on their own page (Library → a day with several reads).
    case libraryDay(Int)
    /// A habit's video, played in the app (Library → Watch).
    case libraryVideo(LibraryVideo)
    /// One living scene (Library → Living scenes), by its id in the bank.
    case living(String)
    /// All the living scenes, by level.
    case livingShelf
    /// The mini track of what the practice sent with its messages ("Your practitioner's picks").
    case sentTrack
    /// One personal mini track the practice built for this member (`patient_tracks`), by its id.
    case personalTrack(String)
    /// One episode of "The FunctionAlps Show" (Library), by its event slug.
    case episode(String)
    // Profile tab subpages (the Expo `(screens)/profile-*`, `guide`, `privacy-*`, `legal/*`)
    case carePlan
    /// The client's care plan screens (CLINICAL 2026-11-12): one objective, "Why we're doing this", "Your situation &
    /// evolution", and the journey (more than one programme).
    case clientObjective(String)
    case carePlanWhy
    case carePlanSituation
    case carePlanJourney
    case carePlanFocus(String)
    case carePlanAction(String)
    /// One action of the plan (a habit), opened on its action card.
    case action(String)
    /// One supplement's page (Home's "Supplements today", the Plan's list), by its plan id.
    case supplement(String)
    /// All the member's supplements (the food page's card).
    case supplements
    /// The supplements of one moment, ticked with Orbi (a widget opens it); nil = the whole day.
    case orbiSupplements(SupplementMoment?)
    /// Photograph a supplement to add it (the food page).
    case supplementScan
    /// The bank of foundation actions a member may add themselves, and one card of it.
    case actionBank
    case bankCard(String)
    /// One of today's-focus habits (`habit_bank` id), opened from Home's "Do it now": the action card with the two focus buttons under it.
    case focusCard(String)
    /// The kickoff morning routine, walked one step per screen.
    case kickoff
    /// Today's focus as a page: where the morning check-in lands once it is saved (owner, 2026-11-13).
    case todayFocus
    /// A Foundation Track action's card (`habit_bank` id), on the version the day shows (`easy` · `standard` · `further`).
    case trackCard(String, face: String)
    /// One Foundation Track habit's page (Home's actions card → "See the habit"), by its action key.
    case habit(String)
    /// The Foundation Track's approved day-7 summary.
    case trackSummary
    /// The Foundation Track's day as its own page (Home's track card opens it).
    case trialDay(Int?)
    /// The fourteen days, as a climb.
    case trialPath
    case baseline
    case feedback
    case guide
    case guideChapter(String)
    case privacy
    case consents
    case viewData
    case legal(String)
    case messages
    /// Messages opened FROM a meal: the thread starts with that meal as its context chip.
    case messagesAbout(mealId: String, name: String?)
    case help
    /// What Orbi knows of the member, to see, correct and forget.
    case orbiKnows
    /// Whether they drink alcohol and caffeine.
    case drinkHabits
    case wearables
    /// The member's own Apple Health page (today next to their week).
    case health
    // Macros & micros (the Expo `macros-details`, `nutrition-macros`, `micronutrients`, `micro-group/*`, `micro-nutrient/*`)
    case macros
    case nutritionTargets
    /// The targets, scrolled to one card: `kcal` · `protein` · `carbs` · `fat` · `fibre`.
    case nutritionTarget(String)
    case micronutrients
    case microGroup(String)
    case microNutrient(String)
    case macro(String)
    /// The nutrition coach (Orbi answers questions about the member's own food log), opened on a topic: `protein`, `iron`, nil = the day.
    case nutritionCoach(topic: String?)
    /// "Food that fits your life" (2026-12-22): the hub and its pages.
    case foodLife(FoodLifePage)
    /// One recipe, opened outside the plan (the recipe book, the pantry, a card in the chat).
    case recipe(String)
    case notifications
    case gutCheckin
    case gutIntelligence
    // Released lab results (labs workspace v2, WP-7b): the list, one release, one marker of it
    case labResults
    case labResult(String)
    case labMarker(releaseId: String, markerId: String)
    /// The camera movement test (MotionKit), and one of its exercises. Not linked from any member screen: Settings opens it from a
    /// long press on the version line.
    case motionLab
    case motionTest(MotionExercise.Kind)
    /// What the care team released to the member: reports, lab reports, resources, invoices.
    case documents
    /// One consultation report as a structured page (Documents → "Your consultation reports"), by its report id.
    case reportDoc(String)
    // Trends rework (2026-11-10): one signal's page, one device's page (`TrendsEngine.appleHealthKey` or a vendor key),
    // and the patterns the practitioner shared.
    case trendSignal(TrendSignal)
    case trendDevice(String)
    case trendPatterns
    /// "About <signal>": the practice's explanation of one signal (`SignalAboutKey`: sleep · energy · focus · mood · stress ·
    /// digestion · score), from its Trends row, its page, or the Functional score card.
    case signalAbout(String)
    /// The workout library (Library → "See all").
    case workouts
    /// A prescribed training session (the sports module), by its `training_sessions` id; one of its exercises by block id.
    case training(String)
    /// The same session opened from a calendar entry (Home's next session / "Your week", a workout reminder): finishing it marks the entry done.
    case trainingEntry(sessionId: String, entryId: String)
    case trainingExercise(sessionId: String, blockId: String)
    /// One exercise of their own workouts over time: the library's id when it is one of its exercises, and its name.
    case exerciseHistory(id: String?, name: String)
}

@MainActor
@Observable
final class AppRouter {
    var homePath: [Route] = []
    var trendsPath: [Route] = []
    var foodPath: [Route] = []
    var libraryPath: [Route] = []
    var profilePath: [Route] = []

    /// The web app's five tabs, in its order.
    enum Tab: Hashable, CaseIterable { case home, trends, food, library, profile }
    var tab: Tab = .home
    /// Items the practice sent and the member never opened — the Library tab's badge (refreshed on each tab change).
    var libraryBadge = 0

    /// A check-in reminder opens the check-in by the clock; the screenshots name the moment they frame.
    private static func checkinRoute(_ slot: MomentSlot) -> Route {
        #if DEBUG
        if Showcase.isOn { return .checkin(slot) }
        #endif
        return .feel
    }

    /// Push onto the selected tab's stack — the pages that can be reached from several tabs.
    func push(_ route: Route) {
        // Leaving Orbi for a page: the conversation is kept, the middle button brings it back.
        orbiShown = false
        switch tab {
        case .home: homePath.append(route)
        case .trends: trendsPath.append(route)
        case .food: foodPath.append(route)
        case .library: libraryPath.append(route)
        case .profile: profilePath.append(route)
        }
    }

    /// "Adjust my protein". A macro page opened from the targets goes back to them: they may hold changes not yet validated.
    func openTarget(_ key: String) {
        let behind: Route? = currentPath.dropLast().last
        let fromTargets: Bool = switch behind {
        case .nutritionTargets, .nutritionTarget: true
        default: false
        }
        guard fromTargets else { push(.nutritionTarget(key)); return }
        switch tab {
        case .home: homePath.removeLast()
        case .trends: trendsPath.removeLast()
        case .food: foodPath.removeLast()
        case .library: libraryPath.removeLast()
        case .profile: profilePath.removeLast()
        }
    }

    /// Set by Home's mic: Messages opens with the composer focused and dictation started; consumed once.
    var pendingDictation = false

    /// The signal tapped on Home: the check-in opens on its card; consumed once.
    var pendingCheckinCard: SignalKind?
    func takeCheckinCard() -> SignalKind? { defer { pendingCheckinCard = nil }; return pendingCheckinCard }

    /// Orbi was tapped: the check-in opens listening; consumed once.
    var pendingCheckinListening = false
    func takeCheckinListening() -> Bool { defer { pendingCheckinListening = false }; return pendingCheckinListening }

    /// Orbi was opened from outside (a widget): the check-in opens on him and his question; consumed once.
    var pendingOrbi = false
    func takeOrbi() -> Bool { defer { pendingOrbi = false }; return pendingOrbi }
    /// Moves when Orbi is called while his page is already open.
    private(set) var orbiCalls = 0
    /// The one conversation, over the app (docs/orbi.md). It stays with the router while the member is elsewhere.
    var orbiShown = false
    @ObservationIgnored var orbiModel: OrbiModel?
    /// The server's name of the page Orbi was called from.
    @ObservationIgnored var orbiFrom = "home"
    /// Bumped at each call; `orbiWantsMic` says whether he listens at once. Consumed once.
    var orbiOpenings = 0
    @ObservationIgnored var orbiWantsMic = false
    /// A message Orbi prepared: Messages opens with it in the composer. Consumed once; never sent by Orbi.
    var pendingMessageDraft: String?
    /// A question written elsewhere, for Orbi to ask once he is open (`askOrbi(question:)`). Consumed once.
    @ObservationIgnored var pendingOrbiQuestion: String?
    /// The key a link must carry to open the microphone (`OrbiWidgetState.talkKey`).
    var talkKey: () -> String = { "" }

    nonisolated static func isTalkLink(_ url: URL) -> Bool { url.host == "orbi" && url.pathComponents.contains("talk") }

    private func callOrbi(listening: Bool) {
        if talkToOrbi(listening: listening) { return }
        tab = .home
        pendingCheckinCard = nil
        pendingOrbi = true
        pendingCheckinListening = listening
        if homePath.first == .feel {
            homePath = [.feel]
            orbiCalls += 1
        } else {
            homePath = [.feel]
        }
    }

    /// The check-in, from one of Home's signals or from Orbi.
    func openCheckin(card: SignalKind? = nil, listening: Bool = false) {
        pendingCheckinCard = card
        pendingCheckinListening = listening
        push(.feel)
    }

    /// Bumped when a check-in has saved after its page closed: Home, already on screen, reads again.
    var homeChanges = 0

    /// The ground Home stands on now, as Home says it: nil while it is still being read. The bar and the status bar follow it.
    var homeGround: LivingPage?
    /// Home wears its evening look.
    var homeIsDark: Bool { homeGround?.dark == true }

    /// The ground of the open check-in, dark or light: taken when it opens and kept until it closes, whatever Home shows by then.
    var checkinIsDark: Bool?

    /// Nil when no check-in is in front.
    private var checkinLook: Bool? {
        guard let top = currentPath.last else { return nil }
        switch top {
        case .feel, .checkin, .checkinYesterday: return checkinIsDark
        default: return nil
        }
    }

    /// What the status bar and the system's own pieces follow: the check-in says light by day too, for a phone in dark mode.
    var pageScheme: ColorScheme? {
        if let dark = checkinLook { return dark ? .dark : .light }
        // The living scenes stay on their own near-white paper, also in dark mode.
        switch currentPath.last {
        case .living, .livingShelf: return .light
        default: break
        }
        return ground.dark ? .dark : nil
    }

    /// Unread messages from the practice, as Home last read them; the profile orb shows them.
    var unreadMessages = 0
    /// The foot of the trial's page on screen, as the page says it: its colour is its day's.
    var trialFoot: UInt32?
    private var deepGround: PageGround? {
        switch currentPath.last {
        case .foodLife(.drinks): .drinks
        case .trialDay, .trialPath: trialFoot.map(PageGround.deep)
        default: nil
        }
    }
    /// What the page on screen stands on, from the place alone: the bar and the status bar never lag behind a tab or a pushed page.
    var ground: PageGround { PageGround.of(tab: tab, atRoot: isAtRoot, darkHome: showsDarkHome, home: homeGround, deep: deepGround) }
    var showsDarkHome: Bool {
        if let dark = checkinLook { return dark }
        return homeIsDark && ((tab == .home && homePath.isEmpty) || currentPath.last.map(Self.wearsHomeLook) == true)
    }

    /// The pages of the check-in: they wear Home's look, and their own bar at the bottom.
    static func isCheckinPage(_ route: Route) -> Bool {
        switch route {
        case .feel, .checkin, .checkinYesterday, .todayFocus: true
        default: false
        }
    }
    /// The check-in's pages, and Orbi's own.
    static func wearsHomeLook(_ route: Route) -> Bool {
        if case .orbiSupplements = route { return true }
        return isCheckinPage(route)
    }
    /// The page is still somewhere on a stack: covered by another one, or behind another tab.
    func holds(_ route: Route) -> Bool { [homePath, trendsPath, foodPath, libraryPath, profilePath].contains { $0.contains(route) } }
    var topRoute: Route? { currentPath.last }
    var currentPath: [Route] {
        switch tab {
        case .home: homePath
        case .trends: trendsPath
        case .food: foodPath
        case .library: libraryPath
        case .profile: profilePath
        }
    }

    /// The morning check-in's end screen: a check-in on top of the selected stack steps aside for `route`, so Back returns
    /// to where the check-in was opened from, not into a finished check-in.
    func replaceCheckin(with route: Route) {
        switch tab {
        case .home: Self.swapCheckin(&homePath, with: route)
        case .trends: Self.swapCheckin(&trendsPath, with: route)
        case .food: Self.swapCheckin(&foodPath, with: route)
        case .library: Self.swapCheckin(&libraryPath, with: route)
        case .profile: Self.swapCheckin(&profilePath, with: route)
        }
    }

    private static func swapCheckin(_ path: inout [Route], with route: Route) {
        while let last = path.last {
            if last != .todayFocus, isCheckinPage(last) { path.removeLast() } else { break }
        }
        path.append(route)
    }

    /// Home's messages card: push Messages on the current stack (back returns to where the member was).
    func openMessages(dictate: Bool = false) {
        pendingDictation = dictate
        push(.messages)
    }

    /// From a message's "Find them in your library" and the Home nudge: the mini track, in the Library tab.
    func openSentTrack() {
        tab = .library
        libraryPath = [.sentTrack]
    }

    /// From a message's track card and the Library's Pathway cards: one personal track, in the Library tab.
    func openPersonalTrack(_ id: String) {
        tab = .library
        libraryPath = [.personalTrack(id)]
    }

    /// `functionalps://…` from a notification or a link: switch tab, then push.
    ///   orbi (Orbi and his question) · orbi/talk?k=<key> (Orbi listening, from the app's own widgets only) · orbi/supplements[/<moment>] ·
    ///   checkin/<morning|midday|evening> · meal/<id>[?rate=1] · food · trends[/signal/<key>|/device/<key>|/patterns|/about/<signal|score>] · scores · action/<habitId> · supplements[/add|/mine] · supplement/<planId> · library[/<slug>] · library/show/<slug> · library/sent · library/track/<uuid> ·
    ///   bank[/<cardId>] · focus/today · focus/kickoff · focus/card/<cardId> · messages · careplan · documents[/report/<id>] · results[/<id>] · devices · settings · home · foundation (the track's day, on Home) ·
    ///   training/<session uuid>[?entry=<calendar entry uuid>] (a prescribed training session, optionally from the workout calendar) · habit/<key> (a track habit's page) · foundation/summary (the approved day-7 summary) · foundation/day (the track's day, as its own page)
    func open(_ url: URL) {
        // A universal link (report resource link, https://members.functionalps.ch/open/library/<slug>) is mapped
        // locally to the existing route: no network, the token in `?t=` is for the web page only.
        if let mapped = Self.universalLinkRoute(url) { open(mapped); return }
        guard url.scheme == "functionalps" else { return }
        if url.host != "orbi" { orbiShown = false }
        let parts = ([url.host].compactMap { $0 } + url.pathComponents.filter { $0 != "/" })
        let rate = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "rate" && $0.value == "1" } ?? false
        switch parts.first {
        case "checkin":
            tab = .home; homePath = []
            if let raw = parts.dropFirst().first, let slot = MomentSlot(rawValue: raw) { homePath.append(Self.checkinRoute(slot)) }
            else if parts.dropFirst().first == "feel" { homePath.append(.feel) }
            // `checkin/gut` still opens the standalone digestion screen (older pushes link to it);
            // in the app, digestion is answered inside the evening moment.
            else if parts.dropFirst().first == "gut" { homePath.append(.gutCheckin) }
        case "orbi":
            switch parts.dropFirst().first {
            case "supplements":
                tab = .home
                homePath = [.orbiSupplements(parts.dropFirst(2).first.flatMap(SupplementMoment.init(rawValue:)))]
            case "talk":
                // Without the key Orbi opens and waits: a link found elsewhere never opens the microphone.
                let key = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "k" }?.value ?? ""
                callOrbi(listening: !key.isEmpty && key == talkKey())
            default: callOrbi(listening: false)
            }
        case "meal":
            tab = .food; foodPath = []
            if let id = parts.dropFirst().first { foodPath.append(.meal(id)); pendingRateMealId = rate ? id : nil }
        case "food":
            tab = .food; foodPath = []
            pendingCapture = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "capture" && $0.value == "1" } ?? false
        case "nutrition":
            // nutrition[/macros|/targets[/<key>]|/micros|/macro/<key>|/group/<key>|/nutrient/<key>|/life[/<page>]|/recipe/<id>|/coach[/<topic>]]
            tab = .food; foodPath = []
            let rest = Array(parts.dropFirst())
            let key = rest.dropFirst().first
            switch rest.first {
            case "macros": foodPath = [.macros]
            case "targets": foodPath = [key.map(Route.nutritionTarget) ?? .nutritionTargets]
            case "micros": foodPath = [.micronutrients]
            case "macro": if let key { foodPath = [.macro(key)] }
            case "group": if let key { foodPath = [.microGroup(key)] }
            case "nutrient": if let key { foodPath = [.microNutrient(key)] }
            case "life": foodPath = [.foodLife(key.flatMap(FoodLifePage.init(rawValue:)) ?? .hub)]
            case "recipe": if let key { foodPath = [.recipe(key)] }
            case "coach": if CoachFeature.isOn { foodPath = [.nutritionCoach(topic: key)] }
            default: break
            }
        case "trends":
            // trends · trends/signal/<sleep|energy|focus|mood|stress|digestion> · trends/device/<apple_health|oura|…> · trends/patterns · trends/about/<signal|score>
            tab = .trends; trendsPath = []
            let rest = Array(parts.dropFirst())
            if rest.first == "signal", rest.count > 1, let signal = TrendSignal(rawValue: rest[1]) {
                trendsPath = [.trendSignal(signal)]
            } else if rest.first == "device", rest.count > 1, !rest[1].isEmpty {
                trendsPath = [.trendDevice(rest[1])]
            } else if rest.first == "patterns" {
                trendsPath = [.trendPatterns]
            } else if rest.first == "about", rest.count > 1, let key = SignalAboutKey(rawValue: rest[1]) {
                trendsPath = [.signalAbout(key.rawValue)]
            }
        case "scores":
            // The scores page is gone (2026-12-23): an old link lands where the scores live now.
            tab = .trends; trendsPath = []
        case "action":
            // action/<habitId> — one action of the plan, on its card (a reminder can open it).
            tab = .home; homePath = []
            if let id = parts.dropFirst().first, !id.isEmpty { homePath.append(.action(id)) }
        case "habit":
            // habit/<action key> — one Foundation Track habit's page.
            tab = .home; homePath = []
            if let key = parts.dropFirst().first, !key.isEmpty { homePath.append(.habit(key)) }
        case "supplements":
            // supplements — a supplement reminder's tap: Home, where today's list is. supplements/add — the scan. supplements/mine — their page.
            switch parts.dropFirst().first {
            case "add": tab = .food; foodPath = [.supplementScan]
            case "mine": tab = .food; foodPath = [.supplements]
            default: tab = .home; homePath = []
            }
        case "supplement":
            // supplement/<planId> — one supplement's page.
            tab = .home; homePath = []
            if let id = parts.dropFirst().first, !id.isEmpty { homePath.append(.supplement(id)) }
        case "bank":
            // bank · bank/<cardId> — the foundation action bank, or one card in it.
            tab = .home; homePath = [.actionBank]
            if let id = parts.dropFirst().first, !id.isEmpty { homePath.append(.bankCard(id)) }
        case "focus":
            // focus/kickoff — the kickoff morning routine · focus/card/<cardId> — one of today's focus habits, with the two focus buttons.
            tab = .home; homePath = []
            let rest = Array(parts.dropFirst())
            if rest.first == "kickoff" { homePath.append(.kickoff) }
            else if rest.first == "today" { homePath.append(.todayFocus) }
            else if rest.first == "card", rest.count > 1, !rest[1].isEmpty { homePath.append(.focusCard(rest[1])) }
        case "library":
            // library · library/<slug> — the Library, or one article in it · library/show/<slug> — one show episode
            // (an experiment reminder lands there) · library/track/<uuid> — one personal mini track (an email link lands there).
            tab = .library; libraryPath = []
            let rest = Array(parts.dropFirst())
            if rest.first == "track" {
                // library/track/<uuid> — a personal mini track. A malformed id lands on the Library, never on a dead page.
                if rest.count > 1, Self.isTrackId(rest[1]) { libraryPath.append(.personalTrack(rest[1].lowercased())) }
            } else if rest.first == "sent" {
                // library/sent — the mini track of what the practice sent (a reply-with-resources push lands here).
                libraryPath.append(.sentTrack)
            } else if rest.first == "workouts" {
                libraryPath.append(.workouts)
            } else if rest.first == "show" {
                // While the show is coming soon (`ShowFeature`), an episode link lands on the Library itself.
                if ShowFeature.episodesReachable(), rest.count > 1, !rest[1].isEmpty { libraryPath.append(.episode(rest[1])) }
            } else if let slug = rest.first, !slug.isEmpty {
                #if DEBUG
                // The showcase's video shot: the player, pushed as a tap on a Watch tile would.
                if Showcase.isOn, slug == "watch" { libraryPath.append(.libraryVideo(ShowcaseLibrary.video)) }
                else if Showcase.isOn, slug == ShowcaseLibrary.trackSlug { libraryPath.append(.track(slug)) }
                else { libraryPath.append(.read(slug)) }
                #else
                libraryPath.append(.read(slug))
                #endif
            }
        case "profile": tab = .profile; profilePath = []
        case "guide": tab = .profile; profilePath = [.guide]
        case "help": tab = .profile; profilePath = [.help]
        case "messages": tab = .profile; profilePath = [.messages]
        case "careplan": tab = .profile; profilePath = [.carePlan]
        case "documents":
            // documents · documents/report/<id> — the Documents page, or one consultation report on it (the "your report is
            // ready" push lands there). A malformed id lands on Documents, never on a dead page.
            tab = .profile; profilePath = [.documents]
            let rest = Array(parts.dropFirst())
            if rest.first == "report", rest.count > 1, Self.isTrackId(rest[1]) { pendingReportId = rest[1].lowercased() }
        case "results":
            // results · results/<releaseId> — the "your results are ready" push lands on the release itself.
            tab = .profile; profilePath = [.labResults]
            if let id = parts.dropFirst().first, !id.isEmpty { profilePath.append(.labResult(id)) }
        case "devices": tab = .profile; profilePath = [.settings, .wearables]
        case "settings": tab = .profile; profilePath = [.settings]
        case "notifications": tab = .profile; profilePath = [.settings, .notifications]
        case "home": tab = .home; homePath = []
        case "actions": tab = .home; homePath = [.todayActions(supplementsFirst: false)]
        case "foundation":
            tab = .home
            switch parts.dropFirst().first {
            case "summary": homePath = [.trackSummary]
            case "day": homePath = [.trialDay(parts.count > 2 ? Int(parts[2]) : nil)]
            case "path": homePath = [.trialPath]
            default: homePath = []
            }
            #if DEBUG
            // The showcase screenshots only: a track action's card and the day's read, pushed over Home as a tap would.
            if Showcase.isOn, parts.count > 2 {
                if parts[1] == "card" { homePath = [.trackCard(parts[2], face: parts.count > 3 ? parts[3] : "standard")] }
                if parts[1] == "read" { homePath = [.read(parts[2])] }
            }
            #endif
        #if DEBUG
        case "movement": tab = .profile; profilePath = [.motionLab]   // the screenshots' way in
        #endif
        case "health": tab = .home; homePath = [.health]
        case "training":
            // training/<session uuid> — one prescribed session. A malformed id lands on Home, never on a dead page.
            tab = .home; homePath = []
            // training/<session uuid>?entry=<calendar entry uuid> — the same, from the member's calendar (a workout reminder lands here).
            if let id = parts.dropFirst().first, Self.isTrackId(id) {
                if let entry = ScheduleLogic.entryId(in: url) { homePath.append(.trainingEntry(sessionId: id.lowercased(), entryId: entry)) }
                else { homePath.append(.training(id.lowercased())) }
            }
        default: break   // e.g. wearables/callback — owned by the OAuth session, not a navigation
        }
    }

    /// A personal track id is a UUID; anything else is not a track link.
    nonisolated static func isTrackId(_ raw: String) -> Bool { UUID(uuidString: raw) != nil }

    /// `https://members.functionalps.ch/open/library/<slug>[?t=…]` → `functionalps://library/<slug>`; nil for anything else
    /// (another host or path, a malformed slug). Associated Domains: `applinks:members.functionalps.ch`.
    nonisolated static func universalLinkRoute(_ url: URL) -> URL? {
        guard url.scheme?.lowercased() == "https", url.host?.lowercased() == "members.functionalps.ch" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 3, parts[0] == "open", parts[1] == "library" else { return nil }
        let slug = parts[2]
        guard !slug.isEmpty, slug.count <= 128, slug.first != "-",
              slug.allSatisfy({ ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9") || $0 == "-" }) else { return nil }
        return URL(string: "functionalps://library/\(slug)")
    }

    /// The meal id a `meal/<id>` route names, nil otherwise.
    nonisolated static func mealId(from url: URL) -> String? {
        let parts = ([url.host].compactMap { $0 } + url.pathComponents.filter { $0 != "/" })
        guard parts.first == "meal" else { return nil }
        return parts.dropFirst().first
    }

    /// Set by a `meal/<id>?rate=1` route; the meal page goes to "How did it go?" and clears it.
    var pendingRateMealId: String?
    /// Set by `documents/report/<id>`; the Documents page opens that consultation report once loaded and clears it.
    var pendingReportId: String?
    /// Set by `food?capture=1` (the onboarding's "Log my first meal"); the Food tab opens the camera and clears it.
    var pendingCapture = false
    /// Orbi or a recipe's cart asked for the grocery list: the Food tab opens on it; consumed once.
    var pendingGroceries = false

    func openGroceries() {
        pendingGroceries = true
        tab = .food
        foodPath = []
    }

    func pop() {
        switch tab {
        case .home: _ = homePath.popLast()
        case .trends: _ = trendsPath.popLast()
        case .food: _ = foodPath.popLast()
        case .library: _ = libraryPath.popLast()
        case .profile: _ = profilePath.popLast()
        }
    }

    /// The reader replaces the floating navbar with its own mark-done bar — on whichever tab it was opened
    /// (an article reached from Home or Profile too, not only from the Library).
    /// Set while the member types in a composer (Messages): the floating bar steps aside for the keyboard.
    var composing = false

    /// The tab's own first page shows.
    var isAtRoot: Bool { currentPath.isEmpty }
    /// Changes with every page that opens or closes.
    var place: [AnyHashable] { [AnyHashable(tab)] + currentPath.map { AnyHashable($0) } }

    var hidesTabBar: Bool {
        if composing { return true }
        let top: Route? = switch tab {
        case .home: homePath.last
        case .trends: trendsPath.last
        case .food: foodPath.last
        case .library: libraryPath.last
        case .profile: profilePath.last
        }
        if case .read = top { return true }
        if case .libraryVideo = top { return true }
        if case .living = top { return true }   // the story's controls own the bottom edge
        if case .motionLab = top { return true }
        if case .motionTest = top { return true }   // the camera screen owns the bottom edge
        if let top, Self.wearsHomeLook(top) { return true }   // Done and Orbi sit at the bottom of the page
        return false
    }
}

/// Five stacks behind the bottom bar; the profile opens from its orb, top right (the system tab bar is hidden on every root).
struct MainTabView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter()
    @State private var scroll = PageScroll()
    @State private var drift = TabDrift()
    @State private var initials = ""

    @ViewBuilder
    private var bar: some View {
        if !router.hidesTabBar {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                BottomBar(selection: $router.tab, badges: [.library: router.libraryBadge], ground: router.ground,
                          onAgain: { if !router.backToRoot() { scroll.toTop() } }) {
                    router.askOrbi { router.openCheckin(listening: true) }
                }
            }
            .ignoresSafeArea(.all, edges: .bottom)
        }
    }

    /// Top right on the four main pages, which all open on a picture or a deep colour; it leaves as soon as the page moves up.
    @ViewBuilder
    private var profileOrb: some View {
        if router.isAtRoot, router.tab != .profile, !scroll.scrolled.contains(router.tab) {
            ProfileOrb(initials: initials, onDeep: true, unread: router.unreadMessages) { router.tab = .profile }
                .padding(.trailing, 14).padding(.top, 2)
                .arrives(.greeting)
                .transition(.opacity)
        }
    }

    // Apart from what is hung on it below: as one chain it is too long for the compiler.
    private var tabs: some View {
        TabView(selection: $router.tab) {
            NavigationStack(path: $router.homePath) {
                HomeView()
                    .faSwipeBack()
                    .toolbar(.hidden, for: .tabBar)
                    .navigationDestination(for: Route.self, destination: destination)
            }
            .tag(AppRouter.Tab.home)

            NavigationStack(path: $router.trendsPath) {
                TrendsView()
                    .faSwipeBack()
                    .toolbar(.hidden, for: .tabBar)
                .navigationDestination(for: Route.self, destination: destination)
            }
            .tag(AppRouter.Tab.trends)

            NavigationStack(path: $router.foodPath) {
                FoodView()
                    .faSwipeBack()
                    .toolbar(.hidden, for: .tabBar)
                    .navigationDestination(for: Route.self, destination: destination)
            }
            .tag(AppRouter.Tab.food)

            NavigationStack(path: $router.libraryPath) {
                LibraryView()
                    .faSwipeBack()
                    .toolbar(.hidden, for: .tabBar)
                    .navigationDestination(for: Route.self, destination: destination)
            }
            .tag(AppRouter.Tab.library)

            NavigationStack(path: $router.profilePath) {
                ProfileView()
                    .faSwipeBack()
                    .toolbar(.hidden, for: .tabBar)
                    .navigationDestination(for: Route.self, destination: destination)
            }
            .tag(AppRouter.Tab.profile)
        }
    }

    private var dressed: some View {
        tabs
        .tint(FAColor.brand)
        .preferredColorScheme(router.pageScheme)
        .overlay { TabCurtain(drift: drift).ignoresSafeArea().allowsHitTesting(false) }
        .overlay(alignment: .bottom) {
            bar
        }
        .overlay(alignment: .topTrailing) { profileOrb }
        .animation(.easeOut(duration: 0.2), value: scroll.scrolled)
        // Over the page, which stays as it is: closing Orbi returns exactly there.
        .fullScreenCover(isPresented: $router.orbiShown) {
            OrbiView().environment(router).environment(dependencies)
        }
    }

    var body: some View {
        dressed
        .background { PageScrollFinger(scroll: scroll).frame(width: 0, height: 0) }
        .onAppear { EdgeSwipe.atRoot = { [weak router] in router?.toTheLeft() } }
        .onChange(of: router.place, initial: true) { _, _ in scroll.turned(to: router.isAtRoot ? router.tab : nil) }
        .task {
            guard let member = try? await dependencies.members.currentMember() else { return }
            initials = CareTeamLogic.initials(member.displayName)
        }
        .environment(router)
        .modifier(MainPagesMotion(router: router, drift: drift))
        // The Library badge: what the practice sent and the member has not opened. One small read on each tab
        // change and whenever the app comes forward; the screens that open an item decrement it at once.
        .task(id: router.tab) {
            router.libraryBadge = await dependencies.messaging.unopenedSentCount()
            await dependencies.trialDays.refresh()   // a check-in or a meal elsewhere is a step of the trial's day
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { router.libraryBadge = await dependencies.messaging.unopenedSentCount() }
                Task { await dependencies.trialDays.refresh() }
                Task { await dependencies.widgets.send() }
                Task { await dependencies.supplements.load() }   // a new day's ticks, and its reminders
            }
        }
        // Notifications: taps and links land here; the badge clears whenever the app comes forward.
        .onAppear {
            let widgets = dependencies.widgets
            router.talkKey = { widgets.state.talkKey }
            // The show is coming soon: drop any experiment reminder an internal tester scheduled on build 55.
            if ShowFeature.comingSoon { Task { await ShowReminders().cancelAll() } }
            AppDelegate.router = router
            AppDelegate.notifications = dependencies.notifications
            AppDelegate.supplements = dependencies.supplements
            if let url = AppDelegate.takePendingRoute() {
                Task { @MainActor in
                    await Task.yield()
                    router.open(url)
                }
            } else if let id = AppDelegate.pendingNotificationId {
                // A cold start from a push without a route: its row says where it belongs.
                AppDelegate.pendingNotificationId = nil
                let notifications = dependencies.notifications
                Task { @MainActor in
                    if let url = await notifications.route(forNotification: id) { router.open(url) }
                }
            }
            dependencies.notifications.clearBadge()
            // The member gate is through (this view only exists at `.ready`): start the Foundation Track's clock
            // (idempotent server-side) and read where the member stands — once per foreground.
            let track = dependencies.track
            Task { await track.foreground() }
            let walks = dependencies.walks
            Task { await walks.refresh() }
            let backend = dependencies.backend
            Task { await CoachFeature.refresh(backend) }
            Task { await widgets.send() }   // what was ticked on a widget without a connection
        }
        // The day as it really goes, on every page and on the widget.
        .modifier(LiveDayHost(router: router))
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            dependencies.notifications.clearBadge()
            Task { await dependencies.notifications.refreshAuthorization() }
            let track = dependencies.track, walks = dependencies.walks
            Task { await track.foreground() }
            Task { await walks.refresh() }
        }
    }

    private func destination(_ route: Route) -> some View {
        screen(route).faSwipeBack()
    }

    @ViewBuilder
    private func screen(_ route: Route) -> some View {
        switch route {
        case .profile: ProfileView()
        case .settings: SettingsView()
        case .meal(let id): MealDetailView(mealId: id)
        case .checkin(let slot): CheckinPageView(slot: slot)
        case .feel: CheckinPageView()
        case .checkinYesterday: CheckinPageView(slot: .evening, yesterday: true)
        case .todayActions(let supplementsFirst): TodayActionsView(supplementsFirst: supplementsFirst)
        case .track(let slug): TrackView(slug: slug)
        case .read(let slug): ReaderView(slug: slug)
        case .libraryDay(let day): LibraryDayView(day: day)
        case .libraryVideo(let video): LibraryVideoView(video: video)
        case .living(let id): LivingView(sceneID: id)
        case .livingShelf: LivingShelfPage()
        case .sentTrack: SentTrackView()
        case .personalTrack(let id): PersonalTrackView(trackId: id)
        case .episode(let slug): ShowEpisodeView(slug: slug)
        case .carePlan: CarePlanEntryView()
        case .clientObjective(let id): ClientObjectiveView(objectiveId: id)
        case .carePlanWhy: ClientWhyView()
        case .carePlanSituation: ClientSituationView()
        case .carePlanJourney: ClientJourneyView()
        case .carePlanFocus(let id): HabitDetailView(habitId: id, kind: .focus)
        case .carePlanAction(let id): HabitDetailView(habitId: id, kind: .action)
        case .action(let habitId): ActionCardView(source: .habit(habitId))
        case .supplement(let id): SupplementPage(supplementId: id)
        case .supplements: SupplementsPage()
        case .orbiSupplements(let moment): OrbiSupplementsView(moment: moment)
        case .supplementScan: SupplementScanView()
        case .actionBank: ActionBankView()
        case .bankCard(let cardId): ActionCardView(source: .bankCard(cardId))
        case .focusCard(let cardId): ActionCardView(source: .focusCard(cardId))
        case .kickoff: KickoffRoutineView()
        case .todayFocus: TodayFocusView()
        case .trackCard(let cardId, let face): ActionCardView(source: .trackCard(cardId, face: face))
        case .habit(let key): HabitPageView(key: key)
        case .trackSummary: TrackSummaryView()
        case .trialDay(let day): TrialDayPage(day: day)
        case .trialPath: TrialPathView()
        case .baseline: BaselineEditView()
        case .feedback: FeedbackView()
        case .guide: GuideView()
        case .guideChapter(let key): GuideChapterView(key: key)
        case .privacy: PrivacyView()
        case .consents: ConsentsView()
        case .viewData: ViewDataView()
        case .legal(let key): LegalDocumentView(key: key)
        case .messages: MessagesView()
        case .messagesAbout(let id, let name): MessagesView(initialContext: .meal(id: id), contextMealName: name)
        case .help: HelpView()
        case .orbiKnows: OrbiKnownPage()
        case .drinkHabits: DrinkHabitsPage()
        case .wearables: WearablesView()
        case .health: HealthView()
        case .macros: MacrosDetailsView()
        case .nutritionTargets: NutritionTargetsView()
        case .nutritionTarget(let key): NutritionTargetsView(focus: key)
        case .micronutrients: MicronutrientsView()
        case .microGroup(let key): MicroGroupView(groupKey: key)
        case .microNutrient(let key): MicroNutrientView(nutrientKey: key)
        case .macro(let key): MacroDetailView(macroKey: key)
        case .nutritionCoach(let topic): NutritionCoachView(topic: topic)
        case .foodLife(let page): FoodLifePageView(page: page)
        case .recipe(let id): RecipePageView(recipeId: id)
        case .notifications: NotificationsSettingsView()
        case .gutCheckin: GutCheckinView()
        case .gutIntelligence: GutIntelligenceView()
        case .labResults: LabResultsView()
        case .documents: DocumentsView()
        case .reportDoc(let id): ReportDocView(reportId: id)
        case .labResult(let id): LabResultView(releaseId: id)
        case .labMarker(let releaseId, let markerId): LabMarkerView(releaseId: releaseId, markerId: markerId)
        case .motionLab: MotionLabView()
        case .motionTest(let kind): MotionTrackingView(exercise: MotionExercise(kind: kind))
        case .trendSignal(let signal): TrendSignalDetailView(signal: signal)
        case .trendDevice(let key): WearableSourceDetailView(deviceKey: key)
        case .trendPatterns: MemberPatternsView()
        case .signalAbout(let key): SignalAboutView(key: key)
        case .workouts: WorkoutsPage()
        case .training(let id): SessionOverviewView(sessionId: id)
        case .trainingEntry(let sessionId, let entryId): SessionOverviewView(sessionId: sessionId, entryId: entryId)
        case .trainingExercise(let sessionId, let blockId): ExerciseDetailView(sessionId: sessionId, blockId: blockId)
        case .exerciseHistory(let id, let name): ExerciseHistoryPage(id: id, name: name)
        }
    }
}
