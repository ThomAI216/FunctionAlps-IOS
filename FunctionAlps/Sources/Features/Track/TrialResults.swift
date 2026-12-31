import SwiftUI

/// Day 7: the week in the ring, how many days one was there, and the practice's summary once it is approved.
struct TrialWeek: View {
    let face: TrialDayFace
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let values = week
        VStack(alignment: .leading, spacing: 16) {
            if let average = values.average {
                FeelingRing(values: values, theme: .night, onPhoto: true, size: 230)
                    .overlay {
                        VStack(spacing: 0) {
                            Text(average.formatted(.number.precision(.fractionLength(1)))).font(.system(size: 54, weight: .light)).monospacedDigit()
                            Text(String(localized: "trial.week.yours", defaultValue: "your week")).font(FATypography.sans(15, relativeTo: .footnote))
                        }
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(localized: "trial.week.yours", defaultValue: "your week"))
                    .accessibilityValue(average.formatted(.number.precision(.fractionLength(1))))
            }
            let there = daysThere
            if there > 0 {
                Text(String(localized: "trial.week.days", defaultValue: "You showed up \(there) days out of 7."))
                    .font(FATypography.display(30, relativeTo: .title)).fixedSize(horizontal: false, vertical: true)
            }
            if dependencies.track.summary != nil {
                NavigationLink(value: Route.trackSummary) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(String(localized: "trial.week.approved", defaultValue: "Read and approved by your practice")).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.84))
                            Text(String(localized: "track.summary.title", defaultValue: "Your first week")).font(FATypography.display(22, relativeTo: .title3))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                    }
                    .modifier(TrialPane())
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            } else {
                Text(String(localized: "track.summary.empty.message", defaultValue: "It appears here once your practitioner has reviewed it."))
                    .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(Color.white.opacity(0.86))
                    .fixedSize(horizontal: false, vertical: true)
                    .modifier(TrialPane())
            }
        }
        .task { await dependencies.trends.loadIfNeeded() }
        .task { await dependencies.track.loadSummary() }
    }

    private var week: FeelingValues {
        var out = FeelingValues()
        guard let all = dependencies.trends.values(.week) else { return out }
        for (signal, days) in all {
            let known = days.compactMap { $0 }
            if !known.isEmpty { out[signal.kind] = FeelingValues.step(Int((known.reduce(0, +) / Double(known.count)).rounded())) }
        }
        return out
    }

    /// A check-in, a meal or a tick makes a day.
    private var daysThere: Int {
        let track = dependencies.track, days = dependencies.trialDays
        guard let current = track.status?.day else { return 0 }
        let today = ISO8601.dayString(Date(), calendar: .current)
        return (1...7).filter { day in
            let date = TrialLogic.date(of: day, current: current, today: today)
            return day <= current && (days.checkins.contains(date) || days.meals.contains(date) || track.activity.contains { $0.day == day })
        }.count
    }
}

/// Day 14: the first three days beside the last three, signal by signal, in the member's own answers. No score of ours.
struct TrialChanges: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let changes = dependencies.track.status.flatMap { status in dependencies.trends.values(.month).map { TrialLogic.changes($0, current: status.day) } }
        VStack(alignment: .leading, spacing: 14) {
            if let changes, !changes.isEmpty {
                Text(String(localized: "trial.change.line", defaultValue: "Your first three days next to your last three."))
                    .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.88))
                ForEach(changes) { row($0) }
            } else if changes != nil {
                Text(String(localized: "trial.change.none", defaultValue: "There are not enough check-ins yet to compare your first days with your last ones."))
                    .font(FATypography.sans(16, relativeTo: .body)).modifier(TrialPane())
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 6)
        .task { await dependencies.trends.loadIfNeeded() }
    }

    private func name(_ signal: TrendSignal) -> String { signal == .stress ? String(localized: "marker.calm", defaultValue: "Calmness") : signal.title }

    private func row(_ change: TrialLogic.Change) -> some View {
        let number: (Double) -> String = { $0.formatted(.number.precision(.fractionLength(1))) }
        let tone = Color(SignalPalette.line(change.signal.kind, score: 8, light: true).to)
        return HStack(spacing: 14) {
            Text(name(change.signal)).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 104, alignment: .leading)
            GeometryReader { geo in
                let x: (Double) -> CGFloat = { 10 + CGFloat(max(0, min(10, $0)) / 10) * (geo.size.width - 20) }
                let y = geo.size.height - 12, from = x(change.before), to = x(change.after)
                Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: geo.size.width, y: y)) }.stroke(Color.white.opacity(0.2), lineWidth: 1)
                Path { $0.move(to: CGPoint(x: from, y: y)); $0.addLine(to: CGPoint(x: to, y: y)) }.stroke(tone, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                Circle().fill(Color.white.opacity(0.6)).frame(width: 10, height: 10).position(x: from, y: y)
                Circle().fill(tone).frame(width: 18, height: 18).position(x: to, y: y)
                Text(number(change.after)).font(FATypography.sans(14, .semibold, relativeTo: .footnote)).position(x: to, y: y - 21)
                // Too close to stand side by side, the first figure steps away from the second.
                let apart = abs(to - from) > 34 ? from : max(12, to + (from <= to ? -34 : 34))
                if number(change.before) != number(change.after) {
                    Text(number(change.before)).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.75).position(x: min(apart, geo.size.width - 12), y: y - 21)
                }
            }
            .frame(height: 48)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name(change.signal))
        .accessibilityValue(String(localized: "trial.change.spoken", defaultValue: "From \(number(change.before)) to \(number(change.after)) out of 10"))
    }
}

/// Day 13: the actions of the two weeks with how often each was done; the ones chosen go into the member's own plan and stay after the trial.
struct TrialKeep: View {
    let day: Int
    @Environment(AppDependencies.self) private var dependencies
    @State private var chosen: Set<String> = []
    @State private var saving = false
    @State private var failed = false

    var body: some View {
        let track = dependencies.track
        let list = TrialLogic.kept(days: track.days, through: track.status?.day ?? day, activity: track.activity)
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "trial.keep.title", defaultValue: "What do you want to keep?")).font(FATypography.display(30, relativeTo: .title)).accessibilityAddTraits(.isHeader)
            Text(String(localized: "trial.keep.line", defaultValue: "Three is plenty. They stay in your day after the trial."))
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.88)).padding(.top, 4).padding(.bottom, 10)
            ForEach(list) { row($0) }
            if failed {
                Text(String(localized: "trial.keep.failed", defaultValue: "It could not be saved just now. Try again in a moment."))
                    .font(FATypography.sans(15, relativeTo: .callout)).padding(.top, 10)
            }
            FuelButton(title: String(localized: "trial.keep.save", defaultValue: "Keep these"), busy: saving, onDeep: true) { save(list) }
                .disabled(fresh(list).isEmpty || saving)
                .opacity(fresh(list).isEmpty ? 0.5 : 1)
                .padding(.top, 16)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 6)
    }

    private func isMine(_ item: TrialLogic.Kept) -> Bool { dependencies.habits.plan?.habits.contains { $0.habitBankId == item.action.habitBankId } == true }
    private func fresh(_ list: [TrialLogic.Kept]) -> [TrialLogic.Kept] { list.filter { chosen.contains($0.id) && !isMine($0) } }

    private func row(_ item: TrialLogic.Kept) -> some View {
        let track = dependencies.track
        let title = TrackLogic.actionTitle(item.action, card: item.action.habitBankId.flatMap { track.cards[$0] }, locale: track.locale)
        let mine = isMine(item), on = mine || chosen.contains(item.id)
        return Button {
            if chosen.remove(item.id) == nil { chosen.insert(item.id) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(FATypography.sans(17, .medium, relativeTo: .body))
                    Text(mine ? String(localized: "signal.about.added", defaultValue: "In your day") : String(localized: "trial.keep.count", defaultValue: "Done \(item.done) of \(item.of) days"))
                        .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.82))
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                TrialMark(done: on, tones: .gold, size: 30)
            }
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1).accessibilityHidden(true) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(mine)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func slot(_ moment: DayMoment) -> HabitSlot {
        switch moment {
        case .morning: .morning
        case .midday, .afternoon: .midday
        case .evening: .evening
        }
    }

    private func save(_ list: [TrialLogic.Kept]) {
        let items = fresh(list)
        saving = true
        failed = false
        Task {
            for item in items {
                guard let id = item.action.habitBankId, let card = dependencies.track.cards[id] else { continue }
                if await !dependencies.habits.add(card: card, slot: slot(item.action.dayMoment)) { failed = true }
            }
            if !failed {
                await dependencies.track.markDone(key: "plan.keep", day: day)
                chosen = []
            }
            saving = false
        }
    }
}
