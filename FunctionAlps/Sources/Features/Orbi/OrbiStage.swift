import SwiftUI

/// Orbi's page, once he may listen: the opening, the listening and the conversation in one scroll, with one globe that goes from place to place, and
/// at the foot the field, the camera and the microphone. What is opened unfolds over the conversation, and he waits beside it in the lower right corner.
/// By voice the conversation goes on by itself (`OrbiTalk`): before the first message he is large in the middle, afterwards their words grow at its end.
struct OrbiStage: View {
    let model: OrbiModel
    let talk: OrbiTalk
    /// False until the choice about Claude is known: he can be closed, nothing more.
    let open: Bool
    @Binding var text: String
    let onClose: () -> Void
    let onHistory: () -> Void
    /// To the check-in, filled in by hand.
    let onHand: () -> Void
    @FocusState private var focused: Bool
    /// Their finger moved the conversation since it last moved by itself.
    @State private var touched = false
    /// He is out of sight: he waits in the corner, and nothing pulls them back.
    @State private var away = false
    /// The turn that stood when they scrolled away.
    @State private var awaySince: String?
    /// What they say now stands at the top, with its cards under it.
    @State private var telling = false
    /// Raised to go to the end.
    @State private var toEnd = 0
    @State private var footHeight: CGFloat = 0
    /// While they speak: the turn that was answered when they began. What he answers since then waits.
    @State private var answered: String?
    /// Coming back lands on the newest turn (`OrbiLanding`).
    @State private var landing = OrbiLanding()
    @State private var extent = OrbiLanding.Extent()
    @State private var behind = false
    @Environment(\.orbiPaint) private var paint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.groundInk) private var inks
    @Environment(\.scenePhase) private var scenePhase

    private enum Scene: Equatable { case opening, listening, talk }

    private static let live = "orbi.live"
    private var speech: LiveSpeech { talk.speech }
    private var words: String { speech.text.all }
    /// The microphone is closed and the last words are on their way; not when they were thrown away.
    private var writes: Bool { speech.transcribing && !talk.dropping }
    private var heard: Bool { speech.listening || writes }

    /// Something is open in the conversation.
    private var inside: Bool { !model.inside.isEmpty }

    /// They are saying something: more than an "um".
    private var said: Bool { heard && SpokenTurns.isTurn(words) }

    /// Large in the middle only before the first message. Later the conversation keeps its place, and their words grow at its end.
    private var scene: Scene {
        if !model.conversation.isEmpty || !model.conversation.live.isEmpty { return .talk }
        return said && !inside ? .listening : .opening
    }

    private var live: Bool { said && !inside && scene == .talk }

    /// What the button and the field show.
    private var state: OrbiVoiceState {
        OrbiVoiceState(.init(opening: speech.preparing, listening: speech.listening, said: said, writing: writes, waiting: model.waiting))
    }

    /// While he works on an answer he thinks, though the microphone is open.
    private var mood: OrbiMood { OrbiMood(listening: speech.listening && !(model.waiting && !said), waiting: writes || model.waiting) }

    var body: some View {
        page
            .onAppear { come(built: true) }
            .onChange(of: scenePhase) { _, phase in passed(phase) }
            // Felt when the microphone opens and when it closes, whoever closed it.
            .sensoryFeedback(.impact(weight: .light), trigger: speech.listening)
            .task(id: talk.missed) {
                guard talk.missed else { return }
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { talk.forgetMissed() }
            }
    }

    private var page: some View {
        VStack(spacing: 0) {
            bar.opacity(inside ? 0 : 1)
            thread.disabled(!open).opacity(inside ? 0.32 : 1).blur(radius: inside ? 9 : 0)
        }
        // The foot keeps its place under what is open, so that the conversation does not move.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            foot.disabled(!open).opacity(inside ? 0 : 1).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footHeight = $0 }
        }
        .allowsHitTesting(!inside).accessibilityHidden(inside)
        .overlay {
            if inside { opened.transition(.opacity) } else if away { beside(awayLine, bottom: footHeight + 18, onOpen: { toEnd += 1 }) }
        }
        .overlayPreferenceValue(OrbiSeatKey.self) { seat in
            GeometryReader { geo in corner(seat.map { geo[$0] }, geo.size) }
        }
        .animation(reduceMotion ? nil : .spring(duration: OrbiCorner.flight, bounce: 0.1), value: model.inside.map(\.id))
        .animation(reduceMotion ? nil : .spring(duration: OrbiCorner.flight, bounce: 0.1), value: away)
        .onChange(of: talk.listens || inside, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: model.conversation.items.count) { _, _ in speech.stir() }
        // Nothing said, typed or opened for a while: what was written down, once more (`rested`).
        .task(id: "\(model.conversation.items.count)|\(model.waiting)|\(inside)|\(words)|\(text)") {
            try? await Task.sleep(for: .seconds(OrbiVoiceMode.recapAfter))
            if !Task.isCancelled, open, words.isEmpty, text.isEmpty { model.rested() }
        }
        .onChange(of: model.conversation.toStart(model.started)?.ref) { _, ref in begin(ref) }
        .onChange(of: model.conversation.exchanges.last?.fixed) { _, reply in if reply != nil { model.closeAll() } }
        .onChange(of: inside) { _, on in if on { focused = false } }
    }

    // MARK: The corner

    /// Where he waits when he cannot be on his seat: beside something open, or when they scrolled away from him.
    @ViewBuilder
    private func corner(_ seat: CGRect?, _ page: CGSize) -> some View {
        let seen = seat.map { $0.midY > 56 && $0.midY < page.height - footHeight - 12 } ?? false
        let gone = touched && !seen && scene == .talk && !inside
        Color.clear.allowsHitTesting(false)
            .onChange(of: gone, initial: true) { _, gone in
                // One moment later: a page that is moving to him by itself is not "away".
                Task { @MainActor in scrolled(away: gone && touched) }
            }
        if inside || away {
            OrbiCorner(seat: seat, page: page, bottom: inside ? 6 : footHeight + 8, mood: mood, tone: paint.orb, level: { speech.level },
                       label: inside ? talkLabel : String(localized: "orbi.voice.end", defaultValue: "Back to the end"), onTap: { if inside { tapped() } else { toEnd += 1 } })
        }
    }

    /// The screenshot of a conversation they scrolled away from.
    private var far: Bool {
        #if DEBUG
        Showcase.screen == .orbiAway
        #else
        false
        #endif
    }

    private func scrolled(away now: Bool) {
        guard now != away else { return }
        if now { awaySince = model.conversation.exchanges.last?.id }
        away = now
    }

    private var talkLabel: String {
        if talk.recorder, speech.listening { return String(localized: "note.voice.stop", defaultValue: "Stop and write it down") }
        if talk.listens, said { return String(localized: "orbi.voice.finish", defaultValue: "I've finished") }
        return talk.listens ? String(localized: "orbi.voice.pause", defaultValue: "Pause listening") : String(localized: "life.talk.talk", defaultValue: "Talk to Orbi")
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
        // In the conversation the line at the foot says it.
        if speech.listening, scene != .talk { return String(localized: "orbi.bar.listening", defaultValue: "I'm listening") }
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
                parts
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: scene)
                    .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.14), value: model.conversation.items.count)
                    .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if landing.holds || extent.content == 0 { extent.content = Double($0) } }
                    .seatsOrbi(mood: mood, tone: paint.orb, away: inside, level: { speech.level }, onTap: tapped)
            }
            .opacity(landing.veiled ? 0 : 1)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { extent.page = Double($0) }
            .task(id: extent) { await land(proxy) }
            .task(id: extent.visit) {
                // Whatever the sizes do, it shows.
                try? await Task.sleep(for: .seconds(0.4))
                if !Task.isCancelled { landing.unveil() }
                try? await Task.sleep(for: .seconds(OrbiLanding.patience))
                if !Task.isCancelled { landing.leave() }
            }
            .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { _ in if !touched { touched = true; landing.leave() } })
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.focus) { _, focus in
                // Nothing jumps in front of them while they speak.
                if let focus, !inside, !away, !live { go(to: focus, proxy) }
            }
            .onChange(of: live) { _, on in
                telling = false
                guard on else { return }
                answered = model.conversation.exchanges.last.flatMap { $0.words == nil ? nil : $0.id }
                if !away, !far { follow(proxy) }
            }
            // More than a word or two: the paragraph takes the top of the page, once, and stays there while it grows and its cards come in under it.
            .onChange(of: isTelling) { _, on in
                guard on, !away, !far else { return }
                telling = true
                touched = false
                landing.leave()
                Task { @MainActor in withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { proxy.scrollTo(Self.live, anchor: .top) } }
            }
            .onChange(of: toEnd) { _, _ in
                away = false
                if live { follow(proxy) } else if let last = model.conversation.exchanges.last?.id { go(to: last, proxy) }
            }
            .onChange(of: inside) { _, on in
                // Closed: where it was; and when he answered meanwhile, his answer.
                if !on, let last = model.conversation.exchanges.last?.id, last != model.insideSince { go(to: last, proxy) }
            }
        }
    }

    @ViewBuilder
    private var parts: some View {
        switch scene {
        case .opening:
            OrbiOpeningView(name: model.member?.firstName, page: model.page, small: focused, coach: model.coach, onAnswer: { choice in Task { await model.answerCoach(choice) } }, onTry: attempt).transition(.opacity)
        case .listening:
            OrbiListeningView(model: model, words: words, over: !speech.listening).transition(.opacity)
        case .talk:
            talkPage.transition(.opacity)
        }
    }

    private var isTelling: Bool { live && (!model.conversation.live.isEmpty || SpokenTurns.plain(words).count > 6) }

    /// So that the newest can stand at the top, whatever came before it.
    private var tall: CGFloat { max(0, CGFloat(extent.page) - 30) }

    private var talkPage: some View {
        let turns = model.conversation.exchanges
        return VStack(spacing: 22) {
            ForEach(turns) { turn in
                Group {
                    if turn.id == turns.last?.id { OrbiNowView(model: model, turn: turn, seated: !live, hushed: live && turn.words != nil && answered != turn.id) } else { OrbiEarlierView(model: model, turn: turn) }
                }
                .frame(minHeight: turn.id == turns.last?.id && turns.count > 1 && !live ? tall : 0, alignment: .top)
                .id(turn.id)
            }
            if let problem = model.problem { trouble(problem) }
            // Over, and not answered yet: their cards stand under the turn (`OrbiNowView`).
            if live || (!model.conversation.live.isEmpty && !model.unanswered) {
                OrbiLiveTurn(model: model, words: words, seated: live).frame(minHeight: telling ? tall : 0, alignment: .top).id(Self.live).transition(.opacity)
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

    /// The first words of what they say come into sight at the end.
    private func follow(_ proxy: ScrollViewProxy) {
        touched = false
        landing.leave()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { proxy.scrollTo(Self.live, anchor: .bottom) }
    }

    /// The newest turn comes to the top; something added further down it comes into view by itself.
    private func go(to focus: String, _ proxy: ScrollViewProxy) {
        touched = false
        landing.leave()
        let last = model.conversation.exchanges.last
        let first = last?.cards.first?.ref == focus || last?.id == focus || !(last?.cards.contains { $0.ref == focus } ?? false)
        let place = first ? last?.id ?? focus : focus
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { proxy.scrollTo(place, anchor: .top) }
    }

    // MARK: Coming back

    /// A new page stands at its top, whatever was said before: he was closed, or the camera or the last 24 hours had his place.
    private func come(built: Bool) {
        if far { touched = true; return }
        guard !inside else { return }
        touched = false
        landing.come(empty: scene != .talk, built: built)
        extent.visit += 1
    }

    /// Another app was in front. The page goes to the newest turn while nobody sees it, and once more when they are back.
    private func passed(_ phase: ScenePhase) {
        if phase == .background { behind = true; come(built: false) }
        if phase == .active, behind { behind = false; come(built: false) }
    }

    /// At each size the page takes until it is settled; without an animation, and before it shows.
    private func land(_ proxy: ScrollViewProxy) async {
        guard landing.goes(extent), let last = model.conversation.exchanges.last?.id else { landing.unveil(); return }
        proxy.scrollTo(last, anchor: .top)
        // Its height may follow the page's: one picture later it is there.
        try? await Task.sleep(for: .milliseconds(40))
        guard !Task.isCancelled, landing.holds else { return }
        proxy.scrollTo(last, anchor: .top)
        landing.unveil()
    }

    // MARK: What is open

    private var opened: some View {
        VStack(spacing: 6) {
            HStack {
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
            }
            .foregroundStyle(inks.ink)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            OrbiInsideStack(model: model, lowered: speech.listening || speech.preparing)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .overlay { beside(insideLine, bottom: 18, onOpen: { model.closeAll() }) }
    }

    // MARK: Beside something open

    private var insideLine: OrbiAside.Line? {
        if let line = spoken(since: model.insideSince) { return line }
        if speech.listening || speech.preparing { return .hears("") }
        return talk.mode.on || talk.mode.holds.contains(.sound) ? .rests(resting) : nil
    }

    private var awayLine: OrbiAside.Line? { spoken(since: awaySince) }

    /// What he hears, that he thinks, or what he answered.
    private func spoken(since: String?) -> OrbiAside.Line? {
        if said { return .hears(words) }
        if writes || model.waiting { return .thinks }
        if let problem = model.problem ?? speech.error { return .trouble(problem) }
        return model.conversation.line(since: since).map { .said($0) }
    }

    @ViewBuilder
    private func beside(_ line: OrbiAside.Line?, bottom: CGFloat, onOpen: @escaping () -> Void) -> some View {
        if let line {
            OrbiAside(line: line, onOpen: onOpen, onAgain: again)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.leading, 16).padding(.trailing, OrbiCorner.size + 20).padding(.bottom, bottom)
                .transition(.opacity)
                .onChange(of: line) { _, line in if case .said(let words) = line { AccessibilityNotification.Announcement(words).post() } }
        }
    }

    private func again() { if model.problem != nil { Task { await model.sendAgain() } } else { tapped() } }

    /// Asked for by name: it begins. While something else is open it waits as the next card.
    private func begin(_ ref: String?) {
        // While they speak it stands ready, no more.
        guard !said, let ref, let card = model.conversation.card(ref) else { return }
        if inside { model.started.insert(ref) } else { model.begin(card) }
    }

    // MARK: The foot

    /// One signal alone is no check-in.
    private var isCheckin: Bool { OrbiEar.signals(OrbiEar.marks(in: words, french: model.french)).count >= 2 }

    /// The cards sink into the ground's own colour before they reach the field.
    private var foot: some View {
        footPieces.background { CheckinFoot(paint: paint, full: 0.45).padding(.top, -18) }
    }

    private var footPieces: some View {
        VStack(spacing: 0) {
            if let line = footLine {
                Text(line).font(FATypography.sans(14.5, relativeTo: .footnote)).foregroundStyle(inks.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .modifier(CheckinPane(paint: paint, radius: 18, firm: true))
                    .padding(.horizontal, 16)
            }
            if scene == .listening, isCheckin { OrbiLink(title: String(localized: "orbi.byHand", defaultValue: "By hand"), action: byHand) }
            if let hint { OrbiVoiceLine(words: hint, symbol: "stop.fill") } else if let voiceLine { OrbiVoiceLine(words: voiceLine, symbol: "pause.fill") }
            OrbiComposer(text: $text, focused: $focused, state: state, hears: speech.listening, busy: model.waiting || speech.transcribing || speech.preparing,
                         words: said ? words : "", level: { speech.level }, bars: { speech.bars }, onPress: { act(on: .tap(typed: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)) },
                         onCancel: { act(on: .cancel) }, onCamera: camera)
        }
    }

    /// How to finish, for as long as he hears them.
    private var hint: String? {
        guard state == .listening else { return nil }
        return said || talk.recorder ? String(localized: "orbi.voice.stopSends", defaultValue: "Stop sends what you said") : String(localized: "orbi.voice.stopCloses", defaultValue: "Stop closes the microphone")
    }

    /// Why he does not listen, once they talk with him.
    private var voiceLine: String? {
        if talk.recorder { return speech.busy ? nil : String(localized: "orbi.voice.recorder", defaultValue: "On this phone, tap each time you want to talk.") }
        return talk.mode.on && !talk.listens ? resting : nil
    }

    private var resting: String {
        if talk.mode.holds.contains(.sound) { return String(localized: "orbi.voice.sound", defaultValue: "Tap me to talk while it plays") }
        return talk.mode.rest == .silence ? String(localized: "orbi.voice.silence", defaultValue: "Tap me when you want to go on") : String(localized: "orbi.voice.paused", defaultValue: "Paused")
    }

    private var footLine: String? {
        if inside { return nil }
        if state == .writing { return nil }
        // The words come at the end on a phone that cannot write them down by itself.
        if speech.listening, !speech.live { return String(localized: "talk.later", defaultValue: "Your words will show at the end.") }
        if state == .resting, talk.missed { return String(localized: "orbi.voice.nothing", defaultValue: "I didn't hear anything.") }
        return speech.listening ? nil : speech.error
    }

    // MARK: Doing

    /// The button beside the field, and the cross in it.
    private func act(on event: OrbiVoiceState.Event) {
        switch state.after(event).act {
        case .listen: tapped()
        case .send: send()
        case .finish: talk.stop()
        case .drop:
            talk.drop()
            // What he answers already goes on, with its cards.
            if !model.waiting { model.unsaid() }
        case .stopAnswer:
            talk.off()
            model.stopAnswer()
        case nil: break
        }
    }

    /// On him: he listens, or takes what they said as finished and goes on listening.
    private func tapped() {
        if talk.recorder, model.waiting { return }
        focused = false
        if !talk.recorder, talk.listens, said { speech.finishTurn(); return }
        talk.tap()
    }

    private func send() {
        let words = text
        text = ""
        focused = false
        Task { await model.say(words) }
    }

    private func byHand() {
        talk.drop()
        model.unsaid()
        onHand()
    }

    private func camera() {
        focused = false
        model.aim = OrbiAim()
    }

    private func attempt(_ item: OrbiTry) {
        switch item.way {
        case .talk: talk.start()
        case .menuPhoto: model.aim = OrbiAim(of: "menu")
        case .say: Task { await model.say(item.words) }
        }
    }
}
