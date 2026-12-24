import Foundation

// What Orbi found and shows (recipes, a short session, his answer, a photo, a menu), the changes that wait for a yes, and the letter to the team.
extension OrbiModel {
    /// Nothing is written here: the card stands with what the server found.
    func present(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref) else { return }
        switch card.act.payload {
        case .kitchen(let kitchen): ready(ref, .kitchen(kitchen))
        case .short(let short): ready(ref, .short(short))
        case .seen(let seen): ready(ref, .seen(seen))
        case .menu(let menu): ready(ref, .menu(menu))
        case .history(let history): ready(ref, .exerciseHistory(history))
        case .answer(let answer):
            await prepare()
            ready(ref, .reply(answer, answer.articles.compactMap { slug in articles?.first { $0.slug == slug } }))
        default: fail(ref, Self.couldNot)
        }
    }

    // MARK: A photo

    /// "Yes, a menu", or "no, it is a meal": what the photo is, by the member. It goes on from there to the service that reads such photos, and is let go.
    func confirmPhoto(_ ref: String, as subject: OrbiSeen.Subject) {
        guard let jpeg = memory[ref]?.photo, !waiting else { return }
        let words = memory[ref]?.photoWords ?? ""
        offerErrors[ref] = nil
        // A photo of the kitchen stays until it was read: the member may have to agree first.
        if subject != .fridge, subject != .recipe { memory[ref]?.photo = nil }
        switch subject {
        case .meal:
            took(jpeg, words: words, ref: ref)
        case .menu:
            leaveIt(ref)
            Task { await self.show(jpeg, of: subject.rawValue) }
        case .supplement:
            // The label is read on the phone, front and back: that step takes its own photos, over this page.
            ready(ref)
            cover = .scan
        case .fridge:
            Task { await self.readKitchen(jpeg, words: words, ref: ref) }
        case .recipe:
            Task { await self.readWritten(jpeg, ref: ref) }
        case .other:
            leaveIt(ref)
        }
    }

    /// The foods on the card, each to keep or not; then the question that came with the photo is answered with them.
    private func readKitchen(_ jpeg: Data, words: String, ref: String) async {
        conversation.set(ref, state: .working)
        let read = await kitchenPhoto(jpeg)
        ready(ref)
        switch read {
        case .foods(let foods):
            memory[ref]?.photo = nil
            kitchenChoice = nil
            ready(ref, .fridge(foods))
            if !words.isEmpty { await ask(words, foods: foods.filter { $0.sure != false }) }
        case .needsYes:
            // Orbi's own consent does not cover this picture: it goes to somebody else. Nothing was sent; the choice shows over his page.
            memory[ref]?.photoIsRecipe = false
            kitchenChoice = ref
        case .closed, .recipe:
            offerErrors[ref] = Self.kitchenTell
        case .failed(let message):
            offerErrors[ref] = message
        }
    }

    // MARK: A menu

    /// "I'll have the trout": the dish becomes a meal, with its own card and Undo.
    func take(_ dish: MenuScan.Dish, ref: String) { act(OrbiAct(type: .meal, words: dish.name), from: ref) }

    // MARK: Today's session, shorter

    /// The session as the player needs it. Nil when it cannot be read or has changed since: the whole one then opens on its page.
    func shortened(_ short: OrbiShortSession) async -> TrainingSession? {
        let training = dependencies.training
        await training.load(sessionId: short.sessionId)
        return training.session(short.sessionId).flatMap(short.session(from:))
    }

    // MARK: Waiting for a yes

    func askFirst(_ ref: String) {
        guard let card = conversation.card(ref), card.state != .undone else { return }
        switch card.act.payload {
        case .days(let days): conversation.set(ref, state: .asks, result: .days(days))
        case .spent(let spent): conversation.set(ref, state: .asks, result: .spent(spent))
        default: fail(ref, Self.couldNot)
        }
    }

    /// The member's yes, whatever the card asks.
    func yes(_ ref: String) {
        switch conversation.card(ref)?.result {
        case .plan: accept(ref)
        case .days(let days): acceptDays(ref, days)
        case .spent(let spent): acceptSpent(ref, spent)
        case .shopList: chain { await self.putList(ref) }
        case .written(let read): keepWritten(ref, read)
        case .workoutLog: acceptWorkout(ref)
        case .recalled(.forgetAll): acceptForgetting(ref)
        default: break
        }
    }

    private func acceptDays(_ ref: String, _ days: OrbiDays) {
        chain {
            guard self.conversation.card(ref)?.state == .asks else { return }
            self.conversation.set(ref, state: .working)
            let life = self.dependencies.foodLife, dates = days.dates
            do {
                let before = try await life.loadDays(from: days.from, count: dates.count)
                for date in dates {
                    try await life.setChange(days.change, day: date)
                    self.memory[ref, default: OrbiMemory()].dates.append((date, before.first { $0.date == date }?.change))
                }
                if days.kind == .sleptBadly { life.answerShortNight(day: days.from) }
                _ = try? await life.loadDays(from: days.from, count: dates.count)
                self.finish(ref)
            } catch {
                let message = await self.words(error)
                // Half a trip is no trip: the dates already written go back.
                if await self.removeDays(ref) { self.conversation.set(ref, state: .asks) }
                self.offerErrors[ref] = message
            }
        }
    }

    func removeDays(_ ref: String) async -> Bool {
        let life = dependencies.foodLife
        while let last = memory[ref]?.dates.last {
            do {
                try await life.setChange(last.change, day: last.day)
            } catch {
                await fail(ref, error)
                return false
            }
            memory[ref]?.dates.removeLast()
        }
        _ = try? await life.loadDays(count: 7)
        return true
    }

    private func acceptSpent(_ ref: String, _ spent: OrbiSpent) {
        chain {
            guard self.conversation.card(ref)?.state == .asks else { return }
            self.conversation.set(ref, state: .working)
            do {
                _ = try await self.dependencies.foodLife.addPaid(PaidDraft(chf: spent.chf, label: spent.label))
                self.finish(ref)
            } catch {
                self.conversation.set(ref, state: .asks)
                self.offerErrors[ref] = await self.words(error)
            }
        }
    }

    // MARK: The letter

    func reword(_ ref: String, _ words: String) {
        guard !added.contains(ref + "|sent") else { return }
        conversation.reword(ref, String(words.prefix(OrbiLetter.most)))
    }

    /// The letter as it would go: their words, and their first name under them.
    func letter(_ ref: String) async -> String? {
        guard let words = conversation.card(ref)?.act.words, !words.isEmpty else { return nil }
        let name = (try? await dependencies.members.currentMember())?.firstName
        return OrbiLetter.signed(words, name: name)
    }

    /// The member read it and tapped Send. The only place where a message leaves; it cannot be taken back.
    func sendLetter(_ ref: String) {
        let key = ref + "|sent"
        guard conversation.card(ref)?.act.type == .message else { return }
        adding(key) {
            do {
                guard let text = await self.letter(ref) else { throw AppError.notFound }
                let member = try await self.dependencies.members.currentMember()
                try await self.dependencies.messaging.send(text, member: member, context: nil)
                self.added.insert(key)
                self.logCard(ref)
            } catch {
                self.offerErrors[key] = await self.words(error)
            }
        }
    }
}

enum OrbiLetter {
    /// What the message box itself takes.
    static let most = 2000

    static func signed(_ words: String, name: String?) -> String {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty, !text.localizedCaseInsensitiveContains(name) else { return text }
        return text + "\n" + name
    }
}
