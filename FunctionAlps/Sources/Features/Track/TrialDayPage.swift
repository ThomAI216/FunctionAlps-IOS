import SwiftUI

/// A day of the trial as its own page, on its theme's colour: read, do, tell, and what it opens in the app (approved mockups, 2026-12-27).
/// Any day already reached can be opened and finished later. Every word of content is the practice's (`track_day`).
struct TrialDayPage: View {
    /// nil: today.
    let day: Int?
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var questionnaire: TrackQuestionnaireRef?

    var body: some View {
        let track = dependencies.track
        let face = (day ?? TrialDayFace.current(dependencies)).flatMap { TrialDayFace.of($0, dependencies) }
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
                    if let face {
                        TrialDayParts(face: face) { questionnaire = TrackQuestionnaireRef(id: $0) }
                    } else if let message = track.contentError {
                        FACard { FAErrorState(title: String(localized: "track.error.title", defaultValue: "Couldn't load your day"), message: message) { Task { await track.retry() } } }
                    } else {
                        FAGatheringOrb(size: 96, onDark: true).frame(maxWidth: .infinity, minHeight: 300)
                    }
                    Color.clear.frame(height: 1).id(FuelSceneAnchor.bottom)
                }
                .padding(.horizontal, 20).padding(.top, 4)
                .padding(.bottom, FASpacing.navBarClearance)
                .steadyWidth()
                .reportsUnderClock()
            }
            #if DEBUG
            .task {
                guard ShowcaseTrack.isOn, ShowcaseTrack.showsEnd else { return }
                try? await Task.sleep(for: .seconds(3))
                proxy.scrollTo(FuelSceneAnchor.bottom, anchor: .bottom)
            }
            #endif
        }
        .foregroundStyle(Color.white)
        .clockVeil(dark: true)
        .background { FuelGround(face?.theme.ground ?? .green).ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: face?.theme, initial: true) { _, theme in router.trialFoot = (theme ?? .start).foot }
        .task { await dependencies.trialDays.refresh() }
        .fullScreenCover(item: $questionnaire) { TrackQuestionnaireView(questionnaireId: $0.id) }
    }
}

private struct TrialDayParts: View {
    let face: TrialDayFace
    let onQuestions: (String) -> Void
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @State private var article: LibraryArticle?

    private var number: Int { face.day.day }

    var body: some View {
        head
        TrackDayVideo(day: face.day)
        if number == 7 { TrialWeek(face: face) }
        if number == 14 { TrialChanges() }
        if let slug = face.day.readSlug { read(slug) }
        TrialThingsPane(face: face)
        if face.plan.things.contains(where: { $0.kind == .keep }) { TrialKeep(day: number) }
        tell
        calls
        opens
        about
    }

    // MARK: The top

    private var head: some View {
        VStack(alignment: .leading, spacing: 8) {
            FineArt(face.art).frame(height: 230).frame(maxWidth: .infinity)
                .mask { TrialArtEdge() }
                .padding(.leading, 90).padding(.trailing, -40).padding(.top, -56)
                .padding(.bottom, -34)
            Text(pill).font(FATypography.sans(14, .medium, relativeTo: .footnote))
                .padding(.horizontal, 13).padding(.vertical, 6)
                .background(Color.white.opacity(0.16), in: Capsule())
            Text(face.name).font(FATypography.display(50, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let line = face.line {
                Text(line).font(FATypography.sans(18, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 8)
    }

    /// The reading, the leading things and the questions together.
    private var pill: String {
        let leads = face.plan.things.filter(\.lead).compactMap { TrialThing(thing: $0, face: face, track: dependencies.track, sex: nil).minutes }.reduce(0, +)
        let questions = face.day.questionnaireId.flatMap { dependencies.track.questionnaire($0)?.estMinutes } ?? 0
        let whole = leads + questions + (article?.minutes ?? 0)
        guard whole > 0 else { return TrialWords.dayOf(number) }
        return TrialWords.dayOf(number) + " · " + String(localized: "trial.about", defaultValue: "about \(whole) min")
    }

    // MARK: Read

    private func read(_ slug: String) -> some View {
        Button {
            let track = dependencies.track
            Task { await track.readOpened(day: number) }
            router.push(.read(slug))
        } label: {
            CoverCard(cover: LibraryCovers.cover(slug: slug, title: article?.title ?? ""), place: CoverPlace(x: 0.8, y: 0.42, reach: 84), radius: 30, minHeight: 156) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text([TrialWords.read, article?.minutes.map(TrialWords.minutes)].compactMap { $0 }.joined(separator: " · ")).font(FATypography.sans(14, relativeTo: .footnote))
                        Text(article?.title ?? String(localized: "track.read.title", defaultValue: "Today's short read"))
                            .font(FATypography.display(24, relativeTo: .title2))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 230, alignment: .leading)
                    }
                    Spacer(minLength: 0)
                    TrialMark(done: face.progress.read == true, tones: face.theme.tones)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(face.progress.read == true ? String(localized: "trial.done", defaultValue: "Done") : "")
        .task(id: slug) { article = try? await dependencies.library.item(slug: slug) }
    }

    // MARK: Tell

    @ViewBuilder
    private var tell: some View {
        if let id = face.day.questionnaireId, let q = dependencies.track.questionnaire(id) {
            row(top: [String(localized: "trial.tellUs", defaultValue: "Tell us"), q.estMinutes.map(TrialWords.minutes)].compactMap { $0 }.joined(separator: " · "),
                title: TrackLogic.text(q.titleEn, q.titleFr, locale: face.locale) ?? q.titleEn, done: face.progress.told) { if !face.progress.told { onQuestions(id) } }
        } else if let current = TrialDayFace.current(dependencies), current == number {
            row(top: String(localized: "trial.tellUs", defaultValue: "Tell us"), title: String(localized: "trial.tell.checkin", defaultValue: "How you feel today"),
                done: face.progress.told) { router.openCheckin() }
        }
    }

    private func row(top: String?, title: String, done: Bool? = nil, symbol: String = "chevron.right", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let top { Text(top).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.84)) }
                    Text(title).font(FATypography.display(22, relativeTo: .title3)).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if done == true { TrialMark(done: true, tones: face.theme.tones) } else { Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).accessibilityHidden(true) }
            }
            .modifier(TrialPane())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done == true ? String(localized: "trial.done", defaultValue: "Done") : "")
    }

    // MARK: The call, the summary, what the day opens

    @ViewBuilder
    private var calls: some View {
        let open = TrackLogic.openCalls(dependencies.track.status?.calls ?? []).filter { number == 14 ? $0.gated : $0.day == number }
        ForEach(open, id: \.self) { call in
            row(top: String(localized: "trial.call.minutes", defaultValue: "\(call.minutes) minutes with Thomas"),
                title: call.gated ? String(localized: "trial.call.review", defaultValue: "Book my review call") : String(localized: "trial.call.book", defaultValue: "Talk it through"),
                symbol: "arrow.up.right") { if let url = TrackLogic.bookingURL(call) { openURL(url) } }
        }
        if number == 14, open.isEmpty { waits }
    }

    /// What the review call still waits for, in the server's own figures.
    @ViewBuilder
    private var waits: some View {
        if let status = dependencies.track.status {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "trial.call.review", defaultValue: "Book my review call")).font(FATypography.display(22, relativeTo: .title3))
                Text(String(localized: "trial.call.waits", defaultValue: "It opens with your five questionnaires (\(status.modulesDone) of \(status.modulesTotal)) and 80% of your meals photographed (\(status.mealsPct ?? 0)%)."))
                    .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(Color.white.opacity(0.86))
            }
            .fixedSize(horizontal: false, vertical: true)
            .modifier(TrialPane())
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var opens: some View {
        if let opens = face.plan.opens, let url = opens.url {
            row(top: String(localized: "trial.opens", defaultValue: "To discover today"), title: TrackLogic.text(opens.textEn, opens.textFr, locale: face.locale).map(Self.capital) ?? "") { router.open(url) }
        }
    }

    private static func capital(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    // MARK: Why

    @ViewBuilder
    private var about: some View {
        if let card = TrackLogic.card(face.day, locale: face.locale) {
            VStack(alignment: .leading, spacing: 18) {
                switch card.today {
                case .paragraph(let text)?: paragraph(nil, text)
                case .parts(let parts)?: ForEach(Array(parts.enumerated()), id: \.offset) { _, part in paragraph(part.label, part.text) }
                case nil: EmptyView()
                }
                if let tip = card.tip { paragraph(String(localized: "track.card.tip", defaultValue: "Mini tip"), tip) }
            }
            .padding(.top, 14).padding(.horizontal, 4)
        }
    }

    private func paragraph(_ title: String?, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title { Text(title).font(FATypography.display(21, relativeTo: .title3)).accessibilityAddTraits(.isHeader) }
            Text(text).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).foregroundStyle(Color.white.opacity(0.9))
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
