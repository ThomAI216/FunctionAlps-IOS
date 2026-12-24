import SwiftUI

/// A breathing circle with its own button, where a card is used in the middle of something else (Orbi). `pace` is the rhythm of the card's
/// words (`BreathPace.guide`) and is said under the circle; without it the circle keeps its slow even breath and says nothing.
struct BreathPacer: View {
    let minutes: Int?
    var pace: BreathPace? = nil
    @State private var running = false
    @State private var remaining = 0
    @State private var part: BreathPace.Part = .inhale
    @State private var began: Date?

    private var seconds: Int { (minutes ?? 3) * 60 }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                BreathCircle(pace: pace ?? .steady, began: began.map(LivingTime.seconds))
                button
            }
            .frame(height: 290)
            words
        }
        .frame(maxWidth: .infinity)
        .task(id: running) { await run() }
    }

    @ViewBuilder
    private var words: some View {
        if running {
            if pace != nil { Text(part.word).font(FATypography.display(28, relativeTo: .title2)) }
            Text(Countdown.clock(remaining)).font(FATypography.display(pace == nil ? 26 : 19, relativeTo: .title2)).monospacedDigit()
        } else {
            Text(String(localized: "action.breath.follow", defaultValue: "Follow the steps with the circle"))
                .font(FATypography.sans(15, relativeTo: .subheadline))
                .multilineTextAlignment(.center)
        }
    }

    /// The time is computed from its start, so a locked phone loses nothing (`Countdown`, shared with the session player).
    private func run() async {
        guard running, let began else { return }
        let countdown = Countdown(from: began, seconds: seconds)
        while running, !Task.isCancelled {
            let now = Date()
            let left = countdown.remaining(at: now)
            if left != remaining { remaining = left }
            if let next = pace?.part(at: now.timeIntervalSince(began)), next != part { part = next }
            if countdown.isDone(at: now) { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        if running, !Task.isCancelled { stop() }
    }

    private func stop() {
        running = false
        began = nil
    }

    private var button: some View {
        let start = String(localized: "action.breath.start", defaultValue: "Start")
        let title: String = running ? String(localized: "action.breath.stop", defaultValue: "Stop") : minutes.map(ActionGoButton.start) ?? start
        return Button {
            if running { stop() } else {
                remaining = seconds
                part = .inhale
                began = Date()
                running = true
            }
        } label: {
            Text(title)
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
