import Foundation

// A workout told, with its exercises (docs/orbi.md): looked over, changed by touch or by words, saved after a yes, taken back.
extension OrbiModel {
    /// Its place in today's hours, beside its place among their workouts.
    private static func dayKey(_ ref: String) -> String { ref + "|day" }

    func workoutLog(_ work: OrbiWork) async {
        let ref = work.ref
        guard case .workoutLog(let told) = conversation.card(ref)?.act.payload else { fail(ref, Self.couldNot); return }
        let log = Self.titled(told)
        // Saved already, and put right with words: that is the yes.
        if memory[ref]?.workout != nil { await saveWorkout(ref, log) } else { conversation.set(ref, state: .asks, result: .workoutLog(log)) }
    }

    /// One they gave no name, until the server has found one.
    static func titled(_ log: OrbiWorkoutLog) -> OrbiWorkoutLog {
        var out = log
        if out.title.isEmpty { out.title = OrbiTitles.kind(.workout) }
        return out
    }

    /// By touch, on the card: before the yes it is only shown, afterwards it is saved again a moment later.
    func changeWorkout(_ ref: String, _ change: (inout OrbiWorkoutLog) -> Void) {
        if conversation.live.contains(where: { $0.ref == ref }) {
            changeLive(ref) { act in
                guard case .workoutLog(var log) = act.payload else { return }
                change(&log)
                log.recount()
                act.payload = .workoutLog(log)
            }
            return
        }
        guard let card = conversation.card(ref), card.state == .asks || card.state == .done || card.state == .working, case .workoutLog(var log) = card.result else { return }
        change(&log)
        log.recount()
        conversation.set(ref, result: .workoutLog(log))
        guard card.state != .asks else { return }
        memory[ref]?.settling?.cancel()
        memory[ref]?.settling = Task {
            try? await Task.sleep(for: Self.settling)
            guard !Task.isCancelled else { return }
            self.chain {
                guard case .workoutLog(let now) = self.conversation.card(ref)?.result else { return }
                await self.saveWorkout(ref, now)
            }
        }
    }

    func acceptWorkout(_ ref: String) {
        chain {
            guard let card = self.conversation.card(ref), card.state == .asks, case .workoutLog(let log) = card.result else { return }
            await self.saveWorkout(ref, log)
        }
    }

    private func saveWorkout(_ ref: String, _ log: OrbiWorkoutLog) async {
        let known = memory[ref]?.workout
        conversation.set(ref, state: .working, result: .workoutLog(log))
        do {
            guard !log.exercises.isEmpty else { throw AppError.notFound }
            memory[ref, default: OrbiMemory()].workout = try await dependencies.backend.saveWorkout(log, id: known).id
            offerErrors[ref] = nil
            await putInDay(ref, log)
            // As it stands now: more may have been changed meanwhile.
            finish(ref)
            await dependencies.training.loadDone(force: true)
        } catch {
            conversation.set(ref, state: .asks)
            offerErrors[ref] = await words(error)
        }
    }

    /// Today's hours get it as they get any workout told; another day keeps only the workout. A full day does not undo what was saved.
    private func putInDay(_ ref: String, _ log: OrbiWorkoutLog) async {
        let key = Self.dayKey(ref)
        guard log.date == ISO8601.dayString(Date()) else { _ = await removeEntry(key); return }
        guard let entry = memory[key]?.day?.entry.updated(with: log.entry) ?? OrbiDayEntry.make(log.entry, nowMinute: HomeClock.minuteOfDay()) else { return }
        await put(entry, ref: ref, key: key)
    }

    func removeWorkout(_ ref: String) async -> Bool {
        guard let id = memory[ref]?.workout else { return true }
        guard await removeEntry(Self.dayKey(ref)) else { return false }
        do {
            try await dependencies.backend.deleteWorkout(id: id)
            memory[ref]?.workout = nil
            await dependencies.training.loadDone(force: true)
            return true
        } catch {
            await fail(ref, error)
            return false
        }
    }
}
