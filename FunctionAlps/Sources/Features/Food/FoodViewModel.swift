import Foundation
import Observation

/// One capture, presented full-screen until the meal is read (or handed to the server).
struct CaptureRequest: Identifiable, Sendable {
    let id = UUID()
    let input: MealCaptureInput
    /// "Separate meals · one per photo": the photos still to log after this one, in order.
    var queue: [Data] = []
    /// The original batch size, so the meal page can say "Next meal · 2 of 3".
    var total: Int = 1

    /// Where the NEXT meal sits in the batch (1-based) — nil when nothing is queued.
    var nextPosition: Int? { queue.isEmpty ? nil : total - queue.count + 1 }

    /// The request for the next queued photo, or nil when the batch is done.
    func advanced() -> CaptureRequest? {
        guard let first = queue.first else { return nil }
        var next = CaptureRequest(input: MealCaptureInput(photos: [first], source: .photo))
        next.queue = Array(queue.dropFirst())
        next.total = total
        return next
    }
}

@MainActor
@Observable
final class FoodViewModel {
    struct Content: Sendable, Equatable {
        let member: Member
        let meals: [MealLog]
    }

    /// The re-log toast: the row is already inserted; Undo deletes it again, Adjust opens it.
    struct RelogToast: Equatable {
        let mealId: String
        let name: String
        let kcal: Double?
    }

    var state: Loadable<Content> = .loading
    private(set) var isRefreshing = false
    private(set) var favorites: [FavoriteMeal] = []
    private(set) var reactions: [String: MealReaction] = [:]
    /// A meal was inserted by re-log — the notification engine schedules its 2.5 h follow-up.
    @ObservationIgnored var onMealLogged: (@MainActor (String) -> Void)?
    var relogToast: RelogToast?
    /// Bumped after every successful load of the meals: the plan view re-reads its "logged" marks when it moves.
    private(set) var mealsVersion = 0
    var errorMessage: String?
    /// "Say or type your meal, watch the ingredients appear" — shared with the capture screen's needs-input card.
    let describe: MealDictationModel

    private let members: MemberService
    private let meals: MealService
    private let auth: AuthService
    private let calendar: Calendar
    private var toastTask: Task<Void, Never>?
    /// Reads can overlap (a write tells the page, and the page asks by itself too): an older answer never covers a newer one.
    @ObservationIgnored private var started = 0
    @ObservationIgnored private var shown = 0

    init(members: MemberService, meals: MealService, auth: AuthService, calendar: Calendar = .current) {
        self.members = members
        self.meals = meals
        self.auth = auth
        self.calendar = calendar
        describe = MealDictationModel(meals: meals) { MealService.mealType(at: Date(), calendar: calendar) }
    }

    func load(refresh: Bool = false) async {
        if refresh { isRefreshing = true } else if state.value == nil { state = .loading }
        defer { isRefreshing = false }
        started += 1
        let mine = started
        do {
            let member = try await members.currentMember()
            async let recent = meals.recentMeals(patientId: member.patientId)
            async let favs = meals.favorites(patientId: member.patientId)
            async let felt = meals.reactions(patientId: member.patientId)
            let read = Content(member: member, meals: try await recent)
            guard mine > shown else { return }
            shown = mine
            state = .loaded(read)
            let usual = await favs, answers = await felt
            guard mine == shown else { return }
            favorites = usual
            reactions = answers
            mealsVersion += 1
        } catch MemberService.MemberError.notRegistered {
            state = .empty
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "food.load")
            if case .unauthorized = error { await auth.handleUnauthorized(); return }
            if state.value == nil { state = .failed(error) }
        } catch {
            Log.data.error("food.load: \(String(describing: error), privacy: .public)")
            if state.value == nil { state = .failed(.unknown(detail: String(describing: error))) }
        }
    }

    // MARK: Capture entry points

    /// Hands the typed / spoken meal to the capture flow and clears the card.
    func takeTextCapture() -> MealCaptureInput? { describe.takeCapture() }

    func captureFinished() {
        Task { await load(refresh: true) }
    }

    // MARK: Favorites + re-log

    func isFavorite(_ meal: MealLog) -> Bool { favorites.contains { $0.sourceMealLogId == meal.id } }

    func toggleFavorite(_ meal: MealLog) {
        guard let member = state.value?.member else { return }
        Task {
            do {
                if let existing = favorites.first(where: { $0.sourceMealLogId == meal.id }) {
                    try await meals.removeFavorite(id: existing.id)
                    favorites.removeAll { $0.id == existing.id }
                } else {
                    let fav = try await meals.addFavorite(meal, patientId: member.patientId)
                    favorites.insert(fav, at: 0)
                }
            } catch let error as AppError {
                errorMessage = error.userMessage
            } catch {
                errorMessage = String(describing: error)
            }
        }
    }

    /// Log again: the row is inserted immediately; the toast offers Undo (deletes it) and Adjust.
    func relog(_ source: RelogSource, favoriteId: String? = nil) {
        guard let member = state.value?.member else { return }
        Task {
            do {
                let id = try await meals.relog(source, patientId: member.patientId, favoriteId: favoriteId)
                showToast(RelogToast(mealId: id, name: source.name, kcal: source.kcal))
                onMealLogged?(id)
                await load(refresh: true)
            } catch let error as AppError {
                errorMessage = error.userMessage
            } catch {
                errorMessage = String(describing: error)
            }
        }
    }

    /// "I ate this" on a planned meal: the server already wrote the log; this shows the same toast (Undo deletes it, Adjust opens it).
    func planMealLogged(mealId: String, name: String, kcal: Double?) {
        showToast(RelogToast(mealId: mealId, name: name, kcal: kcal))
        onMealLogged?(mealId)
        Task { await load(refresh: true) }
    }

    func undoRelog() {
        guard let toast = relogToast else { return }
        toastTask?.cancel()
        relogToast = nil
        Task {
            await meals.deleteRelogged(id: toast.mealId)
            await load(refresh: true)
        }
    }

    /// Returns the meal to open on "Adjust" and dismisses the toast.
    func adjustRelog() -> String? {
        guard let toast = relogToast else { return nil }
        toastTask?.cancel()
        relogToast = nil
        return toast.mealId
    }

    private func showToast(_ toast: RelogToast) {
        toastTask?.cancel()
        relogToast = toast
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.relogToast = nil
        }
    }

    // MARK: Derived

    func todayMeals(_ content: Content) -> [MealLog] {
        content.meals.filter { calendar.isDateInToday($0.loggedAt) }
    }

    /// Today's meals the server is still reading.
    var workingToday: [String] {
        guard let content = state.value else { return [] }
        return todayMeals(content).filter(\.status.isWorking).map(\.id)
    }

    /// A meal handed to the server's worker is watched by nobody: the page looks again until it has its numbers, three minutes at most.
    func followWorking(pause: Duration = .seconds(15)) async {
        for _ in 0..<12 where !workingToday.isEmpty {
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            // Apart from the page's task: the answer itself ends that one, and must still be read to its last line.
            await Task { await load(refresh: true) }.value
        }
    }

    /// Newest first — the Food tab's single list (no day labels, the Expo card carries the date).
    func recentMeals(_ content: Content) -> [MealLog] {
        content.meals.sorted { $0.loggedAt > $1.loggedAt }
    }

    /// 14-day micronutrient coverage per day (oldest first), nil where no meal carries micros.
    func microTrend(_ content: Content) -> [Int?] {
        let sex = content.member.profile?.sex
        return (0..<14).reversed().map { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: Date()) else { return nil }
            let dayMeals = content.meals.filter { calendar.isDate($0.loggedAt, inSameDayAs: day) }
            return MicroCoverage.overall(meals: dayMeals, sex: sex)
        }
    }
}
