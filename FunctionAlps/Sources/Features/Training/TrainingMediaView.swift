import AVKit
import SwiftUI

/// A workout's or an exercise's video, 16:9: its preview image (or a quiet placeholder) with a play button; a tap loads the
/// player — YouTube's own embedded player for a YouTube link, AVKit for our own file. A YouTube video without an image of
/// our own shows YouTube's still, fetched from its image host (no player, no cookie) and kept on the phone (owner,
/// 2026-12-22). The video itself loads only when the member asks.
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
            // Sharpest last, so it covers the others when it exists.
            ForEach(previews.reversed(), id: \.self) { CachedCoverImage(url: $0) }
            switch media {
            case .none:
                if previews.isEmpty {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 44)).foregroundStyle(Color.white.opacity(0.55)).accessibilityHidden(true)
                }
            case .youtube, .video:
                Button(action: play) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 21, weight: .bold)).foregroundStyle(FAColor.forest)
                        .frame(width: 56, height: 56).background(Color.white.opacity(0.95), in: Circle())
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                        .padding(14)
                        // The whole preview starts it, not only the button.
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "training.video.play", defaultValue: "Play the tutorial"))
            }
        }
    }

    private var previews: [URL] {
        if let thumbnail { return [thumbnail] }
        if case .youtube(let id) = media { return TrainingLogic.previews(videoID: id) }
        return []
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
