# Post-quantum cryptography in Sill: the plan

Written 2026-12-15 (key `pqc-plan`), and corrected on 2026-12-20 by step 1's measurements (branch
`pqc-measure`: section 3's step 1 has the results, section 5 the answers), for Noah's request of 2026-12-09 ("I want to plan to move to post
quantum cryptography for the next major release. How could we best do that for the project? Please give
me some detail."), on his 0.8.0 list as "NEW: Post-quantum cryptography", and asked for in issue #476.
Read from `origin/main` 43765e50 (2026-12-15) and from the SDKs of the Xcode 27.1 (27A9275) in
/Applications (MacOSX27.0.sdk, iPhoneOS27.1.sdk) on this Mac (macOS 27.2.1). A plan only: nothing was
built, run, downloaded or posted. Every claim about Apple's API below quotes the SDK; anything the SDK
cannot prove is marked **not verified**.

## 0. The short version

1. **The urgent part is the key exchange, and Apple's own TLS is the only place it can happen.** On the
   OS 26 releases, Network.framework has a hybrid group, X25519MLKEM768, inside it, but **no public API
   chooses it or reports it**. The controls exist only as private symbols. So Sill cannot ask for it.
   It can only find out whether it got it, and refuse a session that didn't. **Measured on
   2026-12-20 (step 1): Sill already gets it.** On macOS 27.2, Sill's own TLS settings offer
   X25519MLKEM768 first, send its key share beside X25519's, and a Sill host takes it at once, with no
   extra round trip: 40 of 40 connections to a synthetic host, both `sill/1` and `sill-pair/1`. A
   client that offers only X25519 or P-256 (as an iOS 17/18 device is expected to) still connects,
   classically. An iOS device's own TLS was not measured (the simulator could not dial a host).
2. **CryptoKit has everything Sill needs for its own signatures, from macOS 26 and iOS 26 only:**
   ML-KEM-768/1024, ML-DSA-65/87, X-Wing, HPKE with X-Wing, and Secure Enclave versions of ML-KEM and
   ML-DSA. **Nothing post-quantum exists on macOS 14/15 or iOS 17/18**, and TLS certificates cannot
   carry an ML-DSA key at all (no public SecKey type for it). Post-quantum identities therefore go on
   *inside* the session, as a second signature tied to that TLS session, beside P-256, never instead.
3. **Pairing, file hashes and the symmetric parts are already fine** (AES-256-GCM, HMAC-SHA256, SHA-256,
   PBKDF2). What a recorded session would give away later is the session itself: the picture,
   every keystroke typed on the Mac (passwords included), the clipboard, files, and with draft #506
   the Mac's own login password (kind 51).

The first step: **see what a session negotiated.** (a) A test-only loopback relay that reads
the group out of the plaintext ServerHello, run by a gate against a synthetic host; (b) in the apps, an
observer *below* TLS that does the same through public Network.framework API and writes one log line
per connection. No user-visible change, no wire change, and every later step depends on its numbers.
Built on 2026-12-20 (`pqc-measure`); a framer **can** sit below TLS, so the observer works and the
"require" switch (step 4) can exist.

## 1. The threat, in plain words

### 1.1 Record now, decrypt later (the key exchange)

When a device connects, the two ends agree on a fresh secret key in the open. Today that agreement is
elliptic-curve Diffie–Hellman (X25519 or P-256, whichever Apple's TLS picks; Sill doesn't choose). A
large enough quantum computer, which doesn't exist yet, could work that secret out from the
messages of the agreement. So anyone who **records** a Sill session today, off a café's Wi-Fi, a
hotel's network, an ISP, or the internet path of a remote session, could **decrypt it years later**.
Nothing has to happen at the time except copying the bytes. What a recording holds in Sill:

- the picture of every window streamed, and the Mac's sound;
- every key typed on the device and sent to the Mac (kind 8), **passwords typed into Mac apps
  included**; the clipboard (kind 32; #421's draft adds secrets both ways); files and photos (kind 49);
  camera and microphone (drafts #401, #415: kinds 46, 48);
- **the Mac's login password** if #506's draft (Unlock with Face ID, kind 51) merges: the device sends
  it in the session;
- the pairing exchange (kind 19/20 on `sill-pair/1`): the proofs are of no use later, but kind 20
  carries the Mac's 32-byte **recognition key** (`PairResult.recognitionKey`), which would let the
  recorder recognise that Mac's Bonjour adverts later (a privacy leak, not a takeover);
- **the device's public key**: TLS 1.3 encrypts certificates, and a Sill device sends its own only after
  the Mac's pin matched (RemoteTLS.swift: "A client whose pin does not match goes `.waiting(-9808)`
  without ever sending its certificate"). A recording that is later decrypted gives it up, and that
  is the first step to forging the device (1.2).

The fix is a **hybrid** key exchange: classical X25519 *and* ML-KEM-768 together, so the secret stays
safe if either holds. This is the part to do first, because recordings made before the fix stay
breakable for ever.

### 1.2 Forging an identity later (signatures)

Each Mac and each device has a P-256 key; pairing pins the other side's key (SHA-256 of its public key,
the "fingerprint"), and every TLS handshake proves possession with an ECDSA signature. A quantum
computer could compute a private key from its public key, and then **pretend to be that Mac or that
device** in a live session. Unlike 1.1 this needs the quantum computer *at the time of the attack*, so
nothing recorded today becomes a forgery. But the replacement key has to be **pinned while P-256 can
still be trusted**, so the work has to start well before it is needed.

- **The Mac's public key is easy to get**: a TLS server sends its certificate to anyone who connects,
  before it knows who they are. With Remote Access and "Allow connections from the internet" on,
  anyone on the internet can collect it. Forging the Mac would let an attacker feed a device false
  pictures and collect what the device sends (keystrokes; #506's password).
- **A device's public key is hidden** (1.1): an attacker needs a decrypted recording, or the Mac's trust
  list. Forging a device would mean **full control of the Mac**: the worst case, which hybrid key
  exchange also helps prevent by keeping that key out of recordings.
- **Kind 18** (`SignedMacInfo`, Remote.swift): the Mac's addresses, P-256-signed. Sent only inside a
  pinned session, so it falls with the Mac's identity and needs nothing of its own at first.
- **Update Now** (UpdateManifest.swift): each release's manifest is Ed25519-signed with Noah's offline
  key, and the downloaded app must also pass Apple's Developer ID signature against Sill's pinned
  requirement ("checked both ways", AppUpdater.swift). Both are classical. A forger would need both
  keys, so this is defence in depth, but it is the one place where a forgery reaches every Mac at once.

### 1.3 What does not matter

- **Symmetric encryption and MACs**: quantum computers at most halve their strength (Grover). Sill's TLS
  measured suite 0x1302, AES-256-GCM-SHA384 (RemoteTLS.swift, 2026-09-24): 128-bit strength left.
  HMAC-SHA256 (pairing proofs, the recognition tag), PBKDF2-HMAC-SHA256 (the typed code: a 5-minute
  window, not a lasting secret), the QR link's 16-byte one-time secret: all fine.
- **Hashes**: SHA-256 for files (Files.swift, FileStore.swift, the updater), fingerprints, Mac IDs,
  CableLink's device ID: fine.
- **The share extension's loopback** (#466's draft: mutual HMAC on 127.0.0.1): it never leaves the device.
- **The plain home door** (CLI without `--pairing`, development builds): unencrypted today; out of scope.
- **Require pairing off**: the device accepts any Mac key there, so stronger identities change nothing
  there; hybrid key exchange still helps against recordings.
- **GitHub downloads** (the updater's URLSession): public data; a recording reveals nothing secret.

## 2. What Apple's platforms offer, verified from the SDK on this Mac

Paths: `MacSDK` = `/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk`;
CryptoKit's interface = `$MacSDK/System/Library/Frameworks/CryptoKit.framework/Versions/A/Modules/CryptoKit.swiftmodule/arm64e-apple-macos.swiftinterface`
(the iOS one, `iPhoneOS.sdk/.../CryptoKit.swiftmodule/arm64e-apple-ios.swiftinterface`, has the same
declarations at the same availability); Security headers = `$MacSDK/System/Library/Frameworks/Security.framework/Versions/A/Headers`
(SecProtocolOptions.h, SecProtocolMetadata.h, SecProtocolTypes.h, SecKey.h and SecItem.h are
byte-identical in the iPhoneOS 27.1 SDK).

### 2.1 Hybrid key exchange in TLS: what an app can ask for or see

| Question | Answer from the SDK |
|---|---|
| A public call that picks the TLS key-exchange group (X25519MLKEM768) | **Not found.** SecProtocolOptions.h's options are ciphersuites, ciphersuite *groups*, versions, identity, ALPN, PSK, tickets, ECH, verify block: nothing names a key-exchange group. |
| A public call that reports the negotiated group | **Not found.** SecProtocolMetadata.h reports the ALPN, version, ciphersuite, peer certificates and peer public key, and exports secrets; no group. |
| The new Swift `Network.TLS` (`@available(macOS 26.0, iOS 26.0, …) public struct TLS : Network::StreamProtocol`, Network.swiftinterface line 1403) | Offers `cipherSuites`, `cipherSuiteGroups`, `applicationProtocols`, `version(min:max:)`, `ticketsEnabled`, `peerAuthentication`, `certificateValidator`: **no key-exchange group.** |
| Does the OS have it inside? | **Yes, privately.** Network.tbd exports `Network.SwiftTLSOptions.KeyExchangeGroup` with cases `x25519MLKEM768`, `x25519`, `secp256`, `secp384` (mangled `s7Network15SwiftTLSOptionsV16KeyExchangeGroupO14x25519MLKEM768yA2EmFWC`), not in the public interface. Security.tbd (macOS and iOS) exports `_sec_protocol_options_set_pqtls_mode`, `_sec_protocol_options_append_tls_key_exchange_group`, `_sec_protocol_metadata_get_tls_negotiated_group`, declared in no public header. **Private API: never to be called** (section 4). |
| Ciphersuite groups (public) | `typedef CF_ENUM(uint16_t, tls_ciphersuite_group_t) { tls_ciphersuite_group_default, …, tls_ciphersuite_group_ats_fcp_v2_1 API_AVAILABLE(macos(26.5), ios(26.5), …) }` (SecProtocolTypes.h). These pick *ciphersuites* (AES/ChaCha), not the key exchange; what `ats_fcp_v2_1` changes is undocumented: **not verified**. |
| What the OS does by default | Apple said (WWDC 2025, "Get ahead with quantum-secure cryptography") that from the OS 26 releases URLSession and Network.framework offer X25519MLKEM768 by default. **Measured on macOS 27.2.1 (2026-12-20, step 1), with Sill's own settings** (TLS 1.3 only, mutual authentication, a custom verify block, tickets off): the client offers GREASE, X25519MLKEM768, X25519, P-256, P-384, P-521, with key shares for GREASE, X25519MLKEM768 and X25519; the server picks X25519MLKEM768 (0x11EC) at once. iOS's TLS: **not measured** (the simulator could not dial a host). On macOS 14/15 and iOS 17/18, expected: classical only (**not verified**: no such OS here). |

What an app *can* do with public API to **observe** the group:

- `nw_framer_pass_through_input` / `passThroughInput()` and `passThroughOutput()` (framer_options.h:
  `API_AVAILABLE(macos(10.15), ios(13.0), watchos(6.0), tvos(13.0)) void nw_framer_pass_through_input(nw_framer_t framer);`;
  Network.swiftinterface lines 1189 and 1204): a framer that reads the plaintext TLS hellos and then
  steps aside, so it costs nothing after the handshake. A framer **may** sit below TLS in
  `NWParameters.defaultProtocolStack.applicationProtocols` (inserted right after the TLS options):
  verified on macOS 27.2 on 2026-12-20, on both ends of a connection (`TLSGroupObserver`, step 1).
- A loopback TCP relay in a test: TLS 1.3's ServerHello is plaintext and names the chosen group in its
  `key_share` extension (0x11EC X25519MLKEM768, 0x001D X25519, 0x0017 P-256). Public API only, no
  root, no packet capture.

What an app can use to **bind its own messages to a TLS session**: the exporter,
`API_AVAILABLE(macos(10.14), ios(12.0), watchos(5.0), tvos(12.0)) dispatch_data_t sec_protocol_metadata_create_secret(sec_protocol_metadata_t metadata, size_t label_len, const char *label, size_t exporter_length);`
(SecProtocolMetadata.h line 390). Works on macOS 14 and iOS 17.

### 2.2 ML-KEM, ML-DSA and X-Wing in CryptoKit

All in CryptoKit's interface, all `@available(iOS 26.0, macOS 26.0, watchOS 26.0, tvOS 26.0, macCatalyst 26.0, visionOS 26.0, *)`:

| Declaration (line) | What it is | Sizes (FIPS 203/204 and the X-Wing draft; not measured here) |
|---|---|---|
| `public enum MLKEM768` (912): `PublicKey.encapsulate()`, `PrivateKey.generate()`, `decapsulate(_:)`, `seedRepresentation`, `integrityCheckedRepresentation` | ML-KEM-768 key encapsulation | public key 1184 B, ciphertext 1088 B, secret 32 B |
| `public enum MLKEM1024` (954) | ML-KEM-1024 | 1568 B, 1568 B |
| `public enum XWingMLKEM768X25519` (754) | X-Wing: ML-KEM-768 and X25519 in one hybrid KEM | 1216 B, 1120 B |
| `public enum MLDSA65` (852): `PrivateKey.signature(for:)`, `signature(for:context:)`, `PublicKey.isValidSignature(_:for:)`, `init(seedRepresentation:publicKey:)` | ML-DSA-65 signatures | public key 1952 B, signature 3309 B, seed 32 B |
| `public enum MLDSA87` (882) | ML-DSA-87 | 2592 B, 4627 B |
| `case XWingMLKEM768X25519` in `HPKE.KEM` (107) and `HPKE.Ciphersuite.XWingMLKEM768X25519_SHA256_AES_GCM_256` (124) | HPKE (encrypting to a public key) with X-Wing | |
| `KEMOneTimePrivateKey` (89) and each KEM's `OneTimePrivateKey` | a key that can decapsulate once (`consuming`) | `@available(iOS 27.0, macOS 27.0, …)`: OS 27 only |

The `KEM`, `KEMPublicKey` and `KEMPrivateKey` protocols themselves say `@available(iOS 17.0, macOS 14.0, …)`,
but no post-quantum type conforms before 26.

**Not found** anywhere public: ML-DSA or ML-KEM through `SecKey` (SecKey.h and SecItem.h name none;
Security.tbd exports `_kSecAttrKeyTypeMLDSA`, `_kSecAttrKeyTypeMLKEM`, `_kSecKeyAlgorithmMLDSASignatureMessage`,
`_SecKeyCreateMLDSASignature` without a header: private). Hence **no ML-DSA TLS certificate**:
`sec_identity_t` is made from a SecKey-backed identity, and there is no public ML-DSA SecKey. SLH-DSA:
**not found**.

### 2.3 Secure Enclave

`@available(iOS 26.0, macOS 26.0, …) extension SecureEnclave { public enum MLDSA65 … MLDSA87 … }`
(lines 825–850) and `… MLKEM768 … MLKEM1024` (1712–1745), each `PrivateKey(accessControl:authenticationContext:)`
with a default of `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, `dataRepresentation` (an encrypted
blob the app keeps), `signature(for:)` or `decapsulate(_:)`. Which chips support it (Intel Macs with
a T2 on macOS 26; each iPhone and iPad generation) is **not verified**. Sill's P-256 keys are software
keys today (DeviceIdentity.swift: whether TLS can sign with an SE key is still open question R0-a).

### 2.4 Apple's code signing

CSCommon.h: `kSecCSUseClassicalSignature API_AVAILABLE(macos(27.0), ios(27.0), …) = 1 << 22` and
`kSecCSUsePostQuantumSignature API_AVAILABLE(macos(27.0), ios(27.0), …) = 1 << 21`: "When passed to a
validation or inspection call on a dual-signed code object, select the post-quantum (PQ) signature slot".
So macOS 27 knows code signed both classically and post-quantum. Whether Developer ID signing and
notarization produce such signatures for third-party apps, and with which Xcode: **not verified**.

### 2.5 Minimum OS, step by step

Sill supports macOS 14 and iOS 17 (Package.swift `.macOS(.v14), .iOS(.v17)`; IPHONEOS_DEPLOYMENT_TARGET 17.0).

| Piece | Needs | On macOS 14/15, iOS 17/18 |
|---|---|---|
| Hybrid TLS key exchange | both ends on OS 26+ (measured macOS 27 to macOS 27, step 1; iOS still to measure) | classical X25519/P-256, as today |
| Observing the group (framer, relay) | macOS 10.15 / iOS 13 | works; reports the classical group |
| ML-DSA identity proof | CryptoKit 26 on **both** ends | not offered; P-256 only, as today |
| ML-DSA update signature | CryptoKit 26 on the Mac that installs | Ed25519 + Developer ID only, as today |
| TLS exporter for binding | macOS 10.14 / iOS 12 | works |

Swift-crypto (Apple's open-source package, `_CryptoExtras`) would bring ML-KEM/ML-DSA to 14–18, but
it's a dependency, CLAUDE.md allows none without a decision in docs/BRIEF.md, and it can't change the
TLS key exchange anyway. Not proposed.

## 3. The plan

Six steps. Each ships alone, keeps the compatibility floor (docs/COMPATIBILITY.md: additive only;
anything new goes only to a peer that said it takes it; `SillProtocol.current` stays 1; `sill/1` and
`sill-pair/1` stay offered for good; kinds 19/20 unchanged at `v` 1) and is a pure policy type with
its check and mutants (AGENT-RULES rule 5). Steps 1, 2 and 5 fit 0.8.0. Step 3 is 0.8.0 if there is
room, else 0.8.x. It should ship well before step 4. Step 6 is a later release.

### Step 1: measure what a session negotiates (test only, then the log)

**What, as built (2026-12-20, branch `pqc-measure`).**
(a) `Sources/StreamProtocol/TLSHello.swift`: a pure parser of the first flight each way (the
ClientHello's `supported_groups`, its `key_share` groups and `supported_versions`, the ServerHello's
chosen group, a HelloRetryRequest, each hello's size; records split anywhere), checked by
`Tests/checks/tls-hello` on hand-built hellos, on the hellos captured from this Mac's own TLS and on
5,000 damaged copies, with mutants (a wrong group, a truncated record, a retry, two records, GREASE).
`Scripts/tls-check` (a gate under heavy.sh): a synthetic host on 127.0.0.1 (`SILL_TEST_LOOPBACK=1
SILL_TEST_SOFTWARE_ENCODER=1 SILL_TEST_NO_ROUTER=1 SILL_TEST_NO_SCREEN=1 SILL_TEST_LOCK_IGNORE_MAC=1`,
`--pairing`), a byte relay in front of its home door that parses both hellos and times them, a test
client using `RemoteTLS.options` exactly as the device does, for `sill/1` and `sill-pair/1`, and
`openssl s_client` (OpenSSL 3.6, already on this Mac) offering other groups, so the same host's TLS
meets a classical client too. (`sill-lane/1` does not exist on main.)
(b) `Sources/StreamProtocol/TLSGroupObserver.swift`: a framer right below TLS, on both of the Mac's
doors (Door.observeKeyExchange) and on every TLS connection the device opens (DeviceTLS.observe,
RemoteConnector). It copies each direction until its hello has passed, hands every byte on unchanged,
then `passThroughInput()`/`passThroughOutput()`. It never refuses anything. One line per connection:
the Mac's log (`~/Library/Logs/Sill/Sill.log`) says

    Home door: key exchange X25519MLKEM768 (0x11EC, post-quantum hybrid); offered X25519MLKEM768 X25519 P-256 P-384 P-521, shares X25519MLKEM768 X25519; ClientHello 1471 B, ServerHello 1210 B (127.0.0.1)

and the device's log the same after `home: ` or `remote: `. A connection whose group is not known
says why ("key exchange unknown: a record of type 21, not a handshake" for a refused ALPN, "… the
connection ended before the ServerHello").

**Results on this Mac** (macOS 27.2.1, an M-series Mac, loopback; 2026-12-20):

| | Measured |
|---|---|
| Sill's client (RemoteTLS) to Sill's host, `sill/1` and `sill-pair/1` | 40 of 40: **X25519MLKEM768 at once, no retry**. Offered: GREASE, X25519MLKEM768, X25519, P-256, P-384, P-521; key shares: GREASE, X25519MLKEM768, X25519 |
| The same in-process (`tls-hello`'s live half) | the same, both ALPNs; a refused pin (-9808) still saw the group |
| ClientHello | 1,466–1,471 B as a handshake message (1,471–1,476 B as a record); a classical one from OpenSSL: 241 B (X25519), 274 B (P-256) |
| ServerHello | 1,210 B with the hybrid; 122 B with X25519, 155 B with P-256; 88 B for a HelloRetryRequest |
| Time to ready, Sill's client (median of 20 each) | 6.95 ms `sill-pair/1`, 6.98 ms `sill/1` (the hybrid: there is no classical Apple-to-Apple handshake to compare) |
| The host's first flight after the ClientHello (median of 20, openssl client) | 2.82 ms hybrid, 2.83 ms X25519, 2.82 ms P-256: **no measurable cost** on the server |
| The client's second flight after the server's (openssl) | 0.74 ms hybrid, 0.68 ms X25519 |
| CryptoKit on this Mac (mean of 2,000) | ML-KEM-768 key pair 91 µs, encapsulate 57 µs, decapsulate 61 µs; X25519 agreement 59 µs: at most about 0.2 ms per handshake for both ends together |
| A classical client (openssl offering only X25519, or only P-256) | 20 of 20 each: the host takes X25519 or P-256, no retry: an older device still connects |
| A client that offers the hybrid first but sends only an X25519 share | 20 of 20: the host asks for the hybrid with a **HelloRetryRequest** (one more round trip) |
| A client that offers X25519 first, then the hybrid, with an X25519 share | 20 of 20: X25519, no retry (the host follows the client's order among the shares it got) |
| The observer's cost (in-process, 20 each) | time to ready 6.16 ms without, 6.23 ms with; 32 MB at 132 and 131–134 MB/s |
| The host's own log | 140 lines for 140 connections, each group the wire's |

**Not measured, and why.** iOS's TLS: the agents' Duo simulator could not be used, since its harness
refuses any case that dials a host and the rules allow simulators only through it. Real routes (Wi-Fi,
Direct Wireless, the cable, Tailscale, a forwarded port) and older OSes (macOS 14/15, iOS 17/18): none
here. Each is a step for Noah below; the Mac's log line shows what each device offered, so his Mac's
log alone measures his devices.

**Cost.** None on the wire. The framer copies only the first few KB of each connection.
**An older peer** sees nothing.
**Test on real devices.** Noah's iPhone 15 Pro and iPad mini against his Mac, each route: home Wi-Fi,
Direct Wireless (AWDL), the cable, remote over Tailscale, remote over a forwarded port (the larger
ClientHello through a router). Then any Mac or device still on 14/15 or 17/18, if one exists.
**Expected:** 0x11EC when both ends run OS 26+ (measured macOS to macOS), 0x001D otherwise.

### Step 2: show it

**Built (2026-12-25, branch `pqc-show`), as written here.** `KeyExchange` (Sources/StreamProtocol) is made only from the
two hellos that passed, on each side by itself, so nothing is asked of the other side and nothing is on the wire: the
optional `pqTLS` below was not needed. The Mac's line is under a connected device in Settings › Devices, the device's in
the header of its Settings panel, under how it is connected, and Stats for Nerds has a row with the group's name. What a
classical connection "needs" is read from the hellos too: a device whose hello offered no hybrid needs iOS 26, a Mac that
was offered one and did not take it needs macOS 26, and a side that is new enough is never told that it is not ("Encrypted,
not quantum-safe" alone). README's words wait for a real iPhone or iPad to show it (iOS's own TLS is still not measured).
**Its look (Noah, 2026-12-25, on a mockup of two):** the line plain, in the grey of the lines around it, with Apple's shield
with a checkmark in front, or a plain lock when not quantum-safe; a tap opens a card with a picture of the lattice, what it
means and what was used (ConnectionDetails, ConnectionCard); the same mark, seven points, before Stats for Nerds' row. The
connect screen says nothing, and nothing moves. An iPad's line says "iPadOS 26".

**What.** The group becomes a fact of each connection (`KeyExchange.quantumSafe: Bool?`; nil = unknown).
- Sill for Mac, Settings › Devices, a connected device's details: **"Quantum-safe connection"** or
  **"Encrypted, not quantum-safe: needs iOS 26 or later on ‹device›"** (or "macOS 26 or later on this
  Mac"). Unknown shows nothing.
- The device's Settings panel, its connection section: the same line about the Mac.
- Optional, additive: the device says `pqTLS` in its hello and the Mac in its window list, so each side
  can show what the *other* saw. Not needed if both observe.
**Default.** Shown, no switch: it's a status line, not a choice (AGENT-RULES rule 4 asks for a toggle
where one makes sense; none does here).
**Cost.** None. **An older peer** sees nothing. **Test on real devices:** the words on both sides for a
26+ pair and, if one exists, a pair with an older OS; VoiceOver reads them.
**Words to change after measurement:** README's "an encrypted connection (TLS 1.3)" gains "quantum-safe
when both run macOS 26 and iOS 26 or later", only once step 1 has shown it.

### Step 3: a post-quantum identity beside P-256

**Built (2026-12-25, branch `pqc-identity`).** As written here, with what the work settled:

- **Kind 66**, `identityProof` (57 and 59 had been held; 66 was the lowest nobody ever had). `pqIdentity` in the hello and the
  window list says 1, or 0 on a system without ML-DSA, so an older system says plainly that it is the system.
- **The binding is the TLS exporter**, `sec_protocol_metadata_create_secret`, public since macOS 10.14 and iOS 12. Measured on
  loopback on macOS 27.3: the same 32 bytes at both ends of a session, others on every other session and for every other label.
  A proof passed on by somebody in the middle who holds both P-256 keys does not hold on the second connection.
- **The Secure Enclave holds the key where it can.** SecureEnclave.MLDSA65 works on this Mac (12 ms a signature; software 0.95 ms,
  a check 0.80 ms, in unoptimised code). The key is tried once before it is kept; where the Enclave refuses, or has none, and in a
  store that a restore could carry to another machine (the login keychain of a development build), it is a software seed. Which
  iPhones and iPads have it: still not measured; each says so in its log.
- **When each side sends.** The Mac on a paired device's hello; the device at the first window list, not right after its hello, since
  only the list says that the Mac takes it. Neither waits for the other, and the session waits for neither. A proof goes straight to the
  connection it was made for, never into what waits for a move (SessionLink.sendProof): on the next connection it would be a wrong one.
- **A lost key** (Noah, 2026-12-26: yes to "When a person pairs again and the device's stored newer key can no longer be used, may Sill
  make a new one?"; the rule is `QuantumKeyPolicy`, the same on both sides).
  - *A connection* makes a key only where there never was one, used only once the store gives it back (#140). Any other key it cannot use is
    left as it is and nothing is proved that time; the other side serves it and says that the newer key was not shown.
  - *A pairing a person made* (a code or a QR code; on the device also its tap that pairs over the cable), once it has succeeded, puts a new
    key in the place of one that **cannot be used**: the Secure Enclave refuses it, the record is damaged, or it is gone while a note says
    that there was one. Kept even then: one that works, one of a form this build does not know (a later Sill's), one the store cannot read
    just now.
  - "Refuses" is a signature that fails, not a key that fails to open: measured on macOS 27.3, the Enclave opens a sealed key it cannot use
    and only the signature fails (CryptoTokenKit -3, the same code for every reason). So a refusal is believed only when the same Enclave has
    just made another key and signed with it, and refuses the old one a second time. A busy or locked Enclave refuses everything.
  - The note is the fingerprint of the P-256 key it was made beside: on the Mac an item of its own beside the key, on the device in its
    settings, outside the Keychain. With another P-256 key the side is somebody new whose newer key nobody knows, so the note counts for nothing.
  - What follows: every other Mac that knew the device's old key ends the next session with "This device has a new key since it paired with
    ‹Mac›. Tap it to pair again.", and every other device that knew the Mac's says "‹Mac› has a new key since this iPhone paired. Tap it to
    pair again." Pairing once more clears the pin on both sides, over the cable too. Away from home a tap connects and never pairs, so both
    end there with "Pair it again from Sill’s Settings on the Mac."
  - A Mac's key is not made anew by a pairing over the cable: that one needs nobody at the Mac.
- **A wrong proof** on the Mac ends that one connection (goodbye "removed", with the words "This device has a new key since it paired with
  ‹Mac›. Tap it to pair again."), not the device's others, and the device stays on the list:
  the real one may be connected at the same time. On the device, it is as when a Mac answers with a new P-256 key ("‹Mac› has a new key
  since this iPhone paired. Tap it to pair again."). Without a pin, a wrong proof changes nothing.
- **Shown** where step 2's line is: "Quantum-safe connection and identity" once both hold (these words are new: the plan had none), and
  "‹name› didn’t show its newer key this time" ten seconds into a session whose peer has a pin and sent no proof (Noah, 2026-12-25;
  it was "didn’t prove its new identity", which sounds like a fault where an older Sill can be all it is). The shield in front is
  filled, the lattice's seven points joined and the other side's edge drawn only once the identity is proved. The card also tells an
  older Sill ("has no newer key of its own yet") from a proof still to come ("hasn’t proved its newer key on this connection yet").
- **Not here:** the QR link's `q=`, kind 18's `pqSig`, lanes. None is needed for the rest.

**What.** Each Mac and each device on OS 26+ gets an **ML-DSA-65** key (seed, 32 bytes) in the Keychain
next to its P-256 key, under the same protection (Mac: the data-protection keychain,
`AfterFirstUnlockThisDeviceOnly`, KeychainIdentityStore; device: `WhenUnlockedThisDeviceOnly`, never
synced, never backed up, DeviceIdentity). A software key, like P-256 today; the Secure Enclave versions
are a later option once tested (2.3). ML-DSA-65 because it matches ML-KEM-768's strength and is
smaller than -87. P-256 stays: the session is trusted only if **both** signatures check out (hybrid), so
a flaw in the young ML-DSA can't make things worse than today.

**The proof, every connection.** Each side signs, with ML-DSA-65:
`"sill-pq-identity-v1" ‖ role ("mac"/"device") ‖ exporter ‖ own P-256 fingerprint ‖ peer's P-256 fingerprint`,
where `exporter` = 32 bytes of `sec_protocol_metadata_create_secret(metadata, "EXPORTER-sill-pq-identity-v1", 32)`
of *this* TLS connection. So a proof can't be replayed on another connection, and it ties the new key to
the pinned old one. A new kind (`identityProof`, both ways, JSON `{v:1, alg:"ML-DSA-65", key, sig}`;
the number claimed first in StreamMessage.swift's held list when the work starts: 51 is #506's, 64 #500's).
The device sends it right after its hello, the Mac right after its first window list, each without
waiting for the other, so no round trip is added.

**Who gets it.** The device's hello says `pqIdentity: 1`; the Mac's window list says `pqIdentity: 1`;
each sends kind ‹n› only to a peer that said so, and only on OS 26+. A peer that doesn't say so gets
nothing new and is served as today.

**Pinning, and devices already paired.** The pin is SHA-256 of the ML-DSA public key, a new optional
field in the Mac's trust list (`TrustedDevice`, HostIdentity.swift) and the device's `SavedMac`.
- **Already paired (everyone today): no new pairing.** The first session in which both ends are new
  enough, whose P-256 pins matched, and whose proof checks out pins the ML-DSA key. That session is
  authenticated by the P-256 pins, which are still trustworthy today. That is why this step has to
  ship years before a quantum computer: an enrollment made after P-256 falls could be an attacker's.
  A device or Mac that updates its OS to 26 later enrolls at its next session.
- **New pairings:** the same, in the first session after pairing. Kinds 19 and 20 stay exactly as
  1.0 has them (kind 19 is capped at 4 KB, `StreamMessage.maxPairingPayload`, and a new proof format
  would need `v` 2). Optional, later: the QR link gains `q=<ML-DSA fingerprint>` (PairLink ignores
  unknown parameters), so a device scanning it pins the Mac's ML-DSA key from the screen itself.
- **Once pinned:** a proof that's present but wrong is always refused (the goodbye "removed" path).
  A **missing** proof from a peer that has a pin is logged and shown ("‹Mac› didn't show its newer
  key this time") but not refused until step 6. That keeps an older Sill for Mac, reinstalled by hand, usable.

**Kind 18.** `SignedMacInfo` gains an optional `pqSig` (ML-DSA over the same `info` bytes) once a device
stores or forwards it outside a pinned session; until then it rides the session's proof. Not needed in 0.8.

**Cost.** Per connection, each way: public key 1952 B + signature 3309 B = 5261 B, about 7 KB as base64
JSON (well under `maxClientPayload`, 1 MiB). CPU: an ML-DSA-65 signature and check, expected well under
a millisecond each on Apple silicon (**not measured**: step 3's check times them). No added round trip.
#485's lanes (`sill-lane/1`), if they land: each lane either proves too or carries a token derived from
the main session's exporter. That's decided in whichever of the two lands second.
**An older peer** sees nothing: no `pqIdentity` in its hello or list, so no kind ‹n›; a 1.0 reader skips
unknown kinds anyway.
**Test on real devices.** Enrollment of an already-paired iPhone and iPad without pairing again; a second
connection proving against the pin; a device restored from a backup (no key: pairs again, as today; the same device erased first may get
its P-256 key back and a newer key its Enclave refuses: it pairs again and makes another);
the Mac's trust list after Remove; a Mac on 15 with a device on 26 (nothing sent); the time from dial to
first picture, before and after.

### Step 4: the "require" switch and the never-downgrade rule (later release)

**What.** One switch on the Mac, Settings › Devices, under Require pairing: **"Require Quantum-Safe
Connections"**. Footnote: "Turns away a device unless its connection is protected against future
quantum computers. This Mac and the device both need macOS 26 or iOS 26 or later." When on: a
connection whose observed group isn't hybrid, or whose peer has a pinned ML-DSA key and didn't prove
it, is refused with kind 22 "update"'s `message` (after the hello, as the device gate does), naming
what to update. The device gets the same switch per Mac in its Settings panel (its own refusal: "‹Mac›'s
connection isn't quantum-safe"). A ratchet beside it, on by default: a device that once saw a Mac
quantum-safe *warns* (never refuses) when a later session to it isn't.
**Default.** Off, while Sill supports macOS 14 and iOS 17; it turns away every older device.
Whether it ever becomes on by default is Noah's decision (likely only with a minimum OS of 26).
Needs step 1(b) working: without observing the group, Sill can't require it. It works (step 1).
**Cost.** None. **An older peer** with the switch on: refused with the words above, never served
wrong; with it off: nothing. **Test on real devices:** the refusal's words on an older device, if one
exists; the switch on with a 26+ pair changes nothing.

### Step 5: the update key (Sill for Mac only, independent, can go first)

**Written (2026-12-25, branch `pqc-update-key`, from main, on its own), and inert: no key was made.** The design as built is
docs/one-click-update-plan.md's last section there. Two things differ from the text below. A stop gets no post-quantum file: a stop
only ever refuses, one that does not check out refuses too, and whoever could forge one could delete the genuine one. Nightlies get
none either: their key is GitHub's to use, and a second one held in the same place would guard against nothing the first does not.

**What.** A second release key, **ML-DSA-65**, made by Noah on his Mac (macOS 27.2 has CryptoKit's
MLDSA65) with the signer (Scripts/sign-update.sh `--new-pq-key`), its seed kept like the Ed25519 key:
his login keychain and his own offline copy, never on GitHub. Each release then carries, beside
`Sill.zip.manifest`, a new file **`Sill.zip.manifest-pq`**:

    Sill update pq 1
    manifest-sha256 <SHA-256 of the exact Sill.zip.manifest bytes>
    signed 2026-…Z
    key <8 hex>
    signature <4412 characters of base64: ML-DSA-65 over every byte before this line>

About 4.6 KB with its own cap (8 KB). The manifest's own format stays as it is: its parser refuses
anything past 4 KB and any line after `signature`, so an ML-DSA signature can't go inside it without
breaking every Sill out there. A Sill for Mac that carries an ML-DSA release key and runs on macOS 26+
**requires** a valid `.manifest-pq` for the manifest it read (a missing one is a failure, so it can't be
stripped). On macOS 14/15 it checks Ed25519 and Developer ID as today and logs that the post-quantum
signature couldn't be checked there. The same for the stop file (`Sill.zip.stop-pq`) and for nightlies
(a second nightly key, an ML-DSA seed as a GitHub secret of the `nightly` environment).
**Later:** if Developer ID signatures gain a post-quantum slot, the updater on macOS 27+ checks it too
with `kSecCSUsePostQuantumSignature` (2.4): **not verified** that third-party apps get one.
**Cost.** One more 4.6 KB download per update check. An ML-DSA check takes well under a millisecond.
**An older Sill** never asks for the file. Release order: the first release whose Sill *requires*
`.manifest-pq` must itself have one beside it, and so must every release after it. The signer refuses
to sign without the PQ key once it exists.
**Test.** On Noah's Mac: an update from the release before to the one after, with the file, without
it (refused on 26+), with a damaged one; on a macOS 14/15 Mac if one exists (Ed25519 only, logged).

### Step 6: enforcement and the minimum OS (a later major release)

Once most devices run OS 26+: a missing ML-DSA proof from a pinned peer is refused (step 3's rule
tightened); step 4's switch may default to on; and only with a minimum OS of 26 could Sill drop the
classical-only path. Each of these is Noah's call, and each raises nothing on the wire: older peers
are refused with kind 22, never served wrong.

### Order and size

| Step | Release | Work | Visible change |
|---|---|---|---|
| 1 measure | 0.8.0 | small: a parser, a framer, a gate | log lines only |
| 2 show | 0.8.0 | small | one status line each side |
| 5 update key | 0.8.0 (Mac) | medium: format, signer, Noah makes a key | none (a new file in releases) |
| 3 PQ identity | 0.8.0 or 0.8.x | large: keys, a kind, pins, enrollment, checks | a status line, a log line |
| 4 require switch | 0.9 or later | small once 1–3 exist | a switch, off |
| 6 enforcement | a later major release | Noah's decisions | refusals of older peers |

## 4. What not to do

- **No private API, in any build** (not even DEBUG): `sec_protocol_options_set_pqtls_mode`,
  `…append_tls_key_exchange_group`, `sec_protocol_metadata_get_tls_negotiated_group`, the private
  `SwiftTLSOptions.KeyExchangeGroup`, the private `kSecAttrKeyTypeMLDSA`. App Review refuses non-public API
  (guideline 2.5.1), and they can change in any OS update. The relay and the framer do it publicly.
- **No second encryption layer of Sill's own over the stream**, and no TLS of its own: video at tens
  of Mbit/s through a hand-made layer is slower, and riskier, than waiting for the OS.
- **Don't replace P-256 with ML-DSA**: add beside it (hybrid). ML-DSA is young; P-256 is what every Sill
  out there pins.
- **Don't change kinds 19/20, the pairing link's `v`, the manifest's format, `sill/1` or
  `SillProtocol.current`**: all are in the compatibility floor, and nothing here needs them.
- **Don't say "quantum-safe" anywhere a measurement hasn't shown it**: not from OS versions, not in the
  README, not on the site.
- **No dependency** (swift-crypto, liboqs) without Noah's decision; it wouldn't reach TLS anyway.
- **Don't turn "Require Quantum-Safe Connections" on by default** while macOS 14 and iOS 17 are supported.
- **Don't spend effort on the symmetric parts or hashes** (1.3).
- **Don't make ML-DSA-87 or ML-KEM-1024 the default**: bigger, slower, and stronger than the hybrid
  key exchange they would sit beside.

## 5. What is uncertain

Items 1 to 5 were measured by step 1 on 2026-12-20 (macOS 27.2.1, loopback); the answers follow each.

1. Whether Apple's TLS really offers X25519MLKEM768 by default on OS 26+ (Apple's word, not this SDK's),
   and whether **Sill's** settings keep it (TLS 1.3 only, mutual auth, custom verify, tickets off).
   **Answered for macOS: yes and yes.** Sill's client offers it first with its key share, and Sill's host
   takes it at once (40 of 40 through the gate, both ALPNs, and the check's in-process cases). iOS's
   TLS: **not measured** (no simulator could dial a host); Noah's Mac's log shows it from his devices.
2. Whether an older client (iOS 17/18) or server (macOS 14/15) negotiates hybrid at all (expected: no),
   and whether a 26+ client facing an older server pays a HelloRetryRequest (+1 round trip) or sends both
   key shares up front. **Partly answered.** A 26+ client sends both shares up front (X25519MLKEM768 and
   X25519), so a classical server can take X25519 with no retry. A classical client (OpenSSL offering
   only X25519, or only P-256, as an older device is expected to) still connects to Sill's host, with
   X25519 or P-256 and no retry. A client that lists the hybrid first but sends only an X25519 share gets
   a HelloRetryRequest from Sill's host (one more round trip); Apple's own client never does that. No
   macOS 14/15 or iOS 17/18 was here to run.
3. Whether a framer can sit **below** TLS (step 1(b)); without it, the apps can't see the group, and
   step 4 can't exist. **Answered: yes**, through public API, on both ends, with no change to the session;
   it matched the wire on every connection (40 through the gate, 4 in-process, the host's 140 lines).
4. Whether the ~1.2 KB larger ClientHello trips a router, VPN or carrier middlebox on the remote route.
   **Its size, measured:** 1,466–1,471 B (1,471–1,476 B as a TLS record), against about 250 B for a
   classical one; the ServerHello is 1,210 B against 122 B. A 1,476-byte record is just over one TCP
   segment on Ethernet or Wi-Fi (1,460 B for IPv4, 1,440 B for IPv6, less through a VPN), so it always
   takes two. Whether a middlebox minds: **not measured** (loopback only); Noah's remote routes show it.
5. The handshake's time. Was 12–20 ms on loopback (RemoteTLS.swift, 2026-09-24). **Measured:** 6.95–6.98 ms
   to ready today, with the hybrid already in it. The host's first flight takes 2.82 ms after a hybrid
   ClientHello and 2.83 ms after an X25519 one (no measurable difference); the client's next flight
   0.74 ms against 0.68 ms; CryptoKit's ML-KEM-768 work is about 0.2 ms per handshake for both ends.
   The observer adds 0.07 ms (6.16 against 6.23 ms) and nothing to a 32 MB transfer.
6. Secure Enclave ML-DSA/ML-KEM: which Macs (T2 Intel on macOS 26) and which iPhones and iPads support it.
   **ML-DSA-65: yes on this M-series Mac** (step 3's check, 2026-12-25); the others not measured, and none is needed: the key is then
   a software one.
7. Whether Developer ID code signing will carry a post-quantum signature that the updater can check (2.4).
8. What `tls_ciphersuite_group_ats_fcp_v2_1` (macOS 26.5) changes.
9. When a quantum computer able to do this will exist: nobody knows; public estimates run from about
   ten years to never. "Record now, decrypt later" is why the key exchange matters already.
10. An alternative for macOS 14/iOS 17 that this plan does **not** recommend: a pre-shared key agreed with
    ML-KEM inside a 26+ session and fed to TLS 1.3 through the public `sec_protocol_options_add_pre_shared_key`
    (macOS 10.14, iOS 12). It needs 26+ to make the key in the first place, it's unknown whether Apple's TLS
    1.3 mixes an external PSK with (EC)DHE, and a PSK handshake sends no certificate, which would change
    how Sill knows who is connecting. Listed only so nobody rediscovers it and starts there.

## 6. Questions that are Noah's

1. Which steps go into 0.8.0: suggested 1, 2 and 5, with 3 if there is room.
2. The words of the status line and of the switch (step 2, step 4): suggested as written above.
3. Whether "Require Quantum-Safe Connections" is ever on by default: suggested off until a minimum OS of 26.
4. When a missing ML-DSA proof from an enrolled peer is refused, not just shown (step 6): suggested at the
   next major release after enrollment ships.
5. Making the ML-DSA update key (step 5): his to do on his Mac, like the Ed25519 one on 2026-11-15.
