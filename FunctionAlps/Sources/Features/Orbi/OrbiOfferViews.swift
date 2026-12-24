import SwiftUI

// What Orbi shows from the app, each on the ground of its kind. A tap opens it; nothing is added without its own button.

/// How tall a proposal stands: alone, it takes what the page has; two share it.
enum OrbiBig {
    static func height(alone: Bool) -> CGFloat { alone ? 360 : 232 }
    static func title(alone: Bool) -> CGFloat { alone ? 36 : 28 }
}

/// One proposal, large: its picture or its drawing, its kind, its name, and one round button that begins it here. One element for VoiceOver, with what can
/// be done as actions.
struct OrbiBigCard<Ground: View>: View {
    let line: String
    let title: String
    var words: String?
    /// What the button does, in words and as a sign.
    let action: String
    let symbol: String
    let start: () -> Void
    /// Adding it, taking it back.
    var more: (title: String, act: () -> Void)?
    @ViewBuilder let ground: Ground
    @Environment(\.orbiAlone) private var alone
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: start) {
            VStack(alignment: .leading, spacing: 6) {
                Spacer(minLength: alone ? 120 : 40)
                Text(line).font(FATypography.sans(15, relativeTo: .callout))
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title).font(FATypography.display(OrbiBig.title(alone: alone), relativeTo: .largeTitle))
                        if alone, let words { Text(words).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).lineLimit(typeSize.isAccessibilitySize ? nil : 3) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: symbol).font(.system(size: alone ? 24 : 19, weight: .semibold)).foregroundStyle(HomeTheme.day.ink)
                        .frame(width: alone ? 68 : 54, height: alone ? 68 : 54).background(Color.white, in: Circle())
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .foregroundStyle(Color.white)
            .padding(22)
            .frame(maxWidth: .infinity, minHeight: OrbiBig.height(alone: alone), alignment: .bottomLeading)
            .background { ground }
            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .modifier(DeepCardRim(radius: 34))
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([line, title, words].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(action)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { start() }
        .accessibilityActions { if let more { Button(more.title, action: more.act) } }
    }
}

/// The ground of a kind with its drawing large in the upper right.
struct OrbiBigGround: View {
    let tone: OrbiTone
    let art: FineArtKind
    /// A photo of it, when there is one.
    var picture: URL?
    @Environment(\.orbiAlone) private var alone

    var body: some View {
        ZStack(alignment: .topTrailing) {
            OrbiToneGround(tone: tone)
            FineArt(art).frame(width: alone ? 230 : 140, height: alone ? 230 : 140).padding(.top, alone ? 8 : 6).padding(.trailing, alone ? 10 : 6)
            if let picture {
                CachedCoverImage(url: picture)
                // The words stand on the kind's own dark, whatever the picture.
                LinearGradient(stops: [.init(color: Color(tone.ground.from).opacity(0.1), location: 0), .init(color: Color(tone.ground.from).opacity(0.9), location: 0.55), .init(color: Color(tone.ground.from), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

struct OrbiWorkouts: View {
    let model: OrbiModel
    let ref: String
    let items: [WorkoutLibraryItem]
    @Environment(\.orbiAlone) private var alone

    var body: some View {
        ForEach(items) { item in
            let key = ref + "|" + item.id
            VStack(spacing: 10) {
                WorkoutBigCard(item: item, lead: "", height: OrbiBig.height(alone: alone)) { model.begin(item.id, entryId: nil, key: key + "|begin") }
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
        Button { model.open(.exercise(exercise), from: ref) } label: {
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

/// Reads on the covers of the Library: a tap unfolds one here.
struct OrbiArticles: View {
    let model: OrbiModel
    let items: [LibraryArticle]
    @Environment(\.orbiAlone) private var alone

    var body: some View {
        let covers = LibraryCovers.covers(for: items)
        ForEach(Array(items.enumerated()), id: \.offset) { index, article in
            OrbiBigCard(line: line(article), title: article.title, action: String(localized: "orbi.play.read", defaultValue: "Read it here"), symbol: "book",
                        start: { model.open(.read(slug: article.slug, title: article.title)) }) {
                CoverBack(cover: covers[index], place: CoverPlace(x: 0.7, y: alone ? 0.32 : 0.36, reach: alone ? 104 : 70), fade: .card)
            }
        }
    }

    /// "To read, 4 min"
    private func line(_ article: LibraryArticle) -> String {
        [OrbiTitles.kind(.showArticles), PlanLogic.minutesLabel(article.minutes)].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Cards of the action bank: used here, and into their plan with a tap.
struct OrbiBank: View {
    let model: OrbiModel
    let ref: String
    let cards: [ActionCardRow]

    var body: some View {
        ForEach(cards) { card in
            let key = ref + "|" + card.id
            VStack(spacing: 10) {
                OrbiActionCard(card: card, minutes: card.durationMin) { model.open(.action(card), from: ref, starts: false) }
                OrbiOffer(model: model, key: key, title: String(localized: "orbi.bank.add", defaultValue: "Add"),
                          done: String(localized: "orbi.routine.added", defaultValue: "In your actions."),
                          add: { model.add(card, ref: ref) }, undo: { model.removeAction(key) })
            }
        }
    }
}

/// An action card of the practice, large.
struct OrbiActionCard: View {
    let card: ActionCardRow
    let minutes: Int?
    let onStart: () -> Void

    var body: some View {
        let content = ActionCardLogic.content(card: card, habit: nil, locale: ConsentLogic.locale())
        let watch = content.video != nil || content.kind == .breath
        OrbiBigCard(line: [content.kind?.label, PlanLogic.minutesLabel(minutes)].compactMap { $0 }.joined(separator: ", "), title: content.title, words: content.description,
                    action: watch ? String(localized: "orbi.play.here", defaultValue: "Starts here, in the conversation") : String(localized: "orbi.play.see", defaultValue: "Opens here, in the conversation"),
                    symbol: watch ? "play.fill" : "arrow.up.left.and.arrow.down.right", start: onStart) {
            OrbiBigGround(tone: OrbiPractice.tone(card), art: OrbiPractice.figure(card), picture: content.kind == .movement ? content.imageURL : nil)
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
