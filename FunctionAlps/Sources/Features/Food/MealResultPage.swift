import SwiftUI

/// The meal once it is read (owner, 2026-12-23): the plate across the top with its name, then on the cream sheet its energy and macros on
/// the moving green, the foods, the three scores, and one button.
struct MealResultPage: View {
    @Bindable var model: CaptureViewModel
    let onFinish: () -> Void
    /// Non-nil while more photos wait in the batch: the primary button becomes "Next meal · X of N".
    var onNext: (() -> Void)? = nil

    @Environment(AppDependencies.self) private var dependencies
    @State private var lens: ProtocolLayer?
    private var meal: MealLog? { model.displayed }
    private var numbersReady: Bool { meal?.status == .complete && meal?.scores != nil }
    private var editing: Bool { model.edit?.editing ?? false }
    private var reanalyzing: Bool { model.edit?.reanalyzing ?? false }
    private var needsAttention: Bool { if case .attention = model.phase { return true } else { return false } }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                MealPlateTop(photo: model.request.input.photos.first.flatMap(UIImage.init(data:)), meal: meal)
                VStack(alignment: .leading, spacing: 16) {
                    if needsAttention, let meal {
                        attention(meal)
                    } else {
                        MealNumbersCard(meal: meal, ready: numbersReady).opacity(reanalyzing ? 0.5 : 1)
                        foods
                        if numbersReady, !editing, let scores = meal?.scores {
                            MealScoresPane(scores: scores).opacity(reanalyzing ? 0.5 : 1)
                        }
                    }
                    if !editing { next }
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity)
                .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)) }
                .reportsUnderClock()
                .padding(.top, -36)
            }
        }
        .ignoresSafeArea(edges: .top)
        .clockVeil()
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .task(id: meal?.items.map(\.name) ?? []) {
            let layer = lens ?? ProtocolLayer(protocols: dependencies.protocols, members: dependencies.members)
            lens = layer
            await layer.update(items: meal?.items ?? [])
        }
        .sheet(item: Binding(get: { lens?.why }, set: { lens?.why = $0 })) { flag in
            ProtocolWhySheet(flag: flag).presentationDetents([.medium]).presentationDragIndicator(.visible)
        }
        .overlay(alignment: .bottom) {
            if let food = model.edit?.learnedFood {
                LearnedToast(food: food) { model.edit?.learnedFood = nil }
                    .padding(.horizontal, 16).padding(.bottom, 24)
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.15), value: model.edit?.learnedFood)
    }

    @ViewBuilder private var foods: some View {
        if editing, let edit = model.edit {
            MealItemsEditor(model: edit).fuelPane(radius: 28, padding: 18)
        } else if let meal, !meal.items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "meal.items.title", defaultValue: "On the plate"))
                    .font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                    .accessibilityAddTraits(.isHeader)
                if numbersReady, let flags = lens?.flags, flags.isEmpty { ProtocolFitsLine() }
                MealItemRows(items: meal.items, numbersReady: numbersReady && !reanalyzing, protocolFlags: lens?.flags) { lens?.why = $0 }
                if numbersReady { FlagLegend(flags: FoodFlag.flags(in: meal.items)) }
                if let edit = model.edit { MealAdjustBar(model: edit) }
            }
            .fuelPane(radius: 28, padding: 18)
        }
    }

    @ViewBuilder private var next: some View {
        if let onNext, let position = model.request.nextPosition {
            FuelButton(title: String(localized: "capture.nextMeal", defaultValue: "Next meal · \(position) of \(model.request.total)")) {
                model.edit?.persistOnExit()
                onNext()
            }
            quiet(String(localized: "capture.stopQueue", defaultValue: "Stop · finish the rest later")) {
                model.edit?.persistOnExit()
                onFinish()
            }
        } else if needsAttention {
            // The question above carries the main button; leaving is the quiet way out.
            quiet(String(localized: "capture.keep", defaultValue: "Keep it as is"), action: onFinish)
        } else {
            FuelButton(title: String(localized: "capture.goHome", defaultValue: "Go back to home")) {
                model.edit?.persistOnExit()
                onFinish()
            }
        }
    }

    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The last tier of the pipeline: ask the person. Not an error state. The same describe machine as the Food tab; what differs is where
    /// the answer goes: a row already exists and is waiting to be filled in.
    private func attention(_ meal: MealLog) -> some View {
        let copy = AnalysisFailureCopy.copy(status: meal.status, rawError: meal.analysisError)
        return VStack(alignment: .leading, spacing: 12) {
            Text(copy.title).font(FATypography.display(25, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(copy.body).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
            DictationCard(model: model.describe, analyseTitle: String(localized: "food.describe.analyse", defaultValue: "Analyse"), busy: model.submitting) {
                model.submitDescription()
            }
            if let error = model.submitError {
                Text(error).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink)
            }
            if !meal.photoPaths.isEmpty {
                quiet(String(localized: "capture.retryPhoto", defaultValue: "Or try the photo again")) { model.retryPhoto() }
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Its pieces

/// The plate across the top of the page, its name on it.
private struct MealPlateTop: View {
    let photo: UIImage?
    let meal: MealLog?

    var body: some View {
        Color.clear
            .frame(height: 360)
            .frame(maxWidth: .infinity)
            .background {
                // The picture fills more than its place: it is cut to it here.
                Color.clear.overlay { picture }.overlay {
                    LinearGradient(stops: [.init(color: .black.opacity(0.28), location: 0), .init(color: .clear, location: 0.35), .init(color: .black.opacity(0.66), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                }
                .clipped()
                .stretchesOnPull()
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    if photo == nil {
                        Text(String(localized: "meal.mockup", defaultValue: "Mockup image · to illustrate your plate"))
                            .font(FATypography.sans(13, relativeTo: .footnote))
                    }
                    Text(meal?.displayName ?? String(localized: "capture.scanning.plate", defaultValue: "Scanning your plate…"))
                        .font(FATypography.display(32, relativeTo: .largeTitle))
                        .lineLimit(3).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 20).padding(.bottom, 54)
            }
    }

    @ViewBuilder private var picture: some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFill()
        } else {
            FuelGround(.green)
                .overlay {
                    AsyncImage(url: MealPlaceholderImage.url(mealType: meal?.mealType, dishName: meal?.name ?? "")) { phase in
                        if case .success(let image) = phase { image.resizable().scaledToFill() }
                    }
                }
        }
    }
}

/// The meal's energy and macros. Before they are known the card says what is happening: a zero would read as a fact.
private struct MealNumbersCard: View {
    let meal: MealLog?
    let ready: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if ready, let meal {
                FuelNumber(value: "\(Int((meal.totalCalories ?? 0).rounded()))", unit: String(localized: "recipe.kcal", defaultValue: "kcal"), size: 60)
                HStack(alignment: .top, spacing: 12) {
                    part(String(localized: "macros.protein", defaultValue: "Protein"), meal.totalProteinG, .protein)
                    part(String(localized: "macros.carbs", defaultValue: "Carbs"), meal.totalCarbsG, .carbs)
                    part(String(localized: "macros.fats", defaultValue: "Fats"), meal.totalFatG, .fat)
                }
                Label(String(localized: "meal.logged", defaultValue: "Logged to your day"), systemImage: "checkmark")
                    .font(FATypography.sans(15, relativeTo: .callout))
            } else {
                HStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text(meal?.items.isEmpty == false
                        ? String(localized: "meal.working.pricing", defaultValue: "Looking up the nutrition…")
                        : String(localized: "meal.working.reading", defaultValue: "Reading your plate…"))
                        .font(FATypography.sans(17, relativeTo: .body))
                }
                .frame(minHeight: 60)
            }
        }
        .fuelGroundCard(.green, padding: 22, radius: 32)
        .animation(.easeInOut(duration: 0.5), value: ready)
    }

    private func part(_ name: String, _ grams: Double?, _ tint: FuelTint) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Capsule().fill(tint.onColour).frame(height: 4).accessibilityHidden(true)
            FuelNumber(value: grams.map { "\(Int($0.rounded()))" } ?? "–", unit: "g", size: 26)
            Text(name).font(FATypography.sans(14, relativeTo: .footnote)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The three scores, a line each with what it says; a tap explains it.
private struct MealScoresPane: View {
    let scores: MealScores
    @State private var explaining: MealScoreKind?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "meal.scores.title", defaultValue: "How this meal reads"))
                .font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(MealScoreKind.allCases) { kind in
                if kind != MealScoreKind.allCases.first { Rectangle().fill(HomeTheme.day.ink.opacity(0.1)).frame(height: 0.7) }
                line(kind)
            }
        }
        .fuelPane(radius: 28, padding: 18)
        .sheet(item: $explaining) { kind in
            ScoreExplainerView(kind: kind, mealScore: kind.value(in: scores))
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private func line(_ kind: MealScoreKind) -> some View {
        let value = kind.value(in: scores)
        return Button { explaining = kind } label: {
            HStack(spacing: 14) {
                ScoreWheel(value: value, color: kind.color, size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(kind.title).font(FATypography.sans(17, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(kind.verdict(value)).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(kind.title): \(value) out of 100. \(kind.verdict(value))")
    }
}
