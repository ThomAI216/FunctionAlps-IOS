import SwiftUI

/// One exercise of the session: its tutorial, how to do it, what to be careful about, the cues, and the muscle map.
/// The level switch reads "beginner · intermediate · advanced": the server sends the variation of the level the practice
/// prescribed, so that level shows its own words and the others show the exercise's general ones (nothing is invented).
struct ExerciseDetailView: View {
    let sessionId: String
    let blockId: String

    @Environment(AppDependencies.self) private var dependencies
    @State private var level: TrainingLevel?

    private var locale: String { TodayFocus.locale() }

    var body: some View {
        let training = dependencies.training
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                TrainingBackRow(title: String(localized: "training.exercises.back", defaultValue: "Session"))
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
                    missing
                case .loaded(let session):
                    if let block = session.block(id: blockId) { page(block) } else { missing }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .faWall()
        .toolbar(.hidden, for: .navigationBar)
        .task { await training.load(sessionId: sessionId) }
    }

    private var missing: some View {
        FACard {
            FAEmptyState(title: String(localized: "training.exercise.missing", defaultValue: "This exercise is no longer in your session"),
                         message: String(localized: "training.unavailable.message", defaultValue: "It may have been changed or removed by your practitioner."),
                         systemImage: "figure.strengthtraining.traditional")
        }
    }

    @ViewBuilder
    private func page(_ block: TrainingBlock) -> some View {
        let shown = level ?? block.levelValue
        let prescribed = shown == block.levelValue
        let name = prescribed ? TrainingLogic.name(block, locale: locale) : TrainingLogic.exerciseName(block.exercise, locale: locale)
        let steps = prescribed ? TrainingLogic.howSteps(block, locale: locale) : TrainingLogic.baseSteps(block.exercise, locale: locale)
        let safety = TrainingLogic.safetyNotes(block, locale: locale)
        let cues = TrainingLogic.cues(block.exercise, locale: locale)

        TrainingMediaView(media: TrainingLogic.media(for: block), thumbnail: TrainingLogic.thumbnail(for: block), title: name)

        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(FATypography.display(26, relativeTo: .title)).foregroundStyle(FAColor.ink).accessibilityAddTraits(.isHeader)
            Text(TrainingLogic.summary(block)).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(FAColor.forest)
            if let note = block.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                Text(note).font(FATypography.sans(13.5, relativeTo: .callout)).foregroundStyle(FAColor.ink).padding(.top, 2)
            }
        }

        FASegmentedControl(options: TrainingLevel.allCases, selection: shown, title: { $0.title }, onSelect: { level = $0 })
        if !prescribed {
            Text(String(localized: "training.level.prescribed", defaultValue: "Your practitioner prescribed the \(block.levelValue.title.lowercased()) level for this session."))
                .font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(FAColor.inkSecondary)
        }

        if !steps.isEmpty {
            FACard {
                VStack(alignment: .leading, spacing: 10) {
                    TrainingLabel(text: String(localized: "training.how", defaultValue: "How to do it"))
                    ForEach(Array(steps.enumerated()), id: \.offset) { offset, step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(offset + 1)").font(FATypography.sans(12, .bold, relativeTo: .caption)).foregroundStyle(FAColor.forest)
                                .frame(width: 22, height: 22).background(FAColor.forestGlow, in: Circle())
                            Text(TrainingLogic.inline(step)).font(FATypography.sans(14.5, relativeTo: .body)).foregroundStyle(FAColor.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }

        if !safety.isEmpty {
            FACard {
                VStack(alignment: .leading, spacing: 8) {
                    Label(String(localized: "training.safety", defaultValue: "Be careful").uppercased(), systemImage: "exclamationmark.triangle.fill")
                        .font(FATypography.sans(10, .bold, relativeTo: .caption2)).tracking(0.9).foregroundStyle(FAColor.warning)
                    ForEach(Array(safety.enumerated()), id: \.offset) { _, note in
                        Text(TrainingLogic.inline(note)).font(FATypography.sans(14, relativeTo: .body)).foregroundStyle(FAColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }

        if !cues.isEmpty {
            FACard {
                VStack(alignment: .leading, spacing: 8) {
                    TrainingLabel(text: String(localized: "training.cues", defaultValue: "Cues"))
                    ForEach(Array(cues.enumerated()), id: \.offset) { _, cue in
                        Label(cue, systemImage: "checkmark.circle")
                            .font(FATypography.sans(14, relativeTo: .body)).foregroundStyle(FAColor.ink)
                    }
                }
            }
        }

        if !BodyMap.known(block.exercise.primaryMuscles + block.exercise.secondaryMuscles).isEmpty {
            FACard {
                VStack(alignment: .leading, spacing: 10) {
                    TrainingLabel(text: String(localized: "training.muscles.title", defaultValue: "Muscles worked"))
                    BodyMapView(primary: block.exercise.primaryMuscles, secondary: block.exercise.secondaryMuscles)
                }
            }
        }

        if !block.exercise.equipment.isEmpty {
            Text(String(localized: "training.equipment", defaultValue: "You'll need") + ": "
                 + block.exercise.equipment.map { $0.replacingOccurrences(of: "_", with: " ") }.joined(separator: ", "))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(FAColor.inkSecondary)
        }
    }
}
