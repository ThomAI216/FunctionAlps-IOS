import SwiftUI

/// The parts of life as links, each with what is known about it in one line.
struct LifeTopicRows: View {
    enum Topic: Hashable { case sleep, work, training, household, prep, budget, rhythm }

    let life: FoodLife
    let weekday: Int
    let topics: [Topic]
    /// False while the week is only a usual one: its times are then not said to be theirs.
    let known: Bool
    var fromAnswers: [String] = []

    var body: some View {
        VStack(spacing: 0) {
            ForEach(topics, id: \.self) { topic in row(topic) }
        }
    }

    private func told(_ part: String, _ line: String?) -> String {
        guard known || fromAnswers.contains(part) else { return LifeSummary.notTold }
        return line ?? LifeSummary.notTold
    }

    @ViewBuilder
    private func row(_ topic: Topic) -> some View {
        switch topic {
        case .sleep:
            LifeLinkRow(symbol: "moon", title: LifeSummary.title(.sleep), detail: told("sleep", LifeSummary.sleep(life.day(weekday: weekday))), route: .foodLife(.sleep))
        case .work:
            LifeLinkRow(symbol: "briefcase", title: LifeSummary.title(.work), detail: told("work", LifeSummary.work(life)), route: .foodLife(.work))
        case .training:
            LifeLinkRow(symbol: "figure.run", title: LifeSummary.title(.training), detail: told("training", LifeSummary.training(life)), route: .foodLife(.sport))
        case .household:
            LifeLinkRow(symbol: "person.2", title: LifeSummary.title(.household), detail: LifeSummary.household(life) ?? LifeSummary.notTold, route: .foodLife(.household))
        case .prep:
            LifeLinkRow(symbol: "clock.arrow.circlepath", title: String(localized: "life.topic.prep", defaultValue: "Your cooking hour"), detail: LifeSummary.prep(life) ?? LifeSummary.notTold, route: .foodLife(.prep))
        case .budget:
            LifeLinkRow(symbol: "creditcard", title: LifeSummary.title(.budget), detail: LifeSummary.budget(life) ?? LifeSummary.notTold, route: .foodLife(.budget))
        case .rhythm:
            LifeLinkRow(symbol: "waveform.path", title: String(localized: "rhythm.title", defaultValue: "Your rhythm"), detail: rhythm, route: .foodLife(.rhythm))
        }
    }

    private var rhythm: String {
        life.followRhythm
            ? String(localized: "life.summary.rhythmOn", defaultValue: "Your food follows your training")
            : String(localized: "life.summary.rhythmOff", defaultValue: "Your amounts are the same every day")
    }
}

/// Orbi's "Today is different?".
struct LifeDifferentAsk: View {
    /// What was already said about today.
    var change: DayChange? = nil
    /// Off where the page already has an Orbi.
    var showsOrbi = true

    var body: some View {
        NavigationLink(value: Route.foodLife(.different)) {
            HStack(spacing: 14) {
                if showsOrbi { FAOrbMark(size: 84).accessibilityHidden(true) }
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(FATypography.display(23, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink)
                    Text(line).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var title: String {
        change == nil
            ? String(localized: "life.different.ask", defaultValue: "Today is different?")
            : String(localized: "life.different.is", defaultValue: "Today is different")
    }

    private var line: String {
        if let change { return DayWords.change(change.kind) }
        return String(localized: "life.different.askSub", defaultValue: "Bad night, late meeting, no time to cook")
    }
}
