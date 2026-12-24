import SwiftUI

/// The field with the camera inside it, there from the first moment, and the microphone. Words written turn the microphone into Send.
struct OrbiComposer: View {
    @Binding var text: String
    let focused: FocusState<Bool>.Binding
    let listening: Bool
    /// The words are on their way: nothing more is sent until they are answered.
    let busy: Bool
    let onSend: () -> Void
    let onCamera: () -> Void
    let onTalk: () -> Void
    @Environment(\.orbiPaint) private var paint

    /// White in the evening, Home's green by day.
    private var fill: Color { paint.dark ? Color.white : paint.theme.button }
    private var on: Color { paint.dark ? HomeTheme.day.ink : Color.white }

    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            field
            if empty { microphone } else { send }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
    }

    private var field: some View {
        HStack(alignment: .bottom, spacing: 0) {
            TextField("", text: $text, prompt: Text(String(localized: "orbi.write", defaultValue: "Write to Orbi…")).foregroundStyle(paint.soft), axis: .vertical)
                .focused(focused)
                .lineLimit(1...5)
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(paint.ink).tint(paint.ink)
                .padding(.leading, 20).padding(.vertical, 17)
                .accessibilityLabel(String(localized: "orbi.write", defaultValue: "Write to Orbi…"))
            Button(action: onCamera) {
                Image(systemName: "camera").font(.system(size: 20)).foregroundStyle(paint.ink)
                    .frame(width: 52, height: 56).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .accessibilityLabel(String(localized: "orbi.photo.take", defaultValue: "Take a photo"))
        }
        .frame(minHeight: 56)
        // The ground's own colour under the glass: the cards scroll behind it.
        .modifier(CheckinPane(paint: paint, radius: 28, firm: true))
    }

    private var microphone: some View {
        Button(action: onTalk) {
            Group {
                if listening {
                    OrbiDrawing(sketch: .voice, tint: on).frame(width: 34, height: 24)
                } else {
                    Image(systemName: "mic").font(.system(size: 22)).foregroundStyle(on)
                }
            }
            .frame(width: 56, height: 56)
            .background(fill, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(listening ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down") : String(localized: "life.talk.talk", defaultValue: "Talk to Orbi"))
    }

    private var send: some View {
        Button(action: onSend) {
            Image(systemName: "arrow.up").font(.system(size: 20, weight: .semibold)).foregroundStyle(on)
                .frame(width: 56, height: 56).background(fill.opacity(busy ? 0.5 : 1), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(String(localized: "messages.send", defaultValue: "Send message"))
    }
}

/// While the words come: erase, done, and for a check-in the way to fill it in by hand.
struct OrbiListeningFoot: View {
    let writing: Bool
    let onErase: () -> Void
    let onDone: () -> Void
    /// Nil when this is no check-in.
    let onHand: (() -> Void)?
    @Environment(\.orbiPaint) private var paint

    private var fill: Color { paint.dark ? Color.white : paint.theme.button }
    private var on: Color { paint.dark ? HomeTheme.day.ink : Color.white }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                OrbiLink(title: String(localized: "orbi.erase", defaultValue: "Erase"), action: onErase).frame(maxWidth: .infinity, alignment: .leading)
                done
                Group {
                    if let onHand { OrbiLink(title: String(localized: "orbi.byHand", defaultValue: "By hand"), action: onHand) } else { Color.clear.frame(height: 44) }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Text(writing ? String(localized: "note.voice.transcribing", defaultValue: "Writing it down…") : String(localized: "orbi.tapDone", defaultValue: "Tap when you're done"))
                .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(paint.ink)
        }
        .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var done: some View {
        Button(action: onDone) {
            Group {
                if writing { ProgressView().tint(on) } else { OrbiDrawing(sketch: .voice, tint: on).frame(width: 44, height: 30) }
            }
            .frame(width: 76, height: 76)
            .background(fill, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(writing)
        .accessibilityLabel(String(localized: "note.voice.stop", defaultValue: "Stop and write it down"))
    }
}
