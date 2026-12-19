import SwiftUI

/// "Tell us about your day" (owner, 2026-12-18): at the top of the daily functional check-in the member can talk or
/// type as much as they like; at the bottom, "Anything else?" adds to the same note. Both are the evening's one note,
/// which the care team reads. The words are read by `checkin-extract` (sovereign) and fill only the answers the
/// member has not given yet; they see them below and can change or undo them before Save.

/// The note's microphone: tap, talk (up to five minutes), tap again; the words go to `transcribe-audio` (sovereign
/// Whisper) and are handed to `onWords`. Nothing is kept but the words.
struct DictationMic: View {
    let maxSeconds: TimeInterval
    let onWords: (String) -> Void

    @Environment(AppDependencies.self) private var dependencies
    @State private var dictation: SpeechDictation?
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 10) {
            if let d = dictation {
                button(d)
                Text(status(d))
                    .font(FATypography.sans(12, relativeTo: .caption))
                    .foregroundStyle(d.error == nil ? FAColor.inkSecondary : FAColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task {
            guard dictation == nil else { return }
            let meals = dependencies.meals
            let d = SpeechDictation(purpose: .answer, maxSeconds: maxSeconds) { audio, mime in try await meals.transcribe(audio: audio, mimeType: mime) }
            d.onFinal = { words in onWords(words) }
            dictation = d
        }
    }

    private func status(_ d: SpeechDictation) -> String {
        if let error = d.error { return error }
        if d.listening { return String(localized: "story.voice.listening", defaultValue: "Listening… take your time, tap again when you're done") }
        if d.transcribing { return String(localized: "note.voice.transcribing", defaultValue: "Writing it down…") }
        return String(localized: "story.voice.hint", defaultValue: "Rather talk? Tap the mic and tell us, up to five minutes.")
    }

    private func button(_ d: SpeechDictation) -> some View {
        Button { d.toggle() } label: {
            ZStack {
                Circle().fill(d.listening ? FAColor.danger : FAColor.forestSoft)
                if d.transcribing {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: d.listening ? "stop.fill" : "mic.fill")
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                }
            }
            .frame(width: 44, height: 44)
            .opacity(d.listening && pulse ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(d.transcribing)
        .accessibilityLabel(d.listening
            ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down")
            : String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
        .onChange(of: d.listening) { _, on in
            if on { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulse = true } } else { withAnimation(.default) { pulse = false } }
        }
    }
}

/// The top of the daily check-in: the day in the member's own words.
struct DayStoryCard: View {
    @Bindable var model: CheckinMomentViewModel
    @Bindable var gut: GutCheckinViewModel

    var body: some View {
        FACard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "story.title", defaultValue: "Tell us about your day"))
                        .font(FATypography.headline).foregroundStyle(FAColor.ink)
                    Text(String(localized: "story.subtitle", defaultValue: "Talk or type, as much as you like. We fill in what we can below, and your care team reads every word."))
                        .font(FATypography.caption).foregroundStyle(FAColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TextField(String(localized: "story.placeholder", defaultValue: "How did you sleep, eat, move, feel? What stood out today?"),
                          text: $gut.notes, axis: .vertical)
                    .lineLimit(3...12)
                    .font(FATypography.sans(14.5, relativeTo: .body)).foregroundStyle(FAColor.ink)
                    .padding(12)
                    .modifier(FAGlassSurface(cornerRadius: 14))
                DictationMic(maxSeconds: SpeechDictation.storySeconds) { words in
                    let current = gut.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                    gut.notes = current.isEmpty ? words : current + " " + words
                    Task { await model.fillFromNote() }
                }
                NoteFillStatus(model: model)
            }
        }
        .disabled(model.lock.isLocked)
    }
}

/// "We filled in 4 answers from what you said · check them below · Undo", or the button to read typed words.
struct NoteFillStatus: View {
    @Bindable var model: CheckinMomentViewModel

    var body: some View {
        if model.extracting {
            HStack(spacing: 8) {
                ProgressView()
                Text(String(localized: "story.extracting", defaultValue: "Reading what you said…"))
                    .font(FATypography.caption).foregroundStyle(FAColor.inkSecondary)
            }
        } else if model.noteChangedSinceFill {
            Button { Task { await model.fillFromNote() } } label: {
                Label(String(localized: "story.fill", defaultValue: "Fill in the check-in from this"), systemImage: "wand.and.stars")
                    .font(FATypography.sans(13, .semibold, relativeTo: .callout)).foregroundStyle(FAColor.forestSoft)
            }
            .buttonStyle(.plain)
        } else if !model.filledFromNote.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(FAColor.forestSoft).accessibilityHidden(true)
                Text(String(localized: "story.filled", defaultValue: "We filled in \(model.filledFromNote.count) answers from what you said. Check them below, anything can be changed."))
                    .font(FATypography.caption).foregroundStyle(FAColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button(String(localized: "story.undo", defaultValue: "Undo")) { model.undoFill() }
                    .font(FATypography.sans(13, .semibold, relativeTo: .callout)).foregroundStyle(FAColor.forestSoft)
                    .buttonStyle(.plain)
            }
        } else if model.extractFailed {
            Text(String(localized: "story.extractFailed", defaultValue: "We couldn't read it just now. Your words are kept in your note; fill in below as usual."))
                .font(FATypography.caption).foregroundStyle(FAColor.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The bottom of the daily check-in: one more nudge, added to the same note.
struct AnythingElseCard: View {
    @Bindable var model: CheckinMomentViewModel
    @State private var added = false

    var body: some View {
        FACard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "story.more.title", defaultValue: "Anything else about today?"))
                        .font(FATypography.headline).foregroundStyle(FAColor.ink)
                    Text(String(localized: "story.more.subtitle", defaultValue: "A meal, a symptom, a worry, a good moment. Small things help your care team see the pattern."))
                        .font(FATypography.caption).foregroundStyle(FAColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TextField(String(localized: "story.more.placeholder", defaultValue: "Type it here, or tap the mic"), text: $model.moreDraft, axis: .vertical)
                    .lineLimit(2...8)
                    .font(FATypography.sans(14.5, relativeTo: .body)).foregroundStyle(FAColor.ink)
                    .padding(12)
                    .modifier(FAGlassSurface(cornerRadius: 14))
                HStack(spacing: 12) {
                    DictationMic(maxSeconds: SpeechDictation.storySeconds) { words in add(words) }
                    Spacer(minLength: 0)
                    if !model.moreDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button(String(localized: "story.more.add", defaultValue: "Add")) { add(model.moreDraft) }
                            .font(FATypography.sans(14, .semibold, relativeTo: .body)).foregroundStyle(FAColor.forestSoft)
                            .buttonStyle(.plain)
                    }
                }
                if added {
                    Text(String(localized: "story.more.added", defaultValue: "Added to your note at the top."))
                        .font(FATypography.caption).foregroundStyle(FAColor.inkSecondary)
                }
            }
        }
        .disabled(model.lock.isLocked)
    }

    private func add(_ words: String) {
        model.moreDraft = ""
        added = true
        Task { await model.addToNote(words) }
    }
}
