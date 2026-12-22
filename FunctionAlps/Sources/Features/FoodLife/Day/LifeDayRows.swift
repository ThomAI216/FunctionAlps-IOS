import SwiftUI

/// The day from waking to bed, one line per time. A tap opens the line to change it.
struct LifeDayRows: View {
    @Binding var day: LifeDay
    @Binding var part: LifeDayPart?
    /// The line the hand on the dial goes to.
    @Binding var pointed: DialPoint?
    /// The server's view of this day: the last coffee and when dinner is finished. Nil while it is not known.
    var worked: FoodDay? = nil
    /// The practice's workouts on that date, also on a day that is different this time.
    var practice: [LifeTraining] = []
    /// The plan's meals of that date, for their pictures.
    var plan: [PlannedMeal] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Line: Identifiable {
        case part(LifeDayPart)
        case coffee(String)
        case dinnerBy(String)
        case practice(LifeTraining)

        var id: String {
            switch self {
            case .part(let part): return "\(part)"
            case .coffee: return "coffee"
            case .dinnerBy: return "dinner-by"
            case .practice(let session): return "practice-" + session.id
            }
        }
    }

    private var lines: [Line] {
        let start = DialClock.minutes(day.wake) ?? 0
        var timed: [(line: Line, after: Int)] = LifeDayEdit.parts(day).map { part in
            let minute = LifeDayEdit.minute(of: part, in: day) ?? start
            return (Line.part(part), DialClock.span(from: start, to: minute))
        }
        func insert(_ line: Line, at time: String) {
            guard let minute = DialClock.minutes(time) else { return }
            let after = DialClock.span(from: start, to: minute)
            let place = timed.firstIndex { $0.after > after } ?? timed.count
            timed.insert((line, after), at: place)
        }
        if let limits = worked?.limits {
            insert(.coffee(limits.lastCoffee), at: limits.lastCoffee)
            insert(.dinnerBy(limits.dinnerBy), at: limits.dinnerBy)
        }
        for session in practice { insert(.practice(session), at: session.at) }
        return timed.map(\.line)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lines) { line in row(line) }
            add
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: part)
    }

    @ViewBuilder
    private func row(_ line: Line) -> some View {
        switch line {
        case .part(let part):
            partRow(part)
            if self.part == part { LifeDayPartEditor(day: $day, part: part) { self.part = nil } }
        case .coffee(let time):
            fixed(time, String(localized: "life.day.lastCoffee", defaultValue: "Last coffee"), .awake)
        case .dinnerBy(let time):
            fixed(time, String(localized: "life.day.dinnerBy", defaultValue: "Dinner finished by"), .digesting)
        case .practice(let session):
            practiceRow(session)
        }
    }

    // MARK: A time that can be moved

    private func partRow(_ part: LifeDayPart) -> some View {
        let time = LifeDayEdit.minute(of: part, in: day).map(DialClock.text) ?? ""
        let name = LifeDayNames.name(part, in: day)
        let open = self.part == part
        return Button {
            self.part = open ? nil : part
            pointed = LifeDayNames.stop(part, in: day).map { DialPoint(stop: $0) }
        } label: {
            HStack(spacing: 14) {
                clock(time)
                mark(kind(part))
                words(name, detail(part))
                picture(part)
                Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(open ? "" : String(localized: "life.day.a11y.change", defaultValue: "Opens the time to change it"))
        .accessibilityAddTraits(open ? .isSelected : [])
    }

    /// Coffee and dinner follow from bedtime; they are changed on the sleep page.
    private func fixed(_ time: String, _ name: String, _ kind: DialKind) -> some View {
        var under: String?
        if let from = DialClock.minutes(time), let bed = DialClock.minutes(day.sleep) {
            let span = DialClock.span(from: from, to: bed)
            if span > 0 { under = String(localized: "life.day.beforeBed", defaultValue: "\(DialWords.duration(span)) before bed") }
        }
        return NavigationLink(value: Route.foodLife(.sleep)) {
            HStack(spacing: 14) {
                clock(time)
                mark(kind)
                words(name, under)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The practice's workout on this date: read here, planned by them, never part of the usual week.
    private func practiceRow(_ session: LifeTraining) -> some View {
        Button {
            part = nil
            pointed = LifeDayNames.stop(session).map { DialPoint(stop: $0) }
        } label: {
            HStack(spacing: 14) {
                clock(session.at)
                mark(.training)
                words(DayWords.training(session), DayWords.fromPractice + ", " + DialWords.duration(session.minutes))
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "life.day.a11y.point", defaultValue: "Points to it on the dial"))
    }

    /// The bar's own colour beside its line, so the list and the circle read as one.
    private func mark(_ kind: DialKind) -> some View {
        Capsule().fill(DialTint.ink(kind)).frame(width: 4, height: 30).accessibilityHidden(true)
    }

    private func kind(_ part: LifeDayPart) -> DialKind {
        switch part {
        case .wake: return .awake
        case .bed: return .sleep
        case .workStart, .workEnd: return .work
        case .meal: return .meal
        case .training: return .training
        case .moment(let i): return day.small(i).map { DialMath.kind($0.kind) } ?? .awake
        }
    }

    private func clock(_ time: String) -> some View {
        Text(time).font(.system(size: 28, weight: .light)).tracking(-0.8).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(HomeTheme.day.ink)
            .frame(width: 80, alignment: .leading)
    }

    private func words(_ name: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            if let detail {
                Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detail(_ part: LifeDayPart) -> String? {
        switch part {
        case .wake:
            guard let asleep = DialDay(day).asleepMinutes else { return nil }
            return String(localized: "life.day.slept", defaultValue: "After \(DialWords.duration(asleep)) in bed")
        case .bed: return nil
        case .workStart: return day.work.map { DayWords.work($0.kind) }
        case .workEnd: return nil
        case .training(let i):
            guard day.training.indices.contains(i) else { return nil }
            let session = day.training[i]
            return [DialWords.duration(session.minutes), DayWords.effort(session.effort)].joined(separator: ", ")
        case .meal(let i):
            guard day.meals.indices.contains(i) else { return nil }
            return mealDetail(day.meals[i])
        case .moment(let i): return day.small(i).map { DialWords.duration($0.minutes) }
        }
    }

    private func mealDetail(_ meal: LifeMeal) -> String? {
        var parts: [String] = []
        if let place = meal.place { parts.append(DayWords.place(place)) }
        switch served(meal)?.role {
        case .before: parts.append(String(localized: "life.day.beforeTraining", defaultValue: "before training"))
        case .after: parts.append(String(localized: "life.day.afterTraining", defaultValue: "after training"))
        case nil: break
        }
        if let title = planned(meal)?.recipe.title { parts.append(title) }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// The same meal in the server's day, which may stand at another time.
    private func served(_ meal: LifeMeal) -> FoodDayMeal? {
        worked?.meals.first { $0.slot == meal.slot && ($0.at == meal.at || $0.movedFrom == meal.at) }
    }

    private func planned(_ meal: LifeMeal) -> PlannedMeal? { plan.first { $0.mealType.rawValue == meal.slot.rawValue } }

    @ViewBuilder
    private func picture(_ part: LifeDayPart) -> some View {
        if case .meal(let i) = part, day.meals.indices.contains(i), let path = planned(day.meals[i])?.recipe.imagePath, RecipePhoto.canShow(path) {
            LifePhotoThumb(path: path, side: 54)
        }
    }

    // MARK: More

    private var add: some View {
        let missing = LifeDayEdit.missingMeals(day)
        return FuelFlow {
            if !missing.isEmpty {
                Menu {
                    ForEach(missing, id: \.self) { slot in
                        Button(DayWords.meal(slot)) {
                            day = LifeDayEdit.add(slot, to: day)
                            part = .meal(day.meals.count - 1)
                        }
                    }
                } label: { plus(String(localized: "life.day.addMeal", defaultValue: "Add a meal")) }
            }
            if day.training.count < LifeDayEdit.maxTraining {
                Menu {
                    ForEach(LifeTraining.Kind.allCases, id: \.self) { kind in
                        Button(DayWords.sport(kind)) {
                            day = LifeDayEdit.addTraining(kind, to: day)
                            part = .training(day.training.count - 1)
                        }
                    }
                } label: { plus(String(localized: "life.day.addTraining", defaultValue: "Add training")) }
            }
            if LifeDayMoments.canAdd(.breath, to: day) {
                Menu {
                    ForEach(LifeMoment.Kind.allCases, id: \.self) { kind in
                        Button(DayWords.moment(kind)) { add(kind) }
                    }
                } label: { plus(String(localized: "life.day.addMoment", defaultValue: "Add a small moment")) }
            }
        }
        .padding(.top, 12)
    }

    private func add(_ kind: LifeMoment.Kind) {
        guard let moment = SmallMoment.allCases.first(where: { $0.kind == kind }) else { return }
        let before = (day.moments ?? []).count
        day = LifeDayMoments.add(moment, to: day)
        if (day.moments ?? []).count > before { part = .moment(before) }
    }

    private func plus(_ title: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
            Text(title).font(FATypography.sans(15, .medium, relativeTo: .subheadline))
        }
        .foregroundStyle(HomeTheme.day.green)
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .background(Color.white.opacity(0.75), in: Capsule())
        .overlay { Capsule().strokeBorder(HomeTheme.day.green.opacity(0.22), lineWidth: 1) }
        .contentShape(Capsule())
    }
}

/// A meal's small picture from the plan.
struct LifePhotoThumb: View {
    let path: String
    let side: CGFloat

    var body: some View {
        Color.clear
            .frame(width: side, height: side)
            .overlay { RecipePhoto(path: path) }
            .clipShape(RoundedRectangle(cornerRadius: side / 3, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// What can be changed on one line of the day.
private struct LifeDayPartEditor: View {
    @Binding var day: LifeDay
    let part: LifeDayPart
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            time
            switch part {
            case .meal(let i): if day.meals.indices.contains(i) { places(i) }
            case .training(let i): if day.training.indices.contains(i) { session(i) }
            case .moment(let i): if let moment = day.small(i) { length(i, moment.minutes) }
            default: EmptyView()
            }
            if LifeDayEdit.canRemove(part, from: day) { remove }
        }
        .padding(.bottom, 14)
        .transition(.opacity)
    }

    @ViewBuilder
    private var time: some View {
        if let minute = LifeDayEdit.minute(of: part, in: day) {
            FuelStepper(label: LifeDayNames.name(part, in: day), value: DialClock.text(minute),
                        less: { day = LifeDayEdit.move(part, to: minute - DialClock.step, in: day) },
                        more: { day = LifeDayEdit.move(part, to: minute + DialClock.step, in: day) })
        }
    }

    private func places(_ i: Int) -> some View {
        let now = day.meals[i].place
        return FuelFlow {
            ForEach(LifeMeal.Place.allCases, id: \.self) { place in
                FuelChip(title: DayWords.place(place), on: now == place) { day.meals[i].place = now == place ? nil : place }
            }
        }
    }

    private func length(_ i: Int, _ minutes: Int) -> some View {
        let less = LifeDayMoments.length(minutes, longer: false), more = LifeDayMoments.length(minutes, longer: true)
        return FuelStepper(label: String(localized: "life.day.howLong", defaultValue: "How long"), value: DialWords.duration(minutes),
                           canLess: less < minutes, canMore: more > minutes,
                           less: { day.moments?[i].minutes = less }, more: { day.moments?[i].minutes = more })
    }

    private func session(_ i: Int) -> some View {
        let now = day.training[i]
        let minutes: Int = now.minutes
        return VStack(alignment: .leading, spacing: 14) {
            FuelStepper(label: String(localized: "life.day.howLong", defaultValue: "How long"), value: DialWords.duration(minutes),
                        canLess: minutes > LifeDayEdit.shortestTraining, canMore: minutes < LifeDayEdit.longestTraining,
                        less: { day.training[i].minutes = max(LifeDayEdit.shortestTraining, minutes - DialClock.step) },
                        more: { day.training[i].minutes = min(LifeDayEdit.longestTraining, minutes + DialClock.step) })
            FuelFlow {
                ForEach(LifeTraining.Kind.allCases, id: \.self) { kind in
                    FuelChip(title: DayWords.sport(kind), on: now.kind == kind) { day.training[i].kind = kind }
                }
            }
            FuelFlow {
                ForEach(LifeTraining.Effort.allCases, id: \.self) { effort in
                    FuelChip(title: DayWords.effort(effort), on: now.effort == effort) { day.training[i].effort = effort }
                }
            }
        }
    }

    private var remove: some View {
        Button {
            close()
            day = LifeDayEdit.remove(part, from: day)
        } label: {
            Text(String(localized: "life.day.remove", defaultValue: "Take it out of this day"))
                .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
