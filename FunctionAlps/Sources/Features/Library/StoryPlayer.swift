import AVFoundation

/// The AVPlayer behind a page film.
@MainActor
final class StoryPlayer: StoryPlayback {
    let player = AVPlayer()
    let url: URL
    weak var model: StoryFilmModel?
    private var timeObserver: Any?
    private var watchers: [any NSObjectProtocol] = []
    private var onFail: (@MainActor () -> Void)?

    init(url: URL) {
        self.url = url
    }

    /// Loads the film once and listens; `detach` stops listening when the screen goes.
    func attach(onFail: @escaping @MainActor () -> Void) {
        self.onFail = onFail
        if player.currentItem == nil { player.replaceCurrentItem(with: AVPlayerItem(url: url)) }
        guard timeObserver == nil else { return }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            let seconds = time.seconds
            MainActor.assumeIsolated { self?.model?.tick(seconds) }
        }
        let center = NotificationCenter.default
        watchers = [
            center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.model?.reachedEnd() }
            },
            center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: player.currentItem, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onFail?() }
            },
        ]
    }

    func detach() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        watchers.forEach { NotificationCenter.default.removeObserver($0) }
        watchers = []
        onFail = nil
    }

    /// A fresh item after a failure.
    func reload() {
        let onFail = self.onFail
        detach()
        player.replaceCurrentItem(with: nil)
        if let onFail { attach(onFail: onFail) }
    }

    /// Whether the film can play, and tells the model how long it is.
    func prepare() async -> Bool {
        let asset = AVURLAsset(url: url)
        do {
            let (playable, duration) = try await asset.load(.isPlayable, .duration)
            model?.durationKnown(duration.seconds)
            return playable
        } catch {
            return false
        }
    }

    func play() { player.play() }

    func pause() { player.pause() }

    func seek(to seconds: Double, done: @escaping @MainActor @Sendable () -> Void) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { _ in
            Task { @MainActor in done() }
        }
    }
}
