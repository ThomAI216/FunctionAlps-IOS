import SwiftUI

/// After the run: "how hard" (RPE 1–10), "how good" (1–5) and an optional note, saved with `member_log_training_run`.
/// A skipped sheet still records the run. When the whole session was done, the habit that prescribes it is ticked too.
struct SessionFinishView: View {
    let session: TrainingSession
    /// The heading before saving, the line under it, whether the whole session counts as done, and how the run is built.
    let title: String
    let summary: String
    let wholeDone: Bool
    let makeRun: @MainActor (Int?, Int?, String) -> TrainingRunWrite?
    let onClose: () -> Void
    /// The calendar entry the workout was opened from, if any: marked done once the run is saved.
    let entryId: String?

    init(model: SessionPlayerModel, entryId: String? = nil, onClose: @escaping () -> Void) {
        self.entryId = entryId
        session = model.session
        title = model.engine.reachedEnd ? String(localized: "training.finished", defaultValue: "Session complete")
            : String(localized: "training.stopped", defaultValue: "Session ended")
        summary = String(localized: "training.summary", defaultValue: "\(Countdown.clock(model.durationSeconds())) · \(model.engine.blocksDone) of \(model.session.blocks.count) exercises")
        wholeDone = model.engine.reachedEnd && model.engine.blocksDone == model.session.blocks.count
        makeRun = { rpe, enjoyment, comment in model.runWrite(rpe: rpe, enjoyment: enjoyment, comment: comment) }
        self.onClose = onClose
    }

    /// A workout with no blocks (one follow-along video): "I did this workout", logged with 0 blocks, completed now.
    init(videoWorkout session: TrainingSession, openedAt: Date, entryId: String? = nil, onClose: @escaping () -> Void) {
        self.entryId = entryId
        self.session = session
        title = String(localized: "training.video.finishTitle", defaultValue: "Nice work")
        summary = session.title
        wholeDone = true
        makeRun = { rpe, enjoyment, comment in
            TrainingLogic.videoRun(sessionId: session.id, openedAt: openedAt, now: Date(), rpe: rpe, enjoyment: enjoyment, comment: comment)
        }
        self.onClose = onClose
    }

    @Environment(AppDependencies.self) private var dependencies
    @State private var rpe: Int?
    @State private var enjoyment: Int?
    @State private var note = ""
    @State private var saving = false
    @State private var saved = false
    @State private var error: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                header
                if saved {
                    FAButton(title: String(localized: "training.close", defaultValue: "Close"), action: onClose)
                } else {
                    scale(title: String(localized: "training.rpe.title", defaultValue: "How hard was it?"),
                          range: 1...10, value: $rpe, word: TrainingLogic.rpeWord)
                    scale(title: String(localized: "training.enjoy.title", defaultValue: "How good did it feel?"),
                          range: 1...5, value: $enjoyment, word: TrainingLogic.enjoymentWord)
                    FACard {
                        VStack(alignment: .leading, spacing: 8) {
                            TrainingLabel(text: String(localized: "training.note.title", defaultValue: "A note (optional)"))
                            TextField(String(localized: "training.note.placeholder", defaultValue: "Anything your practitioner should know"),
                                      text: $note, axis: .vertical)
                                .lineLimit(3...6).font(FATypography.body)
                        }
                    }
                    if let error {
                        Text(error).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(FAColor.danger)
                    }
                    FAButton(title: saving ? String(localized: "action.saving", defaultValue: "Saving…") : String(localized: "training.save", defaultValue: "Save"),
                             isLoading: saving) { Task { await save(skipSheet: false) } }
                    Button(String(localized: "training.skipSheet", defaultValue: "Skip, just save the session")) { Task { await save(skipSheet: true) } }
                        .font(FATypography.sans(13, .semibold, relativeTo: .subheadline)).foregroundStyle(FAColor.inkSecondary)
                        .frame(maxWidth: .infinity).disabled(saving)
                }
            }
            .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, FASpacing.lg)
        }
        .faWall()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(saved ? String(localized: "training.saved", defaultValue: "Session saved") : title)
                .font(FATypography.display(28, relativeTo: .largeTitle)).foregroundStyle(FAColor.ink).accessibilityAddTraits(.isHeader)
            Text(summary)
                .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(FAColor.inkSecondary)
        }
    }

    private func scale(title: String, range: ClosedRange<Int>, value: Binding<Int?>, word: @escaping (Int) -> String) -> some View {
        FACard {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(FATypography.headline).foregroundStyle(FAColor.ink)
                HStack(spacing: 6) {
                    ForEach(Array(range), id: \.self) { n in
                        let on = value.wrappedValue == n
                        Button { value.wrappedValue = on ? nil : n } label: {
                            Text("\(n)")
                                .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                                .foregroundStyle(on ? Color.white : FAColor.ink)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(on ? FAColor.brand : Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ProfilePalette.hairline, lineWidth: on ? 0 : 1) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(n), \(word(n))")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                Text(value.wrappedValue.map(word) ?? " ")
                    .font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(FAColor.inkSecondary)
            }
        }
    }

    private func save(skipSheet: Bool) async {
        guard !saving else { return }
        guard let run = makeRun(skipSheet ? nil : rpe, skipSheet ? nil : enjoyment, skipSheet ? "" : note) else {
            onClose(); return   // never started: nothing to record
        }
        saving = true; error = nil
        defer { saving = false }
        let result = await dependencies.training.logRunReturningId(run, totalBlocks: session.blocks.count)
        if let failure = result.error {
            error = failure
            return
        }
        // Opened from the calendar: tick that entry with this run (fail-soft; the run is already saved).
        if let entryId, let runId = result.runId { await dependencies.schedule.complete(entryId: entryId, runId: runId) }
        // The whole session done: tick the habit that prescribes it (the same completion Home writes).
        if wholeDone, let plan = dependencies.habits.plan, let habit = TrainingLogic.habit(for: session.id, in: plan) {
            await dependencies.habits.markDoneToday(habitId: habit.id)
        }
        saved = true
    }
}

/// One run: the player until the session ends, then the finish sheet. Presented full-screen over the session overview.
struct TrainingRunFlow: View {
    let onClose: () -> Void
    let entryId: String?
    @State private var model: SessionPlayerModel

    init(session: TrainingSession, entryId: String? = nil, onClose: @escaping () -> Void) {
        self.onClose = onClose
        self.entryId = entryId
        _model = State(initialValue: SessionPlayerModel(session: session))
    }

    var body: some View {
        if model.engine.isFinished && model.hasStarted {
            SessionFinishView(model: model, entryId: entryId, onClose: onClose)
        } else {
            SessionPlayerView(model: model, onClose: onClose)
        }
    }
}
