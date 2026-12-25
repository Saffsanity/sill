import CryptoKit
import Foundation
import LocalAuthentication
import Security

// The update manifest's signer (docs/one-click-update-plan.md §4.8), the one program that ever holds the
// update key. `Scripts/sign-update.sh --install-signer` compiles it from a commit Noah has read, with the
// app's own pure definition of the manifest (UpdateManifest.swift, and StreamProtocol's Compatibility.swift
// for SillVersion: nothing else of Sill), signs it with the hardened runtime (no library loaded into it, no
// debugger) and puts it in a folder outside the repository; signing runs that binary only, never one built
// from whatever the checkout holds that day, and the keychain item trusts that binary alone (any other
// program asks). It reads no network and runs no other program.
//
//   update-manifest new-key [--key-file PATH]     make the update key: in the login keychain (service
//                                                 me.saffer.sill.update-signing, account ed25519, never
//                                                 synced), or a new file of mode 0600; prints the public key
//   update-manifest new-key --nightly --key-file PATH
//                                                 make the nightly key (plan §16.8): only ever in a new file,
//                                                 never the keychain
//   update-manifest public-key [--key-file PATH]  the stored key's public key and key ID
//   update-manifest new-pq-key [--key-file PATH]  make the post-quantum update key (ML-DSA-65; docs/post-quantum-plan.md,
//                                                 step 5): in the login keychain (the same service, account ml-dsa-65, its
//                                                 32-byte seed, never synced), or a new file of mode 0600; prints the public
//                                                 key. macOS 26 or later
//   update-manifest pq-public-key [--key-file PATH]
//   update-manifest test-key --key-file PATH      the tests' key (UpdateManifest.testKeySeed: anyone can make it, no
//                                                 Sill trusts it) in a new file; `test-key-id` prints its key ID
//   update-manifest sign --tag T --build B --asset NAME --size N --sha256 HEX --cdhash ARCH=HEX...
//                        --out FILE [--key-file PATH] [--pq-out FILE [--pq-key-file PATH]]
//                                                 with --pq-out, the manifest's post-quantum signature too (Sill.zip.manifest-pq),
//                                                 under the one confirmation in person
//   update-manifest verify FILE --key BASE64...   the manifest's fields, if one of the keys signed it
//   update-manifest verify-pq FILE --manifest MANIFEST --key BASE64...
//   update-manifest stop --tag T --sha256 HEX --out FILE [--key-file PATH]
//                                                 a stop for that release (no Sill installs it)
//   update-manifest verify-stop FILE --key BASE64...
//   update-manifest nightly --version V --build B --commit SHA --asset NAME --size N --sha256 HEX --cdhash ARCH=HEX...
//                           --out FILE --key-file PATH
//                                                 a nightly's manifest ("Sill nightly 1"), with the nightly key in a
//                                                 file (GitHub's secret, in CI): never the keychain's update key
//   update-manifest verify-nightly FILE --key BASE64...
//
// The private key is read from the keychain (which asks unless this binary made the item) or from the file
// given; it is never printed, never written anywhere else, and never sent anywhere. Before the keychain's key
// signs anything, Noah confirms in person (Touch ID or his password), with the tag and the start of the zip's
// SHA-256 in the prompt: the keychain lets this signer read the key without asking, so without that any
// program running as him could have it sign; with it, nothing is signed unseen. A key in a file (tests, the
// rehearsal) has no such prompt.

let service = "me.saffer.sill.update-signing", account = "ed25519", quantumAccount = "ml-dsa-65"
var args = Array(CommandLine.arguments.dropFirst())
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("update-manifest: \(message)\n".utf8))
    exit(1)
}
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let value = args[i + 1]
    args.removeSubrange(i...(i + 1))
    return value
}
func options(_ name: String) -> [String] {
    var values: [String] = []
    while let v = option(name) { values.append(v) }
    return values
}

/// The secret kept in `file`, or in the login keychain under `account`: base64 of the key's raw bytes (Ed25519) or its seed (ML-DSA).
func storedSecret(_ file: String?, account: String, missing: String) -> Data {
    let raw: Data
    if let file {
        guard let text = try? String(contentsOfFile: file, encoding: .utf8),
              let d = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { fail("can’t read the key in \(file)") }
        raw = d
    } else {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let d = item as? Data, let text = String(data: d, encoding: .utf8),
              let decoded = Data(base64Encoded: text) else { fail("\(missing) (\(status))") }
        raw = decoded
    }
    return raw
}

func storedKey(_ file: String?) -> Curve25519.Signing.PrivateKey {
    let raw = storedSecret(file, account: account, missing: "no update key in the login keychain; make one with new-key")
    guard let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else { fail("the stored key is not an Ed25519 private key") }
    return key
}

@available(macOS 26, *)
func storedQuantumKey(_ file: String?) -> MLDSA65.PrivateKey {
    let seed = storedSecret(file, account: quantumAccount, missing: "no post-quantum update key in the login keychain; make one with new-pq-key")
    guard seed.count == 32, let key = try? MLDSA65.PrivateKey(seedRepresentation: seed, publicKey: nil) else { fail("the stored key is not an ML-DSA-65 seed") }
    return key
}

/// `secret` into a new file of mode 0600, or a new item of the login keychain that is never synced; exits when there is one already.
func keep(_ secret: Data, file: String?, account: String, label: String, already: String) {
    if let file {
        let fd = open(file, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { fail("\(file) exists or can’t be made (\(String(cString: strerror(errno))))") }
        _ = secret.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        close(fd)
    } else {
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                  kSecAttrAccount as String: account, kSecAttrLabel as String: label,
                                  kSecAttrSynchronizable as String: false, kSecValueData as String: secret]
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { fail(status == errSecDuplicateItem ? already : "the keychain refused it (\(status))") }
    }
}

/// Touch ID or the login password, through LocalAuthentication, with `reason` in the prompt; exits when it
/// can't ask or the answer is no.
func confirmInPerson(_ reason: String) {
    let context = LAContext()
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
        fail("can’t ask you to confirm the signing (\(error?.localizedDescription ?? "no way to ask")); nothing signed")
    }
    final class Answer: @unchecked Sendable { var allowed = false }   // written once, before the signal
    let answer = Answer()
    let answered = DispatchSemaphore(value: 0)
    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
        answer.allowed = ok
        answered.signal()
    }
    answered.wait()
    guard answer.allowed else { fail("not confirmed; nothing signed") }
}

func describe(_ key: Curve25519.Signing.PrivateKey) -> String {
    let pub = key.publicKey.rawRepresentation
    return "public key \(pub.base64EncodedString()) (key ID \(UpdateManifest.keyID(pub)))"
}

@available(macOS 26, *)
func describe(_ key: MLDSA65.PrivateKey) -> String {
    let pub = key.publicKey.rawRepresentation
    return "public key \(pub.base64EncodedString()) (key ID \(UpdateManifest.keyID(pub)))"
}
let needs26 = "the post-quantum key needs macOS 26 or later (CryptoKit’s ML-DSA)"

guard let command = args.first else { fail("a command: new-key, public-key, new-pq-key, pq-public-key, sign, verify-pq, stop, verify, verify-stop, nightly, verify-nightly, test-key or test-key-id") }
args.removeFirst()
switch command {
case "new-key":
    let nightly = args.contains("--nightly")
    args.removeAll { $0 == "--nightly" }
    let file = option("--key-file")
    // The nightly key only ever in a file: the keychain item is the update key's, and the two never meet.
    if nightly, file == nil { fail("new-key --nightly needs --key-file: the nightly key never goes in the keychain, where the update key is") }
    let key = Curve25519.Signing.PrivateKey()
    let secret = Data(key.rawRepresentation.base64EncodedString().utf8)
    keep(secret, file: file, account: account, label: "Sill update signing key",
         already: "an update key is in the keychain already; never make a second one by accident")
    print(describe(key))
    if nightly {
        print("Put the public key in Sources/SillMenuBar/UpdateManifest.swift's nightlyKeys (never releaseKeys), and the private key in the GitHub secret SILL_NIGHTLY_UPDATE_KEY of the environment nightly (docs/release-checklist.md, Nightlies); never in the keychain or the repository.")
    } else {
        print("Put the public key in Sources/SillMenuBar/UpdateManifest.swift's releaseKeys, and keep a copy of the private key off this Mac (docs/release-checklist.md, Update Now's key).")
    }
case "new-pq-key":
    guard #available(macOS 26, *) else { fail(needs26) }
    let file = option("--key-file")
    guard let key = try? MLDSA65.PrivateKey() else { fail("no ML-DSA-65 key could be made") }
    keep(Data(key.seedRepresentation.base64EncodedString().utf8), file: file, account: quantumAccount, label: "Sill update signing key (post-quantum)",
         already: "a post-quantum update key is in the keychain already; never make a second one by accident")
    print(describe(key))
    print("Put the public key in Sources/SillMenuBar/UpdateManifest.swift's releaseQuantumKeys (one line, beside releaseKeys), and keep a copy of the private key off this Mac (docs/release-checklist.md, The post-quantum update key).")
case "pq-public-key":
    guard #available(macOS 26, *) else { fail(needs26) }
    print(describe(storedQuantumKey(option("--key-file"))))
case "public-key":
    print(describe(storedKey(option("--key-file"))))
case "test-key":
    // The tests' key, which anyone can make (UpdateManifest.testKeySeed): Scripts/sign-update.sh takes its test-only
    // SILL_SIGN_TEST_BUILT_FROM with this key alone (the third security pass's N10 m).
    guard let file = option("--key-file") else { fail("test-key needs --key-file") }
    let secret = Data(UpdateManifest.testPrivateKey.rawRepresentation.base64EncodedString().utf8)
    let fd = open(file, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { fail("\(file) exists or can’t be made (\(String(cString: strerror(errno))))") }
    _ = secret.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    close(fd)
    print(describe(UpdateManifest.testPrivateKey))
case "test-key-id":
    print(UpdateManifest.testKeyID)
case "sign":
    guard let tag = option("--tag"), let build = option("--build"), let asset = option("--asset"),
          let sizeText = option("--size"), let size = Int64(sizeText), let sha = option("--sha256"), let out = option("--out") else {
        fail("sign needs --tag, --build, --asset, --size, --sha256, --cdhash ARCH=HEX and --out")
    }
    var cdhashes: [String: String] = [:]
    for pair in options("--cdhash") {
        let parts = pair.split(separator: "=").map(String.init)
        guard parts.count == 2 else { fail("--cdhash ARCH=HEX: \(pair)") }
        cdhashes[parts[0]] = parts[1]
    }
    let file = option("--key-file"), quantumOut = option("--pq-out"), quantumFile = option("--pq-key-file")
    // A key in a file goes with a key in a file: the keychain's keys sign only what was confirmed in person.
    if quantumOut != nil, (file == nil) != (quantumFile == nil) { fail("--key-file and --pq-key-file go together: both keys from files, or both from the keychain") }
    if file == nil {
        confirmInPerson(UpdateManifest.signingReason(tag: tag, asset: asset, size: size, sha256: sha))
    }
    let key = storedKey(file)
    // Signed now, by this Mac's clock (the automatic update counts its waiting from it).
    let text = UpdateManifest.signedText(tag: tag, build: build, asset: asset, size: size, sha256: sha, cdhashes: cdhashes,
                                         signedAt: Date(), keyID: UpdateManifest.keyID(key.publicKey.rawRepresentation))
    guard let signature = try? key.signature(for: Data(text.utf8)) else { fail("signing failed") }
    let document = Data(UpdateManifest.document(signedText: text, signature: signature).utf8)
    // Read back as the app reads it, with this key, before it is written.
    guard case .success = UpdateManifest.verify(document, keys: [key.publicKey.rawRepresentation.base64EncodedString()]) else {
        fail("the manifest does not read back (a field is not of the format: \(text))")
    }
    // The post-quantum signature of the manifest as it is written, made before either file is: both, or neither.
    var quantum: (document: Data, words: String)?
    if quantumOut != nil {
        guard #available(macOS 26, *) else { fail(needs26) }
        let quantumKey = storedQuantumKey(quantumFile), pub = quantumKey.publicKey.rawRepresentation
        let quantumText = UpdateManifest.quantumText(manifest: document, signedAt: Date(), keyID: UpdateManifest.keyID(pub))
        guard let quantumSignature = try? quantumKey.signature(for: Data(quantumText.utf8)) else { fail("signing with the post-quantum key failed") }
        let made = Data(UpdateManifest.document(signedText: quantumText, signature: quantumSignature).utf8)
        guard case .success = UpdateManifest.verifyQuantum(made, of: document, keys: [pub.base64EncodedString()]) else {
            fail("the post-quantum signature does not read back")
        }
        quantum = (made, "its post-quantum key ID \(UpdateManifest.keyID(pub))")
    }
    guard FileManager.default.createFile(atPath: out, contents: document) else { fail("can’t write \(out)") }
    print("Signed \(tag) (\(asset), \(size) bytes) with \(describe(key)): \(out)")
    if let quantumOut, let quantum {
        guard FileManager.default.createFile(atPath: quantumOut, contents: quantum.document) else { fail("can’t write \(quantumOut)") }
        print("Signed its manifest with \(quantum.words): \(quantumOut)")
    }
case "stop":
    // A stop for one release (UpdateManifest.Stop): no Sill installs that tag's zip, by Update Now or by itself.
    guard let tag = option("--tag"), let sha = option("--sha256"), let out = option("--out") else {
        fail("stop needs --tag, --sha256 (the release's zip, as its manifest names it) and --out")
    }
    let file = option("--key-file")
    if file == nil { confirmInPerson(UpdateManifest.stoppingReason(tag: tag, sha256: sha)) }
    let key = storedKey(file)
    let text = UpdateManifest.stopText(tag: tag, sha256: sha, signedAt: Date(), keyID: UpdateManifest.keyID(key.publicKey.rawRepresentation))
    guard let signature = try? key.signature(for: Data(text.utf8)) else { fail("signing failed") }
    let document = Data(UpdateManifest.document(signedText: text, signature: signature).utf8)
    guard case .success = UpdateManifest.verifyStop(document, keys: [key.publicKey.rawRepresentation.base64EncodedString()]) else {
        fail("the stop does not read back (a field is not of the format: \(text))")
    }
    guard FileManager.default.createFile(atPath: out, contents: document) else { fail("can’t write \(out)") }
    print("Signed a stop for \(tag) with \(describe(key)): \(out)")
case "verify-stop":
    guard let file = args.first, let data = FileManager.default.contents(atPath: file) else { fail("verify-stop FILE --key BASE64") }
    args.removeFirst()
    switch UpdateManifest.verifyStop(data, keys: options("--key")) {
    case .success(let stop): print("stop: tag \(stop.tag), SHA-256 \(stop.sha256), signed \(UpdateManifest.dateText(stop.signedAt)), key \(stop.keyID)")
    case .failure(let p): fail("not verified: \(p.text)")
    }
case "nightly":
    // The nightly key only ever comes from a file (docs/one-click-update-plan.md §16.2): this command never reads
    // the keychain, where the update key lives, so the update key can't sign a nightly from here.
    guard let file = option("--key-file") else { fail("nightly needs --key-file: the nightly key, never the keychain's update key") }
    guard let version = option("--version"), let build = option("--build"), let commit = option("--commit"), let asset = option("--asset"),
          let sizeText = option("--size"), let size = Int64(sizeText), let sha = option("--sha256"), let out = option("--out") else {
        fail("nightly needs --version, --build, --commit, --asset, --size, --sha256, --cdhash ARCH=HEX, --out and --key-file")
    }
    var cdhashes: [String: String] = [:]
    for pair in options("--cdhash") {
        let parts = pair.split(separator: "=").map(String.init)
        guard parts.count == 2 else { fail("--cdhash ARCH=HEX: \(pair)") }
        cdhashes[parts[0]] = parts[1]
    }
    let key = storedKey(file)
    let text = UpdateManifest.nightlyText(version: version, build: build, commit: commit, asset: asset, size: size, sha256: sha,
                                          cdhashes: cdhashes, signedAt: Date(), keyID: UpdateManifest.keyID(key.publicKey.rawRepresentation))
    guard let signature = try? key.signature(for: Data(text.utf8)) else { fail("signing failed") }
    let document = Data(UpdateManifest.document(signedText: text, signature: signature).utf8)
    guard case .success = UpdateManifest.verify(document, keys: [key.publicKey.rawRepresentation.base64EncodedString()], channel: .nightly) else {
        fail("the nightly's manifest does not read back (a field is not of the format: \(text))")
    }
    guard FileManager.default.createFile(atPath: out, contents: document) else { fail("can’t write \(out)") }
    print("Signed the nightly \(version) (\(build)) of \(commit.prefix(12)) (\(asset), \(size) bytes) with \(describe(key)): \(out)")
case "verify-nightly":
    guard let file = args.first, let data = FileManager.default.contents(atPath: file) else { fail("verify-nightly FILE --key BASE64") }
    args.removeFirst()
    switch UpdateManifest.verify(data, keys: options("--key"), channel: .nightly) {
    case .success(let m):
        print("nightly \(m.version) (\(m.build)), commit \(m.commit ?? "-"), \(m.asset) \(m.size) bytes, SHA-256 \(m.sha256), key \(m.keyID)")
        for (arch, h) in m.cdhashes.sorted(by: { $0.key < $1.key }) { print("cdhash \(arch) \(h)") }
        print("signed \(UpdateManifest.dateText(m.signedAt))")
    case .failure(let p):
        fail("not verified: \(p.text)")
    }
case "verify-pq":
    guard let file = args.first, let data = FileManager.default.contents(atPath: file) else { fail("verify-pq FILE --manifest MANIFEST --key BASE64") }
    args.removeFirst()
    guard let named = option("--manifest"), let manifest = FileManager.default.contents(atPath: named) else { fail("verify-pq needs --manifest: the Sill.zip.manifest it signs") }
    guard UpdateManifest.checksQuantum else { fail(needs26) }
    switch UpdateManifest.verifyQuantum(data, of: manifest, keys: options("--key")) {
    case .success(let q): print("post-quantum signature of the manifest \(q.manifestSHA256), signed \(UpdateManifest.dateText(q.signedAt)), key \(q.keyID)")
    case .failure(let p): fail("not verified: \(p.text)")
    }
case "verify":
    guard let file = args.first, let data = FileManager.default.contents(atPath: file) else { fail("verify FILE --key BASE64") }
    args.removeFirst()
    switch UpdateManifest.verify(data, keys: options("--key")) {
    case .success(let m):
        print("tag \(m.tag), version \(m.version), build \(m.build), \(m.asset) \(m.size) bytes, SHA-256 \(m.sha256), key \(m.keyID)")
        for (arch, h) in m.cdhashes.sorted(by: { $0.key < $1.key }) { print("cdhash \(arch) \(h)") }
        print("signed \(UpdateManifest.dateText(m.signedAt))")
    case .failure(let p):
        fail("not verified: \(p.text)")
    }
default:
    fail("unknown command \(command)")
}
