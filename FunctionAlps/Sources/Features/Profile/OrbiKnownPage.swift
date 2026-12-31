import SwiftUI

/// "What Orbi knows", from Profile: by day, week, month and in general. Every line that came from the member's words can be corrected or deleted, or all of them.
struct OrbiKnownPage: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var parts: [OrbiKnown.Part]?
    @State private var failed = false
    @State private var busy: Set<String> = []
    @State private var problem = false
    @State private var asksAll = false

    var body: some View {
        QuietPage {
            QuietTop(title: String(localized: "orbi.knows.title", defaultValue: "What Orbi knows"), backLabel: String(localized: "tab.profile", defaultValue: "Profile"),
                     intro: String(localized: "orbi.knows.sub", defaultValue: "By day, week, month and in general. Yours to correct or delete"))
            Group {
                if let parts {
                    OrbiKnownView(parts: parts, busy: busy, onCorrect: { note, text in change(note) { _ = try await $0.correct(note.id, text) } }, onForget: { note in change(note) { _ = try await $0.forget(note.id) } })
                    if parts.contains(where: { !$0.notes.isEmpty || !$0.facts.isEmpty }) {
                        Button { asksAll = true } label: {
                            Text(String(localized: "orbi.knows.all", defaultValue: "Forget everything")).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(QuietColor.red)
                                .frame(minHeight: 48, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 26)
                    }
                } else if failed {
                    FAErrorState(title: String(localized: "orbi.knows.unavailable", defaultValue: "I can't show it just now. Try again in a moment."), message: "") { Task { await load() } }
                } else {
                    FALoadingState()
                }
            }
            .padding(.top, 26)
            if CoachFeature.isOpenForMember { OrbiCoachChoice().padding(.top, 34) }
        }
        .task { await load() }
        .alert(String(localized: "error.title", defaultValue: "Something went wrong"), isPresented: $problem) {
            Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
        }
        .confirmationDialog(String(localized: "orbi.knows.all.ask", defaultValue: "Orbi forgets everything he knows about you. This cannot be undone."), isPresented: $asksAll, titleVisibility: .visible) {
            Button(String(localized: "orbi.knows.all", defaultValue: "Forget everything"), role: .destructive) { Task { await forgetAll() } }
            Button(String(localized: "action.cancel", defaultValue: "Cancel"), role: .cancel) {}
        }
    }

    private func load() async {
        failed = false
        do { parts = try await dependencies.orbiKnowledge.load() } catch {
            Log.data.error("orbi.knows: \(String(describing: error), privacy: .public)")
            failed = parts == nil
        }
    }

    private func change(_ note: OrbiKnown.Note, _ what: @escaping @MainActor (OrbiKnowledge) async throws -> Void) {
        guard busy.insert(note.id).inserted else { return }
        Task {
            defer { busy.remove(note.id) }
            do { try await what(dependencies.orbiKnowledge) } catch { problem = true; return }
            await load()
        }
    }

    private func forgetAll() async {
        do { try await dependencies.orbiKnowledge.forgetAll() } catch { problem = true; return }
        await load()
    }
}
