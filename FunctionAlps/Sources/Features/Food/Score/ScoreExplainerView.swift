import SwiftUI

/// One of the three food scores, opened as a sheet from wherever its number stands (a meal, the macro pages, Trends, the end of a
/// capture). It holds its own stack: the science and the meals open inside it, and going back returns to the score.
struct ScoreExplainerView: View {
    let kind: MealScoreKind
    /// The score of the meal it was opened from.
    var mealScore: Int? = nil

    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var path: [ScoreStep]

    init(kind: MealScoreKind, mealScore: Int? = nil) {
        self.kind = kind
        self.mealScore = mealScore
        #if DEBUG
        _path = State(initialValue: Showcase.screen == .scoreScience ? [.science] : [])
        #else
        _path = State(initialValue: [])
        #endif
    }

    /// What is open behind the sheet.
    private var behind: [[Route]] { [router.homePath, router.trendsPath, router.foodPath, router.libraryPath, router.profilePath] }

    var body: some View {
        NavigationStack(path: $path) {
            ScorePage(kind: kind, mealScore: mealScore)
                .navigationDestination(for: ScoreStep.self) { step in
                    Group {
                        switch step {
                        case .science: ScoreSciencePage(kind: kind)
                        case .meal(let id): MealDetailView(mealId: id)
                        }
                    }
                    .faSwipeBack()
                }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        // A meal's own links (a message about it) open on the tab behind: the sheet makes way for them.
        .onChange(of: behind) { dismiss() }
    }
}

enum ScoreStep: Hashable {
    case science
    case meal(String)
}

extension MealScoreKind {
    /// The moving colour, the white drawing and the line of the nutrient the score speaks about.
    var look: FuelGround.Look {
        switch self {
        case .digestion: .fibre
        case .inflammation: .fat
        case .glycemic: .carbs
        }
    }

    var drawing: FuelInstrument.Kind {
        switch self {
        case .digestion: .strands
        case .inflammation: .oil
        case .glycemic: .grain
        }
    }

    var tint: FuelTint {
        switch self {
        case .digestion: .fibre
        case .inflammation: .fat
        case .glycemic: .carbs
        }
    }
}

/// MANDATORY on every surface that shows a score (legal pack 07): the wording comes verbatim from `ScoreLegal`.
struct ScoreLegalNote: View {
    var withCarbs = false
    /// At the foot of a score's own card: small and quiet, in white (owner, 2026-12-24).
    var inCard = false
    @Environment(\.groundInk) private var ground

    var body: some View {
        VStack(alignment: .leading, spacing: inCard ? 4 : 8) {
            Text(ScoreLegal.aboutBody)
            if withCarbs { Text(ScoreLegal.carbNote) }
        }
        .font(FATypography.sans(inCard ? 11.5 : 13, relativeTo: .footnote)).lineSpacing(inCard ? 1.5 : 3)
        .multilineTextAlignment(.leading)
        .foregroundStyle(inCard ? Color.white.opacity(0.92) : ground.muted)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
