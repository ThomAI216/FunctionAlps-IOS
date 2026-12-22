import SwiftUI

/// "How do you feel?": the ring and five sliders. Nothing is required; the longer check-in is one tap away and keeps these answers.
struct FeelView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var model: FeelViewModel?
    /// Between the save and Today's focus opening (it is computed from the morning).
    @State private var opening = false

    private var theme: HomeTheme { HomeClock.hour() >= HomeLayout.eveningHour ? .night : .day }

    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.sheetTop, theme.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            if let model {
                if model.loaded { page(model) }
                else if model.loadFailed {
                    FAErrorState(title: String(localized: "feel.error.title", defaultValue: "Couldn't open your check-in"),
                                 message: String(localized: "feel.error.message", defaultValue: "Check your connection and try again.")) { Task { await model.load() } }
                        .padding(20).background(FAColor.cream, in: RoundedRectangle(cornerRadius: 24, style: .continuous)).padding(20)
                } else { FALoadingState() }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard model == nil else { return }
            let m = FeelViewModel(checkins: dependencies.checkins, gut: dependencies.gut, members: dependencies.members, auth: dependencies.auth, wearables: dependencies.wearables)
            model = m
            await m.load()
        }
    }

    private func page(_ model: FeelViewModel) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.ink)
                            .frame(width: 44, height: 44).background(theme.chip, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "scores.back", defaultValue: "Back"))
                    Text(String(localized: "feel.title", defaultValue: "How do you feel?"))
                        .font(FATypography.display(30, relativeTo: .largeTitle)).foregroundStyle(theme.ink)
                        .lineLimit(2).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                }
                ring(model)
                VStack(spacing: 6) {
                    ForEach(FeelingValues.order) { kind in
                        FeelSlider(kind: kind, value: model.values[kind], note: note(kind, model), theme: theme) { model.set(kind, $0) }
                    }
                }
                if model.asksPace { pace(model) }
                Button { finish(model, more: true) } label: {
                    Text(String(localized: "feel.more", defaultValue: "Want to tell us more?"))
                        .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(theme.green)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .overlay { Capsule().strokeBorder(theme.tint.opacity(0.4), lineWidth: 1.2) }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(busy(model))
                if let error = model.saveError { CheckinSaveErrorCard(error: error).background(FAColor.cream, in: RoundedRectangle(cornerRadius: 24, style: .continuous)) }
                Button { finish(model, more: false) } label: {
                    Group {
                        if busy(model) { ProgressView().tint(Color.white) }
                        else { Text(String(localized: "action.save", defaultValue: "Save")).font(FATypography.sans(17, .semibold, relativeTo: .body)) }
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(theme.button, in: Capsule())
                    .opacity(model.hasChanges ? 1 : 0.45)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(busy(model) || !model.hasChanges)
                .accessibilityLabel(String(localized: "action.save", defaultValue: "Save"))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, FASpacing.navBarClearance)
        }
    }

    private func busy(_ model: FeelViewModel) -> Bool { model.isSaving || opening }

    private func ring(_ model: FeelViewModel) -> some View {
        ZStack {
            FeelingRing(values: model.values, theme: theme, size: 136)
            if let average = model.values.average {
                VStack(spacing: 0) {
                    Text(SignalText.average(average)).font(FATypography.sans(40, relativeTo: .largeTitle)).monospacedDigit().tracking(-1)
                    Text(SignalText.feeling(average)).font(FATypography.sans(14, .semibold, relativeTo: .footnote))
                }
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: 92)
            } else {
                Text(String(localized: "feel.slideBelow", defaultValue: "Slide below"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .footnote)).multilineTextAlignment(.center).frame(width: 84)
            }
        }
        .foregroundStyle(theme.ink)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func pace(_ model: FeelViewModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "feel.pace.title", defaultValue: "How do you want to take on today?"))
                .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(theme.ink)
            HStack(spacing: 8) {
                ForEach(DayPace.allCases) { pace in
                    let on = model.pace == pace
                    Button { model.choose(pace) } label: {
                        Text(label(pace)).font(FATypography.sans(14, .semibold, relativeTo: .callout))
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .foregroundStyle(on ? Color.white : theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(on ? theme.button : theme.chip, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
        }
        .padding(.top, 4)
    }

    private func label(_ pace: DayPace) -> String {
        switch pace {
        case .gently: String(localized: "feel.pace.gently", defaultValue: "Gently")
        case .steady: String(localized: "feel.pace.steady", defaultValue: "Steady")
        case .full: String(localized: "feel.pace.full", defaultValue: "Full energy")
        }
    }

    private func note(_ kind: SignalKind, _ model: FeelViewModel) -> String? {
        guard kind == .sleep, let minutes = model.night?.durationMin, minutes > 0 else { return nil }
        return String(localized: "feel.sleep.watch", defaultValue: "\(minutes / 60)h \(minutes % 60)m in bed, from your device")
    }

    /// Saves what was moved; `more` then opens the full check-in on these same answers, ready to change.
    private func finish(_ model: FeelViewModel, more: Bool) {
        Task {
            let checkedIn = model.countsAsCheckin
            guard await model.save() else { return }
            if checkedIn {
                let notifications = dependencies.notifications
                notifications.momentDone(model.slot, day: dependencies.checkins.today)
                Task { await notifications.askIfNeeded() }
            }
            if more {
                router.pendingCheckinEdit = true
                router.replaceCheckin(with: .checkin(model.slot))
            } else if model.slot == .morning, checkedIn {
                opening = true
                await dependencies.focus.load(recompute: true)
                opening = false
                router.replaceCheckin(with: .todayFocus)
            } else {
                dismiss()
            }
        }
    }
}

/// One signal's slider, 1 to 10. Grey until it is moved; then its colour and its word follow the value.
struct FeelSlider: View {
    let kind: SignalKind
    let value: Int?
    let note: String?
    let theme: HomeTheme
    let onChange: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(SignalText.title(kind)).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(theme.ink)
                if let note { Text(note).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(theme.muted) }
                Spacer(minLength: 4)
                Text(word).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(value == nil ? theme.muted : theme.ink2)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            track
        }
        .frame(minHeight: 53)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SignalText.title(kind))
        .accessibilityValue(value.map { "\($0), \(word)" } ?? String(localized: "marker.none", defaultValue: "not recorded"))
        .accessibilityAdjustableAction { direction in
            let now = value ?? 5
            switch direction {
            case .increment: onChange(min(10, now + 1))
            case .decrement: onChange(max(1, now - 1))
            @unknown default: break
            }
        }
    }

    private var word: String { value.map { SignalText.word(kind, $0) } ?? String(localized: "feel.slide", defaultValue: "Slide") }

    private var track: some View {
        GeometryReader { geo in
            let thumb: CGFloat = 28
            let run: CGFloat = max(1, geo.size.width - thumb)
            let x: CGFloat = CGFloat((value ?? 5) - 1) / 9 * run
            let tone = theme.tone(kind, value ?? 5)
            ZStack(alignment: .leading) {
                Capsule().fill(theme.tint.opacity(0.14)).frame(height: 8)
                if value != nil {
                    Capsule().fill(LinearGradient(colors: [tone.from, tone.to], startPoint: .leading, endPoint: .trailing))
                        .frame(width: x + thumb / 2, height: 8)
                }
                Circle().fill(Color.white)
                    .overlay { Circle().strokeBorder(value == nil ? theme.muted.opacity(0.5) : tone.to, lineWidth: 3) }
                    .frame(width: thumb, height: thumb)
                    .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                    .offset(x: x)
            }
            .frame(height: 32)
            .contentShape(Rectangle())
            // A small distance first, so a vertical scroll that starts on a slider scrolls the page.
            .gesture(
                DragGesture(minimumDistance: 8).onChanged { g in
                    if value != nil || abs(g.translation.width) > abs(g.translation.height) { move(g.location.x, run: run, thumb: thumb) }
                }
            )
            .simultaneousGesture(SpatialTapGesture().onEnded { move($0.location.x, run: run, thumb: thumb) })
        }
        .frame(height: 32)
    }

    private func move(_ x: CGFloat, run: CGFloat, thumb: CGFloat) {
        let fraction = Double((x - thumb / 2) / run)
        let next = min(10, max(1, Int((fraction * 9).rounded()) + 1))
        guard next != value else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        onChange(next)
    }
}
