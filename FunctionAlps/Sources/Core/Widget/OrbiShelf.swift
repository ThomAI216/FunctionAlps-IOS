import Foundation
import WidgetKit

/// Where the app leaves the day for its widgets: the phone's Keychain, in a group only the two of them can open. Encrypted, never in a
/// backup of another phone, never sent. When it cannot be read (a widget just installed, a build without the group) the widgets ask
/// their question by the clock alone.
struct OrbiShelf: Sendable {
    var read: @Sendable () -> Data?
    var write: @Sendable (Data) -> Void
    var remove: @Sendable () -> Void

    static let shared: OrbiShelf = {
        let group = Bundle.main.object(forInfoDictionaryKey: "FA_SHARED_KEYCHAIN_GROUP") as? String
        let keychain = Keychain(service: "com.functionalps.patient.widgets", group: group)
        return OrbiShelf(read: { try? keychain.read("day") }, write: { try? keychain.write($0, account: "day") }, remove: { try? keychain.delete("day") })
    }()

    func load() -> OrbiWidgetState? { read().flatMap { try? JSONDecoder().decode(OrbiWidgetState.self, from: $0) } }

    func save(_ state: OrbiWidgetState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        write(data)
    }

    /// Whether the phone is unlocked, for a part of the app that cannot ask the system: a note only an unlocked phone lets anybody write.
    static func isUnlocked() -> Bool {
        let group = Bundle.main.object(forInfoDictionaryKey: "FA_SHARED_KEYCHAIN_GROUP") as? String
        return Keychain(service: "com.functionalps.patient.unlocked", group: group).writesWhenUnlocked()
    }

    static func refreshWidgets() { WidgetCenter.shared.reloadAllTimelines() }
}
