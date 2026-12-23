import Foundation

/// Where the app leaves the day for its widget: the keychain group the two share, so it stays on this phone and in no backup.
enum YourDayStore {
    private static let account = "yourDay"

    private static var shelf: Keychain {
        let group = Bundle.main.object(forInfoDictionaryKey: "FA_SHARED_KEYCHAIN_GROUP") as? String
        return Keychain(service: "com.functionalps.patient.widgets", group: group)
    }

    static func read() -> YourDaySnapshot? {
        guard let data = try? shelf.read(account) else { return nil }
        return try? JSONDecoder().decode(YourDaySnapshot.self, from: data)
    }

    static func write(_ day: YourDaySnapshot) {
        guard let data = try? JSONEncoder().encode(day) else { return }
        try? shelf.write(data, account: account)
    }

    /// Ticks the app has just written to the member's day: the widget's copy keeps them.
    static func keep(_ ticks: [OrbiWidgetState.Tick]) {
        guard let day = read() else { return }
        let after = day.ticked(ticks)
        if after != day { write(after) }
    }

    static func clear() { try? shelf.delete(account) }
}
