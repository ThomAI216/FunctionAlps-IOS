import SwiftUI

/// "Bedtime sets the evening": wake and bed for work days and free days, then the four times of the evening the server
/// works back from bedtime. The times under the dial are never worked out in the app.
struct LifeSleepView: View {
    private enum Nights: Hashable { case work, free }

    @Environment(AppDependencies.self) private var dependencies
    @State private var model = LifeEditModel(parts: [.sleep, .coffee], previews: true)
    @State private var group: Nights = .work
    /// What a connected watch usually sees. Nil without one, or with too few nights.
    @State private var watch: String?

    private var life: FoodLife { model.draft }
    private var groups: LifeDayGroups { LifeDayGroups(life) }
    private var weekdays: [Int] {
        let own = group == .work ? groups.work : groups.free
        return own.isEmpty ? groups.work : own
    }
    private var shown: LifeDay { life.day(weekday: weekdays.first ?? 1) }

    var body: some View {
        FuelScene(title: String(localized: "lifeSleep.title", defaultValue: "Bedtime sets the evening"), look: .night) {
            if model.phase == .ready { hero }
        } sheet: {
            if model.phase == .ready {
                evening
                notes
                coffee
                shortNight
                LifeSaveBar(title: String(localized: "lifeSleep.save", defaultValue: "Save my evening"), model: model)
            } else {
                LifePhaseView(phase: model.phase) { Task { await model.load(dependencies) } }
            }
        }
        .task { await model.load(dependencies) }
        .task { watch = await dependencies.wearables.typicalBedtime() }
    }

    // MARK: The night

    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !groups.free.isEmpty { chooser }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    FuelNumber(value: shown.sleep, size: 72)
                    Text(String(localized: "lifeSleep.lightsOut", defaultValue: "lights out")).font(FATypography.sans(16, relativeTo: .body))
                }
                Spacer(minLength: 0)
                DayDial(day: DialDay(shown), size: 116).allowsHitTesting(false).accessibilityHidden(true)
            }
            bedSlider
            suggestion
            wake
            LifeSourceLine(text: model.source("sleep"), onDeep: true)
        }
        .padding(.top, 6)
    }

    private var chooser: some View {
        FuelFlow {
            FuelChip(title: title(.work), on: group == .work, onDeep: true) { group = .work }
            FuelChip(title: title(.free), on: group == .free, onDeep: true) { group = .free }
        }
    }

    private func title(_ which: Nights) -> String {
        switch which {
        case .work:
            groups.known ? String(localized: "lifeSleep.workDays", defaultValue: "Work days") : String(localized: "lifeSleep.week", defaultValue: "In the week")
        case .free:
            groups.known ? String(localized: "lifeSleep.freeDays", defaultValue: "Free days") : String(localized: "lifeSleep.weekend", defaultValue: "At the weekend")
        }
    }

    /// 20:00 to 04:00, as minutes that go on past midnight.
    private var bedSlider: some View {
        let minutes: Int = RhythmClock.minutes(shown.sleep) ?? 23 * 60
        let along: Int = minutes < 12 * 60 ? minutes + RhythmClock.day : minutes
        return LifeSlider(label: String(localized: "sleep.bedtime", defaultValue: "Bedtime"), value: Double(along), range: 1200...1680, step: 15,
                          spoken: shown.sleep, low: "20:00", high: "04:00") { value in
            setSleep(RhythmClock.text(Int(value.rounded())))
        }
    }

    /// The member's own once it was saved, answered elsewhere, or moved just now.
    private var ownBedtime: Bool { model.isStored || model.dirty || dependencies.foodLife.read?.fromAnswers.contains("sleep") == true }

    @ViewBuilder
    private var suggestion: some View {
        if let time = BedtimeSuggestion.time(watch: watch, shown: shown.sleep, own: ownBedtime) {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "lifeSleep.watch", defaultValue: "Your watch usually sees you asleep around \(time)."))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
                FuelChip(title: String(localized: "lifeSleep.watch.use", defaultValue: "Use it"), onDeep: true) { setSleep(time) }
            }
            .padding(.vertical, 4)
        }
    }

    private var wake: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "sleep.wake", defaultValue: "Wake")).font(FATypography.sans(17, relativeTo: .body))
                Text(DayWords.weekdays(weekdays)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.85))
            }
            Spacer(minLength: 8)
            FuelStepper(label: String(localized: "sleep.wake", defaultValue: "Wake"), value: shown.wake, onDeep: true, less: { setWake(-15) }, more: { setWake(15) })
        }
    }

    private func setSleep(_ time: String) {
        guard time != shown.sleep else { return }
        let days = weekdays
        model.edit { life in life.editDays(days) { $0.sleep = time } }
    }

    private func setWake(_ delta: Int) {
        let days = weekdays, time = RhythmClock.shift(shown.wake, by: delta)
        model.edit { life in life.editDays(days) { $0.wake = time } }
    }

    // MARK: The evening

    private var worked: FoodDay? { weekdays.lazy.compactMap { model.day(weekday: $0) }.first }

    @ViewBuilder
    private var evening: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let day = worked {
                line(day.limits.lastCoffee, String(localized: "lifeSleep.coffee", defaultValue: "Last coffee"), before: day.sleep)
                line(day.limits.dinnerBy, String(localized: "lifeSleep.dinner", defaultValue: "Dinner is finished"), before: day.sleep)
                line(day.limits.lightsLow, String(localized: "lifeSleep.lights", defaultValue: "Lights low, screens off"), before: day.sleep)
                LifeFigureRow(figure: day.sleep, title: String(localized: "bank.pillar.sleep", defaultValue: "Sleep"), detail: nightLength(day))
            } else if model.previewing {
                FALoadingState().padding(.vertical, 24)
            }
            if model.previewFailed { LifePreviewFailed { model.askPreview(after: .zero) } }
        }
        .opacity(model.previewing && worked != nil ? 0.55 : 1)
        .animation(.easeOut(duration: 0.2), value: model.previewing)
    }

    private func line(_ time: String, _ title: String, before bed: String) -> some View {
        var detail: String?
        if let span = RhythmClock.span(from: time, to: bed), span > 0 {
            detail = String(localized: "lifeSleep.beforeBed", defaultValue: "\(DialWords.duration(span)) before bed")
        }
        return LifeFigureRow(figure: time, title: title, detail: detail)
    }

    private func nightLength(_ day: FoodDay) -> String? {
        guard let span = RhythmClock.span(from: day.sleep, to: day.wake) else { return nil }
        return String(localized: "lifeSleep.inBed", defaultValue: "\(DialWords.duration(span)), until \(day.wake)")
    }

    // MARK: When the evening is tight

    private static let eveningCodes: Set<String> = ["dinner_moved", "dinner_late_light", "coffee_early"]

    /// The server's own remarks on these days, each once, with the days they are about.
    private var remarks: [(text: String, days: [Int])] {
        var found: [(text: String, days: [Int])] = []
        for weekday in weekdays {
            guard let day = model.day(weekday: weekday) else { continue }
            for note in day.notes where Self.eveningCodes.contains(note.code) {
                guard let text = FoodDayCopy.text(note) else { continue }
                if let index = found.firstIndex(where: { $0.text == text }) { found[index].days.append(weekday) } else { found.append((text: text, days: [weekday])) }
            }
        }
        return found
    }

    @ViewBuilder
    private var notes: some View {
        let list = remarks
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(String(localized: "lifeSleep.tight", defaultValue: "Good to know for some evenings"))
                ForEach(list, id: \.text) { remark in
                    VStack(alignment: .leading, spacing: 3) {
                        LifeNoticeLine(text: remark.text)
                        Text(DayWords.weekdays(remark.days)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                            .padding(.leading, 18)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: Coffee

    private var coffee: some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelHeading(String(localized: "lifeSleep.yourCoffee", defaultValue: "Your coffee"))
            if let time = life.lastCoffee {
                let label = String(localized: "lifeSleep.usualCoffee", defaultValue: "Usually the last one at")
                LifeSettingRow(title: label) {
                    FuelStepper(label: label, value: time, less: { moveCoffee(-15) }, more: { moveCoffee(15) })
                }
                quiet(String(localized: "lifeSleep.noCoffee", defaultValue: "I don't drink coffee")) { model.edit { $0.lastCoffee = nil } }
            } else {
                quiet(String(localized: "lifeSleep.addCoffee", defaultValue: "Say when you usually have the last one")) { model.edit { $0.lastCoffee = "14:00" } }
            }
        }
    }

    private func moveCoffee(_ delta: Int) {
        model.edit { life in life.lastCoffee = life.lastCoffee.map { RhythmClock.shift($0, by: delta) } }
    }

    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var shortNight: some View {
        VStack(alignment: .leading, spacing: 6) {
            FuelHeading(String(localized: "lifeSleep.shortNight", defaultValue: "After a short night"))
            Text(String(localized: "lifeSleep.shortNight.body", defaultValue: "The next day gets easier, never stricter."))
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
            LifeLinkRow(symbol: "moon.zzz", title: String(localized: "lifeSleep.different", defaultValue: "Slept badly?"),
                        detail: String(localized: "lifeSleep.different.sub", defaultValue: "Tell me, and I change today"), route: .foodLife(.different))
        }
    }
}
