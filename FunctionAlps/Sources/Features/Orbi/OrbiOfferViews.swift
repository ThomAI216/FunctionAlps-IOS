import SwiftUI

// What Orbi shows from the app, with the existing art. A tap opens it; nothing is added without its own button.

/// "Add" then "Added · Undo" under something offered.
struct OrbiAddRow: View {
    let model: OrbiModel
    let key: String
    let title: String
    let done: String
    let theme: HomeTheme
    let add: () -> Void
    let undo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.added.contains(key) {
                HStack {
                    Text(done).font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(theme.ink)
                    Spacer()
                    TalkLink(title: String(localized: "story.undo", defaultValue: "Undo"), theme: theme, action: undo)
                }
            } else {
                TalkButton(title: title, theme: theme, main: false, busy: model.busy.contains(key), action: add)
                    .disabled(model.busy.contains(key))
            }
            if let error = model.offerErrors[key] {
                Text(error).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct OrbiWorkouts: View {
    let model: OrbiModel
    let ref: String
    let items: [WorkoutLibraryItem]
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router

    var body: some View {
        ForEach(items) { item in
            let key = ref + "|" + item.id
            VStack(spacing: 8) {
                WorkoutBigCard(item: item, lead: "", height: 210) { router.push(.training(item.id.lowercased())) }
                OrbiAddRow(model: model, key: key, title: String(localized: "orbi.workout.add", defaultValue: "Add to my day"),
                           done: String(localized: "orbi.workout.added", defaultValue: "In your day."), theme: theme,
                           add: { model.addToDay(item, ref: ref) }, undo: { model.removeFromDay(key) })
            }
        }
    }
}

struct OrbiExercises: View {
    let model: OrbiModel
    let ref: String
    let key: String
    let items: [TrainingExercise]
    /// The name of the routine; nil = the muscle they work.
    let area: String?
    let theme: HomeTheme
    @State private var opened: TrainingExercise?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(items) { exercise in row(exercise) }
            OrbiAddRow(model: model, key: key, title: String(localized: "orbi.routine.add", defaultValue: "Add to my routine"),
                       done: String(localized: "orbi.routine.added", defaultValue: "In your actions."), theme: theme,
                       add: { model.addRoutine(items, area: area, ref: ref) }, undo: { model.removeAction(key) })
        }
        .padding(16)
        .modifier(HomeGlass(theme: theme, radius: 26))
        .sheet(item: $opened) { OrbiExerciseSheet(exercise: $0, theme: theme) }
    }

    private func name(_ exercise: TrainingExercise) -> String {
        ActionCardLogic.pick(exercise.name, exercise.nameFr, locale: ConsentLogic.locale()) ?? ""
    }

    private func row(_ exercise: TrainingExercise) -> some View {
        Button { opened = exercise } label: {
            HStack(spacing: 14) {
                AsyncImage(url: exercise.thumbUrl.flatMap(URL.init(string:))) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    FuelGround(.sport).overlay { FineArt(.move).padding(6) }
                }
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name(exercise)).font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(theme.ink)
                    Text(BodyMap.known(exercise.primaryMuscles).map(BodyMap.label).joined(separator: ", "))
                        .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

struct OrbiArticles: View {
    let items: [LibraryArticle]
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router

    var body: some View {
        ForEach(items) { article in
            Button { router.push(.read(article.slug)) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    FineArt(LibraryTopicArt.art(for: article.tags.first).kind).frame(height: 84)
                    Text(article.title).font(FATypography.display(26, relativeTo: .title2))
                    if !article.summary.isEmpty { Text(article.summary).font(FATypography.sans(15, relativeTo: .callout)).lineLimit(3) }
                }
                .multilineTextAlignment(.leading)
                .fuelGroundCard(LibraryTopicArt.look(for: article.tags.first), padding: 20, radius: 36)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }
}

struct OrbiBank: View {
    let model: OrbiModel
    let ref: String
    let cards: [ActionCardRow]
    let theme: HomeTheme

    var body: some View {
        let locale = ConsentLogic.locale()
        ForEach(cards) { card in
            let key = ref + "|" + card.id
            VStack(alignment: .leading, spacing: 8) {
                Text(ActionCardLogic.pick(card.title, card.titleFr, locale: locale) ?? card.title)
                    .font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(theme.ink)
                if let words = ActionCardLogic.pick(card.description, card.descriptionFr, locale: locale) {
                    Text(words).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.muted).lineLimit(4)
                }
                OrbiAddRow(model: model, key: key, title: String(localized: "orbi.bank.add", defaultValue: "Add"),
                           done: String(localized: "orbi.routine.added", defaultValue: "In your actions."), theme: theme,
                           add: { model.add(card, ref: ref) }, undo: { model.removeAction(key) })
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .modifier(HomeGlass(theme: theme, radius: 26))
        }
    }
}

struct OrbiRecipes: View {
    let recipes: [RecipeSuggestion]
    let prep: Bool
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router

    var body: some View {
        ForEach(recipes) { recipe in
            Button { router.push(.recipe(recipe.id)) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Spacer(minLength: 56)
                    Text(recipe.title).font(FATypography.display(24, relativeTo: .title2))
                    if let minutes = PlanLogic.minutesLabel(recipe.totalMinutes) { Text(minutes).font(FATypography.sans(15, relativeTo: .subheadline)) }
                }
                .multilineTextAlignment(.leading)
                .foregroundStyle(Color.white)
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: 170, alignment: .bottomLeading)
                .background { DishGround(path: recipe.imagePath, look: .recipe(tags: recipe.tags)) }
                .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        if prep {
            TalkButton(title: String(localized: "orbi.recipes.prep", defaultValue: "Prepare ahead"), theme: theme, main: false) { router.push(.foodLife(.prep)) }
        }
    }
}

struct OrbiTips: View {
    let tips: [OrbiTip]
    let theme: HomeTheme

    var body: some View {
        ForEach(tips) { tip in
            HStack(spacing: 14) {
                FineArt(art(tip), tint: theme.dark ? .white : theme.green).frame(width: 64, height: 44).accessibilityHidden(true)
                Text(tip.line).font(FATypography.display(19, relativeTo: .title3)).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .modifier(HomeGlass(theme: theme, radius: 22))
            .accessibilityElement(children: .combine)
        }
    }

    private func art(_ tip: OrbiTip) -> FineArt.Kind {
        switch tip {
        case .water, .waterBetweenDrinks: .cloud
        case .walkAfterMeal, .walkNextDay, .breakFromSitting, .easyDay: .move
        case .eatBeforeGoingOut, .proteinBreakfast, .vegetablesNextDay, .lightDinner, .lastCoffeeEarlier: .molecule
        case .earlyNight: .sleep
        case .daylight: .sun
        case .breathe: .breath
        }
    }
}
