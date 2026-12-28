import SwiftUI

/// A score for THIS member (approved mockup, 2026-12-22): the 7-day average over the nutrient's moving colour with the last 14
/// days as one line, then why it matters to them, what was noticed, three things to try, the meals it comes from and the science.
struct ScorePage: View {
    let kind: MealScoreKind
    let mealScore: Int?

    private enum Phase { case loading, ready, failed(String) }

    @Environment(AppDependencies.self) private var dependencies
    @State private var phase: Phase = .loading
    @State private var history: [ScoreHistory.Day] = []
    @State private var meals: [MealLog] = []
    @State private var objectives: [String] = []
    @State private var patterns: [UserPattern] = []

    private static let mealsShown = 4

    private var copy: ScoreExplainerCopy { .copy(for: kind) }
    private var average: Int? { ScoreHistory.recentAvg(history, kind) }
    private var trend: ScoreHistory.Trend? { ScoreHistory.trend(history, kind) }
    private var excellent: Bool { (average ?? 0) >= 85 }
    private var why: String { ScoreWords.flowing(ScorePersonalization.whyItMatters(kind, objectives: objectives) ?? copy.whyForYou) }
    private var tips: [String] { ScorePersonalization.tips(kind, objectives: objectives, .init(avg: average, trend: trend)) }
    private var noticed: [String] { Array(PatternText.forScore(patterns, kind).compactMap(PatternText.sentence).prefix(2)) }

    var body: some View {
        FuelScene(title: kind.title, look: kind.look, bottom: 48) {
            hero
        } sheet: {
            sheet
        }
        .task { await load() }
    }

    // MARK: On the colour

    private var hero: some View {
        let shown: Double = Double(average ?? mealScore ?? 0) / 100
        return VStack(alignment: .leading, spacing: 0) {
            FuelInstrument(kind: kind.drawing, value: shown)
                .frame(height: 120)
                .padding(.horizontal, -20)
                .padding(.top, 6)
            figures.padding(.top, 14)
            if let mealScore { thisMeal(mealScore).padding(.top, 18) }
            if ScoreHistory.hasEnoughData(history, kind, min: 1) { days.padding(.top, 14) }
        }
    }

    @ViewBuilder
    private var figures: some View {
        if let average {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text(verbatim: "\(average)").font(.system(size: 104, weight: .light)).tracking(-5).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(String(localized: "scoreX.avg.title", defaultValue: "Your 7-day average"))
                    Text(direction).font(FATypography.sans(16, .semibold, relativeTo: .body))
                }
                .font(FATypography.sans(16, relativeTo: .body))
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "scoreX.avg.title", defaultValue: "Your 7-day average"))
            .accessibilityValue(String(localized: "scoreX.avg.a11y", defaultValue: "\(average) out of 100") + ", " + direction)
        } else if case .loading = phase {
            FAGatheringOrb(size: 64, onDark: true).frame(maxWidth: .infinity, minHeight: 96)
        } else if case .ready = phase {
            Text(String(localized: "scoreX.avg.empty", defaultValue: "Your 7-day average appears here.\nLog meals to build it."))
                .font(FATypography.sans(18, relativeTo: .body)).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var direction: String {
        switch trend {
        case .up: String(localized: "scoreX.trend.rising", defaultValue: "rising")
        case .down: String(localized: "scoreX.trend.falling", defaultValue: "falling")
        case .flat: String(localized: "scoreX.trend.steady", defaultValue: "steady")
        case nil: String(localized: "scoreX.trending.none", defaultValue: "building your baseline")
        }
    }

    private func thisMeal(_ score: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(String(localized: "scoreX.thisMeal.label", defaultValue: "This meal")).font(FATypography.display(24, relativeTo: .title3))
            Spacer(minLength: 12)
            FuelNumber(value: "\(score)", size: 44)
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.24)).frame(height: 1).accessibilityHidden(true) }
        .accessibilityElement(children: .combine)
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelCurve(values: ScoreHistory.series(history, kind), minSpan: 16, joinFrom: 3)
                .frame(height: 112)
                .padding(.horizontal, -10)
            Text(String(localized: "scoreX.days14", defaultValue: "The last 14 days"))
                .font(FATypography.sans(14, relativeTo: .footnote))
        }
    }

    // MARK: On the sheet

    @ViewBuilder
    private var sheet: some View {
        if case .failed(let message) = phase { failure(message) }
        ExplainSpot(ExplainFilm(score: kind))
        Text(why).font(FATypography.display(24, relativeTo: .title2)).lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(String(localized: "scoreX.whyForYou", defaultValue: "Why it matters for you") + ". " + why)
        if !noticed.isEmpty { observations }
        if excellent { congratulation } else { better }
        if !meals.isEmpty { sources }
        science
        ScoreLegalNote(withCarbs: kind == .glycemic)
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "food.error.title", defaultValue: "Couldn't load your meals")).font(FATypography.sans(17, .semibold, relativeTo: .headline))
            Text(message).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
            FuelChip(title: String(localized: "action.retry", defaultValue: "Try again")) {
                phase = .loading
                Task { await load() }
            }
        }
    }

    private var observations: some View {
        VStack(alignment: .leading, spacing: 18) {
            FuelHeading(String(localized: "scoreX.noticed", defaultValue: "What we've noticed"))
            ForEach(noticed, id: \.self) { sentence in
                let parts = ScoreWords.observation(sentence)
                VStack(alignment: .leading, spacing: 6) {
                    Text(parts.said).font(FATypography.sans(20, relativeTo: .title3)).lineSpacing(4)
                    if let evidence = parts.evidence {
                        Text(evidence).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var congratulation: some View {
        VStack(alignment: .leading, spacing: 16) {
            FuelHeading(String(localized: "scoreX.keepItUp", defaultValue: "Keep it up"))
            VStack(alignment: .leading, spacing: 10) {
                FuelInstrument(kind: kind.drawing, value: 1).frame(height: 120).padding(.horizontal, -10).padding(.bottom, 8)
                Text(String(localized: "scoreX.excellent.word", defaultValue: "Excellent")).font(FATypography.display(30, relativeTo: .title))
                Text(copy.congrats).font(FATypography.sans(18, relativeTo: .body)).lineSpacing(4)
            }
            .fixedSize(horizontal: false, vertical: true)
            .fuelGroundCard(kind.look, padding: 24, radius: 36)
            .accessibilityElement(children: .combine)
        }
    }

    private var better: some View {
        VStack(alignment: .leading, spacing: 16) {
            FuelHeading(String(localized: "scoreX.makeBetter", defaultValue: "Make it even better"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(tips.enumerated()), id: \.offset) { index, tip in
                        ScoreTipCard(text: tip, kind: kind, index: index)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelHeading(String(localized: "scoreX.source", defaultValue: "Where it comes from"))
            VStack(spacing: 4) {
                ForEach(meals) { meal in
                    if let scores = meal.scores {
                        NavigationLink(value: ScoreStep.meal(meal.id)) { ScoreMealRow(meal: meal, score: kind.value(in: scores), tint: kind.tint) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var science: some View {
        NavigationLink(value: ScoreStep.science) {
            VStack(alignment: .leading, spacing: 6) {
                FuelInstrument(kind: kind == .digestion ? .drops : kind.drawing, value: 0.46).frame(height: 112).padding(.horizontal, -10).padding(.bottom, 12)
                Text(String(localized: "scoreX.science.title", defaultValue: "Understand the science")).font(FATypography.display(28, relativeTo: .title))
                Text(copy.science.teaser).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(3)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .fuelGroundCard(kind.look, padding: 24, radius: 36)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: The reads

    /// The meals are the page; the goals and the patterns only make it more personal, so they fail quietly.
    private func load() async {
        do {
            let member = try await dependencies.members.currentMember()
            let service = dependencies.meals
            let backend = dependencies.backend
            async let recent = service.recentMeals(patientId: member.patientId)
            async let profile = try? backend.memberProfile(patientId: member.patientId)
            async let found = service.patterns(patientId: member.patientId)
            objectives = await profile?.healthGoals ?? []
            patterns = await found
            let logged = try await recent
            history = ScoreHistory.build(logged)
            meals = ScoreHistory.latest(logged, limit: Self.mealsShown)
            phase = .ready
        } catch let error as AppError {
            fail(error)
        } catch {
            fail(AppError.unknown(detail: String(describing: error)))
        }
    }

    /// A read that was cut short because the page left, or a refresh that failed over good data, changes nothing.
    private func fail(_ error: AppError) {
        guard !Task.isCancelled, history.isEmpty else { return }
        Log.error(error, in: Log.data, context: "score.load")
        phase = .failed(error.userMessage)
    }
}

/// One thing to try, on its own large card.
private struct ScoreTipCard: View {
    let text: String
    let kind: MealScoreKind
    let index: Int

    private var drawing: FuelInstrument.Kind {
        switch index {
        case 0: kind.drawing
        case 1: .drops
        default: kind == .glycemic ? .strands : .grain
        }
    }

    var body: some View {
        let tip = ScoreWords.tip(text)
        return VStack(alignment: .leading, spacing: 8) {
            Text(tip.act).font(FATypography.display(22, relativeTo: .title3)).lineSpacing(3)
            if let reason = tip.reason { Text(reason).font(FATypography.sans(15, relativeTo: .subheadline)).lineSpacing(2) }
            Spacer(minLength: 12)
            FuelInstrument(kind: drawing, value: 0.35 + 0.25 * Double(index)).frame(minHeight: 108, maxHeight: 150).padding(.horizontal, -6).layoutPriority(1)
        }
        .frame(minHeight: 200, maxHeight: .infinity, alignment: .topLeading)
        .fuelGroundCard(kind.look, padding: 20, radius: 36)
        .frame(width: 262)
        .accessibilityElement(children: .combine)
    }
}

/// A meal behind the average: its photo, its hour, its score as a line and a number.
private struct ScoreMealRow: View {
    let meal: MealLog
    let score: Int
    let tint: FuelTint

    private var moment: String {
        let day = TrendsFormat.relativeDay(ISO8601.dayString(meal.loggedAt), today: ISO8601.dayString(Date()))
        return day + ", " + HealthFormat.clock(meal.loggedAt)
    }

    var body: some View {
        HStack(spacing: 14) {
            MealPhotoView(path: meal.photoPath, width: 72, height: 72, cornerRadius: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.displayName).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).lineLimit(2)
                Text(moment).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                FuelLine(fraction: Double(score) / 100, tint: tint, onDeep: false).padding(.top, 6)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: "\(score)").font(.system(size: 28, weight: .light)).tracking(-1).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                .lineLimit(1).fixedSize()
                .frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "scoreX.meal.a11y", defaultValue: "\(meal.displayName), \(moment), \(score) out of 100"))
        .accessibilityAddTraits(.isButton)
    }
}
