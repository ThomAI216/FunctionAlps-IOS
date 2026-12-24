import Foundation

// What Orbi shows from the app (workouts, exercises, reads, bank cards, recipes, tips), what a tap on it adds, the ache form and
// the question to the coach. Nothing is added without the tap.
extension OrbiModel {
    func offer(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref) else { return }
        let act = card.act
        await prepare()
        let result: OrbiResult
        switch act.type {
        case .showWorkouts:
            let items = act.ids.compactMap { id in workouts.first { $0.id == id } }
            result = .workouts(items)
        case .showExercises:
            result = .exercises(act.ids.compactMap { id in exercises?.first { $0.id == id } })
        case .showArticles:
            result = .articles(act.ids.compactMap { slug in articles?.first { $0.slug == slug } })
        case .suggestActions:
            result = .bank(act.ids.compactMap { id in bank.first { $0.id == id } })
        case .tips:
            // An id this build has no approved words for is not shown.
            ready(ref, .tips(act.ids.compactMap(OrbiTip.init(rawValue:))))
            return
        case .recipes:
            do {
                var query = RecipeQuery(text: act.query, meal: act.slot, maxMinutes: act.maxMinutes, limit: 3)
                var found = try await dependencies.foodLife.recipes(query)
                if found.isEmpty, query.text != nil {
                    query.text = nil
                    found = try await dependencies.foodLife.recipes(query)
                }
                result = .recipes(Array(found.prefix(3)))
            } catch {
                await fail(ref, error)
                return
            }
        default:
            return
        }
        let empty: Bool = switch result {
        case .workouts(let list): list.isEmpty
        case .exercises(let list): list.isEmpty
        case .articles(let list): list.isEmpty
        case .bank(let list): list.isEmpty
        case .recipes(let list): list.isEmpty && act.prep != true
        default: false
        }
        if empty { fail(ref, String(localized: "orbi.offer.none", defaultValue: "I couldn't find one in the app just now.")) } else { ready(ref, result) }
    }

    // MARK: Adding what was offered

    func adding(_ key: String, _ job: @escaping @MainActor () async -> Void) {
        guard !added.contains(key), !busy.contains(key) else { return }
        busy.insert(key)
        offerErrors[key] = nil
        chain {
            await job()
            self.busy.remove(key)
        }
    }

    /// Into today as planned: the next quarter of an hour, its own length.
    func addToDay(_ workout: WorkoutLibraryItem, ref: String) {
        let key = ref + "|" + workout.id
        adding(key) {
            let minutes = min(LifeDayEdit.longestTraining, max(LifeDayEdit.shortestTraining, workout.estMinutes ?? OrbiDayEntry.workoutMinutes))
            let entry = OrbiDayEntry.training(LifeTraining(kind: WorkoutChoice.kind(workout.focus), at: DialClock.text(DayAdd.nextQuarter(HomeClock.minuteOfDay())),
                                                           minutes: minutes, effort: .medium))
            await self.put(entry, ref: ref, key: key)
        }
    }

    func removeFromDay(_ key: String) {
        chain {
            if await self.removeEntry(key) {
                self.added.remove(key)
                self.changed()
            }
        }
    }

    func add(_ bankCard: ActionCardRow, ref: String) {
        let key = ref + "|" + bankCard.id
        adding(key) {
            await self.readHabits()
            let habits = self.dependencies.habits
            if PlanAccess.habit(for: bankCard.id, in: habits.plan) == nil {
                guard await habits.add(card: bankCard, slot: nil) else { self.offerErrors[key] = Self.couldNot; return }
                if let id = PlanAccess.habit(for: bankCard.id, in: habits.plan)?.id { self.memory[key, default: OrbiMemory()].created[key] = id }
            }
            self.added.insert(key)
            self.changed()
        }
    }

    /// The muscle most of these exercises work, as the body map names it.
    static func routineArea(_ exercises: [TrainingExercise]) -> String? {
        let all = exercises.flatMap(\.primaryMuscles)
        let count = Dictionary(all.map { ($0, 1) }, uniquingKeysWith: +)
        return BodyMap.known(all).max { (count[$0] ?? 0) < (count[$1] ?? 0) }.map(BodyMap.label)
    }

    /// One action of the member's own, named after the area, listing the exercises.
    func addRoutine(_ exercises: [TrainingExercise], area: String?, ref: String) {
        let key = ref + "|routine"
        adding(key) {
            await self.readHabits()
            let locale = ConsentLogic.locale()
            let names = exercises.compactMap { ActionCardLogic.pick($0.name, $0.nameFr, locale: locale) }.joined(separator: ", ")
            let title = (area ?? Self.routineArea(exercises)).map { String(localized: "orbi.routine.title", defaultValue: "My routine: \($0)") }
                ?? String(localized: "orbi.routine.plain", defaultValue: "My routine")
            guard let id = await self.dependencies.habits.addOwn(title: title, description: names) else {
                self.offerErrors[key] = Self.couldNot
                return
            }
            self.memory[key, default: OrbiMemory()].created[key] = id
            self.added.insert(key)
            self.changed()
        }
    }

    /// Takes back an action this conversation added.
    func removeAction(_ key: String) {
        chain {
            guard let id = self.memory[key]?.created[key] else { return }
            if await self.dependencies.habits.remove(ownHabitId: id) {
                self.memory[key]?.created[key] = nil
                self.added.remove(key)
                self.changed()
            } else {
                self.offerErrors[key] = Self.couldNot
            }
        }
    }

    // MARK: An ache

    /// The app's own form. It is never filled or read by a model.
    func ache(_ ref: String) {
        guard let card = conversation.card(ref) else { return }
        if case .ache = card.result { ready(ref); return }
        ready(ref, .ache(OrbiAche(code: card.act.area)))
    }

    func editAche(_ ref: String, _ change: (inout OrbiAche) -> Void) {
        guard case .ache(var form) = conversation.card(ref)?.result, form.sending == .notSent || form.sending == .failed else { return }
        change(&form)
        conversation.set(ref, result: .ache(form))
    }

    /// The only thing that sends: the answers as an ordinary message to the team.
    func sendAche(_ ref: String) async {
        guard case .ache(var form) = conversation.card(ref)?.result, form.complete, form.sending == .notSent || form.sending == .failed else { return }
        form.sending = .sending
        conversation.set(ref, result: .ache(form))
        do {
            let member = try await dependencies.members.currentMember()
            try await dependencies.messaging.send(form.message, member: member, context: nil)
            form.sending = .sent
        } catch {
            _ = await words(error)
            form.sending = .failed
        }
        conversation.set(ref, result: .ache(form))
    }

    // MARK: A question

    func question(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), let words = card.act.words else { return }
        do {
            let reply = try await dependencies.coach.ask(conversation.coachHistory(words), topic: nil)
            ready(ref, .answer(reply))
        } catch {
            await fail(ref, error)
        }
    }

    // MARK: A page

    /// Asked alone, the page opens; beside other things, its card offers it. The shopping list is on Orbi's own page.
    func openPage(_ ref: String, at once: Bool) {
        if conversation.card(ref)?.act.page == "groceries" { Task { await self.readList(ref, names: [:]) }; return }
        ready(ref)
        if once, let page = conversation.card(ref)?.act.page { router?.openOrbiPage(page) }
    }
}
