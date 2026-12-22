import Foundation
import Observation

/// What is at home. The list itself lives in `FoodLifeService`, shared with the recipes and the groceries; this keeps
/// the page's own state: the line being typed or said, and what went wrong.
@MainActor
@Observable
final class PantryViewModel {
    private(set) var failed: AppError?
    private(set) var loaded = false
    var errorMessage: String?
    /// The line under the title: typed, or written down from the voice.
    var line = ""
    /// Where the new foods go; nil lets the kitchen choose.
    var place: PantryItem.Place?
    private(set) var adding = false
    private(set) var saving = false
    private var spoke = false

    let dictation: SpeechDictation
    private let service: FoodLifeService
    private let auth: AuthService

    init(service: FoodLifeService, meals: MealService, auth: AuthService) {
        self.service = service
        self.auth = auth
        dictation = SpeechDictation(purpose: .answer) { audio, mime in try await meals.transcribe(audio: audio, mimeType: mime) }
        dictation.onFinal = { [weak self] words in
            guard let self else { return }
            let current = self.line.trimmingCharacters(in: .whitespacesAndNewlines)
            self.line = current.isEmpty ? words : current + ", " + words
            self.spoke = true
        }
    }

    var pantry: Pantry? { service.pantry }

    /// What the line would add, shown before anything is saved.
    var drafts: [PantryDraft] { PantryParser.drafts(from: line, place: place, source: spoke ? "voice" : "hand") }

    func load() async {
        failed = nil
        do {
            try await service.loadPantry()
        } catch {
            let app = await handle(error)
            if service.pantry == nil { failed = app } else { errorMessage = app?.userMessage }
        }
        loaded = true
    }

    func add() async {
        let drafts = drafts
        guard !drafts.isEmpty, !adding else { return }
        adding = true
        defer { adding = false }
        errorMessage = nil
        do {
            try await service.add(drafts)
            line = ""
            spoke = false
        } catch {
            errorMessage = await handle(error)?.userMessage
        }
    }

    /// True when it was saved.
    func update(_ item: PantryItem, grams: Double? = nil, portions: Double? = nil, place: PantryItem.Place? = nil, finished: Bool = false) async -> Bool {
        guard !saving else { return false }
        saving = true
        defer { saving = false }
        errorMessage = nil
        do {
            try await service.update(item.id, grams: grams, portions: portions, place: place, finished: finished)
            return true
        } catch {
            errorMessage = await handle(error)?.userMessage
            return false
        }
    }

    private func handle(_ error: any Error) async -> AppError? {
        let app = Kitchen.appError(error)
        Log.error(app, in: Log.data, context: "pantry")
        if case .unauthorized = app { await auth.handleUnauthorized() }
        return app
    }
}
