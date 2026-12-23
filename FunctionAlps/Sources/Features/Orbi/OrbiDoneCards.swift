import SwiftUI

/// The plain glass card: a serif title and a line.
struct OrbiPlainCard: View {
    let title: String
    var detail: String?
    let theme: HomeTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(theme.ink)
            if let detail { Text(detail).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.muted) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .modifier(HomeGlass(theme: theme, radius: 26))
        .accessibilityElement(children: .combine)
    }
}

/// A meal: the words and "analysing" at once, then its name, its numbers and its quality, as on the meal page. A tap opens it.
struct OrbiMealCard: View {
    let id: String?
    let row: MealLog?
    let words: String?
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router

    private var complete: Bool { row?.status == .complete }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                if let id { router.push(.meal(id)) }
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    Text((complete ? row?.name : nil) ?? words ?? OrbiTitles.kind(.meal))
                        .font(FATypography.display(27, relativeTo: .title2)).foregroundStyle(theme.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if row?.status == .needsInput {
                        note(String(localized: "orbi.meal.more", defaultValue: "I need a little more about this one. Tap to complete it."))
                    } else if row?.status == .failed {
                        note(String(localized: "orbi.meal.failed", defaultValue: "The analysis didn't finish. Tap to open it."))
                    } else {
                        MealNumbersCard(meal: row, ready: complete)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(id == nil)
            if complete, let row, let scores = row.scores {
                MealScoresPane(scores: scores, items: row.items).fuelPane()
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.muted)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
}

/// A workout or a quiet moment in today.
struct OrbiEntryCard: View {
    let entry: OrbiDayEntry
    let name: String?
    @Environment(AppRouter.self) private var router

    nonisolated static func title(_ entry: OrbiDayEntry, name: String?) -> String {
        if let name, !name.isEmpty { return name.prefix(1).uppercased() + String(name.dropFirst()) }
        switch entry {
        case .training(let session): return DayWords.sport(session.kind)
        case .moment(let moment): return DayWords.moment(moment.kind)
        }
    }

    private var art: FineArt.Kind {
        switch entry {
        case .training: .move
        case .moment(let moment): moment.kind == .breath ? .breath : .mind
        }
    }

    private var detail: String {
        var parts = [entry.at, DialWords.duration(entry.minutes)]
        switch entry.effort {
        case .easy: parts.append(String(localized: "orbi.effort.easy", defaultValue: "Easy"))
        case .medium: parts.append(String(localized: "orbi.effort.medium", defaultValue: "Medium"))
        case .hard: parts.append(String(localized: "orbi.effort.hard", defaultValue: "Hard"))
        case nil: break
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button { router.push(.foodLife(.day)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                FineArt(art).frame(height: 84)
                Text(Self.title(entry, name: name)).font(FATypography.display(29, relativeTo: .title))
                Text(detail).font(FATypography.sans(16, relativeTo: .callout)).monospacedDigit()
            }
            .multilineTextAlignment(.leading)
            .fuelGroundCard(.sport, padding: 20, radius: 36)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// The small circle with the change, and the two answers. Nothing is saved before yes.
struct OrbiPlanCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let plan: OrbiPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(plan.usual
                ? String(localized: "orbi.plan.week", defaultValue: "Change your usual week?")
                : String(localized: "orbi.plan.today", defaultValue: "Change today?"))
                .font(FATypography.display(29, relativeTo: .title)).accessibilityAddTraits(.isHeader)
            DayDial(day: DialDay(plan.after), size: 190, center: .none)
                .frame(maxWidth: .infinity)
            ForEach(plan.lines, id: \.self) { Text($0).font(FATypography.sans(17, relativeTo: .body)).monospacedDigit() }
            if card.state == .asks {
                FuelButton(title: String(localized: "orbi.plan.yes", defaultValue: "Yes, change it"), onDeep: true) { model.accept(card.ref) }
                Button { model.leaveIt(card.ref) } label: {
                    Text(String(localized: "life.different.leave", defaultValue: "Leave it")).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let error = model.offerErrors[card.ref] { Text(error).font(FATypography.sans(14, relativeTo: .footnote)) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .fuelGroundCard(.foodDay, padding: 20, radius: 36)
    }
}
