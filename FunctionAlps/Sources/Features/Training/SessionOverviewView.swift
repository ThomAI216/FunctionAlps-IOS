import SwiftUI

/// The prescribed session, opened from the habit that carries it or from `functionalps://training/<id>`: the first
/// exercise's tutorial on top, the session at a glance, "Start", and the exercises underneath — each opens its own page.
/// Every word is the practice's (CLAUDE.md rule 6); the app lays them out.
struct SessionOverviewView: View {
    let sessionId: String
    /// The calendar entry this session was opened from (Home, a reminder); finishing it marks the entry done.
    let entryId: String?

    init(sessionId: String, entryId: String? = nil) {
        self.sessionId = sessionId
        self.entryId = entryId
    }

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var cover: Cover?
    @State private var openedAt = Date()

    private enum Cover: Identifiable { case run, videoDone; var id: Int { self == .run ? 0 : 1 } }

    private var locale: String { TodayFocus.locale() }

    var body: some View {
        let training = dependencies.training
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                TrainingBackRow(title: String(localized: "training.back", defaultValue: "Back"))
                switch training.phase(for: sessionId) {
                case .idle, .loading:
                    FALoadingState(message: String(localized: "training.loading", defaultValue: "Loading your session…"))
                case .failed(let message):
                    FACard {
                        FAErrorState(title: String(localized: "training.error.title", defaultValue: "Couldn't load your session"), message: message) {
                            Task { await training.load(sessionId: sessionId, force: true) }
                        }
                    }
                case .unavailable:
                    FACard {
                        FAEmptyState(title: String(localized: "training.unavailable.title", defaultValue: "This session isn't available"),
                                     message: String(localized: "training.unavailable.message", defaultValue: "It may have been changed or removed by your practitioner."),
                                     systemImage: "figure.strengthtraining.traditional")
                    }
                case .loaded(let session):
                    content(session)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .faWall()
        .toolbar(.hidden, for: .navigationBar)
        .task { await training.load(sessionId: sessionId) }
        .refreshable { await training.load(sessionId: sessionId, force: true) }
        .fullScreenCover(item: $cover) { which in
            if let session = training.session(sessionId) {
                switch which {
                case .run: TrainingRunFlow(session: session, entryId: entryId) { cover = nil }
                case .videoDone: SessionFinishView(videoWorkout: session, openedAt: openedAt, entryId: entryId) { cover = nil }
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ session: TrainingSession) -> some View {
        let plan = TrainingLogic.overviewPlan(session)
        if plan.showsVideo, let id = TrainingLogic.videoID(of: session) {
            TrainingMediaView(media: .youtube(id: id), thumbnail: nil, title: session.title)
        } else if let first = session.blocks.first {
            TrainingMediaView(media: TrainingLogic.media(for: first), thumbnail: TrainingLogic.thumbnail(for: first),
                              title: TrainingLogic.name(first, locale: locale))
        }
        VStack(alignment: .leading, spacing: 6) {
            Text(session.title).font(FATypography.display(26, relativeTo: .title)).foregroundStyle(FAColor.ink)
                .accessibilityAddTraits(.isHeader)
            if let goal = session.goal?.trimmingCharacters(in: .whitespacesAndNewlines), !goal.isEmpty {
                Text(goal).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(FAColor.inkSecondary)
            }
            HStack(spacing: 8) {
                if plan.showsExercises || (session.estMinutes ?? 0) > 0 {
                    chip(String(localized: "action.minutes", defaultValue: "\(TrainingLogic.minutes(session)) min"), symbol: "clock")
                }
                if plan.showsExercises {
                    chip(String(localized: "training.exercises.count", defaultValue: "\(session.blocks.count) exercises"), symbol: "list.number")
                }
                ForEach(TrainingLogic.tags(level: session.level, focus: session.focus), id: \.self) { tag in
                    chip(tag, symbol: "tag")
                }
            }
            .padding(.top, 4)
        }
        ForEach(Array(TrainingLogic.paragraphs(session.descriptionMd).enumerated()), id: \.offset) { _, paragraph in
            Text(TrainingLogic.inline(paragraph)).font(FATypography.sans(14.5, relativeTo: .body)).foregroundStyle(FAColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        if !session.takeaways.isEmpty { takeaways(session.takeaways) }
        if plan.primary == .markDone {
            if !plan.showsVideo {
                FACard {
                    FAEmptyState(title: String(localized: "training.empty.title", defaultValue: "No exercises yet"),
                                 message: String(localized: "training.empty.message", defaultValue: "Your practitioner hasn't added exercises to this session."),
                                 systemImage: "figure.strengthtraining.traditional")
                }
            } else {
                FAButton(title: String(localized: "training.video.done", defaultValue: "I did this workout")) { cover = .videoDone }
            }
        } else {
            FAButton(title: String(localized: "training.start", defaultValue: "Start the session")) { cover = .run }
            VStack(alignment: .leading, spacing: 8) {
                TrainingLabel(text: String(localized: "training.exercises", defaultValue: "Exercises")).padding(.top, 6)
                FACard(padded: false) {
                    VStack(spacing: 0) {
                        ForEach(Array(session.blocks.enumerated()), id: \.element.id) { offset, block in
                            if offset > 0 { Divider().overlay(FAColor.separator).padding(.leading, 56) }
                            row(block, number: offset + 1, sessionId: session.id)
                        }
                    }
                }
            }
        }
    }

    private func takeaways(_ lines: [String]) -> some View {
        FACard {
            VStack(alignment: .leading, spacing: 10) {
                TrainingLabel(text: String(localized: "training.video.takeaways", defaultValue: "What to take from it"))
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(FAColor.forest).accessibilityHidden(true)
                        Text(TrainingLogic.inline(line)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(FAColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ block: TrainingBlock, number: Int, sessionId: String) -> some View {
        Button { router.push(.trainingExercise(sessionId: sessionId, blockId: block.id)) } label: {
            HStack(spacing: 12) {
                Text("\(number)")
                    .font(FATypography.sans(13, .bold, relativeTo: .footnote)).foregroundStyle(FAColor.forest)
                    .frame(width: 32, height: 32).background(FAColor.forestGlow, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(TrainingLogic.name(block, locale: locale))
                        .font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(FAColor.ink)
                        .multilineTextAlignment(.leading)
                    Text(TrainingLogic.summary(block) + " · " + block.levelValue.title)
                        .font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(FAColor.inkSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(FAColor.inkMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "training.row.hint", defaultValue: "Opens the exercise"))
    }

    private func chip(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(FATypography.sans(12, .semibold, relativeTo: .caption)).foregroundStyle(FAColor.ink)
            .faFrost(cornerRadius: 12, horizontal: 10, vertical: 5)
    }
}
