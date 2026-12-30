import Foundation

// The Mac's settings as a device sees and changes them (kinds 16 and 17, see StreamMessage.swift):
// five for the stream, one (Direct Wireless) for how devices reach the Mac, and one (Send Audio) for
// what they hear of it. Rules for every later change, because older builds of either side must keep
// decoding what newer ones send:
//
// • A device knows the host supports settings when a `.hostSettings` arrives on this connection,
//   never by a version: `WindowList.hostVersion` is nil from SillHost, and it and `protocol`
//   (Switcher.swift) are nil from hosts before 2026-09-25.
// • Kind numbers are never reused: a new kind takes the next free number, and an older reader maps
//   a kind it does not know to `.unknown` and skips it (StreamMessage.swift).
// • Fields added later must be optional: a missing required key fails the whole decode, and the
//   device would then treat the Mac as an older one.
// • Never remove, rename or retype a field (Swift property names are the JSON keys).
// • No enums in these payloads: an unknown case would fail an older reader's whole decode, while
//   JSONDecoder ignores unknown keys, so either side can add fields.
// • A field a host did not report (nil in its state: an older host) is never sent to it. The
//   device's ledger enforces it (its rule 9), so an older host is never asked for what it cannot
//   show.
//
// Compatibility.swift adds three rules for every session: the device's hello (kind 23) first, a
// `Goodbye.reason` always sent, and a refusal as kind 22 "update" with `"reconnect":false`.
//
// A new setting has to be added everywhere the others are listed by hand, and the compiler points
// at few of those places. Missing the host's whitelist is silent: a device's change is dropped with
// no refusal and no log line, the answer shows the old value, and the device takes that for a
// refusal. The places:
// • here: `StreamSettings` (optional), `HostSettingsChange` with `isEmpty` and `applied(to:)`, and
//   `SettingsChoices` when the setting takes a fixed set of values;
// • the host: `HostConfig` (`validated()`, `changes(to:)`), `streamSettings(away:)`, `applying`
//   and `DeviceSettings.accepted` in DeviceSettings.swift, and `StreamCoordinator.restartNeeded`
//   when the running pipeline depends on it;
// • Sill.app: `HostSettings` (its key, registered default, load and `save(changedFrom:)`),
//   `DebugHooks.apply` (`-SillSetAfter`), and the status menu and Settings panes when the Mac
//   shows it;
// • the device: `SettingsField` and `HostSettingsChange.fields`, `only` and `adding`
//   (HostSettingsLedger.swift), rule 9 in the ledger's `pick` for an optional field, the panel's
//   row, and the DEBUG mock's cases (MockCatalog.swift);
// • Scripts/sillclient.py: the keys `--set` accepts, and `describe`.
// • One a new person may pick before any Mac (the first-time setup): SetupCarry.swift too.
//
// Away from home (docs/remote-bundle-plan.md §5) splits Quality and Resolution in two: the home
// quality and the away quality. An away variant of a setting goes in HostConfig's away knobs
// (`validated()`, `changes(to:)`, `effective(away:)`), `applyingAway` and `streamSettings(away:)` in
// DeviceSettings.swift, `AwayQuality` below, and the app's away keys (HostSettings, DebugHooks, the
// Streaming pane), and never in `HostSettingsChange`: where a pick lands is the host's decision, by
// the connection's route, so every device, old or new, sets what its connection controls.
//
// A Mac-only listener knob (remote access, its port, internet access) goes in the host's
// HostConfig, the app's HostSettings, DebugHooks, the Remote Access pane and the menu, and never in
// StreamSettings, HostSettingsChange or DeviceSettings.accepted: only the Mac's own user widens
// who can reach the Mac. Require pairing (docs/home-pairing-plan.md §4.1, §6.5) is one too, and
// stricter still: it lives in the identity store beside the trust list, never in the app's
// HostSettings (UserDefaults) or a launch argument, since any process of this user can write those.
// Direct Wireless is the one listener knob a device sets (docs/direct-wireless-plan.md, open
// question 1), and only from a session whose key is on the Mac's trust list, at home: never from an
// unpaired key at an open door (Require pairing off), the CLI's plain door, or away from home
// (`DeviceSettings.accepted`; the security scan's finding 8, 2026-10-29). Kind 16's
// `sessionPaired` tells the device's panel, which disables its switch on a session that may not.

/// The settings a device sees and changes, as the Mac's menu and Settings show them: five for the
/// stream, one (Direct Wireless) for how devices reach the Mac, one (Send Audio) for what they
/// hear of it, and two (the Virtual Desktop, and whether apps open on it) for a display of Sill's own. Plain values,
/// never enums: an unknown case would fail an older reader's whole decode.
public struct StreamSettings: Codable, Hashable, Sendable {
    /// Frame rate limit: a ceiling; each device still gets its own panel's rate below it.
    public var maxFPS: Int
    /// Bits per second per 60 fps (a 120 fps stream gets twice as much).
    public var bitrate: Int
    /// 2 = Retina, 1 = Standard.
    public var captureScale: Double
    public var prioritizeSpeed: Bool
    public var virtualDisplay: Bool
    /// Direct Wireless Connection: the host's listener and its Bonjour registration include
    /// peer-to-peer Wi-Fi (AWDL), so devices with no network in common can find and reach it.
    /// Optional because it came sixth: nil is a host without the setting (the device shows no row
    /// and never sends it). Every device sees it; only a paired one at home changes it
    /// (`HostSettingsState.sessionPaired`).
    public var directWireless: Bool?
    /// Send Audio: every connected device whose hello lists a codec it plays gets the sound of what
    /// streams (kind 43, Audio.swift): the streamed window's app, or every app for the Desktop. The Mac
    /// keeps playing it too. Off by default, a beta. A device shows it as its Settings panel's Send
    /// Audio switch and sets it for every device (`HostSettingsChange.sendAudio`), as the Mac's menu
    /// does; each device's Mute is its own and never sent. Optional because it came seventh: nil is a
    /// host without sound (the device's switch shows off and disabled, says to update the Mac, and
    /// never sends it).
    public var sendAudio: Bool?
    /// The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18): a display of Sill's own, the
    /// last of the Desktop's stops after the Mac's screens, by default the size and refresh rate of the device that shows
    /// it (Noah, 2026-11-18), there while a device that showed it is connected (or only while one shows it: the
    /// Mac's own switch) and the Mac's own wait after (5 s, or 30: its Settings alone, never sent). Off by default. A paired device sets it
    /// for every device, home or away (`HostSettingsChange.virtualDesktop`), as the Mac's Settings and menu do; the
    /// connection's view of it is `HostSettingsState.virtualDesktopState`. Optional because it came eighth: nil is a host
    /// without it (the device shows no row and never sends it).
    public var virtualDesktop: Bool?
    /// Open Apps on the Virtual Desktop (Noah, 2026-11-29; the host's VirtualDesktopApps): while the stream shows the
    /// Virtual Desktop, an app picked from a device's Apps list opens there and nothing is picked, an app open already
    /// moving its window over. On by default. A paired device sets it for every device, home or away, as the Virtual
    /// Desktop's own switch (`HostSettingsChange.virtualDesktopApps`). Optional because it came ninth: nil is a host
    /// without it (the device shows no row, never sends it, and its Apps list picks as before).
    public var virtualDesktopApps: Bool?
    /// Fill the Picture (issue #518, the host's StageFill): a window whose app won't make it as small as the device's
    /// picture is made wider or taller to fill it, its text the same size, instead of coming with black bars. On by
    /// default. Any device sets it for every device, home or away (`HostSettingsChange.fillPicture`). Optional because it
    /// came tenth: nil is a host without it (the device shows no row and never sends it). Set after the initializer.
    public var fillPicture: Bool?
    /// HDR (HDR.swift): `HDRChoice`'s word, "off" or "pq", SDR and HDR to a person; off by default. A paired
    /// device sets it for every device, as the Virtual Desktop's own switch (`HostSettingsChange.hdr`). Nil from a host
    /// without it and from a Mac that can't make an HDR display (HDRPolicy.macCan): the device shows no row and never sends
    /// it. Set after the initializer.
    public var hdr: String?

    /// `directWireless`, `sendAudio`, `virtualDesktop` and `virtualDesktopApps` have no default: every host must say, so
    /// the compiler finds one that forgets.
    public init(maxFPS: Int, bitrate: Int, captureScale: Double, prioritizeSpeed: Bool, virtualDisplay: Bool,
                directWireless: Bool?, sendAudio: Bool?, virtualDesktop: Bool?, virtualDesktopApps: Bool?) {
        self.maxFPS = maxFPS; self.bitrate = bitrate; self.captureScale = captureScale
        self.prioritizeSpeed = prioritizeSpeed; self.virtualDisplay = virtualDisplay
        self.virtualDesktopApps = virtualDesktopApps
        self.virtualDesktop = virtualDesktop
        self.directWireless = directWireless
        self.sendAudio = sendAudio
    }
}

/// The pipeline as it was last started: what actually runs after the devices' rates and the
/// software encoder's caps. Read-only on the device; it confirms that a change took effect.
public struct RunningStream: Codable, Hashable, Sendable {
    /// Encoded pixels.
    public var width: Int
    public var height: Int
    public var fps: Int
    /// The encoder's target (per-60 bitrate × fps / 60), whole Mbps; 1 for less, which `kbps` then says.
    public var mbps: Int
    public var onVirtualDisplay: Bool
    /// The target in kilobits a second where it is under 1 Mbps (750 at Very Low); nil from every other stream and from Macs
    /// before Very Low. An older device skips it and shows 1. Set after the initializer.
    public var kbps: Int?

    public init(width: Int, height: Int, fps: Int, mbps: Int, onVirtualDisplay: Bool) {
        self.width = width; self.height = height; self.fps = fps; self.mbps = mbps
        self.onVirtualDisplay = onVirtualDisplay
    }

    /// The target as a figure of megabits: "15", "0.75".
    public var rate: String { kbps.map { QualityPreset.mbps($0 * 1000) } ?? "\(mbps)" }
}

/// Away from home (docs/remote-bundle-plan.md §5): the Mac's two qualities, which one runs, and
/// which one this connection's controls set. From a host with an identity (Sill.app; SillHost
/// --remote or --pairing); nil from any other host, which has one quality for every device. One
/// without a remote door (SillHost --pairing alone) sends it too, and no connection there is ever
/// away (`thisConnectionAway` and `awayRunning` false). Every field is required: a host that sends
/// it sends all of it.
public struct AwayQuality: Codable, Hashable, Sendable {
    /// What runs while any connected device is at home: the Mac menu's Quality and Resolution.
    public var homeBitrate: Int
    public var homeCaptureScale: Double
    /// What runs while every connected device is away (through a VPN or over the internet): Low ·
    /// Standard until a device away, or the Mac's Settings, chooses another.
    public var awayBitrate: Int
    public var awayCaptureScale: Double
    /// The Mac counts this connection as away: its Quality and Resolution picks set the away
    /// quality, and `settings.bitrate` and `settings.captureScale` show it.
    public var thisConnectionAway: Bool
    /// Every connected device is away, so the away quality is the target: the host's wish, never its
    /// pipeline's (a restart may still be taking it, as `settings` can be ahead of `stream`).
    public var awayRunning: Bool

    public init(homeBitrate: Int, homeCaptureScale: Double, awayBitrate: Int, awayCaptureScale: Double,
                thisConnectionAway: Bool, awayRunning: Bool) {
        self.homeBitrate = homeBitrate; self.homeCaptureScale = homeCaptureScale
        self.awayBitrate = awayBitrate; self.awayCaptureScale = awayCaptureScale
        self.thisConnectionAway = thisConnectionAway; self.awayRunning = awayRunning
    }
}

/// How the link to this device keeps up, as the Mac sees from what it withholds
/// (docs/remote-bundle-plan.md §6). Sent only while it does not keep up.
public struct LinkReport: Codable, Hashable, Sendable {
    /// `state`'s values. A string, never an enum: a device reads any other value as keeping up.
    public static let behind = "behind"
    public static let stalled = "stalled"

    /// "behind": the link cannot carry this quality (frames withheld in 3 of the last 5 seconds).
    /// "stalled": for 3 s nothing taken while bytes waited, and nothing heard from the device; the
    /// Mac's card shows it, a device never does (it can only arrive once the path is back).
    public var state: String
    /// Frames withheld from this device in the second the state was judged (dropped, or skipped
    /// while it waited for a keyframe).
    public var withheldPerSecond: Int
    /// The quality the link could not carry: the running bitrate, per 60 fps.
    public var bitrate: Int
    /// What the link carried in the seconds it was the limit, kilobits per second; nil until three
    /// such seconds were measured.
    public var carriedKbps: Int?
    /// What would fit: a lower preset's bitrate, with 1 (Standard) when that is Low and the stream
    /// runs at Retina; or the same bitrate at Standard. Nil bitrate: nothing lower to offer. A nil
    /// capture scale keeps the resolution.
    public var suggestedBitrate: Int?
    public var suggestedCaptureScale: Double?
    /// What to go down to where `suggestedBitrate` has nothing: Very Low's bitrate, from Low at Standard. A field of its own,
    /// so that a device that does not know Very Low skips it and says what it always said there. Set after the initializer.
    public var belowLow: Int?

    public init(state: String, withheldPerSecond: Int, bitrate: Int, carriedKbps: Int? = nil,
                suggestedBitrate: Int? = nil, suggestedCaptureScale: Double? = nil) {
        self.state = state; self.withheldPerSecond = withheldPerSecond; self.bitrate = bitrate
        self.carriedKbps = carriedKbps
        self.suggestedBitrate = suggestedBitrate; self.suggestedCaptureScale = suggestedCaptureScale
    }

    /// The link cannot carry the quality: the one state a device shows.
    public var isBehind: Bool { state == Self.behind }
}

/// Kind 16's microphone, per connection (`HostSettingsState.microphone`, docs/microphone-plan.md §4; kind 48
/// is Microphone.swift's): what this Mac does with this connection's device's microphone now, and why not.
/// Sent at connect and on every change, by a host whose window list says `microphone`; nil from every other
/// and while the list leaves `microphone` out (a locked Mac). The device's Share Microphone row and its
/// capture read only this and the window list: a device records and sends packets only while `state` is
/// `inUse`, so nothing records before an app on the Mac uses Sill Microphone.
public struct MicrophoneState: Codable, Hashable, Sendable {
    /// `state`'s values. A string, never an enum: a device reads one it does not know as `off`.
    /// This Mac's Use iPhone and iPad microphones is off.
    public static let off = "off"
    /// The switch is on, but Sill Microphone is not set up (or not loaded yet) on this Mac.
    public static let notReady = "notReady"
    /// This connection's key is not on the Mac's trust list (Require pairing off, a plain door): no microphone.
    public static let unpaired = "unpaired"
    /// This connection sent more than the Mac takes (too much sound a second, too many formats, one it cannot
    /// decode): refused for a minute.
    public static let refused = "refused"
    /// Nothing on the Mac uses Sill Microphone now, or this device has not offered its microphone: it may.
    public static let idle = "idle"
    /// Another device is Sill Microphone's; `device` names it.
    public static let another = "another"
    /// An app on the Mac uses Sill Microphone and this device is it: record and send now.
    public static let inUse = "inUse"
    public static let states = [off, notReady, unpaired, refused, idle, another, inUse]

    public var state: String
    /// With `idle`, `another` and `inUse`: the codecs the Mac takes, best first (`["aac-eld"]`); a device
    /// picks the first it makes (`MicrophoneCodec.choose`), and sends nothing without one.
    public var codecs: [String]?
    /// With `another`: that device's name, cleaned (SafeText.label, at most 64 characters).
    public var device: String?

    public init(state: String, codecs: [String]? = nil, device: String? = nil) {
        self.state = state; self.codecs = codecs; self.device = device
    }

    /// The state as this build reads it: one of `states`, an unknown one as `off`.
    public var knownState: String { Self.states.contains(state) ? state : Self.off }
    /// The device records and sends its packets.
    public var wanted: Bool { state == Self.inUse }
    /// The device may offer its microphone: the Mac takes one, from this session, now or once an app uses it.
    public var takesOffers: Bool { [Self.idle, Self.another, Self.inUse].contains(state) }
}

/// Kind 16's camera, per connection (`HostSettingsState.camera`, docs/camera-plan.md §5; kind 46 is
/// Camera.swift's): what this connection's device may do with its camera now, and why not. Sent at
/// connect and on every change, by a host whose window list says `camera`; nil from every other. The
/// device's Share Camera row and its capture read only this and the window list: a sensor captures only
/// while `state` is `inUse`.
public struct CameraState: Codable, Hashable, Sendable {
    /// `state`'s values. A string, never an enum: a device reads one it does not know as `off`.
    /// This Mac's Use iPhone and iPad cameras is off.
    public static let off = "off"
    /// The switch is on, but Sill Camera is not installed, allowed or running on this Mac.
    public static let notReady = "notReady"
    /// This connection's key is not on the Mac's trust list (Require pairing off): no camera.
    public static let unpaired = "unpaired"
    /// Nothing on the Mac uses Sill Camera now.
    public static let idle = "idle"
    /// Another device is the Mac's camera; `holder` names it.
    public static let another = "another"
    /// An app on the Mac uses Sill Camera and this device is it: frames now, as type 3 asks.
    public static let inUse = "inUse"
    public static let states = [off, notReady, unpaired, idle, another, inUse]

    public var state: String
    /// With `another`: that device's name, cleaned (SafeText.label, at most 40 characters).
    public var holder: String?
    /// With `inUse`: the app using Sill Camera ("FaceTime"), cleaned the same way; nil when Sill Camera
    /// cannot tell.
    public var app: String?

    public init(state: String, holder: String? = nil, app: String? = nil) {
        self.state = state; self.holder = holder; self.app = app
    }

    /// The state as this build reads it: one of `states`, an unknown one as `off`.
    public var knownState: String { Self.states.contains(state) ? state : Self.off }
    /// The device sends frames.
    public var wanted: Bool { state == Self.inUse }
}

/// Kind 16's `hdr` (HDR.swift), the same for every connection: from a Mac that can stream HDR, nil from any other. Plain
/// strings, never enums, as everything in kind 16.
public struct HDRState: Codable, Hashable, Sendable {
    /// What streams now: "pq"; nil while it is today's picture.
    public var running: String?
    /// HDR is chosen, and this connected device's screen can't show it, so every device gets today's picture: its name;
    /// "" for one that has none yet. Nil when none stands in the way.
    public var without: String?
    /// The encoder can't hold the stream's rate in HDR: about how many frames a second it does. Nil while it holds it.
    public var keepsUpAt: Int?
    /// The words this Mac offers for the choice (HDRChoice.offered): "off" and "pq".
    public var choices: [String]?

    public init(running: String? = nil, without: String? = nil, keepsUpAt: Int? = nil, choices: [String]? = nil) {
        self.running = running; self.without = without; self.keepsUpAt = keepsUpAt; self.choices = choices
    }
}

/// Host → device (`.hostSettings`): on connect (right after the window list), whenever it changes,
/// and, with `answering` set, as the reply to one device's `HostSettingsChange`. Each connection gets
/// its own (`away`, `link` and `sessionPaired` are the connection's, and so are `settings.bitrate`
/// and `settings.captureScale` on a host that sends `away`).
public struct HostSettingsState: Codable, Hashable, Sendable {
    /// The target: a change still waiting for its restart is already reported, because the Mac's
    /// menu checks it too. `bitrate` and `captureScale` are the quality this connection's controls
    /// set: the away quality for a connection the Mac counts as away (`away.thisConnectionAway`),
    /// the home quality for any other, so a pick is answered in the field it asked about, from an
    /// older device too.
    public var settings: StreamSettings
    /// Sill.app saves changes; SillHost keeps them until it quits.
    public var persistent: Bool
    /// False: this host cannot run the virtual display at all (SillHost without --virtual-display).
    public var virtualDisplayAvailable: Bool
    /// Why the virtual display is unavailable or not working; nil when nothing is wrong.
    public var virtualDisplayNote: String?
    /// The hardware encoder did not answer (busy or stuck): streams run on the software encoder at
    /// up to 60 fps at Standard until the host finds it keeping up with the stream again (it
    /// checks every 30 s while a device is connected, backing off to 300 s; hosts before
    /// 2026-09-25 kept it until they restarted), and a new state then says false. `settings` can
    /// meanwhile say 120 fps and Retina while `stream` says what runs.
    public var softwareEncoder: Bool
    /// Nil while nothing streams.
    public var stream: RunningStream?
    /// Only in the reply to one device: the token of the change it answers.
    public var answering: Int?
    /// Away from home: nil from a host without an identity (SillHost without --remote or
    /// --pairing), and from older hosts.
    public var away: AwayQuality?
    /// This connection's link while it cannot keep up; nil while it does, and from older hosts.
    public var link: LinkReport?
    /// Why no sound comes although Send Audio is on ("Couldn’t capture the sound of Safari: …"); nil
    /// while all is well, while Send Audio is off, and from hosts without sound. The Mac's, the same
    /// for every connection.
    public var audioNote: String?
    /// This connection's key is on the Mac's trust list now: a paired device, which alone changes
    /// Direct Wireless (`HostSettingsChange.directWireless`; at home: away from home the Mac refuses
    /// it whatever this says). False for an unpaired key at a door that lets any device in (Require
    /// pairing off) and at a plain door (SillHost without --pairing), which sees no key; true
    /// through the remote door, which admits only paired keys. Recomputed with the trust list, so a
    /// device that pairs during its session hears true. Nil from hosts before 2026-10-29, which took
    /// Direct Wireless from any session at home. The connection's own, like `away` and `link`.
    public var sessionPaired: Bool?
    /// The Virtual Desktop as this connection sees it (`VirtualDesktopState`): nil from a host without it, which sends
    /// `settings.virtualDesktop` nil too. Named so beside the settings' Bool `virtualDesktop` (the overview of
    /// 2026-11-18, clash 7). The connection's own, like `sessionPaired`. Set after the initializer, as the window list's
    /// `keyRepeat`.
    public var virtualDesktopState: VirtualDesktopState?
    /// The Frame Rate limits this Mac takes from a device (`SettingsChoices.maxFPS`): from Sill for Mac 0.7.1 on, 30, 60
    /// and 120 (#489), and 40 and 80 from the first with them (2026-12-27; 90 in test builds of that week); nil from Macs before, which take 60 and 120 alone and
    /// refuse the others. A device offers exactly these (`SettingsChoices.frameRates(offered:)`), so it never asks an older Mac
    /// for 30, 40 or 80; an older device shows a 30, 40 or 80 this Mac holds as it shows any other value it does not offer: no
    /// segment selected. Set after the initializer, as
    /// `virtualDesktopState`.
    public var frameRates: [Int]?
    /// The Quality choices this Mac takes from a device, by their bitrates (`SettingsChoices.bitrate`): from Macs with Very Low
    /// on; nil from Macs before, which take every other and refuse Very Low ("bitrate 1500000"). A device offers exactly those
    /// it knows of these (`SettingsChoices.qualities(offered:)`), as `frameRates`; an older device skips the key, offers no Very
    /// Low, and names one this Mac holds by its bitrate, as any it does not know. Set after the initializer.
    public var qualities: [Int]?
    /// This connection's microphone (`MicrophoneState`, Microphone.swift): whether the Mac wants its sound
    /// now, and why not. From a host whose window list says `microphone`, at connect and on every change;
    /// nil from every other and while the list leaves `microphone` out. The connection's own, like
    /// `sessionPaired`. Set after the initializer, whose parameters stay as they were.
    public var microphone: MicrophoneState?
    /// This connection's camera (`CameraState`, Camera.swift): whether the Mac wants its frames now, and
    /// why not. From a host whose window list says `camera`, at connect and on every change; nil from every
    /// other and while the list leaves `camera` out. The connection's own, like `sessionPaired`. Set after
    /// the initializer, whose parameters stay as they were.
    public var camera: CameraState?
    /// Which of this Mac's own links this connection came in on, as only the Mac can tell (`CameIn`'s words, plain strings:
    /// one a device does not know says nothing to it). From Sill for Mac 0.7.1 on, in every state while the Mac knows; nil
    /// from Macs before, on loopback and away from home. The connection's own, like `sessionPaired`. A device's Stats for
    /// Nerds says it, and one that is on this Mac's Ethernet already is not moved there (DiscoveryPolicy.pathPlan). Set
    /// after the initializer, whose parameters stay as they were.
    public var cameInOn: String?
    /// What HDR does now (HDR.swift): only from a Mac that can stream it. Set after the initializer.
    public var hdr: HDRState?
    /// The settings nobody has chosen at this Mac yet, by their names here ("virtualDesktop": SetupCarry.carried): what a new
    /// person picked on their device before any Mac applies to these alone (`HostSettingsChange.firstSetup`). Empty once all were
    /// chosen. Nil from Sill for Mac before 0.8 and from a host that saves nothing (the CLI), which are sent no such answer. The
    /// same for every connection. Set after the initializer.
    public var unchosen: [String]?

    /// `cameInOn`'s words.
    public enum CameIn {
        public static let cable = "cable", ethernet = "ethernet", wifi = "wifi", direct = "direct"
    }

    public init(settings: StreamSettings, persistent: Bool, virtualDisplayAvailable: Bool,
                virtualDisplayNote: String? = nil, softwareEncoder: Bool, stream: RunningStream? = nil,
                answering: Int? = nil, away: AwayQuality? = nil, link: LinkReport? = nil, audioNote: String? = nil,
                sessionPaired: Bool? = nil) {
        self.settings = settings; self.persistent = persistent
        self.virtualDisplayAvailable = virtualDisplayAvailable; self.virtualDisplayNote = virtualDisplayNote
        self.softwareEncoder = softwareEncoder; self.stream = stream; self.answering = answering
        self.away = away; self.link = link
        self.audioNote = audioNote
        self.sessionPaired = sessionPaired
    }
}

/// The Virtual Desktop as one connection sees it (`HostSettingsState.virtualDesktopState`; phase 2b of
/// docs/virtual-desktop-plan.md as revised 2026-11-18): whether this Mac can make it now and why not, whether the stream
/// shows it, and the size and rate it has, or would have for this device. Plain values: a device reads a note it does
/// not know as words to show. Phase 3 adds the sizes and rates offered, optional.
public struct VirtualDesktopState: Codable, Hashable, Sendable {
    /// This Mac can make it now: the private API, the AppKit loop, Screen Recording, this session on the console, the
    /// guard for #380 clear.
    public var available: Bool
    /// Why it cannot, in the Mac's words ("Needs Screen Recording"), or what it is doing; nil while all is well.
    public var note: String?
    /// The stream shows it now.
    public var shown: Bool
    /// Its size in points and scale (`size(widthPt:heightPt:scale:)`, "1218x800@2"): the one it has while it exists, else
    /// the one it would have for this device; nil before this device has sent its size.
    public var size: String?
    /// Its refresh rate in Hz, the same way.
    public var hz: Int?
    /// Its size is a device's (Sill for Mac's Settings › Displays, "This device", the default): it follows the space the
    /// picture has there. False with a size the person chose on the Mac, or the main display's. A device whose picture's
    /// pane takes the picture's own shape (the iPhone Duo open flat and upright: DuoPane) must not take one it gave the
    /// Mac itself. Said while the switch is on, by Macs from 0.7.1 on; nil from one before (a device takes it as true),
    /// and an older device skips it. Set after the initializer, whose parameters stay as they were.
    public var matchesDevice: Bool?

    public init(available: Bool, note: String? = nil, shown: Bool, size: String? = nil, hz: Int? = nil) {
        self.available = available; self.note = note; self.shown = shown; self.size = size; self.hz = hz
    }

    /// "1218x800@2": a size in points and its scale, as `size` gives it and phase 3's sizes will.
    public static func size(widthPt: Int, heightPt: Int, scale: Int) -> String { "\(widthPt)x\(heightPt)@\(scale)" }

    /// `size`'s parts, for a device's words ("1218 × 800"); nil for anything else.
    public static func parse(_ size: String) -> (widthPt: Int, heightPt: Int, scale: Int)? {
        let at = size.split(separator: "@", omittingEmptySubsequences: false)
        guard at.count == 2, let scale = Int(at[1]), scale > 0 else { return nil }
        let wh = at[0].split(separator: "x", omittingEmptySubsequences: false)
        guard wh.count == 2, let w = Int(wh[0]), let h = Int(wh[1]), w > 0, h > 0 else { return nil }
        return (w, h, scale)
    }
}

/// Device → host (`.changeSettings`): only the fields one control changed, as absolute values
/// ("set the frame rate limit to 60", never "toggle"), so sending the same change twice gives the
/// same result. A nil field is left as it is. The host answers every decodable change with one
/// `HostSettingsState` to that device alone, carrying `token` as `answering`.
public struct HostSettingsChange: Codable, Hashable, Sendable {
    /// Chosen by the device: strictly increasing for its process, never reset. Nil (a test
    /// client) is still applied, and answered without `answering`.
    public var token: Int?
    public var maxFPS: Int?
    public var bitrate: Int?
    public var captureScale: Double?
    public var prioritizeSpeed: Bool?
    public var virtualDisplay: Bool?
    /// Taken only from a paired device at home (`HostSettingsState.sessionPaired`): a host from
    /// 2026-10-29 refuses it, on or off, from an unpaired session and from away, and its answer keeps
    /// the Mac's value; one before took it from any session at home.
    public var directWireless: Bool?
    /// Send Audio from a device's Settings panel: a host applies it for every device, on or off, from
    /// either door, and Sill.app saves it as a menu click (Noah, 2026-10-27: docs/audio-plan.md's Q8 as
    /// revised). The beta's hosts (2026-10-20 to 27) refused it, on or off, and named it in their log
    /// ("send audio (set on this Mac only)"), so a device's switch went back to the Mac's value.
    public var sendAudio: Bool?
    /// The Virtual Desktop from a device's Settings panel (phase 2b): taken only from a paired session, home or away
    /// (`HostSettingsState.sessionPaired`), on or off, for every device; refused with a line from any other, its answer
    /// keeping the Mac's value. A device sends it only to a host that reported it (`StreamSettings.virtualDesktop`
    /// non-nil); a host before 2b would drop it.
    public var virtualDesktop: Bool?
    /// Open Apps on the Virtual Desktop from a device's Settings panel (2026-11-29), as `virtualDesktop` is: taken only
    /// from a paired session, home or away, on or off, for every device; refused with a line from any other, its answer
    /// keeping the Mac's value. A device sends it only to a host that reported it (`StreamSettings.virtualDesktopApps`
    /// non-nil); a host before it would drop it.
    public var virtualDesktopApps: Bool?
    /// Fill the Picture from a device's Settings (issue #518): applied for every device, on or off, from either door, and
    /// saved by Sill.app as a menu click. A device sends it only to a host that reported it (`StreamSettings.fillPicture`
    /// non-nil); a host before it would drop it. Set after the initializer.
    public var fillPicture: Bool?
    /// HDR from a device's Settings (HDR.swift): one of `HDRChoice`'s words, taken only from a paired session, home or away,
    /// and by a Mac that can. A device sends it only to a host that reported it (`StreamSettings.hdr` non-nil). Set after
    /// the initializer.
    public var hdr: String?
    /// True: not a control's change but what a new person picked in the first-time setup before any Mac (SetupCarry): the host takes
    /// only what it named in `HostSettingsState.unchosen`, and of that only what travels so. A device sends it only to a host that
    /// said `unchosen` on this connection: one that does not know the word would take the change over a person's choice. Set after
    /// the initializer; `isEmpty` and `applied(to:)` leave it out, since it changes nothing by itself.
    public var firstSetup: Bool?

    public init(token: Int? = nil, maxFPS: Int? = nil, bitrate: Int? = nil, captureScale: Double? = nil,
                prioritizeSpeed: Bool? = nil, virtualDisplay: Bool? = nil, directWireless: Bool? = nil,
                sendAudio: Bool? = nil, virtualDesktop: Bool? = nil, virtualDesktopApps: Bool? = nil) {
        self.token = token; self.maxFPS = maxFPS; self.bitrate = bitrate; self.captureScale = captureScale
        self.prioritizeSpeed = prioritizeSpeed; self.virtualDisplay = virtualDisplay
        self.virtualDesktopApps = virtualDesktopApps
        self.virtualDesktop = virtualDesktop
        self.directWireless = directWireless
        self.sendAudio = sendAudio
    }

    /// All setting fields nil (the token does not count).
    public var isEmpty: Bool {
        maxFPS == nil && bitrate == nil && captureScale == nil && prioritizeSpeed == nil && virtualDisplay == nil
            && directWireless == nil && sendAudio == nil && virtualDesktop == nil && virtualDesktopApps == nil
            && fillPicture == nil && hdr == nil
    }

    /// `s` with this change laid over it: the device's merge (its ledger, and the DEBUG mock's
    /// answer). The host never calls it: it keeps only what `DeviceSettings.accepted` whitelists
    /// and merges with `HostConfig.applying`, so a new field goes into all three (see the list at
    /// the top of this file).
    public func applied(to s: StreamSettings) -> StreamSettings {
        var r = s
        if let v = maxFPS { r.maxFPS = v }
        if let v = bitrate { r.bitrate = v }
        if let v = captureScale { r.captureScale = v }
        if let v = prioritizeSpeed { r.prioritizeSpeed = v }
        if let v = virtualDisplay { r.virtualDisplay = v }
        if let v = directWireless { r.directWireless = v }
        if let v = sendAudio { r.sendAudio = v }
        if let v = virtualDesktop { r.virtualDesktop = v }
        if let v = virtualDesktopApps { r.virtualDesktopApps = v }
        if let v = fillPicture { r.fillPicture = v }
        if let v = hdr { r.hdr = v }
        return r
    }
}

/// What a device may pick: exactly the Mac menu's choices. The host checks every change against
/// these. The Mac itself can hold other values (a `defaults write`, a launch argument); a device
/// shows those read-only and can replace them with one of these, never set one itself.
public enum SettingsChoices {
    /// Ascending, as the Mac's menu and Settings list them. 30 is new in 0.7.1 (#489), 80 after it, a step for a Mac whose encoder does
    /// not hold 120: a host says which it takes in `HostSettingsState.frameRates`. It was to be 90 (2026-12-24) until Noah, 2026-12-27,
    /// saw that no iPhone's screen has a 90: "So instead of 90 let's shoot for 80 for native 80 fps promotion". And 40, half of it and a third of 120: "80 and 40 should both
    /// come around."
    public static let maxFPS = [30, 40, 60, 80, 120]
    /// The rate a choice kept by a test build stands for now: 80 for its 90.
    public static func today(_ fps: Int) -> Int { fps == 90 ? 80 : fps }
    /// What a Mac took before it said (`HostSettingsState.frameRates` nil): 60 and 120.
    public static let maxFPSBefore080 = [60, 120]

    /// The Frame Rate limits a device offers a Mac: those it said it takes (`offered`), else the two every Mac has
    /// taken, and of either only those this device knows (a later Mac's 24 is never offered), ascending.
    public static func frameRates(offered: [Int]?) -> [Int] {
        let takes = Set(offered ?? maxFPSBefore080)
        return maxFPS.filter(takes.contains)
    }

    /// Those of `rates` a device's own screen shows evenly, each picture for as long as the next: 80 on an iPhone's of 120 alone, since an
    /// iPad Pro's has no 80 (Apple, "Optimizing iPhone and iPad apps to support ProMotion displays"); 40 on both; and none past what the screen has, so 30 and
    /// 60 on one of 60.
    /// `screen`: the most it refreshes at; nil: not known (`StreamFrameRate.screen`), and it counts as one of 120.
    public static func even(_ rates: [Int], screen: Int?, phone: Bool) -> [Int] {
        let hz = screen ?? 120
        return rates.filter { $0 <= hz && ($0 != 80 || (phone && hz >= 120)) && ($0 != 40 || hz % 40 == 0) }
    }
    public static let captureScale: [Double] = [2, 1]
    public static var bitrate: [Int] { QualityPreset.allCases.map(\.rawValue) }
    /// What a Mac took before it said (`HostSettingsState.qualities` nil): every quality but Very Low.
    public static let qualitiesBeforeVeryLow: [QualityPreset] = [.low, .efficient, .balanced, .high, .pro, .ultra, .extreme]

    /// The qualities a device offers a Mac: those it said it takes (`offered`), else the seven every Mac has taken, and of
    /// either only those this device knows, ascending.
    public static func qualities(offered: [Int]?) -> [QualityPreset] {
        guard let offered else { return qualitiesBeforeVeryLow }
        return QualityPreset.allCases.filter { offered.contains($0.rawValue) }
    }
}

/// Bitrate presets, per 60 fps (a 120 fps stream gets twice as much). Balanced is the CLI's value.
/// Here rather than in the app so the Mac and the device name the presets the same way. Ascending:
/// every menu and picker on both ends lists `allCases` in this order. The raw values are what the
/// defaults and kinds 16/17 carry, so a rename (Maximum became Pro) changes nothing stored or sent.
/// A new raw value is new to `SettingsChoices` too: an older host refuses it and an older device
/// shows it as "Custom — N Mbps". All stay within `HostConfig.validated()`'s 200 Mbps. Low is for a
/// slow link away from home (docs/remote-access-plan.md §7.11). Very Low, under it, is for a weak one (Noah, 2026-12-28:
/// "0.75 Mb sounds good to me!"): chosen by hand alone, never a default and never gone to by itself. It holds more than its
/// bits: Standard resolution and at most 30 fps (`captureScale(_:bitrate:)`, `maxFPS(_:bitrate:)`), which is 0.75 Mbps. A Mac
/// says it takes it in `HostSettingsState.qualities`.
public enum QualityPreset: Int, CaseIterable, Identifiable, Sendable {
    case veryLow = 1_500_000
    case low = 4_000_000, efficient = 8_000_000, balanced = 15_000_000, high = 25_000_000, pro = 40_000_000
    /// For the USB cable or very fast Wi-Fi (`fastLinkNote`).
    case ultra = 80_000_000, extreme = 150_000_000

    public var id: Int { rawValue }

    public var name: String {
        switch self {
        case .veryLow: String(localized: "Very Low", comment: "The name of a Quality of the stream, the one under Low, for weak connections")
        case .low: String(localized: "Low", comment: "The name of a Quality of the stream")
        case .efficient: String(localized: "Efficient")
        case .balanced: String(localized: "Balanced")
        case .high: String(localized: "High", comment: "The name of a Quality of the stream")
        case .pro: String(localized: "Pro")
        case .ultra: String(localized: "Ultra")
        case .extreme: String(localized: "Extreme")
        }
    }

    /// "Balanced — 15 Mbps"; "Very Low — 0.75 Mbps", what it takes at the 30 fps it keeps to.
    public var title: String {
        guard self != .veryLow else {
            return String(localized: "\(name) — \(Self.mbps(rawValue * Self.veryLowFPS / 60)) Mbps", comment: "A Quality and its rate: “Very Low — 0.75 Mbps”")
        }
        return String(localized: "\(name) — \(rawValue / 1_000_000) Mbps")
    }

    /// The most frames a second at Very Low.
    public static let veryLowFPS = 30

    /// The resolution a quality streams at with `chosen` in Resolution: Very Low's is always Standard. What is chosen is kept, and
    /// is back with the next quality.
    public static func captureScale(_ chosen: Double, bitrate: Int) -> Double { bitrate == veryLow.rawValue ? min(chosen, 1) : chosen }

    /// The most frames a second a quality streams at under a Frame Rate of `limit`: at most 30 at Very Low.
    public static func maxFPS(_ limit: Int, bitrate: Int) -> Int { bitrate == veryLow.rawValue ? min(limit, veryLowFPS) : limit }

    /// Under the rows while Very Low is chosen, on the device and in the Mac's Settings › Streaming: why Resolution and Frame
    /// Rate do nothing then.
    public static var veryLowNote: String {
        String(localized: "\(veryLow.name) is for weak connections: always Standard resolution, at most 30 fps.", comment: "The name of a Quality, “Very Low”")
    }

    /// The one sentence, in the Mac's Settings › Streaming footer and the device's Quality footer,
    /// on what the top presets need.
    public static var fastLinkNote: String {
        String(localized: "\(ultra.name) and \(extreme.name) need the USB cable or very fast Wi\u{2011}Fi; if the picture lags, step down.")
    }

    /// The label for any stored bitrate: a preset's title, or "Custom — 12 Mbps" for one set by
    /// hand (`defaults write`, a launch argument).
    public static func title(forBitrate bitrate: Int) -> String {
        QualityPreset(rawValue: bitrate)?.title ?? String(localized: "Custom — \(mbps(bitrate)) Mbps")
    }

    /// A quality in a sentence: a preset's name ("Pro"), or "12 Mbps" for a bitrate set by hand
    /// (docs/remote-bundle-plan.md §4.1: the host's log, the Mac's card and the device's callouts).
    public static func name(forBitrate bitrate: Int) -> String {
        QualityPreset(rawValue: bitrate)?.name ?? String(localized: "\(mbps(bitrate)) Mbps")
    }

    /// A quality with its resolution: "Low · Standard", "Pro · Retina", "12 Mbps · Retina". Plain
    /// spaces: a view that must keep it whole on one line spells them no-break itself.
    public static func shortTitle(bitrate: Int, captureScale: Double) -> String {
        "\(name(forBitrate: bitrate)) · \(Self.captureScale(captureScale, bitrate: bitrate) >= 1.5 ? "Retina" : String(localized: "Standard"))"
    }

    /// "15", "8.5" for a bitrate that is not whole megabits, or "0.75" for one under 1 megabit. The same text as
    /// `HostConfig.mbps` in the host, which this module cannot see.
    public static func mbps(_ bitsPerSecond: Int) -> String {
        if bitsPerSecond < 1_000_000 { return String(format: "%.2g", Double(bitsPerSecond) / 1_000_000) }
        return bitsPerSecond % 1_000_000 == 0 ? "\(bitsPerSecond / 1_000_000)"
                                       : String(format: "%.1f", Double(bitsPerSecond) / 1_000_000)
    }
}
