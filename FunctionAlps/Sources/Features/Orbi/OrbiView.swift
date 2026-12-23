import SwiftUI

/// Orbi everywhere (docs/orbi.md): the member talks or types, each thing they said becomes a large card. The same language as the
/// check-in told to Orbi (`CheckinTalkView`): Home's day and night, serif titles, no bubbles.
struct OrbiView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model: OrbiModel?
    @State private var speech: LiveSpeech?
    @State private var text = ""
    @FocusState private var focused: Bool
    /// Before the microphone: the choice about Claude is read, and asked once.
    @State private var gate: Gate = .checking
    @State private var saving = false
    @State private var saveProblem: String?

    /// `unreachable`: they have not said yes and the words could not be read.
    private enum Gate: Equatable { case checking, asking(OrbiConsent), unreachable, open }

    private var theme: HomeTheme { HomeClock.hour() >= HomeLayout.eveningHour ? .night : .day }

    var body: some View {
        stage
            .preferredColorScheme(asking || !theme.dark ? .light : .dark)
            .onAppear { open() }
            .onChange(of: router.orbiOpenings) { listenIfAsked() }
            .onChange(of: model?.choiceAsked) { old, new in choiceAsked(old, new) }
            .onChange(of: scenePhase) { _, phase in left(for: phase) }
            .onDisappear { gone() }
    }

    private var stage: some View {
        ZStack {
            LinearGradient(colors: [theme.sheetTop, theme.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            if let model, let speech {
                if case .asking(let row) = gate {
                    OrbiConsentView(row: row, busy: saving, problem: saveProblem, onClose: { router.orbiShown = false }) { granted in
                        choose(row, granted: granted, model, speech)
                    }
                } else if gate == .unreachable {
                    unreachable(model)
                } else {
                    content(model, speech)
                }
            }
        }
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
            if Showcase.screen == .orbiEmpty { ear.showcase("", listening: true) }
            Task { await model.showcase() }
            return
        }
        #endif
        Task { await model.prepare() }
        Task { await settle(model) }
    }

    private var asking: Bool { if case .asking = gate { true } else { false } }

    private func unreachable(_ model: OrbiModel) -> some View {
        VStack(spacing: 12) {
            bar
            Spacer()
            line(OrbiModel.words(.unavailable), strong: true)
            TalkLink(title: String(localized: "action.retry", defaultValue: "Try again"), theme: theme) {
                gate = .checking
                Task { await settle(model) }
            }
            Spacer()
        }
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
        ear.onFinal = { words in Task { await model.say(words) } }
        return ear
    }

    /// Called from the middle button: he listens at once, visibly. Never once he is closed: an answer may arrive after that.
    private func listenIfAsked() {
        guard gate == .open, router.orbiShown, router.orbiWantsMic, let speech, let model else { return }
        router.orbiWantsMic = false
        model.page = router.orbiFrom
        if !speech.listening, !model.waiting { speech.toggle() }
    }

    // MARK: The page

    private func content(_ model: OrbiModel, _ speech: LiveSpeech) -> some View {
        VStack(spacing: 0) {
            bar
            head(model, speech)
            thread(model)
        }
        .safeAreaInset(edge: .bottom) { composer(model, speech) }
        .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.18), value: model.conversation.items.count)
    }

    private var bar: some View {
        HStack {
            Button { router.orbiShown = false } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(theme.ink)
                    .frame(width: 44, height: 44).background(theme.chip, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
            Spacer()
            Text(String(localized: "talk.isAI", defaultValue: "Orbi is an AI."))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
        }
        .padding(.horizontal, 16).padding(.top, 8)
    }

    private func orbSize(_ model: OrbiModel) -> CGFloat {
        if !model.conversation.isEmpty || focused { return 92 }
        return typeSize >= .xxLarge ? 150 : 228
    }

    private func head(_ model: OrbiModel, _ speech: LiveSpeech) -> some View {
        let working = speech.transcribing || speech.preparing || model.waiting
        return VStack(spacing: 8) {
            Button {
                focused = false
                speech.toggle()
            } label: {
                FAOrbMark(size: orbSize(model), tone: theme.dark ? .white : .brand)
                    .background {
                        if speech.listening { Circle().fill(Color(hex: 0x3B774D, opacity: theme.dark ? 0.5 : 0.28)).blur(radius: 18).padding(-14) }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(working || gate != .open)
            .accessibilityLabel(speech.listening ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down") : String(localized: "life.talk.talk", defaultValue: "Talk to Orbi"))
            status(model, speech)
            let words = speech.text.tail(typeSize >= .xxLarge ? 60 : 84)
            if speech.listening, !words.isEmpty {
                Text(String(localized: "talk.quote", defaultValue: "“\(words)”"))
                    .font(FATypography.display(23, relativeTo: .title2)).foregroundStyle(theme.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16).padding(.bottom, 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    @ViewBuilder
    private func status(_ model: OrbiModel, _ speech: LiveSpeech) -> some View {
        if speech.listening {
            HStack(spacing: 8) {
                Circle().fill(Color(hex: 0xC8372B)).frame(width: 9, height: 9).accessibilityHidden(true)
                line(String(localized: "talk.listening", defaultValue: "I'm listening. Tap me when you're done."), strong: true)
            }
        } else if speech.transcribing {
            line(String(localized: "note.voice.transcribing", defaultValue: "Writing it down…"), strong: true)
        } else if model.waiting {
            HStack(spacing: 8) {
                ProgressView().tint(theme.ink)
                line(String(localized: "story.extracting", defaultValue: "Reading what you said…"), strong: true)
            }
        } else if let error = speech.error {
            line(error, strong: false)
        } else {
            line(String(localized: "orbi.tap", defaultValue: "Tap me and talk, or write below."), strong: false)
        }
    }

    private func line(_ text: String, strong: Bool) -> some View {
        Text(text).font(FATypography.sans(15, strong ? .semibold : .regular, relativeTo: .callout)).foregroundStyle(strong ? theme.ink : theme.muted)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    private func thread(_ model: OrbiModel) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    if model.conversation.isEmpty { examples }
                    ForEach(model.conversation.items) { item in
                        OrbiItemView(model: model, item: item, theme: theme)
                            .id(item.id)
                            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    }
                    if let problem = model.problem {
                        VStack(spacing: 8) {
                            line(problem, strong: true)
                            TalkLink(title: String(localized: "action.retry", defaultValue: "Try again"), theme: theme) { Task { await model.sendAgain() } }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
                .disabled(gate != .open)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.focus) { _, focus in
                guard let focus else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { proxy.scrollTo(focus, anchor: .top) }
            }
        }
    }

    private var examples: some View {
        VStack(spacing: 14) {
            ForEach([
                String(localized: "orbi.example.meal", defaultValue: "“I had porridge and a banana.”"),
                String(localized: "orbi.example.coffee", defaultValue: "“Two coffees, and a short workout.”"),
                String(localized: "orbi.example.plan", defaultValue: "“I'm working late tonight.”"),
            ], id: \.self) { example in
                Text(example).font(FATypography.display(21, relativeTo: .title3)).foregroundStyle(theme.muted)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    private func composer(_ model: OrbiModel, _ speech: LiveSpeech) -> some View {
        let ready = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.waiting && gate == .open
        return HStack(alignment: .bottom, spacing: 8) {
            TextField(String(localized: "orbi.write", defaultValue: "Write to Orbi…"), text: $text, axis: .vertical)
                .focused($focused)
                .lineLimit(1...4)
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(theme.ink)
                .padding(.horizontal, 18).padding(.vertical, 14)
                .frame(minHeight: 52)
                .background(theme.chip, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(theme.green.opacity(0.25), lineWidth: 1) }
            Button {
                let words = text
                text = ""
                focused = false
                if speech.listening { speech.stop() }
                Task { await model.say(words) }
            } label: {
                Image(systemName: "arrow.up").font(.system(size: 18, weight: .semibold)).foregroundStyle(ready ? Color.white : theme.muted)
                    .frame(width: 52, height: 52)
                    .background(ready ? theme.button : theme.chip, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!ready)
            .accessibilityLabel(String(localized: "messages.send", defaultValue: "Send message"))
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
        .background(theme.sheetBottom.opacity(0.94))
    }
}
