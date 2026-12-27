import Foundation

// Compatibility between builds of the Mac and the device (docs/update-notice-plan.md §3): the
// device's hello (kind 23), the versions both ends compare, and the wire's generation. The rules of
// HostSettings.swift apply to every payload here (JSON only; fields added later are optional; no
// enums on the wire; never rename or retype a field), with three more:
//
// • A device's first message on a session connection is its hello. A host never assumes one
//   arrives: older devices send none.
// • `Goodbye.reason` is always sent (Remote.swift). A new reason carries a `message` that a device
//   from 2026-09-25 on can show as it is, and `reconnect`.
// • A refusal is kind 22 "update" with `"reconnect":false`, and nothing is sent before it.
//
// Pure: Foundation only, so it is checked on its own with swiftc.

/// The wire's generation. 1: the 14-byte header, kinds 0–23, and any later kind an older peer can
/// skip (24, 25 and 27, the Mac's menus: MacMenu.swift; 26, the Mac's pointer: Pointer.swift; 28,
/// the trackpad gesture: Gesture.swift; 32, the clipboard: Clipboard.swift, sent only to a peer that
/// said it takes it; 43, the Mac's sound: Audio.swift, sent only to a device whose hello lists a
/// codec), and the JSON rules of HostSettings.swift, inside TLS 1.3 with both keys pinned at both
/// doors, whose session protocol is the ALPN `sill/1` (RemoteTLS.sessionALPN): the home door pairs
/// as the remote door does, as the first public builds ship it (docs/home-pairing-plan.md; the plain
/// home door is development builds' and the CLI's).
/// Raised only by a change an older peer cannot skip (a new transport, a kind or rule it cannot
/// skip); an additive change never raises it. When it rises, a later session ALPN (`sill/2`) goes
/// beside `sill/1` and `sill-pair/1`, which every host offers for good (RemoteTLS.serverALPNs), and
/// the host's device floor rises with it (DeviceGate, docs/update-notice-plan.md §4.6): a device
/// from the first public build speaks only `sill/1`, and hears kind 22 "update" only inside it, so a
/// host that no longer serves it still completes that handshake, reads its hello through the gate
/// and refuses it with "update".
public enum SillProtocol {
    public static let current = 1
}

/// A version as tags, bundles and the wire write it: "v0.4.0", "0.4.0", "0.4", "1.2.3-beta.1".
///
/// Parsing: surrounding whitespace is trimmed and one leading "v" or "V" dropped; then the longest
/// prefix of ASCII digits and dots is kept, without the dots at its end. It must start with a digit,
/// and split on "." it must have at most 8 parts of 1–9 digits each; anything else is no version.
/// What follows the prefix is ignored: "1.2.3-beta.1" is 1.2.3 (a prerelease is GitHub's flag, not
/// the tag's suffix, and App Store versions are numeric), "0.3.0 (85)" is 0.3.0.
///
/// Compared part by part, a missing part counting as 0: "0.10" > "0.9", "1.0.1" > "1.0", and
/// "v0.4.0" == "0.4". Shown with at least two parts and no trailing zeros beyond them: 0.4.0 is
/// "0.4", 1 is "1.0", 1.0.1 is "1.0.1".
public struct SillVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    /// The parts, trailing zeros dropped, so "0.4" and "0.4.0" are equal; empty is 0.
    public let components: [Int]

    public init?(_ text: String) {
        func isDigit(_ s: Unicode.Scalar) -> Bool { s.value >= 0x30 && s.value <= 0x39 }   // ASCII only
        var scalars = Array(text.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars)
        if let first = scalars.first, first == "v" || first == "V" { scalars.removeFirst() }
        var prefix: [Unicode.Scalar] = []
        for s in scalars {
            guard isDigit(s) || s == "." else { break }
            prefix.append(s)
        }
        while prefix.last == "." { prefix.removeLast() }
        guard let first = prefix.first, isDigit(first) else { return nil }
        var digits = String.UnicodeScalarView()
        digits.append(contentsOf: prefix)
        let parts = String(digits).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 8 else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard (1...9).contains(part.count), let n = Int(part) else { return nil }
            numbers.append(n)
        }
        self.init(components: numbers)
    }

    /// Any parts; trailing zeros are dropped.
    public init(components: [Int]) {
        var c = components
        while c.last == 0 { c.removeLast() }
        self.components = c
    }

    /// 0: what a device that sends no version counts as.
    public static let zero = SillVersion(components: [])

    public var description: String {
        var c = components
        while c.count < 2 { c.append(0) }
        return c.map(String.init).joined(separator: ".")
    }

    public static func < (a: SillVersion, b: SillVersion) -> Bool {
        for i in 0..<max(a.components.count, b.components.count) {
            let x = i < a.components.count ? a.components[i] : 0
            let y = i < b.components.count ? b.components[i] : 0
            if x != y { return x < y }
        }
        return false
    }
}

/// Kind 23: the first message of every session connection a device makes (home door, remote door,
/// a move's network connection), written straight to that connection before anything else, so a
/// host can judge the device before it sends it anything (DeviceGate). Never on a pairing
/// connection, whose one message is kind 19. Every field is optional: `{}` decodes, so a host never
/// fails on a thin hello.
public struct Hello: Codable, Sendable, Equatable {
    /// CFBundleShortVersionString: "1.0" (the iOS project's MARKETING_VERSION). What a host's floor
    /// compares (DeviceGate).
    public var appVersion: String?
    /// CFBundleVersion: "42". Logged only.
    public var build: String?
    /// SillProtocol.current: 1. Logged only in this build. The JSON key is "protocol".
    public var `protocol`: Int?
    /// "iPad (iPad14,1)", as ClientStats.device. The host cleans it (SafeText.label).
    public var device: String?
    /// 1 from a device that shows a Mac's figures in its Stats for Nerds (kind 58, MacStats.swift; docs/stats-plan.md):
    /// a host whose list says `stats` sends it kind 58 while it subscribes. Nil from every device before: a host sends
    /// it none. Set after the initializer, as the window list's `keyRepeat`.
    public var stats: Int?
    /// The codecs of the Mac's sound this device plays, best first (`AudioCodec.devicePlays`:
    /// ["aac-eld"]). Nil from a device that plays none, every device before 2026-09-27: a host sends
    /// it no kind 43 (Audio.swift).
    public var audio: [String]?
    /// 1 from a device that plays the start of a sound whole after a silence that was not sent (`AudioRest.generation`,
    /// Audio.swift). Nil from every device before: a host sends it the silence too. Set after the initializer.
    public var soundRests: Int?
    /// 1 from a device that shows a Mac's off-console view (`WindowList.offConsoleView`, LockedMac.viewGeneration;
    /// docs/off-console-plan.md): a host sends it the view's list. Nil from every device before: a host sends
    /// it the locked list without windows, as Sill for Mac 0.6.0 does.
    public var offConsoleView: Int?
    /// 1 from a device that sends its camera as generation 1 (kind 46 types 1 and 2, Camera.swift) and reads
    /// type 3 (`CameraCodec.generation`). Nil from every device before 2026-11-18: a host sends it no kind 46.
    /// Set after the initializer, whose parameters stay as they were: `hello.camera = CameraCodec.generation`.
    public var camera: Int?
    /// 1 from a device that takes files from the Mac (kinds 34 and 49, Files.swift; docs/files-plan.md): a
    /// host offers it the files its person sends and answers its pick. Nil from every device before: a host
    /// sends it neither kind.
    public var files: Int?
    /// The name this device's person gave it in Sill (NameRules.own: "Kitchen iPad"), sent only on a session
    /// pinned to a saved Mac's key and left out otherwise (docs/names-plan.md, "The wire"). A host shows it
    /// only for a key on its trust list, cleaned; `device` stays the model description. Nil from every device
    /// before it, and a host before it skips the key.
    public var name: String?
    /// 1 from a device that has Bring Windows to the Desktop (`DesktopPick.generation`): a host that says `desktopPick` too
    /// takes this device's launches (kind 7) as plain picks, never by Open Apps on the Virtual Desktop, whose place the
    /// device's own switch took (it sends kind 54 while that is on). Nil from every device before (Sill 0.7.x): a host
    /// keeps Open Apps on the Virtual Desktop for it. Set after the initializer, whose parameters stay as they were.
    public var desktopPick: Int?
    /// 1 from a device whose Start on the Virtual Desktop is on as it connects (`DesktopDisplays.startGeneration`): a host
    /// that says `desktopStart` too starts it there when nothing streams yet (DesktopDisplays.startsOnVirtual). Left out with
    /// the switch off, on a connection a running session moves to, and by every device before; a host before it skips the
    /// key and starts the device on the main display. Set after the initializer, as `desktopPick`.
    public var desktopStart: Int?
    /// 1 from a device that takes the Sill Folder's messages (SyncPolicy.generation; docs/files-sync-plan.md §5): a
    /// host answers its `syncList` with a plan, asks it to list again, and offers it the folder's files. Nil from every
    /// device before: a host sends it none of them. 2 (SyncPolicy.folders, §11): it also lists folders inside it, and
    /// takes paths in a plan's steps and a sync offer, from a host whose list says 2. Set after the initializer, as
    /// `WindowList.files`.
    public var sync: Int?
    /// 1 from a device that sends its game controllers (kind 55 types 1 and 2, Gamepad.swift) and reads the
    /// Mac's answer (type 4): a host sends it type 4. Nil from every device before 2026-12-15: a host sends it
    /// no kind 55. Said whatever the device's own Game Controller switch says; set after the initializer.
    public var gamepads: Int?

    /// 1 from a device that has the Connection Test (kind 62, ConnectionTestWire.swift): a host answers its steps with kind 62.
    /// Nil from every device before it: a host sends it none. Set after the initializer.
    public var connectionTest: Int?
    /// 1 from a device that takes editable focus (kind 64, TextFocus.swift). Nil from every older device:
    /// a host sends it no kind 64. Said whatever the device's own Keyboard for Text Fields says (TextFocusAsk).
    public var textFocus: Int?
    /// 1 from a device that reads laptop widget state (kind 67, Widgets.swift): a host sends it kind 67,
    /// and only to it, while it is subscribed. Nil from every device before it: a host sends it none.
    public var widgets: Int?

    /// 1 from a device whose screen shows HDR (`HDRWire.generation`, HDR.swift): a host may send it a 10-bit picture. Nil from
    /// one whose screen can't, and from every device before it: while one is connected, every device gets the 8-bit picture.
    /// Set after the initializer.
    public var hdr: Int?

    /// The app icon this device shows on its Home Screen, by its name in Sill's Settings there ("original",
    /// "retroSunshine": AppIconChoice's raw value; issue #495): Sill for Mac's menu bar icon can match it. Display only,
    /// and only from a paired key. A string, never an enum: a Mac reads a name it does not know as the original's
    /// (`AppIconName.clean`, MenuBarIcon). `ClientStats.appIcon` says it again each second, so a change during a session,
    /// the only time Settings offers one, reaches the Mac too. Nil from every device before it, which changes nothing on
    /// the Mac, and a host before it skips the key. Set after the initializer.
    public var appIcon: String?

    /// 1 from a device connecting directly in Trackpad Only mode (`TrackpadOnly.generation`, issue #551):
    /// a host that supports it registers the session as trackpad-only from admission, avoiding unnecessary
    /// thumbnail warmup or capture. Older hosts skip the key. Set after the initializer.
    public var trackpadOnly: Int?

    public init(appVersion: String? = nil, build: String? = nil, protocol: Int? = nil, device: String? = nil,
                audio: [String]? = nil, offConsoleView: Int? = nil, files: Int? = nil, name: String? = nil,
                textFocus: Int? = nil) {
        self.appVersion = appVersion; self.build = build; self.protocol = `protocol`; self.device = device
        self.audio = audio
        self.offConsoleView = offConsoleView
        self.files = files
        self.name = name
        self.textFocus = textFocus
    }
}

/// The name of a device's app icon as it travels (`Hello.appIcon`, `ClientStats.appIcon`). A device sends one of its own
/// choices' raw values; a host takes any name of that form, for an icon a later device may add, and nothing else.
public enum AppIconName {
    /// The longest name a host takes; the longest today is 13 letters.
    public static let limit = 40

    /// A device's name for its icon when it is one: 1 to `limit` ASCII letters and digits. Nil for anything else (none
    /// sent, a space, a slash, a newline that would forge a line of the log), which a host takes as nothing said.
    public static func clean(_ said: String?) -> String? {
        guard let said, (1...limit).contains(said.utf8.count),
              said.utf8.allSatisfy({ (0x30...0x39).contains($0) || (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) }) else { return nil }
        return said
    }
}
