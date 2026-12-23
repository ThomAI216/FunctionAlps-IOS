import SwiftUI

/// "Your 24 hours": each kind of time as a line of ticks, then the presets that go into the member's day. Saving goes through the
/// same draft as the 24 hours page.
struct HubDayCard: View {
    let day: DialDay
    /// Today's weekday: what is added goes into that day of the usual week.
    let weekday: Int
    let model: LifeEditModel

    private enum Repeating { case none, item, day }

    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var preset: DayPreset = .walk
    @State private var sport: LifeTraining.Kind = .strength
    @State private var minute = DayAdd.nextQuarter(HomeClock.minuteOfDay())
    @State private var minutes = DayPreset.walk.usualMinutes
    @State private var added: DayAddition?
    @State private var repeating: Repeating = .none
    @State private var chosen: Set<Int> = []
    @State private var full = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "life.day.title", defaultValue: "Your 24 hours")).font(FATypography.display(27, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            shares
            Rectangle().fill(Color.white.opacity(0.22)).frame(height: 1).accessibilityHidden(true)
            if let added { done(added) } else { form }
            if let error = model.saveError { Text(error).font(FATypography.sans(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true) }
            FuelFlow {
                HubPill(title: String(localized: "hub.repeatDay", defaultValue: "Repeat this day"), on: repeating == .day) { toggle(.day) }
                HubPill(title: String(localized: "hub.templates", defaultValue: "Templates")) { router.push(.foodLife(.templates)) }
            }
            if repeating == .day { repeater }
        }
        .fuelGroundCard(.targets)
        .sensoryFeedback(.success, trigger: model.saves)
    }

    // MARK: The lines

    private var shares: some View {
        VStack(spacing: 10) {
            ForEach(DayShare.all(day)) { share in
                HStack(spacing: 12) {
                    Text(share.kind.title).font(FATypography.sans(15, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 92, alignment: .leading)
                    HubTicks(share: share.share, tint: share.kind.tint).frame(height: 20)
                    Text(share.amount).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 58, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Adding

    private var item: DayAddition { DayAddition(preset: preset, sport: sport, minute: minute, minutes: minutes) }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 3), spacing: 8) {
                ForEach(DayPreset.allCases) { kind in presetButton(kind) }
            }
            if preset == .sport {
                FuelFlow {
                    ForEach(LifeTraining.Kind.allCases.filter { $0 != .walk }, id: \.self) { kind in
                        HubPill(title: DayWords.sport(kind), on: sport == kind) { sport = kind }
                    }
                }
            }
            wheels
            if full {
                Text(String(localized: "hub.add.full", defaultValue: "This day is full. Take something off first, on the 24 hours page."))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
            }
            FuelButton(title: String(localized: "hub.add", defaultValue: "Add to my day"), busy: model.saving, onDeep: true) { add() }
        }
    }

    private func presetButton(_ kind: DayPreset) -> some View {
        let on = preset == kind
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button {
            preset = kind
            minutes = kind.usualMinutes
            full = false
        } label: {
            VStack(spacing: 6) {
                Image(systemName: kind.symbol).font(.system(size: 18)).accessibilityHidden(true)
                Text(kind.title).font(FATypography.sans(13, on ? .semibold : .regular, relativeTo: .footnote))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 76)
            .background(kind.tint.opacity(on ? 0.8 : 0.34), in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(on ? 0.95 : 0.22), lineWidth: on ? 2 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var wheels: some View {
        HStack(spacing: 6) {
            Picker(String(localized: "hub.wheel.time", defaultValue: "Time"), selection: $minute) {
                ForEach(Array(stride(from: 0, to: DialClock.day, by: DialClock.step)), id: \.self) { Text(DialClock.text($0)).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .frame(height: 130)
            .clipped()
            Picker(String(localized: "hub.wheel.length", defaultValue: "Length"), selection: $minutes) {
                ForEach(preset.lengths, id: \.self) { Text(DialWords.duration($0)).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .frame(height: 130)
            .clipped()
        }
        .environment(\.colorScheme, .dark)
    }

    private func add() {
        let next = item
        let today = model.draft.day(weekday: weekday)
        guard next.fits(today) else {
            full = true
            return
        }
        model.edit { life in life = DayAdd.add(next, on: [weekday], in: life) }
        Task {
            if await model.save() {
                added = next
                repeating = .none
            }
        }
    }

    // MARK: Added

    private func done(_ addition: DayAddition) -> some View {
        let name = addition.preset == .sport ? DayWords.sport(addition.sport) : addition.preset.title
        let time = DialClock.text(addition.minute)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(HomeTheme.day.ink)
                    .frame(width: 32, height: 32).background(Color.white, in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(name), \(time)").font(FATypography.display(22, relativeTo: .title3))
                    Text(String(localized: "hub.added", defaultValue: "Added to your usual \(DayWords.weekday(weekday))"))
                        .font(FATypography.sans(15, relativeTo: .callout))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            FuelFlow {
                HubPill(title: String(localized: "hub.repeat", defaultValue: "Repeat"), on: repeating == .item) { toggle(.item) }
                HubPill(title: String(localized: "hub.action", defaultValue: "Make it an action")) { router.push(.actionBank) }
            }
            if repeating == .item { repeater }
            FuelButton(title: String(localized: "hub.add.more", defaultValue: "Add something else"), onDeep: true) {
                added = nil
                repeating = .none
            }
        }
    }

    // MARK: Repeating

    private func toggle(_ what: Repeating) {
        repeating = repeating == what ? .none : what
        chosen = [weekday]
    }

    private var repeater: some View {
        VStack(alignment: .leading, spacing: 12) {
            HubWeekdays(chosen: $chosen)
            FuelButton(title: String(localized: "hub.repeat.save", defaultValue: "Repeat on these days"), busy: model.saving, onDeep: true) { repeatIt() }
                .disabled(chosen.subtracting([weekday]).isEmpty)
        }
    }

    private func repeatIt() {
        let days = chosen.sorted(), today = weekday, what = repeating, item = added
        model.edit { life in
            switch what {
            case .item: if let item { life = DayAdd.add(item, on: days, in: life) }
            case .day: life = DayAdd.copy(today, to: days, in: life)
            case .none: break
            }
        }
        Task { if await model.save() { repeating = .none } }
    }
}

/// A line of fine ticks, the first ones lit.
struct HubTicks: View {
    let share: Double
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let count = max(8, Int((size.width / 4.6).rounded()))
            let step: Double = Double(size.width) / Double(count)
            let lit = share > 0 ? max(1, Int((share * Double(count)).rounded())) : 0
            for i in 0..<count {
                let on = i < lit
                let height: Double = Double(size.height) * (on ? 0.7 + 0.3 * abs(sin(Double(i) * 0.55)) : 0.3)
                let x = CGFloat((Double(i) + 0.5) * step)
                var path = Path()
                path.move(to: CGPoint(x: x, y: (size.height - CGFloat(height)) / 2))
                path.addLine(to: CGPoint(x: x, y: (size.height + CGFloat(height)) / 2))
                context.stroke(path, with: .color(on ? tint : Color.white.opacity(0.25)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
