import ChatCore
import Foundation
import Security

enum AccountKeychain {
    private static let service = "com.redhooktech.bananas.account"

    struct Credentials: Equatable {
        var username: Username
        var password: String
    }

    static func save(_ credentials: Credentials) {
        let password = credentials.password.data(using: .utf8) ?? Data()
        let attributes: [String: Any] = [
            kSecAttrAccount as String: credentials.username.rawValue,
            kSecValueData as String: password,
        ]
        let updateStatus = SecItemUpdate(baseQuery() as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus != errSecItemNotFound {
            SecItemDelete(baseQuery() as CFDictionary)
        }
        var add = baseQuery()
        add[kSecAttrAccount as String] = credentials.username.rawValue
        add[kSecValueData as String] = password
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> Credentials? {
        if let credentials = copyMatching(usingDataProtection: true) {
            return credentials
        }
        guard let credentials = copyMatching(usingDataProtection: false) else {
            return nil
        }
        save(credentials)
        SecItemDelete(baseQuery(usingDataProtection: false) as CFDictionary)
        return credentials
    }

    static func delete() {
        SecItemDelete(baseQuery() as CFDictionary)
        SecItemDelete(baseQuery(usingDataProtection: false) as CFDictionary)
    }

    private static func copyMatching(usingDataProtection: Bool) -> Credentials? {
        var query = baseQuery(usingDataProtection: usingDataProtection)
        query[kSecReturnAttributes as String] = true
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let item = result as? [String: Any],
              let account = item[kSecAttrAccount as String] as? String,
              let username = Username(account),
              let data = item[kSecValueData as String] as? Data,
              let password = String(data: data, encoding: .utf8),
              !password.isEmpty else {
            return nil
        }
        return Credentials(username: username, password: password)
    }

    private static func baseQuery(usingDataProtection: Bool = true) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecUseDataProtectionKeychain as String: usingDataProtection,
        ]
    }
}
