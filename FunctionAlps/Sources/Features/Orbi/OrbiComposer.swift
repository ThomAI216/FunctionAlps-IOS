import SwiftUI

/// The foot of the page: the field with the camera inside it, and one button beside it. While he hears them the field is their voice, a wave with the last words
/// under it and a cross to throw it away; the button is a stop square for as long as there is something to stop (`OrbiVoiceState`).
struct OrbiComposer: View {
    @Binding var text: String
    let focused: FocusState<Bool>.Binding
    let state: OrbiVoiceState
    /// The microphone is open, though he may be thinking.
    let hears: Bool
    /// He has something to answer first: no photo now.
    let busy: Bool
    /// Heard so far in this turn.
    let words: String
    let level: @MainActor () -> Double
    let bars: @MainActor () -> [Double]
    let onPress: () -> Void
    let onCancel: () -> Void
    let onCamera: () -> Void
    @Environment(\.orbiPaint) private var paint

    private var typed: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// The field gives its place to the voice.
    private var voice: Bool { hears || state == .opening || state == .writing }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            HStack(alignment: .bottom, spacing: 0) {
                if voice { heard } else { field }
                camera
            }
            .frame(minHeight: 56)
            // The ground's own colour under the glass: the cards scroll behind it.
            .modifier(CheckinPane(paint: paint, radius: 28, firm: true))
            OrbiTalkButton(state: state, typed: typed, level: level, action: onPress)
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
    }

    private var field: some View {
        TextField("", text: $text, prompt: Text(String(localized: "orbi.write", defaultValue: "Write to Orbi…")).foregroundStyle(paint.soft), axis: .vertical)
            .focused(focused)
            .lineLimit(1...5)
            .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(paint.ink).tint(paint.ink)
            .padding(.leading, 20).padding(.vertical, 17)
            .accessibilityLabel(String(localized: "orbi.write", defaultValue: "Write to Orbi…"))
    }

    private var camera: some View {
        Button(action: onCamera) {
            Image(systemName: "camera").font(.system(size: 20)).foregroundStyle(paint.ink)
                .frame(width: 52, height: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .opacity(busy ? 0.45 : 1)
        .accessibilityLabel(String(localized: "orbi.photo.take", defaultValue: "Take a photo"))
    }

    // MARK: The voice

    private var heard: some View {
        HStack(spacing: 0) {
            cross
            VStack(alignment: .leading, spacing: 3) {
                OrbiWave(ink: paint.ink, still: state == .opening || state == .writing, level: level, bars: bars).frame(height: 24)
                Text(line).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(paint.ink)
                    .lineLimit(1).truncationMode(.head)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line)
            .accessibilityAddTraits(.updatesFrequently)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The last words are not thrown away any more once they are being written down.
    private var cross: some View {
        Button(action: onCancel) {
            Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(paint.ink)
                .frame(width: 48, height: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(state == .writing)
        .opacity(state == .writing ? 0.45 : 1)
        .accessibilityLabel(state == .thinking ? String(localized: "orbi.voice.close", defaultValue: "Close the microphone") : String(localized: "orbi.voice.cancel", defaultValue: "Cancel, and send nothing"))
    }

    private var line: String {
        switch state {
        case .opening: String(localized: "orbi.voice.opening", defaultValue: "One moment…")
        case .writing: String(localized: "note.voice.transcribing", defaultValue: "Writing it down…")
        case .thinking: String(localized: "orbi.voice.goOn", defaultValue: "Thinking. You can go on.")
        case .resting, .listening: words.isEmpty ? String(localized: "orbi.voice.listening", defaultValue: "Listening") : words
        }
    }
}

/// The one button beside the field: a microphone, an arrow for written words, a stop square while he hears them or thinks, and a moment of work in between.
struct OrbiTalkButton: View {
    let state: OrbiVoiceState
    let typed: Bool
    let level: @MainActor () -> Double
    let action: () -> Void
    @Environment(\.orbiPaint) private var paint

    static let size: CGFloat = 56

    /// White in the evening, Home's green by day.
    private var fill: Color { paint.dark ? Color.white : paint.theme.button }
    private var on: Color { paint.dark ? HomeTheme.day.ink : Color.white }
    private var sign: OrbiVoiceState.Sign { state.sign(typed: typed) }

    var body: some View {
        Button(action: action) {
            shown
                .frame(width: Self.size, height: Self.size)
                .background(fill, in: Circle())
                .background { ring }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(sign == .working)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var shown: some View {
        switch sign {
        case .microphone: Image(systemName: "mic").font(.system(size: 22)).foregroundStyle(on)
        case .arrow: Image(systemName: "arrow.up").font(.system(size: 20, weight: .semibold)).foregroundStyle(on)
        case .stop: RoundedRectangle(cornerRadius: 4.5, style: .continuous).fill(on).frame(width: 18, height: 18)
        case .working: ProgressView().tint(on)
        }
    }

    /// He hears them: it breathes with the voice. He thinks: an arc goes round.
    @ViewBuilder
    private var ring: some View {
        if state == .listening {
            OrbiVoiceRing(ink: fill, level: level)
        } else if state == .thinking {
            OrbiThoughtRing(ink: fill)
        }
    }

    private var label: String {
        switch state {
        case .resting: typed ? String(localized: "messages.send", defaultValue: "Send message") : String(localized: "life.talk.talk", defaultValue: "Talk to Orbi")
        case .opening: String(localized: "orbi.voice.cancel", defaultValue: "Cancel, and send nothing")
        case .listening: String(localized: "orbi.voice.stop", defaultValue: "Stop listening and send")
        case .writing: String(localized: "note.voice.transcribing", defaultValue: "Writing it down…")
        case .thinking: String(localized: "orbi.voice.stopAnswer", defaultValue: "Stop the answer")
        }
    }
}
