import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import FunctionAlps

@Suite("Living scenes — the files, the words, the maths, a tap, the trail")
@MainActor
struct LivingSceneTests {
    private func scene(_ json: String) throws -> LivingScene {
        try JSONDecoder().decode(LivingScene.self, from: Data(json.utf8))
    }

    private let view = CGSize(width: 400, height: 400)

    private static func isStream(_ life: LivingLife) -> Bool { if case .stream = life { true } else { false } }
    private static func isLine(_ life: LivingLife) -> Bool { if case .line = life { true } else { false } }
    private static func isArrive(_ life: LivingLife) -> Bool { if case .arrive = life { true } else { false } }

    @Test("The three scenes decode whole")
    func decoding() throws {
        let fibre = try scene(LivingFixtures.fibre)
        #expect(fibre.id == "fibre")
        #expect(fibre.steps.count == 8 && fibre.spots.count == 6 && fibre.parts.count == 6 && fibre.words.count == 6)
        #expect(fibre.to == ["gut-lining"])
        #expect(fibre.title.value(.french) == "Les fibres nourrissent votre intestin")

        let coffee = try scene(LivingFixtures.coffee)
        #expect(coffee.steps.count == 9 && coffee.spots.count == 8 && coffee.parts.count == 9)
        #expect(coffee.steps.first?.look == nil && coffee.steps.first?.n == nil)
        #expect(coffee.bits?.at["A"]?.count == 6)

        let walk = try scene(LivingFixtures.walk)
        #expect(walk.image == "base.webp" && walk.parts.isEmpty)
        #expect(walk.steps.count == 11 && walk.spots.count == 21)
        #expect(walk.title.value(.french) == "A short walk after a meal")
        #expect(walk.life.contains(where: Self.isStream))
        #expect(walk.life.contains(where: Self.isLine))
    }

    @Test("A kind of life this build does not know is left out")
    func unknownLife() throws {
        let json = #"""
        {"id":"x","title":"X","size":[100,100],"steps":[{"id":"a","secs":1,"head":"h","text":"t","eye":[[50,50,100],[50,50,100]]}],
         "life":[{"t":"comet","at":[1,2]},{"t":"spin","bit":"M","at":[5,5],"speed":1},{"t":"path"}]}
        """#
        let x = try scene(json)
        #expect(x.life.count == 1)
        #expect(x.spots.isEmpty && x.to.isEmpty && x.bits == nil)
    }

    @Test("Words: plain or in two languages")
    func words() throws {
        let both = try JSONDecoder().decode([LivingText].self, from: Data(#"["plain",{"en":"one","fr":"un"},{"en":"only"}]"#.utf8))
        #expect(both[0].value(.french) == "plain")
        #expect(both[1].value(.french) == "un" && both[1].value(.english) == "one")
        #expect(both[2].value(.french) == "only")
    }

    @Test("The bank keeps what is live; a topic may carry French")
    func bankAndTopics() throws {
        let rows = try JSONDecoder().decode([LivingBankEntry].self, from: Data(#"""
        [{"id":"a","title":{"en":"A"},"thumb":"img/a-s.webp","live":1,"level":2},{"id":"b","title":"B"}]
        """#.utf8))
        #expect(rows.filter(\.isLive).map(\.id) == ["a"])
        let topics = try JSONDecoder().decode(LivingTopics.self, from: Data(#"""
        {"topics":{"fibre":{"title":"Fibre","short":"s","levels":[{"name":"In short","text":"t"}],"sure":"Sure","sure_why":"why",
          "sources":["k"],"links":[],"ask":["q?"],"fr":{"title":"Fibres","short":"c","levels":[]}}},
         "sources":{"k":{"title":"A study","year":2022,"pmid":"35147898","kind":"Meta-analysis","authors":"B et al."}}}
        """#.utf8))
        #expect(topics.topics["fibre"]?.words(.french).title == "Fibres")
        #expect(topics.topics["fibre"]?.words(.english).sureWhy == "why")
        #expect(topics.sources["k"]?.line == "Meta-analysis, B et al., 2022")
        #expect(topics.sources["k"]?.pubMedURL?.absoluteString == "https://pubmed.ncbi.nlm.nih.gov/35147898/")
    }

    @Test("The files stay inside the living folder")
    func addresses() {
        let files = LivingFiles(supabaseURL: URL(string: "https://x.invalid/")!)
        let folder = "https://x.invalid/storage/v1/object/public/content-public/library/living/"
        #expect(files.url("bank.json")?.absoluteString == folder + "bank.json")
        #expect(files.url("../kit/stomach.webp", scene: "fibre")?.absoluteString == folder + "kit/stomach.webp")
        #expect(files.url("bits.png", scene: "fibre")?.absoluteString == folder + "fibre/bits.png")
        #expect(files.url("../../covers/a.png") == nil)
        #expect(files.url("https://elsewhere.invalid/a.png") == nil)
    }

    @Test("The camera: the whole drawing, or the eye's width")
    func camera() {
        let size = CGSize(width: 1000, height: 500)
        let eye = LivingEye(x: 500, y: 250, w: 200)
        #expect(abs(LivingMotion.frame(eye, whole: true, view: view, scene: size).k - 400.0 / 1020) < 0.0001)
        #expect(LivingMotion.frame(eye, whole: false, view: view, scene: size).k == 2)
        let half = LivingMotion.follow(LivingCamera(x: 0, y: 0, k: 1), to: LivingCamera(x: 10, y: 0, k: 4), dt: log(2.0), rate: 1)
        #expect(abs(half.x - 5) < 0.0001 && abs(half.k - 2) < 0.0001)
    }

    @Test("A way through the points")
    func along() {
        let line = [0, 1, 2, 3].map { CGPoint(x: Double($0), y: 0) }
        #expect(abs(LivingMotion.along(line, 0.5).x - 1.5) < 0.0001)
        let two = [0, 1, 2, 3, 4, 5, 6].map { CGPoint(x: Double($0), y: 0) }
        #expect(abs(LivingMotion.along(two, 0.5).x - 3) < 0.0001)
        #expect(abs(LivingMotion.along(two, 1).x - 6) < 0.0001)
    }

    @Test("A stream's count moves to the step's, at the step's pace")
    func stream() throws {
        let walk = try scene(LivingFixtures.walk)
        let life = try #require(walk.life.first(where: Self.isStream))
        guard case .stream(let l) = life else { return }
        var state = LivingLifeState(level: 1, clock: 0, count: 17)
        LivingMotion.advance(&state, life, step: "meal", all: false, dt: 1)
        #expect(state.count == 3)
        LivingMotion.advance(&state, life, step: "blood", all: false, dt: 1)
        #expect(abs(state.count - (3 + 17 / 3.6)) < 0.0001)
        LivingMotion.settle(&state, life, step: "meal", all: false)
        // One of the three is insulin, hidden at the meal.
        #expect(LivingMotion.stream(l, state, step: "meal", story: true).filter { $0.alpha > 0 }.count == 2)
        #expect(LivingMotion.stream(l, state, step: "meal", story: false).filter { $0.alpha > 0 }.count == 3)
    }

    @Test("A bit comes to its place during its step")
    func arrival() throws {
        let coffee = try scene(LivingFixtures.coffee)
        let life = try #require(coffee.life.first(where: Self.isArrive))
        let state = LivingLifeState()
        let start = try #require(LivingMotion.sprites(life, state, step: "adenosine", story: true, t: 0).first)
        #expect(start.alpha == 0 && abs(start.at.x - 357) < 0.001 && abs(start.at.y - 528) < 0.001)
        let end = try #require(LivingMotion.sprites(life, state, step: "adenosine", story: true, t: 2).first)
        #expect(end.alpha == 1 && abs(end.at.x - 267) < 0.001 && abs(end.at.y - 648) < 0.001)
        #expect(LivingMotion.sprites(life, state, step: "caffeine", story: true, t: 2).isEmpty)
    }

    @Test("A tap takes the smallest place under it")
    func tap() throws {
        var play = LivingPlayback(scene: try scene(LivingFixtures.walk))
        play.still = true
        play.show(LivingBox(x: 1332, y: 380, rx: 36, ry: 48))
        _ = play.tick(dt: 0, view: view)
        #expect(play.spot(at: play.screen(CGPoint(x: 1332, y: 380)))?.label?.en == "Thigh muscle")
        #expect(play.spot(at: play.screen(CGPoint(x: 5, y: 5))) == nil)
    }

    @Test("A playing step says once that it has run out")
    func stepEnds() throws {
        var play = LivingPlayback(scene: try scene(LivingFixtures.fibre))
        play.go(0, play: true)
        let ranOut = play.tick(dt: 5, view: view), again = play.tick(dt: 1, view: view)
        #expect(ranOut && !again)
        play.pan(CGSize(width: 40, height: 0))
        #expect(!play.story && !play.playing)
        play.toggle()
        #expect(play.story && play.playing && play.index == 0)
    }

    @Test("A lit part wakes in its own steps only, also when the story looks at the whole")
    func litPart() throws {
        let json = #"{"t":"area","src":"data:image/webp;base64,AA==","on":["motor"],"at":[10,20],"w":100,"h":80}"#
        let life = try JSONDecoder().decode(LivingLife.self, from: Data(json.utf8))
        #expect(LivingMotion.liveliness(life, step: "motor", all: false) == 1)
        #expect(LivingMotion.liveliness(life, step: "open", all: true) == 0)
    }

    @Test("A picture written into the scene's file is read from it")
    func packed() async throws {
        let png = try #require(Self.tinyPNG)
        let inside = "data:image/png;base64," + png.base64EncodedString()
        let service = LivingService(files: LivingFiles(supabaseURL: URL(string: "https://x.invalid")!),
                                    fetch: { _ in throw URLError(.badURL) })
        let packed = try scene(LivingFixtures.walk.replacingOccurrences(of: "base.webp", with: inside)
            .replacingOccurrences(of: "bits.png", with: inside))
        let pictures = try await service.pictures(of: packed)
        #expect(pictures.files[inside] == png && pictures.atlas == png)
    }

    @Test("Topics keep a trail, and go back along it")
    func trail() async throws {
        let png = try #require(Self.tinyPNG)
        var service = LivingService(files: LivingFiles(supabaseURL: URL(string: "https://x.invalid")!))
        let topic = #"{"title":"T","short":"s","levels":[],"sources":[],"links":[]}"#
        let answers: [String: Data] = [
            "bank.json": Data(#"[{"id":"walk","title":{"en":"A","fr":"B"},"live":1,"pack":"s/walk-0a1b.json"},{"id":"gone","title":{"en":"A","fr":"B"},"live":1}]"#.utf8),
            "topics.json": Data(#"{"topics":{"insulin":\#(topic),"glucose":\#(topic)},"sources":{}}"#.utf8),
            "walk-0a1b.json": Data(LivingFixtures.walk.utf8),
            "base.webp": png,
            "bits.png": png,
        ]
        service.fetch = { request in
            let url = try #require(request.url)
            let body = answers[url.lastPathComponent]
            let response = try #require(HTTPURLResponse(url: url, statusCode: body == nil ? 404 : 200, httpVersion: nil, headerFields: nil))
            return (body ?? Data(), response as URLResponse)
        }
        let model = LivingModel(service: service, sceneID: "walk")
        await model.load()
        #expect(model.phase == .ready)
        let reader = service
        let rows = try await reader.bank()
        await #expect(throws: AppError.self) { try await reader.scene("gone", in: rows) }
        model.openTopic("insulin")
        model.openTopic("glucose")
        model.openTopic("nothing-known")
        #expect(model.trail == ["insulin", "glucose"])
        #expect(model.exploring && !model.playing)
        model.previousTopic()
        #expect(model.trail == ["insulin"])
        model.closeTopic()
        #expect(model.trail.isEmpty)
    }

    private static var tinyPNG: Data? {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { context in
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }
}
