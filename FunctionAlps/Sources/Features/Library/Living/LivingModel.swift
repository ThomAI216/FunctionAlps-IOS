import CoreGraphics
import Foundation
import Observation

/// One living scene on screen: the load, the story, exploring, and the topic panel with its trail.
@MainActor
@Observable
final class LivingModel {
    enum Phase: Equatable { case loading, ready, failed(AppError) }

    private(set) var phase = Phase.loading
    /// The drawing asked for; "where next" changes it.
    private(set) var sceneID: String
    private(set) var attempt = 0
    private(set) var scene: LivingScene?
    private(set) var picture: LivingPicture?
    private(set) var topics = LivingTopics.empty
    private(set) var bank: [LivingBankEntry] = []

    // What the words and controls follow (the playback itself changes every frame and is not observed).
    private(set) var index = 0
    private(set) var playing = false
    private(set) var exploring = false
    /// Bumped by every change from outside the clock, so a resting picture is drawn again.
    private(set) var revision = 0

    /// The topics gone through, the one shown last; empty when the panel is closed.
    private(set) var trail: [String] = []
    /// 0 in short, 1 how it works, 2 go deeper.
    var level = 0

    @ObservationIgnored private(set) var playback: LivingPlayback?
    @ObservationIgnored private var lastFrame: Date?
    /// Reduce Motion, as the screen reads it.
    @ObservationIgnored var still = false { didSet { playback?.still = still; if still != oldValue { sync() } } }
    /// Whether the story starts by itself (not under Reduce Motion or VoiceOver).
    @ObservationIgnored var autoplays = true

    private let service: LivingService

    init(service: LivingService, sceneID: String) {
        self.service = service
        self.sceneID = sceneID
    }

    var step: LivingScene.Step? { scene.map { $0.steps[min(index, $0.steps.count - 1)] } }
    var isLast: Bool { scene.map { index == $0.steps.count - 1 } ?? false }
    var isWhole: Bool { !exploring && step?.look == nil }
    var topicID: String? { trail.last }
    var topic: LivingTopic? { topicID.flatMap { topics.topics[$0] } }
    /// The loading task's identity.
    var loadKey: String { "\(sceneID)#\(attempt)" }

    /// The drawings the last step leads to.
    var onward: [LivingBankEntry] {
        guard isLast, let scene else { return [] }
        return Array(scene.to.compactMap { id in bank.first { $0.id == id } }.prefix(3))
    }

    /// Other drawings that show this topic.
    func alsoIn(_ topic: String) -> [LivingBankEntry] {
        Array(bank.filter { $0.id != sceneID && $0.topics?.contains(topic) == true }.prefix(6))
    }

    // MARK: Load

    func load() async {
        let id = sceneID
        guard scene?.id != id || picture == nil else { return }
        phase = .loading
        scene = nil
        picture = nil
        playback = nil
        trail = []
        async let bankRows = service.bank()
        async let topicsFile = service.topics()
        do {
            let loaded = try await service.scene(id)
            let pictures = try await service.pictures(of: loaded)
            let language = AppLanguage.running
            let composed = await Task.detached(priority: .userInitiated) {
                LivingComposer.compose(loaded, files: pictures.files, atlas: pictures.atlas, language: language)
            }.value
            let rows = (try? await bankRows) ?? []
            let file = (try? await topicsFile) ?? .empty
            guard !Task.isCancelled, id == sceneID else { return }
            guard let composed else { throw AppError.decoding(detail: "living picture \(id)") }
            bank = rows
            topics = file
            scene = loaded
            picture = composed
            var play = LivingPlayback(scene: loaded)
            play.still = still
            play.go(0, play: autoplays && !still)
            playback = play
            lastFrame = nil
            sync()
            phase = .ready
        } catch {
            guard !Task.isCancelled, id == sceneID else { return }
            Log.data.error("living.load: \(String(describing: error), privacy: .public)")
            phase = .failed(error as? AppError ?? .network(detail: error.localizedDescription))
        }
    }

    func retry() { attempt += 1 }

    func open(_ id: String) {
        guard id != sceneID else { return }
        trail = []
        sceneID = id
        phase = .loading
    }

    // MARK: Clock

    /// The state to draw at this moment. Called while drawing: it changes nothing that is observed.
    func frame(_ date: Date, size: CGSize) -> LivingPlayback? {
        guard var play = playback else { return nil }
        let dt = lastFrame.map { min(0.06, max(0, date.timeIntervalSince($0))) } ?? 0
        lastFrame = date
        let ended = play.tick(dt: dt, view: size)
        playback = play
        if ended { Task { @MainActor [weak self] in self?.advance() } }
        return play
    }

    /// A playing step ran out.
    func advance() {
        change { play in
            guard play.story, play.playing else { return }
            if play.isLast { play.stop() } else { play.go(play.index + 1, play: true) }
        }
    }

    // MARK: Story

    func togglePlay() {
        change { play in
            if play.story, play.isLast, !play.playing, play.progress >= 1 { play.go(0, play: true) } else { play.toggle() }
        }
    }

    func next() { jump(index + 1) }
    func back() { jump(index - 1) }
    func jump(_ i: Int) { change { $0.go(i, play: $0.playing) } }
    func pause() { change { $0.stop() } }

    /// "Explore" and "Play the story".
    func toggleExplore() {
        if exploring {
            trail = []
            let play = autoplays && !still
            change { $0.go($0.isLast ? 0 : $0.index, play: play) }
        } else {
            change { $0.whole() }
        }
    }

    // MARK: Exploring

    func pan(_ delta: CGSize) { change { $0.pan(delta) } }
    func zoom(_ factor: Double, at point: CGPoint? = nil) { change { $0.zoom(factor, at: point) } }

    func tap(at point: CGPoint) {
        guard let play = playback else { return }
        if let spot = play.spot(at: point) {
            openTopic(spot.topic, spot: spot)
        } else if !trail.isEmpty {
            closeTopic()
        } else if play.story {
            togglePlay()
        }
    }

    // MARK: Topics

    func openTopic(_ id: String, spot: LivingScene.Spot? = nil) {
        guard topics.topics[id] != nil else { return }
        if trail.last != id { trail.append(id) }
        level = 0
        fly(to: id, spot: spot)
    }

    func previousTopic() {
        guard trail.count > 1 else { return }
        trail.removeLast()
        if let id = trail.last { fly(to: id, spot: nil) }
    }

    func closeTopic() {
        trail = []
        change { $0.leave() }
    }

    private func fly(to id: String, spot: LivingScene.Spot?) {
        change { play in
            if let spot {
                play.show(spot.at, look: spot.look)
            } else if let place = play.place(of: id) {
                play.show(place.box, look: place.look)
            } else {
                play.free()
            }
        }
    }

    // MARK: -

    private func change(_ edit: (inout LivingPlayback) -> Void) {
        guard var play = playback else { return }
        edit(&play)
        playback = play
        sync()
    }

    /// Copies what the screen follows, only where it moved.
    private func sync() {
        guard let play = playback else { return }
        if index != play.index { index = play.index }
        if playing != play.playing { playing = play.playing }
        if exploring == play.story { exploring = !play.story }
        revision &+= 1
    }
}
