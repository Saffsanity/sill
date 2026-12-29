import Foundation

/// Wire format shared by the Mac host and the iOS client.
/// Header (14 bytes, big endian): kind(1) timestamp(8, Double) isKeyframe(1) payloadLength(4)
public enum StreamMessageKind: UInt8 {
    // Host → client: video
    case parameterSets = 0   // payload: ParameterSets.encoded()
    case frame = 1           // payload: one HEVC access unit, length-prefixed NALs (hvcC style)
    // Host → client: window switcher catalog (see Switcher.swift)
    case windowList = 2      // JSON WindowList; sent on connect and whenever windows or the active source change
    case thumbnail = 3       // ImageBlob: windowID(4) + JPEG, refreshed every second or two per window
    case appIcon = 4         // ImageBlob: bundleID + PNG, once per app
    case appList = 5         // JSON [AppInfo]: installed apps for the drawer's "All apps"
    // Client → host
    case selectSource = 6    // JSON StreamSource: what to stream
    case launchApp = 7       // JSON LaunchApp: open an installed app; its first window gets selected
    case input = 8           // JSON InputEvent: pointer, scroll, text or key aimed at the streamed source (see Input.swift)
    case viewport = 9        // JSON Viewport: the client's stream panel size and wanted scale (see Viewport.swift)
    case ping = 10           // client → host: 8 bytes, client clock (Double, BE) — echoed back as pong for RTT
    case pong = 11           // host → client: the ping payload, unchanged
    case clientStats = 12    // client → host: JSON ClientStats once a second, so the host log shows the far end
    case tick = 13           // host → client, empty: keeps the device's Wi-Fi radio out of power save while a
                             // session is live (an idle downlink dozes and every next packet waits up to ~300 ms)
    case cursorShape = 14    // host → client: CursorShapeBlob, the Mac's current cursor image, whenever it changes
    case windowCommand = 15  // client → host: JSON WindowCommand — close, minimize or full-screen a window (the bar's long-press menu)
    case hostSettings = 16   // host → client: JSON HostSettingsState (see HostSettings.swift) — the settings as the Mac's menu
                             // shows them and what this host allows; on connect (right after the window list), whenever it
                             // changes, and with `answering` set as the reply to one device's changeSettings
    case changeSettings = 17 // client → host: JSON HostSettingsChange — only the fields one control changed, plus a token.
                             // No ack kind, no "send me the state" kind, no version check for settings (a kind 16 on the
                             // connection says the host has them): the answer is a hostSettings sent to that device alone
    // Remote access (Remote.swift, Pairing.swift). Older readers map all five to `.unknown` and skip them.
    case macInfo = 18        // host → device: JSON SignedMacInfo — who this Mac is and how to reach it from afar, signed
                             // with its identity key. In the catalog right after kind 16, on both doors, and again whenever
                             // it changes. Only from a host with an identity (Sill.app always; SillHost with --remote)
    case pairRequest = 19    // device → host: JSON PairRequest — the one message of a pairing connection (ALPN sill-pair/1),
                             // at most `maxPairingPayload` bytes, within 10 s of the connection
    case pairResult = 20     // host → device: JSON PairResult — the answer to 19; the host then closes the connection
    case pairingWanted = 21  // device → host, empty payload: "show your pairing code" (Pair This iPad…). Home door only,
                             // from this Mac's own networks, at most once per 30 s per connection; ignored elsewhere
    case goodbye = 22        // host → device: JSON Goodbye — why the host is about to close this session, and
                             // what the device should do then (a message to show, whether to reconnect)
    // Compatibility (Compatibility.swift). Older hosts map it to `.unknown` and skip it.
    case hello = 23          // device → host: JSON Hello — who the device is (its version, build, protocol and
                             // name). The first message of every session connection, before anything else, so a
                             // host can judge the device before it sends anything (DeviceGate). Never on a
                             // pairing connection
    // The Mac's menus (MacMenu.swift): 24, 25 and 27, around the pointer's 26. Older readers map all three
    // to `.unknown` and skip them.
    case macMenu = 24        // host → device: JSON MacMenu — the streamed app's menu bar (the Desktop's: the frontmost
                             // app's), to a device that asked for it with a kind 27 without an id: its top level then, and
                             // again whenever the app or its titles change. With `answering` set: the reply to one of
                             // that device's kind 27s (one menu's items) or kind 25s
    case pressMenuItem = 25  // device → host: JSON PressMenuItem — choose one item, by the id and title the device was
                             // shown in that tree version. Answered to that device alone (a kind 24 with `pressed`)
    // The Mac's pointer (Pointer.swift), between the menus' kinds: 24 and 25 were the menus', whose third kind is
    // 27. Older readers map it to `.unknown` and skip it.
    case macPointer = 26     // host → device: JSON MacPointer — where the Mac's pointer is while this device is not the
                             // one moving it (the Mac's own mouse, or another device). Only when it changed, at most once
                             // per sample per device: each 30 ms tick, and at the stream's frame rate while it moves
    case fetchMenu = 27      // device → host: JSON FetchMenu — one menu's current items, asked when the device opens it,
                             // with the title it showed for that menu; without an id, the top level, and a request for
                             // every later one on this connection. Answered to that device alone, from a read of at
                             // most 1 s ago
    // Trackpad gestures (Gesture.swift), after the menus' 24, 25 and 27. Older hosts map it to `.unknown` and
    // skip it.
    case gesture = 28        // device → host: JSON TrackpadGesture — a three- or four-finger gesture the device
                             // recognized, which the Mac turns into its own shortcut (Mission Control, a Space,
                             // Apps…). Only to a host whose window list says `gestures` 1 or more
    // The clipboard (Clipboard.swift, ClipboardPolicy.swift), after the gesture's 28: 29, 30 and 31 are the Mac
    // client's side streams (pull request #66, which shares this number and shape). Older readers map it to
    // `.unknown` and skip it.
    case clipboard = 32      // both ways: JSON Clipboard. Device → host: any kind 32 subscribes the connection to
                             // the Mac's copies (an empty one at connect, while the device's Share Clipboard is
                             // on), its text becomes the Mac's clipboard, and `stop` ends the subscription; only
                             // to a host whose window list says `clipboard` 1 or more. Host → device: text copied
                             // on the Mac (or sent by another device), only to a connection that subscribed
    case fileChunk = 34      // either way: FileChunk (Files.swift) — a part of one file of an accepted transfer,
                             // #66's layout byte for byte (kept from #189). Only within a transfer kind 49 offered
                             // and its receiver accepted: device → host only to a host whose list says `files` 1 or
                             // more, host → device only to a device whose hello says `files`
    // The Mac's sound (Audio.swift), after the menus' 24, 25 and 27, the pointer's 26 and the trackpad gesture's 28,
    // and after 29–42, which PR #66 (Sill Viewer, with #72 and #73) and #78 (the clipboard's 32) take. Older readers
    // map it to `.unknown` and skip it.
    case audio = 43          // host → device: AudioMessage — the sound of what streams: a format (JSON AudioFormat),
                             // then packets (binary AudioPackets). Only to a device whose hello lists the codec
                             // (Hello.audio), and only while Send Audio is on
    // The picture's recovery (issue #101), after the numbers open pull requests hold (29 to 31 and 33
    // to 43). Older hosts map it to `.unknown` and skip it: the device's picture then waits for the
    // stream's next keyframe, as it always did.
    case keyframeRequest = 44 // device → host, empty payload: this device's picture was interrupted (its display
                             // layer failed, or iOS stopped it while Sill was away) and waits for a keyframe,
                             // which a still window never sends by itself. The host asks its encoder for one
                             // (every device gets it, as when a device joins); never a pick of the source again.
                             // From the device once per interruption while its keyframe is due, again when it
                             // has not come in 4 s (or four round trips), 2 s apart at least (KeyframeRecovery);
                             // at most one a second per connection on the host
    // Stats for Nerds (MacStats.swift, docs/stats-plan.md), 58 as claimed in the list below, written here out of order
    // (beside the picture's recovery it reports on, away from where the other claims add theirs). Older readers map it
    // to `.unknown` and skip it.
    case macStats = 58       // both ways, as the clipboard's 32: device → host a JSON StatsAsk (`{}` subscribes the
                             // connection while the device's Stats for Nerds switch is on, `{"stop":true}` ends it),
                             // only to a host whose window list says `stats` 1 or more; host → device a JSON MacStats
                             // (the Mac's last second: encoder, capture, encode time), at most once a second, only to a
                             // connection whose hello said `stats` 1 or more and that subscribed with no stop since
    // Connection Test (ConnectionTestWire.swift, docs/connection-test-plan.md), 62: the lowest number free in the claims of
    // 2026-12-23 (59 is held). Older readers map it to `.unknown` and skip it.
    case connectionTest = 62 // both ways, its type in the first byte: 1 a device's step (JSON Ask), 2 the host's answer
                             // (JSON Answer), 3 padding for the speeds, only within such a step. Only to a host whose
                             // window list, or a device whose hello, says `connectionTest` 1 or more; only while a person
                             // runs the test. Never a person (DisplayWake)
    // Apple Pencil pressure and tilt (Pen.swift; issue #81), after the sound's 43 and the picture's recovery's 44.
    // Older hosts map it to `.unknown` and skip it.
    case pen = 45            // device → host: JSON PenInput — an Apple Pencil on the stream as a pen: one phase of a
                             // stroke with its samples (position, pressure, tilt), which the Mac posts as the mouse
                             // events of kind 8 carrying a tablet pen's fields. Only to a host whose window list says
                             // `pencil` 1 or more; any other host gets the Pencil as kind 8
    // The device's camera as a camera on the Mac (Camera.swift, docs/camera-plan.md; #193's number, held for it
    // since). Older readers map it to `.unknown` and skip it.
    case camera = 46         // both ways: CameraMessage. Device → host: type 1 (JSON CameraFormat: the offer, a
                             // pause, an epoch's format) and type 2 (binary CameraFrame: one HEVC access unit,
                             // the header's timestamp its capture time and isKeyframe its flag), only to a host
                             // whose window list says `camera` 1 or more, frames only while kind 16's `camera`
                             // says `inUse`. Host → device: type 3 (JSON CameraDemand: size, rate, a keyframe),
                             // only to a device whose hello says `camera` 1 or more. Never a person (DisplayWake)
    // The Desktop's displays (DesktopDisplays.swift, issue #91), after the pen's 45 and the camera's 46. Older hosts
    // map it to `.unknown` and skip it. In the compatibility floor since both apps' 0.6.2, with the window list's
    // `desktopDisplays`, `desktopDisplay` and `desktopDisplayNames`.
    case nextDisplay = 47    // device → host, empty payload: the Desktop button tapped while the Desktop
                             // (with `{"stop":"virtual"}`, only to a host whose window list says `desktopByName`: the
                             // Virtual Desktop itself, whatever streams: DesktopDisplays.ask). Empty: while the Desktop
                             // streams, so the Desktop moves to the Mac's next stop (DesktopDisplays: the
                             // main display first, then each display to its right, wrapping). Only to a host
                             // whose window list says `desktopDisplays` 2 or more, or `desktopReturns`: then, a window
                             // streaming or not, the Mac goes back from an app in its full screen to the desktop it
                             // was picked from, and the Desktop shows (the host's DesktopReturn); else ignored unless the Desktop
                             // streams, refused while the Mac is locked. A person at the device (DisplayWake).
                             // `{"number": n}` is kept for PR #296's list
    // A hovering Pencil's pointer over an app's own cursor (Viewport.swift's CursorKind). 50, not the 46 it was
    // written with: 46 is held for the camera, 48 for the microphone and 49 for files (2026-11-18, the plans'
    // overview, §1.1).
    case cursorKind = 50     // host → client: JSON CursorKind — whether the cursor of the kind 14 that follows it is one
                             // of macOS's standard ones or an app's own (a brush outline). Older devices skip it
    // Unlocking a locked Mac with a device's Face ID or Touch ID (UnlockTyping.swift,
    // docs/unlock-biometric-plan.md), the first of 51–59. Older readers map it to `.unknown` and skip it.
    case unlockTyping = 51   // both ways: device → host JSON UnlockRequest, the Mac's password, which the Mac
                             // types at its own lock screen only if its own fresh reading says this session's
                             // screen is locked at that moment; host → device JSON UnlockAnswer. Only to a
                             // host whose window list says `unlockTyping` 1 or more, on a paired session
    // The numbers held for work being built (2026-11-18), so that no two branches take one. None is a case
    // here yet: this build maps each to `.unknown` and skips it, and each joins the compatibility floor once
    // a public build carries it. A number becomes a case only in the work named for it, which takes its line
    // out of this list as it adds the case; a new claim adds its line here first, and in the registry
    // (Tests/checks/wire-registry/registry.tsv), which is what is checked: this list is for the reader.
    //   29–31, 33, 35–42  pull request #66 (Sill Viewer, with #72 and #73). #158 writes 33 too
    //                     (`editableFocus`): for #158 and #66 to settle
    //   52, 53    pull request #486 (the Mac's menu bar items)
    //   57        native touch (`touches`, a case below; 51: unlockTyping, above; 54: bringToDesktop, 55: gamepad and 56: dictatedBreak, below)
    //   58        Stats for Nerds (`macStats`, a case above since branch stats-nerds)
    //   59        Trackpad Only (`trackpadOnly`, pull request #558, whose branch has it as 51; Noah, 2026-12-28)
    //   60, 61    pull request #195's relay (`relayInvite`, `relayJoin`)
    //   62        Connection Test (`connectionTest`, a case above since branch connection-test)
    //   63        the apps' dates (`appDates`, a case below)
    //   65        what a device takes of the stream now (`deviceTakes`, a case below)
    //   66        the post-quantum identity's proof (`identityProof`, a case below since branch pqc-identity)
    //   67        the keys the Mac does itself (`macKey`, a case below)
    //   68–249    free
    //   250–254   never a kind: kept for the checks' mutants to renumber kinds onto (docs/audio-plan.md §3.1)
    // The device's microphone as a microphone on the Mac (Microphone.swift, docs/microphone-plan.md; #191's
    // feature, redone, on the number the 2026-11-18 overview holds for it). Older hosts map it to `.unknown`
    // and skip it.
    case microphone = 48     // device → host: MicrophoneMessage. Type 1 (JSON MicrophoneFormat: the offer, its
                             // claim and pause, an epoch's format: kind 43's AudioFormat keys), type 2 (binary
                             // AudioPackets, kind 43's layout: ten AAC-ELD packets, the header's timestamp the
                             // capture time), type 3 (the single byte 3: Share Microphone off). Only to a host
                             // whose window list says `microphone` 1 or more, packets only while kind 16's
                             // `microphone` says `inUse`. Never a person (DisplayWake)
    // Files and photos (Files.swift, docs/files-plan.md), after 48, which the allocation of 2026-11-18 gives
    // the microphone (45 the pen, 46 the camera, 50 #175's cursor kind). Older readers map it to `.unknown`
    // and skip it.
    case fileTransfer = 49   // both ways: JSON FileTransfer — a transfer's offer, answer, acknowledgements, each
                             // file's SHA-256, its result, a cancel, and a device's pick of the Mac's files; only
                             // where kind 34 may go (FilePolicy)
    // Bring Windows to the Desktop (DesktopPick.swift; Noah, 2026-12-15), after #506's claim of 51 and #486's of 52 and 53.
    case bringToDesktop = 54 // device → host: JSON BringToDesktop — a window's thumbnail or an app from the Apps list, brought
                             // to the Desktop this device shows (moved there, in front, filling it with `fill`) in place
                             // of a pick or a launch. Only to a host whose window list says `desktopPick` 1 or more;
                             // refused while the Mac is locked, as a launch. Older hosts map it to `.unknown` and skip it
    // Game controllers (Gamepad.swift, docs/game-controller-plan.md §8): 55, the lowest number free on 2026-12-15
    // (51 to 54 are open pull requests'). Older readers map it to `.unknown` and skip it.
    case gamepad = 55        // both ways: the first payload byte is the type. Device → host: 1 the controllers'
                             // states (binary PadStates), 2 the controllers attached (JSON PadList), only to a host
                             // whose window list says `gamepads` 1. Host → device: 4 what the Mac makes of them
                             // (JSON PadStatus), only to a device whose hello said `gamepads` 1. 3 is kept for
                             // rumble. Input's priority: never queued behind video, never `onMessage`
    // Dictated Line Breaks across a chat box's lines (DictatedBreaks.swift), 56: the lowest number free in the
    // claims of 2026-12-15 (the handoff's KINDS-IN-FLIGHT: 51 to 55 are open pull requests'). Older readers map it
    // to `.unknown` and skip it.
    case dictatedBreak = 56  // both ways: JSON DictatedBreak — a device's ask after a dictated line break's ⇧Return,
                             // the Mac's answer (whether that field takes ⇧Return as a new line, by its number),
                             // and a correction across such a break, typed only in that field. Only to a host
                             // whose window list says `dictatedBreaks` 1 or more; a host sends it only in answer
                             // to one
    // Text focus (TextFocus.swift; issues #310 and #470), the number pull request #500 took on 2026-12-09. Older readers
    // map it to `.unknown` and skip it.
    case textFocus = 64      // both ways: host → device JSON TextFocus, whether the cursor on the Mac stands in a text
                             // field (`editable`, `secure`) and, to the device whose own click was in one, `tap`; only to
                             // a device whose hello says `textFocus` 1 or more. Device → host JSON TextFocusAsk, its
                             // switch off (`{"stop":true}`) or on again (`{}`), only to a host whose window list says
                             // `textFocus` 1 or more. Never a person (DisplayWake)
    // When the Mac's apps were last used and last updated (AppDates.swift; Noah, 2026-12-23), 63: the lowest number free in
    // the handoff's KINDS-IN-FLIGHT (62 is the Connection Test's). Older readers map it to `.unknown` and skip it.
    case appDates = 63       // both ways: device → host JSON AppDatesAsk, sent while its Apps list is open and sorted by
                             // Last Used or Last Updated, only to a host whose window list says `appDates` 1 or more; host →
                             // that device JSON AppDates, only in answer to one. Refused and withheld while the Mac is
                             // locked, as the app list is. Never a person (DisplayWake)
    // What a device takes of the stream now (DeviceTakes.swift), 65: the lowest number free on 2026-12-23 (57 and 59 are
    // held, 62 the Connection Test's, 63 the apps' dates). Older hosts map it to `.unknown` and skip it.
    case deviceTakes = 65    // device → host: JSON DeviceTakes — no sound while it is muted, no picture while nobody can see
                             // it (`{"sound":false}`, `{"picture":false}`), `{}` everything again. Only to a host whose
                             // window list says `deviceTakes` 1 or more. Never a person (DisplayWake)
    // Native touch (NativeTouch.swift; docs/steps/2026-12-25-native-touch.md), on the number kept for it since 2026-12-21.
    // Older hosts map it to `.unknown` and skip it.
    case touches = 57        // device → host: JSON TouchFrame — its Touch Mode is Native Touch or no longer (`on`), and every
                             // finger on the picture as a finger (`touches`), for the touchscreen the Mac makes. `on` only to a
                             // host whose window list says `nativeTouch`, a stroke of `touches` only while it says 2. A person at
                             // the device, as kind 8 is; moves no pointer
    // The post-quantum identity beside P-256 (QuantumIdentity.swift, docs/post-quantum-plan.md, step 3), 66: the lowest number
    // nobody has held (57 and 59 were). Older peers map it to `.unknown` and skip it.
    case identityProof = 66  // both ways, once a connection: JSON IdentityProof — the sender's ML-DSA-65 key and its signature
                             // over this TLS connection's own secret and both P-256 fingerprints. Only to a peer that said
                             // `pqIdentity` 1 or more (its hello, its window list), on a session of a paired key
    // The keys of a device's key row that the Mac does itself (MacKeys.swift; docs/steps/2026-12-27-key-row-mac-keys.md), 67:
    // the lowest number free after pull request #666's 66. Older readers map it to `.unknown` and skip it.
    case macKey = 67         // both ways: device → host JSON MacKeyAsk — one named key pressed, or looked at (`look`), only
                             // one that the Mac's window list names (`macKeys`); host → that device JSON MacKeyAnswer, one for
                             // each ask, and a toggle it asked about that changed since. Only from a paired device; refused
                             // while the Mac is locked. A press is a person at the device, a look is not (DisplayWake)
    case unknown = 255       // never sent: what parseHeader yields for a kind this build does not know
}

public struct StreamHeader {
    public let kind: StreamMessageKind
    public let timestamp: Double      // host wall clock, seconds since 1970 (approximate cross-device)
    public let isKeyframe: Bool
    public let payloadLength: Int
}

public struct StreamMessage {
    public static let headerLength = 14

    // Caps on what a header may announce. The length field allows 4 GiB, and a reader that simply
    // waits for the announced bytes can be held (or fed an SSH banner that parses as a 1.7 GB
    // payload), so each side refuses more than it could ever legitimately receive and closes.
    /// Any client → host message, on both doors. The largest real one is a few hundred bytes.
    public static let maxClientPayload = 1 << 20
    /// The one message of a pairing connection (kind 19).
    public static let maxPairingPayload = 4096
    /// A video frame, as a device accepts it (a Retina keyframe is 1–2 MB).
    public static let maxFramePayload = 32 << 20
    /// Any other host → device message (window lists, icons, thumbnails, the app list).
    public static let maxOtherHostPayload = 4 << 20
    /// Kind 32 either way: an 8 MiB image (Clipboard.maxImageBytes) as base64 JSON, with room.
    public static let maxClipboardPayload = 12 << 20

    /// What a host takes from a device in one message of `kind`: a kind 32 up to `maxClipboardPayload`
    /// only from a connection whose clipboard subscription takes images while this Mac's Include images is
    /// on (`clipboardImages`, HostClipboard's word to the server); every other, and every other kind,
    /// `maxClientPayload` (#300's D10: 12 MiB was allowed to every connection, one that never subscribed
    /// and a locked Mac's too).
    public static func maxClientPayload(for kind: StreamMessageKind, clipboardImages: Bool) -> Int {
        kind == .clipboard && clipboardImages ? maxClipboardPayload : maxClientPayload
    }

    /// What a device takes from a host in one message of `kind`.
    public static func maxHostPayload(for kind: StreamMessageKind) -> Int {
        switch kind {
        case .frame: return maxFramePayload
        case .clipboard: return maxClipboardPayload
        default: return maxOtherHostPayload
        }
    }

    public var kind: StreamMessageKind
    public var timestamp: Double
    public var isKeyframe: Bool
    public var payload: Data

    public init(kind: StreamMessageKind, timestamp: Double, isKeyframe: Bool, payload: Data) {
        self.kind = kind
        self.timestamp = timestamp
        self.isKeyframe = isKeyframe
        self.payload = payload
    }

    public func serialized() -> Data {
        var d = Data(capacity: Self.headerLength + payload.count)
        d.append(Self.header(kind: kind, timestamp: timestamp, isKeyframe: isKeyframe, payloadLength: payload.count))
        d.append(payload)
        return d
    }

    private static func header(kind: StreamMessageKind, timestamp: Double, isKeyframe: Bool, payloadLength: Int) -> Data {
        var d = Data(capacity: headerLength)
        d.append(kind.rawValue)
        d.appendBigEndian(timestamp.bitPattern)
        d.append(isKeyframe ? 1 : 0)
        d.appendBigEndian(UInt32(payloadLength))
        return d
    }

    /// The bytes `serialized` makes, the payload written by `write` straight into its place after the header: a video
    /// frame is copied out of the encoder's buffer once, not once more to put 14 bytes before it (issue #817). Nil when
    /// `write` says it could not.
    public static func framed(kind: StreamMessageKind, timestamp: Double, isKeyframe: Bool, payloadLength: Int,
                              write: (UnsafeMutableRawBufferPointer) -> Bool) -> Data? {
        var d = Data(count: headerLength + payloadLength)
        d.replaceSubrange(0..<headerLength, with: header(kind: kind, timestamp: timestamp, isKeyframe: isKeyframe, payloadLength: payloadLength))
        return d.withUnsafeMutableBytes { write(UnsafeMutableRawBufferPointer(rebasing: $0[headerLength...])) } ? d : nil
    }

    /// The message whose bytes `framed` made. Its payload shares them, so it is a slice: its indices start after the header.
    public init?(framed data: Data) {
        guard let header = Self.parseHeader(data), data.count == Self.headerLength + header.payloadLength else { return nil }
        self.init(kind: header.kind, timestamp: header.timestamp, isKeyframe: header.isKeyframe, payload: data.dropFirst(Self.headerLength))
    }

    /// A header's timestamp as every reader may count with it: seconds since 1970, or 0 for what is no time at all (not a
    /// number, endless, or thousands of years away), which no Sill sends and whole-number arithmetic would stop at.
    static func time(_ ts: Double) -> Double { ts.isFinite && abs(ts) < 1e11 ? ts : 0 }

    public static func parseHeader(_ data: Data) -> StreamHeader? {
        guard data.count >= headerLength else { return nil }
        // A kind this build does not know is skipped by the reader, not a reason to stop reading:
        // an older device must keep working against a newer host and the other way round.
        let kind = StreamMessageKind(rawValue: data[data.startIndex]) ?? .unknown
        let ts = time(Double(bitPattern: data.readBigEndian(UInt64.self, at: 1)))
        let key = data[data.startIndex + 9] == 1
        let len = Int(data.readBigEndian(UInt32.self, at: 10))
        return StreamHeader(kind: kind, timestamp: ts, isKeyframe: key, payloadLength: len)
    }
}

/// HEVC VPS/SPS/PPS as delivered by VideoToolbox, plus the NAL length-prefix size (normally 4).
public struct ParameterSets {
    public var nalUnitHeaderLength: Int
    public var sets: [Data]

    public init(nalUnitHeaderLength: Int, sets: [Data]) {
        self.nalUnitHeaderLength = nalUnitHeaderLength
        self.sets = sets
    }

    /// nalLen(1) count(1) then per set: length(2) bytes
    public func encoded() -> Data {
        var d = Data()
        d.append(UInt8(nalUnitHeaderLength))
        d.append(UInt8(sets.count))
        for s in sets {
            d.appendBigEndian(UInt16(s.count))
            d.append(s)
        }
        return d
    }

    public init?(encoded d: Data) {
        guard d.count >= 2 else { return nil }
        nalUnitHeaderLength = Int(d[d.startIndex])
        let count = Int(d[d.startIndex + 1])
        var offset = 2
        var result: [Data] = []
        for _ in 0..<count {
            guard d.count >= offset + 2 else { return nil }
            let len = Int(d.readBigEndian(UInt16.self, at: offset))
            offset += 2
            guard d.count >= offset + len else { return nil }
            result.append(d.subdata(in: (d.startIndex + offset)..<(d.startIndex + offset + len)))
            offset += len
        }
        sets = result
    }
}

extension Data {
    mutating func appendBigEndian<T: FixedWidthInteger>(_ value: T) {
        var v = value.bigEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }

    func readBigEndian<T: FixedWidthInteger>(_ type: T.Type, at offset: Int) -> T {
        var v: T = 0
        let start = startIndex + offset
        _ = Swift.withUnsafeMutableBytes(of: &v) { dst in
            copyBytes(to: dst, from: start..<(start + MemoryLayout<T>.size))
        }
        return T(bigEndian: v)
    }
}
