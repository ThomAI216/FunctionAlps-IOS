import AVKit
import SwiftUI

/// Between what sounds and the conversation it stands in.
struct OrbiSounds {
    /// Raised to pause it from outside ("pause", said).
    var halts = 0
    /// It sounds, until it is closed.
    var began: @MainActor () -> Void = {}
}

private struct OrbiSoundsKey: EnvironmentKey {
    static var defaultValue: OrbiSounds { OrbiSounds() }
}

extension EnvironmentValues {
    var orbiSounds: OrbiSounds {
        get { self[OrbiSoundsKey.self] }
        set { self[OrbiSoundsKey.self] = newValue }
    }
}

/// A video or a sound in the conversation: its picture, play and pause, where one is, fifteen seconds back or on, and the whole screen when asked.
struct OrbiMediaView: View {
    let media: OrbiMedia
    let starts: Bool
    /// He listens: the sound goes down.
    let lowered: Bool
    /// Something was opened over it.
    let front: Bool
    let onEnd: () -> Void
    @State private var player: OrbiPlayer
    @State private var whole = false
    @Environment(\.orbiSounds) private var sounds

    init(media: OrbiMedia, starts: Bool, lowered: Bool, front: Bool, onEnd: @escaping () -> Void = {}) {
        self.media = media
        self.starts = starts
        self.lowered = lowered
        self.front = front
        self.onEnd = onEnd
        _player = State(initialValue: OrbiPlayer(media))
    }

    var body: some View {
        VStack(spacing: 14) {
            surface
            if media.youtubeID == nil { controls }
        }
        .onAppear {
            player.onEnd = onEnd
            if starts, !player.started { player.start() }
        }
        .onChange(of: player.started) { _, on in if on { sounds.began() } }
        .onChange(of: sounds.halts) { _, _ in player.pause() }
        .onChange(of: lowered) { _, on in player.lower(on) }
        .onChange(of: front) { _, front in if !front { player.pause() } }
        .onDisappear { if !whole { player.end() } }
        .fullScreenCover(isPresented: $whole) { OrbiWholeScreen(player: player, title: media.title) }
    }

    // MARK: The picture

    private var surface: some View {
        ZStack {
            if player.started, let id = media.youtubeID {
                OrbiTube(id: id, player: player).accessibilityLabel(media.title)
            } else if player.started, !media.isSound {
                if !whole { ShowVideoSurface(player: player.player).accessibilityHidden(true) }
            } else {
                poster
            }
        }
        .aspectRatio(media.isSound ? 1.25 : 16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(media.isSound ? 0 : 0.35))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var poster: some View {
        ZStack {
            if media.isSound {
                FineArt(media.rest ? .sleep : .breath).padding(8)
            } else {
                FineArt(media.rest ? .sleep : .contour).padding(24).opacity(0.8)
                ForEach(previews.reversed(), id: \.self) { CachedCoverImage(url: $0) }
            }
            if media.youtubeID != nil {
                Button { player.toggle() } label: {
                    face("play.fill", 74).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "orbi.play.start", defaultValue: "Play") + ", " + media.title)
            }
        }
    }

    private var previews: [URL] { media.youtubeID.map { TrainingLogic.previews(videoID: $0) } ?? [] }

    private func face(_ symbol: String, _ size: CGFloat) -> some View {
        Image(systemName: symbol).font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(HomeTheme.day.ink)
            .frame(width: size, height: size).background(Color.white, in: Circle()).contentShape(Circle())
    }

    // MARK: Its buttons

    private var controls: some View {
        VStack(spacing: 12) {
            if player.failed {
                Text(String(localized: "orbi.play.failed", defaultValue: "It doesn't play just now. Try again in a moment.")).font(FATypography.sans(15, relativeTo: .callout))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            OrbiTimeLine(player: player)
            HStack(spacing: 30) {
                small("gobackward.15", String(localized: "orbi.play.back", defaultValue: "15 seconds back")) { player.skip(-OrbiPlayer.jump) }
                Button { player.toggle() } label: { face(player.playing ? "pause.fill" : "play.fill", 72) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.playing ? String(localized: "show.pause", defaultValue: "Pause") : String(localized: "orbi.play.start", defaultValue: "Play"))
                small("goforward.15", String(localized: "orbi.play.on", defaultValue: "15 seconds on")) { player.skip(OrbiPlayer.jump) }
            }
            if !media.isSound, player.started {
                OrbiLink(title: String(localized: "orbi.play.whole", defaultValue: "Full screen")) { whole = true }
            }
        }
    }

    private func small(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 23)).foregroundStyle(Color.white).frame(width: 52, height: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!player.started)
        .opacity(player.started ? 1 : 0.5)
        .accessibilityLabel(label)
    }
}

/// Where one is, dragged to go elsewhere.
private struct OrbiTimeLine: View {
    let player: OrbiPlayer
    @State private var held: Double?

    private var now: Double { held.map { $0 * player.duration } ?? player.position }

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { geo in
                let wide: CGFloat = max(1, geo.size.width)
                let share: CGFloat = CGFloat(held ?? player.progress)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.3)).frame(height: 5)
                    Capsule().fill(Color.white).frame(width: wide * share, height: 5)
                    Circle().fill(Color.white).frame(width: 16, height: 16).offset(x: (wide - 16) * share)
                }
                .frame(height: 44)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 4).onChanged { held = place($0.location.x, wide) }.onEnded { value in
                    player.seek(place(value.location.x, wide) * player.duration)
                    held = nil
                })
            }
            .frame(height: 44)
            .disabled(!player.started)
            HStack {
                Text(Countdown.clock(Int(now)))
                Spacer()
                if player.duration > 0 { Text(Countdown.clock(Int(player.duration))) }
            }
            .font(FATypography.sans(14, relativeTo: .footnote)).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "orbi.play.where", defaultValue: "Position"))
        .accessibilityValue(Countdown.clock(Int(now)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: player.skip(OrbiPlayer.jump)
            case .decrement: player.skip(-OrbiPlayer.jump)
            @unknown default: break
            }
        }
    }

    private func place(_ x: CGFloat, _ wide: CGFloat) -> Double { min(1, max(0, Double(x / wide))) }
}

/// Only when they ask for it, and back. The phone may turn meanwhile.
private struct OrbiWholeScreen: View {
    let player: OrbiPlayer
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            VideoPlayer(player: player.player).ignoresSafeArea().accessibilityLabel(title)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.white)
                    .frame(width: 44, height: 44).background(Color.black.opacity(0.55), in: Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "orbi.inside.back", defaultValue: "Back to the conversation"))
            .padding(.leading, 16).padding(.top, 56)
        }
        .onAppear { PlayerOrientation.allowLandscape(true) }
        .onDisappear { PlayerOrientation.allowLandscape(false) }
    }
}
