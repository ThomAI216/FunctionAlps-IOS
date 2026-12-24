#if DEBUG
import Foundation
import UIKit

/// The screenshots' conversations (`-FAShowcase orbi-…`): sample data, no network, no microphone, nothing written.
extension OrbiModel {
    private func said(_ en: String, _ fr: String) { conversation.said(french ? fr : en) }

    private func reply(_ en: String, _ fr: String, ask: (String, String)? = nil, _ acts: [OrbiAct]) -> [OrbiWork] {
        conversation.received(OrbiReply(say: french ? fr : en, ask: ask.map { french ? $0.1 : $0.0 }, acts: acts))
    }

    private func set(_ work: [OrbiWork], _ results: [OrbiResult], state: OrbiCard.State = .done) {
        for (item, result) in zip(work, results) { conversation.set(item.ref, state: state, result: result) }
    }

    func showcase(_ talk: OrbiTalk) async {
        guard conversation.isEmpty else { return }
        await prepare()
        switch Showcase.screen {
        case .orbiListening: talk.showcase(french ? "J'ai mangé un saumon avec du riz et du broc" : "I had salmon with some rice and some brocc")
        case .orbiCheckin:
            talk.showcase(french ? "J'ai bien dormi, je suis en forme, de bonne humeur, je suis concentré" : "I slept well, full of energy, in a good mood, and focused")
            hearing = [.sleep: 8, .energy: 8, .mood: 10]
        case .orbiCards, .orbiMany, .orbiCheckinDone: told()
        case .orbiPhoto, .orbiMenu, .orbiKitchen: shown()
        case .orbiWorkout, .orbiAnswer, .orbiOffers: found()
        case .orbiPlan, .orbiMessage, .orbiDays: asked()
        case .orbiAche: ached()
        case .orbiHistory: day()
        case .orbiShopping, .orbiShoppingLeft: shops()
        case .orbiVoice, .orbiAway: talks(talk)
        case .orbiQuestion, .orbiPlay, .orbiInside, .orbiCooking, .orbiReading: unfolds()
        default: break
        }
        focus = nil
    }

    // MARK: Told

    private func told() {
        switch Showcase.screen {
        case .orbiCards:
            said("I had salmon with rice and broccoli.", "J'ai mangé un saumon avec du riz et du brocoli.")
            set(reply("Noted, Marie.", "C'est noté, Marie.", [OrbiAct(type: .meal)]), [.meal(id: ShowcaseData.heroMealId, row: ShowcaseData.meal(id: ShowcaseData.heroMealId))])
        case .orbiMany:
            checkin([.sleep: 8])
            said("Two coffees, a 20-minute walk, and I slept well.", "Deux cafés, une marche de 20 minutes et j'ai bien dormi.")
            let work = reply("Done, all three.", "C'est fait, les trois.", [OrbiAct(type: .drink, at: "08:40"), OrbiAct(type: .workout, kind: "walk"), OrbiAct(type: .checkin)])
            set(work, [.drinks(name: french ? "Café" : "Coffee", ml: 120, count: 2), .entry(.training(LifeTraining(kind: .walk, at: "09:10", minutes: 20, effort: .easy))),
                       .checkin(day: "showcase", cards: [.sleep])])
        default:
            checkin([.sleep: 8, .energy: 8, .mood: 10, .focus: 8, .digestion: 9, .stress: 3])
            said("I slept well, full of energy, a bit tense.", "J'ai bien dormi, je suis en forme, un peu tendu.")
            set(reply("It's saved.", "C'est enregistré.", [OrbiAct(type: .checkin)]), [.checkin(day: "showcase", cards: OrbiTone.signals)])
        }
    }

    private func checkin(_ steps: [SignalKind: Int]) {
        let page = CheckinPageModel(kind: .daily, checkins: dependencies.checkins, gut: dependencies.gut, members: dependencies.members, auth: dependencies.auth, wearables: nil, yesterday: false)
        page.edit(force: true) { sheet in for (signal, step) in steps { sheet.setStep(signal, step) } }
        checkins["showcase"] = page
    }

    // MARK: Shown

    private func shown() {
        switch Showcase.screen {
        case .orbiPhoto:
            conversation.said(OrbiTitles.kind(.photo))
            let work = reply("I see a menu.", "Je vois un menu.", [OrbiAct(type: .seen)])
            if let first = work.first { memory[first.ref, default: OrbiMemory()].photo = FAMedia.image("plate-demo", ext: "jpg")?.jpegData(compressionQuality: 0.8) }
            set(work, [.seen(OrbiSeen(of: .menu))])
        case .orbiMenu:
            conversation.said(OrbiTitles.kind(.photo))
            let dishes = ShowcaseFoodLife.menu.dishes
            let why = french ? ["Un bon apport en protéines après votre séance, et beaucoup de légumes.", "Des glucides après votre sport."]
                             : ["Good protein after your session, and plenty of vegetables.", "Carbs after your training."]
            let picks = zip(dishes, why).map { OrbiMenu.Pick(dish: $0, why: $1) }
            set(reply("Two dishes suit your day.", "Deux plats vont bien avec votre journée.", [OrbiAct(type: .menu)]), [.menu(OrbiMenu(picks: picks, dishes: dishes, nothingNoted: true))])
        default:
            said("What can I cook with what I have?", "Que cuisiner avec ce que j'ai ?")
            let offer = OrbiPlanOffer(slotId: "s", date: "2026-12-24", recipeId: "r-tofu", title: ShowcaseFoodLife.recipes[3].title)
            let recipes = [
                OrbiRecipe(card: ShowcaseFoodLife.recipes[0], uses: ["Salmon fillet", "Spinach"], reasons: ["at_home", "after_training"],
                           why: french ? "Votre saumon est à finir, et c'est un bon dîner après votre séance." : "Your salmon is to be finished, and it makes a good dinner after your session.", plan: offer),
                OrbiRecipe(card: ShowcaseFoodLife.recipes[2], uses: ["Red lentils"], reasons: ["budget"], why: ""),
            ]
            let budget = OrbiKitchen.Budget(weeklyChf: 140, estimateChf: nil, spentChf: 62)
            set(reply("Two ideas for tonight.", "Deux idées pour ce soir.", [OrbiAct(type: .kitchen)]),
                [.kitchen(OrbiKitchen(slot: "dinner", date: "2026-12-24", portions: 2, budget: budget, recipes: recipes))])
        }
    }

    // MARK: Found

    private func found() {
        switch Showcase.screen {
        case .orbiWorkout:
            said("I only have 20 minutes.", "Je n'ai que 20 minutes.")
            func block(_ id: String, _ name: String, _ french: String, _ sets: Int, reps: Int? = nil, seconds: Int? = nil) -> OrbiShortSession.Block {
                OrbiShortSession.Block(id: id, name: name, nameFr: french, mode: reps == nil ? "time" : "reps", reps: reps, workSec: seconds, sets: sets, fullSets: 4)
            }
            let short = OrbiShortSession(wanted: 20, sessionId: "s", entryId: "e", title: french ? "Force, corps entier" : "Full-body strength", at: "17:20", minutes: 20, fullMinutes: 45, blocks: [
                block("a", "Warm-up", "Échauffement", 1, seconds: 180), block("b", "Squat", "Squat", 3, reps: 8),
                block("c", "Dumbbell press", "Développé haltères", 3, reps: 8), block("d", "One-arm row", "Tirage à un bras", 2, reps: 10),
            ])
            set(reply("The essentials fit in 20 minutes.", "L'essentiel tient en 20 minutes.", [OrbiAct(type: .workoutShort)]), [.short(short)])
        case .orbiAnswer:
            said("Why do I dip at 3 pm?", "Pourquoi j'ai un coup de barre à 15 h ?")
            let answer = OrbiAnswer(words: french ? "Aujourd'hui, vous êtes debout depuis 06:50 et vous avez déjeuné à 12:35. Votre dernière sortie : la marche de ce matin."
                                                  : "Today you have been up since 06:50 and you had lunch at 12:35. Your last time outside was this morning's walk.",
                                    moments: [.init(kind: "caffeine", at: "08:40", name: french ? "Café" : "Coffee"), .init(kind: "training", at: "09:10", name: french ? "Marche" : "Walk"),
                                              .init(kind: "meal", at: "12:35", name: french ? "Déjeuner" : "Lunch")])
            set(reply("Mid-afternoon is a natural dip for almost everybody.", "Le milieu de l'après-midi est un creux naturel pour presque tout le monde.", [OrbiAct(type: .answer)]),
                [.reply(answer, Array((articles ?? []).prefix(1)))])
        default:
            said("I'd like to move a bit, and I'm going out tonight.", "J'aimerais bouger un peu, et je sors ce soir.")
            set(reply("Have a good evening. Here are a few things.", "Bonne soirée. Voici quelques idées.", [
                OrbiAct(type: .tips), OrbiAct(type: .showArticles), OrbiAct(type: .showWorkouts),
            ]), [.tips([.waterBetweenDrinks, .walkNextDay]), .articles(Array((articles ?? []).prefix(1))), .workouts(Array(workouts.prefix(1)))])
        }
    }

    // MARK: Waiting for a yes

    private func asked() {
        switch Showcase.screen {
        case .orbiPlan:
            said("I'm working until eight tonight.", "Ce soir je travaille jusqu'à vingt heures.")
            let before = ShowcaseFoodLife.life.day(weekday: 2)
            var after = before
            after.work = LifeWork(kind: .office, start: "09:00", end: "20:00")
            set(reply("Here is your day with that.", "Voici votre journée avec ce changement.", [OrbiAct(type: .plan, words: "20:00", scope: "today")]),
                [.plan(OrbiPlan(usual: false, date: "2026-12-23", before: before, after: after, lines: OrbiPlanWords.lines(before, after)))], state: .asks)
        case .orbiMessage:
            said("Tell my team I'm away in the mountains for five days…", "Dites à mon équipe que je pars cinq jours à la montagne…")
            let words = french ? "Bonjour,\nje pars cinq jours à la montagne la semaine prochaine, sans matériel. Pouvez-vous adapter mes deux séances de force ?\nMerci"
                               : "Hello,\nI'm away in the mountains for five days next week, without equipment. Could you adapt my two strength sessions?\nThank you"
            set(reply("Read it first. Nothing leaves without you.", "Relisez-le. Rien ne part sans vous.", [OrbiAct(type: .message, words: words)]), [.nothing])
        default:
            said("I'm away five days, I bought eggs, we need milk, and I paid 84.50 at Migros.", "Je pars cinq jours, j'ai acheté des œufs, il faut du lait, et j'ai payé 84.50 à la Migros.")
            let work = reply("Two are done, two wait for you.", "Deux sont faits, deux vous attendent.", [
                OrbiAct(type: .pantry), OrbiAct(type: .groceries), OrbiAct(type: .dayChange), OrbiAct(type: .spent),
            ])
            set(work, [.pantry(added: [french ? "Œufs" : "Eggs"], gone: []), .groceries(added: [french ? "Lait" : "Milk"], already: [])])
            set(Array(work.dropFirst(2)), [.days(OrbiDays(kind: .travelling, from: "2026-12-28", to: "2027-01-01")), .spent(OrbiSpent(chf: 84.5, label: "Migros"))], state: .asks)
        }
    }

    // MARK: Shopping

    private func shops() {
        if Showcase.screen == .orbiShoppingLeft {
            said("What do I still have to buy?", "Qu'est-ce qu'il me reste à acheter ?")
            guard let ref = reply("Here is what is left.", "Voici ce qu'il reste.", [OrbiAct(type: .shopping)]).first?.ref else { return }
            conversation.set(ref, state: .done, result: .shopLive(ShowcaseMealPlan.groceries(), names: [:]))
            return
        }
        said("Make me a list for two dinners.", "Fais-moi une liste pour deux dîners.")
        func line(_ name: String, _ french: String, _ qty: Double, _ chf: Double, pieces: Int? = nil) -> OrbiShopList.Line {
            OrbiShopList.Line(id: name, name: self.french ? french : name, qty: qty, unit: "g", approxPieces: pieces, chf: chf)
        }
        func aisle(_ name: String, _ french: String, _ items: [OrbiShopList.Line]) -> OrbiShopList.Aisle { OrbiShopList.Aisle(code: name, label: self.french ? french : name, items: items) }
        let recipes = ShowcaseFoodLife.recipes
        let list = OrbiShopList(
            ask: OrbiShopAsk(recipes: [recipes[0].id, recipes[2].id], people: 2, day: "2026-12-24"),
            recipes: [recipes[0], recipes[2]].map { OrbiShopList.Dish(id: $0.id, title: $0.title, date: "2026-12-24", slot: "dinner", portions: 2, toAdd: 2, planned: false, imagePath: $0.imagePath) },
            aisles: [
                aisle("Fruit and vegetables", "Fruits et légumes", [line("Broccoli", "Brocoli", 400, 2.4), line("Carrots", "Carottes", 200, 0.8), line("Lemon", "Citron", 100, 0.7, pieces: 1)]),
                aisle("Pasta, rice and grains", "Pâtes, riz et céréales", [line("Red lentils", "Lentilles corail", 250, 1.6), line("New potatoes", "Pommes de terre", 500, 1.9)]),
            ],
            own: [OrbiShopList.Own(name: french ? "Liquide vaisselle" : "Dish soap")], atHome: [french ? "Filet de saumon" : "Salmon fillet"], dropped: [], totalChf: 7.4, notFound: [])
        set(reply("Look it over, then I put it on your list.", "Regardez-la, puis je la mets sur votre liste.", [OrbiAct(type: .shopping)]), [.shopList(list)], state: .asks)
    }

    // MARK: An ache

    private func ached() {
        exercises = [
            TrainingExercise(id: "showcase-neck", name: "Slow neck turns", nameFr: "Rotations lentes de la nuque", pattern: "mobility", primaryMuscles: ["neck"]),
            TrainingExercise(id: "showcase-neck-2", name: "Shoulder circles", nameFr: "Cercles d'épaules", pattern: "mobility", primaryMuscles: ["traps"]),
        ]
        said("My neck hurts a bit.", "J'ai un peu mal à la nuque.")
        var form = OrbiAche(area: .neck)
        form.since = .fewDays
        form.start = .wokeWithIt
        form.toggle(.nothing)
        set(reply("Three questions, for your team.", "Trois questions, pour votre équipe.", [OrbiAct(type: .discomfort, area: "neck")]), [.ache(form)])
    }

    // MARK: The last 24 hours

    private func day() {
        let now = Date()
        func entry(_ hoursAgo: Double, _ en: String?, _ fr: String?, photo: String? = nil, _ done: [(String, String, String)]) -> OrbiLog.Entry {
            OrbiLog.Entry(id: UUID(), at: now.addingTimeInterval(-hoursAgo * 3600), said: french ? fr : en, photo: photo, reply: nil,
                          done: done.map { OrbiLog.Done(kind: $0.0, title: french ? $0.2 : $0.1) })
        }
        showcase(OrbiLog(userId: log.userId, entries: [
            entry(12, "A good day, a bit tense tonight.", "Bonne journée, un peu tendue ce soir.", [("checkin", "Check-in", "Bilan")]),
            entry(1.4, "Two coffees, a walk and I slept well.", "Deux cafés, une marche et j'ai bien dormi.",
                  [("drink", "2 × Coffee", "2 × Café"), ("workout", "Walk", "Marche"), ("checkin", "Sleep", "Sommeil")]),
            entry(1.1, "Why do I dip at 3 pm?", "Pourquoi j'ai un coup de barre à 15 h ?", [("answer", "An answer", "Une réponse")]),
            entry(0.8, "I only have 20 minutes.", "Je n'ai que 20 minutes.", [("workout_short", "Full-body strength, 20 min", "Force, corps entier, 20 min")]),
            entry(0.4, nil, nil, photo: "menu", [("meal", "Trout, roast vegetables", "Truite du lac, légumes rôtis")]),
            entry(0.1, "Tell my team I'm away…", "Dites à mon équipe que je pars…", [("message", "Message sent to your team", "Message envoyé à votre équipe")]),
        ]))
    }
}
#endif
