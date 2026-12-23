import SwiftUI

// The body of an action's page: the versions, how to do it, what to watch and read, and the ladder.

extension ActionCardView {
    @ViewBuilder
    func cardBody(_ content: ActionCardContent, face shown: HabitFace) -> some View {
        let detail = shown == .easy ? (content.easyDescription ?? content.description)
            : shown == .progression ? (content.furtherDescription ?? content.description) : content.description
        // A photo shows a person doing it; the other actions have their drawing at the top of the page.
        if content.kind == .movement, let url = content.imageURL {
            CachedCoverImage(url: url)
                .frame(height: 180).frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .padding(.bottom, 18)
        }
        if content.easyTitle != nil || content.furtherTitle != nil { versions(content, selected: shown) }
        if let detail {
            Text(detail).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
        if !content.steps.isEmpty { steps(content.steps).id("showcase.steps") }
        if content.video != nil || content.youtubeQuery != nil { media(content) }
        if let why = content.why { whySection(why) }
        if let article = content.article { articleRow(article) }
    }

    private func versions(_ content: ActionCardContent, selected: HabitFace) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "action.version.title", defaultValue: "Today's version"))
                .font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            FuelFlow(spacing: 8) {
                if content.easyTitle != nil {
                    version(.easy, String(localized: "action.version.easy", defaultValue: "Gentle"), selected: selected)
                }
                version(.standard, String(localized: "action.version.standard", defaultValue: "Standard"), selected: selected)
                if content.furtherTitle != nil {
                    version(.progression, String(localized: "action.version.further", defaultValue: "Further"), selected: selected)
                }
            }
        }
        .padding(.bottom, 20)
    }

    private func version(_ option: HabitFace, _ title: String, selected: HabitFace) -> some View {
        FuelChip(title: title, on: option == selected) { withAnimation(.easeOut(duration: 0.2)) { face = option } }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(FATypography.display(26, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func steps(_ steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(String(localized: "action.how", defaultValue: "How to do it")).padding(.bottom, 6)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(verbatim: "\(index + 1)")
                        .font(.system(size: 24, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                        .frame(minWidth: 24, alignment: .leading)
                        .accessibilityHidden(true)
                    Text(step).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(String(localized: "action.a11y.step", defaultValue: "Step \(index + 1): \(step)"))
                if index < steps.count - 1 { PlanRule() }
            }
        }
        .padding(.top, 30)
    }

    /// Every demonstration as a row, opened outside the app, then the YouTube search the card suggests.
    private func media(_ content: ActionCardContent) -> some View {
        let watch = String(localized: "action.video.watch", defaultValue: "Watch the demonstration")
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(content.videos.enumerated()), id: \.offset) { _, video in
                linkRow(title: watch, note: video.title, symbol: "arrow.up.right") { openURL(video.url) }
            }
            if let query = content.youtubeQuery, let url = ActionCardLogic.youtubeSearchURL(query) {
                linkRow(title: String(localized: "action.youtube", defaultValue: "Search “\(query)” on YouTube ↗"), note: nil, symbol: "arrow.up.right") { openURL(url) }
            }
        }
        .padding(.top, 18)
    }

    private func linkRow(title: String, note: String?, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        if let note {
                            Text(note).font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PlanChevron(symbol: symbol)
                }
                .frame(minHeight: 44)
                .padding(.vertical, 10)
                PlanRule()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func whySection(_ why: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(String(localized: "action.why", defaultValue: "Why it is in your plan"))
            Text(why).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 30)
    }

    private func articleRow(_ article: (slug: String, title: String?)) -> some View {
        let title = article.title ?? String(localized: "action.read.fallback", defaultValue: "The article for this action")
        return Button { router.push(.read(article.slug)) } label: {
            CoverCard(cover: LibraryCovers.cover(slug: article.slug, title: article.title ?? ""), place: CoverPlace(x: 0.64, y: 0.36, reach: 76), minHeight: 200) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "action.read", defaultValue: "Read in the library")).font(FATypography.sans(14, relativeTo: .footnote))
                    Text(title).font(FATypography.display(24, relativeTo: .title2))
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 92)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .padding(.top, 26)
    }

    // MARK: Evolution (the ladder)

    /// Where this action stands on its ladder: the level, the way to the next one (tap it to see that level), every
    /// level in order, and "Try level N" once the next one is open. The server decides (`member_level_up`); this
    /// only shows the same arithmetic.
    func evolution(_ ladder: ActionLadder, habit: HabitRow, plan: HabitPlan) -> some View {
        let locale = TodayFocus.locale()
        let state = LadderLogic.state(habit, ladder: ladder, plan: plan)
        let streak = HabitEngine.currentStreak(habit, completions: plan.completions, today: plan.day)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle(String(localized: "ladder.title", defaultValue: "Evolution"))
                    Text(String(localized: "ladder.level", defaultValue: "Level \(ladder.number) of \(ladder.count)"))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                Spacer(minLength: 0)
                StreakFlame(streak: streak)
            }
            HStack(spacing: 6) {
                ForEach(0..<ladder.count, id: \.self) { i in
                    Capsule().fill(HomeTheme.day.green.opacity(i < ladder.number ? 1 : 0.15)).frame(height: 8)
                }
            }
            .accessibilityHidden(true)
            towardsNext(ladder, state: state, locale: locale)
            if showNext, let next = ladder.next { nextPreview(next, locale: locale) }
            if case .ready = state, let next = ladder.next {
                FuelButton(title: String(localized: "ladder.try", defaultValue: "Try level \(ladder.number + 1): \(ActionCardLogic.pick(next.title, next.titleFr, locale: locale) ?? next.title)"),
                           busy: busy) {
                    tryNext(habit)
                }
                Text(String(localized: "ladder.stay", defaultValue: "Or stay at this level: nothing is lost either way."))
                    .font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
            if let levelNote {
                Text(levelNote).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ladderSteps(ladder, locale: locale)
        }
        .padding(.top, 34)
    }

    /// "Towards next level": the count at this level and what it opens. Tapping it shows the next level.
    @ViewBuilder
    private func towardsNext(_ ladder: ActionLadder, state: LevelState, locale: String) -> some View {
        let needed = LadderLogic.completionsToLevelUp
        let done: Int = {
            switch state {
            case .building(let d, _): d
            case .ready, .waiting: needed
            default: 0
            }
        }()
        let line: String = {
            switch state {
            case .building: String(localized: "ladder.building", defaultValue: "Done \(needed) times in 7 days opens the next level.")
            case .ready: String(localized: "ladder.ready", defaultValue: "The next level is open.")
            case .waiting(let from): String(localized: "ladder.waiting", defaultValue: "Ready. One change per routine per week: from \(Self.dayLabel(from)).")
            case .locked: String(localized: "ladder.locked", defaultValue: "Your practitioner keeps this level for now.")
            case .comingSoon: String(localized: "ladder.comingSoon", defaultValue: "The next level is coming soon.")
            case .top: String(localized: "ladder.top", defaultValue: "You are at the top of this ladder.")
            }
        }()
        let hasNext = ladder.next != nil
        Button { if hasNext { withAnimation(.easeOut(duration: 0.2)) { showNext.toggle() } } } label: {
            VStack(alignment: .leading, spacing: 8) {
                if hasNext {
                    HStack {
                        Text(String(localized: "ladder.towards", defaultValue: "Towards next level"))
                            .font(FATypography.sans(16, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                        Spacer(minLength: 0)
                        Text(String(localized: "ladder.count", defaultValue: "\(min(done, needed)) of \(needed)"))
                            .font(FATypography.label).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                        Image(systemName: showNext ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
                    }
                    HStack(spacing: 4) {
                        ForEach(0..<needed, id: \.self) { i in
                            Capsule().fill(i < done ? HomeTheme.day.streak : HomeTheme.day.ink.opacity(0.12)).frame(width: 22, height: 6)
                        }
                    }
                    .accessibilityHidden(true)
                }
                Text(line).font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(hasNext ? String(localized: "ladder.a11y.showNext", defaultValue: "Shows the next level") : "")
    }

    /// The next level, opened under "Towards next level": its title, what it is, and its first steps.
    private func nextPreview(_ next: ActionCardRow, locale: String) -> some View {
        let content = ActionCardLogic.content(card: next, habit: nil, locale: locale)
        return VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "ladder.next", defaultValue: "Next level"))
                .font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            Text(content.title).font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            if let description = content.description {
                Text(description).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(content.steps.prefix(3).enumerated()), id: \.offset) { index, step in
                Text("\(index + 1). \(step)").font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(HomeTheme.day.green.opacity(0.3), lineWidth: 1) }
    }

    /// Every level in order: done ones ticked, the current one marked, the ones ahead plain.
    private func ladderSteps(_ ladder: ActionLadder, locale: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(ladder.levels.enumerated()), id: \.element.id) { index, card in
                let title = ActionCardLogic.pick(card.title, card.titleFr, locale: locale) ?? card.title
                ladderRow(number: index + 1, title: title, position: index < ladder.index ? .done : index == ladder.index ? .current : .ahead)
            }
            if ladder.hiddenNext {
                ladderRow(number: ladder.levels.count + 1, title: String(localized: "ladder.comingSoon.row", defaultValue: "Coming soon"), position: .ahead)
            }
        }
    }

    private enum LadderPosition { case done, current, ahead }

    private func ladderRow(number: Int, title: String, position: LadderPosition) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(position == .done ? HomeTheme.day.green : position == .current ? HomeTheme.day.streak : HomeTheme.day.ink.opacity(0.08))
                if position == .done {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                } else {
                    Text("L\(number)").font(FATypography.sans(10, .bold, relativeTo: .caption2))
                        .foregroundStyle(position == .current ? Color.white : HomeTheme.day.muted)
                }
            }
            .frame(width: 26, height: 26)
            .accessibilityHidden(true)
            Text(title).font(FATypography.sans(16, position == .current ? .semibold : .regular, relativeTo: .subheadline))
                .foregroundStyle(position == .ahead ? HomeTheme.day.muted : HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(position == .done
            ? String(localized: "ladder.a11y.done", defaultValue: "Level \(number), done: \(title)")
            : position == .current
                ? String(localized: "ladder.a11y.current", defaultValue: "Level \(number), your level now: \(title)")
                : String(localized: "ladder.a11y.ahead", defaultValue: "Level \(number), ahead: \(title)"))
    }

    private func tryNext(_ habit: HabitRow) {
        busy = true
        levelNote = nil
        Task {
            let refusal = await dependencies.habits.levelUp(habit)
            busy = false
            showNext = false
            switch refusal {
            case nil: levelNote = String(localized: "ladder.moved", defaultValue: "New level. Your streak carries on.")
            case .notReady: levelNote = String(localized: "ladder.refused.notReady", defaultValue: "Not open yet: \(LadderLogic.completionsToLevelUp) times in 7 days at this level first.")
            case .oneChangePerWeek: levelNote = String(localized: "ladder.refused.week", defaultValue: "One change per routine per week: this one opens a little later.")
            case .locked: levelNote = String(localized: "ladder.locked", defaultValue: "Your practitioner keeps this level for now.")
            case .unavailable: levelNote = String(localized: "ladder.refused.unavailable", defaultValue: "This next level isn't available to you yet.")
            case .failed: writeFailed = true
            }
        }
    }

    /// "Monday 13 October" for a `YYYY-MM-DD` day key (a key, not a moment: read in UTC so it never slips a day).
    private static func dayLabel(_ day: String) -> String {
        guard let date = HabitEngine.date(day) else { return day }
        var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        style.timeZone = TimeZone(identifier: "UTC")!
        return date.formatted(style)
    }
}
