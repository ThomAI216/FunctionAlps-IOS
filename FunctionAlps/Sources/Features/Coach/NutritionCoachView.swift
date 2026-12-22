import SwiftUI

/// "Ask Orbi": questions about the member's own food and targets. Education and food ideas; anything medical is sent to
/// the practitioner. Answers can carry cards from the member's own food pages. The page says it is an AI, and keeps
/// nothing once it closes.
struct NutritionCoachView: View {
    let topic: String?

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var model: NutritionCoachViewModel?

    init(topic: String?) { self.topic = topic }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let model {
                NutritionCoachConversation(model: model)
            } else {
                Spacer()
            }
        }
        .background(alignment: .top) { glow }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if model == nil { model = NutritionCoachViewModel(topic: topic, service: dependencies.coach) }
        }
        .onDisappear { router.composing = false }
    }

    /// The name shows once the talk has started: before that the page's own title says what it is.
    private var header: some View {
        HStack(spacing: 8) {
            CoachCloseButton { dismiss() }
            Text(String(localized: "coach.title", defaultValue: "Ask Orbi"))
                .font(FATypography.display(24, relativeTo: .title2))
                .foregroundStyle(HomeTheme.day.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .opacity(model?.started == true ? 1 : 0)
                .accessibilityHidden(model?.started != true)
                .accessibilityAddTraits(.isHeader)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
    }

    /// The soft green light Orbi stands in.
    private var glow: some View {
        EllipticalGradient(colors: [Color(hex: 0x78BEA0, opacity: 0.38), Color(hex: 0x78BEA0, opacity: 0)], center: .center)
            .frame(height: 520)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct NutritionCoachConversation: View {
    let model: NutritionCoachViewModel

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var dictation: SpeechDictation?
    @State private var breathing = false

    init(model: NutritionCoachViewModel) { self.model = model }

    private var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.waiting }

    var body: some View {
        VStack(spacing: 0) {
            thread
            composer
        }
        .onChange(of: focused) { _, on in router.composing = on }
        .task { makeDictation() }
        .onDisappear { dictation?.cancel() }
    }

    private var thread: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    head
                    if !model.started { chips(CoachTopics.starters(model.topic)) }
                    ForEach(model.turns) { turn in
                        CoachTurnView(turn: turn, live: turn.id == model.turns.last?.id) { router.push(.messages) }.id(turn.id)
                    }
                    if model.waiting { thinking }
                    if let problem = model.problem {
                        CoachProblemView(problem: problem, retry: { Task { await model.retry() } },
                                         consents: { router.push(.consents) }, messages: { router.push(.messages) })
                    }
                    if !model.suggestions.isEmpty { chips(model.suggestions) }
                    Color.clear.frame(height: 1).id(FuelSceneAnchor.bottom)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.turns.count) { _, _ in follow(proxy) }
            .onChange(of: model.waiting) { _, waiting in if waiting { scroll(proxy, to: FuelSceneAnchor.bottom, anchor: .bottom) } }
            .onChange(of: model.problem) { _, problem in if problem != nil { scroll(proxy, to: FuelSceneAnchor.bottom, anchor: .bottom) } }
            #if DEBUG
            .task { await Showcase.scrollScene(proxy) }
            #endif
        }
    }

    /// An answer with cards is taller than the screen: it is read from its question down, not from its end.
    private func follow(_ proxy: ScrollViewProxy) {
        if let last = model.turns.last, !last.cards.isEmpty, let question = model.turns.last(where: { $0.role == .user }) {
            scroll(proxy, to: question.id, anchor: .top)
        } else {
            scroll(proxy, to: FuelSceneAnchor.bottom, anchor: .bottom)
        }
    }

    private func scroll<Target: Hashable>(_ proxy: ScrollViewProxy, to target: Target, anchor: UnitPoint) {
        if reduceMotion {
            proxy.scrollTo(target, anchor: anchor)
        } else {
            withAnimation { proxy.scrollTo(target, anchor: anchor) }
        }
    }

    /// Orbi and the page's title until the talk starts; then only the line that says it is an AI.
    private var head: some View {
        VStack(spacing: 10) {
            if !model.started {
                FAOrbMark(size: 220)
                Text(String(localized: "coach.hello", defaultValue: "Ask me about your food"))
                    .font(FATypography.display(34, relativeTo: .largeTitle))
                    .foregroundStyle(HomeTheme.day.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(String(localized: "coach.intro", defaultValue: "I'm an AI. I can talk about your food and your targets. For anything medical, ask your practitioner."))
                .font(FATypography.sans(model.started ? 13 : 16, relativeTo: .subheadline))
                .foregroundStyle(HomeTheme.day.muted)
                .frame(maxWidth: 340)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .spring(duration: 0.5), value: model.started)
    }

    private var thinking: some View {
        HStack(spacing: 10) {
            FAOrbMark(size: 46)
                .scaleEffect(breathing ? 1.16 : 0.94)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { breathing = true }
                }
                .onDisappear { breathing = false }
            Text(String(localized: "coach.thinking", defaultValue: "Orbi is thinking…"))
                .font(FATypography.sans(14, relativeTo: .callout))
                .foregroundStyle(HomeTheme.day.muted)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func chips(_ questions: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(questions, id: \.self) { question in
                Button { Task { await model.ask(question) } } label: {
                    Text(question)
                        .font(FATypography.sans(16, relativeTo: .body))
                        .foregroundStyle(HomeTheme.day.ink)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .frame(minHeight: 52)
                        .background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(HomeTheme.day.green.opacity(0.22), lineWidth: 1) }
                        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(model.waiting)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One pane holds the field, the microphone and the way to send.
    private var composer: some View {
        VStack(spacing: 8) {
            if let error = dictation?.error {
                Text(error)
                    .font(FATypography.sans(13, .semibold, relativeTo: .footnote))
                    .foregroundStyle(HomeTheme.day.ink)
            }
            HStack(alignment: .bottom, spacing: 4) {
                field
                if let dictation { micButton(dictation) }
                sendButton
            }
            .padding(.leading, 20)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .modifier(HomeGlass(theme: .day, radius: 30))
            Text(String(localized: "coach.notSaved", defaultValue: "Not saved. It is gone when you close the page."))
                .font(FATypography.sans(13, relativeTo: .footnote))
                .foregroundStyle(HomeTheme.day.muted)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, focused ? 10 : FASpacing.tabBarInset)
    }

    private var field: some View {
        TextField(placeholder, text: $text, axis: .vertical)
            .focused($focused)
            .lineLimit(1...5)
            .multilineTextAlignment(.leading)
            .font(FATypography.sans(17, relativeTo: .body))
            .foregroundStyle(HomeTheme.day.ink)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
    }

    private var placeholder: String {
        if dictation?.listening == true { return String(localized: "messages.voice.listening", defaultValue: "Listening… tap the button when you're done") }
        if dictation?.transcribing == true { return String(localized: "messages.voice.transcribing", defaultValue: "Writing it down…") }
        return String(localized: "coach.placeholder", defaultValue: "Ask about your food…")
    }

    private var sendButton: some View {
        Button { send() } label: {
            Image(systemName: "arrow.up")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 48, height: 48)
                .background(HomeTheme.day.button.opacity(canSend ? 1 : 0.35), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!canSend)
        .accessibilityLabel(String(localized: "messages.send", defaultValue: "Send message"))
    }

    private func micButton(_ dictation: SpeechDictation) -> some View {
        let symbol: String = dictation.listening ? "stop.fill" : "mic"
        let label: String = dictation.listening
            ? String(localized: "messages.voice.stop", defaultValue: "Stop and write it down")
            : String(localized: "messages.voice.start", defaultValue: "Dictate a message")
        return Button { dictation.toggle() } label: {
            ZStack {
                if dictation.transcribing {
                    ProgressView()
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(HomeTheme.day.green)
                }
            }
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(dictation.transcribing)
        .accessibilityLabel(label)
    }

    private func send() {
        guard canSend else { return }
        let question = text
        text = ""
        Task { await model.ask(question) }
    }

    /// The words land in the field to be read over; nothing is sent on its own.
    private func makeDictation() {
        guard dictation == nil else { return }
        let meals = dependencies.meals
        let recorder = SpeechDictation(purpose: .answer) { data, mime in try await meals.transcribe(audio: data, mimeType: mime) }
        recorder.onFinal = { words in
            let current = text.trimmingCharacters(in: .whitespacesAndNewlines)
            text = current.isEmpty ? words : current + " " + words
        }
        dictation = recorder
    }
}
