import Foundation
import Security
import StreamProtocol

/// This device's ML-DSA-65 key, beside its P-256 one (DeviceIdentity; docs/post-quantum-plan.md, step 3): a Keychain item of
/// its own, readable only while the device is unlocked, never synced and never in a backup, as the other is. It holds what
/// QuantumKeys keeps: the Secure Enclave's sealed form where this device's Enclave has ML-DSA, else the 32-byte seed. Made at
/// the first session with a Mac that takes it, on iOS 26 and later. QuantumKeys' rule holds: made only when the Keychain says
/// there is none, used only once it gives it back.
///
/// Any queue but the main one (the Enclave takes about 12 ms for a signature, more for a key).
enum DeviceQuantumIdentity {
    static let service = "me.saffer.sill", account = "device-quantum-key"

    private static let lock = NSLock()
    /// Kept once read, as the P-256 key is: a session that moves while the device is locked still proves itself.
    private static var cached: QuantumSigner?

    static func signer() -> QuantumSigner? {
        lock.lock(); defer { lock.unlock() }
        if let cached { return cached }
        switch QuantumKeys.load(enclave: true, read: read, write: add) {
        case .signer(let signer, let made):
            #if DEBUG
            print("identity: this device's post-quantum key (\(RemoteIdentity.shortName(signer.fingerprint))…, \(signer.inEnclave ? "in the Secure Enclave" : "in software")) \(made ? "made" : "read")")
            #endif
            cached = signer
            return signer
        case .unsupported: return nil
        case .unusable(let why):
            #if DEBUG
            print("identity: no post-quantum key this time (\(why))")
            #endif
            return nil
        }
    }

    /// Forgets it, with the P-256 key (`-SillForgetMacs 1`).
    static func forget() {
        lock.lock(); defer { lock.unlock() }
        cached = nil
        SecItemDelete(item as CFDictionary)
    }

    private static var item: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    private static func read() throws -> Data? {
        var query = item
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = true
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = found as? Data else { throw DeviceIdentity.IdentityError("the Keychain didn’t answer: \(status)") }
        return data
    }

    /// Added, never replaced: `QuantumKeys.load` writes only where there is none.
    private static func add(_ record: Data) throws {
        var attributes = item
        attributes[kSecValueData as String] = record
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw DeviceIdentity.IdentityError("the Keychain didn’t keep it: \(status)") }
    }
}
