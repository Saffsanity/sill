import Foundation
import StreamProtocol

/// Pairing over the USB cable: this Mac asks on its own screen, "Allow “Den” to pair with this Mac?", and only Allow
/// pairs (Noah, 2026-12-27). Settings › Devices' "Pair over the USB cable without asking", off unless turned on, brings
/// pairing by itself back, and everything is then the ask rule's as it was (DoorPolicy.ask, unchanged).
///
/// This is the rule in front of the ask rule, the questions waiting for an answer, the words, and how the switch is
/// stored. Pure (Foundation, StreamProtocol's wire values; `now` is passed in), checked on its own in
/// Tests/checks/cable-ask. RemoteAccess owns the questions on the main actor; CableAskWindow shows the first.
package enum CableAsk {
    /// What an ask at the home door meets before the ask rule.
    enum Judgement: Equatable {
        /// The ask rule decides (DoorPolicy.ask). `cable`: its step 2, pairing now, may count the cable.
        case rule(cable: Bool)
        /// This Mac asks its person.
        case question
        /// Its person clicked Don't Allow, and this device has not been plugged in again since; `pause`: the third time in
        /// ten minutes, so not for ten more either.
        case declined(pause: Bool)
        /// The device asked by itself as it was plugged in, and there is nothing to ask about: answered `closed`, with no
        /// window, no line in the menu and no pairing.
        case nothing
    }

    /// - `onCable`: this Mac's rule and the device's claim both say the cable, and no other key of that iPhone or iPad is
    ///   paired or asked about now (DoorPolicy's step 2, with CableQuestions.otherKey).
    /// - `byItself`: the switch.
    /// - `keyPaired`: this very key is on the trust list: a device that lost its saved Macs is answered as before.
    /// - `canAsk`: something here can show the question (Sill.app; never SillHost, which has its code instead).
    /// - `plugged`: the ask came with no tap (`PairRequest.plugged`).
    static func judge(onCable: Bool, byItself: Bool, keyPaired: Bool, canAsk: Bool, plugged: Bool,
                      refusal: CableQuestions.Refusal?) -> Judgement {
        if plugged, !onCable { return .nothing }
        if onCable, keyPaired { return .rule(cable: true) }
        if plugged, byItself || !canAsk { return .nothing }
        guard onCable, !byItself, canAsk else { return .rule(cable: byItself || keyPaired) }
        switch refusal {
        case .thisPlugIn?: return .declined(pause: false)
        case .pause?: return .declined(pause: true)
        case nil: return .question
        }
    }

    /// Kind 20 while the question waits. To a device that keeps its connection open for the answer (`waits`): `asking`, or
    /// `locked` while this Mac is, each with `waiting`, and another follows. To a device from before, once: `asking` with
    /// words it shows as they are, or the `locked` it knows; it taps again after Allow.
    static func waiting(unlocked: Bool, waits: Bool, mac: String) -> PairResult {
        if waits { return PairResult(ok: false, reason: unlocked ? PairResult.asking : PairResult.locked, waiting: true) }
        return unlocked ? PairResult(ok: false, reason: PairResult.asking, message: Words.clickAllow(mac: mac))
                        : PairResult(ok: false, reason: PairResult.locked)
    }

    /// Kind 20 after Don't Allow: `declined`, with words for a device that does not know it. `retryAfter` only for a pause.
    static func declined(pause: Bool, mac: String, kind: String) -> PairResult {
        PairResult(ok: false, reason: PairResult.declined, retryAfter: pause ? CableQuestions.pauseFor : nil,
                   message: Words.declined(mac: mac, kind: kind, pause: pause))
    }

    /// The question comes up by itself, perhaps under the pointer: a click that was already on its way answers nothing.
    package static let clicksAfter: Double = 0.5
    package static func takesClick(shownFor seconds: Double) -> Bool { seconds >= clicksAfter }

    // MARK: Words

    /// What a person reads. `kind`: "iPhone" or "iPad", as the cable says it, never as the device does.
    package enum Words {
        package static let title = String(localized: "Pair over the USB Cable")
        /// `asker`: the name the device gives itself, in quotes (DeviceNames.asker); nil for none.
        package static func question(asker: String?, kind: String) -> String {
            // Two whole sentences, for the language tables.
            guard let asker else { return String(localized: "Allow this \(kind) to pair with this Mac?") }
            return String(localized: "Allow \(asker) to pair with this Mac?")
        }
        package static func about(kind: String) -> String {
            String(localized: "This \(kind) is plugged in with a USB cable. Once paired, it can see and control this Mac, over Wi\u{2011}Fi and nearby from now on too.")
        }
        package static func unsure(kind: String) -> String { String(localized: "Don\u{2019}t know this \(kind)? Click Don\u{2019}t Allow.") }
        package static let allow = String(localized: "Allow")
        package static let dontAllow = String(localized: "Don\u{2019}t Allow")
        /// The keychain did not keep the pairing; the question stays.
        package static func notSaved(kind: String, reason: String) -> String {
            String(localized: "This \(kind) isn\u{2019}t paired: Sill couldn\u{2019}t update the keychain (\(reason)). Try again.")
        }
        /// Under "‹device› Wants to Pair" in the menu.
        package static let menuLine = String(localized: "Click to answer.")

        package static let toggle = String(localized: "Pair over the USB cable without asking")
        package static func footnote(byItself: Bool) -> String {
            byItself ? String(localized: "While this Mac is unlocked, an iPhone or iPad that\u{2019}s plugged in pairs by itself once this Mac is tapped in Sill on it, and can see and control this Mac from then on.")
                     : String(localized: "When an iPhone or iPad with Sill open is plugged in, this Mac asks you before it pairs.")
        }
        /// Under Require pairing.
        package static func requirePairing(byItself: Bool) -> String {
            byItself ? String(localized: "Each iPhone or iPad pairs once: over the USB cable by itself, or on Wi\u{2011}Fi with a code this Mac shows when the device asks. Everything devices send and receive is encrypted.")
                     : String(localized: "Each iPhone or iPad pairs once: over the USB cable when you click Allow on this Mac, or on Wi\u{2011}Fi with a code this Mac shows when the device asks. Everything devices send and receive is encrypted.")
        }
        /// The switch's change that the keychain did not keep.
        package static func switchNotSaved(wanted: Bool, reason: String) -> String {
            wanted ? String(localized: "This Mac still asks: Sill couldn\u{2019}t update the keychain (\(reason)). Try again.")
                   : String(localized: "This Mac asks until Sill quits: Sill couldn\u{2019}t update the keychain (\(reason)). Try again.")
        }

        /// Shown word for word by a device from before the question.
        static func clickAllow(mac: String) -> String { "Click Allow on \(mac), then tap \(mac) again." }
        static func declined(mac: String, kind: String, pause: Bool) -> String {
            pause ? "\(mac) didn\u{2019}t allow this \(kind). It can ask again in a few minutes."
                  : "\(mac) didn\u{2019}t allow this \(kind). To ask again, unplug it and plug it back in."
        }
    }

    // MARK: The switch as stored

    /// The switch's record in the identity store: "1." and this Mac's own signature for on; anything else, a missing
    /// record included, is off, and this Mac asks. As Require pairing's (RequirePairingValue), whose signed state is the
    /// one that asks for less.
    enum Record {
        static let off = Data("0".utf8)
        static func message(macID: String) -> Data { Data("sill-cable-pairs-by-itself-v1\n\(macID)".utf8) }
        /// Nil when the key could not sign, and then nothing is saved.
        static func encode(byItself: Bool, macID: String, sign: (Data) -> Data?) -> Data? {
            guard byItself else { return off }
            guard let signature = sign(message(macID: macID)), !signature.isEmpty else { return nil }
            return Data("1.\(Base64URL.encode(signature))".utf8)
        }
        static func decode(_ data: Data?, macID: String, verify: (_ message: Data, _ signature: Data) -> Bool) -> Bool {
            guard let data, let text = String(data: data, encoding: .utf8), text.hasPrefix("1."),
                  let signature = Base64URL.decode(String(text.dropFirst(2))), !signature.isEmpty else { return false }
            return verify(message(macID: macID), signature)
        }
    }

    // MARK: Test hook

    /// TEST ONLY: SILL_TEST_CABLE_ANSWER=allow:<s>|deny:<s>|none on a --synthetic SillHost, which has no window: its
    /// questions are printed and answered so, `s` seconds later, or never. Anything else is nil: no question at all.
    package enum TestAnswer: Equatable { case answer(allow: Bool, after: Double), never }
    package static func testAnswer(synthetic: Bool, environment: [String: String]) -> TestAnswer? {
        guard synthetic, let text = environment["SILL_TEST_CABLE_ANSWER"] else { return nil }
        if text == "none" { return .never }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, ["allow", "deny"].contains(parts[0]), let s = Double(parts[1]), s.isFinite, s >= 0 else { return nil }
        return .answer(allow: parts[0] == "allow", after: s)
    }
}

/// The questions waiting for this Mac's person, one per iPhone or iPad, the first one shown, and what was refused. A
/// question leaves by its answer, when its device is unplugged, or when its device says it no longer needs one; nothing
/// is paired by time passing.
struct CableQuestions {
    struct Question: Equatable {
        let id: Int
        /// CableLink.deviceID: the iPhone or iPad itself.
        let device: String
        /// Which plug-in of it (CableLink.Ancestry.session).
        let session: UInt64?
        /// The key that asked, and that Allow pairs.
        let key: Data
        fileprivate var missed = 0
    }

    enum Refusal: Equatable { case thisPlugIn, pause }

    /// Don't Allow this often within `refusalSpan` and this Mac stops asking about that device for `pauseFor`.
    static let refusalsForPause = 3
    static let refusalSpan: Double = 600
    static let pauseFor: Double = 600
    /// Looks at the cable, one every `lookEvery` seconds while a question waits, that must miss it before it is out.
    static let missesForUnplugged = 2
    static let lookEvery: Double = 2

    private(set) var waiting: [Question] = []
    private var lastID = 0
    private struct Refused { var session: UInt64?; var at: [Double]; var pausedUntil: Double = 0 }
    private var refused: [String: Refused] = [:]

    var first: Question? { waiting.first }

    /// The question for this device: the one that is up already for the same key, else a new one behind any other. Nil when
    /// another key of the same device is being asked about.
    mutating func ask(device: String, session: UInt64?, key: Data) -> (id: Int, new: Bool)? {
        if let up = waiting.first(where: { $0.device == device }) { return up.key == key ? (up.id, false) : nil }
        lastID += 1
        waiting.append(Question(id: lastID, device: device, session: session, key: key))
        return (lastID, true)
    }

    /// Another key of this device is being asked about: this one gets the code, as beside a paired one.
    func otherKey(device: String, key: Data) -> Bool { waiting.contains { $0.device == device && $0.key != key } }

    /// The answer to question `id`; nil when it is no longer up. Allow forgets what was refused.
    mutating func answer(_ id: Int, allow: Bool, now: Double) -> Question? {
        guard let i = waiting.firstIndex(where: { $0.id == id }) else { return nil }
        let q = waiting.remove(at: i)
        if allow { refused[q.device] = nil; return q }
        var r = refused[q.device] ?? Refused(session: nil, at: [])
        r.session = q.session
        r.at = r.at.filter { now - $0 < Self.refusalSpan } + [now]
        if r.at.count >= Self.refusalsForPause { r.pausedUntil = now + Self.pauseFor; r.at = [] }
        refused[q.device] = r
        return q
    }

    /// Whether this device may not be asked about now: refused in this same plug-in, or paused. A plug-in macOS gave no
    /// number for counts as the same one.
    func refusal(device: String, session: UInt64?, now: Double) -> Refusal? {
        guard let r = refused[device] else { return nil }
        if now < r.pausedUntil { return .pause }
        return r.session == nil || session == nil || r.session == session ? .thisPlugIn : nil
    }

    /// The device that asked with `key` no longer needs it.
    mutating func withdraw(key: Data) -> Question? {
        guard let i = waiting.firstIndex(where: { $0.key == key }) else { return nil }
        return waiting.remove(at: i)
    }

    /// One look at the cables: `pluggedIn` says whether a question's device is still there. The questions whose device is
    /// gone, which leave.
    mutating func look(_ pluggedIn: (Question) -> Bool) -> [Question] {
        for i in waiting.indices { waiting[i].missed = pluggedIn(waiting[i]) ? 0 : waiting[i].missed + 1 }
        let gone = waiting.filter { $0.missed >= Self.missesForUnplugged }
        waiting.removeAll { $0.missed >= Self.missesForUnplugged }
        return gone
    }
}
