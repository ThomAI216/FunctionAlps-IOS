import Foundation
import Testing
import UIKit
@testable import FunctionAlps

@Suite("Notifications — three of Orbi's own a day, and buttons that lead where they say")
struct NotificationRhythmTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return c
    }()

    /// Wednesday 2 September 2026.
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 2) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }

    private func note(_ kind: NotificationPlanner.Kind, _ date: Date, id: String? = nil) -> NotificationPlanner.Planned {
        .init(id: id ?? "\(kind.rawValue).x", kind: kind, fireAt: date, title: "t", body: "b", route: "functionalps://home", threadId: kind.rawValue)
    }

    @Test("Three a day of his own, the evening first; what the member chose is never counted nor dropped")
    func three() {
        let plan = [note(.lunchNotLogged, at(13, 30)), note(.dinnerNotLogged, at(20, 15)), note(.mealReaction, at(11), id: "meal.reaction.a"), note(.orbiCoach, at(18, 30)),
                    note(.eveningCheckin, at(20, 45)), note(.supplements, at(8), id: "s1"), note(.supplements, at(12), id: "s2"), note(.trackMorning, at(7, 30))]
        let calm = NotificationRhythm.calm(plan, calendar: calendar)
        #expect(Set(calm.filter { NotificationRhythm.own.contains($0.kind) }.map(\.kind)) == [.eveningCheckin, .orbiCoach, .mealReaction])
        #expect(calm.filter { !NotificationRhythm.own.contains($0.kind) }.count == 3)
    }

    @Test("One question about a meal a day, the first one; what was already said counts")
    func onceADay() {
        let two = [note(.mealReaction, at(11), id: "meal.reaction.a"), note(.mealReaction, at(15), id: "meal.reaction.b"), note(.mealReaction, at(11, day: 3), id: "meal.reaction.c")]
        #expect(NotificationRhythm.calm(two, calendar: calendar).map(\.id) == ["meal.reaction.a", "meal.reaction.c"])
        #expect(NotificationRhythm.calm(two, said: ["meal.reaction.z": at(9)], calendar: calendar).map(\.id) == ["meal.reaction.c"])
        let evening = [note(.dinnerNotLogged, at(20, 15)), note(.eveningCheckin, at(20, 45))]
        #expect(NotificationRhythm.calm(evening, said: ["a": at(9), "b": at(13)], calendar: calendar).map(\.kind) == [.eveningCheckin])
        #expect(NotificationRhythm.calm(evening, said: ["a": at(9, day: 1), "b": at(13, day: 1)], calendar: calendar).count == 2)
    }

    @Test("A walk is said only while the evening keeps its place")
    func walk() {
        #expect(NotificationRhythm.mayAdd(said: ["a": at(9), "evening": at(20, 45)], now: at(14), calendar: calendar))
        #expect(!NotificationRhythm.mayAdd(said: ["a": at(9), "b": at(13)], now: at(14), calendar: calendar))
        #expect(NotificationRhythm.passed(["a": at(9), "b": at(20), "c": at(9, day: 1)], now: at(14), calendar: calendar).keys.sorted() == ["a"])
    }

    @Test("The meal reminders rest after three days without the app; the evening goes on")
    func rest() {
        let plan = NotificationPlanner.plan(prefs: .default, state: .init(now: at(9)), calendar: calendar)
        #expect(plan.filter { $0.kind == .lunchNotLogged }.count == 3)
        #expect(plan.filter { $0.kind == .eveningCheckin }.count == 7)
        #expect(NotificationRhythm.calm(plan, calendar: calendar).filter { $0.kind == .eveningCheckin }.count == 7)
    }

    @Test("\"Apple Health\" can be turned off")
    func health() {
        var state = NotificationPlanner.State(now: at(9))
        state.appleHealthConnected = true
        state.appleHealthLastSync = at(8)
        #expect(NotificationPlanner.plan(prefs: .default, state: state, calendar: calendar).contains { $0.kind == .wearableStale })
        state.healthReminder = false
        #expect(!NotificationPlanner.plan(prefs: .default, state: state, calendar: calendar).contains { $0.kind == .wearableStale })
    }

    @Test("Every button leads where it says, or answers without opening the app")
    func buttons() {
        let own = URL(string: "functionalps://meal/m1?rate=1")
        func page(_ button: NoteButton, key: String = "k") -> String? { button.page(own: own, talkKey: key)?.absoluteString }
        #expect(page(.photo) == "functionalps://food?capture=1")
        #expect(page(.talk) == "functionalps://orbi/talk?k=k")
        #expect(page(.talk, key: "") == "functionalps://orbi")                     // without the key he opens and waits: the microphone stays off
        #expect(page(.checkin) == "functionalps://checkin/evening")
        #expect(page(.feel) == "functionalps://checkin/feel")
        #expect(page(.rate) == own?.absoluteString && page(.read) == own?.absoluteString)
        for button in NoteButton.allCases { #expect((button.page(own: own, talkKey: "k") == nil) == button.staysOutside) }
        for family in NoteFamily.allCases { #expect(family.buttons.count <= 2 && Set(family.buttons).count == family.buttons.count) }
        #expect(Set(NoteFamily.allCases.map(\.rawValue)).count == NoteFamily.allCases.count)
    }

    @MainActor
    @Test("A touch opens the exact page: the meal camera, the evening's supplements, the meal's question")
    func pages() {
        let router = AppRouter()
        router.open(URL(string: NotePage.mealPhoto)!)
        #expect(router.tab == .food && router.pendingCapture)
        router.open(URL(string: SupplementReminders.route(.evening))!)
        #expect(router.homePath == [.orbiSupplements(.evening)])
        router.open(URL(string: "functionalps://meal/m1?rate=1")!)
        #expect(router.foodPath == [.meal("m1")] && router.pendingRateMealId == "m1")
        let plan = NotificationPlanner.plan(prefs: .default, state: .init(now: at(9)), calendar: calendar)
        #expect(plan.first { $0.kind == .lunchNotLogged }?.route == NotePage.mealPhoto && plan.first { $0.kind == .dinnerNotLogged }?.route == NotePage.mealPhoto)
    }

    @Test("No emoji, no name and no symptom in what the locked screen shows")
    func words() {
        var state = NotificationPlanner.State(now: at(9))
        state.unratedRecentMeals = [(id: "m1", loggedAt: at(8, 40))]
        state.supplements = [Supplement(id: "i", name: "Iberogast", doseText: "20 drops", moments: ["evening"])]
        state.coachDay = "2026-09-02"
        for p in NotificationPlanner.plan(prefs: .default, state: state, calendar: calendar) {
            let text = p.title + " " + p.body
            #expect(!text.unicodeScalars.contains { $0.properties.isEmojiPresentation })
            for word in ["Iberogast", "drops", "bloating", "digestion", "—"] { #expect(!text.contains(word)) }
        }
        #expect(NotificationPlanner.reactionWords(of: at(12, 40), calendar: calendar).contains("12:40"))
    }

    @Test("The card opens for every family: the extension's list is the app's")
    func card() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let info = try #require(NSDictionary(contentsOf: plugIns.appending(path: "FunctionAlpsNoteCard.appex/Info.plist")))
        // Without Apple's framework in it the phone cannot talk to the card (build 123: white and empty).
        let card = plugIns.appending(path: "FunctionAlpsNoteCard.appex"), framework = Data("UserNotificationsUI.framework/UserNotificationsUI".utf8)
        let binaries = try FileManager.default.contentsOfDirectory(at: card, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("FunctionAlpsNoteCard") }
        #expect(binaries.contains { (try? Data(contentsOf: $0))?.range(of: framework) != nil })
        let attributes = (info["NSExtension"] as? [String: Any])?["NSExtensionAttributes"] as? [String: Any]
        #expect(Set(attributes?["UNNotificationExtensionCategory"] as? [String] ?? []) == Set(NoteFamily.allCases.map(\.rawValue)))
    }

    @MainActor
    @Test("The small picture is Orbi alone: nothing behind him")
    func picture() throws {
        let image = try #require(NotificationPicture.picture().flatMap(UIImage.init(data:))?.cgImage)
        #expect(NotificationPicture.attachment() != nil)
        #expect(![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo))
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        #expect(pixels[3] == 0 && pixels[pixels.count - 1] == 0)                     // the corners are empty
        #expect(stride(from: 3, to: pixels.count, by: 4).contains { pixels[$0] > 200 })  // and he is there
    }

    @Test("Orbi asks twice at most, two weeks apart")
    func offer() {
        #expect(NotificationOffer.may(before: [], now: at(9)))
        #expect(!NotificationOffer.may(before: [at(9)], now: at(9, day: 10)))
        #expect(NotificationOffer.may(before: [at(9)], now: at(9, day: 16)))
        #expect(!NotificationOffer.may(before: [at(9), at(9, day: 16)], now: at(9, day: 30)))
    }

    @Test("\"In an hour\" goes away with its workout")
    func later() {
        #expect(WorkoutReminders.laterToDrop(entries: [], pendingIds: ["later.workout.a", "workout-a", "fa.x"]) == ["later.workout.a"])
    }
}
