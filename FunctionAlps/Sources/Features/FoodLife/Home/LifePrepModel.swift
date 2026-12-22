import Foundation
import Observation

/// The cooking hour. What was ticked and what was already put away is kept on the phone for that day, so the page can be
/// left with wet hands and nothing is counted twice.
@MainActor
@Observable
final class LifePrepModel {
    private(set) var state: Loadable<PrepPlan> = .loading
    private(set) var ticked: Set<String> = []
    private(set) var stored: Set<String> = []
    /// Where the member puts a dish, when not where the page proposed.
    private(set) var moved: [String: PantryItem.Place] = [:]
    private(set) var amounts: [String: Double] = [:]
    private(set) var saving = false
    var errorMessage: String?

    private let service: FoodLifeService
    private let auth: AuthService
    private let defaults: UserDefaults

    init(service: FoodLifeService, auth: AuthService, defaults: UserDefaults = .standard) {
        self.service = service
        self.auth = auth
        self.defaults = defaults
    }

    var plan: PrepPlan? { state.value }
    var steps: [PrepLogic.Step] { PrepLogic.steps(plan?.dishes ?? []) }
    var shares: [PrepLogic.Share] { PrepLogic.shares(plan?.dishes ?? [], from: plan?.day, moved: moved) }
    var done: Bool { !shares.isEmpty && shares.allSatisfy { stored.contains($0.id) } }

    func portions(_ share: PrepLogic.Share) -> Double { amounts[share.id] ?? share.portions }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let plan = try await service.prep()
            state = plan.dishes.isEmpty ? .empty : .loaded(plan)
            restore()
        } catch {
            guard !Task.isCancelled else { return }
            let app = Kitchen.appError(error)
            Log.error(app, in: Log.data, context: "prep")
            if case .unauthorized = app { await auth.handleUnauthorized() }
            if state.value == nil { state = .failed(app) } else { errorMessage = app.userMessage }
        }
    }

    func tick(_ step: PrepLogic.Step) {
        if ticked.contains(step.id) { ticked.remove(step.id) } else { ticked.insert(step.id) }
        keep()
    }

    func setPortions(_ value: Double, _ share: PrepLogic.Share) { amounts[share.id] = max(0, value) }

    func move(_ share: PrepLogic.Share) {
        // A dish already put away in part stays where it was sent.
        guard !stored.contains(where: { $0.hasPrefix(share.dish.recipeId) }) else { return }
        moved[share.dish.recipeId] = share.place == .fridge ? .freezer : .fridge
        amounts = amounts.filter { !$0.key.hasPrefix(share.dish.recipeId) }
    }

    /// Every dish goes to its place, one after the other; a second try only sends what did not arrive.
    func putAway() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        errorMessage = nil
        for share in shares where !stored.contains(share.id) {
            let portions = portions(share)
            do {
                if portions > 0 { try await service.cooked(recipeId: share.dish.recipeId, portions: portions, kept: portions, place: share.place) }
                stored.insert(share.id)
                keep()
            } catch {
                errorMessage = Kitchen.message(error)
                return
            }
        }
    }

    // MARK: Kept on the phone

    private static let key = "food.prep.progress"

    private func keep() {
        guard let day = plan?.day else { return }
        defaults.set(["day": [day], "ticked": ticked.sorted(), "stored": stored.sorted()], forKey: Self.key)
    }

    private func restore() {
        guard let day = plan?.day, let saved = defaults.dictionary(forKey: Self.key) as? [String: [String]], saved["day"] == [day] else { return }
        ticked = Set(saved["ticked"] ?? [])
        stored = Set(saved["stored"] ?? [])
    }
}
