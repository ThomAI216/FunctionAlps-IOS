import SwiftUI

/// Orbi everywhere (docs/orbi.md): the member talks, writes or shows; each thing becomes a card on the ground of its kind, on Home's living
/// ground of the hour. This is the door: the choice about Claude, the microphone's life, and which of his three pages shows.
struct OrbiView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: OrbiModel?
    @State private var speech: LiveSpeech?
    @State private var text = ""
    /// The last 24 hours are open.
    @State private var history = false
    /// Home's own ground of the hour he was opened at (owner, 2026-12-24: "the colour of the homepage"): it does not change under a conversation.
    @State private var paint = CheckinPaint.now()
    /// Before the microphone: the choice about Claude is read, and asked once.
    @State private var gate: Gate = .checking
    @State private var saving = false
    @State private var saveProblem: String?

    /// `unreachable`: they have not said yes and the words could not be read.
    private enum Gate: Equatable { case checking, asking(OrbiConsent), unreachable, open }

    var body: some View {
        stage
            .preferredColorScheme(asking || !paint.dark ? .light : .dark)
            .onAppear { open() }
            .onChange(of: router.orbiOpenings) { listenIfAsked() }
            .onChange(of: model?.choiceAsked) { old, new in choiceAsked(old, new) }
            .onChange(of: scenePhase) { _, phase in left(for: phase) }
            .onDisappear { gone() }
            .sheet(item: Binding(get: { model?.kitchenConsent.map(OrbiKitchenChoice.init) }, set: { if $0 == nil { model?.leaveKitchenChoice() } })) { choice in
                KitchenPhotoConsentView(row: choice.row, busy: model?.busy.contains(OrbiModel.choosing) == true, problem: model?.offerErrors[OrbiModel.choosing]) { yes in
                    if yes { Task { await model?.agreeToKitchenPhotos() } } else { model?.leaveKitchenChoice() }
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .offGround()
            }
            .fullScreenCover(item: Binding(get: { model?.cover }, set: { model?.cover = $0 })) { cover($0).offGround() }
    }

    /// Over Orbi, never instead of him.
    @ViewBuilder
    private func cover(_ cover: OrbiCover) -> some View {
        switch cover {
        case .read(let slug): ReaderView(slug: slug)
        case .scan: SupplementScanView()
        case .prep: LifePrepView()
        case .training(let session, let entryId): TrainingRunFlow(session: session, entryId: entryId) {
            model?.cover = nil
            model?.changed()
        }
        }
    }

    private var stage: some View {
        ZStack {
            Color.clear
            if let model, let speech {
                if case .asking(let row) = gate {
                    OrbiConsentView(row: row, busy: saving, problem: saveProblem, onClose: { router.orbiShown = false }) { granted in
                        choose(row, granted: granted, model, speech)
                    }
                } else if gate == .unreachable {
                    unreachable(model)
                } else {
                    page(model, speech)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .livingGround(paint.page)
        .stands(on: paint.page)
        .environment(\.orbiPaint, paint)
    }

    @ViewBuilder
    private func page(_ model: OrbiModel, _ speech: LiveSpeech) -> some View {
        if let aim = model.aim {
            OrbiCameraView(aim: aim, onPhoto: { photographed($0, aim, model) }, onClose: { model.aim = nil }).transition(.opacity)
        } else if history {
            OrbiHistoryView(model: model) { history = false }.transition(.opacity)
        } else {
            OrbiStage(model: model, speech: speech, open: gate == .open, text: $text, onClose: { router.orbiShown = false }, onHistory: { openHistory(speech) },
                      onHand: { model.checkinByHand() })
        }
    }

    private func openHistory(_ speech: LiveSpeech) {
        // Said words go on their way; an open microphone that heard nothing closes.
        if speech.live, speech.text.all.isEmpty { speech.drop() } else { speech.leave() }
        history = true
    }

    /// Words written before the camera was opened go with the photo.
    private func photographed(_ image: UIImage, _ aim: OrbiAim, _ model: OrbiModel) {
        guard let jpeg = MealImage.jpeg(image) else { return }
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        Task { await model.photographed(jpeg, for: aim, words: words) }
    }

    /// The server wants the choice first: the microphone closes and the page shows.
    private func choiceAsked(_ old: Int?, _ new: Int?) {
        guard old != nil, let model, let new, new > 0 else { return }
        speech?.leave()
        gate = .checking
        Task { await settle(model, required: true) }
    }

    /// The microphone never stays open behind another app.
    private func left(for phase: ScenePhase) {
        if phase == .background { speech?.leave() }
        if phase != .active, let model { Task { await model.flush() } }
    }

    /// Closed: nothing more is listened to, and what was said but not finished is not sent. Under the camera he is only covered.
    private func gone() {
        if !router.orbiShown { speech?.onFinal = { _ in } }
        speech?.leave()
        if let model {
            model.lastUsed = Date()
            Task { await model.flush() }
        }
    }

    // MARK: Coming

    private func open() {
        guard model == nil else { return }
        if let kept = router.orbiModel, Date().timeIntervalSince(kept.lastUsed) < OrbiModel.forget {
            model = kept
        } else {
            let fresh = OrbiModel(dependencies: dependencies, router: router)
            router.orbiModel = fresh
            model = fresh
        }
        guard let model else { return }
        model.page = router.orbiFrom
        let ear = self.ear(for: model)
        speech = ear
        #if DEBUG
        if Showcase.isOrbiShot {
            router.orbiWantsMic = false
            if Showcase.screen == .orbiChoice {
                Task { if let row = try? await dependencies.account.orbiConsent() { gate = .asking(row) } }
                return
            }
            gate = .open
            history = Showcase.screen == .orbiHistory
            Task { await model.showcase(ear) }
            return
        }
        #endif
        Task { await model.prepare() }
        Task { await settle(model) }
    }

    private var asking: Bool { if case .asking = gate { true } else { false } }

    private func unreachable(_ model: OrbiModel) -> some View {
        VStack(spacing: 12) {
            HStack {
                OrbiRound(symbol: "xmark", label: String(localized: "action.close", defaultValue: "Close")) { router.orbiShown = false }
                Spacer()
            }
            Spacer()
            Text(OrbiModel.words(.unavailable)).font(FATypography.sans(17, relativeTo: .body)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            OrbiLink(title: String(localized: "action.retry", defaultValue: "Try again")) {
                gate = .checking
                Task { await settle(model) }
            }
            Spacer()
        }
        .foregroundStyle(paint.ink)
        .padding(.horizontal, 16)
    }

    /// Whether the page comes first. Nothing is listened to or sent before this says so. `required`: the server asked for the choice.
    private func settle(_ model: OrbiModel, required: Bool = false) async {
        if required || !model.choiceSettled {
            do {
                let row = try await dependencies.account.orbiConsent()
                let choice = OrbiChoice(row)
                if let row, required || choice == .ask || (choice == .notNow && !CoachFeature.isOpenForMember) {
                    saveProblem = nil
                    gate = .asking(row)
                    return
                }
                model.choiceSettled = true
            } catch {
                Log.data.error("orbi.consent: \(String(describing: error), privacy: .public)")
                // Who has Orbi already goes on: the server still refuses without a yes.
                if required || !CoachFeature.isOpenForMember { gate = .unreachable; return }
            }
        }
        gate = .open
        listenIfAsked()
    }

    /// A yes is saved before Orbi opens. "Not now" closes him, and the middle button keeps the check-in talk.
    private func choose(_ row: OrbiConsent, granted: Bool, _ model: OrbiModel, _ speech: LiveSpeech) {
        guard !saving else { return }
        saving = true
        saveProblem = nil
        Task {
            defer { saving = false }
            do {
                try await dependencies.account.decideOrbi(row, granted: granted)
            } catch {
                Log.data.error("orbi.consent.save: \(String(describing: error), privacy: .public)")
                if granted { saveProblem = OrbiConsentView.notSaved } else { router.orbiShown = false }
                return
            }
            CoachFeature.orbiAnswered(granted)
            guard granted else {
                router.orbiModel = nil
                router.orbiShown = false
                return
            }
            model.choiceSettled = true
            gate = .open
            // Words that waited for the yes go now.
            await model.sendAgain()
            if !speech.listening { listenIfAsked() }
        }
    }

    private func ear(for model: OrbiModel) -> LiveSpeech {
        let meals = dependencies.meals
        let recorder = SpeechDictation(purpose: .answer, maxSeconds: SpeechDictation.storySeconds) { audio, mime in try await meals.transcribe(audio: audio, mimeType: mime) }
        let ear = LiveSpeech(recorder: recorder, silence: .seconds(8))
        ear.onStart = { model.startHearing() }
        ear.onPause = { words in Task { await model.hear(words) } }
        ear.onFinal = { words in Task { await model.say(words) } }
        return ear
    }

    /// Called from the middle button: he listens at once, visibly. Never once he is closed: an answer may arrive after that.
    private func listenIfAsked() {
        guard gate == .open, router.orbiShown, router.orbiWantsMic, let speech, let model else { return }
        router.orbiWantsMic = false
        model.page = router.orbiFrom
        history = false
        model.aim = nil
        if !speech.listening, !model.waiting { speech.toggle() }
    }
}

/// The choice before a photo of the kitchen: a consent of its own, asked over Orbi.
private struct OrbiKitchenChoice: Identifiable {
    let row: KitchenPhotoConsent
    var id: String { row.consentKey }
}
