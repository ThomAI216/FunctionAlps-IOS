import SwiftUI

// The body of an action's page: the versions, how to do it, what to watch and read; and the try at the next level.

extension ActionCardView {
    @ViewBuilder
    func cardBody(_ content: ActionCardContent, face shown: HabitFace, look: ActionLook, session: Bool) -> some View {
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
        VStack(alignment: .leading, spacing: 0) { how(content, look: look, session: session) }.id("showcase.steps")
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

    /// The steps, the curve of the breath they describe, and the button that begins.
    @ViewBuilder
    private func how(_ content: ActionCardContent, look: ActionLook, session: Bool) -> some View {
        let curve: BreathPace? = look.curve(content)
        if curve != nil || !content.steps.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                ActionSectionTitle(String(localized: "action.how", defaultValue: "How to do it"))
                if let curve { ActionDrawing(kind: .curve(curve), tint: Color(hex: look.theme.ink)).frame(height: 118) }
                if !content.steps.isEmpty { ActionStepList(steps: content.steps).foregroundStyle(HomeTheme.day.ink) }
            }
            .padding(.top, 30)
        }
        if let minutes = ActionDay.timer(content), !session {
            FuelButton(title: ActionGoButton.start(minutes)) {
                doing = ActionDoing(id: content.title, title: content.title, look: look, minutes: minutes, pace: BreathPace.guide(content),
                                    breath: content.kind == .breath)
            }
            .padding(.top, 22)
        }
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
            ActionSectionTitle(String(localized: "action.why", defaultValue: "Why it is in your plan"))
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

    // MARK: The next level

    func tryNext(_ habit: HabitRow) {
        busy = true
        levelNote = nil
        Task {
            let refusal = await dependencies.habits.levelUp(habit)
            busy = false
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
}
