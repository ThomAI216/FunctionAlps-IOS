import SwiftUI

/// The one check-in, wherever it is opened from: Home's ring, a signal, "Tell me", the routine's first line, a reminder. Cards in the
/// signals' own colours, closed until the member wants to say more, and no Save: every answer keeps itself.
struct CheckinPageView: View {
    /// Nil = by the clock.
    var slot: MomentSlot?
    var yesterday = false

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: CheckinPageModel?
    @State private var dictation: SpeechDictation?
    @State private var open: Set<SignalKind> = []
    @State private var revealed = false
    @State private var finishing = false
    @State private var finished = false
    /// The signal this page was opened from, and whether Orbi was asked to listen.
    @State private var card: SignalKind?
    @State private var listens = false

    private var route: Route { yesterday ? .checkinYesterday : slot.map { .checkin($0) } ?? .feel }
    private var theme: HomeTheme { HomeClock.hour() >= HomeLayout.eveningHour ? .night : .day }

    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.sheetTop, theme.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            if let model {
                switch model.phase {
                case .ready: page(model)
                case .loading: FALoadingState()
                case .failed:
                    FAErrorState(title: String(localized: "feel.error.title", defaultValue: "Couldn't open your check-in"),
                                 message: String(localized: "feel.error.message", defaultValue: "Check your connection and try again.")) { Task { await model.load() } }
                        .padding(20).background(FAColor.cream, in: RoundedRectangle(cornerRadius: 24, style: .continuous)).padding(20)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await start() }
        .onDisappear { leave() }
        .onChange(of: scenePhase) { _, phase in
            guard let model else { return }
            if phase != .active { Task { await model.flush() } } else if !yesterday, model.day != dependencies.checkins.today {
                // Left open past midnight: a new day starts a new check-in, once the old one is written.
                Task {
                    guard await model.flush() else { return }
                    self.model = nil
                    await start()
                }
            }
        }
    }

    private func start() async {
        guard model == nil else { return }
        // Taken at once, so a page that never opened leaves nothing for the next one.
        card = router.takeCheckinCard()
        listens = router.takeCheckinListening()
        let moment = slot ?? MomentSlot.current(hour: HomeClock.hour())
        let m = CheckinPageModel(kind: moment == .morning && !yesterday ? .morning : .daily, checkins: dependencies.checkins, gut: dependencies.gut, members: dependencies.members,
                                 auth: dependencies.auth, wearables: dependencies.wearables, yesterday: yesterday)
        model = m
        let meals = dependencies.meals
        let d = SpeechDictation(purpose: .answer, maxSeconds: SpeechDictation.storySeconds) { audio, mime in try await meals.transcribe(audio: audio, mimeType: mime) }
        d.onFinal = { words in Task { await m.hear(words) } }
        dictation = d
        await m.load()
    }

    // MARK: The page

    private func page(_ model: CheckinPageModel) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header(model)
                    if model.kind == .daily { EveningFollowupCard(slot: .evening, catchingUp: model.catchingUp).modifier(HomeWarmGround(on: theme.dark)) }
                    cards(model)
                    if model.kind == .morning { rest(model) }
                    CheckinNoteCard(model: model, theme: theme)
                    if model.missedYesterday { yesterdayRow }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 150)
            }
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .bottom) {
                CheckinDock(model: model, dictation: dictation, theme: theme, finishing: finishing) { done(model) }
            }
            .task { await arrive(model, proxy) }
            #if DEBUG
            .task { await frame(proxy) }
            #endif
        }
    }

    private func header(_ model: CheckinPageModel) -> some View {
        HStack(spacing: 12) {
            Button { router.pop() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.ink)
                    .frame(width: 44, height: 44).background(theme.chip, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "scores.back", defaultValue: "Back"))
            VStack(alignment: .leading, spacing: 2) {
                Text(title(model)).font(FATypography.display(26, relativeTo: .title)).foregroundStyle(theme.ink)
                    .lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                status(model)
            }
            Spacer(minLength: 0)
            ZStack {
                FeelingRing(values: model.values, theme: theme, size: 76)
                if let average = model.values.average {
                    Text(SignalText.average(average)).font(FATypography.sans(25, relativeTo: .title2)).monospacedDigit().tracking(-0.8).foregroundStyle(theme.ink)
                        .lineLimit(1).minimumScaleFactor(0.6).frame(width: 50)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.values.average.map(SignalText.average) ?? "")
            .accessibilityHidden(model.values.average == nil)
        }
    }

    private func title(_ model: CheckinPageModel) -> String {
        if model.catchingUp { return CheckinDayLabel.text(forDay: model.day) ?? model.day }
        return model.kind == .morning ? String(localized: "checkin.morning.greeting", defaultValue: "Good morning") : String(localized: "feel.title", defaultValue: "How do you feel?")
    }

    @ViewBuilder
    private func status(_ model: CheckinPageModel) -> some View {
        switch model.saveState {
        case .failed:
            Button { Task { await model.flush() } } label: {
                Text(String(localized: "checkin.save.retry", defaultValue: "Not saved yet. Tap to try again")).font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(theme.dark ? Color(hex: 0xF5B27A) : FAColor.danger)
                    .frame(minHeight: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        case .saved:
            Text(String(localized: "checkin.save.saved", defaultValue: "Saved")).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
        case .idle, .saving:
            Text(String(localized: "checkin.save.auto", defaultValue: "Saves as you go")).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
        }
    }

    @ViewBuilder
    private func cards(_ model: CheckinPageModel) -> some View {
        ForEach(CheckinSheet.cards(model.kind)) { kind in
            if model.kind == .morning, kind == .motivation {
                Text(String(localized: "checkin.morning.feel", defaultValue: "How do you feel about today?"))
                    .font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(theme.ink)
                    .padding(.top, 10).padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            card(model, kind)
        }
        if model.kind == .morning { CheckinInfluenceCard(model: model, theme: theme) }
    }

    @ViewBuilder
    private func rest(_ model: CheckinPageModel) -> some View {
        let answered = CheckinSheet.hidden(model.kind).contains { model.step($0) != nil }
        if revealed || answered {
            ForEach(CheckinSheet.hidden(model.kind)) { card(model, $0) }
        } else {
            Button { withAnimation(.easeInOut(duration: 0.3)) { revealed = true } } label: {
                Text(String(localized: "morning.reveal.title", defaultValue: "Reveal the rest of the day"))
                    .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(theme.green)
                    .frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func card(_ model: CheckinPageModel, _ kind: SignalKind) -> some View {
        let isOpen = Binding(get: { open.contains(kind) }, set: { if $0 { open.insert(kind) } else { open.remove(kind) } })
        Group {
            if kind == .sleep { CheckinSleepCard(model: model, dark: theme.dark, open: isOpen) } else { CheckinCard(model: model, kind: kind, dark: theme.dark, open: isOpen) }
        }
        .id(kind.rawValue)
    }

    private var yesterdayRow: some View {
        Button { router.push(.checkinYesterday) } label: {
            HStack(spacing: 12) {
                Text(String(localized: "morning.yesterday.prompt", defaultValue: "You didn’t do yesterday’s check-in. Do it now to keep your momentum?"))
                    .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.ink).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .modifier(HomeGlass(theme: theme, radius: 26))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id("showcase.yesterday")
    }

    // MARK: Coming and going

    /// Opened from one of Home's signals: straight to its card. From "Tell me": listening.
    private func arrive(_ model: CheckinPageModel, _ proxy: ScrollViewProxy) async {
        if let kind = card {
            card = nil
            revealed = true   // from a signal the whole check-in shows, every card of it (owner, 2026-12-22)
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeInOut(duration: 0.4)) { proxy.scrollTo(kind.rawValue, anchor: UnitPoint(x: 0.5, y: 0.2)) }
        }
        guard listens else { return }
        listens = false
        if let dictation, !dictation.listening { dictation.toggle() }
    }

    private func done(_ model: CheckinPageModel) {
        guard !finishing else { return }
        finishing = true
        Task {
            defer { finishing = false }
            guard await model.finish() else { return }   // the header says it is not saved; the answers stay
            guard model.checkedIn, !model.catchingUp else { finished = true; closed(model); router.pop(); return }
            finished = true
            closed(model)
            let notifications = dependencies.notifications
            Task { await notifications.askIfNeeded() }
            // The day is read again from these answers before the next page shows it.
            if model.kind == .morning { await dependencies.focus.load(recompute: true) }
            router.replaceCheckin(with: .todayFocus)
        }
    }

    /// Left without Done: what was moved is still kept.
    private func leave() {
        guard let model, !finished, !router.holds(route) else { return }
        finished = true
        let dictation = self.dictation
        if dictation?.listening == true { dictation?.toggle() }
        Task {
            // Left while talking: what was said is still written down and read before the last save.
            var quiet = 0
            while quiet < 2 {
                let busy = dictation?.listening == true || dictation?.transcribing == true || model.reading
                quiet = busy ? 0 : quiet + 1
                try? await Task.sleep(for: .milliseconds(200))
            }
            // Without a connection it keeps trying while the app lives, unless the check-in is opened again.
            for wait in [0, 5, 15, 30, 60, 120, 300] {
                try? await Task.sleep(for: .seconds(wait))
                if wait > 0, router.holds(route) { break }
                if await model.flush() { break }
            }
            closed(model)
            if model.checkedIn, model.kind == .morning { await dependencies.focus.load(recompute: true) }
        }
    }

    private func closed(_ model: CheckinPageModel) {
        router.homeChanges += 1
        guard model.checkedIn else { return }
        let notifications = dependencies.notifications
        notifications.momentDone(model.kind == .morning ? .morning : .evening, day: model.day)
    }
}

/// The member's own words for the care team: typed here, or said to Orbi. What they say also fills what is still open above.
private struct CheckinNoteCard: View {
    let model: CheckinPageModel
    let theme: HomeTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "story.more.title", defaultValue: "Anything else about today?"))
                .font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(theme.ink)
            TextField(String(localized: "checkin.note.orbi", defaultValue: "Type it here, or tap Orbi and say it"),
                      text: Binding(get: { model.sheet.note }, set: { next in model.edit { $0.note = next } }), axis: .vertical)
                .lineLimit(1...10)
                .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(theme.ink)
                .frame(minHeight: 44)
            if model.hasUnreadWords, !model.reading {
                Button { Task { await model.readNote() } } label: {
                    Text(String(localized: "story.fill", defaultValue: "Fill in the check-in from this")).font(FATypography.sans(14, .semibold, relativeTo: .callout)).foregroundStyle(theme.green)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 16)
        .modifier(HomeGlass(theme: theme, radius: 26))
        .id("showcase.note")
    }
}

#if DEBUG
extension CheckinPageView {
    /// Opens and frames what a screenshot is about (there is no finger in the simulator).
    private func frame(_ proxy: ScrollViewProxy) async {
        switch Showcase.screen {
        case .checkinMood: await show(.mood, proxy)
        case .checkinStool, .bristolChart: await show(.digestion, proxy)
        case .checkinSleep: open.insert(.sleep)
        case .checkinNote: try? await Task.sleep(for: .seconds(1.5)); proxy.scrollTo("showcase.note", anchor: .center)
        case .morningBottom:
            revealed = true
            try? await Task.sleep(for: .seconds(1.5)); proxy.scrollTo(SignalKind.digestion.rawValue, anchor: .center)
        case .morningYesterday: try? await Task.sleep(for: .seconds(1.5)); proxy.scrollTo("showcase.yesterday", anchor: .center)
        default: break
        }
    }

    private func show(_ kind: SignalKind, _ proxy: ScrollViewProxy) async {
        open.insert(kind)
        try? await Task.sleep(for: .seconds(1.5))
        proxy.scrollTo(kind.rawValue, anchor: .top)
    }
}

extension CheckinPageModel {
    /// The answers a "check-in in progress" screenshot shows.
    func showcase() {
        guard Showcase.isMorningShot else { return }
        edit(force: true) { sheet in
            sheet.setNight(bed: "23:10", wake: "06:40")
            sheet.setStep(.sleep, 8)
            sheet.setStep(.motivation, 8)
            sheet.setStep(.energy, 3)
        }
    }
}
#endif
