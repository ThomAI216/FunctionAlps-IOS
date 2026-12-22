import SwiftUI

/// "What changed today?": one choice, one detail, and the server changes the rest of today only.
struct LifeDifferentView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var model = LifeDifferentModel()
    @State private var moving = false

    var body: some View {
        OrbiAskPage(title: title, subtitle: subtitle) {
            switch model.phase {
            case .loading: FALoadingState().padding(.vertical, 40)
            case .failed(let message):
                FAErrorState(title: String(localized: "life.different.loadFailed", defaultValue: "Couldn't load your day"), message: message) {
                    Task { await model.load(dependencies) }
                }
                .padding(.vertical, 24)
            case .ready:
                if let day = model.day, let change = model.active { changed(day, change) } else { ask }
            }
        }
        .task { await model.load(dependencies) }
        .fullScreenCover(isPresented: $moving) {
            if let day = model.day { LifeDayOnceView(day: LifeDayEdit.editable(day), model: model) }
        }
        .sensoryFeedback(.success, trigger: model.saves)
    }

    private var title: String {
        guard let change = model.active else { return String(localized: "life.different.title", defaultValue: "What changed today?") }
        return change.kind == .custom ? String(localized: "life.different.is", defaultValue: "Today is different") : DayWords.change(change.kind)
    }

    private var subtitle: String {
        model.active == nil
            ? String(localized: "life.different.subtitle", defaultValue: "Tell me once. I change the rest of the day, and nothing you already ate counts against you.")
            : String(localized: "life.different.only", defaultValue: "Only today changes. Tomorrow is your usual day again.")
    }

    // MARK: The choice

    @ViewBuilder
    private var ask: some View {
        FuelFlow {
            ForEach(DayChange.Kind.allCases, id: \.self) { kind in
                FuelChip(title: DayWords.change(kind), on: model.kind == kind) { model.choose(kind) }
            }
        }
        if let kind = model.kind {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(LifeDifferentWords.heading(kind))
                Text(LifeDifferentWords.line(kind)).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).foregroundStyle(HomeTheme.day.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                detail(kind)
            }
        }
        if let error = model.error { LifeNoticeLine(text: error, caution: true) }
        VStack(spacing: 8) {
            if let kind = model.kind {
                if kind == .custom {
                    FuelButton(title: String(localized: "life.different.openDial", defaultValue: "Open the dial")) { moving = true }
                } else {
                    FuelButton(title: String(localized: "life.different.save", defaultValue: "Change my day"), busy: model.busy) { Task { await model.send() } }
                }
            }
            Button { dismiss() } label: {
                Text(String(localized: "life.different.leave", defaultValue: "Leave it")).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                    .foregroundStyle(HomeTheme.day.green)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func detail(_ kind: DayChange.Kind) -> some View {
        switch kind {
        case .lateMeeting: time(String(localized: "life.different.until", defaultValue: "Until when?"))
        case .eatingOut: time(String(localized: "life.different.when", defaultValue: "At what time?"))
        case .guests:
            let name = String(localized: "life.different.people", defaultValue: "How many at the table?")
            LifeSettingRow(title: name) {
                FuelStepper(label: name, value: String(model.people), canLess: model.people > 2, canMore: model.people < 30, less: { model.people -= 1 }, more: { model.people += 1 })
            }
        case .sleptBadly, .noTime, .travelling, .custom: EmptyView()
        }
    }

    private func time(_ name: String) -> some View {
        LifeSettingRow(title: name) {
            FuelStepper(label: name, value: DialClock.text(model.minute), less: { model.minute = DialClock.wrap(model.minute - DialClock.step) }, more: { model.minute = DialClock.wrap(model.minute + DialClock.step) })
        }
    }

    // MARK: What it did

    @ViewBuilder
    private func changed(_ day: FoodDay, _ change: DayChange) -> some View {
        dial(day)
        VStack(alignment: .leading, spacing: 14) {
            ForEach(day.meals.filter { $0.movedFrom != nil }) { meal in
                LifeFigureRow(figure: meal.at, title: DayWords.meal(meal.slot), detail: meal.movedFrom.map { String(localized: "life.different.usually", defaultValue: "Usually \($0)") })
            }
            if change.kind == .sleptBadly {
                LifeFigureRow(figure: day.limits.lastCoffee, title: String(localized: "life.day.lastCoffee", defaultValue: "Last coffee"))
            }
            ForEach(LifeNotes.lines(day.notes), id: \.self) { LifeNoticeLine(text: $0) }
        }
        next(change.kind)
        if let error = model.error { LifeNoticeLine(text: error, caution: true) }
        FuelButton(title: String(localized: "life.different.back", defaultValue: "Back to my usual day"), busy: model.busy) { Task { await model.usual() } }
    }

    private func dial(_ day: FoodDay) -> some View {
        VStack(spacing: 10) {
            DayDial(day: DialDay(day), size: 280)
            DialLegend(day: DialDay(day))
        }
        .foregroundStyle(Color.white)
        .padding(.vertical, 18)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .background {
            FuelGround(.minerals).clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous)).allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func next(_ kind: DayChange.Kind) -> some View {
        switch kind {
        case .eatingOut:
            LifeLinkRow(symbol: "menucard", title: String(localized: "life.different.menu", defaultValue: "Scan the menu if you like"), detail: String(localized: "life.different.menuSub", defaultValue: "Or just eat, that is fine too"), route: .foodLife(.menu))
        case .noTime:
            LifeLinkRow(symbol: "cabinet", title: String(localized: "life.hub.pantry", defaultValue: "What is at home"), detail: String(localized: "life.hub.pantrySub", defaultValue: "Fridge, freezer and cupboard"), route: .foodLife(.pantry))
        default: EmptyView()
        }
    }
}

/// Today only, moved by hand on the dial.
private struct LifeDayOnceView: View {
    @State var day: LifeDay
    let model: LifeDifferentModel
    @State private var part: LifeDayPart? = nil
    @State private var pointed: DialPoint? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FuelScene(title: String(localized: "life.different.today", defaultValue: "Your day today"), look: .minerals, bottom: 32) {
            LifeDayDial(day: $day, part: $part, pointed: $pointed).padding(.top, 6)
        } sheet: {
            FuelFlow {
                ForEach(LifeWork.Kind.allCases, id: \.self) { kind in
                    FuelChip(title: DayWords.work(kind), on: day.work?.kind == kind) { setWork(kind) }
                }
            }
            LifeDayRows(day: $day, part: $part, pointed: $pointed)
            if let error = model.error { LifeNoticeLine(text: error, caution: true) }
            FuelButton(title: String(localized: "life.different.save", defaultValue: "Change my day"), busy: model.busy) {
                part = nil
                Task { if await model.send(custom: day) { dismiss() } }
            }
        }
    }

    private func setWork(_ kind: LifeWork.Kind) {
        part = nil
        var life = model.life
        life = LifeDayEdit.change(day.weekday, in: life) { $0 = day }
        day = LifeDayEdit.setWork(kind, weekday: day.weekday, in: life).day(weekday: day.weekday)
    }
}

enum LifeDifferentWords {
    static func heading(_ kind: DayChange.Kind) -> String {
        switch kind {
        case .sleptBadly: return String(localized: "life.different.h.sleptBadly", defaultValue: "An easier day, not a stricter one")
        case .lateMeeting: return String(localized: "life.different.h.lateMeeting", defaultValue: "Dinner waits for you")
        case .eatingOut: return String(localized: "life.different.h.eatingOut", defaultValue: "Enjoy the restaurant")
        case .noTime: return String(localized: "life.different.h.noTime", defaultValue: "Ten minutes, or none")
        case .travelling: return String(localized: "life.different.h.travelling", defaultValue: "Food for the road")
        case .guests: return String(localized: "life.different.h.guests", defaultValue: "Guests tonight")
        case .custom: return String(localized: "life.different.h.custom", defaultValue: "Move the day yourself")
        }
    }

    /// Only what really happens to the day; the rest is said by the server's notes once it is saved.
    static func line(_ kind: DayChange.Kind) -> String {
        switch kind {
        case .sleptBadly: return String(localized: "life.different.l.sleptBadly", defaultValue: "Your amounts stay as they are. Only the last coffee comes earlier.")
        case .lateMeeting: return String(localized: "life.different.l.lateMeeting", defaultValue: "I move the meals that fall into the meeting.")
        case .eatingOut: return String(localized: "life.different.l.eatingOut", defaultValue: "I note the meal as eaten out. Nothing to make up for.")
        case .noTime: return String(localized: "life.different.l.noTime", defaultValue: "Take the quickest dish, or something you already have at home.")
        case .travelling: return String(localized: "life.different.l.travelling", defaultValue: "Your meal times stay. Where you eat is open today.")
        case .guests: return String(localized: "life.different.l.guests", defaultValue: "The same dish for more people. Your own amounts stay as they are.")
        case .custom: return String(localized: "life.different.l.custom", defaultValue: "Put every time where it is today.")
        }
    }
}
