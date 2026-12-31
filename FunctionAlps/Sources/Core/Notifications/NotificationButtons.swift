import Foundation

/// The family a notification belongs to: what its card and its buttons are (owner, 2026-12-31: always Orbi, and each touch leads exactly where it says).
/// The raw value is the system's category. The server's own ones are its `type` (`push-send`), so its messages open the same card.
enum NoteFamily: String, CaseIterable, Sendable {
    case evening = "FA_CHECKIN", meal = "FA_MEAL", felt = "FA_REACTION", supplements = "FA_SUPPLEMENT", workout = "FA_WORKOUT"
    case walk = "FA_WALK", orbi = "FA_ORBI", week = "FA_WEEK", health = "FA_HEALTH", words = "FA_WORDS"
    case message = "practitioner_message", report = "report_ready", plan = "care_plan_update", mealDetail = "meal_needs_input"

    var buttons: [NoteButton] {
        switch self {
        case .evening: [.talk, .checkin]
        case .meal: [.photo, .talk]
        case .felt: [.fine, .rate]
        case .supplements: [.taken, .inAnHour]
        case .workout: [.start, .inAnHour]
        case .walk: [.talk, .feel]
        case .orbi: [.listen, .notToday]
        case .week: [.week]
        case .health: [.open]
        case .words: []
        case .message: [.read]
        case .report, .plan: [.see]
        case .mealDetail: [.answer]
        }
    }
}

enum NoteButton: String, CaseIterable, Sendable {
    case talk, checkin, photo, fine, rate, taken = "supp.taken", inAnHour = "later", start, feel, listen, notToday, week, open, read, see, answer

    /// These answer without opening the app.
    var staysOutside: Bool { [.fine, .taken, .inAnHour, .notToday].contains(self) }

    var title: String {
        switch self {
        case .talk: String(localized: "life.talk.talk", defaultValue: "Talk to Orbi")
        case .checkin: String(localized: "notif.action.checkin", defaultValue: "Check in")
        case .photo: String(localized: "notif.action.photo", defaultValue: "Take a photo")
        case .fine: String(localized: "notif.action.fine", defaultValue: "I feel fine")
        case .rate: String(localized: "notif.action.rate", defaultValue: "Say more")
        case .taken: String(localized: "supp.notif.action.taken", defaultValue: "All taken")
        case .inAnHour: String(localized: "notif.action.hour", defaultValue: "In an hour")
        case .start: String(localized: "notif.action.start", defaultValue: "Start")
        case .feel, .answer: String(localized: "notif.action.answer", defaultValue: "Answer")
        case .listen: String(localized: "notif.action.listen", defaultValue: "Listen")
        case .notToday: String(localized: "notif.action.notToday", defaultValue: "Not today")
        case .week: String(localized: "notif.action.week", defaultValue: "See my week")
        case .open: String(localized: "notif.action.open", defaultValue: "Open")
        case .read: String(localized: "notif.action.read", defaultValue: "Read the message")
        case .see: String(localized: "notif.action.see", defaultValue: "See it")
        }
    }

    /// The page it opens. `own` is the notification's: the meal, the session or the message it speaks of. `talkKey` lets Orbi listen at once, because
    /// the member touched "Talk to Orbi"; without it he opens and waits.
    func page(own: URL?, talkKey: String) -> URL? {
        switch self {
        case .talk: URL(string: talkKey.isEmpty ? "functionalps://orbi" : "functionalps://orbi/talk?k=\(talkKey)")
        case .checkin: URL(string: "functionalps://checkin/evening")
        case .photo: URL(string: NotePage.mealPhoto)
        case .feel: URL(string: "functionalps://checkin/feel")
        case .rate, .start, .listen, .week, .open, .read, .see, .answer: own
        case .fine, .taken, .inAnHour, .notToday: nil
        }
    }
}

enum NotePage {
    /// The camera of a meal, open.
    static let mealPhoto = "functionalps://food?capture=1"
    static let orbi = "functionalps://orbi"
}
