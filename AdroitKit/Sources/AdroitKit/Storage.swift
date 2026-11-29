import Foundation
import Security

/// Keeps this phone's key in the Keychain, readable only on this device.
public enum KeyStore {
    static let service = "app.adroit.ios"
    static let account = "link-key"

    /// The kept key, or a new one kept now.
    public static func identity() throws -> Identity {
        if let secret = try read() {
            return try Identity(secret: secret)
        }
        let (identity, secret) = Identity.generate()
        try write(secret)
        return identity
    }

    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private static func read() throws -> Data? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess: return result as? Data
        case errSecItemNotFound: return nil
        default: throw ClientError(message: "the Keychain refused to read the key (\(status))")
        }
    }

    private static func write(_ secret: Data) throws {
        var item = query
        item[kSecValueData as String] = secret
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw ClientError(message: "the Keychain refused to keep the key (\(status))")
        }
    }
}

/// Keeps the paired servers. A server's fingerprint is no secret: what
/// proves this phone to it is the key in the Keychain.
public struct ServerStore: Sendable {
    let defaults: UserDefaults
    static let key = "servers"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> [Server] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([Server].self, from: data)) ?? []
    }

    public func save(_ servers: [Server]) {
        defaults.set(try? JSONEncoder().encode(servers), forKey: Self.key)
    }
}

extension UserDefaults: @retroactive @unchecked Sendable {}
