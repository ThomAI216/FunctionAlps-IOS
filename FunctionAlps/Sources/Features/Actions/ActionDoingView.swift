import SwiftUI
import UIKit

/// What is being done, from "Start" to its end.
struct ActionDoing: Identifiable {
    let id: String
    let title: String
    let look: ActionLook
    let minutes: Int
    /// The rhythm of the card's own words; nil = none to follow.
    let pace: BreathPace?
    let breath: Bool
}

extension BreathPace.Part {
    /// The word under the circle.
    var word: String {
        switch self {
        case .inhale: String(localized: "breath.in", defaultValue: "Breathe in")
        case .topUp, .gap: String(localized: "breath.more", defaultValue: "A little more")
        case .hold: String(localized: "breath.hold", defaultValue: "Hold")
        case .exhale: String(localized: "breath.out", defaultValue: "Breathe out")
        }
    }
}

/// An action while it is done, alone on its colour: the breathing circle, or the action's drawing, inside the time that goes by.
/// Leaving with the cross records nothing; at the end `onFinish` is told, once.
struct ActionDoingView: View {
    let doing: ActionDoing
    let onFinish: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var began = Date()
    @State private var remaining = 0
    @State private var part: BreathPace.Part = .inhale
    @State private var finished = false

    private var seconds: Int { doing.minutes * 60 }

    var body: some View {
        VStack(spacing: 0) {
            close
            Spacer(minLength: 0)
            middle
            Spacer(minLength: 24)
            words
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { CoverGround(theme: doing.look.theme, lamp: UnitPoint(x: 0.5, y: 0.42)).ignoresSafeArea() }
        .sensoryFeedback(.selection, trigger: part)
        .task { await run() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var close: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 20, weight: .regular))
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.breath.stop", defaultValue: "Stop"))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.top, 5)
    }

    // MARK: The middle

    private var progress: Double {
        let whole = Double(max(1, seconds))
        return finished ? 1 : (whole - Double(remaining)) / whole
    }

    private var middle: some View {
        ZStack {
            if doing.breath {
                BreathCircle(pace: doing.pace, began: LivingTime.seconds(began), progress: progress)
            } else {
                ActionTimeRing(progress: progress)
                ActionSignView(look: doing.look, size: 170)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 360)
        .padding(.horizontal, 15)
    }

    // MARK: The words

    private var word: String {
        if finished { return String(localized: "action.card.done", defaultValue: "Done") }
        guard doing.breath else { return doing.title }
        return doing.pace == nil ? String(localized: "breath.own", defaultValue: "At your own pace") : part.word
    }

    private var words: some View {
        VStack(spacing: 8) {
            Text(word).font(FATypography.display(doing.breath || finished ? 38 : 28, relativeTo: .largeTitle))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: word)
            Text(Countdown.clock(remaining)).font(FATypography.sans(17, relativeTo: .body)).monospacedDigit()
                .opacity(finished ? 0 : 1)
        }
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }

    // MARK: The time

    private func run() async {
        #if DEBUG
        if Showcase.screen == .actionDoing { began = Date().addingTimeInterval(-98) }
        #endif
        let countdown = Countdown(from: began, seconds: seconds)
        while !Task.isCancelled {
            let now = Date()
            let left = countdown.remaining(at: now)
            if left != remaining { remaining = left }
            if let pace = doing.pace {
                let next = pace.part(at: now.timeIntervalSince(began))
                if next != part {
                    part = next
                    AccessibilityNotification.Announcement(next.word).post()
                }
            }
            if countdown.isDone(at: now) { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard !Task.isCancelled else { return }
        finished = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AccessibilityNotification.Announcement(String(localized: "action.card.done", defaultValue: "Done")).post()
        try? await Task.sleep(for: .milliseconds(1400))
        guard !Task.isCancelled else { return }
        onFinish()
        dismiss()
    }
}

/// The ring of points that fills as the time goes by.
private struct ActionTimeRing: View {
    let progress: Double

    var body: some View {
        let progress = self.progress
        Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            ActionScene.time(CoverPen(context: context, tint: .white, size: size, t: 0, place: CoverPlace()), progress)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
