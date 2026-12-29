import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

@Suite("Page films — the page list, the maths, where a tap goes")
@MainActor
struct StoryFilmTests {
    private final class FakePlayer: StoryPlayback {
        var playing = false
        var seeks: [Double] = []
        var waiting: [@MainActor @Sendable () -> Void] = []
        func play() { playing = true }
        func pause() { playing = false }
        func seek(to seconds: Double, done: @escaping @MainActor @Sendable () -> Void) {
            seeks.append(seconds)
            waiting.append(done)
        }
        func land() {
            let all = waiting
            waiting = []
            all.forEach { $0() }
        }
    }

    private let film = StoryFilm(pages: [0, 10, 20], seconds: 30)

    private func model(reduceMotion: Bool = false) -> (StoryFilmModel, FakePlayer) {
        let player = FakePlayer()
        let model = StoryFilmModel(player: player)
        model.reduceMotion = reduceMotion
        model.use(film)
        model.setActive(true)
        return (model, player)
    }

    @Test("pages are sorted, unique, inside the film and start at 0")
    func sanitising() {
        #expect(StoryFilm(pages: [17.8, 9.4, 9.4, -2, 90, .nan], seconds: 75.8).pages == [0, 9.4, 17.8])
        #expect(StoryFilm(pages: [], seconds: 12).pages == [0])
        #expect(StoryFilm(pages: [0, 3], seconds: 0).pages == [0])
        #expect(StoryFilm(pages: [0, 3], seconds: .infinity).seconds == 0)
    }

    @Test("the sidecar decodes; a broken one is refused")
    func decoding() throws {
        let good = try JSONDecoder().decode(StoryFilm.self, from: Data(#"{"pages":[0,9.4],"seconds":75.8,"title":"Fibre"}"#.utf8))
        #expect(good == StoryFilm(pages: [0, 9.4], seconds: 75.8, title: "Fibre"))
        #expect(throws: (any Error).self) { try JSONDecoder().decode(StoryFilm.self, from: Data(#"{"pages":"no"}"#.utf8)) }
    }

    @Test("page, start, end and progress")
    func maths() {
        #expect(film.page(at: 0) == 0)
        #expect(film.page(at: 9.9) == 0)
        #expect(film.page(at: 10) == 1)
        #expect(film.page(at: 99) == 2)
        #expect(film.start(of: 1) == 10)
        #expect(film.end(of: 1) == 20)
        #expect(film.end(of: 2) == 30)
        #expect(film.progress(page: 1, at: 15) == 0.5)
        #expect(film.progress(page: 1, at: 5) == 0)
        #expect(film.progress(page: 1, at: 25) == 1)
        #expect(StoryFilm.single(seconds: 0).progress(page: 0, at: 4) == 0)
    }

    @Test("only our feed films are page films; the sidecar sits beside")
    func addresses() throws {
        let url = try #require(URL(string: "https://x.ch/v/fibre-feeds-your-gut-feed-20261229.mp4"))
        #expect(StoryFilm.isStory(url))
        #expect(StoryFilm.sidecar(for: url).absoluteString == "https://x.ch/v/fibre-feeds-your-gut-feed-20261229.json")
        for other in ["https://x.ch/v/fibre-feeds-your-gut.mp4", "https://x.ch/v/a-feed-.mp4", "https://x.ch/v/a-feed-1.mov",
                      "https://www.youtube.com/watch?v=nzCaZQqAs9I"] {
            #expect(!StoryFilm.isStory(try #require(URL(string: other))))
        }
    }

    @Test("the film fills a 9:16 screen and shows whole on a taller one")
    func framing() {
        #expect(StoryFilm.fills(CGSize(width: 375, height: 667)))
        #expect(!StoryFilm.fills(CGSize(width: 393, height: 852)))
        #expect(!StoryFilm.fills(CGSize(width: 800, height: 600)))
    }

    @Test("taps, swipes, a held finger and a pull down")
    func touches() {
        #expect(StoryTouch.read(startX: 50, width: 390, moved: .zero, held: false) == .previous)
        #expect(StoryTouch.read(startX: 300, width: 390, moved: .zero, held: false) == .next)
        #expect(StoryTouch.read(startX: 300, width: 390, moved: .zero, held: true) == .nothing)
        #expect(StoryTouch.read(startX: 50, width: 390, moved: CGSize(width: -80, height: 5), held: false) == .next)
        #expect(StoryTouch.read(startX: 300, width: 390, moved: CGSize(width: 80, height: 5), held: false) == .previous)
        #expect(StoryTouch.read(startX: 200, width: 390, moved: CGSize(width: 10, height: 130), held: false) == .close)
    }

    @Test("next turns the page, and closes on the last one")
    func goingOn() {
        let (model, player) = model()
        model.next()
        model.next()
        #expect(model.page == 2)
        #expect(player.seeks == [10, 20])
        #expect(!model.closed)
        model.next()
        #expect(model.closed)
        #expect(!player.playing)
    }

    @Test("while the page list is on its way, a tap does not close the film")
    func pending() {
        let model = StoryFilmModel(player: FakePlayer())
        model.next()
        #expect(!model.closed)
        model.use(nil)
        model.next()
        #expect(model.closed)
    }

    @Test("previous goes a page back; on the first page it restarts only once a moment in")
    func goingBack() {
        let (model, player) = model()
        model.tick(1)
        model.previous()
        #expect(player.seeks.isEmpty)
        model.tick(3)
        model.previous()
        #expect(player.seeks == [0])
        player.land()
        model.tick(22)
        model.previous()
        #expect(model.page == 1)
        #expect(player.seeks == [0, 10])
    }

    @Test("an earlier tap's seek landing late changes nothing")
    func staleSeek() {
        let (model, player) = model()
        model.next()
        model.next()
        let first = player.waiting.removeFirst()
        first()
        #expect(!player.playing)
        model.tick(10)
        #expect(model.page == 2)
        player.land()
        #expect(player.playing)
    }

    @Test("Reduce Motion holds at the end of a page until the tap")
    func reduceMotion() {
        let (model, player) = model(reduceMotion: true)
        model.tick(9.95)
        #expect(model.waiting)
        #expect(model.page == 0)
        #expect(model.fill(0) == 1)
        #expect(!player.playing)
        model.next()
        player.land()
        #expect(model.page == 1)
        #expect(player.playing)
    }

    @Test("held pauses; the end stays, and Watch again starts over")
    func holdAndEnd() {
        let (model, player) = model()
        model.hold(true)
        #expect(!player.playing)
        model.hold(false)
        #expect(player.playing)
        model.reachedEnd()
        #expect(model.ended)
        #expect(model.page == 2)
        #expect(model.fill(2) == 1)
        #expect(!player.playing)
        model.watchAgain()
        player.land()
        #expect(!model.ended)
        #expect(model.page == 0)
        #expect(player.playing)
    }
}

@Suite("Films in the evening")
struct StoryEveningTests {
    @Test("Bright by day, dim from the evening to the morning")
    func hours() {
        for hour in [5.5, 8, 12, 17.9, 18] { #expect(StoryEvening.amount(at: hour) == 0) }
        for hour in [21, 23.5, 0, 3, 5.4] { #expect(StoryEvening.amount(at: hour) == 1) }
    }

    @Test("It comes slowly, and never all at once")
    func slowly() {
        let steps = stride(from: 18.0, through: 21.0, by: 0.05).map(StoryEvening.amount(at:))
        for (now, next) in zip(steps, steps.dropFirst()) { #expect(next >= now && next - now < 0.03) }
        #expect(abs(StoryEvening.amount(at: 19.5) - 0.5) < 0.001)
        #expect(StoryEvening.amount(at: .nan) == 0)
    }
}
