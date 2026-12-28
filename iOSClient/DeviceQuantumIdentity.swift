import Foundation
import Security
import StreamProtocol

/// This device's ML-DSA-65 key, beside its P-256 one (DeviceIdentity; docs/post-quantum-plan.md, step 3): a Keychain item of
/// its own, readable only while the device is unlocked, never synced and never in a backup, as the other is. It holds what
/// QuantumKeys keeps: the Secure Enclave's sealed form where this device's Enclave has ML-DSA, else the 32-byte seed. Made at
/// the first session with a Mac that takes it, on iOS 26 and later. QuantumKeyPolicy says when: at a connection only where there
/// never was one, and in the place of one that cannot be used only once a person has paired this device again (`renew`). A
/// device erased and restored from its own backup can get the item back and not the Enclave that sealed it.
///
/// Any queue but the main one (the Enclave takes about 12 ms for a signature, more for a key).
enum DeviceQuantumIdentity {
    static let service = "me.saffer.sill", account = "device-quantum-key"

    /// That there was one: the fingerprint of the P-256 key it was made beside, no secret. Outside the Keychain, so that it is there
    /// when the item is not.
    private static let noteKey = "Sill.quantumKeyNote"

    private static let lock = NSLock()
    /// Kept once read, as the P-256 key is: a session that moves while the device is locked still proves itself.
    private static var cached: QuantumSigner?

    private static let store = QuantumKeys.Store(enclave: true, read: read, write: { $1 ? try replace($0) : try add($0) },
                                                 note: { UserDefaults.standard.data(forKey: noteKey) },
                                                 setNote: { UserDefaults.standard.set($0, forKey: noteKey) })

    /// `own`: this device's P-256 fingerprint (DeviceIdentity), which it is kept beside.
    static func signer(own: Data) -> QuantumSigner? {
        lock.lock(); defer { lock.unlock() }
        if let cached { return cached }
        switch QuantumKeys.load(own: own, in: store) {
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

    /// A person has just paired this device with a Mac: a key that cannot be used gives way to a new one. This device's other
    /// Macs know the old one, end their next session with it and say that it has a new key.
    static func renew(own: Data) {
        lock.lock(); defer { lock.unlock() }
        switch QuantumKeys.renew(own: own, in: store) {
        case .made(let signer, let why):
            #if DEBUG
            print("identity: this device's post-quantum key could not be used any more (\(why)); a new one made (\(RemoteIdentity.shortName(signer.fingerprint))…, \(signer.inEnclave ? "in the Secure Enclave" : "in software"))")
            #endif
            cached = signer
        case .left(let why):
            #if DEBUG
            print("identity: this device's post-quantum key cannot be used and was left as it is (\(why))")
            #endif
        case .nothing: break
        }
    }

    /// Forgets it, with the P-256 key (`-SillForgetMacs 1`).
    static func forget() {
        lock.lock(); defer { lock.unlock() }
        cached = nil
        SecItemDelete(item as CFDictionary)
        UserDefaults.standard.removeObject(forKey: noteKey)
    }

    #if DEBUG
    /// `-SillSpoilQuantumKey 1`: the stored key cut short, so that it cannot be used, as after a restore from a backup.
    static func spoil() {
        lock.lock(); defer { lock.unlock() }
        cached = nil
        guard let record = try? read() else { print("identity: no post-quantum key to spoil"); return }
        print("identity: the stored post-quantum key spoilt: \((try? replace(Data(record.prefix(9)))) != nil)")
    }
    #endif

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
        guard status == errSecSuccess, let data = found as? Data else { throw DeviceIdentity.IdentityError(String(localized: "the Keychain didn’t answer: \(String(status))")) }
        return data
    }

    /// Added where there is none; where there is one after all, it fails and that one stays.
    private static func add(_ record: Data) throws {
        var attributes = item
        attributes[kSecValueData as String] = record
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw DeviceIdentity.IdentityError("the Keychain didn’t keep it: \(status)") }
    }

    /// In the place of the one there, in one step; one that fails leaves the old one.
    private static func replace(_ record: Data) throws {
        let status = SecItemUpdate(item as CFDictionary, [kSecValueData as String: record] as CFDictionary)
        guard status == errSecSuccess else { throw DeviceIdentity.IdentityError("the Keychain didn’t replace it: \(status)") }
    }
}
