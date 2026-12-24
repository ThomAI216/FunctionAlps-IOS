import AVKit
import SwiftUI

/// The one thing, inside the conversation: the breathing circle, a guided rest or a video in its frame, a workout, a read. The plainest form; "How was it?" follows.
struct OrbiPlayCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let play: OrbiPlay
    let thing: OrbiPlayable
    @State private var begun = false

    private var tone: OrbiTone {
        switch play.kind {
        case .workout: .move
        case .article: .answer
        case .recipe: .kitchen
        case .breath, .nsdr, .video: .quiet
        }
    }

    var body: some View {
        OrbiDeepCard(tone: tone) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(play.title).font(FATypography.display(25, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
                    if let minutes = play.minutes { Text(DialWords.duration(minutes)).font(FATypography.sans(15, relativeTo: .callout)) }
                }
                inside
                if model.rating == card.ref { rates }
                OrbiOfferError(model: model, key: card.ref)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { if play.start { begun = true } }
    }

    @ViewBuilder
    private var inside: some View {
        switch thing {
        case .breath(let minutes, _):
            BreathPacer(minutes: minutes)
            OrbiLink(title: String(localized: "action.done", defaultValue: "Done"), wide: true) { model.playDone(card.ref) }
        case .video(let url, let title):
            if begun {
                OrbiVideoFrame(video: LibraryVideo(url: url, title: title)).frame(maxWidth: .infinity).aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                OrbiLink(title: String(localized: "action.done", defaultValue: "Done"), wide: true) { begun = false; model.playDone(card.ref) }
            } else {
                begin(String(localized: "orbi.play.begin", defaultValue: "Begin")) { begun = true }
            }
        case .workout(let item, _):
            begin(String(localized: "orbi.play.begin", defaultValue: "Begin")) { model.begin(item.id, entryId: nil, key: card.ref) }
        case .article(let article):
            begin(String(localized: "orbi.play.read", defaultValue: "Read it")) { model.cover = .read(article.slug) }
        }
    }

    private func begin(_ title: String, _ action: @escaping () -> Void) -> some View {
        FuelButton(title: title, busy: model.busy.contains(card.ref), action: action)
    }

    private var rates: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(OrbiRating.question).font(FATypography.display(20, relativeTo: .title3))
            FuelFlow(spacing: 8) {
                ForEach(OrbiRating.allCases) { answer in OrbiPill(title: answer.label, on: false) { model.rate(card.ref, answer) } }
            }
        }
    }
}

/// A video in its frame on the card: YouTube's own player, or the app's for our own films.
struct OrbiVideoFrame: View {
    let video: LibraryVideo
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black
            if let id = video.youtubeID { YouTubePlayerView(videoID: id) } else if let player { VideoPlayer(player: player) }
        }
        .accessibilityLabel(video.title)
        .onAppear {
            guard video.youtubeID == nil, player == nil else { return }
            // Heard with the silent switch on: they asked for it by a tap.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            let own = AVPlayer(url: video.url)
            player = own
            own.play()
        }
        .onDisappear { player?.pause() }
    }
}
