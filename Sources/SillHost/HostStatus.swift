import Foundation
import Observation
import StreamProtocol

/// What the host is doing, as plain values for the menu bar app: the menu, the status item and
/// Settings read it; nothing in the host reads it back. The coordinator pushes a change at the
/// moment it happens (listener state, a device in or out, its once-a-second stats, a pipeline
/// started or stopped, an encoder or virtual display fallback), so nothing polls and an idle host
/// stays idle.
///
/// Not Sendable on purpose: it lives on the main actor with `HostStatus`, and marking these
/// structs Sendable only produced warnings.
package struct HostStatusSnapshot: Equatable {
    /// The listener and its Bonjour registration.
    package enum Network: Equatable {
        case starting
        /// Listening; Bonjour has not confirmed a name yet.
        case registering
        /// The name devices see. Bonjour renames on a clash ("Noah’s MacBook Pro (2)").
        case advertising(String)
        /// --synthetic: listening but deliberately off Bonjour; test clients use this port.
        case notAdvertised(port: Int)
        /// The listener waits for a usable network (no Wi-Fi or Ethernet, Local Network denied).
        case waiting(String)
        /// The listener failed; devices cannot reach this host until Sill restarts.
        case failed(String)
    }

    /// One connected device. The name and numbers come from its ClientStats, about once a second;
    /// nil until the first report.
    package struct Device: Equatable, Identifiable {
        package let id: ObjectIdentifier
        package var endpoint: String
        /// What this Mac calls it (DeviceNames.card): a paired device's shown name ("Kitchen iPad", or the Mac's
        /// own name for it), else its model description, such as "iPad (iPad14,1)".
        package var name: String?
        package var fps: Int?
        /// What the device measured over its last second (a current client sends the medians);
        /// -1 when that second had no sample (no frame arrived, no pong came back).
        package var frameAgeMs: Int?
        package var rttMs: Int?
        /// How it reaches this Mac, as this Mac's side of its connection says (ClientLink.route): at
        /// connect, then whenever the connection's path changes. Nil when the connection does not
        /// say (loopback, a VPN, an interface of no known kind), and always on the remote door.
        /// Shown, never acted on.
        package var route: ClientLink.Route?
        /// Nil on the home door; "through Tailscale", "through your VPN", "over the internet" or "by
        /// address" on the remote door. The card shows it instead of `route` (StatusText).
        package var remoteRoute: String?
        /// Its link while it does not keep up (LinkJudge, docs/remote-bundle-plan.md §6); nil while it
        /// does. The card names it.
        package var link: LinkStatus?
        /// Its camera while it is Sill Camera's and an app on this Mac uses it (kind 16's `inUse`,
        /// docs/camera-plan.md §11): the app's name, "" when Sill Camera cannot tell; nil otherwise. The
        /// card's camera line and Settings › Streaming's camera line say it.
        package var camera: String?
        /// It records the stream, as its last report said (`ClientStats.recording`, #284). The menu's
        /// headline and its row say so (StatusText); shown, never acted on (RecordingNotice).
        package var recording: Bool
        /// Its model description from its hello and stats ("iPad (iPad14,1)"): the card's symbol, and what the
        /// header cuts to "iPad" when it is also the name (DeviceNames.short). Nil until its hello or first stats.
        package var model: String?
        /// Its microphone is Sill Microphone's input now (MicrophoneReceiver: the holder, while an app records from
        /// it). The menu's line and its row say so (StatusText).
        package var microphone: Bool
        /// The Mac refuses its microphone for a minute (MicrophonePolicy.Host.refusedFor): the menu says so.
        package var microphoneRefused = false
        /// Its key's fingerprint, as `PairedDeviceSummary.id` names a paired device; nil on a plain door.
        package var pairedID: String?
        /// Whether its connection's key exchange was quantum-safe, as this Mac's own observer read it (KeyExchange;
        /// docs/post-quantum-plan.md, step 2): Settings › Devices says it. Nil where the hellos were not read, and on a
        /// plain door. Shown, never acted on.
        package var keyExchange: KeyExchange?
        /// Whether it proved its post-quantum identity on this connection (QuantumDesk; step 3).
        package var quantumStanding = QuantumIdentity.Standing.none
        /// When this connection began.
        package var since: Date?

        package init(id: ObjectIdentifier, endpoint: String, name: String? = nil, fps: Int? = nil,
                     frameAgeMs: Int? = nil, rttMs: Int? = nil, route: ClientLink.Route? = nil, remoteRoute: String? = nil,
                     link: LinkStatus? = nil, recording: Bool = false, microphone: Bool = false) {
            self.id = id; self.endpoint = endpoint; self.name = name
            self.fps = fps; self.frameAgeMs = frameAgeMs; self.rttMs = rttMs
            self.route = route; self.remoteRoute = remoteRoute; self.link = link
            self.recording = recording
            self.microphone = microphone
        }
    }

    /// A device's link that does not keep up, as the card shows it: behind (the link cannot carry
    /// the running quality) or stalled (nothing gets through either way), what was withheld, the
    /// quality, what the link carried, and what would fit.
    package struct LinkStatus: Equatable {
        package enum State: Equatable { case behind, stalled }
        package var state: State
        package var withheld: Int
        /// The running quality's bitrate, per 60 fps.
        package var bitrate: Int
        package var carriedKbps: Int?
        package var suggestedBitrate: Int?
        package var suggestedCaptureScale: Double?

        package init(state: State, withheld: Int, bitrate: Int, carriedKbps: Int? = nil,
                     suggestedBitrate: Int? = nil, suggestedCaptureScale: Double? = nil) {
            self.state = state; self.withheld = withheld; self.bitrate = bitrate; self.carriedKbps = carriedKbps
            self.suggestedBitrate = suggestedBitrate; self.suggestedCaptureScale = suggestedCaptureScale
        }
    }

    /// The running pipeline, as it was last started.
    package struct Stream: Equatable {
        package enum Kind: Equatable { case window, desktop, testPattern }
        package var kind: Kind
        /// "Safari — Apple Developer", "Whole Desktop" or "Test Pattern".
        package var title: String
        package var width: Int
        package var height: Int
        package var fps: Int
        package var mbps: Int
        /// Captured from the virtual display (the window was staged there).
        package var onVirtualDisplay: Bool
        package var softwareEncoder: Bool
        /// The Desktop, on Sill's own display for a Mac with no working screen (`sillDisplay`).
        package var onSillDisplay: Bool

        package init(kind: Kind, title: String, width: Int, height: Int, fps: Int, mbps: Int,
                     onVirtualDisplay: Bool, softwareEncoder: Bool, onSillDisplay: Bool = false) {
            self.kind = kind; self.title = title; self.width = width; self.height = height
            self.fps = fps; self.mbps = mbps; self.onVirtualDisplay = onVirtualDisplay
            self.softwareEncoder = softwareEncoder; self.onSillDisplay = onSillDisplay
        }
    }

    package var network: Network = .starting
    /// The last Connection Test with a device (docs/connection-test-plan.md), for Settings › Devices.
    package var connectionTest: ConnectionTestNote?
    package var devices: [Device] = []
    /// What each connected paired device's connection is, by its `PairedDeviceSummary.id` (Settings › Devices); two
    /// connections of one device (a move under way): the later one's. `word`: a route's, as the menu's card says it.
    package func connections(word: (Device) -> String?) -> [String: ConnectionFacts] {
        devices.reduce(into: [:]) { out, d in
            if let id = d.pairedID { out[id] = ConnectionFacts(exchange: d.keyExchange, standing: d.quantumStanding, route: word(d), since: d.since) }
        }
    }
    package var stream: Stream?
    /// Frames the encoder put out in the last stats second (the stats line's `enc.out`).
    package var encodedFPS = 0
    /// The hardware encoder did not answer (launch probe or a hang): the software encoder carries
    /// every stream until a re-check finds the hardware keeping up with the stream (every 30 s
    /// while a device is connected, backing off to 300 s), which clears it.
    package var softwareEncoder = false
    /// With `softwareEncoder`: so many checks have not got their frame back that the encoder is
    /// stuck, not busy, and the re-check has stopped probing it (a restart of the Mac fixes that).
    /// Cleared as soon as one of those frames comes back.
    package var hardwareEncoderStuck = false
    /// A capture macOS stopped (CaptureRestart): what the host does about it while nothing streams ("macOS stopped the
    /// capture. Starting it again…", "… Quit and reopen Sill to stream again."); nil while there is nothing to say.
    package var captureNote: String?
    /// The virtual display setting as the host runs it.
    package var virtualDisplayOn = false
    /// Why the virtual display is off for this run: the private API is missing, or the system took
    /// the display away too often. Nil when it is available.
    package var virtualDisplayProblem: String?
    /// `virtualDisplayProblem` is the private API check (nothing to retry until macOS changes).
    package var virtualDisplayAPIMissing = false
    /// Why the last pick streamed the real window instead of the virtual display; cleared by the
    /// next successful stage.
    package var lastStageFailure: String?
    /// Sill's own display for a Mac with no working screen, while it exists (PR #200: made when a device shows the
    /// Desktop, then kept with devices or none until a real screen has worked 2 s, its switch is turned off, the session
    /// goes off console or Sill quits): its size as it came up, its rate, and whose screen it is sized to. The card's
    /// source row and Settings › Virtual Display say so. Nil while there is none.
    package var sillDisplay: SillDisplay?
    /// The Virtual Desktop: whether this Mac can make it now and why not, and whether the Desktop shows it (phase 2b).
    package var virtualDesktop = VirtualDesktop()
    /// HDR (HDRPolicy): whether this Mac can stream it, and what it does now.
    package var hdrAvailable = false
    package var hdr = HDRState()
    /// The guard for #380 holds (DisplayMakeGuard): Sill stopped while making a display two runs in a row, and makes none
    /// by itself until the person chooses Try Again in Settings › Virtual Display.
    package var displayMakeHeld = false
    /// --synthetic: the Desktop is a test pattern and the host is not advertised.
    package var synthetic = false
    /// Remote access, on a host with an identity (Sill.app, SillHost --remote); nil otherwise.
    package var remote: RemoteStatus?
    /// Away from home (docs/remote-bundle-plan.md §5): at least one device is connected and every
    /// connected device is away, so the away quality is the target. The menu's Quality subtitle
    /// and the Streaming pane say so.
    package var away = false
    /// The off-console view applies (docs/off-console-plan.md): another user is on this Mac's screen and devices
    /// see this session anyway, to look at. The card says so under its header.
    package var offConsoleView = false
    /// The game controllers this Mac makes for devices' controllers now (PadHub), one entry a player in its order:
    /// "1: iPad (Xbox Wireless Controller)". Empty while none plays.
    package var controllerPlayers: [String] = []
    /// Transfers of files from devices running now (FileHub, docs/files-plan.md §7.1): while any is, Sill.app
    /// keeps the Mac from idle sleep, at home too, as for a device away (AppModel's App Nap hold).
    package var fileTransfers = 0
    /// Sill's menu's Send Files to ‹device›… (FilesMenu): the devices it may offer files to now, in the order
    /// they connected, each by its connection and its short name. Empty while Share files with devices is off,
    /// on a host that gives no files (the CLI, a test host without its pick), or with no such device.
    package var fileTargets: [FileTarget] = []

    /// Each transfer either way as Sill's menu shows it (FilesMenu.Transfer), in the order they began, by session;
    /// one that ended stays FilesMenu.endShownFor.
    package var fileActivity: [FileActivity] = []

    /// One session's transfer one way, as Sill's menu shows it.
    package struct FileActivity: Equatable {
        package let id: ObjectIdentifier
        package var transfer: FilesMenu.Transfer

        package init(id: ObjectIdentifier, transfer: FilesMenu.Transfer) { self.id = id; self.transfer = transfer }
    }

    /// A device Sill's menu may send files to: its connection as the menu shows it, and its paired key, which says whose
    /// the files are if the connection is another by the time they are chosen (FilesMenu.route).
    package struct FileTarget: Equatable {
        package let id: ObjectIdentifier
        package let key: Data
        package var name: String

        package init(id: ObjectIdentifier, key: Data, name: String) { self.id = id; self.key = key; self.name = name }
    }
    /// The Mac's sound while it is wanted (Send Audio on, something streams, a device plays it); nil
    /// otherwise.
    package var audio: Audio?
    /// Sill Microphone's setup (SillMicrophoneFeed, MicrophoneSetup): Sill.app's Settings and Permissions show it;
    /// nil on a host without the feed (the CLI, a test host).
    package var microphoneSetup: MicrophoneSetup.State?
    /// What Settings says of Sill Microphone's sound when it keeps stopping (MicrophoneSetup.Copy.restless); nil otherwise.
    package var microphoneTrouble: String?
    /// What the macOS firewall does to devices connecting to this host (FirewallRule), as last asked:
    /// at launch, when the listener comes up, when Sill.app's menu or Settings › General opens, when a
    /// device gets in while it said none could. Nil before the first answer. While it blocks them,
    /// Settings › General shows why with the Terminal command that unblocks Sill, and the menu says
    /// "Devices Can’t Connect".
    package var firewall: FirewallRule.Verdict?
    /// Direct Wireless Connection is on and rests, because a device is connected another way (DirectRest): the
    /// menu's subtitle under its item.
    package var directResting = false
    /// This Mac's radio leaves its Wi-Fi network for moments now, for peer-to-peer Wi-Fi (RadioAir), and a device connected over that
    /// Wi-Fi feels it: Settings › Devices says so (ConnectionTest.Words.radioLeaves), only while it is so.
    package var radioLeaves = false
    /// Lock this Mac when the last device leaves (PrivacyLock; docs/privacy-mode-plan.md, part 1): Settings › Devices'
    /// warning under the switch, and whether a wait runs, for Sill.app's App Nap hold.
    package var privacyLock = PrivacyLockStatus()
    /// Darken this Mac's screen (PrivacyScreen; docs/privacy-mode-plan.md, part 2): its black windows are up. Sill.app's
    /// App Nap hold reads it, so the wait's ticks and the watchdog's beats keep their time with no device left.
    package var privacyDark = false
    /// The device that turned Stay Awake on with a key of its row (kind 67), while this Mac is kept awake by it; Sill's menu
    /// has a line to turn it off. Nil otherwise.
    package var stayAwake: String?
    /// How Documents, Desktop and Downloads went the last time the Open key had them opened (MacFolders), and whether a folder
    /// is being opened now: Settings › Permissions' row.
    package var openFolders = MacFolders()
    package var folderOut = false

    /// Sill's own display for the Desktop, as the card and Settings show it: a Mac with no working screen's, or the Virtual
    /// Desktop (one display in two roles, docs/virtual-desktop-plan.md §1; `virtualDesktop`).
    package struct SillDisplay: Equatable {
        package var widthPt: Int
        package var heightPt: Int
        package var scale: Int
        package var hz: Int
        /// The device it was sized to ("iPad mini"); nil when none had said its size (VirtualDesktopSize.fallback).
        package var device: String?
        /// It is the Virtual Desktop (phase 2b, VirtualDesktopLife's role), not the display of a Mac with no screen.
        package var virtualDesktop: Bool

        package init(widthPt: Int, heightPt: Int, scale: Int, hz: Int, device: String? = nil, virtualDesktop: Bool = false) {
            self.widthPt = widthPt; self.heightPt = heightPt; self.scale = scale; self.hz = hz; self.device = device
            self.virtualDesktop = virtualDesktop
        }
    }

    /// The Virtual Desktop (phase 2b; HostConfig.virtualDesktop) as Sill.app's Settings, menu and card show it, and as kind
    /// 16 tells each device: whether this Mac can make it now (`note` nil) and why not (VirtualDesktopWords.note), and
    /// whether the Desktop shows it now. Its size and rate, while it exists, are `sillDisplay`'s.
    package struct VirtualDesktop: Equatable {
        package var available = false
        package var note: String?
        package var shown = false
        /// The devices connected that say their screen, as its budget counts them (part B: VirtualDesktopBudget): Sill.app
        /// keeps each, so Settings › Displays knows which get a chosen size as it is and which scaled.
        package var devices: [VirtualDesktopBudget.Device] = []
        /// What this Mac's encoder carries of the chosen size and rate (`encoderFor`, "2752x2064@2:120"), for the note beside
        /// it (VirtualDesktopBudget.encoderNote); nil before it is known, and for This device and the main display's.
        package var encoder: VirtualDesktopBudget.Encoder?
        package var encoderFor: String?

        package init(available: Bool = false, note: String? = nil, shown: Bool = false, devices: [VirtualDesktopBudget.Device] = [],
                     encoder: VirtualDesktopBudget.Encoder? = nil, encoderFor: String? = nil) {
            self.available = available; self.note = note; self.shown = shown
            self.devices = devices; self.encoder = encoder; self.encoderFor = encoderFor
        }
    }

    /// The Mac's sound as the menu's card and Settings show it.
    package struct Audio: Equatable {
        /// "Safari", "Whole Mac" or "Test Tone".
        package var source: String
        /// How many devices get it: 0 while it starts, and while it fails.
        package var devices: Int
        /// Why there is none: "couldn’t capture the sound of Safari: …". Nil while all is well.
        package var problem: String?
        /// macOS left a start of the sound without an answer, and none is asked for until a device connects again
        /// (AudioNoAnswer): the one problem that may hold up the picture too (#706).
        package var leftOff: Bool

        package init(source: String, devices: Int, problem: String? = nil, leftOff: Bool = false) {
            self.source = source; self.devices = devices; self.problem = problem; self.leftOff = leftOff
        }

        /// The devices' words for the problem (kind 16's `audioNote`): "Couldn’t capture the sound of
        /// Safari: …."
        package var note: String? {
            guard let p = problem, let first = p.first else { return nil }
            return first.uppercased() + p.dropFirst() + "."
        }
    }

    /// Devices connected through the remote door: while any is, the app keeps the Mac from idle
    /// sleep (it could not be woken from away).
    package var remoteDeviceCount: Int { devices.filter { $0.remoteRoute != nil }.count }

    package init() {}
}

extension HostStatusSnapshot.Stream {
    /// The running pipeline as a device sees it (kind 16's `stream`).
    var wire: RunningStream {
        RunningStream(width: width, height: height, fps: fps, mbps: mbps, onVirtualDisplay: onVirtualDisplay)
    }
}

/// Lock this Mac when the last device leaves (PrivacyLock, PrivacyPolicy; docs/privacy-mode-plan.md, part 1), as
/// Settings › Devices shows it and Sill.app's App Nap hold reads it.
package struct PrivacyLockStatus: Equatable {
    /// The switch as the host runs it.
    package var on = false
    /// A wait after the last device left, or a lock's confirmation, runs: Sill.app holds App Nap off meanwhile, so
    /// the wait's ticks keep their time.
    package var pending = false
    /// Why this Mac had no display a device could type its password at when Sill last looked (rule 10, issue #298); nil
    /// when it had one.
    package var noDisplay: PrivacyPolicy.NoDisplay?
    /// Why the last lock did not happen, in Settings' words; nil once one did, and before any.
    package var failure: String?

    package init() {}

    /// The warning under the switch while it is on (PrivacyPolicy.warning).
    package var warning: String? { PrivacyPolicy.warning(on: on, noDisplay: noDisplay, failure: failure) }
}

/// Both doors' pairing and the remote door as the Mac's panes and menu show them. Never a pairing
/// code or secret: those reach the app and the CLI only through `RemoteAccess.onPairingOffer`.
package struct RemoteStatus: Equatable {
    /// The home door (docs/home-pairing-plan.md §4.10): plain (the CLI without --pairing), TLS with
    /// pairing required or open to any device, or unavailable, with why (no identity: the keychain
    /// failed, so there is no home listener at all).
    package enum HomeDoor: Equatable {
        case plain, pairingRequired, open
        case unavailable(String)
    }
    /// A device asked to pair and no window shows its code by itself (the Mac locked, or the ask
    /// limits), or a window shows its code (one its ask opened, or one the Mac's user opened from
    /// this request): the menu's "‹device› Wants to Pair", for 5 minutes after the ask, less once
    /// that device pairs or, for "showing", once the window closes. Never for an ask from this Mac.
    package struct PairingRequest: Equatable {
        /// The device's own name, cleaned: "iPad (iPad14,1)".
        package var name: String
        package var at: Date
        /// "showing" (a window it opened is up), "locked" or "limit" (quiet, or too many windows).
        package var reason: String
        /// The menu's words for the device (DeviceNames.asker): "“Den”", "iPad"; nil: the short of `name`.
        package var asker: String?
        package init(name: String, at: Date, reason: String, asker: String? = nil) {
            self.name = name; self.at = at; self.reason = reason; self.asker = asker
        }
        /// How long the menu shows it.
        package static let shownFor: TimeInterval = 300
    }

    /// An iPhone or iPad on the USB cable waits for Allow or Don't Allow on this Mac (CableAsk): the window's question and
    /// the menu's "‹device› Wants to Pair", for as long as it is up.
    package struct CableQuestion: Equatable {
        /// Which question the answer is for.
        package var id: Int
        /// The name the device gives itself, in quotes; nil when it gives none.
        package var asker: String?
        /// "iPhone" or "iPad", as the cable says it.
        package var kind: String
        package init(id: Int, asker: String?, kind: String) { self.id = id; self.asker = asker; self.kind = kind }
    }

    package enum Listener: Equatable {
        case off
        case listening(Int)
        /// EADDRINUSE: another app has the port; retried every 30 s and on network changes.
        case portInUse(Int)
        case failed(String)
    }
    /// The router's own internet address, asked read-only while the internet switch is on.
    package enum Router: Equatable {
        case off, asking
        case address(String)
        /// The router's address is itself in 100.64/10: the provider shares it among many homes.
        case carrierNAT(String)
        /// The router sits behind another router (a private address, or kDNSServiceErr_DoubleNAT).
        case doubleNAT
        case noAnswer
    }
    package enum Pairing: Equatable {
        case closed
        /// `byDevice`: a device opened it by asking (shown in front without the keyboard).
        case open(requestedBy: String?, expiresAt: Date, triesLeft: Int, lastWrongFrom: String?, byDevice: Bool)
        /// The last window paired this device (its name).
        case paired(String)
        /// Five wrong codes.
        case stopped
        case expired
    }

    package var remoteAccess: Bool
    package var internetAccess: Bool
    package var listener: Listener
    /// In dial order, as kind 18 carries them.
    package var addresses: [MacAddress]
    /// Named VPN services with no address: "Tailscale" shows as "Tailscale — Not connected".
    package var vpnDown: [String]
    /// This network's address, for the port-forward instruction and the typed pairing path.
    package var lanAddress: String?
    package var router: Router
    /// The address name setting, as shown.
    package var addressName: String
    package var pairing: Pairing
    package var paired: [PairedDeviceSummary]
    /// "The keychain couldn’t be used: …" when the identity could not be loaded.
    package var identityProblem: String?
    package var homeDoor: HomeDoor
    package var pairingRequest: PairingRequest?
    package var cableQuestion: CableQuestion?
    /// When the home door last refused a source's third plain try within a minute (an older Sill,
    /// DoorPolicy.olderSillTry: a TLS 1.2 client fails the same way, but once), for the menu's
    /// "An iPhone or iPad Needs Sill Updated" (10 minutes from it).
    package var olderDeviceAt: Date?
    /// Devices' connections stall one after another before Sill sees a byte of them, with none through since
    /// (StallRun, issue #314): the menu's "Devices Can’t Finish Connecting", until one gets in or ten minutes
    /// pass without another.
    package var connectionsStall = false

    package init(remoteAccess: Bool = false, internetAccess: Bool = false, listener: Listener = .off, addresses: [MacAddress] = [],
                 vpnDown: [String] = [], lanAddress: String? = nil, router: Router = .off, addressName: String = "",
                 pairing: Pairing = .closed, paired: [PairedDeviceSummary] = [], identityProblem: String? = nil,
                 homeDoor: HomeDoor = .plain, pairingRequest: PairingRequest? = nil, olderDeviceAt: Date? = nil) {
        self.remoteAccess = remoteAccess; self.internetAccess = internetAccess; self.listener = listener
        self.addresses = addresses; self.vpnDown = vpnDown; self.lanAddress = lanAddress; self.router = router
        self.addressName = addressName; self.pairing = pairing; self.paired = paired; self.identityProblem = identityProblem
        self.homeDoor = homeDoor; self.pairingRequest = pairingRequest; self.olderDeviceAt = olderDeviceAt
    }
}

/// One paired device as the pane lists it.
package struct PairedDeviceSummary: Equatable, Identifiable {
    /// The device's full fingerprint (base64url): what Remove and Rename name.
    package var id: String
    /// "5KD2Q7": the first characters of the fingerprint in Crockford form, for display.
    package var keyPrefix: String
    package var name: String
    package var model: String?
    package var pairedAt: Date
    /// "qr", "code" or "cable".
    package var method: String
    /// "with the QR code", "with a code", "over the USB cable"; nil for a method this build does
    /// not know (PairedDevice.displayMethod).
    package var displayMethod: String? { PairedDevice.displayMethod(method) }
    /// When it last connected, and how: from away ("through Tailscale") or at home ("over the USB
    /// cable", "over Wi‑Fi", "directly"…); nil when it never has (the app keeps these across
    /// launches).
    package var lastSeen: Date?
    package var lastRoute: String?
    /// What Rename's field starts with: the shown name alone, never "(iPad14,1)" (DeviceNames.shown).
    package var renameField: String?
    /// "Calls itself “Noah’s iPad”" while renamed here and the device gives itself another name (DeviceNames).
    package var callsItself: String?
    /// The menu's Use “Noah’s iPad” (or Use the Device’s Name) while renamed here; nil otherwise.
    package var useOwnTitle: String?

    package init(id: String, keyPrefix: String, name: String, model: String?, pairedAt: Date, method: String,
                 lastSeen: Date? = nil, lastRoute: String? = nil) {
        self.id = id; self.keyPrefix = keyPrefix; self.name = name; self.model = model; self.pairedAt = pairedAt
        self.method = method; self.lastSeen = lastSeen; self.lastRoute = lastRoute
    }
}

/// The observable holder of the snapshot. The coordinator writes it (main actor, only when a value
/// actually changes); SwiftUI and the app's observation loop read it.
@MainActor @Observable
package final class HostStatus {
    package internal(set) var snapshot = HostStatusSnapshot()
    /// Called right after `snapshot` really changed, never for an update that changed nothing. The
    /// coordinator re-publishes the devices' settings state from here, which is how a stream
    /// starting, an encoder fallback or a virtual display problem reaches them. It must never call
    /// `update` itself.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    init() {}

    /// Applies `change` to a copy and stores it only if something differs, so observers wake for
    /// real changes and not for every once-a-second stats report that says the same thing.
    func update(_ change: (inout HostStatusSnapshot) -> Void) {
        var next = snapshot
        change(&next)
        if next != snapshot { snapshot = next; onChange?() }
    }
}

/// A Connection Test's result and the name Sill for Mac shows for the device it was with. The name stays on this Mac.
package struct ConnectionTestNote: Codable, Equatable {
    package var report: ConnectionTest.Report
    package var device: String
    /// Where Sill.app keeps the last one (UserDefaults).
    static let key = "Sill.connectionTest"
    package init(report: ConnectionTest.Report, device: String) { self.report = report; self.device = device }
}
