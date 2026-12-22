import SwiftUI

/// "Ask Orbi": questions about the member's own food and targets. Education and food ideas; anything medical is sent to
/// the practitioner. The page says it is an AI, and keeps nothing once it closes.
struct NutritionCoachView: View {
    let topic: String?

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model: NutritionCoachViewModel?

    init(topic: String?) { self.topic = topic }

    var body: some View {
        VStack(spacing: 0) {
            FuelHeader(title: String(localized: "coach.title", defaultValue: "Ask Orbi"))
            if let model {
                NutritionCoachConversation(model: model)
            } else {
                Spacer()
            }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if model == nil { model = NutritionCoachViewModel(topic: topic, service: dependencies.coach) }
        }
        .onDisappear { router.composing = false }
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
            Text(String(localized: "coach.memory", defaultValue: "This conversation is not saved. It is gone when you close the page."))
                .font(FATypography.sans(11.5, relativeTo: .caption))
                .foregroundStyle(HomeTheme.day.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .padding(.top, 4)
            composer
        }
        .onChange(of: focused) { _, on in router.composing = on }
        .task { makeDictation() }
        .onDisappear { dictation?.cancel() }
    }

    private var thread: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    head
                    if !model.started { chips(CoachTopics.starters(model.topic)) }
                    ForEach(model.turns) { turn in
                        CoachTurnView(turn: turn) { router.push(.messages) }
                    }
                    if model.waiting { thinking }
                    if let problem = model.problem {
                        CoachProblemView(problem: problem, retry: { Task { await model.retry() } },
                                         consents: { router.push(.consents) }, messages: { router.push(.messages) })
                    }
                    if !model.suggestions.isEmpty { chips(model.suggestions) }
                    Color.clear.frame(height: 1).id("coach-end")
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.turns.count) { _, _ in scrollToEnd(proxy) }
            .onChange(of: model.waiting) { _, _ in scrollToEnd(proxy) }
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo("coach-end", anchor: .bottom)
        } else {
            withAnimation { proxy.scrollTo("coach-end", anchor: .bottom) }
        }
    }

    /// Orbi, large until the talk starts.
    private var head: some View {
        let size: CGFloat = model.started ? 64 : 150
        return VStack(spacing: 10) {
            FAOrbMark(size: size)
            Text(String(localized: "coach.intro", defaultValue: "I'm an AI. I can talk about your food and your targets. For anything medical, ask your practitioner."))
                .font(FATypography.sans(model.started ? 12.5 : 15, relativeTo: .subheadline))
                .foregroundStyle(HomeTheme.day.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
        }
        .padding(.top, 8)
        .animation(reduceMotion ? nil : .spring(duration: 0.5), value: model.started)
    }

    private var thinking: some View {
        HStack(spacing: 10) {
            FAOrbMark(size: 44)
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
        VStack(spacing: 8) {
            ForEach(questions, id: \.self) { question in
                Button { Task { await model.ask(question) } } label: {
                    Text(question)
                        .font(FATypography.sans(14, .semibold, relativeTo: .callout))
                        .foregroundStyle(HomeTheme.day.green)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(minHeight: 44)
                        .background(HomeTheme.day.chip, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(model.waiting)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 4) {
            if let error = dictation?.error {
                Text(error)
                    .font(FATypography.sans(12, .semibold, relativeTo: .caption))
                    .foregroundStyle(HomeTheme.day.ink)
                    .multilineTextAlignment(.center)
            }
            HStack(alignment: .bottom, spacing: 8) {
                field
                if let dictation { micButton(dictation) }
                sendButton
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, focused ? 10 : FASpacing.tabBarInset)
    }

    private var field: some View {
        TextField(placeholder, text: $text, axis: .vertical)
            .focused($focused)
            .lineLimit(1...5)
            .font(FATypography.sans(15, relativeTo: .body))
            .foregroundStyle(HomeTheme.day.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(HomeTheme.day.pill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
                .frame(width: 44, height: 44)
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
                Circle().fill(HomeTheme.day.chip)
                if dictation.transcribing {
                    ProgressView()
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(HomeTheme.day.green)
                }
            }
            .frame(width: 44, height: 44)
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
