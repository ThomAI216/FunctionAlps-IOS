import AVFoundation
import SwiftUI

/// A page film, full screen: a tap on the right goes on, on the left goes back, a held finger pauses, a pull down closes.
struct StoryFilmView: View {
    let url: URL
    let onClose: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage: Stage?
    @State private var loading = true
    @State private var failed = false
    @State private var attempt = 0
    @State private var holding: Task<Void, Never>?
    @State private var longPressed = false
    @GestureState private var touching = false

    private struct Stage {
        let player: StoryPlayer
        let model: StoryFilmModel
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let stage { content(stage.model, stage.player) }
        }
        .overlay(alignment: .topTrailing) { close.padding(.trailing, 8).padding(.top, 14) }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear(perform: start)
        .onDisappear {
            holding?.cancel()
            stage?.model.setActive(false)
            stage?.player.detach()
        }
        .onChange(of: scenePhase) { _, phase in stage?.model.setActive(phase == .active) }
        .onChange(of: reduceMotion) { _, on in stage?.model.reduceMotion = on }
        .onChange(of: stage?.model.closed) { _, closed in if closed == true { onClose() } }
        .sensoryFeedback(.impact(weight: .light), trigger: stage?.model.turns ?? 0)
        .task(id: attempt) { await prepare() }
        .task {
            let pages = await StoryFilmService().pages(for: url)
            guard !Task.isCancelled else { return }
            if stage == nil { start() }
            stage?.model.use(pages)
        }
    }

    private func start() {
        // Sound even with the silent switch on: the member asked for this film by tapping it.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        let current: Stage
        if let stage {
            current = stage
        } else {
            let player = StoryPlayer(url: url)
            let model = StoryFilmModel(player: player)
            player.model = model
            current = Stage(player: player, model: model)
            stage = current
        }
        current.player.attach { failed = true }
        current.model.reduceMotion = reduceMotion
        current.model.setActive(scenePhase == .active)
    }

    private func prepare() async {
        if stage == nil { start() }
        guard let player = stage?.player else { return }
        let playable = await player.prepare()
        guard !Task.isCancelled else { return }
        loading = false
        failed = !playable
    }

    private func retry() {
        failed = false
        loading = true
        stage?.player.reload()
        stage?.model.watchAgain()
        attempt += 1
    }

    @ViewBuilder
    private func content(_ model: StoryFilmModel, _ player: StoryPlayer) -> some View {
        GeometryReader { geo in
            ShowVideoSurface(player: player.player, gravity: StoryFilm.fills(geo.size) ? .resizeAspectFill : .resizeAspect)
                .frame(width: geo.size.width, height: geo.size.height)
                .overlay { StoryEveningShade() }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        // Between the status bar and the home bar: there a tall phone fills with 4% off a side, and no line of text is cut.
        .accessibilityHidden(true)
        if failed {
            FAErrorState(title: String(localized: "story.failed", defaultValue: "This video did not load."),
                         message: AppError.offline.userMessage, retry: retry)
                .environment(\.livingPage, .library)
        } else {
            if loading { ProgressView().tint(.white) }
            touches(model)
            VStack {
                StoryBars(model: model)
                    .padding(.horizontal, 10).padding(.top, 6)
                    .opacity(model.held ? 0 : 1)
                    .animation(.easeInOut(duration: 0.2), value: model.held)
                Spacer()
                if model.ended {
                    Button { model.watchAgain() } label: {
                        Text(String(localized: "story.again", defaultValue: "Watch again"))
                            .font(FATypography.sans(17, .semibold, relativeTo: .headline))
                    }
                    .buttonStyle(LivingButtonStyle(white: true, wide: false))
                    .padding(.bottom, 32)
                }
            }
        }
    }

    /// The whole screen under the bars: one finger, and for VoiceOver one adjustable "Page 2 of 8".
    private func touches(_ model: StoryFilmModel) -> some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($touching) { _, state, _ in state = true }
                        .onChanged { value in
                            if abs(value.translation.width) > 12 || abs(value.translation.height) > 12 { holding?.cancel() }
                        }
                        .onEnded { value in
                            release(model)
                            switch StoryTouch.read(startX: value.startLocation.x, width: geo.size.width,
                                                   moved: value.translation, held: longPressed) {
                            case .next: model.next()
                            case .previous: model.previous()
                            case .close: onClose()
                            case .nothing: break
                            }
                        }
                )
                .onChange(of: touching) { _, down in
                    guard down else { return release(model) }   // also when the system takes the finger away
                    longPressed = false
                    holding?.cancel()
                    holding = Task {
                        try? await Task.sleep(for: .milliseconds(250))
                        guard !Task.isCancelled else { return }
                        longPressed = true
                        model.hold(true)
                    }
                }
        }
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel(String(localized: "story.page", defaultValue: "Page \(model.page + 1) of \(model.film.pages.count)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.step(1)
            case .decrement: model.step(-1)
            @unknown default: break
            }
        }
    }

    private func release(_ model: StoryFilmModel) {
        holding?.cancel()
        model.hold(false)
    }

    private var close: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color.black.opacity(0.4), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
    }
}

/// One thin bar a page. Its own view: it alone is redrawn as the film plays.
private struct StoryBars: View {
    let model: StoryFilmModel

    var body: some View {
        HStack(spacing: 4) {
            ForEach(model.film.pages.indices, id: \.self) { index in
                Capsule().fill(Color.white.opacity(0.35))
                    .overlay {
                        Rectangle().fill(Color.white).scaleEffect(x: model.fill(index), anchor: .leading)
                    }
                    .clipShape(Capsule())
                    .frame(height: 3)
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
