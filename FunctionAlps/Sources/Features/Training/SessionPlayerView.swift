import SwiftUI
import UIKit

/// The full-screen guided session: a big countdown for the current set, the exercise's name, what comes next, and
/// pause / skip / done. It keeps the screen awake, ticks haptics (the model) and recomputes from timestamps when the app
/// comes forward again, so a locked phone loses nothing.
struct SessionPlayerView: View {
    let model: SessionPlayerModel
    let onClose: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmEnd = false

    private var locale: String { TodayFocus.locale() }

    var body: some View {
        ZStack {
            FAColor.forestDark.ignoresSafeArea()
            VStack(spacing: 20) {
                topBar
                Spacer(minLength: 0)
                center
                Spacer(minLength: 0)
                nextUp
                controls
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; model.stop() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { model.catchUp() } }
        .confirmationDialog(String(localized: "training.end.title", defaultValue: "End the session?"), isPresented: $confirmEnd, titleVisibility: .visible) {
            Button(String(localized: "training.end.confirm", defaultValue: "End and save"), role: .destructive) { model.end() }
            Button(String(localized: "training.end.keep", defaultValue: "Keep going"), role: .cancel) {}
        }
    }

    // MARK: Pieces

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack {
                Button {
                    if model.hasStarted { confirmEnd = true } else { onClose() }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.white)
                        .frame(width: 44, height: 44).background(Color.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel(String(localized: "training.close", defaultValue: "Close"))
                Spacer()
                Text(model.session.title).font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.7)).lineLimit(1)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            ProgressView(value: model.engine.progress).tint(FAColor.forestSoft)
                .accessibilityLabel(String(localized: "training.progress", defaultValue: "Session progress"))
        }
    }

    @ViewBuilder
    private var center: some View {
        if let step = model.step, let block = model.block {
            VStack(spacing: 14) {
                Text(label(for: step).uppercased())
                    .font(FATypography.sans(12, .bold, relativeTo: .caption)).tracking(1.4)
                    .foregroundStyle(step.kind == .work ? FAColor.forestSoft : FAColor.goldSoft)
                if step.isTimed {
                    Text(Countdown.clock(model.remaining ?? step.seconds ?? 0))
                        .font(.system(size: 88, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(Color.white).minimumScaleFactor(0.6).lineLimit(1)
                        .accessibilityLabel(String(localized: "training.remaining", defaultValue: "\(model.remaining ?? 0) seconds left"))
                } else {
                    Text(String(localized: "training.reps", defaultValue: "\(step.reps ?? 0) reps"))
                        .font(.system(size: 64, weight: .semibold, design: .rounded)).foregroundStyle(Color.white)
                }
                Text(step.kind == .work ? TrainingLogic.name(block, locale: locale) : String(localized: "training.rest.breathe", defaultValue: "Rest"))
                    .font(FATypography.display(26, relativeTo: .title)).foregroundStyle(Color.white).multilineTextAlignment(.center)
                if step.kind == .work {
                    Text(String(localized: "training.set.of", defaultValue: "Set \(step.setIndex + 1) of \(step.setCount)"))
                        .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        } else if !model.hasStarted {
            VStack(spacing: 12) {
                Text(model.session.title).font(FATypography.display(30, relativeTo: .largeTitle)).foregroundStyle(Color.white).multilineTextAlignment(.center)
                Text(String(localized: "action.minutes", defaultValue: "\(TrainingLogic.minutes(model.session)) min"))
                    .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.7))
            }
        }
    }

    @ViewBuilder
    private var nextUp: some View {
        if model.hasStarted, model.step != nil {
            // The next WORK step after this one: the set about to start while resting, what follows while working.
            let upcoming = model.nextWorkBlock
            if let upcoming {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "training.next", defaultValue: "Next up").uppercased())
                        .font(FATypography.sans(10, .bold, relativeTo: .caption2)).tracking(0.9).foregroundStyle(Color.white.opacity(0.55))
                    Text(TrainingLogic.name(upcoming, locale: locale)).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(Color.white)
                    Text(TrainingLogic.summary(upcoming)).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.7))
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: FACornerRadius.md, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        if !model.hasStarted {
            FAButton(title: String(localized: "training.begin", defaultValue: "Start")) { model.start() }
        } else if let step = model.step {
            VStack(spacing: 10) {
                if step.kind == .work && !step.isTimed {
                    FAButton(title: String(localized: "training.done", defaultValue: "Done")) { model.complete() }
                }
                HStack(spacing: 10) {
                    control(model.isPaused ? "play.fill" : "pause.fill",
                            model.isPaused ? String(localized: "training.resume", defaultValue: "Resume") : String(localized: "training.pause", defaultValue: "Pause")) { model.togglePause() }
                    control("forward.end.fill", String(localized: "training.skip", defaultValue: "Skip")) { model.skip() }
                }
            }
        }
    }

    private func control(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: FACornerRadius.md, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func label(for step: IntervalStep) -> String {
        step.kind == .work ? String(localized: "training.work", defaultValue: "Work") : String(localized: "training.rest", defaultValue: "Rest")
    }
}
