import Foundation
import Observation

/// One life page's draft. The page edits a copy; saving sends the page's own parts on top of what is stored, and a failed
/// save keeps the draft. `previews` asks the server for the coming week after each change (nothing is worked out here).
@MainActor
@Observable
final class LifeEditModel {
    enum Phase: Equatable { case loading, ready, failed(String) }

    private(set) var phase: Phase = .loading
    private(set) var draft = FoodLife.standard
    private(set) var saving = false
    private(set) var saveError: String?
    /// Counts the saves, for the haptic and the "Saved" words.
    private(set) var saves = 0
    private(set) var justSaved = false

    private(set) var preview: FoodDays?
    private(set) var previewing = false
    private(set) var previewFailed = false

    private var base = FoodLife.standard
    private var stored = false
    private var fromAnswers: [String] = []

    @ObservationIgnored private let parts: Set<LifePart>
    @ObservationIgnored private let previews: Bool
    /// The rhythm: its week starts from the numbers of My targets, and saving it settles them.
    @ObservationIgnored private let settlesCounts: Bool
    /// The meals and snacks a day set in My targets, when the page opened with a week that did not have them yet.
    private(set) var fromTargets: MealCounts?
    @ObservationIgnored private var service: FoodLifeService?
    @ObservationIgnored private var auth: AuthService?
    @ObservationIgnored private var previewTask: Task<Void, Never>?

    init(parts: Set<LifePart>, previews: Bool = false, settlesCounts: Bool = false) {
        self.parts = parts
        self.previews = previews
        self.settlesCounts = settlesCounts
    }

    var dirty: Bool { base.taking(parts, from: draft) != base }
    /// A usual day nobody confirmed yet can be saved as it is.
    var canSave: Bool { phase == .ready && !saving && (dirty || !stored) }
    /// Saved by the member at least once, on this page or another.
    var isStored: Bool { stored }

    /// Where the values on the page come from, while the member has not saved their own.
    func source(_ part: String) -> String? {
        if fromAnswers.contains(part) { return String(localized: "lifeWords.fromAnswers", defaultValue: "From your answers. Change what is off.") }
        if stored { return nil }
        return String(localized: "lifeWords.usualDay", defaultValue: "A usual day. Change what is off.")
    }

    func load(_ dependencies: AppDependencies, refresh: Bool = false) async {
        let service = dependencies.foodLife
        self.service = service
        auth = dependencies.auth
        if phase != .ready { phase = .loading }
        do {
            let read = try await service.loadLife(refresh: refresh)
            let wanted = settlesCounts ? await service.targetCounts(for: read.life) : nil
            let first = phase != .ready
            let keep = !first && dirty
            base = read.life
            stored = read.saved
            fromAnswers = read.fromAnswers
            draft = keep ? read.life.taking(parts, from: draft) : (wanted?.applied(to: read.life) ?? read.life)
            if !keep { fromTargets = draft == read.life ? nil : wanted }
            phase = .ready
            if preview == nil || !keep { askPreview(after: .zero) }
        } catch {
            guard !Task.isCancelled else { return }
            let message = await words(for: error)
            if phase != .ready { phase = .failed(message) }
        }
    }

    /// One change by the member.
    func edit(_ change: (inout FoodLife) -> Void) {
        let before = draft
        change(&draft)
        guard draft != before else { return }
        if settlesCounts { draft = MovementBreaks.following(from: before, to: draft) }
        justSaved = false
        saveError = nil
        askPreview(after: .milliseconds(350))
    }

    @discardableResult
    func save() async -> Bool {
        guard let service, !saving else { return false }
        saving = true
        saveError = nil
        defer { saving = false }
        let sent = draft
        do {
            try await service.save(service.life.taking(parts, from: sent), settlesCounts: settlesCounts)
        } catch {
            saveError = await words(for: error)
            return false
        }
        // What was changed while the save was on its way stays on the page.
        let answer = service.life
        draft = draft == sent ? answer : answer.taking(parts, from: draft)
        base = answer
        stored = true
        fromTargets = nil
        fromAnswers = service.read?.fromAnswers ?? []
        justSaved = !dirty
        saves += 1
        return true
    }

    // MARK: The coming week, by the server

    func day(weekday: Int) -> FoodDay? { preview?.days.first { $0.weekday == weekday } }

    func askPreview(after delay: Duration) {
        guard previews, let service else { return }
        previewTask?.cancel()
        previewing = true
        let life = draft
        previewTask = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            let answer = try? await service.preview(life, count: 7)
            guard !Task.isCancelled, let self else { return }
            if let answer { self.preview = answer }
            self.previewFailed = answer == nil
            self.previewing = false
        }
    }

    private func words(for error: any Error) async -> String {
        guard let app = error as? AppError else { return AppError.unknown(detail: "").userMessage }
        if case .unauthorized = app { await auth?.handleUnauthorized() }
        return app.userMessage
    }
}
