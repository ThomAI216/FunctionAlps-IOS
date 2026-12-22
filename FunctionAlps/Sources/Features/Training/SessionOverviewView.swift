import SwiftUI

/// The prescribed session, opened from the habit that carries it or from `functionalps://training/<id>`: a dark hero with
/// the body lit where it works, then a sheet with the video or the exercises (each opens its own page), the muscles,
/// what you need and what to take from it, and "Start workout" pinned at the bottom.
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
    @State private var videoStart = 0
    @Environment(\.dismiss) private var dismiss

    private enum Cover: Identifiable { case run, videoDone; var id: Int { self == .run ? 0 : 1 } }

    private var locale: String { TodayFocus.locale() }

    var body: some View {
        let training = dependencies.training
        Group {
            if case .loaded(let session) = training.phase(for: sessionId) {
                page(session)
            } else {
                waiting(training)
            }
        }
        .task { await training.load(sessionId: sessionId) }
        .fullScreenCover(item: $cover) { which in
            if let session = training.session(sessionId) {
                switch which {
                case .run: TrainingRunFlow(session: session, entryId: entryId) { cover = nil }
                case .videoDone: SessionFinishView(videoWorkout: session, openedAt: openedAt, entryId: entryId) { cover = nil }
                }
            }
        }
    }

    /// Loading, failed and unavailable: the plain page on the wall.
    private func waiting(_ training: TrainingService) -> some View {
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
                case .loaded:
                    EmptyView()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .faWall()
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await training.load(sessionId: sessionId, force: true) }
    }

    /// The loaded workout. The navigation bar stays, in the hero's green: it keeps the status bar light on the dark top
    /// and legible once the cream sheet scrolls under it.
    private func page(_ session: TrainingSession) -> some View {
        let plan = TrainingLogic.overviewPlan(session)
        return ScrollViewReader { scroller in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    WorkoutHero(session: session, planned: plannedText)
                    creamSheet(session, plan: plan)
                }
            }
            .refreshable { await dependencies.training.load(sessionId: sessionId, force: true) }
            .safeAreaInset(edge: .bottom, spacing: 0) { startBar(plan, scroller: scroller) }
        }
        .background {
            VStack(spacing: 0) {
                WorkoutHero.ground
                FAColor.warm
            }
            .ignoresSafeArea()
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(WorkoutHero.ground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.white)
                        .frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .accessibilityLabel(String(localized: "training.back", defaultValue: "Back"))
            }
        }
    }

    private static let videoAnchor = "workout-video"

    private func creamSheet(_ session: TrainingSession, plan: TrainingLogic.OverviewPlan) -> some View {
        let muscles = TrainingLogic.muscles(of: session)
        let primary = muscles.primary.filter(BodyMap.muscleKeys.contains)
        let secondary = muscles.secondary.filter(BodyMap.muscleKeys.contains)
        let equipment = TrainingLogic.equipment(of: session)
        let shape = UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
        return VStack(alignment: .leading, spacing: 28) {
            if plan.showsVideo, let id = TrainingLogic.videoID(of: session) {
                WorkoutVideoCard(videoID: id, title: session.title, startRequest: videoStart)
                    .id(Self.videoAnchor)
            }
            about(session)
            if plan.showsExercises {
                WorkoutSection(title: String(localized: "training.overview.exercises", defaultValue: "The exercises")) {
                    WorkoutExerciseList(blocks: session.blocks, locale: locale) { block in
                        router.push(.trainingExercise(sessionId: session.id, blockId: block.id))
                    }
                }
            } else if !plan.showsVideo {
                FAEmptyState(title: String(localized: "training.empty.title", defaultValue: "No exercises yet"),
                             message: String(localized: "training.empty.message", defaultValue: "Your practitioner hasn't added exercises to this session."),
                             systemImage: "figure.strengthtraining.traditional")
            }
            if !primary.isEmpty || !secondary.isEmpty {
                WorkoutSection(title: String(localized: "training.overview.muscles", defaultValue: "Muscles you work")) {
                    WorkoutMusclesCard(primary: primary, secondary: secondary)
                }
            }
            if !equipment.isEmpty {
                WorkoutSection(title: String(localized: "training.equipment", defaultValue: "You'll need")) {
                    WorkoutEquipmentPills(keys: equipment)
                }
            }
            if !session.takeaways.isEmpty {
                WorkoutSection(title: String(localized: "training.video.takeaways", defaultValue: "What to take from it")) {
                    WorkoutTakeaways(lines: session.takeaways)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        // Without the pinned bar, the last block still has to clear the floating tab bar.
        .padding(.bottom, hasStartBar(plan) ? 16 : FASpacing.navBarClearance)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FAColor.warm, in: shape)
        .padding(.top, -30)
    }

    /// The practice's goal and description, when it wrote any.
    @ViewBuilder
    private func about(_ session: TrainingSession) -> some View {
        let goal = session.goal?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let paragraphs = TrainingLogic.paragraphs(session.descriptionMd)
        if !goal.isEmpty || !paragraphs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if !goal.isEmpty {
                    Text(goal).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(FAColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(TrainingLogic.inline(paragraph)).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(FAColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func hasStartBar(_ plan: TrainingLogic.OverviewPlan) -> Bool { plan.showsExercises || plan.showsVideo }

    /// Exercises start the player (which logs the run itself, so no tick). A video-only workout starts its video in the
    /// page, and the tick opens the finish sheet.
    @ViewBuilder
    private func startBar(_ plan: TrainingLogic.OverviewPlan, scroller: ScrollViewProxy) -> some View {
        if plan.primary == .startSession {
            WorkoutStartBar(onStart: { cover = .run }, onDone: nil)
        } else if plan.showsVideo {
            WorkoutStartBar(onStart: {
                withAnimation { scroller.scrollTo(Self.videoAnchor, anchor: .top) }
                videoStart += 1
            }, onDone: { cover = .videoDone })
        }
    }

    /// Only for a calendar entry that is today's and still open.
    private var plannedText: String? {
        guard let entryId,
              let entry = dependencies.schedule.entries.first(where: { $0.id.lowercased() == entryId.lowercased() }),
              entry.isOpen, entry.scheduledOn == ISO8601.dayString(Date(), calendar: .current) else { return nil }
        if let time = ScheduleLogic.timeText(entry) {
            return String(localized: "training.planned.todayAt", defaultValue: "Planned for today, \(time)")
        }
        return String(localized: "training.planned.today", defaultValue: "Planned for today")
    }
}
