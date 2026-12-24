import SwiftUI

/// An action card of the practice, used where it stands: the breathing circle or its video, how to do it, why, and what to read. Every word is the practice's.
struct OrbiPractice: View {
    let model: OrbiModel
    let opened: OrbiOpened
    /// Nil = a breathing pace without a card.
    let card: ActionCardRow?
    let minutes: Int?
    let breath: Bool
    let lowered: Bool
    let front: Bool
    @State private var face: HabitFace = .standard

    private var content: ActionCardContent? { card.map { ActionCardLogic.content(card: $0, habit: nil, locale: ConsentLogic.locale()) } }

    static func tone(_ card: ActionCardRow) -> OrbiTone {
        switch card.cardKind.flatMap(ActionCardKind.init(rawValue:)) {
        case .breath, .mind: isRest(card) ? .sleep : .quiet
        case .movement: .move
        case .nutrition: .meal
        case .learn: .answer
        case .routine, nil: .action
        }
    }

    static func figure(_ card: ActionCardRow) -> FineArtKind {
        switch card.cardKind.flatMap(ActionCardKind.init(rawValue:)) {
        case .breath: .breath
        case .mind: isRest(card) ? .sleep : .mind
        case .movement: .move
        case .nutrition: .cloud
        case .routine, .learn, nil: .sun
        }
    }

    private static func isRest(_ card: ActionCardRow) -> Bool { LibraryCovers.cover(slug: "", title: card.title).art == .sleep }

    var body: some View {
        let content = self.content
        VStack(alignment: .leading, spacing: 22) {
            OrbiPageTitle(line: line(content), title: title(content))
            if breath { BreathPacer(minutes: minutes, pace: content.map { BreathPace.guide($0) } ?? .steady) } else if let video = content?.video { player(video, starts: opened.starts) }
            if let content { words(content) }
        }
    }

    private func line(_ content: ActionCardContent?) -> String? {
        let kind = content?.kind?.label ?? (breath ? ActionCardKind.breath.label : nil)
        return [content?.title == nil ? nil : kind, PlanLogic.minutesLabel(minutes)].compactMap { $0 }.joined(separator: ", ")
    }

    private func title(_ content: ActionCardContent?) -> String {
        guard let content else { return ActionCardKind.breath.label }
        switch face {
        case .easy: return content.easyTitle ?? content.title
        case .progression: return content.furtherTitle ?? content.title
        default: return content.title
        }
    }

    private func player(_ video: (url: URL, title: String?), starts: Bool) -> some View {
        OrbiMediaView(media: OrbiMedia(title: video.title ?? content?.title ?? "", url: video.url, minutes: minutes, rest: card.map { Self.tone($0) == .sleep } ?? false),
                      starts: starts, lowered: lowered, front: front) { model.played(opened.id) }
    }

    @ViewBuilder
    private func words(_ content: ActionCardContent) -> some View {
        if content.easyTitle != nil || content.furtherTitle != nil { versions(content) }
        if let detail = face == .easy ? (content.easyDescription ?? content.description) : face == .progression ? (content.furtherDescription ?? content.description) : content.description {
            Text(detail).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(5)
        }
        if !content.steps.isEmpty { steps(content.steps) }
        if let why = content.why {
            VStack(alignment: .leading, spacing: 6) {
                heading(String(localized: "orbi.practice.why", defaultValue: "Why"))
                Text(why).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4)
            }
        }
        more(content)
        if let card { offer(card) }
    }

    private func heading(_ words: String) -> some View {
        Text(words).font(FATypography.display(24, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
    }

    private func versions(_ content: ActionCardContent) -> some View {
        FuelFlow(spacing: 8) {
            if content.easyTitle != nil { OrbiPill(title: String(localized: "action.version.easy", defaultValue: "Gentle"), on: face == .easy) { face = .easy } }
            OrbiPill(title: String(localized: "action.version.standard", defaultValue: "Standard"), on: face == .standard) { face = .standard }
            if content.furtherTitle != nil { OrbiPill(title: String(localized: "action.version.further", defaultValue: "Further"), on: face == .progression) { face = .progression } }
        }
    }

    private func steps(_ steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(String(localized: "action.how", defaultValue: "How to do it")).padding(.bottom, 6)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                if index > 0 { OrbiRule() }
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(verbatim: "\(index + 1)").font(FATypography.display(24, relativeTo: .title3)).frame(minWidth: 22, alignment: .leading)
                    Text(step).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(4)
                }
                .padding(.vertical, 11)
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Its other videos and its read, opened over it: closing one, this is there again.
    @ViewBuilder
    private func more(_ content: ActionCardContent) -> some View {
        let videos = Array(content.videos.dropFirst(breath ? 0 : 1))
        if !videos.isEmpty || content.article != nil {
            VStack(spacing: 0) {
                ForEach(Array(videos.enumerated()), id: \.offset) { _, video in
                    row(video.title ?? String(localized: "action.video.watch", defaultValue: "Watch the demonstration"), "play.fill") {
                        model.open(.media(OrbiMedia(title: video.title ?? content.title, url: video.url)), starts: true)
                    }
                }
                if let article = content.article {
                    row(article.title ?? String(localized: "action.read.fallback", defaultValue: "The article for this action"), "book") {
                        model.open(.read(slug: article.slug, title: article.title ?? content.title))
                    }
                }
            }
        }
    }

    private func row(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                OrbiRule()
                HStack(spacing: 14) {
                    Image(systemName: symbol).font(.system(size: 16)).frame(width: 22).accessibilityHidden(true)
                    Text(title).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 10).frame(minHeight: 50)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Into their plan with one tap, as on its card in the conversation.
    private func offer(_ card: ActionCardRow) -> some View {
        let ref = opened.ref ?? "open"
        return OrbiOffer(model: model, key: ref + "|" + card.id, title: String(localized: "orbi.bank.add", defaultValue: "Add"),
                         done: String(localized: "orbi.routine.added", defaultValue: "In your actions."),
                         add: { model.add(card, ref: ref) }, undo: { model.removeAction(ref + "|" + card.id) })
    }
}

/// One exercise: its video, how to do it and what to mind, in the practice's words.
struct OrbiExercisePage: View {
    let exercise: TrainingExercise
    let lowered: Bool
    let front: Bool

    var body: some View {
        let locale = ConsentLogic.locale()
        let name = ActionCardLogic.pick(exercise.name, exercise.nameFr, locale: locale) ?? ""
        let muscles = BodyMap.known(exercise.primaryMuscles).map(BodyMap.label).joined(separator: ", ")
        VStack(alignment: .leading, spacing: 20) {
            OrbiPageTitle(line: muscles, title: name)
            if let url = (exercise.youtubeUrl ?? exercise.videoUrl).flatMap(URL.init(string:)), url.scheme == "https" {
                OrbiMediaView(media: OrbiMedia(title: name, url: url), starts: false, lowered: lowered, front: front)
            } else {
                FineArt(.move).frame(height: 190).frame(maxWidth: .infinity)
            }
            ForEach([ActionCardLogic.pick(exercise.howMd, exercise.howMdFr, locale: locale),
                     ActionCardLogic.pick(exercise.safetyMd, exercise.safetyMdFr, locale: locale)].compactMap { $0 }, id: \.self) { words in
                Text(words).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(5)
            }
        }
    }
}

/// A recipe one step at a time, in words large enough to read from the worktop.
struct OrbiCookPage: View {
    let model: OrbiModel
    let cook: OrbiCook
    let recipe: RecipeCard
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var steps: [String] { OrbiCookCard.steps(recipe) }
    private var now: Int { min(max(0, model.steps[recipe.id] ?? 0), max(0, steps.count - 1)) }

    var body: some View {
        let steps = self.steps, now = self.now, number = now + 1, all = steps.count
        VStack(alignment: .leading, spacing: 18) {
            OrbiPageTitle(line: String(localized: "orbi.cook.step", defaultValue: "Step \(number) of \(all)"), title: cook.title)
            marks(now, all)
            Text(steps.isEmpty ? "" : steps[now]).font(FATypography.display(27, relativeTo: .title)).lineSpacing(7)
                .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
                .id(now).transition(.opacity)
            if number < all {
                FuelButton(title: String(localized: "orbi.cook.next", defaultValue: "Next step")) { go(now + 1) }
            } else {
                Text(String(localized: "orbi.cook.last", defaultValue: "That was the last step. Enjoy.")).font(FATypography.sans(17, relativeTo: .body))
            }
            if now > 0 { OrbiLink(title: String(localized: "orbi.cook.back", defaultValue: "Back"), wide: true) { go(now - 1) } }
        }
    }

    private func go(_ step: Int) { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { model.steps[recipe.id] = step } }

    private func marks(_ now: Int, _ all: Int) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<max(1, all), id: \.self) { index in Capsule().fill(Color.white.opacity(index <= now ? 1 : 0.3)).frame(height: 4) }
        }
        .accessibilityHidden(true)
    }
}
