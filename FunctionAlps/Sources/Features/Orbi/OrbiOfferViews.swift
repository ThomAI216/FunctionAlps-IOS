import SwiftUI

// What Orbi shows from the app, each on the ground of its kind. A tap opens it; nothing is added without its own button.

struct OrbiWorkouts: View {
    let model: OrbiModel
    let ref: String
    let items: [WorkoutLibraryItem]

    var body: some View {
        ForEach(items) { item in
            let key = ref + "|" + item.id
            VStack(spacing: 10) {
                WorkoutBigCard(item: item, lead: "", height: 210) { model.begin(item.id, entryId: nil, key: key + "|begin") }
                OrbiOfferError(model: model, key: key + "|begin")
                OrbiOffer(model: model, key: key, title: String(localized: "orbi.workout.add", defaultValue: "Add to my day"),
                          done: String(localized: "orbi.workout.added", defaultValue: "In your day."),
                          add: { model.addToDay(item, ref: ref) }, undo: { model.removeFromDay(key) })
            }
        }
    }
}

/// Exercises on their teal ground: a line each, with the way to do it one tap further, and the routine to add.
struct OrbiExercises: View {
    let model: OrbiModel
    let ref: String
    let items: [TrainingExercise]
    /// The name of the routine; nil = the muscle they work.
    let area: String?
    let title: String
    var line: String?
    @State private var opened: TrainingExercise?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var key: String { ref + "|routine" }

    var body: some View {
        OrbiDeepCard(tone: .mobility) {
            VStack(alignment: .leading, spacing: 0) {
                head.padding(.bottom, 14)
                ForEach(Array(items.enumerated()), id: \.offset) { index, exercise in
                    if index > 0 { OrbiRule() }
                    row(exercise)
                }
                OrbiRule().padding(.bottom, 12)
                OrbiOffer(model: model, key: key, title: String(localized: "orbi.routine.add", defaultValue: "Add to my routine"),
                          done: String(localized: "orbi.routine.added", defaultValue: "In your actions."),
                          add: { model.addRoutine(items, area: area, ref: ref) }, undo: { model.removeAction(key) })
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .sheet(item: $opened) { OrbiExerciseSheet(exercise: $0, theme: .day) }
    }

    private var head: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(FATypography.display(26, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
                if let line { Text(line).font(FATypography.sans(14.5, relativeTo: .footnote)).lineSpacing(3) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize { OrbiDrawing(sketch: .lean).frame(width: 128, height: 110) }
        }
    }

    private func name(_ exercise: TrainingExercise) -> String {
        ActionCardLogic.pick(exercise.name, exercise.nameFr, locale: ConsentLogic.locale()) ?? ""
    }

    private func row(_ exercise: TrainingExercise) -> some View {
        Button { opened = exercise } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name(exercise)).font(FATypography.sans(16, relativeTo: .body))
                    let muscles = BodyMap.known(exercise.primaryMuscles).map(BodyMap.label).joined(separator: ", ")
                    if !muscles.isEmpty { Text(muscles).font(FATypography.sans(14, relativeTo: .footnote)) }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
            }
            .padding(.vertical, 8).frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// One exercise: how to do it, in the practice's words.
struct OrbiExerciseSheet: View {
    let exercise: TrainingExercise
    let theme: HomeTheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        let locale = ConsentLogic.locale()
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text(ActionCardLogic.pick(exercise.name, exercise.nameFr, locale: locale) ?? "")
                    .font(FATypography.display(32, relativeTo: .title)).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                ForEach([ActionCardLogic.pick(exercise.howMd, exercise.howMdFr, locale: locale),
                         ActionCardLogic.pick(exercise.safetyMd, exercise.safetyMdFr, locale: locale)].compactMap { $0 }, id: \.self) { words in
                    Text(words).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(4).foregroundStyle(theme.ink)
                }
                if let video = (exercise.youtubeUrl ?? exercise.videoUrl).flatMap(URL.init(string:)) {
                    TalkButton(title: String(localized: "orbi.exercise.video", defaultValue: "Watch"), theme: theme, main: true) { openURL(video) }
                }
                TalkButton(title: String(localized: "action.close", defaultValue: "Close"), theme: theme, main: false) { dismiss() }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(24)
        }
        .background(theme.sheetTop.ignoresSafeArea())
    }
}

/// Reads on the covers of the Library.
struct OrbiArticles: View {
    let model: OrbiModel
    let items: [LibraryArticle]

    var body: some View {
        let covers = LibraryCovers.covers(for: items)
        ForEach(Array(items.enumerated()), id: \.offset) { index, article in
            Button { model.cover = .read(article.slug) } label: {
                CoverCard(cover: covers[index], place: CoverPlace(x: 0.74, y: 0.42, reach: 64), fade: .track, radius: 30, minHeight: 140) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(line(article)).font(FATypography.sans(14, relativeTo: .footnote))
                        Text(article.title).font(FATypography.display(23, relativeTo: .title2)).padding(.trailing, 84)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }

    /// "To read, 4 min"
    private func line(_ article: LibraryArticle) -> String {
        [OrbiTitles.kind(.showArticles), PlanLogic.minutesLabel(article.minutes)].compactMap { $0 }.joined(separator: ", ")
    }
}

struct OrbiBank: View {
    let model: OrbiModel
    let ref: String
    let cards: [ActionCardRow]

    var body: some View {
        let locale = ConsentLogic.locale()
        ForEach(cards) { card in
            let key = ref + "|" + card.id
            OrbiDeepCard(tone: .action) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(ActionCardLogic.pick(card.title, card.titleFr, locale: locale) ?? card.title).font(FATypography.display(24, relativeTo: .title2))
                    if let words = ActionCardLogic.pick(card.description, card.descriptionFr, locale: locale) {
                        Text(words).font(FATypography.sans(15, relativeTo: .callout)).lineLimit(4)
                    }
                    OrbiOffer(model: model, key: key, title: String(localized: "orbi.bank.add", defaultValue: "Add"),
                              done: String(localized: "orbi.routine.added", defaultValue: "In your actions."),
                              add: { model.add(card, ref: ref) }, undo: { model.removeAction(key) })
                        .padding(.top, 6)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Recipes found by a word: the dish itself, a tap reads it where it stands.
struct OrbiRecipes: View {
    let model: OrbiModel
    let recipes: [RecipeSuggestion]
    let prep: Bool
    @State private var open: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ForEach(recipes) { recipe in
            Button { withAnimation(reduceMotion ? nil : .spring(duration: 0.4)) { open = open == recipe.id ? nil : recipe.id } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Spacer(minLength: 56)
                    Text(recipe.title).font(FATypography.display(24, relativeTo: .title2))
                    let facts = OrbiKitchenWords.facts(recipe)
                    if !facts.isEmpty { Text(facts).font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit() }
                }
                .multilineTextAlignment(.leading)
                .foregroundStyle(Color.white)
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: 170, alignment: .bottomLeading)
                .background { ground(recipe) }
                .modifier(DeepCardRim(radius: 30))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if open == recipe.id {
                OrbiDeepCard(tone: .kitchen) {
                    OrbiRecipeDetail(model: model, id: recipe.id, portions: Int((recipe.servings ?? 2).rounded())).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                }
            }
        }
        if prep {
            FuelButton(title: String(localized: "orbi.recipes.prep", defaultValue: "Prepare ahead")) { model.cover = .prep }
        }
    }

    @ViewBuilder
    private func ground(_ recipe: RecipeSuggestion) -> some View {
        if RecipePhoto.canShow(recipe.imagePath) {
            DishGround(path: recipe.imagePath, look: .recipe(tags: recipe.tags))
        } else {
            OrbiToneGround(tone: .kitchen).overlay(alignment: .topTrailing) { FineArt(.hob).frame(width: 104, height: 104).padding(12) }
        }
    }
}

struct OrbiTips: View {
    let tips: [OrbiTip]

    var body: some View {
        ForEach(tips) { tip in
            OrbiDeepCard(tone: tone(tip)) {
                HStack(spacing: 14) {
                    Text(tip.line).font(FATypography.display(20, relativeTo: .title3))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    OrbiFigureView(figure: figure(tip)).frame(width: 84, height: 56)
                }
                .padding(.bottom, 6)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func tone(_ tip: OrbiTip) -> OrbiTone {
        switch tip {
        case .water, .waterBetweenDrinks, .lastCoffeeEarlier: .drink
        case .walkAfterMeal, .walkNextDay, .breakFromSitting, .easyDay: .move
        case .eatBeforeGoingOut, .proteinBreakfast, .vegetablesNextDay, .lightDinner: .meal
        case .earlyNight: .sleep
        case .daylight: .answer
        case .breathe: .quiet
        }
    }

    private func figure(_ tip: OrbiTip) -> OrbiFigure {
        switch tip {
        case .water, .waterBetweenDrinks, .lastCoffeeEarlier: .sketch(.cups(1))
        case .walkAfterMeal, .walkNextDay: .art(.mind)
        case .breakFromSitting, .easyDay: .art(.move)
        case .eatBeforeGoingOut, .proteinBreakfast, .vegetablesNextDay, .lightDinner: .art(.cloud)
        case .earlyNight: .art(.sleep)
        case .daylight: .art(.sun)
        case .breathe: .art(.breath)
        }
    }
}
