import Foundation
import Security

/// Stores the admin token as a generic password so it never lands in
/// UserDefaults plists.
///
/// `Keychain.standard` is the item the macOS app has always used. An iOS app
/// that shares the token with its widget passes a keychain access group, and
/// an accessibility class such as `kSecAttrAccessibleAfterFirstUnlock` so the
/// widget can read the token while the device is locked.
public struct Keychain: Sendable {
    public static let defaultService = "shuntbar"
    public static let defaultAccount = "admin-token"
    public static let standard = Keychain()

    public let service: String
    public let account: String
    public let accessGroup: String?
    /// A `kSecAttrAccessible*` value. Nil keeps the system default.
    public let accessibility: String?

    public init(
        service: String = Keychain.defaultService,
        account: String = Keychain.defaultAccount,
        accessGroup: String? = nil,
        accessibility: CFString? = nil
    ) {
        self.service = service
        self.account = account
        self.accessGroup = accessGroup
        self.accessibility = accessibility.map { $0 as String }
    }

    /// Identifies the item for lookup, update and delete.
    var baseQuery: [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    /// Attributes written with the token on both update and add, so an item
    /// created before the accessibility class was set moves to it.
    func valueAttributes(_ data: Data) -> [String: Any] {
        var attributes: [String: Any] = [kSecValueData as String: data]
        if let accessibility {
            attributes[kSecAttrAccessible as String] = accessibility
        }
        return attributes
    }

    public func loadToken() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Returns false when the Keychain refused the write (for example the
    /// user denied the access prompt), so the UI can surface it.
    @discardableResult
    public func saveToken(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return deleteToken()
        }
        let attributes = valueAttributes(Data(trimmed.utf8))
        let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let add = baseQuery.merging(attributes) { _, new in new }
            return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    @discardableResult
    public func deleteToken() -> Bool {
        let status = SecItemDelete(baseQuery as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
