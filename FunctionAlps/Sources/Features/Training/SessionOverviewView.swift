import SwiftUI

/// The prescribed session, opened from the habit that carries it or from `functionalps://training/<id>`: the first
/// exercise's tutorial on top, the session at a glance, "Start", and the exercises underneath — each opens its own page.
/// Every word is the practice's (CLAUDE.md rule 6); the app lays them out.
struct SessionOverviewView: View {
    let sessionId: String

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var playing = false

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
        .fullScreenCover(isPresented: $playing) {
            if let session = training.session(sessionId) {
                TrainingRunFlow(session: session) { playing = false }
            }
        }
    }

    @ViewBuilder
    private func content(_ session: TrainingSession) -> some View {
        if let first = session.blocks.first {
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
                chip(String(localized: "action.minutes", defaultValue: "\(TrainingLogic.minutes(session)) min"), symbol: "clock")
                chip(String(localized: "training.exercises.count", defaultValue: "\(session.blocks.count) exercises"), symbol: "list.number")
            }
            .padding(.top, 4)
        }
        if session.blocks.isEmpty {
            FACard {
                FAEmptyState(title: String(localized: "training.empty.title", defaultValue: "No exercises yet"),
                             message: String(localized: "training.empty.message", defaultValue: "Your practitioner hasn't added exercises to this session."),
                             systemImage: "figure.strengthtraining.traditional")
            }
        } else {
            FAButton(title: String(localized: "training.start", defaultValue: "Start the session")) { playing = true }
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
