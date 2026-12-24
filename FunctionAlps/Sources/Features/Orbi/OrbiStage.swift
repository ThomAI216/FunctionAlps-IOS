import SwiftUI

/// Orbi's page, once he may listen: the opening, the listening and the conversation in one scroll, one globe at the upper edge of the screen, and at the foot the
/// field, the camera and the microphone. What is opened unfolds over the conversation, and he waits beside it.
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
    /// They read further down, or back up: he makes room.
    @State private var away = false
    /// When the page last moved by itself: what passes meanwhile is not their finger.
    @State private var moved = Date.distantPast
    @Environment(\.orbiPaint) private var paint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.groundInk) private var inks

    private enum Scene: Equatable { case opening, listening, talk }

    private var words: String { speech.text.all }
    private var heard: Bool { speech.listening || speech.transcribing }
    /// Something is open in the conversation.
    private var inside: Bool { !model.inside.isEmpty }

    private var scene: Scene {
        // Under something open the conversation keeps still, whatever is said.
        if heard, !words.isEmpty, !inside { return .listening }
        return model.conversation.isEmpty ? .opening : .talk
    }

    private var mood: OrbiMood { OrbiMood(listening: speech.listening, waiting: speech.transcribing || model.waiting) }

    // MARK: Where he stands

    private var stand: OrbiStand {
        if focused { return .small }
        switch scene {
        case .opening: return .full
        case .listening: return isCheckin ? .cards : .full
        case .talk:
            guard let turn = model.conversation.exchanges.last else { return .words }
            let said: Int = (turn.words?.say?.count ?? 0) + (turn.words?.ask?.count ?? 0)
            return OrbiStand.standing(cards: turn.cards.count, waiting: model.waiting && model.looking == nil, words: said, photo: model.looking != nil || turn.seen != nil,
                                      ring: model.savedCheckin(turn) != nil, fixed: turn.fixed != nil)
        }
    }

    private var ring: [OrbiSignalRing.Share]? {
        guard let turn = model.conversation.exchanges.last, let saved = model.savedCheckin(turn) else { return nil }
        return saved.signals.map { signal in
            OrbiSignalRing.Share(color: OrbiTone(signal).tint(dark: inks.onDark), value: Double(model.checkins[saved.day]?.step(signal) ?? 0) / 10)
        }
    }

    private func room(_ geo: GeometryProxy) -> OrbiRoom {
        let screen: CGSize = UIScreen.main.bounds.size
        return OrbiRoom(width: Double(geo.size.width), height: Double(geo.size.height), top: Double(geo.safeAreaInsets.top), screen: Double(screen.height), largeType: typeSize.isAccessibilitySize)
    }

    var body: some View {
        GeometryReader { geo in page(room(geo)) }
            .safeAreaInset(edge: .bottom, spacing: 0) { if !inside { foot.disabled(!open) } }
            .onChange(of: stand) { _, _ in moved = Date() }
            .onChange(of: model.conversation.items.count) { _, _ in moved = Date(); away = false }
            .onChange(of: model.conversation.toStart(model.started)?.ref) { _, ref in begin(ref) }
            .onChange(of: model.conversation.exchanges.last?.fixed) { _, reply in if reply != nil { model.closeAll() } }
            .onChange(of: inside) { _, on in if on { unfolded() } }
    }

    private func page(_ room: OrbiRoom) -> some View {
        let stand = self.stand, now: OrbiStand = inside ? .aside : (away && scene == .talk ? .small : stand)
        return ZStack(alignment: .top) {
            thread(room, stand, now)
                .disabled(!open).allowsHitTesting(!inside).accessibilityHidden(inside)
                .opacity(inside ? 0.32 : 1).blur(radius: inside ? 9 : 0)
            if inside {
                OrbiInsideStack(model: model, lowered: speech.listening || speech.preparing)
                    .padding(.horizontal, 8).padding(.top, 54).padding(.bottom, 4)
                    .transition(.opacity)
                aside(room)
            }
            OrbiStanding(spot: now.spot(in: room), mood: mood, tone: paint.orb, level: { speech.level }, ring: now == .ring ? ring : nil, aside: inside, onTap: talk)
            // Over him: a button is never his.
            bar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .coordinateSpace(name: OrbiTurnPlace.space)
        .animation(reduceMotion ? nil : .spring(duration: 0.65, bounce: 0.12), value: now)
        .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.1), value: model.inside.map(\.id))
    }

    // MARK: The top

    private var bar: some View {
        HStack(alignment: .top) {
            if inside {
                Button { model.close() } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                        Text(model.inside.count > 1 ? String(localized: "orbi.cook.back", defaultValue: "Back") : String(localized: "orbi.inside.close", defaultValue: "Conversation"))
                            .font(FATypography.sans(16, .medium, relativeTo: .body))
                    }
                    .padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.inside.count > 1 ? String(localized: "orbi.cook.back", defaultValue: "Back") : String(localized: "orbi.inside.back", defaultValue: "Back to the conversation"))
                Spacer()
            } else {
                OrbiRound(symbol: "xmark", label: String(localized: "action.close", defaultValue: "Close"), action: onClose)
                Spacer()
                Button(action: onHistory) {
                    VStack(spacing: 0) {
                        OrbiDrawing(sketch: .hours).frame(width: 20, height: 20)
                        Text(String(localized: "orbi.hours", defaultValue: "24 h")).font(FATypography.sans(12, .medium, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "orbi.day.title", defaultValue: "Your last 24 hours"))
            }
        }
        .foregroundStyle(inks.ink)
        .padding(.horizontal, CGFloat(OrbiStand.side)).padding(.top, CGFloat(OrbiStand.under))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// "Orbi is an AI", always on the page; of a menu, that its photo is not kept. A meal's photo stays with the meal.
    private var notice: String {
        if case .seen(let seen) = model.conversation.exchanges.last?.seen?.result, seen.of == .menu {
            return String(localized: "orbi.bar.photo", defaultValue: "Read once, never kept")
        }
        return String(localized: "talk.isAI", defaultValue: "Orbi is an AI.")
    }

    // MARK: The page

    private func thread(_ room: OrbiRoom, _ stand: OrbiStand, _ now: OrbiStand) -> some View {
        let below: CGFloat = CGFloat(stand.below(in: room))
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                content(CGFloat(room.height) - below - 24, home: below)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: scene)
                    .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.14), value: model.conversation.items.count)
                    .padding(.horizontal, 16).padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
            }
            .safeAreaPadding(.top, below)
            .scrollDismissesKeyboard(.interactively)
            // What scrolls under him is gone before it reaches him.
            .mask { OrbiUnderHim(from: CGFloat((inside ? stand : now).below(in: room))) }
            .onPreferenceChange(OrbiTurnPlace.self) { place in
                Task { @MainActor in
                    guard let place, !place || Date().timeIntervalSince(moved) > 0.9 else { return }
                    away = place
                }
            }
            .onChange(of: model.focus) { _, focus in
                if let focus, !inside { go(to: focus, proxy) }
            }
            .onChange(of: inside) { _, on in
                // Closed: where it was; and when he answered meanwhile, his answer.
                if !on, let last = model.conversation.exchanges.last?.id, last != model.insideSince { go(to: last, proxy) }
            }
        }
    }

    @ViewBuilder
    private func content(_ room: CGFloat, home: CGFloat) -> some View {
        switch scene {
        case .opening:
            OrbiOpeningView(name: model.member?.firstName, page: model.page, onTry: attempt).transition(.opacity)
        case .listening:
            OrbiListeningView(model: model, words: words, over: !speech.listening).transition(.opacity)
        case .talk:
            talkPage(room, home: home).transition(.opacity)
        }
    }

    private func talkPage(_ room: CGFloat, home: CGFloat) -> some View {
        let turns = model.conversation.exchanges
        return VStack(spacing: 22) {
            ForEach(turns) { turn in
                if turn.id == turns.last?.id {
                    VStack(spacing: 22) {
                        OrbiNowView(model: model, turn: turn)
                        if let problem = model.problem { trouble(problem) }
                    }
                    // Tall enough to come to the top, whatever came before it.
                    .frame(minHeight: turns.count > 1 ? max(0, room) : 0, alignment: .top)
                    .background { OrbiTurnPlace.mark(home: home) }
                    .id(turn.id)
                } else {
                    OrbiEarlierView(model: model, turn: turn).id(turn.id)
                }
            }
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

    /// The newest turn comes under him; something added further down it comes into view by itself.
    private func go(to focus: String, _ proxy: ScrollViewProxy) {
        let last = model.conversation.exchanges.last
        let first = last?.cards.first?.ref == focus || last?.id == focus || !(last?.cards.contains { $0.ref == focus } ?? false)
        let place = first ? last?.id ?? focus : focus
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { proxy.scrollTo(place, anchor: .top) }
    }

    // MARK: Beside something open

    private var asideLine: OrbiAside.Line? {
        if speech.listening || speech.preparing { return .hears(words) }
        if speech.transcribing || model.waiting { return .thinks }
        if let problem = model.problem ?? speech.error { return .trouble(problem) }
        return model.conversation.line(since: model.insideSince).map { .said($0) }
    }

    @ViewBuilder
    private func aside(_ room: OrbiRoom) -> some View {
        if let line = asideLine {
            OrbiAside(line: line, onOpen: { model.closeAll() }, onAgain: again)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.leading, 16).padding(.trailing, CGFloat(OrbiStand.corner) + 20).padding(.bottom, 18)
                .transition(.opacity)
                .onChange(of: line) { _, line in if case .said(let words) = line { AccessibilityNotification.Announcement(words).post() } }
        }
    }

    private func again() { if model.problem != nil { Task { await model.sendAgain() } } else { talk() } }

    /// Asked for by name: it begins. While something else is open it waits as the next card.
    private func begin(_ ref: String?) {
        guard let ref, let card = model.conversation.card(ref) else { return }
        if inside { model.started.insert(ref) } else { model.begin(card) }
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
                if !focused {
                    Text(notice).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(inks.ink).multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.bottom, 2)
                }
            }
        }
    }

    private var footLine: String? {
        if speech.transcribing { return String(localized: "note.voice.transcribing", defaultValue: "Writing it down…") }
        if speech.listening {
            // The words come at the end on a phone that cannot write them down by itself.
            return speech.live ? String(localized: "orbi.bar.listening", defaultValue: "I'm listening") : String(localized: "talk.later", defaultValue: "Your words will show at the end.")
        }
        return speech.error
    }

    // MARK: Doing

    /// Something was opened: the keyboard goes, and a microphone that heard nothing yet.
    private func unfolded() {
        focused = false
        if words.isEmpty { quiet() }
    }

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
