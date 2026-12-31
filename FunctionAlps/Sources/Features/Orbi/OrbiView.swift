import Combine
import SwiftUI
import UIKit

/// Orbi everywhere (docs/orbi.md): the member talks, writes or shows; each thing becomes a card on the ground of its kind, on Home's living
/// ground of the hour. This is the door: the choice about Claude, the microphone's life, and which of his three pages shows.
struct OrbiView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: OrbiModel?
    @State private var talk: OrbiTalk?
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

    /// Writing, wherever on the page: the talk by voice is over.
    private static let keyboard = NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)

    /// What rests the conversation by voice, and what lets it go on.
    private var watched: some View {
        stage
            .onChange(of: covered) { _, on in talk?.hold(.page, on) }
            .onChange(of: model?.sounding.isEmpty) { _, quiet in talk?.hold(.sound, quiet == false) }
            .onReceive(Self.keyboard) { _ in talk?.off() }
            .onChange(of: OrbiCall(count: router.orbiOpenings, active: scenePhase == .active, open: gate == .open && talk != nil), initial: true) { _, call in listen(call) }
            .onChange(of: gate == .open && model != nil) { _, ready in if ready { askWaiting() } }
    }

    var body: some View {
        watched
            .preferredColorScheme(asking || !paint.dark ? .light : .dark)
            .onAppear { open() }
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
        case .scan: SupplementScanView()
        case .prep: LifePrepView()
        }
    }

    private var stage: some View {
        ZStack {
            Color.clear
            if let model, let talk {
                if case .asking(let row) = gate {
                    OrbiConsentView(row: row, busy: saving, problem: saveProblem, onClose: { router.orbiShown = false }) { granted in
                        choose(row, granted: granted, model, talk)
                    }
                } else if gate == .unreachable {
                    unreachable(model)
                } else {
                    page(model, talk)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .livingGround(paint.page)
        .stands(on: paint.page)
        .environment(\.orbiPaint, paint)
    }

    @ViewBuilder
    private func page(_ model: OrbiModel, _ talk: OrbiTalk) -> some View {
        if let aim = model.aim {
            OrbiCameraView(aim: aim, onPhoto: { photographed($0, aim, model) }, onClose: { model.aim = nil }).transition(.opacity)
        } else if history {
            OrbiHistoryView(model: model) { history = false }.transition(.opacity)
        } else {
            OrbiStage(model: model, talk: talk, open: gate == .open, text: $text, onClose: { router.orbiShown = false }, onHistory: { openHistory() },
                      onHand: { model.checkinByHand() })
        }
    }

    /// A question that came with the call goes once the choice is made; while another is under way it waits in the field.
    private func askWaiting() {
        guard let model, let question = router.takeOrbiQuestion() else { return }
        history = false
        if model.waiting { text = question } else { Task { await model.say(question) } }
    }

    /// Said words go on their way; he listens again when they come back (`covered`).
    private func openHistory() { history = true }

    /// Another page than the conversation: he does not listen behind it.
    private var covered: Bool { model?.aim != nil || model?.cover != nil || model?.kitchenConsent != nil || history || gate != .open }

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
        gate = .checking
        Task { await settle(model, required: true) }
    }

    /// The microphone never stays open behind another app.
    private func left(for phase: ScenePhase) {
        if phase == .background { talk?.off() }
        if phase != .active, let model { Task { await model.flush() } }
    }

    /// Closed: nothing more is listened to, and what was said but not finished is not sent. Under the camera he is only covered.
    private func gone() {
        if !router.orbiShown {
            router.pendingOrbiQuestion = nil
            // What stands on a card already was clear: it is written. A talk of which nothing came goes nowhere.
            if model?.conversation.live.isEmpty != false {
                talk?.speech.onFinal = { _ in }
                talk?.onTurn = { _, _ in }
            }
            // What was open does not begin again by itself when he comes back.
            model?.inside = []
            model?.sounding = []
            talk?.off()
        }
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
        let talk = self.talk(with: model)
        self.talk = talk
        #if DEBUG
        if Showcase.isOrbiShot {
            router.orbiWantsMic = false
            if Showcase.screen == .orbiChoice {
                Task { if let row = try? await dependencies.account.orbiConsent() { gate = .asking(row) } }
                return
            }
            gate = .open
            history = Showcase.screen == .orbiHistory
            Task { await model.showcase(talk) }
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
        await model.opensAsCoach()
    }

    /// A yes is saved before Orbi opens. "Not now" closes him, and the middle button keeps the check-in talk.
    private func choose(_ row: OrbiConsent, granted: Bool, _ model: OrbiModel, _ talk: OrbiTalk) {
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
            await model.opensAsCoach()
        }
    }

    private func talk(with model: OrbiModel) -> OrbiTalk {
        let meals = dependencies.meals
        let recorder = SpeechDictation(purpose: .answer, maxSeconds: SpeechDictation.storySeconds) { audio, mime in try await meals.transcribe(audio: audio, mimeType: mime) }
        let ear = LiveSpeech(recorder: recorder, silence: .seconds(OrbiVoiceMode.patience), turns: true,
                             languages: LanguagesLately.choice(app: ConsentLogic.locale()), patience: SpokenPatience.read())
        ear.isCommand = { words in OrbiSpoken.read(words) != nil && model.inView.settle(words, began: .distantFuture) != .send }
        // The work begins while they talk. A word that settles something on the page is not a telling.
        ear.onLive = { [weak ear] words in
            guard ear?.isCommand(words) != true else { return }
            model.spoken = ear?.spoken?.rawValue
            model.tells(words)
        }
        // Where the words come at the end, one talk is one turn.
        ear.onFinal = { words in Task { await model.told(words) } }
        let talk = OrbiTalk(ear)
        talk.onTurn = { [weak talk] words, began in
            // It went on with the sentence he thought was over.
            if model.joins { talk?.speech.cutTooEarly() }
            model.spoken = talk?.speech.spoken?.rawValue
            guard model.heard(words, began: began) else { return }
            if model.sounding.isEmpty { talk?.pause() } else { model.halts += 1 }
        }
        return talk
    }

    /// Called from the middle button or a widget: the conversation by voice begins, or goes on where it is. Too early, the call waits; never once he is closed.
    private func listen(_ call: OrbiCall) {
        guard call.listens(wanted: router.orbiWantsMic, shown: router.orbiShown), let talk, let model else { return }
        router.orbiWantsMic = false
        // The keyboard would end it.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        model.page = router.orbiFrom
        history = false
        model.aim = nil
        model.cover = nil
        talk.start()
    }
}

/// The choice before a photo of the kitchen: a consent of its own, asked over Orbi.
private struct OrbiKitchenChoice: Identifiable {
    let row: KitchenPhotoConsent
    var id: String { row.consentKey }
}
