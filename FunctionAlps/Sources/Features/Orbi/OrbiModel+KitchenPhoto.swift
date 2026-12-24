import Foundation

// Photos of a kitchen or of a written recipe: Orbi hands them to the kitchen's own service (`kitchen-photo`) and has no reader of his own. That service has its own
// consent (`kitchen_photo_ai`: the picture goes to another recipient, so Orbi's consent never stands in for it) and its own daily count. Whenever it is closed,
// Orbi asks the member to say what they have: "I have eggs, spinach and rice" finds the same recipes.
extension OrbiModel {
    enum KitchenRead: Sendable, Equatable {
        case foods([OrbiFood])
        case recipe(RecipeRead)
        /// Their yes to photos of the kitchen is missing. Nothing was sent.
        case needsYes
        /// The server reads no such photos at the moment.
        case closed
        case failed(String)
    }

    func kitchenPhoto(_ jpeg: Data, recipe: Bool = false) async -> KitchenRead {
        let life = dependencies.foodLife
        await life.learnPhotos()
        guard life.photosOn == true else { return .closed }
        guard life.photoAgreed else { return .needsYes }
        do {
            if recipe { return .recipe(try await life.readRecipe([jpeg])) }
            return .foods(try await life.readFridge([jpeg]).items.map { find in
                let count = find.grams == nil ? find.count.map { KitchenPhotoWords.count($0, find.unit ?? .piece) } : nil
                return OrbiFood(name: find.name, qty: count, grams: find.grams, place: find.place.rawValue, foodItemId: find.foodItemId, sure: find.sure)
            })
        } catch KitchenPhotoError.choiceRequired {
            try? await life.loadPhotoConsent()
            return .needsYes
        } catch KitchenPhotoError.closed {
            return .closed
        } catch let error as KitchenPhotoError {
            return .failed(error == .unreadable ? Self.words(.unreadable) : error == .dailyLimit ? Self.photoLimit : error == .aiOff ? Self.words(.aiOff) : Self.words(.consentRequired))
        } catch {
            return .failed(await words(error))
        }
    }

    static let choosing = "kitchenChoice"
    /// The words of the choice, while a photo waits for it (OrbiView shows them over his page).
    var kitchenConsent: KitchenPhotoConsent? { kitchenChoice == nil ? nil : dependencies.foodLife.photoConsent }

    /// The member's yes to photos of the kitchen: written down by the server, then the same photo goes on.
    func agreeToKitchenPhotos() async {
        guard let ref = kitchenChoice, !busy.contains(Self.choosing) else { return }
        busy.insert(Self.choosing)
        offerErrors[Self.choosing] = nil
        defer { busy.remove(Self.choosing) }
        do {
            let life = dependencies.foodLife
            try await life.choosePhotos(true, channel: "orbi")
            guard life.photoAgreed else { offerErrors[Self.choosing] = OrbiConsentView.notSaved; return }
            kitchenChoice = nil
            confirmPhoto(ref, as: memory[ref]?.photoIsRecipe == true ? .recipe : .fridge)
        } catch {
            offerErrors[Self.choosing] = await words(error)
        }
    }

    /// "Not now", or closed: nothing was sent, nothing is written down, and he asks for the words instead. The question comes back with the next photo.
    func leaveKitchenChoice() {
        guard let ref = kitchenChoice else { return }
        kitchenChoice = nil
        offerErrors[Self.choosing] = nil
        offerErrors[ref] = memory[ref]?.photoIsRecipe == true ? Self.recipeTell : Self.kitchenTell
    }

    /// A written recipe, read here: what it says, to keep or not.
    func readWritten(_ jpeg: Data, ref: String) async {
        memory[ref]?.photoIsRecipe = true
        conversation.set(ref, state: .working)
        let read = await kitchenPhoto(jpeg, recipe: true)
        ready(ref)
        switch read {
        case .recipe(let recipe):
            memory[ref]?.photo = nil
            conversation.set(ref, state: .asks, result: .written(recipe))
        case .needsYes: kitchenChoice = ref
        case .closed, .foods: offerErrors[ref] = Self.recipeTell
        case .failed(let message): offerErrors[ref] = message
        }
    }

    /// Their yes: one of their own recipes, with the way back.
    func keepWritten(_ ref: String, _ read: RecipeRead) {
        chain {
            guard self.conversation.card(ref)?.state == .asks else { return }
            self.conversation.set(ref, state: .working)
            do {
                let draft = OwnRecipeDraft(title: String(read.title.prefix(120)), portions: min(24, max(1, read.portions ?? 1)), minutes: read.minutes, ingredients: read.ingredients, steps: read.steps)
                let id = try await self.dependencies.foodLife.saveOwnRecipe(draft)
                self.memory[ref, default: OrbiMemory()].shop.append(.ownRecipe(id))
                self.finish(ref)
            } catch {
                self.conversation.set(ref, state: .asks)
                self.offerErrors[ref] = await self.words(error)
            }
        }
    }

    func removeWritten(_ ref: String) async -> Bool { await takeOffGroceries(ref) }

    /// A recipe on this week's groceries, for the household, less what is at home.
    func putOnList(_ recipe: OrbiRecipe, key: String) async throws {
        try await putDish(recipe.id, more: max(1, Int((dependencies.foodLife.life.household?.portions ?? 1).rounded(.up))), key: key)
    }

    static var recipeTell: String {
        String(localized: "orbi.recipe.tell", defaultValue: "I can't read this recipe for now. Tell me its name, and I'll look for it.")
    }
    static var kitchenTell: String {
        String(localized: "orbi.fridge.tell", defaultValue: "I can't read this photo for now. Tell me what you have, and I'll go from there.")
    }
    static var photoLimit: String { String(localized: "orbi.photo.limit", defaultValue: "That is all the photos I can read today. Tell me instead?") }
}
