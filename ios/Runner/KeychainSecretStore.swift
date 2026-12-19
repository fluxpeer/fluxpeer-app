// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
import Security

/// Abstraction over iOS Keychain generic-password storage so host macOS tests can
/// validate migration order, locked-keychain handling, and per-device isolation
/// deterministically without physical signing entitlements.
protocol KeychainBackend {
    func set(_ data: Data, account: String) throws
    func get(account: String) throws -> Data?
    func delete(account: String) throws
}

enum KeychainSecretError: Error, Equatable {
    case keychainLocked
    case status(OSStatus)
    case readbackMissing
    case identityMismatch
    case invalidRecord
}

/// Production Keychain backend shared across main app and PacketTunnel extension
/// via App Group (`kSecAttrAccessGroup`). Uses `AfterFirstUnlockThisDeviceOnly`
/// so background VPN reconnects work while keys never leave the device backup.
struct SecItemKeychainBackend: KeychainBackend {
    let service: String
    let accessGroup: String?

    private func baseQuery(account: String) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let accessGroup { q[kSecAttrAccessGroup as String] = accessGroup }
        return q
    }

    func set(_ data: Data, account: String) throws {
        var add = baseQuery(account: account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let updStatus = SecItemUpdate(
                baseQuery(account: account) as CFDictionary,
                [kSecValueData as String: data] as CFDictionary
            )
            guard updStatus == errSecSuccess else { throw mapStatus(updStatus) }
            return
        }
        guard status == errSecSuccess else { throw mapStatus(status) }
    }

    func get(account: String) throws -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw mapStatus(status) }
        return out as? Data
    }

    func delete(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw mapStatus(status)
        }
    }

    private func mapStatus(_ status: OSStatus) -> KeychainSecretError {
        status == errSecInteractionNotAllowed ? .keychainLocked : .status(status)
    }
}

/// V14-compliant secret boundary for iOS app + PacketTunnel extension:
/// writes secrets to Keychain, verifies readback + membership identity before
/// removing legacy UserDefaults plaintext, and never falls back to writing new
/// secrets into plaintext UserDefaults when Keychain is locked.
struct KeychainSecretStore {
    let keychain: KeychainBackend
    let legacyDefaults: UserDefaults

    func save(_ record: [String: Any]) throws -> String {
        let key = try MembershipStore.key(record)
        let data = try JSONSerialization.data(withJSONObject: record)
        try keychain.set(data, account: key)
        // Mandatory readback + identity verification before declaring success.
        guard let verified = try load(key) else { throw KeychainSecretError.readbackMissing }
        guard try MembershipStore.key(verified) == key else { throw KeychainSecretError.identityMismatch }
        return key
    }

    func load(_ key: String) throws -> [String: Any]? {
        guard key.hasPrefix("v2.") else { throw KeychainSecretError.identityMismatch }
        guard let data = try keychain.get(account: key) else { return nil }
        guard let record = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw KeychainSecretError.invalidRecord
        }
        guard try MembershipStore.key(record) == key else { throw KeychainSecretError.identityMismatch }
        return record
    }

    /// Migrate a legacy plaintext UserDefaults record into Keychain.
    /// Preserves the sole legacy record untouched on any Keychain lock or readback error.
    func migrateLegacy(defaultsKey: String) throws -> String {
        guard let raw = legacyDefaults.string(forKey: defaultsKey),
              let data = raw.data(using: .utf8),
              let record = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw KeychainSecretError.invalidRecord }
        let key = try save(record)
        legacyDefaults.removeObject(forKey: defaultsKey)
        return key
    }

    func remove(_ key: String) throws {
        guard key.hasPrefix("v2.") else { throw KeychainSecretError.identityMismatch }
        try keychain.delete(account: key)
    }
}
