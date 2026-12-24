import Foundation
import Testing
import UIKit
@testable import FunctionAlps

/// What the widgets say, by the clock and by what the app last wrote.
@Suite("Orbi's widgets: the moment, the lines, the ticks")
struct OrbiWidgetTests {
    private var zurich: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Zurich")!; return c }
    private let today = "2026-12-23"

    private func at(_ clock: String, day: String = "2026-12-23") -> Date {
        let f = DateFormatter()
        f.calendar = zurich; f.timeZone = zurich.timeZone; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: "\(day) \(clock)")!
    }

    private func face(_ state: OrbiWidgetState?, _ clock: String, day: String = "2026-12-23") -> OrbiFace { OrbiFace.make(state, at: at(clock, day: day), calendar: zurich) }

    private var member: OrbiWidgetState {
        var s = OrbiWidgetState()
        s.day = today
        s.talkKey = "k1"
        s.pills = [.init(day: today, pills: [.init(id: "d3", name: "Vitamin D", at: .morning, taken: false), .init(id: "own:9.x", name: "Omega 3", at: .morning, taken: false),
                                             .init(id: "mg", name: "Magnesium", at: .bedtime, taken: false)]),
                   .init(day: "2026-12-24", pills: [.init(id: "d3", name: "Vitamin D", at: .morning, taken: false)])]
        s.actions = [.init(row: "habit.light", title: "Light", part: .morning, done: false), .init(row: "habit.walk", title: "Walk", part: .midday, done: false),
                     .init(row: "track.book", title: "Read", part: .evening, done: false)]
        return s
    }

    @Test("Nothing known (signed out, just installed): the question follows the clock, and no link opens the microphone")
    func byTheClock() {
        #expect(face(nil, "07:00").line == .sleep)
        #expect(face(nil, "13:00").line == .day)
        #expect(face(nil, "20:00").line == .evening)
        #expect(face(nil, "01:30").line == .more)
        #expect(face(nil, "07:00").rows.isEmpty)
        #expect(!AppRouter.isTalkLink(face(nil, "07:00").talk))
        #expect(AppRouter.isTalkLink(face(member, "06:00").talk))
    }

    @Test("What was told is not asked again; another day's answers do not count")
    func told() {
        var s = member
        s.pills = []
        s.sleepTold = true
        #expect(face(s, "07:00").line == .start)
        s.lastAnswer = 13
        #expect(face(s, "14:00").line == .more)
        #expect(face(s, "19:00").line == .evening)
        s.lastAnswer = 19
        #expect(face(s, "21:00").scene == .done)
        #expect(face(s, "07:00", day: "2026-12-24").line == .sleep)
        #expect(face(s, "21:00", day: "2026-12-24").line == .evening)
        #expect(face(s, "21:00", day: "2026-12-24").rows.isEmpty)
    }

    @Test("Supplements come half an hour before their time, stay two hours, and go once taken")
    func supplements() {
        #expect(face(member, "07:29").line == .sleep)
        let morning = face(member, "07:30")
        #expect(morning.line == .pills(.morning) && morning.left == 2)
        #expect(morning.rows.map(\.id) == ["pill.morning.d3", "pill.morning.own:9.x"])
        #expect(morning.link.absoluteString == "functionalps://orbi/supplements/morning")
        #expect(face(member, "10:00").line == .day)
        #expect(face(member, "08:00", day: "2026-12-24").rows.map(\.id) == ["pill.morning.d3"])   // the app was not opened that day
        var later = member
        later.times = ["morning": 9 * 60]
        #expect(face(later, "08:00").line == .sleep)

        var s = member
        s.tick("pill.morning.d3", done: true, day: today)
        #expect(face(s, "08:00").left == 1)
        s.tick("pills.morning", done: true, day: today)
        #expect(face(s, "08:00").line == .sleep)
        #expect(face(s, "08:00").pillsTaken == 2 && face(s, "08:00").pills == 3)
        #expect(s.ticks.map(\.row) == ["pill.morning.d3", "pill.morning.own:9.x"])
    }

    @Test("More supplements than lines: the first ones, then one line for all of them")
    func many() {
        var s = member
        s.pills = [.init(day: today, pills: (1...5).map { .init(id: "s\($0)", name: "S\($0)", at: .morning, taken: $0 == 1) })]
        #expect(face(s, "08:00").rows.map(\.id) == ["pill.morning.s2", "pill.morning.s3", "pills.morning"])
    }

    @Test("The workout wins from an hour before it until it should be over")
    func workout() {
        var s = member
        s.workout = .init(sessionId: "a", entryId: "b", start: 18 * 60 + 30, minutes: 40)
        #expect(face(s, "17:29").line == .day)
        #expect(face(s, "17:30").line == .body)
        #expect(face(s, "17:30").second == .workout(URL(string: "functionalps://training/a?entry=b")!))
        #expect(face(s, "19:39").line == .body)
        #expect(face(s, "19:40").line == .evening)
        #expect(face(s, "18:00", day: "2026-12-24").line == .evening)
    }

    @Test("The day's lines: this part's supplements, what is open from now on, then what is done")
    func dayLines() {
        #expect(face(member, "06:00").rows.map(\.id) == ["pills.morning", "habit.light", "habit.walk"])
        #expect(face(member, "13:00").rows.map(\.id) == ["habit.walk", "track.book"])   // the morning's open line is not carried along
        var s = member
        s.tick("habit.walk", done: true, day: today)
        #expect(face(s, "13:00").rows.map(\.id) == ["track.book", "habit.walk"])
        #expect(face(s, "13:00").rows.map(\.done) == [false, true])
        var evening = s
        evening.tick("habit.light", done: true, day: today)
        #expect(face(evening, "13:00").rows.map(\.id) == ["track.book", "habit.walk", "habit.light"])   // the latest one done comes first
        s.tick("habit.walk", done: false, day: today)
        #expect(s.ticks.count == 1 && face(s, "13:00").rows.first?.done == false)
    }

    @Test("A supplement's line gives back its moment and its id, dots and colons included")
    func rowNames() {
        let pill = OrbiWidgetState.pill("pill.bedtime.own:9.x")
        #expect(pill?.moment == .bedtime && pill?.id == "own:9.x")
        #expect(OrbiWidgetState.pill("habit.light") == nil)
        #expect(OrbiWidgetState.pill("pills.morning") == nil)
    }

    @Test("The two days ahead: every change of face, in order, never the same one twice in a row")
    func timeline() {
        let faces = OrbiFace.timeline(member, from: at("06:15"), calendar: zurich)
        #expect(faces.first?.date == at("06:15"))
        // The words change at their moments, whatever the sky does in between.
        let words = faces.enumerated().filter { $0.offset == 0 || faces[$0.offset - 1].face.line != $0.element.face.line }.map(\.element)
        #expect(words.prefix(5).map(\.face.line) == [.sleep, .pills(.morning), .day, .evening, .pills(.bedtime)])
        #expect(words.prefix(5).map(\.date) == [at("06:15"), at("07:30"), at("10:00"), at("18:00"), at("21:30")])
        // And the sky at its own.
        #expect(faces.contains { $0.date == at("11:30") && $0.face.ground == .noon })
        #expect(faces.contains { $0.date == at("22:30") && $0.face.ground == .night })
        #expect(zip(faces, faces.dropFirst()).allSatisfy { $0.face != $1.face && $0.date < $1.date })
        #expect(faces.contains { $0.date == at("07:30", day: "2026-12-24") && $0.face.line == .pills(.morning) })
    }

    @Test("The sky follows Home's hours: light from half past five, dark from 17:24, night until dawn")
    func skies() {
        #expect(face(member, "05:29").ground == .night && face(member, "05:30").ground == .dawn)
        #expect(!face(member, "17:23").ground.dark && face(member, "17:24").ground.dark)
        #expect(face(nil, "02:00").ground == .night)
        #expect(zip(OrbiGround.allCases, OrbiGround.allCases.dropFirst()).allSatisfy { $0.start < $1.start })
        #expect(stride(from: 0, to: 1440, by: 6).allSatisfy { OrbiGround.at($0).dark == LivingHour.isDark(Double($0) / 60) })
        #expect(OrbiGround.allCases.allSatisfy { UIImage(named: $0.picture) != nil } && UIImage(named: "orbi-connected") != nil)
    }

    @Test("A sentence breaks into the fewest, most even lines, and shrinks before it breaks a word")
    func lines() {
        let wide: (String) -> CGFloat = { CGFloat($0.count) }
        #expect(OrbiLines.fit("aaa bbb ccc ddd", width: 80, size: 10, maxLines: 4, measure: wide).lines == ["aaa bbb", "ccc ddd"])
        #expect(OrbiLines.fit("aaaaaaaaaa", width: 50, size: 10, maxLines: 4, measure: wide).size < 5.1 || OrbiLines.fit("aaaaaaaaaa", width: 90, size: 10, maxLines: 4, measure: wide).size <= 9)
        #expect(OrbiLines.words("2 compléments à prendre") == ["2\u{00A0}compléments", "à", "prendre"])
        #expect(OrbiLines.words("Comment allez-vous ?") == ["Comment", "allez-vous\u{00A0}?"])
    }

    @Test("What is kept survives the shelf")
    func codable() throws {
        var s = member
        s.workout = .init(sessionId: "a", entryId: "b", start: 60, minutes: nil)
        s.tick("habit.light", done: true, day: today)
        #expect(try JSONDecoder().decode(OrbiWidgetState.self, from: JSONEncoder().encode(s)) == s)
    }
}

/// The links a widget opens.
@Suite("Orbi's links")
@MainActor
struct OrbiLinkTests {
    private func router(key: String = "k1") -> AppRouter {
        let router = AppRouter()
        router.talkKey = { key }
        return router
    }

    @Test("Only the app's own key opens the microphone")
    func key() {
        for (link, listens) in [("functionalps://orbi/talk?k=k1", true), ("functionalps://orbi/talk?k=other", false), ("functionalps://orbi/talk", false), ("functionalps://orbi", false)] {
            let router = router()
            router.open(URL(string: link)!)
            #expect(router.homePath == [.feel])
            #expect(router.takeOrbi())
            #expect(router.takeCheckinListening() == listens, "\(link)")
        }
        let unknown = router(key: "")
        unknown.open(URL(string: "functionalps://orbi/talk?k=")!)
        #expect(!unknown.takeCheckinListening())
    }

    @Test("Called while his page is open, Orbi is told; the pages above it step aside")
    func again() {
        let router = router()
        router.homePath = [.feel, .messages]
        router.open(URL(string: "functionalps://orbi/talk?k=k1")!)
        #expect(router.homePath == [.feel] && router.orbiCalls == 1 && router.pendingCheckinListening)
    }

    @Test("The supplements of the moment")
    func supplements() {
        let router = router()
        router.open(URL(string: "functionalps://orbi/supplements/evening")!)
        #expect(router.homePath == [.orbiSupplements(.evening)] && router.hidesTabBar)
        router.open(URL(string: "functionalps://orbi/supplements")!)
        #expect(router.homePath == [.orbiSupplements(nil)])
    }

    @Test("A link that waited too long opens Orbi without the microphone")
    func late() {
        AppDelegate.pendingRoute = URL(string: "functionalps://orbi/talk?k=k1")
        #expect(AppDelegate.takePendingRoute(now: Date().addingTimeInterval(300))?.absoluteString == "functionalps://orbi")
        AppDelegate.pendingRoute = URL(string: "functionalps://orbi/talk?k=k1")
        #expect(AppDelegate.takePendingRoute()?.absoluteString == "functionalps://orbi/talk?k=k1")
        #expect(AppDelegate.takePendingRoute() == nil)
    }
}
