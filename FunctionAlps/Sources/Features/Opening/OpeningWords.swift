import SwiftUI

/// Orbi's question: when the app opens it comes word by word, as if he were speaking. The rest of the time it is a plain text.
struct OpeningWords: View {
    let text: String
    let ink: Color
    @Environment(OpeningStage.self) private var stage: OpeningStage?

    var body: some View {
        let here = stage?.shows(.ask) ?? true
        OpeningSpoken(text: text, ink: ink, progress: here ? 1 : 0)
            .animation(speaking, value: here)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    private var speaking: Animation {
        guard let stage, let script = stage.script, stage.landed != nil, stage.frozen == nil else { return .easeOut(duration: 0.3) }
        let span = script.arrival(.ask)
        return .linear(duration: span.length).delay(span.start)
    }
}

/// The words are laid out from the start; only their ink comes, one after the other.
private struct OpeningSpoken: View, Animatable {
    let text: String
    let ink: Color
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View { spoken }

    private var spoken: Text {
        guard progress < 1 else { return Text(verbatim: text) }
        let words = text.split(separator: " ", omittingEmptySubsequences: false)
        let step: Double = 0.65 / Double(max(1, words.count))
        return words.enumerated().reduce(Text(verbatim: "")) { line, word in
            let shown: Double = FineMath.smooth(FineMath.clamp((progress - Double(word.offset) * step) / 0.35))
            let gap = word.offset == 0 ? "" : " "
            return line + Text(verbatim: gap + String(word.element)).foregroundStyle(ink.opacity(shown))
        }
    }
}
