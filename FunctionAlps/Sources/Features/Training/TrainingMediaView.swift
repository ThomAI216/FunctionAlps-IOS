import AVKit
import SwiftUI

/// An exercise's tutorial video, 16:9: its poster (or a quiet placeholder) with a play button; a tap loads the player —
/// YouTube's own embedded player for a YouTube link, AVKit for our own file. Nothing loads until the member asks, so
/// opening a session costs no video data.
struct TrainingMediaView: View {
    let media: TrainingMedia
    let thumbnail: URL?
    let title: String
    /// Raise it to start the video from outside (the workout page's "Start workout"); 0 = never asked.
    var startRequest: Int = 0

    @State private var playing = false
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            if playing {
                switch media {
                case .youtube(let id):
                    YouTubePlayerView(videoID: id).accessibilityLabel(title)
                case .video:
                    if let player { VideoPlayer(player: player) } else { Color.black }
                case .none:
                    EmptyView()
                }
            } else {
                poster
            }
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .background(FAColor.forestDark)
        .clipShape(RoundedRectangle(cornerRadius: FACornerRadius.md, style: .continuous))
        .onChange(of: startRequest) { _, _ in
            guard media != TrainingMedia.none else { return }
            if playing { player?.play() } else { play() }
        }
        .onDisappear { player?.pause() }
    }

    private var poster: some View {
        ZStack {
            LinearGradient(colors: [FAColor.forest, FAColor.forestDark], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let thumbnail { CachedCoverImage(url: thumbnail) }
            switch media {
            case .none:
                if thumbnail == nil {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 44)).foregroundStyle(Color.white.opacity(0.55)).accessibilityHidden(true)
                }
            case .youtube, .video:
                Button(action: play) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 24, weight: .bold)).foregroundStyle(FAColor.forest)
                        .frame(width: 64, height: 64).background(Color.white.opacity(0.92), in: Circle())
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "training.video.play", defaultValue: "Play the tutorial"))
            }
        }
    }

    private func play() {
        if case .video(let url) = media, player == nil {
            // Sound even with the silent switch on: the member asked for this video by tapping it.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            let p = AVPlayer(url: url)
            player = p
            p.play()
        }
        playing = true
    }
}

/// The "‹ Back" line the Training pages open with (the portal's own back rows are private to their screens).
struct TrainingBackRow: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            Text("‹ " + title)
                .font(FATypography.sans(13, .bold, relativeTo: .footnote)).foregroundStyle(FAColor.ink)
                .faFrost(cornerRadius: 14, horizontal: 12, vertical: 8)
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
    }
}

/// A small caps label above a block of a Training page.
struct TrainingLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(FATypography.sans(10, .bold, relativeTo: .caption2)).tracking(0.9).foregroundStyle(FAColor.inkSecondary)
    }
}
