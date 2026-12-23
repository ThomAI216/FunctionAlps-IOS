import SwiftUI

/// The check-in told to Orbi: he stays at the top and listens, the member's words run under him, and each signal they speak of rises below
/// as its own card, waiting at first, then set. At the end everything can still be moved by hand or taken back.
struct CheckinTalkView: View {
    let model: CheckinPageModel
    let speech: LiveSpeech
    let theme: HomeTheme
    /// Before the first word: Orbi offers the morning check-in.
    let offered: Bool
    /// Orbi's own question when he was opened from outside (a widget); nil = he offers the check-in.
    var ask: String?
    let finishing: Bool
    let onTalk: () -> Void
    /// To the page with every card.
    let onCards: () -> Void
    let onLeave: () -> Void
    let onMessages: () -> Void
    let onDone: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var working: Bool { speech.transcribing || (!speech.listening && model.reading) }
    private var over: Bool { !speech.preparing && !speech.listening && !working }
    /// Three cards or more at the end: Orbi, his words and the cards draw in, so every card stands above the buttons.
    private var tight: Bool { over && model.fixedReply == nil && model.talkCards.count > 2 }
    private var words: String { speech.text.tail(typeSize >= .xxLarge ? 60 : 84) }

    var body: some View {
        Group { if offered { offer } else { talk } }
            .onChange(of: model.needsAPerson) { _, needed in if needed { speech.stop() } }
    }

    // MARK: Before

    private var offer: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                Button(action: onTalk) { FAOrbMark(size: typeSize >= .xxLarge ? 150 : 236, tone: theme.dark ? .white : .brand).contentShape(Circle()) }
                    .buttonStyle(.plain)
                    .accessibilityHidden(true)
                    .padding(.top, 56).padding(.bottom, 6)
                Text(ask?.replacingOccurrences(of: "-", with: "\u{2060}-\u{2060}") ?? String(localized: "talk.offer.title", defaultValue: "Shall we do your check-in?"))
                    .font(FATypography.display(35, relativeTo: .largeTitle)).foregroundStyle(theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(ask == nil ? String(localized: "talk.offer.line", defaultValue: "How do you feel? Just tell me, that's all.") : String(localized: "home.orbi.tell", defaultValue: "Tell me, I'll note it all."))
                    .font(FATypography.sans(18, relativeTo: .title3)).foregroundStyle(theme.muted)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 28).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                TalkButton(title: String(localized: "talk.speak", defaultValue: "Talk"), theme: theme, main: true, action: onTalk)
                TalkButton(title: String(localized: "talk.write", defaultValue: "Fill it in by hand"), theme: theme, main: false, action: onCards)
                TalkLink(title: String(localized: "track.notNow", defaultValue: "Not now"), theme: theme, action: onLeave)
                isAnAI
            }
            .padding(.horizontal, 20).padding(.bottom, 8)
        }
    }

    private var isAnAI: some View {
        Text(String(localized: "talk.isAI", defaultValue: "Orbi is an AI."))
            .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
    }

    // MARK: Talking

    private var talk: some View {
        VStack(spacing: 0) {
            head
            cards
        }
        .safeAreaInset(edge: .bottom) { if over { ending } }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: over)
    }

    private var head: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: onLeave) {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.ink)
                        .frame(width: 44, height: 44).background(theme.chip, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "scores.back", defaultValue: "Back"))
                Spacer()
                isAnAI
            }
            orbi.padding(.top, -34)
            status
            if !words.isEmpty, !tight {
                Text(String(localized: "talk.quote", defaultValue: "“\(words)”"))
                    .font(FATypography.display(23, relativeTo: .title2)).foregroundStyle(theme.ink)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .top)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var orbi: some View {
        Button { speech.toggle() } label: {
            FAOrbMark(size: typeSize >= .xxLarge || tight ? 88 : 122, tone: theme.dark ? .white : .brand)
                .background {
                    if speech.listening { Circle().fill(Color(hex: 0x3B774D, opacity: theme.dark ? 0.5 : 0.28)).blur(radius: 18).padding(-14) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(speech.preparing || working || finishing || model.needsAPerson)
        .accessibilityLabel(speech.listening ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down") : String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
    }

    @ViewBuilder
    private var status: some View {
        if speech.listening {
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: 0xC8372B)).frame(width: 9, height: 9).accessibilityHidden(true)
                    line(String(localized: "talk.listening", defaultValue: "I'm listening. Tap me when you're done."), strong: true)
                }
                // The words come at the end on a phone that cannot write them down by itself.
                if !speech.live { line(String(localized: "talk.later", defaultValue: "Your words will show at the end."), strong: false) }
            }
        } else if working || speech.preparing {
            HStack(spacing: 8) {
                ProgressView().tint(theme.ink)
                if working { line(speech.transcribing ? String(localized: "note.voice.transcribing", defaultValue: "Writing it down…") : String(localized: "story.extracting", defaultValue: "Reading what you said…"), strong: true) }
            }
        } else if model.fixedReply == nil {
            line(outcome, strong: true)
        }
    }

    private var outcome: String {
        if case .failed(let message) = model.saveState { return message }
        if let error = speech.error { return error }
        if model.readFailed { return String(localized: "checkin.talk.readFailed", defaultValue: "We couldn't read it just now. Your words are kept in your note.") }
        if !model.filled.isEmpty { return String(localized: "talk.noted", defaultValue: "Noted. Move a card if it isn't right.") }
        return String(localized: "talk.kept", defaultValue: "Your words are in your note. You can set the cards by hand.")
    }

    private func line(_ text: String, strong: Bool) -> some View {
        Text(text).font(FATypography.sans(15, strong ? .semibold : .regular, relativeTo: .callout)).foregroundStyle(strong ? theme.ink : theme.muted)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    private var cards: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    if let reply = model.fixedReply { CheckinFixedReply(reply: reply, theme: theme, onMessages: onMessages) }
                    ForEach(model.talkCards) { kind in
                        CheckinCard(model: model, kind: kind, dark: theme.dark, open: .constant(false), brief: true, slim: tight)
                            .id(kind.rawValue)
                            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
                .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.18), value: model.talkCards)
                // What the words set moves to its place; a finger's own moves stay direct.
                .animation(reduceMotion ? nil : .spring(duration: 0.7), value: model.filled)
            }
            .onChange(of: model.talkCards) { _, cards in
                guard let last = cards.last else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { proxy.scrollTo(last.rawValue, anchor: .bottom) }
            }
        }
    }

    // MARK: After

    private var ending: some View {
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                if !model.filled.isEmpty {
                    TalkButton(title: String(localized: "story.undo", defaultValue: "Undo"), theme: theme, main: false) { model.undoFill() }
                }
                if !model.talkCards.isEmpty, !model.needsAPerson {
                    TalkButton(title: String(localized: "talk.right", defaultValue: "That's right"), theme: theme, main: true, busy: finishing, action: onDone)
                }
            }
            TalkLink(title: String(localized: "talk.cards", defaultValue: "See every card"), theme: theme, action: onCards)
        }
        .disabled(finishing)
        .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 4)
        .background {
            LinearGradient(stops: [.init(color: theme.sheetBottom.opacity(0), location: 0), .init(color: theme.sheetBottom, location: 0.3)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
        }
        .transition(.opacity)
    }
}

/// What Orbi answers himself, in words written in advance, with the way to a person.
struct CheckinFixedReply: View {
    let reply: CoachReply
    let theme: HomeTheme
    let onMessages: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(reply.answer).font(FATypography.sans(18, relativeTo: .title3)).lineSpacing(4).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if reply.kind == .emergency {
                CoachActionButton(title: String(localized: "coach.call144", defaultValue: "Call 144"), symbol: "phone", look: .urgent) { call("144") }
                CoachActionButton(title: String(localized: "coach.call112", defaultValue: "Call 112"), symbol: "phone", look: .urgentSecond) { call("112") }
            } else {
                CoachActionButton(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner"), symbol: "message", action: onMessages)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .modifier(HomeGlass(theme: theme, radius: 26))
    }

    private func call(_ number: String) {
        if let url = URL(string: "tel:\(number)") { openURL(url) }
    }
}

struct TalkButton: View {
    let title: String
    let theme: HomeTheme
    let main: Bool
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group { if busy { ProgressView().tint(Color.white) } else { Text(title).font(FATypography.sans(17, .semibold, relativeTo: .body)).multilineTextAlignment(.center) } }
                .foregroundStyle(main ? Color.white : theme.ink)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background { if main { Capsule().fill(theme.button) } else { Capsule().fill(theme.chip) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct TalkLink: View {
    let title: String
    let theme: HomeTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(theme.green)
                .frame(minHeight: 44).padding(.horizontal, 12).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
