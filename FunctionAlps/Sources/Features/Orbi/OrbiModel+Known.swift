import Foundation

// What he knows of them, on a card of his; and the recap of what was written down (docs/orbi.md).
extension OrbiModel {
    func recall(_ work: OrbiWork) async {
        let ref = work.ref
        guard case .memory(let recall) = conversation.card(ref)?.act.payload else { fail(ref, Self.couldNot); return }
        do {
            switch recall {
            case .read(let parts): ready(ref, .known(parts))
            case .forgetAll: conversation.set(ref, state: .asks, result: .recalled(recall))
            case .forget(let items):
                for item in items { if let kept = try await dependencies.orbiKnowledge.forget(item.id) { memory[ref, default: OrbiMemory()].notes.append(kept) } }
                finish(ref, .recalled(recall))
            case .correct(let id, let text, _):
                memory[ref, default: OrbiMemory()].notes = [try await dependencies.orbiKnowledge.correct(id, text)]
                finish(ref, .recalled(recall))
            }
        } catch {
            await fail(ref, error)
        }
    }

    func acceptForgetting(_ ref: String) {
        chain {
            guard self.conversation.card(ref)?.state == .asks else { return }
            self.conversation.set(ref, state: .working)
            do {
                try await self.dependencies.orbiKnowledge.forgetAll()
                self.finish(ref)
            } catch {
                self.conversation.set(ref, state: .asks)
                self.offerErrors[ref] = await self.words(error)
            }
        }
    }

    /// As it was: a corrected note has its old words again, a forgotten one is there again.
    func restoreNotes(_ ref: String) async -> Bool {
        while let last = memory[ref]?.notes.last {
            do {
                try await dependencies.orbiKnowledge.putBack(last)
                memory[ref]?.notes.removeLast()
            } catch {
                await fail(ref, error)
                return false
            }
        }
        return true
    }

    // MARK: On the card itself

    func forgetNote(_ note: OrbiKnown.Note, on ref: String) { change(note, on: ref) { try await self.dependencies.orbiKnowledge.forget(note.id); return nil } }

    func correctNote(_ note: OrbiKnown.Note, _ text: String, on ref: String) {
        change(note, on: ref) {
            try await self.dependencies.orbiKnowledge.correct(note.id, text)
            var new = note
            new.text = text
            return new
        }
    }

    private func change(_ note: OrbiKnown.Note, on ref: String, _ job: @escaping @MainActor () async throws -> OrbiKnown.Note?) {
        guard !busy.contains(note.id) else { return }
        busy.insert(note.id)
        offerErrors[ref] = nil
        chain {
            defer { self.busy.remove(note.id) }
            do {
                let new = try await job()
                guard case .known(var parts) = self.conversation.card(ref)?.result else { return }
                for p in parts.indices {
                    guard let i = parts[p].notes.firstIndex(where: { $0.id == note.id }) else { continue }
                    if let new { parts[p].notes[i] = new } else { parts[p].notes.remove(at: i) }
                }
                self.conversation.set(ref, result: .known(parts))
            } catch {
                self.offerErrors[ref] = await self.words(error)
            }
        }
    }

    // MARK: The recap

    func recap(_ work: OrbiWork) {
        guard case .recap(let recap) = conversation.card(work.ref)?.act.payload else { return }
        let refs = recap.refs + conversation.turn(of: work.ref).filter { !recap.refs.contains($0) }
        ready(work.ref, .recap(title: recap.title, refs: refs))
    }

    /// They have said nothing for a while: what was written down in this stretch, once more and whole. Once, and only when there is enough of it.
    func rested() {
        guard !waiting, problem == nil, later.isEmpty, inside.isEmpty, cover == nil else { return }
        let refs = conversation.toRecap
        guard refs.count >= OrbiConversation.recapFrom else { return }
        focus = conversation.recap(String(localized: "orbi.recap.title", defaultValue: "What I wrote down"), refs)
    }
}
