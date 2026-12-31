import XCTest

/// Installs the widgets on the simulator's own Home Screen, as a person would, and photographs them at several moments. Run by hand
/// through the Screenshots workflow: it depends on Apple's Home Screen, so it is never part of the unit tests.
@MainActor
final class WidgetShots: XCTestCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let folder = ProcessInfo.processInfo.environment["SHOTS_DIR"] ?? "/tmp"

    func testOnTheHomeScreen() throws {
        continueAfterFailure = true
        openApp(minute: 7 * 60)
        XCUIDevice.shared.press(.home)
        sleep(2)
        for size in 0..<3 {
            if !add(size) { save("widget-problem-\(size)"); note("problem-\(size)") }
        }
        // The app writes the day again with another clock; the phone redraws the widgets.
        for (name, minute) in [("1-matin", 420), ("2-complements", 485), ("3-journee", 780), ("4-soir", 1200)] {
            openApp(minute: minute)
            XCUIDevice.shared.press(.home)
            sleep(6)
            save("home-\(name)")
            board.swipeLeft()
            sleep(2)
            save("home-\(name)-page2")
        }
    }

    /// A real banner, by day and by night, then held: Apple's own drawing of it, which no page of the app can imitate.
    func testABanner() throws {
        continueAfterFailure = true
        for (name, page, look) in [("jour", "banner", XCUIDevice.Appearance.light), ("nuit", "banner-pills", .dark)] {
            XCUIDevice.shared.appearance = look
            let app = XCUIApplication()
            app.launchArguments = ["-FAShowcase", "widgets", "-FAPage", page, "-AppleLanguages", "(fr)", "-AppleLocale", "fr_CH"]
            app.launch()
            // The question comes once, and the banner stays five seconds: both are looked for at the same time.
            let allow = board.buttons.matching(NSPredicate(format: "label IN {'Allow', 'Autoriser'}")).firstMatch
            let banner = board.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'NotificationShortLookView'")).firstMatch
            let end = Date().addingTimeInterval(110)
            while !banner.exists, Date() < end {
                if allow.exists { allow.tap() }
                usleep(300_000)
            }
            guard banner.exists else { save("note-problem-\(name)"); note("note-problem-\(name)"); continue }
            save("note-\(name)-0")
            usleep(900_000)
            save("note-\(name)-1")
            // The next one is held as soon as it stands.
            while banner.exists, Date() < end { usleep(300_000) }
            guard banner.waitForExistence(timeout: 40) else { note("note-problem-\(name)-held"); continue }
            banner.press(forDuration: 1.6)
            sleep(4)
            save("note-\(name)-2-tenue")
            sleep(6)
            save("note-\(name)-3-tenue")
            note("note-\(name)-3-tenue")
            app.terminate()
            XCUIDevice.shared.press(.home)
            sleep(2)
        }
        XCUIDevice.shared.appearance = .light
    }

    private func openApp(minute: Int) {
        let app = XCUIApplication()
        app.launchArguments = ["-FAShowcase", "today", "-FAWidgetMinute", "\(minute)"] + ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_CH"]
        app.launch()
        sleep(14)
    }

    /// The gallery: hold the Home Screen, Edit, Add Widget, search, choose the size, add.
    private func add(_ size: Int) -> Bool {
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 2.2)
        sleep(1)
        let edit = board.buttons.matching(NSPredicate(format: "label IN {'Edit', 'Modifier'}")).firstMatch
        if edit.waitForExistence(timeout: 4) { edit.tap() }
        let addButton = board.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add Widget' OR label CONTAINS[c] 'Ajouter un widget'")).firstMatch
        guard addButton.waitForExistence(timeout: 6) else { return false }
        addButton.tap()
        let search = board.searchFields.firstMatch
        guard search.waitForExistence(timeout: 10) else { return false }
        // The gallery's search does not always take the keyboard on a simulator: then its list is scrolled down to the app.
        search.tap()
        sleep(2)
        if !board.keyboards.firstMatch.exists { search.tap(); sleep(2) }
        if board.keyboards.firstMatch.exists { board.typeText("FunctionAlps"); sleep(3) }
        let result = board.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'FunctionAlps' AND elementType IN {9, 48, 75}")).firstMatch
        let cell = board.collectionViews.cells.matching(NSPredicate(format: "label CONTAINS 'FunctionAlps'")).firstMatch
        for _ in 0..<6 where !cell.waitForExistence(timeout: 2) { board.swipeUp() }
        if cell.exists { cell.tap() } else if result.exists { result.tap() } else { return false }
        sleep(3)
        for _ in 0..<size { board.swipeLeft(); sleep(1) }
        save("gallery-\(size)")
        let place = board.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add Widget' OR label CONTAINS[c] 'Ajouter le widget'")).firstMatch
        guard place.waitForExistence(timeout: 6) else { return false }
        place.tap()
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(1)
        return true
    }

    private func save(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }

    private func note(_ name: String) {
        try? board.debugDescription.write(toFile: "\(folder)/\(name).txt", atomically: true, encoding: .utf8)
    }
}
