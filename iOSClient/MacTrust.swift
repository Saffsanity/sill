import Foundation
// In the app StreamProtocol is its own module; the mac-trust check compiles this file together with StreamProtocol's
// sources as one module, where there is nothing to import.
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// What this device does for the Mac at the other end: one rule for everything that gives something of this device's
/// away, or that a Mac could make it do (docs/COMPATIBILITY.md, "What a device does for a Mac it has not verified").
///
/// A Mac says of itself that the session is paired (kind 16's `sessionPaired`), and any computer that speaks Sill's
/// messages can say so. So its word decides nothing here. What decides is this device's own record: the key the session's
/// connection showed in its TLS handshake is the key of a Mac this device paired with (`proven`). A handshake completes
/// only for whoever holds that key, and the key was taken only from a pairing the Mac proved itself in (its QR code, its
/// code, or the USB cable).
///
/// Three things follow, each for every feature at once:
/// 1. The doors. What may go out to a Mac that is not proven, and what of its messages is heard, by message kind
///    (`out`, `into`; SessionLink refuses at the one place everything goes out of, StreamClient where everything comes
///    in). Both lists name every kind there is, with no default: a kind added later does not compile until it is placed.
/// 2. The Mac's word. Its kind 16 is read as an unpaired session's (`heard`), so every row says "Pair…" by itself, no
///    camera or microphone starts, no folder is listed.
/// 3. The camera and the microphone go to the Mac the person turned them on for, and to no other (`SharedWith`).
///
/// Pure (Foundation and StreamProtocol), checked with swiftc against a Mac that lies (Tests/checks/mac-trust).
enum MacTrust {
    // MARK: Which Mac it is

    /// A Mac this device paired with, as its record has it (SavedMac): its Mac ID, the key pinned at the pairing (its
    /// fingerprint, 32 bytes; nil when the record's cannot be read), and whether that Mac has removed this device since.
    struct Paired: Equatable {
        let macID: String
        let key: Data?
        let revoked: Bool
    }

    /// The paired Mac this session is with, by its Mac ID: the one whose key the session's connection showed in its
    /// handshake (`connectionKey`, RemoteTLS.peerFingerprint; nil on a plain connection, which shows none). Nil for any
    /// other: a Mac never paired with, one forgotten since, one that removed this device (until they pair again), one that
    /// only says it is paired or shows another Mac's kind 18.
    static func proven(connectionKey: Data?, paired: [Paired]) -> String? {
        guard let key = connectionKey, key.count == 32 else { return nil }
        return paired.first { !$0.revoked && $0.key == key }?.macID
    }

    // MARK: The doors

    /// Who a message kind may pass one of this device's two doors with.
    enum Door: Equatable {
        /// Any Mac the person connected to.
        case any
        /// A proven Mac alone.
        case proven
        /// None: a kind that does not go this way on a session.
        case never
    }

    /// What goes out to a Mac.
    static func out(_ kind: StreamMessageKind) -> Door {
        switch kind {
        // The person's own hand on that Mac's picture: what they pick, press, type, draw and set there, on a
        // controller too, and a correction of what they typed.
        case .selectSource, .launchApp, .bringToDesktop, .nextDisplay, .windowCommand, .input, .pen, .touches, .gesture, .gamepad,
             .dictatedBreak, .fetchMenu, .pressMenuItem, .changeSettings, .pairingWanted:
            return .any
        // What the session itself needs: who this device is (its version and model, never its name), the size it
        // shows the picture at, whether it keeps up, a picture that has to start again, the Mac's own figures, whether its text fields bring up the keyboard here, a
        // Connection Test's steps and padding (figures alone: ConnectionTest.Report has no name), and, for the Apps list sorted by one, a date of its apps;
        // and whether it takes the picture and the sound now.
        case .hello, .viewport, .ping, .clientStats, .keyframeRequest, .macStats, .textFocus, .connectionTest, .appDates, .deviceTakes:
            return .any
        // Text or an image only from the person's tap on Paste. The subscription goes to a proven Mac alone
        // (StreamClient.updateClipboardSubscription), since its copies are heard from no other (`into`).
        case .clipboard:
            return .any
        // The proof of this device's post-quantum identity, which names it (SessionLink.sendProof). And a key the Mac does
        // itself: it takes one from no device it is not paired with, and what goes with one (a shortcut's identifier, a folder,
        // an address) was kept here for the person's own Mac.
        case .identityProof, .macKey:
            return .proven
        // This device's own: the password it keeps for its Mac, its camera and microphone, its files and folder.
        case .unlockTyping, .camera, .microphone, .fileTransfer, .fileChunk:
            return .proven
        // Pairing has a connection of its own; the rest only a Mac sends.
        case .pairRequest, .pairResult, .parameterSets, .frame, .windowList, .thumbnail, .appIcon, .appList, .pong, .tick,
             .cursorShape, .cursorKind, .hostSettings, .macInfo, .goodbye, .macMenu, .macPointer, .audio, .unknown:
            return .never
        }
    }

    /// What of a Mac's messages is heard.
    static func into(_ kind: StreamMessageKind) -> Door {
        switch kind {
        // The picture, its sound, its pointer and what the switcher and the menus show: shown, played, never kept.
        case .parameterSets, .frame, .audio, .windowList, .thumbnail, .appIcon, .appList, .appDates, .cursorShape, .cursorKind,
             .macPointer, .macMenu, .macStats, .textFocus, .connectionTest, .pong, .tick:
            return .any
        // The proof of its post-quantum identity: it can come before the main thread has said which Mac this is, so it is
        // judged there, after that (StreamClient+QuantumIdentity: nothing is pinned or ended but for a paired Mac).
        case .identityProof:
            return .any
        // Its settings (read through `heard`), who it says it is (believed only when the connection's own key signed
        // it), its goodbye, and its answers about this device's controllers and dictated line breaks.
        case .hostSettings, .macInfo, .goodbye, .gamepad, .dictatedBreak:
            return .any
        // What it copied, which would replace this device's clipboard; files, and the Sill Folder's steps; what it
        // wants of the camera; what became of the password.
        case .clipboard, .fileTransfer, .fileChunk, .camera, .unlockTyping:
            return .proven
        // The answers to those keys: the names of the person's shortcuts, which only their own Mac has.
        case .macKey:
            return .proven
        // Pairing has a connection of its own; the rest only a device sends.
        case .pairRequest, .pairResult, .deviceTakes, .selectSource, .launchApp, .bringToDesktop, .nextDisplay, .windowCommand, .input,
             .pen, .touches, .gesture, .fetchMenu, .pressMenuItem, .changeSettings, .pairingWanted, .hello, .viewport, .ping,
             .clientStats, .keyframeRequest, .microphone, .unknown:
            return .never
        }
    }

    /// Whether a message whose first byte is `first` (its kind) may go to a Mac that is `proven` or not.
    static func sends(_ first: UInt8?, proven: Bool) -> Bool {
        guard let first, let kind = StreamMessageKind(rawValue: first) else { return false }
        return passes(out(kind), proven: proven)
    }

    /// Whether a Mac's message of `kind` is heard (`proven` asked only where it decides: a frame comes 120 times a second).
    static func hears(_ kind: StreamMessageKind, proven: @autoclosure () -> Bool) -> Bool { passes(into(kind), proven: proven()) }

    private static func passes(_ door: Door, proven: @autoclosure () -> Bool) -> Bool {
        switch door {
        case .any: return true
        case .proven: return proven()
        case .never: return false
        }
    }

    // MARK: The Mac's word

    /// The Mac's kind 16 as this device acts on it and shows it: from a Mac that is not proven, an unpaired session's,
    /// whatever it says. A Mac from before `sessionPaired` said nothing (nil), which no feature reads as paired: left nil,
    /// so Direct Wireless stays as it is with such a Mac. Everything else in it is the picture's and stays.
    static func heard(_ state: HostSettingsState, proven: Bool) -> HostSettingsState {
        guard !proven else { return state }
        var s = state
        if s.sessionPaired != nil { s.sessionPaired = false }
        s.camera = CameraState(state: CameraState.unpaired)
        s.microphone = MicrophoneState(state: MicrophoneState.unpaired)
        return s
    }

    /// The camera's and the microphone's word before a Mac's first kind 16: nothing yet from a proven Mac, `unpaired` from
    /// any other, so neither is ever offered to it.
    static func firstCamera(proven: Bool) -> CameraState? { proven ? nil : CameraState(state: CameraState.unpaired) }
    static func firstMicrophone(proven: Bool) -> MicrophoneState? { proven ? nil : MicrophoneState(state: MicrophoneState.unpaired) }
}

/// The Mac Share Camera, or Share Microphone, is on for: the one the person turned it on with, by the key its connection
/// showed, never by a name (the security review of 0.7.1's test build: a switch left on for a call at one Mac was on for
/// the next Mac this device met). It goes off when a session starts with another Mac; the same Mac again (a reconnect, a
/// move between the cable, Wi-Fi and away) keeps it. With several of Sill's windows, a session of another window with the
/// Mac it is on for keeps it on there, and it reads off in this one (`isFor`): one camera, one Mac at a time.
///
/// Kept in memory alone, as the switches themselves are for one launch.
struct SharedWith: Equatable {
    /// The Mac's key; nil while off, or turned on with no Mac at the other end (then for none).
    private(set) var key: Data?

    init() {}

    /// The person turned the switch on, or off, with the Mac of `key` at the other end.
    mutating func turned(on: Bool, with key: Data?) { self.key = on ? key : nil }

    /// Whether it is on for the Mac of `key`.
    func isFor(_ key: Data?) -> Bool { key != nil && self.key == key }

    /// A session started with the Mac of `started` (nil: a plain connection, which shows no key); `live`: the keys of the
    /// Macs Sill's other windows are with now. True when the switch goes off.
    mutating func sessionStarted(with started: Data?, live: [Data]) -> Bool {
        guard let key, key != started, !live.contains(key) else { return false }
        self.key = nil
        return true
    }
}
