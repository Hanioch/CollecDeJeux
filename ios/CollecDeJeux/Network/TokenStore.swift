import Foundation
import Security

nonisolated struct Tokens: Codable, Equatable, Sendable {
    var access: String
    var refresh: String
}

nonisolated protocol TokenStore: Sendable {
    func load() -> Tokens?
    func save(_ tokens: Tokens?)
}

/// Jetons dans le trousseau, jamais copiés sur un autre appareil.
nonisolated struct KeychainTokenStore: TokenStore {
    private var query: [CFString: Any] { [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "be.boubker.collecdejeux.session",
        kSecAttrAccount: "tokens",
    ] }

    func load() -> Tokens? {
        var result: CFTypeRef?
        let search = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Tokens.self, from: data)
    }

    func save(_ tokens: Tokens?) {
        guard let tokens, let data = try? JSONEncoder().encode(tokens) else {
            SecItemDelete(query as CFDictionary)
            return
        }
        let values: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        if SecItemUpdate(query as CFDictionary, values as CFDictionary) == errSecItemNotFound {
            SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil)
        }
    }
}
