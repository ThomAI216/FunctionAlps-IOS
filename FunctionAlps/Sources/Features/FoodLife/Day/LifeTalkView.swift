import SwiftUI

/// "Tell me about an ordinary day": Orbi asks, the member talks or types, and the dial around Orbi fills in.
struct LifeTalkView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = LifeTalkModel()
    @State private var fixing: LifeTopic? = nil
    @State private var width: CGFloat = 330
    @FocusState private var writing: Bool

    var body: some View {
        FuelScene(title: title, look: .minerals) {
            if let flow = model.flow { hero(flow) }
        } sheet: {
            if let flow = model.flow { sheet(flow) } else { phase }
        }
        .task { await model.load(dependencies) }
        .task(id: model.flow?.turn) { await model.light() }
        .onChange(of: model.flow?.step) { _, _ in fixing = nil }
        .sensoryFeedback(.success, trigger: model.flow?.step == .saved)
        .onChange(of: writing) { _, focused in router.composing = focused }
        .onDisappear {
            router.composing = false
            model.leave()
        }
    }

    private var title: String { LifeTalkWords.title(model.flow?.step ?? .opening) }

    @ViewBuilder
    private var phase: some View {
        if case .failed(let message) = model.phase {
            FAErrorState(title: String(localized: "lifeWords.loadFailed", defaultValue: "Couldn't load your week"), message: message) {
                Task { await model.load(dependencies) }
            }
            .padding(.vertical, 24)
        } else {
            FALoadingState().padding(.vertical, 40)
        }
    }

    // MARK: Orbi inside the day

    private func hero(_ flow: LifeTalkFlow) -> some View {
        VStack(spacing: 14) {
            if let example = LifeTalkWords.example(flow.step), !model.listening {
                Text(example).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3)
                    .foregroundStyle(Color.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            dial(flow)
            Text(status).font(FATypography.sans(15, relativeTo: .subheadline)).frame(minHeight: 20)
                .accessibilityHidden(status.isEmpty)
            if asks(flow) { controls(flow) }
        }
        .padding(.top, 6)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { measured in
            if measured > 0 { width = measured }
        }
    }

    private func asks(_ flow: LifeTalkFlow) -> Bool {
        switch flow.step {
        case .opening, .question: return true
        case .summary, .saved: return false
        }
    }

    private func dial(_ flow: LifeTalkFlow) -> some View {
        let size: CGFloat = min(330, max(220, width))
        let talks = asks(flow)
        return ZStack {
            DayDial(day: flow.dial, size: size, selected: model.lit, center: talks ? .none : .sleep)
            if talks {
                // The button below says the same in words; Orbi is the bigger target for a finger.
                Button { model.microphone() } label: {
                    LifeTalkOrb(size: size * 0.42, listening: model.listening).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(model.waiting)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var status: String {
        if model.listening { return String(localized: "food.describe.listeningTitle", defaultValue: "I'm listening") }
        if model.dictation?.transcribing == true { return String(localized: "food.voice.transcribing", defaultValue: "Writing it down…") }
        if model.flow?.busy == true { return String(localized: "life.talk.filling", defaultValue: "Filling in your day…") }
        return model.dictation?.error ?? ""
    }

    private func controls(_ flow: LifeTalkFlow) -> some View {
        VStack(spacing: 10) {
            FuelButton(title: talkTitle, busy: model.waiting, onDeep: true) {
                writing = false
                model.microphone()
            }
            FuelFlow {
                if flow.step != .opening {
                    FuelChip(title: String(localized: "training.skip", defaultValue: "Skip"), onDeep: true) { model.react(.skipped) }
                }
                if flow.changed {
                    FuelChip(title: String(localized: "life.talk.enough", defaultValue: "That is all"), onDeep: true) { model.react(.finished) }
                }
            }
            .disabled(model.waiting)
        }
    }

    private var talkTitle: String {
        model.listening
            ? String(localized: "food.describe.stop", defaultValue: "Stop")
            : String(localized: "life.talk.talk", defaultValue: "Talk to Orbi")
    }

    // MARK: Under it

    @ViewBuilder
    private func sheet(_ flow: LifeTalkFlow) -> some View {
        if let refusal = flow.refusal { refused(refusal, flow) }
        if asks(flow) { field }
        if flow.changed, flow.step != .saved { said(flow) }
        switch flow.step {
        case .opening, .question: quiet
        case .summary: finish(flow)
        case .saved: after
        }
    }

    private func refused(_ why: LifeTalkFlow.Refusal, _ flow: LifeTalkFlow) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            LifeNoticeLine(text: LifeTalkWords.refusal(why), caution: true)
            FuelFlow {
                if why == .consent {
                    FuelChip(title: String(localized: "life.talk.openConsents", defaultValue: "Open my consents")) { router.push(.consents) }
                }
                if case .failed = why, asks(flow) {
                    FuelChip(title: String(localized: "action.retry", defaultValue: "Try again")) { Task { await model.sendTyped() } }
                }
                if asks(flow) {
                    FuelChip(title: String(localized: "life.talk.byHand", defaultValue: "Fill it in by hand")) { router.push(byHand(flow)) }
                }
            }
        }
    }

    /// The page where the open question can be answered without Orbi.
    private func byHand(_ flow: LifeTalkFlow) -> Route {
        switch flow.topic {
        case nil, .meals: return .foodLife(.day)
        case .sleep, .coffee: return .foodLife(.sleep)
        case .work, .kitchen: return .foodLife(.work)
        case .training: return .foodLife(.sport)
        case .household, .cooking: return .foodLife(.household)
        case .budget: return .foodLife(.budget)
        }
    }

    private var canSend: Bool { !model.waiting && !model.listening && !model.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var field: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(String(localized: "life.talk.type", defaultValue: "Or write it here"), text: $model.typed, axis: .vertical)
                .font(FATypography.sans(17, relativeTo: .body))
                .lineLimit(1...6)
                .focused($writing)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
            Button {
                writing = false
                Task { await model.sendTyped() }
            } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.white)
                    .frame(width: 48, height: 48)
                    .background(HomeTheme.day.button, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.35)
            .accessibilityLabel(String(localized: "messages.send", defaultValue: "Send message"))
        }
        .padding(.leading, 20)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(HomeTheme.day.green.opacity(0.18), lineWidth: 1).allowsHitTesting(false) }
    }

    private func said(_ flow: LifeTalkFlow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(String(localized: "life.talk.youSaid", defaultValue: "You said"))
            ForEach(flow.told, id: \.self) { topic in
                LifeTalkLine(topic: topic, flow: flow, open: fixing == topic, toggle: { fixing = fixing == topic ? nil : topic },
                             change: { model.react(.corrected(topic, $0)) }, again: { model.react(.again(topic)) })
            }
        }
    }

    private var quiet: some View {
        Text(String(localized: "life.talk.quiet", defaultValue: "Orbi is an AI. Your words are read once and not kept, and nothing is saved until you say so."))
            .font(FATypography.sans(14, relativeTo: .subheadline)).lineSpacing(3).foregroundStyle(HomeTheme.day.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func finish(_ flow: LifeTalkFlow) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if flow.changed {
                FuelButton(title: String(localized: "life.talk.save", defaultValue: "Save my week"), busy: flow.busy) { Task { await model.save() } }
            } else {
                LifeNoticeLine(text: String(localized: "life.talk.nothingNew", defaultValue: "Nothing changed. Your week is as it was."))
            }
            FuelChip(title: String(localized: "life.talk.more", defaultValue: "Say more")) { model.react(.more) }
                .disabled(flow.busy)
        }
    }

    private var after: some View {
        VStack(alignment: .leading, spacing: 12) {
            LifeNoticeLine(text: String(localized: "checkin.save.saved", defaultValue: "Saved"))
            LifeLinkRow(symbol: "clock", title: String(localized: "life.day.title", defaultValue: "Your 24 hours"), detail: String(localized: "life.talk.toDay", defaultValue: "Move any time by hand"), route: .foodLife(.day))
            LifeLinkRow(symbol: "calendar", title: String(localized: "home.week.title", defaultValue: "Your week"), detail: String(localized: "life.talk.toWeek", defaultValue: "Seven days next to each other"), route: .foodLife(.week))
            LifeLinkRow(symbol: "waveform.path", title: String(localized: "rhythm.title", defaultValue: "Your rhythm"), detail: String(localized: "life.talk.toRhythm", defaultValue: "Food that follows your training"), route: .foodLife(.rhythm))
        }
    }
}

/// Orbi with a slow ring while it listens.
private struct LifeTalkOrb: View {
    let size: CGFloat
    let listening: Bool
    @State private var wide = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if listening {
                Circle().fill(Color.white.opacity(0.16)).scaleEffect(wide ? 1.12 : 0.98)
                Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5)
            }
            FAOrbMark(size: size * 0.92, tone: .white)
        }
        .frame(width: size, height: size)
        .onChange(of: listening) { _, on in
            wide = false
            guard on, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { wide = true }
        }
    }
}
