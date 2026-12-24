import Foundation

// Workouts and small moments in today (only today, never the usual week), and the changes of the day or the week that wait for a yes.
extension OrbiModel {
    private struct Today {
        let date: String
        let day: LifeDay
        let change: DayChange?
    }

    /// Today as it stands: the member's own change of it, else the worked-out day.
    private func today() async throws -> Today {
        let life = dependencies.foodLife
        _ = try await life.loadLife()
        guard let day = try await life.loadDays(count: 1).first else { throw AppError.unknown(detail: "no day") }
        let own = day.change?.kind == .custom ? day.change?.day : nil
        return Today(date: day.date, day: own ?? LifeDayEdit.editable(day), change: day.change)
    }

    private func store(_ day: LifeDay, date: String) async throws {
        try await dependencies.foodLife.setChange(DayChange(kind: .custom, at: nil, people: nil, day: day), day: date)
        _ = try? await dependencies.foodLife.loadDays(from: date, count: 1)
    }

    // MARK: Done today

    func dayEntry(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone else { return }
        let written = memory[ref]?.day
        guard let entry = written.map({ $0.entry.updated(with: work.change) }) ?? OrbiDayEntry.make(card.act, nowMinute: HomeClock.minuteOfDay()) else {
            fail(ref, Self.couldNot)
            return
        }
        await put(entry, ref: ref, key: ref)
    }

    /// Writes the entry into today, in place of what this key wrote before.
    func put(_ entry: OrbiDayEntry, ref: String, key: String) async {
        let written = memory[key]?.day
        do {
            let now = try await today()
            let base = written.map { $0.entry.removed(from: now.day) } ?? now.day
            guard let next = entry.added(to: base) else {
                refuse(ref, key: key, String(localized: "orbi.day.full", defaultValue: "Today is already full. Tell me what to take off."))
                return
            }
            if next != now.day {
                try await store(next, date: now.date)
                memory[key, default: OrbiMemory()].day = OrbiMemory.DayWrite(date: now.date, before: written?.before ?? now.change, written: next, entry: entry)
            }
            else if written == nil {
                // It stood in the day already (planned, or told before): from here on a change is a change of that one.
                memory[key, default: OrbiMemory()].day = OrbiMemory.DayWrite(date: now.date, before: now.change, written: now.day, entry: entry)
            }
            if key == ref { finish(ref, .entry(entry)) } else { added.insert(key); changed() }
        } catch {
            refuse(ref, key: key, await words(error))
        }
    }

    /// A card of its own says it on itself; a button under an offer says it beside the button.
    private func refuse(_ ref: String, key: String, _ message: String) {
        if key == ref { fail(ref, message) } else { offerErrors[key] = message }
    }

    func removeEntry(_ key: String) async -> Bool {
        guard let written = memory[key]?.day else { return true }
        do {
            let now = try await today()
            if now.date == written.date {
                if now.day == written.written {
                    try await dependencies.foodLife.setChange(written.before, day: written.date)
                    _ = try? await dependencies.foodLife.loadDays(from: written.date, count: 1)
                } else {
                    // Something else came after: only this one leaves.
                    try await store(written.entry.removed(from: now.day), date: written.date)
                }
            }
            memory[key]?.day = nil
            return true
        } catch {
            if conversation.card(key) == nil { offerErrors[key] = await words(error) } else { await fail(key, error) }
            return false
        }
    }

    // MARK: A change that waits for a yes

    func plan(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), let words = card.act.words, card.state != .undone else { return }
        let usual = card.act.scope == "usual"
        let life = dependencies.foodLife
        do {
            let read = try await life.loadLife(refresh: true)
            let asked = LifeTopic.allCases.map(\.rawValue)
            let nothing = String(localized: "orbi.plan.nothing", defaultValue: "I couldn't find a change in that. Say the day and the time?")
            if usual {
                let talk = try await life.talk(words, life: read.life, asked: asked)
                guard talk.life != read.life else { fail(ref, nothing); return }
                let weekday = talk.weekdays.first ?? YourDay.weekday(ISO8601.dayString(Date()))
                let before = read.life.day(weekday: weekday), after = talk.life.day(weekday: weekday)
                var lines = OrbiPlanWords.lines(before, after)
                if lines.isEmpty {
                    lines = talk.changed.compactMap(LifeTopic.init(rawValue:)).compactMap { LifeSummary.line($0, talk.life, weekday: weekday) }
                }
                conversation.set(ref, state: .asks, result: .plan(OrbiPlan(usual: true, date: nil, before: before, after: after, lines: lines,
                                                                          life: talk.life, previousLife: read.life)))
            } else {
                let now = try await today()
                // The server reads a week: today's row holds today as it stands.
                var week = read.life
                if let i = week.days.firstIndex(where: { $0.weekday == now.day.weekday }) { week.days[i] = now.day }
                let talk = try await life.talk(words, life: week, asked: asked)
                let after = talk.life.day(weekday: now.day.weekday)
                guard after != now.day else { fail(ref, nothing); return }
                conversation.set(ref, state: .asks, result: .plan(OrbiPlan(usual: false, date: now.date, before: now.day, after: after,
                                                                          lines: OrbiPlanWords.lines(now.day, after), previousChange: now.change)))
            }
            focus = ref
        } catch {
            await fail(ref, error)
        }
    }

    /// The member's yes.
    func accept(_ ref: String) {
        chain {
            guard let card = self.conversation.card(ref), case .plan(let plan) = card.result else { return }
            self.conversation.set(ref, state: .working)
            do {
                if let date = plan.date {
                    try await self.store(plan.after, date: date)
                } else if let life = plan.life {
                    try await self.dependencies.foodLife.save(life)
                }
                self.finish(ref)
            } catch {
                self.conversation.set(ref, state: .asks)
                self.offerErrors[ref] = await self.words(error)
            }
        }
    }

    func leaveIt(_ ref: String) { conversation.set(ref, state: .declined) }

    func revert(_ ref: String, _ plan: OrbiPlan) async -> Bool {
        do {
            if let date = plan.date {
                try await dependencies.foodLife.setChange(plan.previousChange, day: date)
                _ = try? await dependencies.foodLife.loadDays(from: date, count: 1)
            } else if let life = plan.previousLife {
                try await dependencies.foodLife.save(life)
            }
            return true
        } catch {
            await fail(ref, error)
            return false
        }
    }
}

/// What differs between two days, in the words of the day page.
enum OrbiPlanWords {
    static func lines(_ before: LifeDay, _ after: LifeDay) -> [String] {
        var out: [String] = []
        if before.wake != after.wake { out.append("\(LifeDayNames.wake) \(after.wake)") }
        if before.work != after.work {
            if let work = after.work {
                let hours = [work.start, work.end].compactMap { $0 }.joined(separator: " – ")
                out.append([DayWords.work(work.kind), hours].filter { !$0.isEmpty }.joined(separator: " "))
            }
        }
        for meal in after.meals where !before.meals.contains(meal) { out.append("\(DayWords.meal(meal.slot)) \(meal.at)") }
        for session in after.training where !before.training.contains(session) { out.append("\(DayWords.sport(session.kind)) \(session.at)") }
        for moment in after.moments ?? [] where !(before.moments ?? []).contains(moment) { out.append("\(DayWords.moment(moment.kind)) \(moment.at)") }
        let gone = before.training.filter { old in !after.training.contains { $0.kind == old.kind } }
        for session in gone {
            out.append(String(localized: "orbi.plan.removed", defaultValue: "No more") + ": " + DayWords.sport(session.kind))
        }
        if before.sleep != after.sleep { out.append("\(LifeDayNames.bed) \(after.sleep)") }
        return out
    }
}
