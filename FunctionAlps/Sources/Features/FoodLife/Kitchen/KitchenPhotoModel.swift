import Foundation
import Observation
import PhotosUI
import SwiftUI
import UIKit

enum KitchenPhotoKind: Hashable, Sendable { case fridge, recipe }

/// One to three photos of a kitchen, or of a recipe: taken, sent once, checked by the member, then saved. The pictures
/// live only on this page.
@MainActor
@Observable
final class KitchenPhotoModel {
    enum Phase: Equatable {
        case ask, reading, fridge, recipe
        /// So many foods are in the kitchen now.
        case stocked(Int)
        case saved(recipeId: String, title: String)
        case problem(Problem)
    }

    enum Problem: Equatable {
        case consent, aiOff, dailyLimit, unreadable, closed
        case failed(String)
    }

    struct Photo: Identifiable, Equatable {
        let id: Int
        let image: UIImage
        let jpeg: Data
    }

    private enum Source { case camera, library }

    let kind: KitchenPhotoKind
    private(set) var phase: Phase = .ask
    private(set) var photos: [Photo] = []
    var rows: [FridgeRow] = []
    var form: RecipeForm?
    /// The line whose amount is being changed.
    var open: Int?
    private(set) var saving = false
    var errorMessage: String?

    var showConsent = false
    var showCamera = false
    var showLibrary = false
    var libraryItems: [PhotosPickerItem] = []
    private(set) var cameraOff = false
    private var asked: Source?
    /// The camera's shot waits for its cover to be gone.
    private var shot: UIImage?
    private var nextPhoto = 0

    private let service: FoodLifeService
    private let auth: AuthService

    init(kind: KitchenPhotoKind, service: FoodLifeService, auth: AuthService) {
        self.kind = kind
        self.service = service
        self.auth = auth
    }

    var room: Int { max(0, KitchenPhotoLogic.maxPhotos - photos.count) }
    /// No camera and no library before the server said it reads photos.
    var canAsk: Bool { service.photosOn == true }
    var tickedCount: Int { KitchenPhotoLogic.drafts(rows).count }

    /// A link can open this page without a button: it says so when no photo can be read.
    func start() async {
        await service.learnPhotos()
        if !canAsk, phase == .ask { phase = .problem(.closed) }
    }

    // MARK: Where the photos go, asked before the first one

    func wantCamera() { want(.camera) }
    func wantLibrary() { want(.library) }

    private func want(_ source: Source) {
        guard service.photoAgreed else {
            asked = source
            agreeProblem = nil
            showConsent = true
            return
        }
        open(source)
    }

    var consent: KitchenPhotoConsent? { service.photoConsent }
    private(set) var agreeing = false
    private(set) var agreeProblem: String?

    /// The camera opens only once the yes is written down.
    func agree() async {
        guard !agreeing else { return }
        agreeing = true
        agreeProblem = nil
        defer { agreeing = false }
        do {
            try await service.choosePhotos(true)
            showConsent = !service.photoAgreed
        } catch {
            Log.error(Kitchen.appError(error), in: Log.data, context: "kitchen.consent")
            agreeProblem = OrbiConsentView.notSaved
        }
    }

    /// The camera and the library can only open once the sheet is gone.
    func consentClosed() {
        defer { asked = nil }
        guard service.photoAgreed, let asked else { return }
        open(asked)
    }

    private func open(_ source: Source) {
        guard source == .camera else { showLibrary = true; return }
        switch CameraAccess.current {
        case .ready: cameraOff = false; showCamera = true
        case .denied: cameraOff = true
        case .unavailable: showLibrary = true
        }
    }

    // MARK: Photos

    func took(_ image: UIImage) { shot = image }

    func cameraClosed() {
        guard let image = shot else { return }
        shot = nil
        keep(image)
    }

    func picked() async {
        let items = libraryItems
        guard !items.isEmpty else { return }
        libraryItems = []
        var missed = false
        for item in items.prefix(room) {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { keep(image) } else { missed = true }
        }
        if missed, photos.isEmpty { phase = .problem(.unreadable) }
    }

    /// Drawn again small: what is sent holds the picture and nothing the camera wrote beside it.
    private func keep(_ image: UIImage) {
        guard room > 0, let small = MealImage.jpeg(image), let shown = UIImage(data: small) else { return }
        nextPhoto += 1
        photos.append(Photo(id: nextPhoto, image: shown, jpeg: small))
        if case .problem = phase { phase = .ask }
    }

    func remove(_ photo: Photo) { photos.removeAll { $0.id == photo.id } }

    func startAgain() {
        phase = .ask
        photos = []
        rows = []
        form = nil
        open = nil
        errorMessage = nil
    }

    // MARK: Reading

    func read() async {
        guard !photos.isEmpty, phase != .reading else { return }
        phase = .reading
        let jpegs = photos.map(\.jpeg)
        do {
            switch kind {
            case .fridge: show(try await service.readFridge(jpegs))
            case .recipe: show(try await service.readRecipe(jpegs))
            }
        } catch KitchenPhotoError.choiceRequired {
            // Withdrawn since, or a new text: the photos stay, the question comes back.
            try? await service.loadPhotoConsent()
            phase = .ask
            showConsent = true
        } catch let error as KitchenPhotoError {
            phase = .problem(Self.problem(error))
        } catch {
            phase = .problem(.failed(await handle(error)))
        }
    }

    private func show(_ read: FridgeRead) {
        rows = KitchenPhotoLogic.rows(read)
        phase = rows.isEmpty ? .problem(.unreadable) : .fridge
        photos = []
    }

    private func show(_ read: RecipeRead) {
        form = RecipeForm(read)
        phase = read.ingredients.isEmpty ? .problem(.unreadable) : .recipe
        photos = []
    }

    // MARK: Saving what was checked

    func stock() async {
        let drafts = KitchenPhotoLogic.drafts(rows)
        guard !drafts.isEmpty, !saving else { return }
        saving = true
        defer { saving = false }
        errorMessage = nil
        do {
            try await service.add(drafts)
            phase = .stocked(drafts.count)
        } catch {
            errorMessage = await handle(error)
        }
    }

    func saveRecipe() async {
        guard let draft = form?.draft, !saving else { return }
        saving = true
        defer { saving = false }
        errorMessage = nil
        do {
            let id = try await service.saveOwnRecipe(draft)
            phase = .saved(recipeId: id, title: draft.title)
        } catch {
            errorMessage = await handle(error)
        }
    }

    private func handle(_ error: any Error) async -> String {
        let app = Kitchen.appError(error)
        Log.error(app, in: Log.data, context: "kitchen.photo")
        if case .unauthorized = app { await auth.handleUnauthorized() }
        return app.userMessage
    }

    private static func problem(_ error: KitchenPhotoError) -> Problem {
        switch error {
        case .consentRequired, .choiceRequired: .consent
        case .aiOff: .aiOff
        case .dailyLimit: .dailyLimit
        case .unreadable: .unreadable
        case .closed: .closed
        }
    }

    #if DEBUG
    /// The screenshot build shows the list to check without a camera.
    func showSample() async {
        guard phase == .ask else { return }
        switch kind {
        case .fridge: if let read = try? await service.backend.readFridge(imagesBase64: [], locale: "en") { show(read) }
        case .recipe: if let read = try? await service.backend.readRecipePhoto(imagesBase64: [], locale: "en") { show(read) }
        }
    }
    #endif
}
