import SwiftUI

/// Orbi's page, once he may listen: the opening, the listening and the conversation in one scroll, with one globe that goes from place to place, and
/// at the foot the field, the camera and the microphone.
struct OrbiStage: View {
    let model: OrbiModel
    let speech: LiveSpeech
    /// False until the choice about Claude is known: he can be closed, nothing more.
    let open: Bool
    @Binding var text: String
    let onClose: () -> Void
    let onHistory: () -> Void
    /// To the check-in, filled in by hand.
    let onHand: () -> Void
    @FocusState private var focused: Bool
    @Environment(\.orbiPaint) private var paint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.groundInk) private var inks

    private enum Scene: Equatable { case opening, listening, talk }

    private var words: String { speech.text.all }
    private var heard: Bool { speech.listening || speech.transcribing }

    private var scene: Scene {
        if heard, !words.isEmpty { return .listening }
        return model.conversation.isEmpty ? .opening : .talk
    }

    private var mood: OrbiMood { OrbiMood(listening: speech.listening, waiting: speech.transcribing || model.waiting) }

    var body: some View {
        VStack(spacing: 0) {
            bar
            thread.disabled(!open)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { foot.disabled(!open) }
    }

    // MARK: The top

    private var bar: some View {
        ZStack {
            Text(title).font(FATypography.sans(13.5, relativeTo: .footnote)).multilineTextAlignment(.center).padding(.horizontal, 84)
            HStack {
                OrbiRound(symbol: "xmark", label: String(localized: "action.close", defaultValue: "Close"), action: onClose)
                Spacer()
                Button(action: onHistory) {
                    HStack(spacing: 7) {
                        OrbiDrawing(sketch: .hours).frame(width: 20, height: 20)
                        Text(String(localized: "orbi.hours", defaultValue: "24 h")).font(FATypography.sans(14, relativeTo: .footnote))
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "orbi.day.title", defaultValue: "Your last 24 hours"))
            }
        }
        .foregroundStyle(inks.ink)
        .padding(.horizontal, 16).padding(.top, 4)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var title: String {
        if speech.listening { return String(localized: "orbi.bar.listening", defaultValue: "I'm listening") }
        // True of a menu; a meal's photo stays with the meal.
        if case .seen(let seen) = model.conversation.exchanges.last?.seen?.result, seen.of == .menu {
            return String(localized: "orbi.bar.photo", defaultValue: "Read once, never kept")
        }
        return String(localized: "talk.isAI", defaultValue: "Orbi is an AI.")
    }

    // MARK: The page

    private var thread: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                page
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: scene)
                    .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.14), value: model.conversation.items.count)
                    .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                    .seatsOrbi(mood: mood, tone: paint.orb, level: { speech.level }, onTap: talk)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.focus) { _, focus in
                if let focus { go(to: focus, proxy) }
            }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch scene {
        case .opening:
            OrbiOpeningView(name: model.member?.firstName, page: model.page, small: focused, onTry: attempt).transition(.opacity)
        case .listening:
            OrbiListeningView(model: model, words: words, over: !speech.listening).transition(.opacity)
        case .talk:
            talkPage.transition(.opacity)
        }
    }

    private var talkPage: some View {
        let turns = model.conversation.exchanges
        return VStack(spacing: 22) {
            ForEach(turns) { turn in
                Group {
                    if turn.id == turns.last?.id { OrbiNowView(model: model, turn: turn) } else { OrbiEarlierView(model: model, turn: turn) }
                }
                .id(turn.id)
            }
            if let problem = model.problem { trouble(problem) }
        }
    }

    private func trouble(_ problem: String) -> some View {
        VStack(spacing: 4) {
            Text(problem).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            OrbiLink(title: String(localized: "action.retry", defaultValue: "Try again")) { Task { await model.sendAgain() } }
        }
        .foregroundStyle(inks.ink)
        .frame(maxWidth: .infinity)
    }

    /// The newest turn comes to the top; something added further down it comes into view by itself.
    private func go(to focus: String, _ proxy: ScrollViewProxy) {
        let last = model.conversation.exchanges.last
        let first = last?.cards.first?.ref == focus || last?.id == focus || !(last?.cards.contains { $0.ref == focus } ?? false)
        let place = first ? last?.id ?? focus : focus
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { proxy.scrollTo(place, anchor: .top) }
    }

    // MARK: The foot

    private var isCheckin: Bool { OrbiEar.signals(OrbiEar.marks(in: words, french: model.french)).count >= OrbiModel.fewest }

    /// The cards sink into the ground's own colour before they reach the field.
    private var foot: some View {
        footPieces.background { CheckinFoot(paint: paint, full: 0.45).padding(.top, -18) }
    }

    @ViewBuilder
    private var footPieces: some View {
        if scene == .listening {
            OrbiListeningFoot(writing: speech.transcribing, onErase: erase, onDone: { speech.stop() }, onHand: isCheckin ? { byHand() } : nil)
        } else {
            VStack(spacing: 0) {
                if let line = footLine {
                    Text(line).font(FATypography.sans(14.5, relativeTo: .footnote)).foregroundStyle(inks.ink)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .modifier(CheckinPane(paint: paint, radius: 18, firm: true))
                        .padding(.horizontal, 16)
                }
                OrbiComposer(text: $text, focused: $focused, listening: speech.listening, busy: model.waiting || speech.transcribing || speech.preparing,
                             onSend: send, onCamera: camera, onTalk: talk)
            }
        }
    }

    private var footLine: String? {
        if speech.transcribing { return String(localized: "note.voice.transcribing", defaultValue: "Writing it down…") }
        // The words come at the end on a phone that cannot write them down by itself.
        if speech.listening, !speech.live { return String(localized: "talk.later", defaultValue: "Your words will show at the end.") }
        return speech.listening ? nil : speech.error
    }

    // MARK: Doing

    private func talk() {
        guard !model.waiting else { return }
        focused = false
        // Closed again before a word: nothing was said, and nothing is wrong.
        if speech.live, words.isEmpty { speech.drop() } else { speech.toggle() }
    }

    private func send() {
        let words = text
        text = ""
        focused = false
        quiet()
        Task { await model.say(words) }
    }

    /// An open microphone that heard nothing yet closes without a word.
    private func quiet() { if speech.listening || speech.preparing { speech.drop() } }

    private func erase() {
        speech.drop()
        model.startHearing()
    }

    private func byHand() {
        speech.drop()
        onHand()
    }

    private func camera() {
        focused = false
        quiet()
        model.aim = OrbiAim()
    }

    private func attempt(_ item: OrbiTry) {
        switch item.way {
        case .talk: if !speech.listening { talk() }
        case .menuPhoto: quiet(); model.aim = OrbiAim(of: "menu")
        case .say:
            quiet()
            Task { await model.say(item.words) }
        }
    }
}
