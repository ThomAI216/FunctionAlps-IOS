import SwiftUI

/// The bottom of the check-in: Done, and Orbi. A tap on Orbi listens for up to five minutes while the sliders stay in reach;
/// what was said is then read, and the strip shows what it filled.
struct CheckinDock: View {
    let model: CheckinPageModel
    let dictation: SpeechDictation?
    let theme: HomeTheme
    let finishing: Bool
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var began = Date()

    private var listening: Bool { dictation?.listening == true }
    private var working: Bool { dictation?.transcribing == true || model.reading }
    private var talks: Bool { listening || working }

    var body: some View {
        VStack(spacing: 10) {
            if let line = strip { stripView(line) }
            HStack(alignment: .center, spacing: 12) {
                if talks { listeningPill } else { done }
                orbi
            }
        }
        .padding(.leading, 16).padding(.trailing, 12)
        .padding(.top, 36).padding(.bottom, 8)
        .background {
            LinearGradient(stops: [.init(color: theme.sheetBottom.opacity(0), location: 0), .init(color: theme.sheetBottom, location: 0.45), .init(color: theme.sheetBottom, location: 1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
        .animation(.easeInOut(duration: 0.3), value: talks)
        .onChange(of: listening) { _, on in if on { began = Date() } }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var done: some View {
        Button(action: onDone) {
            Group {
                if finishing { ProgressView().tint(Color.white) } else { Text(String(localized: "sleep.recorded.done", defaultValue: "Done")).font(FATypography.sans(17, .semibold, relativeTo: .body)) }
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(theme.button, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(finishing)
    }

    private var orbi: some View {
        Button { dictation?.toggle() } label: {
            FAOrbMark(size: talks ? 84 : 74)
                .background {
                    if talks { Circle().fill(Color(hex: 0x3B774D, opacity: 0.22)).blur(radius: 14).padding(-10) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(dictation == nil || working || finishing)
        .accessibilityLabel(listening ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down") : String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
    }

    private var listeningPill: some View {
        HStack(spacing: 10) {
            Text(listening ? String(localized: "checkin.talk.listening", defaultValue: "I'm listening. Talk and slide.")
                 : dictation?.transcribing == true ? String(localized: "note.voice.transcribing", defaultValue: "Writing it down…") : String(localized: "story.extracting", defaultValue: "Reading what you said…"))
                .font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if listening {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int(SpeechDictation.storySeconds - context.date.timeIntervalSince(began)))
                    Text(verbatim: String(format: "%d:%02d", left / 60, left % 60)).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit().foregroundStyle(theme.muted)
                }
            } else { ProgressView().tint(theme.ink) }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 58)
        .modifier(HomeGlass(theme: theme, radius: 29))
    }

    private enum Strip { case filled(String), problem(String) }

    private var strip: Strip? {
        if talks { return nil }
        if case .failed(let message) = model.saveState { return .problem(message) }
        if let error = dictation?.error { return .problem(error) }
        if model.readFailed { return .problem(String(localized: "checkin.talk.readFailed", defaultValue: "We couldn't read it just now. Your words are kept in your note.")) }
        let summary = model.sheet.summary(of: model.filled)
        return summary.isEmpty ? nil : .filled(summary)
    }

    @ViewBuilder
    private func stripView(_ strip: Strip) -> some View {
        HStack(spacing: 10) {
            switch strip {
            case .filled(let text):
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.green).accessibilityHidden(true)
                Text(text).lineLimit(2).foregroundStyle(theme.ink)
                Spacer(minLength: 0)
                Button(String(localized: "story.undo", defaultValue: "Undo")) { model.undoFill() }
                    .buttonStyle(.plain).font(FATypography.sans(14, .semibold, relativeTo: .callout)).foregroundStyle(theme.green).frame(minHeight: 44)
            case .problem(let text):
                Text(text).foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
            }
        }
        .font(FATypography.sans(14, relativeTo: .callout))
        .padding(.horizontal, 18)
        .modifier(HomeGlass(theme: theme, radius: 22))
        .transition(.opacity)
    }
}
