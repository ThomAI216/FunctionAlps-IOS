import AVFoundation
import Observation
import SwiftUI
import UIKit
import WebKit

/// What plays inside the conversation: our own files in an AVPlayer, YouTube's in its own embedded player. He may be spoken to meanwhile: the sound goes down
/// while he listens and comes back after. A call pauses it, as anywhere.
@MainActor
@Observable
final class OrbiPlayer {
    let media: OrbiMedia
    /// They want it to play; the phone may still hold it (a call, the microphone opening).
    private(set) var playing = false
    private(set) var started = false
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    private(set) var failed = false
    @ObservationIgnored lazy var player = AVPlayer()
    @ObservationIgnored weak var tube: WKWebView?
    @ObservationIgnored var onEnd: () -> Void = {}
    @ObservationIgnored private var observer: Any?
    @ObservationIgnored private var watchers: [any NSObjectProtocol] = []
    @ObservationIgnored private var lowered = false
    /// It played when the call came.
    @ObservationIgnored private var held = false

    /// Heard under his ear, not gone.
    static let low: Float = 0.08
    static let jump: Double = 15

    init(_ media: OrbiMedia) {
        self.media = media
        duration = Double((media.minutes ?? 0) * 60)
    }

    var progress: Double { duration > 0 ? min(1, max(0, position / duration)) : 0 }

    func start() { if !playing { toggle() } }

    func toggle() {
        if media.youtubeID != nil {
            // Its first picture starts it; after that its own buttons do.
            started = true
            playing = true
            SharedSound.share(true)
            return
        }
        if playing { pause() } else { play() }
    }

    func pause() {
        playing = false
        player.pause()
        tube?.evaluateJavaScript(Self.script("v.pause()"), completionHandler: nil)
    }

    func skip(_ seconds: Double) { seek(position + seconds) }

    func seek(_ seconds: Double) {
        guard started, media.youtubeID == nil else { return }
        let to = min(max(0, seconds), max(0, duration - 1))
        position = to
        player.seek(to: CMTime(seconds: to, preferredTimescale: 600))
    }

    /// While he listens. A page of the web has no volume on a phone: it is muted and goes on.
    func lower(_ on: Bool) {
        guard started, lowered != on else { return }
        lowered = on
        player.volume = on ? Self.low : 1
        tube?.evaluateJavaScript(on ? Self.script("v.faWas = !v.paused; v.muted = true") : Self.script("v.muted = false; if (v.faWas && v.paused) v.play()"), completionHandler: nil)
        if !on, playing, media.youtubeID == nil, player.rate == 0 { player.play() }
    }

    func end() {
        pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
        for watcher in watchers { NotificationCenter.default.removeObserver(watcher) }
        watchers = []
        if started {
            SharedSound.share(false)
            // Their own music comes back, unless he is listening: then the microphone gives the sound back when it closes.
            if !lowered { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        }
        started = false
    }

    private static func script(_ what: String) -> String { "document.querySelectorAll('video').forEach(function (v) { " + what + " })" }

    private func play() {
        SharedSound.share(true)
        load()
        if duration > 0, position >= duration - 1 { seek(0) }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: media.isSound ? .spokenAudio : .moviePlayback)
        try? session.setActive(true)
        player.play()
        playing = true
        started = true
    }

    private func load() {
        guard player.currentItem == nil else { return }
        let item = AVPlayerItem(url: media.url)
        player.replaceCurrentItem(with: item)
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
            let seconds = time.seconds
            MainActor.assumeIsolated { self?.tick(seconds) }
        }
        let center = NotificationCenter.default
        watchers.append(center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finished() }
        })
        watchers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            let began = type == .began, again = options.contains(.shouldResume)
            MainActor.assumeIsolated { self?.interrupted(began: began, again: again) }
        })
    }

    private func tick(_ seconds: Double) {
        if seconds.isFinite { position = seconds }
        if let whole = player.currentItem?.duration.seconds, whole.isFinite, whole > 0 { duration = whole }
        if player.currentItem?.status == .failed { failed = true; playing = false }
        // Paused by the phone itself (locked, headphones out): the button says so. While he listens the sound may stop for an instant.
        if !lowered, playing, player.timeControlStatus == .paused { playing = false }
    }

    private func finished() {
        playing = false
        position = duration
        onEnd()
    }

    private func interrupted(began: Bool, again: Bool) {
        if began {
            held = playing
            player.pause()
            return
        }
        if again, started, held { play() }
        held = false
    }
}

/// YouTube's own embedded player, kept in hand so that it can be paused and muted (`YouTubePlayerView` is the Library's; the same page and the same rules).
struct OrbiTube: UIViewRepresentable {
    let id: String
    let player: OrbiPlayer

    func makeCoordinator() -> YouTubePlayerView.Coordinator { YouTubePlayerView.Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.isScrollEnabled = false
        web.navigationDelegate = context.coordinator
        web.load(YouTubePlayerView.request(videoID: id))
        player.tube = web
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}
}
