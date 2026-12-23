import Foundation

/// The app's own language, chosen in Settings (owner, 2026-12-23). The pick is iOS's per-app `AppleLanguages`
/// value, the one iPhone Settings writes too: the system reads it when the app starts, so the screens change at
/// the next opening. Names are each language's own, never translated.
enum AppLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case french = "fr"

    static let storageKey = "AppleLanguages"

    var name: String {
        switch self {
        case .english: "English"
        case .french: "Français"
        }
    }

    /// `fr`, `fr-CH` → French; anything else is English, the app's base language.
    static func of(_ code: String?) -> AppLanguage {
        code?.lowercased().hasPrefix(french.rawValue) == true ? .french : .english
    }

    /// The language the screens are in since this launch.
    static var running: AppLanguage { of(Bundle.main.preferredLocalizations.first) }

    /// The member's pick, which the next launch follows; without one, what the screens are in.
    static func chosen(in defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) -> AppLanguage {
        // The app's own domain only: further down sits the phone's language list, which is not a choice made for this app.
        let stored = domain.flatMap { defaults.persistentDomain(forName: $0) }?[storageKey] as? [String]
        return stored?.first.map { of($0) } ?? running
    }

    func choose(in defaults: UserDefaults = .standard) {
        defaults.set([rawValue], forKey: Self.storageKey)
    }
}
