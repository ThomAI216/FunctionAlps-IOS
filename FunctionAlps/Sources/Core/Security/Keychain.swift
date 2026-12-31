import Foundation
import Security

/// Thin, synchronous Keychain wrapper for small secrets (the auth session).
/// Items are `AfterFirstUnlockThisDeviceOnly`: readable in background refreshes,
/// never migrated to another device via backup (PRD §17, §30).
struct Keychain: Sendable {
    let service: String
    /// The access group items are kept in; nil = the app's own.
    let group: String?

    init(service: String = (Bundle.main.bundleIdentifier ?? "com.functionalps.patient") + ".keychain", group: String? = nil) {
        self.service = service
        self.group = group
    }

    enum KeychainError: Error, Equatable {
        case unexpectedStatus(OSStatus)
    }

    private func baseQuery(_ account: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let group { query[kSecAttrAccessGroup as String] = group }
        return query
    }

    func read(_ account: String) throws -> Data? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess: return result as? Data
        case errSecItemNotFound: return nil
        default: throw KeychainError.unexpectedStatus(status)
        }
    }

    func write(_ data: Data, account: String) throws {
        let query = baseQuery(account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw KeychainError.unexpectedStatus(update) }
        var add = query
        attributes.forEach { add[$0.key] = $0.value }
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
    }

    /// Writes a mark the phone accepts only while it is unlocked. It holds nothing.
    func writesWhenUnlocked() -> Bool {
        let query = baseQuery("mark")
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = Data([1])
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    func delete(_ account: String) throws {
        let status = SecItemDelete(baseQuery(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
