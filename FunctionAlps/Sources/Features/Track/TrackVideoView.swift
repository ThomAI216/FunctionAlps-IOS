import AVKit
import SwiftUI

/// The day's ~1-minute video, played in the card (AVKit's `VideoPlayer`, no package). Nothing loads until the
/// member taps play — a video per day must not cost data on every Home open. The first tap reports `onPlay` (the
/// day's `video` activity). Shown only for a day that has a video (`TrackDayVideo`). A page film (`StoryFilm`) opens
/// full screen instead.
struct TrackVideoView: View {
    let url: URL
    let onPlay: () -> Void
    @State private var player: AVPlayer?
    @State private var storyShown = false
    @State private var storyCounted = false

    var body: some View {
        ZStack {
            if let player {
                VideoPlayer(player: player)
            } else {
                Button { if StoryFilm.isStory(url) { openStory() } else { start(url) } } label: { poster }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "track.video.play", defaultValue: "Play today's video"))
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onDisappear { player?.pause() }
        .fullScreenCover(isPresented: $storyShown) {
            StoryFilmView(url: url) { storyShown = false }
        }
    }

    private func openStory() {
        storyShown = true
        guard !storyCounted else { return }
        storyCounted = true
        onPlay()
    }

    private func start(_ url: URL) {
        // Sound even with the silent switch on: the member asked for this video by tapping play.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        let p = AVPlayer(url: url)
        player = p
        p.play()
        onPlay()
    }

    private var poster: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FAColor.forestDark)
            VStack(spacing: 8) {
                Image(systemName: "play.circle.fill").font(.system(size: 44)).foregroundStyle(.white)
                    .accessibilityHidden(true)
                Text(String(localized: "track.video.watch", defaultValue: "Today's video · about 1 minute"))
                    .font(FATypography.sans(12.5, .semibold, relativeTo: .caption)).foregroundStyle(.white.opacity(0.92))
            }
        }
    }
}
