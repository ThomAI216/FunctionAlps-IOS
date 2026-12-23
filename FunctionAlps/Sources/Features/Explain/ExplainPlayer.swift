import SwiftUI
import UIKit

/// A film in its own tall sheet: a thin line per beat, the drawing, one sentence. A tap on the middle stops it, the sides and a swipe
/// turn the page. With Reduce Motion or VoiceOver nothing runs by itself: the beats are still pictures to page through.
struct ExplainPlayer: View {
    let film: ExplainFilm
    /// Screenshots only: this beat, standing still.
    var held: Int? = nil
    /// The last beat has been reached.
    let onWatched: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var clock = ExplainClock()
    @State private var page = 0
    @State private var width: CGFloat = 0
    @State private var aboutScore = false

    private var paged: Bool { reduceMotion || voiceOver }
    private var timeline: ExplainTimeline { film.timeline }
    private var lines: [String] { film.lines }

    /// What stands on the screen at one moment.
    private struct Moment: Equatable {
        let beat: Int
        let time: Double
        let fade: Double
        let elapsed: Double
        let over: Bool
    }

    private func moment(at date: Date) -> Moment {
        if paged {
            let beat: Int = min(page, lines.count - 1)
            return Moment(beat: beat, time: timeline.still(of: beat), fade: 1, elapsed: timeline.start(of: beat + 1), over: beat == lines.count - 1)
        }
        let elapsed: Double = min(timeline.total, clock.elapsed(at: date))
        let place = timeline.place(at: elapsed)
        return Moment(beat: place.beat, time: place.time, fade: timeline.fade(beat: place.beat, time: place.time), elapsed: elapsed, over: timeline.isOver(elapsed))
    }

    var body: some View {
        TimelineView(.animation(paused: paged || !clock.running)) { context in
            let now = moment(at: context.date)
            VStack(spacing: 0) {
                top(now)
                middle(now)
                bottom(now)
            }
            .onChange(of: now.beat, initial: true) { _, beat in
                if beat == lines.count - 1 { onWatched() }
            }
            .onChange(of: now.over) { _, over in
                if over, !paged { clock.pause(at: .now) }
            }
        }
        .foregroundStyle(.white)
        .background { FuelGround(film.look).ignoresSafeArea() }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(36)
        .onAppear(perform: begin)
        .onDisappear { clock.pause(at: .now) }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { clock.pause(at: .now) }
        }
        .onChange(of: aboutScore) { _, open in
            if open { clock.pause(at: .now) }
        }
        .sheet(isPresented: $aboutScore) { ExplainScoreNote(carbs: film == .carbScore) }
    }

    private func begin() {
        if let held {
            let beat: Int = min(max(0, held), lines.count - 1)
            page = beat
            clock.jump(to: timeline.start(of: beat) + timeline.beats[beat] * 0.72, at: .now)
        } else {
            clock.run(at: .now)
        }
    }

    // MARK: Parts

    private func top(_ now: Moment) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(lines.indices, id: \.self) { beat in
                    ExplainProgress(share: timeline.progress(of: beat, at: now.elapsed))
                }
            }
            .accessibilityHidden(true)
            HStack(alignment: .center, spacing: 12) {
                Text(film.title).font(FATypography.display(22, relativeTo: .title3))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                ExplainButton(symbol: "xmark", label: String(localized: "action.close", defaultValue: "Close")) { dismiss() }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    @ViewBuilder
    private func middle(_ now: Moment) -> some View {
        if typeSize.isAccessibilitySize {
            // Very large words need the room: the picture keeps its height and the page scrolls.
            ScrollView {
                VStack(spacing: 20) {
                    stage(now).frame(height: 260)
                    sentence(lines[now.beat])
                }
                .padding(.vertical, 20)
                .modifier(ExplainTurns(width: $width, act: act))
                .modifier(ExplainSpoken(film: film, beat: now.beat, lines: lines, turn: act))
            }
        } else {
            VStack(spacing: 12) {
                stage(now).frame(maxWidth: 520, maxHeight: .infinity)
                ZStack(alignment: .top) {
                    // Every sentence takes its room, so the picture never jumps between two beats.
                    ForEach(lines.indices, id: \.self) { sentence(lines[$0]).hidden() }
                    sentence(lines[now.beat]).id(now.beat).transition(.opacity)
                }
                .animation(.easeInOut(duration: 0.3), value: now.beat)
                .layoutPriority(1)
            }
            .modifier(ExplainTurns(width: $width, act: act))
            .modifier(ExplainSpoken(film: film, beat: now.beat, lines: lines, turn: act))
        }
    }

    private func stage(_ now: Moment) -> some View {
        ExplainStage(film: film, beat: now.beat, time: now.time, fade: now.fade)
            .frame(maxWidth: .infinity)
    }

    private func sentence(_ text: String) -> some View {
        Text(text).font(FATypography.display(27, relativeTo: .title)).lineSpacing(4)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.horizontal, 20)
    }

    private func bottom(_ now: Moment) -> some View {
        VStack(spacing: 14) {
            if film.score != nil {
                Button { aboutScore = true } label: {
                    Text(ScoreLegal.aboutTitle).font(FATypography.sans(15, .medium, relativeTo: .subheadline)).underline()
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            HStack {
                ExplainButton(symbol: "chevron.left", label: ExplainWords.back) { act(.back) }
                    .disabled(paged && now.beat == 0)
                Spacer()
                if !paged || now.over {
                    ExplainButton(symbol: symbol(now), label: name(now), size: 64) { act(.toggle) }
                }
                Spacer()
                ExplainButton(symbol: "chevron.right", label: ExplainWords.next) { act(.forward) }
                    .disabled(now.over)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func symbol(_ now: Moment) -> String {
        if now.over { return "arrow.counterclockwise" }
        return clock.running ? "pause.fill" : "play.fill"
    }

    private func name(_ now: Moment) -> String {
        if now.over { return ExplainWords.replay }
        return clock.running ? ExplainWords.pause : ExplainWords.play
    }

    // MARK: Turning and stopping

    private func act(_ touch: ExplainTouch) {
        let date = Date.now
        let now = moment(at: date)
        if paged {
            switch touch {
            case .back: page = max(0, now.beat - 1)
            case .forward: page = min(lines.count - 1, now.beat + 1)
            case .toggle: if now.over { page = 0 }
            }
            return
        }
        switch touch {
        case .toggle where now.over: clock.jump(to: 0, at: date)
        case .toggle:
            if clock.running { clock.pause(at: date) } else { clock.run(at: date) }
            return
        case .back: clock.jump(to: timeline.back(from: now.elapsed), at: date)
        case .forward:
            guard !now.over else { return }
            clock.jump(to: timeline.forward(from: now.elapsed), at: date)
        }
        clock.run(at: date)
    }
}

/// One thin line, filled as its beat goes by.
private struct ExplainProgress: View {
    let share: Double

    var body: some View {
        Capsule().fill(Color.white.opacity(0.3)).frame(height: 3)
            .overlay {
                Capsule().fill(Color.white).scaleEffect(x: max(0.0001, CGFloat(share)), y: 1, anchor: .leading)
            }
            .clipShape(Capsule())
    }
}

struct ExplainButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 48
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.34, weight: .semibold))
                .frame(width: size, height: size)
                .background(Color.white.opacity(0.18), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

/// The sides, the middle and a swipe.
private struct ExplainTurns: ViewModifier {
    @Binding var width: CGFloat
    let act: (ExplainTouch) -> Void

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onTapGesture(coordinateSpace: .local) { place in
                act(ExplainTouch.tap(x: Double(place.x), width: Double(width)))
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 24).onEnded { drag in
                    let move = drag.translation
                    if let turn = ExplainTouch.swipe(dx: Double(move.width), dy: Double(move.height)) { act(turn) }
                }
            )
    }
}

/// For VoiceOver the picture and its sentence are one thing that is turned like a page.
private struct ExplainSpoken: ViewModifier {
    let film: ExplainFilm
    let beat: Int
    let lines: [String]
    let turn: (ExplainTouch) -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lines[beat])
            .accessibilityValue(ExplainWords.step(beat, of: lines.count))
            .accessibilityAdjustableAction { way in
                switch way {
                case .increment: turn(.forward)
                case .decrement: turn(.back)
                @unknown default: break
                }
            }
            .onChange(of: beat) { _, now in
                UIAccessibility.post(notification: .announcement, argument: lines[now])
            }
    }
}

/// The mandatory words about a score, one tap away from its film.
private struct ExplainScoreNote: View {
    let carbs: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(ScoreLegal.aboutTitle)
                ScoreLegalNote(withCarbs: carbs)
            }
            .padding(24)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(HomeTheme.day.sheetTop)
    }
}
