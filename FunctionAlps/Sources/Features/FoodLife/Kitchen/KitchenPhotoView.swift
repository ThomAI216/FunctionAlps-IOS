import PhotosUI
import SwiftUI

/// "Photograph your fridge" and "Photograph a recipe": the pictures, what was read in them, and the member's check.
struct KitchenPhotoView: View {
    let kind: KitchenPhotoKind
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: KitchenPhotoModel?

    var body: some View {
        ZStack {
            if let model { KitchenPhotoPage(model: model) } else { HomeTheme.day.sheetTop.ignoresSafeArea() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard model == nil else { return }
            let fresh = KitchenPhotoModel(kind: kind, service: dependencies.foodLife, auth: dependencies.auth)
            model = fresh
            await fresh.start()
            #if DEBUG
            if Showcase.screen == .nutritionPage { await fresh.showSample() }
            #endif
        }
    }
}

private struct KitchenPhotoPage: View {
    @Bindable var model: KitchenPhotoModel

    var body: some View {
        FuelScene(title: title, look: .green, kitchen: true) {
            hero
        } sheet: {
            sheet
        }
        .modifier(KitchenPhotoPickers(model: model))
    }

    private var fridge: Bool { model.kind == .fridge }

    private var title: String {
        switch model.phase {
        case .ask, .problem:
            return fridge ? String(localized: "kitchen.photo.fridge", defaultValue: "Photograph your fridge") : String(localized: "kitchen.photo.recipe", defaultValue: "Photograph a recipe")
        case .reading:
            return fridge ? String(localized: "kitchen.photo.looking", defaultValue: "Looking at your kitchen") : String(localized: "kitchen.photo.readingRecipe", defaultValue: "Reading the recipe")
        case .fridge: return String(localized: "kitchen.photo.check", defaultValue: "Is this right?")
        case .recipe: return String(localized: "kitchen.photo.checkRecipe", defaultValue: "Check your recipe")
        case .stocked: return String(localized: "kitchen.photo.stocked", defaultValue: "It is in your kitchen")
        case .saved: return String(localized: "kitchen.photo.saved", defaultValue: "It is in your recipes")
        }
    }

    private var line: String? {
        switch model.phase {
        case .ask, .problem:
            return fridge
                ? String(localized: "kitchen.photo.fridge.line", defaultValue: "Open the door, take a step back. The freezer and the cupboard work too.")
                : String(localized: "kitchen.photo.recipe.line", defaultValue: "A page of a book, a screen, a handwritten card.")
        case .reading: return String(localized: "menu.reading.line", defaultValue: "A few seconds.")
        case .fridge: return String(localized: "kitchen.photo.check.line", defaultValue: "Only what you keep goes into your kitchen.")
        case .recipe: return String(localized: "kitchen.photo.checkRecipe.line", defaultValue: "Change what I read wrong. It then joins your own recipes.")
        case .stocked(let count):
            return count == 1 ? String(localized: "food.pantry.one", defaultValue: "1 thing") : String(localized: "food.pantry.many", defaultValue: "\(count) things")
        case .saved(_, let title): return title
        }
    }

    @ViewBuilder
    private var hero: some View {
        if let line {
            Text(line).font(FATypography.sans(17, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
        }
        if model.photos.isEmpty {
            FridgeScene().frame(maxWidth: 300).frame(maxWidth: .infinity).padding(.top, 12)
        } else {
            KitchenPhotoStrip(photos: model.photos, reading: model.phase == .reading) { model.remove($0) }.padding(.top, 14)
        }
    }

    @ViewBuilder
    private var sheet: some View {
        if let message = model.errorMessage {
            PlanNotice(message: message) { model.errorMessage = nil }
        }
        switch model.phase {
        case .ask:
            if model.canAsk { pickers } else { FALoadingState().frame(height: 200) }
        case .reading:
            EmptyView()
        case .problem(let problem):
            KitchenPhotoProblem(problem: problem, kind: model.kind) { Task { await model.read() } }
            if problem == .unreadable { pickers }
        case .fridge:
            FridgeReview(model: model)
        case .recipe:
            RecipeReview(model: model)
        case .stocked:
            KitchenLink(title: String(localized: "pantry.title", defaultValue: "At home"), line: String(localized: "food.pantry.line", defaultValue: "What is in your fridge, freezer and cupboard"), route: .foodLife(.pantry))
            PlanPill(title: String(localized: "kitchen.photo.another", defaultValue: "Another photo"), filled: false) { model.startAgain() }
        case .saved(let id, let title):
            KitchenLink(title: title, line: String(localized: "kitchen.photo.openRecipe", defaultValue: "Open your recipe"), route: .recipe(id))
            PlanPill(title: String(localized: "kitchen.photo.another", defaultValue: "Another photo"), filled: false) { model.startAgain() }
        }
    }

    // MARK: Taking them

    private var pickers: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !model.photos.isEmpty {
                FuelButton(title: fridge ? String(localized: "kitchen.photo.read", defaultValue: "See what is there") : String(localized: "kitchen.photo.readRecipe", defaultValue: "Read the recipe")) {
                    Task { await model.read() }
                }
            }
            if model.room > 0 {
                if model.photos.isEmpty {
                    FuelButton(title: String(localized: "food.photo.camera", defaultValue: "Take a photo")) { model.wantCamera() }
                } else {
                    PlanPill(title: String(localized: "kitchen.photo.more", defaultValue: "Add another photo"), filled: false) { model.wantCamera() }
                }
                PlanPill(title: String(localized: "food.photo.library", defaultValue: "Choose from library"), filled: false) { model.wantLibrary() }
            }
            if model.cameraOff { FoodCameraOffPane() }
            Text(String(localized: "kitchen.photo.upTo", defaultValue: "Up to three photos. We never keep them."))
                .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
        }
    }
}

/// The pictures taken so far; a light passes over them while they are read.
private struct KitchenPhotoStrip: View {
    let photos: [KitchenPhotoModel.Photo]
    let reading: Bool
    let onRemove: (KitchenPhotoModel.Photo) -> Void
    @State private var low = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 22, style: .continuous) }

    var body: some View {
        HStack(spacing: 10) {
            ForEach(photos) { photo in
                Color.clear
                    .frame(maxWidth: .infinity).frame(height: 200)
                    .overlay { Image(uiImage: photo.image).resizable().scaledToFill() }
                    .overlay { if reading { sweep } }
                    .clipShape(shape)
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel(String(localized: "kitchen.photo.one", defaultValue: "Your photo"))
                    .accessibilityAddTraits(.isImage)
                    .overlay(alignment: .topTrailing) { if !reading { remove(photo) } }
            }
        }
    }

    private func remove(_ photo: KitchenPhotoModel.Photo) -> some View {
        Button { onRemove(photo) } label: {
            Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.white)
                .frame(width: 32, height: 32)
                .background(Color(hex: 0x14120E, opacity: 0.6), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "kitchen.photo.remove", defaultValue: "Remove this photo"))
    }

    private var sweep: some View {
        let glow = Color(hex: 0xFFF2CC)
        return LinearGradient(colors: [glow.opacity(0), glow.opacity(0.55), glow.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: 60)
            .frame(maxHeight: .infinity, alignment: .top)
            .offset(y: low ? 160 : -20)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { low = true }
            }
    }
}

/// The sheet about where the photos go, the camera, the library, and what comes back from them.
private struct KitchenPhotoPickers: ViewModifier {
    @Bindable var model: KitchenPhotoModel

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $model.showConsent, onDismiss: { model.consentClosed() }) {
                KitchenPhotoConsent(agree: { model.agree() }, later: { model.showConsent = false })
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .fullScreenCover(isPresented: $model.showCamera, onDismiss: { model.cameraClosed() }) {
                CameraPicker(onImage: { model.took($0) }, onCancel: {}).ignoresSafeArea()
            }
            .photosPicker(isPresented: $model.showLibrary, selection: $model.libraryItems, maxSelectionCount: max(1, model.room), matching: .images)
            .onChange(of: model.libraryItems) { _, items in
                guard !items.isEmpty else { return }
                Task { await model.picked() }
            }
    }
}

/// Asked once, before the first photo leaves the phone: what is sent, to whom, what happens to it.
struct KitchenPhotoConsent: View {
    let agree: () -> Void
    let later: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                Text(String(localized: "kitchen.consent.title", defaultValue: "Where your photo goes"))
                    .font(FATypography.display(32, relativeTo: .largeTitle)).foregroundStyle(HomeTheme.day.ink)
                    .accessibilityAddTraits(.isHeader)
                part(String(localized: "kitchen.consent.what", defaultValue: "What is sent"),
                     String(localized: "kitchen.consent.what.line", defaultValue: "Only the picture and your language. Not your name, not your account, nothing about your health. Everything in the picture is sent, so leave out letters, medicine and people."))
                part(String(localized: "kitchen.consent.who", defaultValue: "Who reads it"),
                     String(localized: "kitchen.consent.who.line", defaultValue: "OpenAI, a company in the United States. Its AI writes down what it sees, for us."))
                part(String(localized: "kitchen.consent.keep", defaultValue: "What is kept"),
                     String(localized: "kitchen.consent.keep.line", defaultValue: "We never store the picture. OpenAI may keep it for up to 30 days to prevent misuse, then deletes it. We keep only the list you save."))
                VStack(spacing: 12) {
                    FuelButton(title: String(localized: "kitchen.consent.agree", defaultValue: "I agree"), action: agree)
                    PlanPill(title: String(localized: "track.notNow", defaultValue: "Not now"), filled: false, action: later)
                }
                KitchenNote(String(localized: "kitchen.consent.other", defaultValue: "Without a photo, you can type or say what you have."))
            }
            .padding(24)
            .padding(.top, 16)
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
    }

    private func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
            KitchenNote(text)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Why there is no answer, and the one thing to do about it.
private struct KitchenPhotoProblem: View {
    let problem: KitchenPhotoModel.Problem
    let kind: KitchenPhotoKind
    let retry: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            KitchenNote(message)
            switch problem {
            case .consent: PlanPill(title: String(localized: "consents.heading", defaultValue: "Your consents")) { router.push(.consents) }
            case .aiOff: PlanPill(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner")) { router.push(.messages) }
            case .failed: PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), action: retry)
            case .dailyLimit, .unreadable, .closed: EmptyView()
            }
        }
    }

    private var message: String {
        switch problem {
        case .consent: return String(localized: "kitchen.photo.consent", defaultValue: "To read a photo for you, I need your agreement to the processing of your health data. You can give it in your consents.")
        case .aiOff: return String(localized: "kitchen.photo.aiOff", defaultValue: "AI is turned off for your account, so I can't read photos. Your practitioner can help you turn it back on.")
        case .dailyLimit: return String(localized: "kitchen.photo.limit", defaultValue: "That is all the photos I can read today. Come back tomorrow, or type what you have.")
        case .closed: return String(localized: "kitchen.photo.closed", defaultValue: "I can't read photos right now. You can still type or say what you have.")
        case .unreadable:
            return kind == .fridge
                ? String(localized: "kitchen.photo.unreadable", defaultValue: "I can't see any food in that one. Try again with the door wide open and some light.")
                : String(localized: "kitchen.photo.unreadableRecipe", defaultValue: "I can't read a recipe in that one. Hold the phone flat over the page, with some light.")
        case .failed(let text): return text
        }
    }
}
