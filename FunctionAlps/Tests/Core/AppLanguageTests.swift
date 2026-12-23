import Foundation
import Testing
@testable import FunctionAlps

@Suite("App language (Settings)")
struct AppLanguageTests {
    @Test func codesMapToTheTwoLanguagesTheAppSpeaks() {
        #expect(AppLanguage.of("fr") == .french)
        #expect(AppLanguage.of("fr-CH") == .french)
        #expect(AppLanguage.of("en-GB") == .english)
        #expect(AppLanguage.of("de-CH") == .english)
        #expect(AppLanguage.of(nil) == .english)
    }

    @Test func thePickIsStoredAndReadBack() throws {
        let domain = "AppLanguageTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        for language in AppLanguage.allCases {
            language.choose(in: defaults)
            #expect(defaults.stringArray(forKey: AppLanguage.storageKey) == [language.rawValue])
            #expect(AppLanguage.chosen(in: defaults, domain: domain) == language)
        }
    }
}
