import SwiftUI

/// A calm, wordless pacer for a breathing card: the circle swells and settles while a timer runs for the card's
/// duration. It sets no rhythm of its own in words — the steps above say how to breathe (rule 6).
struct BreathPacer: View {
    let minutes: Int?
    @State private var running = false
    @State private var remaining = 0
    @State private var expanded = false
    /// When the timer ends: the countdown is computed from it, so a locked phone loses nothing (`Countdown`, shared with the session player).
    @State private var countdown: Countdown?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                FineArt(.breath)
                    .scaleEffect(running && !reduceMotion ? (expanded ? 1.0 : 0.78) : 0.9)
                    .animation(running ? .easeInOut(duration: 5).repeatForever(autoreverses: true) : .easeOut(duration: 0.4), value: expanded)
                button
            }
            .frame(height: 290)
            Text(running ? Countdown.clock(remaining) : String(localized: "action.breath.follow", defaultValue: "Follow the steps with the circle"))
                .font(running ? FATypography.display(26, relativeTo: .title2) : FATypography.sans(15, relativeTo: .subheadline))
                .monospacedDigit()
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .task(id: running) {
            guard running else { return }
            while running, let countdown, !Task.isCancelled {
                remaining = countdown.remaining(at: Date())
                if countdown.isDone(at: Date()) { break }
                try? await Task.sleep(for: .milliseconds(500))
            }
            if running, !Task.isCancelled { running = false; expanded = false }
        }
    }

    private var button: some View {
        let start = String(localized: "action.breath.start", defaultValue: "Start") + (minutes.map { " · " + String(localized: "action.minutes", defaultValue: "\($0) min") } ?? "")
        return Button {
            running.toggle()
            expanded = running
            countdown = running ? Countdown(from: Date(), seconds: (minutes ?? 3) * 60) : nil
            remaining = (minutes ?? 3) * 60
        } label: {
            Text(running ? String(localized: "action.breath.stop", defaultValue: "Stop") : start)
                .font(FATypography.sans(18, .medium, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                .multilineTextAlignment(.center)
                .padding(12)
                .frame(minWidth: 124, minHeight: 124)
                .background(Color.white, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
