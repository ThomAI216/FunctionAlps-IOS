#if DEBUG
import Foundation

/// The screenshots' conversations (`-FAShowcase orbi-…`): sample data, no network, no microphone, nothing written.
extension OrbiModel {
    func showcase() async {
        guard conversation.isEmpty else { return }
        await prepare()
        let french = self.french
        func said(_ en: String, _ fr: String) { conversation.said(french ? fr : en) }
        func reply(_ en: String, _ fr: String, ask: (String, String)? = nil, _ acts: [OrbiAct]) -> [OrbiWork] {
            conversation.received(OrbiReply(say: french ? fr : en, ask: ask.map { french ? $0.1 : $0.0 }, acts: acts))
        }
        func done(_ work: OrbiWork, _ result: OrbiResult) { conversation.set(work.ref, state: .done, result: result) }

        switch Showcase.screen {
        case .orbiCards:
            said("I had salmon and rice, then a short workout.", "J'ai mangé du saumon et du riz, puis un petit entraînement.")
            let work = reply("Lovely, both are noted.", "Très bien, les deux sont notés.", ask: ("How hard was it?", "C'était comment, niveau effort ?"), [
                OrbiAct(type: .meal, words: french ? "Saumon et riz" : "Salmon and rice"),
                OrbiAct(type: .workout, kind: "strength", minutes: 30),
            ])
            if work.count == 2 {
                done(work[0], .meal(id: ShowcaseData.heroMealId, row: ShowcaseData.meal(id: ShowcaseData.heroMealId)))
                done(work[1], .entry(.training(LifeTraining(kind: .strength, at: "08:30", minutes: 30, effort: .medium))))
            }
        case .orbiPlan:
            said("I'm working until eight tonight.", "Ce soir je travaille jusqu'à vingt heures.")
            let work = reply("Here is your day with that.", "Voici votre journée avec ce changement.", [OrbiAct(type: .plan, words: "20:00", scope: "today")])
            let before = ShowcaseFoodLife.life.day(weekday: 2)
            var after = before
            after.work = LifeWork(kind: .office, start: "09:00", end: "20:00")
            if let first = work.first {
                conversation.set(first.ref, state: .asks, result: .plan(OrbiPlan(usual: false, date: "2026-12-23", before: before, after: after,
                                                                                lines: OrbiPlanWords.lines(before, after))))
            }
        case .orbiAche:
            exercises = [TrainingExercise(id: "showcase-neck", name: "Slow neck turns", nameFr: "Rotations lentes de la nuque", pattern: "mobility", primaryMuscles: ["neck"])]
            said("My neck hurts a bit.", "J'ai un peu mal à la nuque.")
            let work = reply("I've noted it.", "C'est noté.", [OrbiAct(type: .discomfort, area: "neck")])
            var form = OrbiAche(area: .neck)
            form.since = .fewDays
            form.start = .wokeWithIt
            form.toggle(.nothing)
            if let first = work.first { done(first, .ache(form)) }
        case .orbiOffers:
            said("I'd like to move a bit, and I'm going out tonight.", "J'aimerais bouger un peu, et je sors ce soir.")
            let work = reply("Have a good evening. Here are a few things.", "Bonne soirée. Voici quelques idées.", [
                OrbiAct(type: .showWorkouts), OrbiAct(type: .showArticles), OrbiAct(type: .tips, ids: ["water_between_drinks", "walk_next_day"]),
            ])
            if work.count == 3 {
                done(work[0], .workouts(Array(workouts.prefix(1))))
                done(work[1], .articles(Array((articles ?? []).prefix(1))))
                done(work[2], .tips([.waterBetweenDrinks, .walkNextDay]))
            }
        default:
            break
        }
        focus = nil
    }
}
#endif
