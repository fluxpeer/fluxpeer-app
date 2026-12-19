// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

final class InMemoryKeychain: KeychainBackend {
    var locked = false
    var items: [String: Data] = [:]

    func set(_ data: Data, account: String) throws {
        if locked { throw KeychainSecretError.keychainLocked }
        items[account] = data
    }

    func get(account: String) throws -> Data? {
        if locked { throw KeychainSecretError.keychainLocked }
        return items[account]
    }

    func delete(account: String) throws {
        if locked { throw KeychainSecretError.keychainLocked }
        items.removeValue(forKey: account)
    }
}

@main struct KeychainSecretStoreTests {
    static func main() throws {
        let suite = "fluxpeer-keychain-test-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { fatalError("Test suite unavailable") }
        defer { defaults.removePersistentDomain(forName: suite) }

        let kc = InMemoryKeychain()
        let store = KeychainSecretStore(keychain: kc, legacyDefaults: defaults)

        let dev1: [String: Any] = [
            "networkId": "net-1",
            "controlUrl": "https://ctrl.example",
            "deviceId": "dev-1",
            "client_prikey": "priv-1",
            "auth_token": "tok-1",
        ]
        let dev2: [String: Any] = [
            "networkId": "net-1",
            "controlUrl": "https://ctrl.example",
            "deviceId": "dev-2",
            "client_prikey": "priv-2",
            "auth_token": "tok-2",
        ]

        let legacyJson = String(decoding: try JSONSerialization.data(withJSONObject: dev1), as: UTF8.self)
        defaults.set(legacyJson, forKey: "network.net-1")

        // 1. Keychain locked -> fails closed, preserves sole legacy record, never writes plaintext fallback.
        kc.locked = true
        do {
            _ = try store.migrateLegacy(defaultsKey: "network.net-1")
            fatalError("Locked keychain must fail migration")
        } catch let err as KeychainSecretError {
            assert(err == .keychainLocked)
        }
        assert(defaults.string(forKey: "network.net-1") == legacyJson)
        assert(kc.items.isEmpty)

        // 2. Unlocked -> writes to Keychain, verifies readback, deletes legacy plaintext.
        kc.locked = false
        let key1 = try store.migrateLegacy(defaultsKey: "network.net-1")
        assert(defaults.string(forKey: "network.net-1") == nil)
        let loaded1 = try store.load(key1)
        assert(loaded1?["client_prikey"] as? String == "priv-1")

        // 3. Per-device isolation & identity mismatch detection.
        let key2 = try store.save(dev2)
        assert(key1 != key2)
        let loaded2 = try store.load(key2)
        let reloaded1 = try store.load(key1)
        assert(loaded2?["client_prikey"] as? String == "priv-2")
        assert(reloaded1?["client_prikey"] as? String == "priv-1")

        // Tamper account mapping: put dev1 bytes under key2 -> identity mismatch fails closed.
        kc.items[key2] = kc.items[key1]
        do {
            _ = try store.load(key2)
            fatalError("Cross-device keychain swap must fail identity check")
        } catch let err as KeychainSecretError {
            assert(err == .identityMismatch)
        }

        print("KeychainSecretStore: locked preservation, verified migration, device isolation, and tamper detection passed")
    }
}
