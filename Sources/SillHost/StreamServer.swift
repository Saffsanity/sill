import Foundation
import Network
import StreamProtocol

/// Advertises _sill._tcp over Bonjour and pushes messages to every connected client.
/// Slow clients drop delta frames rather than building a queue (that queue is latency).
///
/// Test only, read once from the environment, never set outside a test and not in the README:
/// `SILL_TEST_SERVICE_TYPE=_silltest._tcp` registers a host that otherwise does not advertise (the
/// `--synthetic` hosts) as "Sill test ‹pid›" under that type, with the listener's own peer-to-peer
/// flag, so a dns-sd browse can check whether the registration includes AWDL while no device (they
/// browse `_sill._tcp` only) ever finds it. `SILL_TEST_SWAP_FAIL=port` makes a Direct Wireless
/// replacement's same-port bind fail as EADDRINUSE without binding, and `=all` its any-port bind
/// too, so the fallback and the listener-failure rule can be exercised without a real conflict.
/// `SILL_TEST_REGISTRATION=drop@3,wake@30,network@45`, with SILL_TEST_SERVICE_TYPE, makes the test
/// registration's refresh run (ServiceRefresh): at each second after its first registration the host
/// acts as though Bonjour removed it, the Mac woke or its network changed, and says what it does.
/// `SILL_TEST_STALLS=1` counts connections from this Mac that never finish their TLS handshake as a device's, and
/// replaces the listener for a run of them as Sill.app does (StallRun, issue #314), so a gate on loopback can watch one.
/// `SILL_TEST_PEER_TO_PEER_INTERFACE=en0` counts a client whose address is scoped to that interface
/// as one on peer-to-peer Wi-Fi, so turning Direct Wireless off disconnects it: a link-local test
/// client on en0 stands in for a device on awdl0, which no test can reach.
/// `SILL_TEST_ORIGIN=vpn|internet` makes loopback sources classify as that origin, so the origin
/// gate can refuse a test client; `SILL_TEST_REMOTE_ORIGIN=vpn|internet` does so at the remote door
/// alone, so one loopback host serves a device away from home (the remote door) beside one at home
/// (the home door, where loopback stays loopback): docs/remote-bundle-plan.md's H8 and S4. At the
/// remote door a loopback client is a relay on this Mac, away from home, without either
/// (OriginPolicy.atRemoteDoor, issue #326); `SILL_TEST_REMOTE_ORIGIN=lan` makes it this network
/// instead, a device at home that dialled the remote door ("by address"). `SILL_TEST_MIN_DEVICE_VERSION=1.2` raises the device floor
/// (DeviceGate) from "0", so the gate below runs, and `SILL_TEST_GOODBYE='<JSON>'` makes its
/// refusals send that kind 22 payload instead (a reason this build does not know, for the device's
/// tests). `SILL_TEST_LOOPBACK=1` makes both doors listen on 127.0.0.1 alone, so a test host takes
/// no connection from another machine (the Application Firewall never asks) and `lsof` shows it as
/// `127.0.0.1:PORT`: devices and test clients on this Mac, the simulator included, reach it by
/// 127.0.0.1. All are honoured only on a test host (DoorPolicy.isTestHost: one that does not
/// advertise and is not Sill.app's own executable), so a stray variable can never touch a real host.
///
/// The home door (this listener) admits only loopback, link-local (AWDL included) and this Mac's
/// own networks (OriginPolicy): a refused connection is cancelled with zero bytes from Sill and
/// only counted, one summary line a minute at most. Every client message is capped at
/// `StreamMessage.maxClientPayload`. It speaks one of three ways (`HomeDoorMode`,
/// docs/home-pairing-plan.md §4.5): plain TCP as it always has (the CLI without --pairing), its
/// origin checked at `.ready`; TLS 1.3 with both keys pinned, admitted by `Door(.home)` exactly as
/// the remote door admits (Sill.app, SillHost --pairing), with `p` in its TXT record; or not at all
/// (the identity could not be loaded: fail closed).
///
/// The device gate (DeviceGate, `gate`): with the floor above "0", a ready session on any door is
/// held unregistered until its first message, which must be a hello the floor admits; any other
/// device gets kind 22 "update" and is closed, never registered. At a TLS door (the remote door,
/// and the home door in Sill.app and SillHost --pairing) the hello is the first message inside TLS
/// and the gate runs in its Door once the key is admitted, one place for both doors; the Door then
/// judges again what changed while it was held (DoorPolicy.afterGate: the key removed, Require
/// pairing turned on, Remote Access or internet access off, the session limit; and at home Direct
/// Wireless turned off). The plain home door (the CLI without --pairing) runs it at `.ready`, Direct
/// Wireless's change included. With the floor at "0" (every build that ships so far) nothing
/// waits, and a device's hello is only logged.
///
/// Each TLS door's Door hands its admitted sessions here (`serve`), so every door shares the
/// framing, the catalog and the stream; remote clients get their own eviction (silence, a longer
/// drain backstop) and pacing, by the bytes their connection has not taken (`paceRemote`), because
/// a slow uplink is normal there. A session at a TLS home door is a home client in all of this: the
/// home rule of `broadcast` and the home eviction, as on the plain door.
final class StreamServer {
    private final class Client {
        let connection: NWConnection
        var inflight = 0          // every message still unacknowledged (backpressure for delta drops)
        var inflightFrames = 0    // video frames only
        var oldestUnackedFrameAt: TimeInterval?   // last time a frame was drained, or queued from 0 (dead-peer detection)
        /// When each frame it has not taken was handed to its connection (Backlog.FrameTimes, by the clock of system
        /// uptime): the ceiling's oldest wait, and at home the time cap's (HomePacing.homeLate).
        var frameTimes = Backlog.FrameTimes()
        /// It was dropped (`evicts`, or away its silence): its one line printed, its connection cancelled, nothing more
        /// queued for it, until its state handler forgets it.
        var evicted = false
        /// When it was admitted (registered), which is when the dead-peer grace starts.
        var connectedAt = Date().timeIntervalSince1970
        var needsKeyframe = true
        var lastStatsPrint = 0.0  // CFAbsoluteTime of the last clientStats line, to rate-limit the log
        var lastNotePrint = 0.0   // and of the last line of the device's own (ClientStats.note)
        /// The worst frame age and rtt reported since that line, -1 for none. The next line prints
        /// them, so a report the rate limit skips still shows its spike. Only newer clients send maxima.
        var worstFrameAgeSincePrint = -1
        var worstRttSincePrint = -1
        /// Its round trips jump again and again, as beside a radio that leaves its channel (RoundTripJumps), and what awdl0
        /// had carried as that began.
        var jumps = RoundTripJumps()
        var jumpsBegan: Int?
        /// The sound's packets too late to play (ClientStats.audioLate) reported since that line.
        var audioLateSincePrint = 0
        /// Which door and from where: `.home(origin, peer:)` decided at `.ready`, or the remote door's.
        var route = ClientRoute.home(.loopback, peer: nil)
        /// The device's own name from its last ClientStats, cleaned (SafeText), for its stats line
        /// and the line that says why it was disconnected; nil until its first report.
        var device: String?
        /// A home client's link (ClientLink.route) as last reported (`onClientConnected`, then
        /// `onClientRouteChanged` on a change): Wired, Wi-Fi, Direct or nil. Read once it is
        /// registered (admitted at `.ready`): a path update before that reports nothing, the device
        /// has no row yet. Always nil for a remote session, whose card names its route instead.
        var link: ClientLink.Route?
        /// The last header received from it (remote clients: silence eviction).
        var lastHeardAt = Date().timeIntervalSince1970
        /// When its connection last took something the Mac sent, or something was queued with nothing waiting: how long
        /// its sends have been stuck (run 9 of PR #400, DarkenPolicy.Departure.stuckFor). A send that failed (the end
        /// itself) is no progress, and is remembered (`sendFailed`), so a link stuck before a reset still reads stuck
        /// whichever the network queue hands on first.
        var lastProgressAt = Date().timeIntervalSince1970
        var sendFailed = false
        /// The Mac itself closed it (run 9): for silence, a stalled link, or its own user's cut; nil for the device's
        /// or the network's end.
        var endedByMac: DarkenPolicy.Departure.ByMac?
        /// No keyframe has reached it since it was admitted or the stream changed: a remote client's
        /// next one goes out whatever its queue holds, and no client's skipped frames count against
        /// its link meanwhile (LinkJudge: that wait is the connect or a restart, not the link).
        var awaitingFirstKeyframe = true
        /// Remote clients: a frame was dropped for it and a keyframe should be asked for, when
        /// `remoteKeyframeDue` (at most every 2 s across all remote clients, later beside a home one).
        var keyframeWanted = false
        /// It asks for fewer frames than the stream has (DevicePace); nil: every frame. And the frame left out for it last, with how many were by then:
        /// it goes out after all when nothing newer comes.
        var pace: DevicePace?
        var kept: (() -> Void)?
        var leftOut = 0
        /// When a message was last handed to it (TLS clients skip a tick right after one).
        var lastSentAt: TimeInterval = 0
        /// Its connection is TLS: every remote session, and every home session at a TLS home door.
        var encrypted = false
        /// A TLS home session over the USB cable to an iPhone or iPad (CableLink, read at
        /// registration): no radio to keep awake, so no ticks.
        var onCable = false
        /// Bytes handed to the connection that it has not taken yet (`.contentProcessed`), every
        /// message `inflight` counts and the sound's (`sendAudio`, which `inflight` leaves out):
        /// every client's, which its link judge reads (the home branch of `broadcast` never does),
        /// and away `paceRemote`'s budget; and, remote clients only, the keyframes among them it is
        /// still taking (sequence number and size, oldest first), with their bytes. Usually none or
        /// one; two when a keyframe comes while another is still being taken: a restarted stream's
        /// first (a pick, a rotation, a settings change), or the next one on a link that takes a
        /// keyframe longer than the time between two.
        var pendingBytes = 0
        var keyframesInFlight: [(seq: Int, bytes: Int)] = []
        var keyframeBytesInFlight = 0
        var keyframeSeq = 0
        /// Remote clients: the smallest backlog since the keyframes it was taking were all taken,
        /// which starts at what they left behind them (the frames that queued while they were).
        var backlogFloor = 0
        /// Home clients: frame pacing, in-flight keyframe wave and deferred recovery requests.
        var homePacing = HomePacing()
        /// Its link (docs/remote-bundle-plan.md §6): this second's frames sent and withheld (not
        /// those before its first keyframe) and the bytes its connection took, closed by the sweep
        /// each second into the judge.
        var sentThisSecond = 0
        var withheldThisSecond = 0
        var takenThisSecond = 0
        var judge = LinkJudge()
        /// The same two of the second the sweep closed last, for Stats for Nerds (`sendMacStats`).
        var lastSecond = (sent: 0, withheld: 0)
        /// The speed of the Mac's end of its link, in Mb/s, where macOS says it (`linkSpeed`).
        var linkMbps: Int?
        /// The plain home door's device gate is reading its first message (floor above "0"): not
        /// registered yet. (A TLS door's gate runs in its Door, before the session reaches `serve`.)
        var judging = false
        /// Plain home door: the listener that accepted it included peer-to-peer Wi-Fi (Direct
        /// Wireless on), so it may run over AWDL; the gate checks again as it admits one.
        var acceptedPeerToPeer = false
        /// A hello (kind 23) came on this connection: only the first counts.
        var helloSeen = false
        /// The Mac no longer serves it (`closeSessions`: its pairing removed, Remote Access or internet
        /// access off, Require pairing on), set as it is told goodbye: until its connection closes (at
        /// most `within`, 0.25 s), its receive loop hands on nothing but the up of a key or a button
        /// (RevokedInput.mayLetGo), which the coordinator posts only if it lets go of something this
        /// device holds down on the Mac. Security scan finding 10.
        var revoked = false
        /// The input messages (kind 8) read from it. Every kind 26 sent to it carries the count, so the
        /// device can drop one the host built before it read that device's latest input
        /// (docs/pointer-visibility-plan.md §3.3).
        var inputsRead = 0
        /// The last kind 26 sent to it; nil also while it drives the pointer, so the next one goes out
        /// whatever it says.
        var lastPointer: MacPointer?
        /// The codec of the Mac's sound it gets, from its hello (`AudioCodec.choose`); nil for a device
        /// that plays none (every device before 2026-09-27, a test client without --audio), which is
        /// sent no kind 43.
        var audioCodec: String?
        /// Its hello said it takes a rest of the sound (`Hello.soundRests`, AudioQuiet): a silence not sent.
        var soundRests = false
        /// The epoch whose format it was sent: a packet of another epoch goes after that epoch's format.
        var audioEpochSent: Int?
        /// Sound messages handed to its connection and not taken yet (`audioCap`).
        var audioUnsent = 0
        /// Its hello said it shows a Mac's off-console view (`Hello.offConsoleView`; docs/off-console-plan.md):
        /// it is sent the view's window list (`broadcastList`), every other device the plain one.
        var viewsOffConsole = false
        /// Its hello said its screen shows HDR (`Hello.hdr`): it alone is sent a 10-bit picture (`broadcast`).
        var takesHDR = false
        /// Its hello's `camera` (docs/camera-plan.md §5): 1 or more from a device that reads kind 46 type 3,
        /// which goes to it alone (`sendCamera`); 0 for every other.
        var camera = 0
        /// Its clipboard subscription takes images while this Mac's Include images is on (HostClipboard's
        /// word, `setClipboardImages`): only then may its kind 32 be up to 12 MiB
        /// (StreamMessage.maxClientPayload(for:clipboardImages:)).
        var clipboardImages = false
        /// The clipboard's image path (`sendClipboardImage`): the newest image waiting for its connection to
        /// be idle, and the bytes of the one crossing it (handed over, not taken yet). While either is
        /// there its frames are withheld (`imageBusy`).
        var pendingImage: Data?
        var imageBytesInFlight = 0
        var imageBusy: Bool { pendingImage != nil || imageBytesInFlight > 0 }
        /// Since when an image has waited for it or crossed it without a break (ClipboardPolicy.imageStalls).
        var imageSince: TimeInterval?
        /// The bytes of its kinds 34 and 49 handed to FileHub and not dealt with yet (`onFileMessage`): past
        /// `fileBacklog` its receive loop waits for the hub, so a device that ignores its window (FileFlow)
        /// holds no more than that of this Mac's memory, and a slow volume slows only its own sender.
        var filesQueued = 0
        var readPaused = false
        /// Its hello said it takes files from the Mac (`Hello.files`; docs/files-plan.md §5.1): FileHub may offer
        /// it files and answer its pick. Read by the coordinator through the hello itself.
        var takesFiles = false
        /// Remote clients: the app icons and thumbnails that wait for its picture (CatalogHold, `lookAtCatalogs`);
        /// always empty at home, where they go at once. Begun anew as it is registered.
        var catalog = CatalogHold(now: 0)
        /// Its icons have all gone once: the log's line about them is printed.
        var catalogSaid = false
        /// Everything its connection was handed, in bytes as TLS puts them on the wire (`wireBytes`): how far into
        /// it the device has acknowledged is TCP's to say (`reached`).
        var handed = 0
        /// One part of a file of the Mac's on its way to it (kind 34, from FileHub): it waits here, never more
        /// than one, until the connection holds little and the picture needs nothing (`pumpFileSlot`).
        var fileSlot: Data?
        /// Stats for Nerds (kind 58, MacStats.swift; docs/stats-plan.md): its hello said it takes the Mac's figures
        /// (`Hello.stats`), and it subscribed with a kind 58 and has not stopped since. Only both send it any.
        var takesStats = false
        var statsOn = false
        /// Text focus (kind 64, TextFocus.swift): only the first hello can opt this connection in (`Hello.textFocus`); it is
        /// `textFocusOn` until its own switch goes off (TextFocusAsk), and again once it is on. What it was last told.
        var takesTextFocus = false
        /// What it takes of the stream now, by its last kind 65 (DeviceTakes): everything, until it says otherwise.
        var takes = DeviceTakes.everything
        /// When a keyframe was last asked for as it took the picture again (system uptime).
        var pictureBackAt = -Double.infinity
        var lastTakesPrint = 0.0  // CFAbsoluteTime of the last line that says so, to rate-limit the log
        var textFocusOn = false
        /// It asked for the kind of place too (TextFocusAsk.places); one that did not is sent none.
        var textFocusPlaces = false
        var lastTextFocus: TextFocus?
        /// Connection Test (kind 62): its hello said it takes the kind; and its frames wait while a speed is measured.
        var takesTest = false
        var testHolds = false
        /// Its kind 66 came: one a connection is judged.
        var proofSeen = false
        /// TEST ONLY (SILL_TEST_LINK): the made-up weak link its bytes cross; nil on every other host.
        var weakLink: TestLink?
        init(_ c: NWConnection) { connection = c }

        /// Its connection's own `send` and `receive`; a test host's cross the made-up link first.
        func send(content data: Data, completion: NWConnection.SendCompletion) {
            guard let weakLink else { connection.send(content: data, completion: completion); return }
            weakLink.send(content: data, size: StreamServer.wireBytes(data.count), completion: completion)
        }
        func receive(minimumIncompleteLength least: Int, maximumLength most: Int, completion: @escaping TestLink.Received) {
            guard let weakLink else {
                connection.receive(minimumIncompleteLength: least, maximumLength: most, completion: completion)
                return
            }
            weakLink.receive(minimumIncompleteLength: least, maximumLength: most, completion: completion)
        }
    }

    /// How much of one device's files may wait for FileHub before its receive loop waits too: four times
    /// the largest window a well-behaved device keeps (FileFlow.homeIdle), so one never meets it.
    static let fileBacklog = 4 * FileFlow.homeIdle

    /// The network queue: both doors, their connections, the verify blocks and the timers.
    let queue: DispatchQueue
    private var clients: [ObjectIdentifier: Client] = [:]
    private var lastParameterSets: Data?
    /// A client was admitted (home door at `.ready`, remote door once paired and checked), with
    /// its route (which door, from where) and, for a home client, its link (ClientLink.route; nil
    /// when its connection does not say, and always for a remote session). Called on the network
    /// queue.
    var onClientConnected: ((NWConnection, ClientRoute, ClientLink.Route?) -> Void)?
    /// The Mac no longer serves this client (`closeSessions`), in the same queue turn as its receive
    /// loop stops handing on its input, before any message of it read later: the coordinator then
    /// drops whatever of it still waits (RevokedInput). Called on the network queue.
    var onClientRevoked: ((NWConnection) -> Void)?
    /// A connected home client's link changed with its connection's path. Only reported, never
    /// acted on: the menu card shows it. Called on the network queue.
    var onClientRouteChanged: ((NWConnection, ClientLink.Route?) -> Void)?
    /// A message from a client (selectSource, launchApp), with the lock's reading as it arrived (the
    /// gate's, LockPolicy.restrictive). Called on the network queue.
    var onMessage: ((StreamMessage, NWConnection, LockPolicy.Reading) -> Void)?
    /// Kinds 34 and 49 from a client (FileHub, docs/files-plan.md §7.2), with the lock's reading as they
    /// arrived, never through `onMessage`; the last argument is called once the message is dealt with (on
    /// any queue). Nil (the harnesses): they go to `onMessage`, which ignores them. Called on the network queue.
    var onFileMessage: ((StreamMessage, NWConnection, LockPolicy.Reading, @escaping () -> Void) -> Void)?
    /// A part of the Mac's own file that `sendFilePart` held was handed to the device's connection: FileHub reads
    /// the next. Never while one waits, so at most one part of a file is ever in Sill's own queue for a device.
    /// Called on the network queue.
    var onFileRoom: ((NWConnection) -> Void)?
    /// A device's game controllers (kind 55, PadHub): handed off this queue as they arrive, with the lock's reading
    /// then, never through `onMessage` and never behind the picture. Nil (the harnesses): dropped and counted.
    /// Called on the network queue.
    var onPadMessage: ((StreamMessage, NWConnection, LockPolicy.Reading) -> Void)?
    /// A locked Mac (LockPolicy, docs/locked-mac-plan.md): SessionLock's gate, set before `start()`. From
    /// the moment it reads locked, the server sends no picture of the Mac but its placeholder, no thumbnail,
    /// icon, app list, sound, clipboard, pointer or cursor shape (`LockPolicy.withheld`), whatever the main
    /// actor is doing; and the Mac's pointer is not even read. The default never locks (the harnesses).
    var lockGate = LockGate()
    /// An icon or the installed apps the gate withheld: a send that left the coordinator just before the
    /// Mac read locked. The connection it was for, nil for a broadcast's (every device): the unlock sends
    /// that device every icon and the apps again. Called on the network queue.
    var onCatalogWithheld: ((ObjectIdentifier?) -> Void)?
    /// A client fell behind and lost a delta frame; the encoder should produce a keyframe now
    /// rather than in up to 4 s. Called on the network queue.
    var onKeyframeNeeded: (() -> Void)?
    /// Number of connected clients changed. Called on the network queue. Zero means the host can idle.
    var onClientCountChanged: ((Int) -> Void)?
    /// One connection ended (before `onClientCountChanged`), for per-client state such as its rate, with how it ended
    /// (run 9 of PR #400: who closed it, when it was last heard, how long its sends were stuck: DarkenPolicy.dropped).
    var onClientDisconnected: ((NWConnection, DarkenPolicy.Departure) -> Void)?
    /// The listener failed. Called on the network queue after "Listener failed: …" is printed.
    /// Unset, the process exits(1) as it always has (the CLI); the menu bar app sets it and keeps
    /// running with the failure in its menu. Set it only before `start()`.
    var onListenerFailed: ((NWError) -> Void)?
    /// Every listener state change (ready, waiting, failed…). Called on the network queue.
    var onListenerState: ((NWListener.State) -> Void)?
    /// The name Bonjour actually registered, which differs from the Mac's name after a clash
    /// ("… (2)"); nil when that registration went away. Called on the network queue.
    var onServiceRegistered: ((String?) -> Void)?
    /// This Mac's radio has to leave the channel of its Wi-Fi for peer-to-peer Wi-Fi, and the round trips of a device connected over
    /// that Wi-Fi jump (`lookAtRadio`): true as it begins, false as any of it ends. Called on the network queue; Sill.app's alone.
    var onRadioLeaves: ((Bool) -> Void)?
    /// Every ClientStats report, about once a second per device (the log prints every other one).
    /// Called on the network queue.
    var onClientStats: ((NWConnection, ClientStats) -> Void)?
    /// A device's hello (kind 23), the first of its connection, once it is registered. Called on the
    /// network queue.
    var onClientHello: ((NWConnection, Hello) -> Void)?
    /// A paired device's proof of its post-quantum identity (kind 66, QuantumDesk): the first of its connection, and only on
    /// a session whose key was paired as it began. Nil (no identity, a macOS without ML-DSA): dropped. On the network queue.
    var onIdentityProof: ((NWConnection, Data) -> Void)?
    /// Kind 48 from a client (MicrophoneReceiver, docs/microphone-plan.md §6), with the lock's reading as it
    /// arrived, in arrival order, after the revoked check and never through `onMessage` or the main actor. Nil
    /// (the CLI, which takes no microphone, and the harnesses): kind 48 goes to `onMessage`, which ignores it.
    /// Called on the network queue.
    var onMicrophoneMessage: ((StreamMessage, NWConnection, LockPolicy.Reading) -> Void)?
    /// Kind 46 from a client (CameraReceiver, docs/camera-plan.md §9), with the lock's reading as it arrived,
    /// in arrival order, after the revoked check and never through `onMessage` or the main actor. Nil (the
    /// CLI, which takes no camera, and the harnesses): kind 46 goes to `onMessage`, which ignores it. Called
    /// on the network queue.
    var onCameraMessage: ((StreamMessage, NWConnection, LockPolicy.Reading) -> Void)?
    /// A device's link changed (LinkJudge, docs/remote-bundle-plan.md §6): behind, stalled, fine again,
    /// fine because the stream restarted at another quality (`reset`), or the same state once its
    /// carried rate is first measured. Called on the network queue, from the once-a-second sweep and
    /// `resetLinks`.
    var onClientLinkChanged: ((NWConnection, LinkJudge.Verdict) -> Void)?
    /// Network queue: a device's picture is looked at by nobody from now on (its person left Sill: DeviceTakes), or is again (`takes`).
    var onPictureTaken: ((NWConnection, _ takes: Bool) -> Void)?
    /// The Mac's pointer (PointerWatch): who moves it, sampled at each tick and, while it moves over
    /// the source and a device is sent it, at the stream's frame rate; every device that is not
    /// moving it is sent where it is (kind 26). Set before `start()`.
    var pointerWatch: PointerWatch?
    /// How many registered devices play the Mac's sound (their hello lists a codec this host makes),
    /// whenever that changes: a hello, a device leaving. Called on the network queue.
    var onAudioListenersChanged: ((Int) -> Void)?
    /// The last count reported. On `queue`.
    private var audioListeners = 0
    /// Whether every device that plays the sound takes a rest of it (AudioQuiet), whenever that changes; false with
    /// none. Called on the network queue.
    var onAudioQuietChanged: ((Bool) -> Void)?
    private var audioQuiet = false
    /// Whether any device that plays the sound takes it now (none does while each is muted: kind 65, DeviceTakes), whenever
    /// that changes. Called on the network queue.
    var onAudioHeardChanged: ((Bool) -> Void)?
    private var audioHeard = true
    /// The current epoch's format message, for a device whose first packet of the epoch is next. On
    /// `queue`.
    private var audioFormat: (epoch: Int, data: Data)?

    /// The oldest device version served (DeviceGate): the shipped "0" admits every device and
    /// nothing waits for a hello. TEST ONLY: SILL_TEST_MIN_DEVICE_VERSION on a host that does not
    /// advertise.
    let deviceFloor: SillVersion
    /// The Mac's name, for the update goodbye's message. Set by the coordinator before `start()`.
    var macName = "Mac"
    /// TEST ONLY: SILL_TEST_GOODBYE's payload, sent by a refusal instead of the update goodbye.
    private let testGoodbye: Data?

    // MARK: Link keepalive
    //
    // Measured 2026-09-22: with nothing streaming, the iPad's ping round trip climbs 5 → 100 → 200 →
    // 300 ms in a sawtooth every few seconds while a simulator on the same Mac stays at 0 ms. That is
    // the device's Wi-Fi radio dozing whenever the downlink goes quiet; every next packet waits for a
    // wake window. During a steady video stream it never happens. A trackpad stroke over a static
    // window starts from a quiet link, so its first frames arrive 100–300 ms late and then bunch up:
    // the stutter. While a session is live we keep the downlink lightly busy with an empty 14-byte
    // tick every 30 ms (~0.5 KB/s). "Live" = the coordinator says a source is streaming, or a client
    // sent input in the last 3 s. Idle sessions tick nothing and let the radio sleep.
    //
    // The tick also samples the Mac's pointer (PointerWatch) and sends where it is (kind 26) to every
    // device that is not moving it, when that changed; a kind 26 stands in for that device's tick.
    // While the pointer moves over the source and a device is sent it, the frame-rate sampler
    // samples it at the stream's rate instead (docs/pointer-visibility-plan.md Q4, decided
    // 2026-09-26), so the device draws it as smoothly as the picture, and the tick only keeps the
    // link awake; at 33 fps and below the tick samples as often, and no sampler runs
    // (PointerWatch.samplerInterval). Without a geometry (nothing streams, or a synthetic host
    // without its scripted pointer) nothing is read.
    private var tickTimer: DispatchSourceTimer?
    private var lastInputAt: TimeInterval = 0
    private var streaming = false
    private static let tickInterval = 0.030
    private static let inputRecency = 3.0

    /// The coordinator flips this with the active source. Thread-safe.
    func setStreaming(_ on: Bool) {
        queue.async { [self] in streaming = on; updateTicking() }
    }

    /// On the network queue.
    private func updateTicking() {
        let wanted = !clients.isEmpty && (streaming || Date().timeIntervalSince1970 - lastInputAt < Self.inputRecency)
        if wanted, tickTimer == nil {
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now(), repeating: Self.tickInterval, leeway: .milliseconds(5))
            t.setEventHandler { [weak self] in self?.tick() }
            t.resume()
            tickTimer = t
        } else if !wanted, let t = tickTimer {
            t.cancel(); tickTimer = nil
            setPointerSampler(interval: nil)
        }
    }

    /// On the network queue. Re-evaluates the recency rule so the timer stops itself after a quiet spell.
    private func tick() {
        let live = streaming || Date().timeIntervalSince1970 - lastInputAt < Self.inputRecency
        guard live, !clients.isEmpty else { updateTicking(); return }
        let now = Date().timeIntervalSince1970
        // The Mac's pointer, unless the frame-rate sampler has it while it moves.
        let reported = pointerSampler == nil ? samplePointer(now: now) : []
        let data = StreamMessage(kind: .tick, timestamp: now, isKeyframe: false, payload: Data()).serialized()
        for (id, client) in clients where client.connection.state == .ready && !client.evicted {
            // A kind 26 just sent keeps its link awake this turn.
            if reported.contains(id) { continue }
            // It takes no picture now (DeviceTakes): its radio may rest.
            if !client.takes.takesPicture { continue }
            // Over TLS every record costs CPU (the remote plan's H20): skip a tick right after
            // anything else went out. The link is busy anyway, so the device's radio stays awake
            // exactly as before. The plain door keeps every tick.
            if client.encrypted, now - client.lastSentAt < Self.tickInterval { continue }
            // The USB cable has no radio to keep awake.
            if client.encrypted, client.onCable { continue }
            client.send(content: data, completion: .contentProcessed { _ in })   // not counted as inflight
            client.handed += Self.wireBytes(data.count)
        }
        Stats.shared.bump("net.tick")
    }

    // MARK: The Mac's pointer (kind 26)

    /// The frame-rate sampler: while the pointer moves over the source and a device is sent it, the
    /// pointer is sampled every frame interval of the stream instead of at the tick, when that is
    /// more often (PointerWatch.samplerInterval). On `queue`.
    private var pointerSampler: DispatchSourceTimer?
    private var pointerSamplerInterval = 0.0

    /// On `queue`: one sample of the Mac's pointer, and to every ready device that is not moving it a
    /// kind 26 when its report differs from the last one it was sent: at most one a sample, only on
    /// a change, sent as the tick is (not counted in `inflight`, so it can never make a slow link
    /// drop frames). A device that moves it is sent nothing and its last report is forgotten, so
    /// the next one goes out once it stops. Starts the frame-rate sampler while the pointer moves
    /// over the source and a device is sent it, faster than the tick, and stops it otherwise
    /// (PointerWatch.samplerInterval). Returns the devices sent one.
    @discardableResult
    private func samplePointer(now: TimeInterval) -> Set<ObjectIdentifier> {
        // A locked Mac's pointer is never read, nor sent (LockPolicy): off console it is the console's.
        if lockGate.locked {
            for client in clients.values { client.lastPointer = nil }
            setPointerSampler(interval: nil)
            return []
        }
        let ready = clients.compactMap { $0.value.connection.state == .ready ? $0.key : nil }
        guard let watch = pointerWatch, let reading = watch.sample(devices: ready) else {
            setPointerSampler(interval: nil)
            return []
        }
        var sent = Set<ObjectIdentifier>()
        var watched = false
        for (id, client) in clients where client.connection.state == .ready && !client.evicted {
            guard client.takes.takesPicture, let report = reading.report(for: id, seen: client.inputsRead) else {
                client.lastPointer = nil
                continue
            }
            watched = true
            guard report != client.lastPointer else { continue }
            client.lastPointer = report
            let data = StreamMessage(kind: .macPointer, timestamp: now, isKeyframe: false, payload: Wire.encode(report)).serialized()
            client.send(content: data, completion: .contentProcessed { _ in })   // not counted as inflight
            client.handed += Self.wireBytes(data.count)
            client.lastSentAt = now
            Stats.shared.bump("ptr.sent")
            sent.insert(id)
        }
        let every = PointerWatch.samplerInterval(moving: reading.moving, inside: reading.inside, watched: watched,
                                                 frameInterval: watch.frameInterval, tickInterval: Self.tickInterval)
        setPointerSampler(interval: every)
        return sent
    }

    /// On `queue`: runs the frame-rate sampler every `interval` seconds, or stops it (nil). A new
    /// interval (the stream restarted at another rate) restarts it.
    private func setPointerSampler(interval: Double?) {
        guard let interval else {
            pointerSampler?.cancel()
            pointerSampler = nil
            return
        }
        if pointerSampler != nil, pointerSamplerInterval == interval { return }
        pointerSampler?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            guard let self, self.tickTimer != nil, !self.clients.isEmpty else { self?.setPointerSampler(interval: nil); return }
            self.samplePointer(now: Date().timeIntervalSince1970)
        }
        t.resume()
        pointerSampler = t
        pointerSamplerInterval = interval
    }

    // MARK: The listener, and Direct Wireless (peer-to-peer Wi-Fi)
    //
    // includePeerToPeer on the listener makes its Bonjour registration include AWDL, which is what
    // turns the Mac's AWDL on: the kernel counts that registration as an AWDL service ("Enabling AWDL
    // due to Mdns"); a peer-to-peer listener without a service counts as none. Off by default (Direct
    // Wireless Connection, HostConfig): AWDL takes the Mac's one radio off its Wi-Fi channel up to
    // ~97 ms every 524 ms, and on a shared network it carries none of Sill's data.
    //
    // NWListener fixes its parameters at creation, so a change replaces the listener. Measured
    // 2026-09-24: connections the old listener accepted are independent of it and keep streaming;
    // `.cancelled` follows `cancel()` within 2 ms, and a new listener binds the same port right after
    // it even while accepted connections hold the port (binding before it fails with EADDRINUSE);
    // re-registering the same name within milliseconds of dropping an AWDL registration orphaned the
    // awdl0 record for minutes (5 of 5), while 0.25 s and more removed it cleanly (6 of 6). So:
    // cancel, wait for `.cancelled`, bind the same port at once without a service (a device
    // connecting in those milliseconds is refused and retries), and advertise `advertiseDelay` later.
    // The only connections a change ends: once a replacement with the setting off is advertised, those
    // of the devices still on peer-to-peer Wi-Fi (`disconnectPeerToPeerClients`).
    //
    // With the setting on, the same replacement lets it rest while a device is connected another way and
    // offers it again once none is connected (DirectRest, since 2026-12-23): nobody is disconnected for it.
    //
    // From `start()` on, the listener's whole life is the network queue's: its creation, start,
    // handlers and replacement, and `readyPort`, which the main actor reads through `portLock`.

    /// How the home door speaks (docs/home-pairing-plan.md §4.5).
    enum HomeDoorMode {
        /// Plain TCP, byte for byte as before: the CLI without --pairing.
        case plain
        /// TLS 1.3, both keys pinned, admission by `Door(.home)`: Sill.app, SillHost --pairing.
        case tls(HomeTLS)
        /// No listener at all (the identity could not be loaded: fail closed); why, for the log.
        case closed(String)
    }
    /// What a TLS home door needs: the Mac's identity and the trust list's snapshot, both the
    /// remote door's (one identity, one trust list).
    struct HomeTLS {
        let identity: HostIdentity
        let trust: TrustBox
    }
    let homeMode: HomeDoorMode
    /// The TLS home door's admission; nil for a plain or closed one. RemoteAccess wires its outputs.
    let homeDoor: Door?
    /// The home door speaks TLS: its TXT record carries `p`, and kind 21 comes only from an
    /// unpaired session.
    var homeTLS: Bool { homeDoor != nil }

    private var listener: NWListener                 // replaced whole, never reconfigured
    /// The Mac's name and `_sill._tcp`, a test registration (SILL_TEST_SERVICE_TYPE), or nil (the
    /// synthetic hosts, which devices must never find).
    private var serviceNameAndType: (name: String, type: String)?
    /// The names this host advertised before a rename (`setServiceName`): their removal says nothing of the
    /// current registration. On `queue`.
    private var retiredServiceNames: Set<String> = []
    /// The TXT record for each registration (a host with an identity: a fresh recognition tag each
    /// time, RecognitionTag); nil registers none, as before. Set before `start()`; called on the
    /// network queue.
    var txtRecord: (() -> NWTXTRecord?)?
    /// The record says this Mac's Ethernet too (EthernetTXT), with the port the listener has. Set before `start()`; called on
    /// the network queue.
    var recordNamesPort: () -> Bool = { false }
    /// The service was made before the listener had its port, or what the record says of this Mac's Ethernet changed before
    /// Bonjour had registered it: it is set again once both are there (`catchRecordUp`), in place, as `updateService` does,
    /// never while a registration is on its way. On `queue`.
    private var recordBehind = false
    /// TEST ONLY (SILL_TEST_ETHERNET, a test host): the address said to be this Mac's Ethernet's now.
    var testEthernet: () -> [UInt8]? = { nil }
    /// The service to attach: built anew at init, in `start()` and after a Direct Wireless
    /// replacement, so every registration carries a fresh tag. On `queue` (or before `start()`).
    private func makeService() -> NWListener.Service? {
        guard let s = serviceNameAndType else { return nil }
        recordBehind = recordNamesPort() && port == nil
        if let txt = txtRecord?() { return NWListener.Service(name: s.name, type: s.type, domain: nil, txtRecord: txt) }
        return NWListener.Service(name: s.name, type: s.type)
    }
    /// A test registration is announced once in the log and never reaches `onServiceRegistered`.
    private let serviceIsTest: Bool
    /// A test host (DoorPolicy.isTestHost: it does not advertise and is not Sill.app's own
    /// executable): the only kind the TEST ONLY hooks touch.
    private let testHost: Bool
    private var peerToPeer = false                   // what `listener` was built with
    private var wantedPeerToPeer = false             // the newest request: `direct.offered`
    /// Direct Wireless Connection: the setting, and whether it rests (DirectRest).
    private var direct = DirectRest()
    /// This Mac's Wi-Fi channel and whether AWDL is on (RadioAir); nil in the CLI and a test host, which read none. What of it the
    /// log's lines say now, and whether `onRadioLeaves` was last told true. On `queue`.
    private var radio: RadioWatch?
    private var airSaid: RadioAir?
    private var radioLeaves = false
    /// DirectRest's wait under way: to rest, or to offer it again.
    private var directItem: DispatchWorkItem?
    /// Direct Wireless rests, or is offered again: shown only. Called on the network queue.
    var onDirectResting: ((Bool) -> Void)?
    /// A replacement under way, numbered so a late callback or timer of an earlier one is a no-op:
    /// the old listener cancelling, then the new one bound and waiting to be advertised.
    private enum Swap: Equatable { case idle, cancelling(Int), settling(Int) }
    private var swap = Swap.idle
    private var swapCount = 0
    private var replacementPort: NWEndpoint.Port?    // the port the current replacement tried; nil = any port
    /// The replacement under way tries a failed listener again (ListenerRetry, issue #318), rather
    /// than following Direct Wireless: its own line once listening, and no peer-to-peer disconnects.
    private var swapIsRetry = false
    /// Failures in a row of the listener (ListenerRetry); 0 once one registers or, unadvertised, is ready.
    private var listenerFailures = 0
    /// The next try of a failed listener, while one waits.
    private var retryItem: DispatchWorkItem?
    /// The name Bonjour registered while that registration lasts (ServiceRefresh): set by `.add`, cleared by
    /// `.remove` and by a failed listener, kept through a replacement (whose own `.add` follows). Behind `portLock`.
    private var registeredName: String?
    /// The registration's refresh (ServiceRefresh): what started the series under way, its next try, and the
    /// last network seen. Sill.app's, and a test host's under SILL_TEST_REGISTRATION; the CLI's never.
    private var refreshCause: ServiceRefresh.Cause?
    private var refreshItem: DispatchWorkItem?
    private var lastNetwork: ServiceRefresh.Network?
    private var pathMonitor: NWPathMonitor?
    private var testEventsScheduled = false
    private var started = false
    private let portLock = NSLock()                  // `port` is read on the main actor
    private var readyPort: UInt16?
    /// 6× the shortest clean pause measured, and past the ~1 s the old record's removal takes to show.
    private static let advertiseDelay: TimeInterval = 1.5
    /// `.cancelled` came within 2 ms in every measurement; without it the replacement takes any port.
    private static let cancelTimeout: TimeInterval = 1.0

    /// `advertise: false` keeps the host off Bonjour (the synthetic test mode), unless a test asks
    /// for its test registration (SILL_TEST_SERVICE_TYPE, above). `home`: how the home door speaks.
    /// `testHooks`: false for Sill.app's own executable, which honours no TEST ONLY hook that bears
    /// on who gets in (docs/home-pairing-plan.md §4.3).
    init(serviceType: String = "_sill._tcp", advertise: Bool = true, home: HomeDoorMode = .plain, testHooks: Bool = true) throws {
        let queue = DispatchQueue(label: "sill.net", qos: .userInteractive)
        self.queue = queue
        let test = DoorPolicy.isTestHost(advertises: advertise, bundled: !testHooks)
        // The synthetic test host does not advertise: a device would otherwise find it, connect,
        // and show the test pattern (Noah saw "a white moving wall", 2026-09-23). Test clients
        // connect to it by port.
        if advertise {
            let computer = NameRules.macName(Host.current().localizedName ?? "")
            serviceNameAndType = (computer.isEmpty ? "Mac" : computer, serviceType)   // until `setServiceName`
            serviceIsTest = false
        } else if test, let type = Self.testServiceType {
            serviceNameAndType = ("Sill test \(getpid())", type)
            serviceIsTest = true
        } else {
            serviceNameAndType = nil
            serviceIsTest = false
        }
        testHost = test
        (deviceFloor, testGoodbye) = Self.gateSettings(testHost: test)
        homeMode = home
        var door: Door?
        if case .tls(let t) = home { door = Door(.home, queue: queue, identity: t.identity, trust: t.trust, testHost: test) }
        homeDoor = door
        // TEST ONLY: SILL_TEST_LOOPBACK, on a test host alone (anywhere else TestHooks says it is ignored).
        if test, Self.testLoopback { print("Test listener: loopback only (SILL_TEST_LOOPBACK); reach this host at 127.0.0.1.") }
        listener = try Self.makeListener(peerToPeer: false, port: nil, door: door, loopback: test && Self.testLoopback)
        listener.service = makeService()
        wire(listener)
        door?.server = self
    }

    /// TEST ONLY: SILL_TEST_SERVICE_TYPE (see the type's doc comment). Read once. Only a
    /// `_name._tcp` other than Sill's own is taken, so a device can never find a test host; anything
    /// else is ignored with one line.
    private static let testServiceType: String? = {
        guard let type = ProcessInfo.processInfo.environment["SILL_TEST_SERVICE_TYPE"], !type.isEmpty else { return nil }
        let name = type.hasPrefix("_") && type.hasSuffix("._tcp") ? type.dropFirst().dropLast(5) : ""
        let valid = (1...15).contains(name.count) && type != "_sill._tcp"
            && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        if !valid { print("SILL_TEST_SERVICE_TYPE=\(type) ignored: a test type is _name._tcp, and never _sill._tcp.") }
        return valid ? type : nil
    }()

    /// The device floor, and a test goodbye: DeviceGate's constant, except on a test host where
    /// SILL_TEST_MIN_DEVICE_VERSION replaces it and SILL_TEST_GOODBYE (a JSON Goodbye, sent as
    /// written) replaces the refusal's payload. A value that does not parse is ignored with one line.
    /// Neither is read on any other host (one that advertises, or Sill.app's own executable), which
    /// says so once (TestHooks).
    private static func gateSettings(testHost: Bool) -> (SillVersion, Data?) {
        guard testHost else { return (DeviceGate.floor, nil) }
        let env = ProcessInfo.processInfo.environment
        var floor = DeviceGate.floor
        if let raw = env["SILL_TEST_MIN_DEVICE_VERSION"], !raw.isEmpty {
            if let v = SillVersion(raw) { floor = v } else { print("SILL_TEST_MIN_DEVICE_VERSION=\(raw) ignored: not a version.") }
        }
        var goodbye: Data?
        if let raw = env["SILL_TEST_GOODBYE"], !raw.isEmpty {
            if Wire.decode(Goodbye.self, from: Data(raw.utf8)) != nil { goodbye = Data(raw.utf8) } else { print("SILL_TEST_GOODBYE ignored: not a Goodbye.") }
        }
        return (floor, goodbye)
    }

    /// TEST ONLY: SILL_TEST_LOOPBACK (see the type's doc comment). Read once; "1", anything else
    /// ignored with one line. Honoured only by a test host (`loopbackOnly`).
    static let testLoopback: Bool = {
        guard let value = ProcessInfo.processInfo.environment["SILL_TEST_LOOPBACK"], !value.isEmpty else { return false }
        guard value == "1" else {
            print("SILL_TEST_LOOPBACK=\(value) ignored: 1 turns it on.")
            return false
        }
        return true
    }()

    /// Both doors listen on 127.0.0.1 alone: a test host with SILL_TEST_LOOPBACK=1.
    var loopbackOnly: Bool { testHost && Self.testLoopback }

    /// TEST ONLY: SILL_TEST_SWAP_FAIL (see the type's doc comment). Read once; "port" or "all".
    private static let testSwapFail: String? = ProcessInfo.processInfo.environment["SILL_TEST_SWAP_FAIL"]
    /// TEST ONLY: SILL_TEST_REGISTRATION (see the type's doc comment). Read once.
    private static let testRegistration = ProcessInfo.processInfo.environment["SILL_TEST_REGISTRATION"].flatMap(ServiceRefresh.testEvents)
    /// The registration's refresh runs: in Sill.app (which keeps running when its listener fails), and on a
    /// test host with a test registration that asks for it. Never in the CLI, whose stdout stays as it was.
    private var refreshes: Bool {
        serviceNameAndType != nil && (onListenerFailed != nil || (testHost && serviceIsTest && Self.testRegistration != nil))
    }

    /// TEST ONLY: SILL_TEST_PEER_TO_PEER_INTERFACE (see the type's doc comment). Read once, and only
    /// by a host that does not advertise; an interface name (a letter, then letters or digits),
    /// anything else ignored with one line.
    private static let testPeerToPeerInterface: String? = {
        guard let name = ProcessInfo.processInfo.environment["SILL_TEST_PEER_TO_PEER_INTERFACE"], !name.isEmpty else { return nil }
        let valid = name.count <= 15 && name.first!.isLetter && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
        if !valid { print("SILL_TEST_PEER_TO_PEER_INTERFACE=\(name) ignored: an interface name such as en0.") }
        return valid ? name : nil
    }()

    /// TEST ONLY: SILL_TEST_ORIGIN (see the type's doc comment). Read once, and only by a host that
    /// does not advertise; "vpn" or "internet", anything else ignored with one line.
    static let testOrigin: OriginPolicy.Origin? = {
        guard let value = ProcessInfo.processInfo.environment["SILL_TEST_ORIGIN"], !value.isEmpty else { return nil }
        guard value == "vpn" || value == "internet" else {
            print("SILL_TEST_ORIGIN=\(value) ignored: vpn or internet.")
            return nil
        }
        return OriginPolicy.Origin(rawValue: value)
    }()

    /// TEST ONLY: SILL_TEST_REMOTE_ORIGIN (see the type's doc comment), SILL_TEST_ORIGIN's twin for
    /// the remote door alone, which also takes "lan": a loopback client there is then this network, at
    /// home, rather than a relay on this Mac. Read once, and only by a host that does not advertise.
    static let testRemoteOrigin: OriginPolicy.Origin? = {
        guard let value = ProcessInfo.processInfo.environment["SILL_TEST_REMOTE_ORIGIN"], !value.isEmpty else { return nil }
        guard value == "vpn" || value == "internet" || value == "lan" else {
            print("SILL_TEST_REMOTE_ORIGIN=\(value) ignored: vpn, internet or lan.")
            return nil
        }
        return OriginPolicy.Origin(rawValue: value)
    }()

    /// Where `c` comes from: its endpoint's address (and the interface a link-local one is scoped
    /// to), the local address it arrived at (`currentPath.localEndpoint`, which names the
    /// interface through `InterfaceSnapshot`; `availableInterfaces` listed en0 and lo0 for one
    /// loopback connection, so it is not used), classified by OriginPolicy; at the remote door
    /// (`remoteDoor`) a source that is this Mac itself is a relay on it (`atRemoteDoor`). On a test
    /// host, SILL_TEST_ORIGIN turns a loopback source into that origin (and SILL_TEST_REMOTE_ORIGIN,
    /// at the remote door), in place of the relay. On `queue`, at `.preparing` or later (the path
    /// exists from then on).
    func origin(of c: NWConnection) -> OriginPolicy.Origin { arrival(of: c).origin }

    /// `origin(of:)` with the interface it arrived on (the scope, else the owner of the local
    /// address), which names a VPN route ("through Tailscale").
    func arrival(of c: NWConnection, remoteDoor: Bool = false) -> (origin: OriginPolicy.Origin, interface: String?) {
        guard case .hostPort(let host, _) = c.endpoint else { return (.internet, nil) }
        let (remote, scope) = Self.addressText(host)
        return arrival(remote: remote, scope: scope ?? OriginPolicy.scope(ofEndpoint: "\(c.endpoint)"), local: Self.pathLocal(c),
                       remoteDoor: remoteDoor)
    }

    /// The same before `c` starts: the remote door's check, because a started TLS connection
    /// answers a ClientHello that is already waiting with the whole server flight, the Mac's
    /// certificate included, before any state callback runs (review, 2026-09-24: refused hellos
    /// got about 660 bytes back while the check waited for `.preparing`). An accepted connection
    /// has its path already in `newConnectionHandler` (measured on loopback the same day); should
    /// one not, the local address is the one the kernel's route back to the peer sends from. Nil
    /// when neither is known: `.preparing` judges it then, as before.
    func arrivalBeforeStart(of c: NWConnection, remoteDoor: Bool = false) -> (origin: OriginPolicy.Origin, interface: String?)? {
        guard case .hostPort(let host, _) = c.endpoint else { return (.internet, nil) }
        let (remote, endpointScope) = Self.addressText(host)
        let scope = endpointScope ?? OriginPolicy.scope(ofEndpoint: "\(c.endpoint)")
        var local = Self.pathLocal(c)
        if local == nil, scope == nil, let source = IPBytes.parse(remote), !IPBytes.isLoopback(source) {
            guard let routed = InterfaceSnapshot.routeSource(to: source) else { return nil }
            local = IPBytes.text(routed)
        }
        return arrival(remote: remote, scope: scope, local: local, remoteDoor: remoteDoor)
    }

    /// The local address of `c`'s path, where it arrived; nil while it has no path.
    private static func pathLocal(_ c: NWConnection) -> String? {
        guard case .hostPort(let host, _)? = c.currentPath?.localEndpoint else { return nil }
        return addressText(host).text
    }

    private func arrival(remote: String, scope: String?, local: String?, remoteDoor: Bool) -> (origin: OriginPolicy.Origin, interface: String?) {
        let interfaces = InterfaceSnapshot.shared.interfaces()
        var o = OriginPolicy.classify(remote: remote, localAddress: local, scope: scope, interfaces: interfaces)
        if testHost, o == .loopback, let t = (remoteDoor ? Self.testRemoteOrigin : nil) ?? Self.testOrigin {
            o = t
        } else if remoteDoor {
            o = OriginPolicy.atRemoteDoor(o, remote: remote, interfaces: interfaces)
        }
        return (o, OriginPolicy.arrivalInterface(localAddress: local, scope: scope, interfaces: interfaces))
    }

    /// A test host (it does not advertise): the only kind that honours TEST ONLY variables.
    var isTestHost: Bool { testHost }

    /// An endpoint host as an address string without its zone, and the interface a scoped
    /// (link-local) IPv6 address names.
    static func addressText(_ host: NWEndpoint.Host) -> (text: String, scope: String?) {
        switch host {
        case .ipv4(let a): return (IPBytes.text([UInt8](a.rawValue)), a.interface?.name)
        case .ipv6(let a): return (IPBytes.text([UInt8](a.rawValue)), a.interface?.name)
        case .name(let n, let i): return (n, i?.name)
        @unknown default: return ("\(host)", nil)
        }
    }

    /// Home door refusals, reported at most once a minute.
    private lazy var homeRefusals = RefusalSummary(queue: queue, categories: ["vpn", "internet"]) { c in
        let n = c["vpn", default: 0] + c["internet", default: 0]
        return "Home listener refused \(n) connection\(n == 1 ? "" : "s") in the last minute (\(c["vpn", default: 0]) through a VPN, "
            + "\(c["internet", default: 0]) from the internet): only this Mac's own networks reach it."
    }

    /// A listener with Sill's TCP options and service class, peer-to-peer or not, on `port` when
    /// given (a replacement keeps the port that test clients and resolved devices know), speaking
    /// TLS when `tls` is given (a TLS home door: the Door's options with its verify block), plain
    /// TCP otherwise, exactly as before; on 127.0.0.1 alone with `loopback` (a test host's
    /// SILL_TEST_LOOPBACK). A TLS door also logs each connection's key exchange (Door.observeKeyExchange).
    private static func makeListener(peerToPeer: Bool, port: NWEndpoint.Port?, door: Door?,
                                     loopback: Bool) throws -> NWListener {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        // A client that vanishes without closing (app killed, Wi-Fi gone) would otherwise stay
        // "ready" until TCP gives up minutes later, eating a keyframe per drop. Probe it instead.
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 5
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3
        let params: NWParameters
        if let door {
            // The remote door's TLS over the home door's own TCP (no connectionDropTime: home
            // clients keep their 4 s drain rule), the same service class and peer-to-peer flag.
            params = RemoteTLS.parameters(tls: door.tlsOptions(), tcp: tcp, peerToPeer: peerToPeer)
            door.observeKeyExchange(params)
        } else {
            params = NWParameters(tls: nil, tcp: tcp)
            params.serviceClass = .interactiveVideo   // WMM video class on Wi-Fi: shorter queues, higher priority
            params.includePeerToPeer = peerToPeer     // Direct Wireless Connection only (see the MARK above)
        }
        if loopback { Self.bindToLoopback(params, port: port); return try NWListener(using: params) }
        if let port { return try NWListener(using: params, on: port) }
        return try NWListener(using: params)
    }

    /// The same, in this door's mode: a replacement speaks as the listener it replaces, on 127.0.0.1
    /// alone when that one was (SILL_TEST_LOOPBACK).
    private func makeListener(peerToPeer: Bool, port: NWEndpoint.Port?) throws -> NWListener {
        try Self.makeListener(peerToPeer: peerToPeer, port: port, door: homeDoor, loopback: loopbackOnly)
    }

    /// TEST ONLY (SILL_TEST_LOOPBACK): `params` accept only on the loopback interface, bound to
    /// 127.0.0.1 on `port` (any when nil), or, while lo0 stands in for the USB cable (SILL_TEST_CABLE_INTERFACE=lo0,
    /// CableLink), to lo0's own link-local address: this Mac alone either way. Both doors' listeners.
    static func bindToLoopback(_ params: NWParameters, port: NWEndpoint.Port?) {
        params.requiredInterfaceType = .loopback
        var host = NWEndpoint.Host.ipv4(.loopback)
        if ProcessInfo.processInfo.environment["SILL_TEST_CABLE_INTERFACE"] == "lo0", let a = IPv6Address("fe80::1%lo0") { host = .ipv6(a) }
        params.requiredLocalEndpoint = .hostPort(host: host, port: port ?? .any)
    }

    /// The listener's handlers. Each first checks that `l` is still the listener, so the callbacks
    /// of one that has been replaced change nothing.
    private func wire(_ l: NWListener) {
        l.stateUpdateHandler = { [weak self, weak l] state in
            guard let self, let l, l === self.listener else { return }
            switch state {
            case .ready:
                portLock.lock(); readyPort = l.port?.rawValue; portLock.unlock()
                catchRecordUp()
                if ListenerRetry.recovered(ready: true, registered: false, advertises: serviceNameAndType != nil) { listenerFailures = 0 }
            case .failed(let e):
                if case .settling(let n) = swap {
                    // A replacement failed after binding: its own fallback (another port, else the
                    // rule below), reported from there.
                    l.cancel()
                    replacementFailed(e, swap: n)
                    return
                }
                registrationGone()   // a failed listener's registration went with it: ListenerRetry's now
                print("Listener failed: \(e)")
                guard let handler = onListenerFailed else { exit(1) }   // the CLI, as always
                handler(e)
                scheduleRetry()
            default:
                break
            }
            onListenerState?(state)
        }
        l.serviceRegistrationUpdateHandler = { [weak self, weak l] change in
            guard let self, let l, l === self.listener else { return }
            if serviceIsTest, case .add(let endpoint) = change, case .service(let name, _, _, _) = endpoint {
                // TEST ONLY: one line a test can read, from the listener's own parameters. Never
                // forwarded, so the app keeps its "Test Pattern Mode … port N" status.
                let p2p = l.parameters.includePeerToPeer ? "on" : "off"
                print("Test service registered as \"\(name)\" (\(serviceNameAndType?.type ?? "?"), peer-to-peer \(p2p)); no device browses this type.")
                if !testEventsScheduled { testEventsScheduled = true; scheduleTestRegistrationEvents() }
            }
            if case .add(let endpoint) = change, case .service(let name, _, _, _) = endpoint {
                if ListenerRetry.recovered(ready: false, registered: true, advertises: true) { listenerFailures = 0 }
                defer { catchRecordUp() }
                registered(name)
                if !serviceIsTest { onServiceRegistered?(name) }
            } else if case .remove(let endpoint) = change {
                // An old name going (a rename's, or a "(2)" no longer needed) is no loss of the one registered now.
                var name: String?
                if case .service(let n, _, _, _) = endpoint { name = n }
                guard ServiceRefresh.loses(name, retired: retiredServiceNames, registered: registeredServiceName) else { return }
                registrationRemoved()
                if !serviceIsTest { onServiceRegistered?(nil) }
            }
        }
        // A connection no longer depends on the listener that accepted it, so it is served
        // whichever listener it came from.
        let acceptsPeerToPeer = l.parameters.includePeerToPeer
        l.newConnectionHandler = { [weak self] c in self?.accept(c, peerToPeer: acceptsPeerToPeer) }
    }

    /// Direct Wireless Connection, from the coordinator. Before `start()` the listener is built with
    /// it; after, the listener is replaced (see the MARK above). Thread-safe; returns at once.
    /// Requests during a replacement coalesce, and the newest wins.
    func setPeerToPeer(_ on: Bool) {
        queue.async { [self] in
            directItem?.cancel(); directItem = nil
            direct.set(on: on, devices: directDevices)
            wantedPeerToPeer = direct.offered
            onDirectResting?(direct.resting)
            guard started else { return }
            beginSwap()
            // A replacement under way says it and disconnects as it settles. None: it rests, or rested until
            // now, and the listener is right as it is.
            guard swap == .idle else { return }
            print(direct.unchangedLine)
            if !direct.on { disconnectPeerToPeerClients() }
        }
    }

    /// On `queue`: the registered devices, by how they came (DirectRest): a home client on peer-to-peer
    /// Wi-Fi is direct, by the witness that disconnects it when the setting is turned off; any other,
    /// a remote one included, came another way.
    private var directDevices: DirectRest.Devices {
        let on = clients.values.filter { !$0.route.isRemote && runsPeerToPeer($0.connection) }.count
        return DirectRest.Devices(direct: on, other: clients.count - on)
    }

    /// On `queue`, whenever a device came, left or changed its way: Direct Wireless starts to rest, or is
    /// offered again, after DirectRest's wait, if that is still right by then. The listener is replaced
    /// exactly as for the setting; connections outlive it.
    private func directDevicesChanged() {
        switch direct.changed(directDevices) {
        case .stay:
            directItem?.cancel(); directItem = nil
        case .wait(let seconds):
            guard directItem == nil else { return }
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                directItem = nil
                guard direct.waited(directDevices) else { return }
                wantedPeerToPeer = direct.offered
                onDirectResting?(direct.resting)
                beginSwap()
            }
            directItem = item
            queue.asyncAfter(deadline: .now() + seconds, execute: item)
        }
    }

    /// On `queue`. Starts replacing the listener when the wanted flag differs from the one it was
    /// built with, unless a replacement is under way: that one looks again when it settles.
    private func beginSwap(retry: Bool = false) {
        guard started, swap == .idle, retry || wantedPeerToPeer != peerToPeer else { return }
        retryItem?.cancel(); retryItem = nil      // this replacement is the try (a toggle is a retry too)
        swapIsRetry = retry
        swapCount += 1
        let n = swapCount
        swap = .cancelling(n)
        let old = listener
        let oldPort = old.port   // nil for a listener that failed or was never ready: any port then
        // Its registration ending is not the Mac leaving: the status keeps the name through the
        // replacement, whose own registration brings it back.
        old.serviceRegistrationUpdateHandler = nil
        old.stateUpdateHandler = { [weak self] state in
            guard let self, case .cancelled = state, swap == .cancelling(n) else { return }
            bindReplacement(on: oldPort, swap: n)
        }
        old.cancel()
        queue.asyncAfter(deadline: .now() + Self.cancelTimeout) { [weak self] in
            guard let self, swap == .cancelling(n) else { return }
            bindReplacement(on: nil, swap: n)   // no `.cancelled`: the old socket may still hold the port
        }
    }

    /// On `queue`, once the old listener is gone (or said nothing for `cancelTimeout`): binds the
    /// replacement at once, on `port` when given, with the newest wanted flag and no service. It is
    /// advertised `advertiseDelay` later (`settled`).
    private func bindReplacement(on port: NWEndpoint.Port?, swap n: Int) {
        swap = .settling(n)
        replacementPort = port
        // TEST ONLY: the fallbacks without a real port conflict (SILL_TEST_SWAP_FAIL).
        if testHost, Self.testSwapFail == "all" || (Self.testSwapFail == "port" && port != nil) {
            replacementFailed(.posix(.EADDRINUSE), swap: n)
            return
        }
        let l: NWListener
        do {
            l = try makeListener(peerToPeer: wantedPeerToPeer, port: port)
        } catch {
            replacementFailed(error as? NWError ?? .posix(.EINVAL), swap: n)
            return
        }
        wire(l)
        listener = l
        peerToPeer = wantedPeerToPeer
        l.start(queue: queue)
        queue.asyncAfter(deadline: .now() + Self.advertiseDelay) { [weak self, weak l] in
            guard let self, let l else { return }
            settled(l, swap: n)
        }
    }

    /// On `queue`, `advertiseDelay` after the replacement was bound: advertise it, or, when the
    /// setting moved again meanwhile, replace it once more (it was never advertised, so the last
    /// registration dropped is already that old). A retry or a newer replacement makes it a no-op.
    /// Settled with the setting off, it disconnects the devices still on peer-to-peer Wi-Fi; a burst that
    /// ends on, where it started, never gets here with off and disconnects nobody, and neither does a rest.
    private func settled(_ l: NWListener, swap n: Int) {
        guard swap == .settling(n), l === listener else { return }
        swap = .idle
        if wantedPeerToPeer != peerToPeer { beginSwap(); return }
        l.service = makeService()
        if swapIsRetry {
            print(ListenerRetry.backLine(port: l.port?.rawValue, advertised: serviceNameAndType != nil))
            return
        }
        let at = l.port.map { " on port \($0.rawValue)" } ?? ""
        print("Direct wireless \(direct.word): listening\(at) again" + (serviceNameAndType == nil ? "." : ", advertised again."))
        if !direct.on { disconnectPeerToPeerClients() }
    }

    /// On `queue`, once the setting is off and the listener runs without peer-to-peer: disconnects every client that still
    /// reaches the Mac over peer-to-peer Wi-Fi, one line each. Such a connection outlives the
    /// listener that accepted it (see the MARK above), and while one is open the kernel keeps AWDL
    /// up: on 2026-09-24 the iPad stayed connected over awdl0 after Direct Wireless was turned off,
    /// twice, with the stream as slow as before and no "Disabling AWDL" from the kernel, so the
    /// setting changed nothing anyone could see. The replacement refuses peer-to-peer, so a device
    /// that shares a network with the Mac comes back over it (the kernel then drops AWDL about half
    /// a minute later, as it did when no socket held it); one that shares none cannot, which is
    /// what off means. Clients on any other interface are untouched, and so is every remote
    /// session: the remote door never listens on peer-to-peer Wi-Fi (RemoteTLS), and who reaches it
    /// is Remote Access's to say, not Direct Wireless's. A home connection the device gate still
    /// reads (the floor above "0") is not a client yet: it is judged the same way as the gate admits
    /// it (`droppedForDirectWireless`, from the plain door's `accept` or the TLS home door's Door).
    private func disconnectPeerToPeerClients() {
        // An ask or a proof in flight over peer-to-peer Wi-Fi goes too (a TLS home door).
        homeDoor?.cancelPending { runsPeerToPeer($0) }
        for client in clients.values where !client.route.isRemote && runsPeerToPeer(client.connection) {
            disconnectOverPeerToPeer(client.connection, device: client.device)
        }
    }

    /// One line, then the close: a client's state handler then prints "Client left" and forgets
    /// it; a connection the gate held was never registered and prints nothing more. On `queue`.
    private func disconnectOverPeerToPeer(_ c: NWConnection, device: String?) {
        let endpoint = "\(c.endpoint)"
        let who = device.map { "\($0) at \(endpoint)" } ?? endpoint
        print("Direct wireless off: disconnecting \(who), which was connected over peer-to-peer Wi-Fi; it can reconnect over the network.")
        c.cancel()
    }

    /// Direct Wireless turned off while the device gate read this home connection's hello (up to
    /// 2 s): the replacement, once advertised, disconnected the clients on peer-to-peer Wi-Fi without
    /// it, so it goes now, as it would have gone then (its line, the close), and true. False when it
    /// may be admitted. `acceptedPeerToPeer`: the listener that accepted it included peer-to-peer
    /// Wi-Fi. At either kind of home door (the plain one's `accept`, a TLS one's Door). On `queue`.
    func droppedForDirectWireless(_ c: NWConnection, acceptedPeerToPeer: Bool, hello: Hello) -> Bool {
        guard acceptedPeerToPeer, swap == .idle, !direct.on, runsPeerToPeer(c) else { return false }
        let name = SafeText.label(hello.device ?? "")
        disconnectOverPeerToPeer(c, device: name.isEmpty ? nil : name)
        return true
    }

    /// Whether a client reaches this Mac over peer-to-peer Wi-Fi (ClientLink), with the TEST ONLY
    /// stand-in interface counted as such on a host that does not advertise. On `queue`.
    private func runsPeerToPeer(_ c: NWConnection) -> Bool {
        ClientLink.runsPeerToPeer(endpoint: "\(c.endpoint)",
                                  pathInterfaces: c.currentPath?.availableInterfaces.map(\.name) ?? [],
                                  peerToPeer: peerToPeerRule)
    }

    /// A home client's link (ClientLink.route) over `path`: the interface its address is scoped to,
    /// as the address itself types it, then the path's interfaces, and the one that owns the address it
    /// came in at. Wired for a session on the USB cable, whatever its interface is called (`onCable`). The
    /// same stand-in counts as peer-to-peer, so a test client this host would disconnect is shown as
    /// Direct; and under SILL_TEST_ETHERNET one that came in at the address said is on this Mac's
    /// Ethernet. On `queue`.
    private func link(_ c: NWConnection, path: NWPath?, onCable: Bool) -> ClientLink.Route? {
        if testHost, let said = testEthernet(), let local = Self.pathLocal(c), IPBytes.parse(local) == said { return .ethernet }
        var interfaces: [NWInterface] = []
        if case .hostPort(let host, _) = c.endpoint, case .ipv6(let address) = host, let scoped = address.interface {
            interfaces.append(scoped)
        }
        interfaces += path?.availableInterfaces ?? []
        let route = ClientLink.route(endpoint: "\(c.endpoint)", interfaces: interfaces.map(Self.linkInterface),
                                     arrival: arrival(of: c).interface, peerToPeer: peerToPeerRule)
        return onCable && route == .ethernet ? .wired : route
    }

    /// ClientLink's peer-to-peer rule, with the TEST ONLY stand-in interface on a host that does not
    /// advertise.
    private var peerToPeerRule: (String) -> Bool {
        let standIn = testHost ? Self.testPeerToPeerInterface : nil
        return { ClientLink.isPeerToPeer(interface: $0) || $0 == standIn }
    }

    /// An interface as ClientLink spells it, case for case.
    private static func linkInterface(_ interface: NWInterface) -> ClientLink.Interface {
        let type: ClientLink.Interface.Kind
        switch interface.type {
        case .wifi: type = .wifi
        case .wiredEthernet: type = .wiredEthernet
        case .cellular: type = .cellular
        case .loopback: type = .loopback
        case .other: type = .other
        @unknown default: type = .other   // a type newer than this code: no word rather than a wrong one
        }
        return ClientLink.Interface(name: interface.name, type: type)
    }

    /// On `queue`: a replacement could not be bound, or failed once bound. Refused on its old port,
    /// it takes any port. Refused there too, the listener has failed and the existing rule applies
    /// (the app shows it and keeps running; the CLI exits). It never goes back to the old flag: the
    /// listener runs what the setting says, or has visibly failed. `peerToPeer` takes the wanted
    /// value, so the next change either way replaces the dead listener: a toggle is also a retry.
    /// Failed while turning it off, the devices on peer-to-peer Wi-Fi are still disconnected (the
    /// app keeps running): off means no AWDL, listener or not.
    private func replacementFailed(_ e: NWError, swap n: Int) {
        guard swap == .settling(n) else { return }
        if let port = replacementPort {
            let who = swapIsRetry ? "Listener" : "Direct wireless \(direct.word)"
            print("\(who): port \(port.rawValue) unavailable (\(e)); trying another port.")
            bindReplacement(on: nil, swap: n)
            return
        }
        swap = .idle
        peerToPeer = wantedPeerToPeer
        registrationGone()   // the listener it replaced, and its registration, are gone
        print("Listener failed: \(e)")
        guard let handler = onListenerFailed else { exit(1) }   // the CLI, as always
        handler(e)
        onListenerState?(.failed(e))
        if !direct.on, !swapIsRetry { disconnectPeerToPeerClients() }
        scheduleRetry()
    }

    /// On `queue`, after the listener failed (Sill.app only: the CLI has exited): its next try,
    /// ListenerRetry's wait later, as a replacement on its port (another one if that is taken). A
    /// replacement started meanwhile (Direct Wireless) is the try.
    private func scheduleRetry() {
        listenerFailures += 1
        print(ListenerRetry.waitLine(failures: listenerFailures))
        retryItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            retryItem = nil
            beginSwap(retry: true)
        }
        retryItem = item
        queue.asyncAfter(deadline: .now() + ListenerRetry.delay(afterFailures: listenerFailures), execute: item)
    }

    /// The Mac woke: a failed listener waiting for its next try is tried now (mDNSResponder restarts
    /// around a sleep). Nothing otherwise. Thread-safe.
    func retryFailedListenerNow() {
        queue.async { [self] in
            guard let item = retryItem else { return }
            item.cancel(); retryItem = nil
            beginSwap(retry: true)
        }
    }

    /// On `queue`, from the home door (StallRun, issue #314): devices' connections stall one after another before Sill sees
    /// a byte of them, so the listener is replaced once, on its own port, as a Direct Wireless change replaces it: whatever
    /// holds them meets a new listener. The connections it accepted stay. Sill.app's alone, since a replacement that
    /// failed would end the CLI, and a test host's under SILL_TEST_STALLS. False when it is not replaced: a replacement or
    /// a failed listener's next try is under way.
    func replaceStalledListener() -> Bool {
        guard onListenerFailed != nil || (testHost && Door.testStalls), started, swap == .idle, retryItem == nil else { return false }
        beginSwap(retry: true)
        return swap != .idle
    }

    /// On `queue`: whether a device whose connections would count (StallRun.counts) is connected through that door.
    func servesDevice(remote: Bool) -> Bool {
        clients.values.contains { $0.route.isRemote == remote && StallRun.counts(origin: $0.route.origin.rawValue, fromThisMac: false) }
    }

    // MARK: The registration's refresh (ServiceRefresh)

    /// The name Bonjour registered while that registration lasts; nil before the first, after a `.remove` and
    /// after the listener failed. Thread-safe: the status reads it when the listener says it is ready.
    var registeredServiceName: String? {
        portLock.lock(); defer { portLock.unlock() }
        return registeredName
    }

    /// On `queue`: Bonjour registered `name`. A series of tries under way ends.
    private func registered(_ name: String) {
        portLock.lock(); registeredName = name; portLock.unlock()
        guard refreshCause != nil else { return }
        refreshItem?.cancel(); refreshItem = nil
        refreshCause = nil
        print(ServiceRefresh.registeredLine(name: name))
    }

    /// On `queue`: Bonjour removed the registration (or, TEST ONLY, SILL_TEST_REGISTRATION's `drop` says it
    /// did). In Sill.app a series of tries starts, which sets it again if no new one comes.
    private func registrationRemoved() {
        portLock.lock(); let name = registeredName; registeredName = nil; portLock.unlock()
        guard refreshes else { return }
        print(ServiceRefresh.removedLine(name: name))
        startRefresh(.removed)
    }

    /// On `queue`: the listener failed, and its registration with it. ListenerRetry tries it again; a
    /// series of tries under way stops.
    private func registrationGone() {
        portLock.lock(); registeredName = nil; portLock.unlock()
        refreshItem?.cancel(); refreshItem = nil
        refreshCause = nil
    }

    /// The Mac woke, or its network changed: the service is set again after ServiceRefresh's short wait,
    /// and more tries follow while nothing is registered. Thread-safe; nothing in the CLI.
    func refreshRegistration(_ cause: ServiceRefresh.Cause) {
        queue.async { [self] in startRefresh(cause) }
    }

    /// On `queue`: starts a series of tries when ServiceRefresh says so.
    private func startRefresh(_ cause: ServiceRefresh.Cause) {
        guard refreshes, started,
              ServiceRefresh.starts(cause, running: refreshCause != nil, listenerFailing: listenerFailures > 0,
                                    registered: registeredName != nil) else { return }
        refreshCause = cause
        scheduleRefresh(try: 1)
    }

    /// On `queue`: try `n` of the series, ServiceRefresh's wait from now; past the last, the series stops.
    private func scheduleRefresh(try n: Int) {
        guard let cause = refreshCause else { return }
        guard let wait = ServiceRefresh.delay(beforeTry: n) else {
            print(ServiceRefresh.stopLine(cause))
            refreshCause = nil
            return
        }
        print(ServiceRefresh.waitLine(cause, try: n))
        refreshItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            refreshItem = nil
            refreshDue(try: n)
        }
        refreshItem = item
        queue.asyncAfter(deadline: .now() + wait, execute: item)
    }

    /// On `queue`: try `n` is due. Made when ServiceRefresh says it is still needed: the service set on the
    /// running listener again, or the listener replaced (no replacement while one is under way: it registers
    /// anyway); then the next try waits. Otherwise the series ends.
    private func refreshDue(try n: Int) {
        guard let cause = refreshCause else { return }
        guard ServiceRefresh.tryNeeded(cause, try: n, registered: registeredName != nil, listenerFailing: listenerFailures > 0) else {
            refreshCause = nil
            return
        }
        let step = ServiceRefresh.step(try: n)
        print(ServiceRefresh.stepLine(step, try: n))
        switch step {
        case .setService:
            if swap == .idle { listener.service = makeService() }
        case .replaceListener:
            beginSwap(retry: true)
        }
        scheduleRefresh(try: n + 1)
    }

    /// On `queue`, from `start()` where the refresh runs: the Mac's network watched, and a usable network that
    /// differs from the last one seen starts a series (ServiceRefresh.networkChanged). Only its Wi-Fi and wired
    /// interfaces count, never peer-to-peer Wi-Fi.
    private func watchNetwork() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let interfaces = path.availableInterfaces.filter {
                ServiceRefresh.homeInterface(name: $0.name, wifiOrWired: $0.type == .wifi || $0.type == .wiredEthernet)
            }
            let network = ServiceRefresh.Network(satisfied: path.status == .satisfied, interfaces: interfaces.map(\.name),
                                                 gateways: path.gateways.map { "\($0)" })
            let changed = ServiceRefresh.networkChanged(from: lastNetwork, to: network)
            lastNetwork = network
            if changed { startRefresh(.network) }
        }
        pathMonitor = monitor
        monitor.start(queue: queue)
    }

    /// TEST ONLY (SILL_TEST_REGISTRATION), on `queue` at the first registration: each event at its second.
    private func scheduleTestRegistrationEvents() {
        guard testHost, serviceIsTest, let events = Self.testRegistration else { return }
        for event in events {
            queue.asyncAfter(deadline: .now() + event.at) { [weak self] in
                guard let self else { return }
                print("Test registration: \(event.cause.words) (SILL_TEST_REGISTRATION).")
                if event.cause == .removed { registrationRemoved() } else { startRefresh(event.cause) }
            }
        }
    }

    /// Starts listening and advertising. Thread-safe: from here on the listener lives on `queue`.
    /// A closed home door (no identity) never listens: one line, and the CLI exits as it does when
    /// its listener fails; the app keeps running and says why.
    func start() {
        queue.async { [self] in
            if case .closed(let why) = homeMode {
                print("Home door unavailable: \(why).")
                if onListenerFailed == nil { exit(1) }   // the CLI, as when its listener fails
                return
            }
            if onListenerFailed != nil, !testHost, radio == nil {
                let watch = RadioWatch()
                watch.onChange = { [weak self] in self?.queue.async { self?.lookAtRadio() } }
                watch.start()
                radio = watch
            }
            // Set before start (the setting at launch): build the listener with it, nothing to replace.
            if wantedPeerToPeer != peerToPeer {
                do {
                    let l = try makeListener(peerToPeer: wantedPeerToPeer, port: nil)
                    l.service = makeService()
                    wire(l)
                    listener = l
                    peerToPeer = wantedPeerToPeer
                } catch {
                    print("Direct wireless \(wantedPeerToPeer ? "on" : "off"): the listener could not be built (\(error)); listening with it \(peerToPeer ? "on" : "off").")
                }
            }
            started = true
            // The TXT record is set by now (the coordinator sets it before start): a fresh tag; and the Mac's
            // name for Sill, which the coordinator may have set since init.
            if txtRecord != nil || serviceNameAndType != nil { listener.service = makeService() }
            listener.start(queue: queue)
            if refreshes { watchNetwork() }   // the registration's refresh at a network change (ServiceRefresh)
        }
    }

    /// The Mac's own name for Sill changed (NameRules.macName, at most 63 bytes): the Bonjour registration takes
    /// it, on the running listener at once (or the next registration during a Direct Wireless replacement, whose
    /// advertising step reads the current value). The synthetic hosts, which advertise nothing, only keep it; a
    /// test registration (SILL_TEST_SERVICE_TYPE) takes it too, under its test type, so a test can watch it.
    /// Thread-safe; returns at once.
    func setServiceName(_ name: String) {
        queue.async { [self] in
            if !name.isEmpty { macName = name }   // the goodbyes' words, read on this queue
            guard let s = serviceNameAndType, s.name != name, !name.isEmpty else { return }
            retiredServiceNames.insert(s.name)
            retiredServiceNames.remove(name)
            serviceNameAndType = (name, s.type)
            guard started, swap == .idle else { return }
            listener.service = makeService()
            print("Advertised as \u{201C}\(name)\u{201D}" + (serviceIsTest ? " (the test registration)." : "."))
        }
    }

    /// Require pairing changed: the TXT record's `p` again. Setting the running listener's service
    /// with the same name and type updates the record in place (H0's P1: no removal, no "(2)", and
    /// no registration callback, so the status keeps its name). During a Direct Wireless
    /// replacement it does nothing: the replacement's advertising step reads the current value.
    /// Thread-safe.
    func updateService() {
        queue.async { [self] in
            guard started, swap == .idle, serviceNameAndType != nil, txtRecord != nil else { return }
            listener.service = makeService()
        }
    }

    /// What this Mac says of its Ethernet changed (EthernetWatch): `line` in Sill.app's log (the CLI's stdout stays as it
    /// was), and the record again, once Bonjour has the service (`catchRecordUp`). Thread-safe.
    func ethernetChanged(_ line: String) {
        queue.async { [self] in
            if onListenerFailed != nil || testHost { print(line) }
            recordBehind = true
            catchRecordUp()
        }
    }

    /// On `queue`: the record set again when it is behind (`recordBehind`) and both the port and the registration are there.
    /// During a Direct Wireless replacement nothing: its advertising step reads what is said by then.
    private func catchRecordUp() {
        guard recordBehind, started, swap == .idle, txtRecord != nil, serviceNameAndType != nil, port != nil, registeredServiceName != nil else { return }
        listener.service = makeService()
    }

    /// The port the listener got, once it is ready: how test clients reach the synthetic host.
    var port: UInt16? {
        portLock.lock(); defer { portLock.unlock() }
        return readyPort
    }

    /// The home door. A TLS door hands the connection to its Door, which admits it, runs the device
    /// gate and registers it through `serve`. A plain one registers it only once it is ready, its
    /// origin is one the home door admits and, with the device floor above "0", its first message is
    /// a hello the floor admits: until then it gets nothing, counts for nothing, and prints nothing.
    /// `peerToPeer`: the accepting listener included peer-to-peer Wi-Fi.
    private func accept(_ connection: NWConnection, peerToPeer: Bool) {
        if let homeDoor { homeDoor.accept(connection, peerToPeer: peerToPeer); return }
        let client = Client(connection)
        client.acceptedPeerToPeer = peerToPeer
        let id = ObjectIdentifier(connection)
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                // Once: a second .ready changes nothing, also while the gate reads the first message.
                guard self.clients[id] == nil, !client.judging else { return }
                let origin = self.origin(of: connection)
                guard OriginPolicy.homeAdmits(origin) else {
                    // Through a tunnel or from the internet: never registered, zero bytes sent.
                    connection.cancel()
                    self.homeRefusals.count(origin == .vpn ? "vpn" : "internet")
                    return
                }
                client.route = .home(origin, peer: nil)
                let admit = { (hello: Hello?) in
                    client.link = self.link(connection, path: connection.currentPath, onCable: client.onCable)
                    client.linkMbps = self.linkSpeed(client, path: connection.currentPath)
                    guard self.register(client) else { return }
                    print("Client connected: \(connection.endpoint)")
                    self.receiveLoop(client)
                    self.onClientConnected?(connection, client.route, client.link)
                    if let hello { self.took(hello, from: client) }
                }
                // The floor at "0": registered at once, as always. Above it: by the first message.
                client.judging = true
                self.gate(connection) { hello in
                    if let hello, self.droppedForDirectWireless(connection, acceptedPeerToPeer: client.acceptedPeerToPeer, hello: hello) { return }
                    admit(hello)
                }
            case .failed:
                // Cancelled at once: a failed connection that is only forgotten keeps its socket.
                connection.cancel()
                self.unregister(id)
            case .cancelled:
                self.unregister(id)
            default: break
            }
        }
        // The link follows the path: reported once the client is registered, then on every change.
        // An established connection keeps its interface (TCP does not move), so a change is rare; a
        // cable pulled mid-session ends the connection instead, and the device's reconnect is a new
        // client with its own link.
        connection.pathUpdateHandler = { [weak self] path in
            guard let self, self.clients[id] === client else { return }
            let link = self.link(connection, path: path, onCable: client.onCable)
            guard link != client.link else { return }
            client.link = link
            self.onClientRouteChanged?(connection, link)
            self.directDevicesChanged()
        }
        connection.start(queue: queue)
    }

    /// While set (`holdNewSessions`): a session that would be registered gets this goodbye instead and is
    /// closed. The automatic update's install (Sill.app's AppUpdater), which must never disconnect anyone:
    /// it holds new sessions, then looks at how many are connected, in one step on `queue`, so no device
    /// can connect between its look and its quit. On `queue`.
    private var heldGoodbye: Goodbye?

    /// Holds every new session from now on (each answered with the "restarting" goodbye: its message names
    /// this Mac, and the device reconnects by itself), or releases the hold (`hold` false), and says how
    /// many sessions are registered at this moment. Zero with the hold on: none is, and none can be until
    /// it is released. Waits for `queue`: never from `queue` itself.
    func holdNewSessions(_ hold: Bool) -> Int {
        dispatchPrecondition(condition: .notOnQueue(queue))
        let goodbye = hold ? Goodbye(reason: Goodbye.restarting,
                                     message: "\(macName) is restarting Sill to install an update. It reconnects in a moment.",
                                     reconnect: true) : nil
        return queue.sync {
            heldGoodbye = goodbye
            return clients.count
        }
    }

    /// On `queue`: from now on `client` gets broadcasts, ticks and the catalog. False, and the connection
    /// closed with the hold's goodbye, while new sessions are held.
    @discardableResult
    private func register(_ client: Client) -> Bool {
        if let goodbye = heldGoodbye {
            print("Held \(client.connection.endpoint): Sill is restarting to install an update.")
            Self.closeWithGoodbye(goodbye, on: client.connection, queue: queue)
            return false
        }
        client.connectedAt = Date().timeIntervalSince1970
        client.lastHeardAt = client.connectedAt
        client.catalog = CatalogHold(now: ProcessInfo.processInfo.systemUptime)
        if let weakLink { client.weakLink = TestLink(weakLink, connection: client.connection, queue: queue) }
        heard(ObjectIdentifier(client.connection))
        clients[ObjectIdentifier(client.connection)] = client
        // Another device's picture comes before a test.
        if test.owner != nil { endTest(told: .streaming) }
        updatePictureRests()
        onClientCountChanged?(clients.count)
        directDevicesChanged()
        updateTicking()
        updateSweep()
        return true
    }

    /// A session a TLS door admitted, already `.ready` and pinned, once the device gate has let it
    /// in (its Door runs `gate` first, and judges again what changed meanwhile): registered like a
    /// plain home client, with its route, then `admitted` (the door's "Client connected" or "Remote
    /// client connected" line), then its hello, when the gate read one (`took`). A remote session has
    /// no link (its card names the route, "through Tailscale"); a home one's link is read at
    /// registration and then follows the path, as the plain door's does. On `queue`.
    func serve(_ connection: NWConnection, route: ClientRoute, hello: Hello?, admitted: () -> Void = {}) {
        let client = Client(connection)
        client.route = route
        // As its route says: every session a Door admits is TLS (a remote one, or a home one with its
        // peer's key); a home route without a peer is a plain connection and keeps the plain door's
        // tick rule (the pacing harness's home client, Scripts/pacing).
        client.encrypted = route.encrypted
        client.onCable = route.cableDevice != nil
        let id = ObjectIdentifier(connection)
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed:
                connection.cancel()
                self.unregister(id)
            case .cancelled:
                self.unregister(id)
            default: break
            }
        }
        if !route.isRemote {
            client.link = link(connection, path: connection.currentPath, onCable: client.onCable)
            client.linkMbps = linkSpeed(client, path: connection.currentPath)
            connection.pathUpdateHandler = { [weak self] path in
                guard let self, self.clients[id] === client else { return }
                let link = self.link(connection, path: path, onCable: client.onCable)
                guard link != client.link else { return }
                client.link = link
                client.linkMbps = self.linkSpeed(client, path: path)
                self.onClientRouteChanged?(connection, link)
                self.directDevicesChanged()
            }
        }
        guard register(client) else { return }
        receiveLoop(client)
        onClientConnected?(connection, route, client.link)
        admitted()
        if let hello { took(hello, from: client) }
    }

    /// Admitted remote sessions: how many. On `queue`.
    var remoteSessionCount: Int { clients.values.filter { $0.route.isRemote }.count }

    /// Every admitted session, of either door, whose route matches gets goodbye `reason` and is
    /// closed; `line` names one (its paired name, else the device's own, and its endpoint) for the
    /// log, and `done` gets how many there were. Each is marked revoked first (`Client.revoked`,
    /// `onClientRevoked`): from that queue turn on nothing it sends reaches the Mac but the up of a
    /// key or a button it holds down (RevokedInput), though its connection lasts until the goodbye is
    /// handed to the network, or 0.25 s. Thread-safe.
    func closeSessions(_ reason: String, matching: @escaping @Sendable (ClientRoute) -> Bool,
                       line: (@Sendable (String, String) -> String)? = nil, done: (@Sendable (Int) -> Void)? = nil) {
        queue.async { [self] in
            let list = clients.values.filter { matching($0.route) }
            for client in list {
                client.revoked = true
                client.endedByMac = .cutOff
                onClientRevoked?(client.connection)
                if let line { print(line(client.route.pairedName ?? client.device ?? "a device", "\(client.connection.endpoint)")) }
                goodbye(Goodbye(reason: reason), to: client.connection)
            }
            done?(list.count)
        }
    }

    /// The same for one connection alone: its peer proved to be somebody else (QuantumDesk), and another session of the same
    /// device may be the real one. Thread-safe.
    func refuse(_ connection: NWConnection, _ words: Goodbye) {
        queue.async { [self] in
            guard let client = clients[ObjectIdentifier(connection)], !client.revoked else { return }
            client.revoked = true
            client.endedByMac = .cutOff
            onClientRevoked?(connection)
            goodbye(words, to: connection)
        }
    }

    // MARK: Goodbye (kind 22)

    /// Tells one admitted client why it is about to be closed, then closes it once the message is
    /// handed to the network or `within` has passed, whichever comes first: a registered client,
    /// whose connection the stream and the catalog share. A connection that was never registered
    /// closes with `closeWithGoodbye`. On `queue`.
    func goodbye(_ goodbye: Goodbye, to connection: NWConnection, within: TimeInterval = 0.25) {
        Self.sayGoodbye(payload: Wire.encode(goodbye), on: connection, link: clients[ObjectIdentifier(connection)]?.weakLink, queue: queue, within: within)
    }

    /// A kind 22 with this payload, then the close. On `queue`.
    private static func sayGoodbye(payload: Data, on connection: NWConnection, link: TestLink?, queue: DispatchQueue, within: TimeInterval) {
        let data = StreamMessage(kind: .goodbye, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                 payload: payload).serialized()
        let sent = NWConnection.SendCompletion.contentProcessed { _ in connection.cancel() }
        if let link { link.send(content: data, size: wireBytes(data.count), completion: sent) } else { connection.send(content: data, completion: sent) }
        queue.asyncAfter(deadline: .now() + within) { connection.cancel() }
    }

    /// Every admitted client, home and remote, gets `goodbye` (the app's Quit and the signal path:
    /// "quit"); returns once each message was handed to the network or after `within`. Call from
    /// any thread but the network queue.
    func goodbyeAll(_ goodbye: Goodbye, within: TimeInterval) {
        let group = DispatchGroup()
        group.enter()
        queue.async { [self] in
            let data = StreamMessage(kind: .goodbye, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                     payload: Wire.encode(goodbye)).serialized()
            for client in clients.values where client.connection.state == .ready {
                group.enter()
                client.send(content: data, completion: .contentProcessed { _ in group.leave() })
            }
            group.leave()
        }
        _ = group.wait(timeout: .now() + within)
    }

    // MARK: The device gate (DeviceGate)
    //
    // With the floor above "0", a ready session is held unregistered (no broadcast, tick, catalog,
    // device row, "Client connected" line or count) while its first message is read: a hello the
    // floor admits is served (`admit`); anything else is refused with the update goodbye and
    // closed, never registered, so neither "Client connected" nor "Client left" is printed for it.
    // One gate for every door: a TLS door's Door runs it once the key is admitted (the hello is the
    // first message inside TLS, and never comes on a pairing connection), the plain home door at
    // `.ready`; the refusals, their lines and the loop slowdown are counted per source across both.

    /// Each source's refusals within the last `DeviceGate.loopWindow` (the loop slowdown), and the
    /// sources whose Refused line was printed within the last minute, with how many more came since.
    /// On `queue`.
    private var gateRefusals: [String: [CFAbsoluteTime]] = [:]
    private var gateLog: [String: Int] = [:]

    /// The floor at "0" (every build that ships so far): `admit(nil)` at once, as always, and nothing
    /// is read ahead. Above it: reads `c`'s first message, within `DeviceGate.firstMessageDeadline`
    /// of now (`.ready`, or a TLS door's admission): a hello the floor admits calls `admit` with it;
    /// a lower version, a hello that does not decode, any other kind first, the end of the
    /// connection or nothing in time is refused (`refuse`), and `admit` is never called. On `queue`.
    func gate(_ c: NWConnection, admit: @escaping (Hello?) -> Void) {
        guard deviceFloor != .zero else { admit(nil); return }
        var decided = false          // on `queue`, like every closure here
        let refuse = { [weak self] (hello: Hello?) in
            guard let self, !decided else { return }
            decided = true
            self.refuse(c, hello: hello)
        }
        let deadline = DispatchWorkItem { refuse(nil) }
        queue.asyncAfter(deadline: .now() + DeviceGate.firstMessageDeadline, execute: deadline)
        c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { [weak self] data, _, _, _ in
            guard let self, !decided else { return }
            // An older device's viewport, pick or ping, a header no Sill sends, or the end: refused
            // at once, its payload unread.
            guard let data, let header = StreamMessage.parseHeader(data), header.kind == .hello,
                  header.payloadLength <= StreamMessage.maxClientPayload else {
                deadline.cancel()
                refuse(nil)
                return
            }
            let judge = { (payload: Data) in
                guard !decided else { return }
                deadline.cancel()
                let hello = Wire.decode(Hello.self, from: payload)
                if let hello, DeviceGate.admits(hello, floor: self.deviceFloor) {
                    decided = true
                    admit(hello)
                } else {
                    refuse(hello)
                }
            }
            if header.payloadLength == 0 { judge(Data()); return }
            c.receive(minimumIncompleteLength: header.payloadLength, maximumLength: header.payloadLength) { data, _, _, _ in
                guard let data, data.count == header.payloadLength else {
                    deadline.cancel()
                    refuse(nil)
                    return
                }
                judge(data)
            }
        }
    }

    /// A device the gate did not admit: the update goodbye (or SILL_TEST_GOODBYE's payload), then
    /// the close (`closeWithGoodbye`); one Refused line per source a minute, the rest counted. A
    /// source refused `DeviceGate.loopRefusals` times within the window hears it
    /// `DeviceGate.loopDelay` later. On `queue`.
    private func refuse(_ c: NWConnection, hello: Hello?) {
        let source: String
        if case .hostPort(let host, _) = c.endpoint { source = Self.addressText(host).text } else { source = "\(c.endpoint)" }
        let now = CFAbsoluteTimeGetCurrent()
        if gateRefusals.count > 256 { gateRefusals = gateRefusals.filter { $0.value.contains { now - $0 < DeviceGate.loopWindow } } }
        var times = (gateRefusals[source] ?? []).filter { now - $0 < DeviceGate.loopWindow }
        let slowed = DeviceGate.slows(refusedInWindow: times.count)
        times.append(now)
        gateRefusals[source] = times
        logRefusal(DeviceGate.refusedLine(hello, endpoint: "\(c.endpoint)", floor: deviceFloor), source: source)
        let payload = testGoodbye ?? Wire.encode(DeviceGate.refusal(hello, floor: deviceFloor, macName: macName))
        let queue = queue
        if slowed {
            queue.asyncAfter(deadline: .now() + DeviceGate.loopDelay) { Self.closeWithGoodbye(payload, on: c, queue: queue) }
        } else {
            Self.closeWithGoodbye(payload, on: c, queue: queue)
        }
    }

    /// The goodbye and close of a connection that was never registered, so nothing else sends to
    /// it: the gate's refusals, a session the gate held and its Door then refused (DoorPolicy's
    /// `afterGate`), and a TLS door's goodbyes at `.ready` (Remote Access off, the session limit).
    /// The message, then this side's end (FIN; over TLS its close_notify first), then whatever the
    /// device still sends read and dropped until it closes too (at most `DeviceGate.closeWait`),
    /// then the connection cancelled. Cancelling at once, with what the device sent still unread,
    /// makes TCP answer with a reset, which can reach the device before it has read the goodbye
    /// (sillclient, sending on after its hello, got the goodbye and then ECONNRESET), and a device
    /// from 2026-09-25 on sends its hello as soon as its connection is ready; a device that loses
    /// the goodbye reads the reset instead and redials. On `queue`.
    static func closeWithGoodbye(_ goodbye: Goodbye, on c: NWConnection, queue: DispatchQueue) {
        closeWithGoodbye(Wire.encode(goodbye), on: c, queue: queue)
    }

    /// The same with this kind 22 payload (the gate's refusal, or SILL_TEST_GOODBYE's). On `queue`.
    private static func closeWithGoodbye(_ payload: Data, on c: NWConnection, queue: DispatchQueue) {
        let data = StreamMessage(kind: .goodbye, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                 payload: payload).serialized()
        c.send(content: data, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in })
        func drain() {
            c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { _, _, isComplete, error in
                if isComplete || error != nil { c.cancel(); return }
                drain()
            }
        }
        drain()
        queue.asyncAfter(deadline: .now() + DeviceGate.closeWait) { c.cancel() }
    }

    /// The first refusal of a source in a minute prints its line; the rest of that minute's are
    /// counted and printed in one line when it is up, and so on while they keep coming. On `queue`.
    private func logRefusal(_ line: String, source: String) {
        if let n = gateLog[source] {
            gateLog[source] = n + 1
            return
        }
        print(line)
        gateLog[source] = 0
        armRefusalLog(source)
    }

    private func armRefusalLog(_ source: String) {
        queue.asyncAfter(deadline: .now() + RefusalSummary.interval) { [weak self] in
            guard let self, let n = self.gateLog[source] else { return }
            guard n > 0 else { self.gateLog[source] = nil; return }
            print(DeviceGate.countLine(n, source: source, floor: self.deviceFloor))
            self.gateLog[source] = 0
            self.armRefusalLog(source)
        }
    }

    /// A device's hello, the first of its connection (after the gate, or in the receive loop): its
    /// name for the log until its stats name it, one line, and the callback. It never refuses: with
    /// the floor at "0" every device is served, and above it the gate has judged it already. On
    /// `queue`.
    private func took(_ hello: Hello, from client: Client) {
        client.helloSeen = true
        let c = client.connection
        let name = SafeText.label(hello.device ?? "")
        if client.device == nil, !name.isEmpty { client.device = name }
        print(DeviceGate.helloLine(hello, endpoint: "\(c.endpoint)"))
        // The Mac's sound goes only to a device that said it plays a codec this host makes.
        client.audioCodec = AudioCodec.choose(offered: hello.audio)
        client.soundRests = (hello.soundRests ?? 0) >= AudioRest.generation
        client.viewsOffConsole = (hello.offConsoleView ?? 0) >= LockedMac.viewGeneration
        client.takesHDR = HDRWire.deviceTakes(hello.hdr)
        client.camera = max(0, hello.camera ?? 0)
        client.takesFiles = (hello.files ?? 0) >= FilePolicy.deviceTakes
        client.takesStats = StatsWire.deviceTakes(hello.stats)
        client.takesTextFocus = TextFocusPolicy.takesTextFocus(hello)
        client.takesTest = ConnectionTestWire.takes(hello.connectionTest)
        if client.takesTextFocus { textFocusAsked(true, by: client) }
        updateAudioListeners()
        onClientHello?(c, hello)
    }

    // MARK: The sweep: each device's link, who is gone, and the keyframe a still window owes
    //
    // Once a second while any client is registered, each client's second is closed into its link
    // judge (LinkJudge; every client, at home too: the pacing only counts for it), and a change is
    // reported (`onClientLinkChanged`).
    //
    // A client too far behind is dropped here as before every frame (`evicts`: the ceiling and the
    // drain backstop, Backlog), so a still window, which brings no frame, drops it too. A home client
    // that stops draining for 4 s is gone (8 s grace after connecting). A remote one can legitimately
    // take longer: on a 2 Mbps uplink a 1.5 MB keyframe needs 6 s to hand off. So a remote client is
    // dropped when it has sent nothing for 8 s (it pings every 0.25 s and reports once a second, so
    // silence means it is gone), once 8 s have passed since it was admitted, and the drain backstop
    // gives it 15 s after a 15 s grace. The same sweep asks for the keyframe a client waits for once
    // the window has gone still.
    private var sweepTimer: DispatchSourceTimer?
    /// When the sweep last closed the clients' seconds: a client heard since then was heard in it.
    private var lastSweepAt: TimeInterval = 0
    static let remoteSilence: TimeInterval = 8

    /// On `queue`: a 1 s sweep while any client exists.
    private func updateSweep() {
        let wanted = !clients.isEmpty
        if wanted, sweepTimer == nil {
            lastSweepAt = Date().timeIntervalSince1970
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
            t.setEventHandler { [weak self] in self?.sweep() }
            t.resume()
            sweepTimer = t
        } else if !wanted, let t = sweepTimer {
            t.cancel(); sweepTimer = nil
        }
    }

    private func sweep() {
        let now = Date().timeIntervalSince1970
        let uptime = ProcessInfo.processInfo.systemUptime
        let since = lastSweepAt
        lastSweepAt = now
        if test.expired(uptime) { endTest(told: .stopped) }
        var waiting: [Client] = []
        var homeWaiting: [Client] = []
        var otherHomeKeyframeInFlight = false
        var calmHome = 0   // home clients that have lost nothing for HomePacing.calmAfter
        for client in clients.values {
            let second = LinkJudge.Second(sent: client.sentThisSecond, withheld: client.withheldThisSecond, taken: client.takenThisSecond,
                                          waiting: client.pendingBytes, heard: client.lastHeardAt > since)
            client.lastSecond = (client.sentThisSecond, client.withheldThisSecond)
            client.sentThisSecond = 0
            client.withheldThisSecond = 0
            client.takenThisSecond = 0
            if let verdict = client.judge.close(second) { onClientLinkChanged?(client.connection, verdict) }
            guard !client.evicted else { continue }
            // A part of the Mac's file that waits: the frames' quiet (FileFlow.keyframeWait) is only seen here.
            if client.fileSlot != nil { pumpFileSlot(client) }
            let silent = now - client.lastHeardAt
            if client.pendingImage != nil { pumpImage(client) }      // a backstop: each message taken also looks
            // An image that neither starts nor crosses (a device that pings and takes nothing): dropped as not
            // draining, at either door (ClipboardPolicy.imageStalls).
            if client.imageBusy, let since = client.imageSince,
               ClipboardPolicy.imageStalls(busyFor: now - since, bytes: client.imageBytesInFlight + (client.pendingImage?.count ?? 0)) {
                client.evicted = true
                print("Client not taking a clipboard image for \(Int(now - since)) s, dropping: \(client.connection.endpoint)")
                client.connection.cancel()
                continue
            }
            if client.route.isRemote {
                if now - client.connectedAt >= Self.remoteSilence, silent > Self.remoteSilence {
                    client.evicted = true
                    print("Client silent for \(Int(silent)) s, dropping: \(client.connection.endpoint)")
                    client.endedByMac = .silent
                    client.connection.cancel()   // its state handler forgets it
                    continue
                }
            }
            // A clipboard image waits for it or crosses it: its frames are withheld, so the drain eviction
            // (`evicts`) never meets it; silence does (ClipboardPolicy.dropsSilentWhileImage, at home).
            if !client.imageBusy, evicts(client, now: now, uptime: uptime) { continue }
            guard client.route.isRemote else {
                if client.imageBusy {
                    if ClipboardPolicy.dropsSilentWhileImage(silentFor: silent, connectedFor: now - client.connectedAt) {
                        client.evicted = true
                        print("Client silent for \(Int(silent)) s while a clipboard image was on its way, dropping: \(client.connection.endpoint)")
                        client.connection.cancel()
                    }
                    continue
                }
                if client.needsKeyframe, !client.awaitingFirstKeyframe,
                   client.pendingBytes > 0, client.oldestUnackedFrameAt == nil {
                    client.oldestUnackedFrameAt = now
                }
                if client.connection.state == .ready {
                    if client.homePacing.calm(now: uptime) { calmHome += 1 }
                    if client.homePacing.keyframesInFlight > 0 {
                        otherHomeKeyframeInFlight = true
                    } else if client.homePacing.canAskOnSweep(
                        needsKeyframe: client.needsKeyframe,
                        awaitingFirstKeyframe: client.awaitingFirstKeyframe,
                        inflightFrames: client.inflightFrames,
                        pendingBytes: client.pendingBytes
                    ) {
                        homeWaiting.append(client)
                    }
                }
                continue
            }
            if client.needsKeyframe, client.keyframeWanted, !client.awaitingFirstKeyframe, !client.imageBusy,
               client.pendingBytes <= Self.remoteIdleBytes, client.connection.state == .ready {
                waiting.append(client)
            }
        }
        // A client that lost a frame asks for its keyframe when a later frame comes (`paceRemote`,
        // `HomePacing`). Once the window has gone still, none comes, and it would keep the picture
        // from before the drop until the window next changes: the end of a scroll, the last letters
        // typed. So the sweep asks too, on the same terms (its queue idle, the request due); the
        // encoder then encodes the still window's last frame again (HEVCEncoder.requestKeyframe).
        // While frames come, whichever looks first asks, once.
        // At home each waiting client by its own terms (HomePacing.Requests.due): a one-off at once (and
        // its quick repeat 0.25 s later), a client that keeps losing frames spaced, later beside one that
        // keeps up; one request serves all.
        var ask = false
        if homeWaiting.contains(where: { c in
            homeKeyframeRequests.due(now: uptime, otherHomeKeyframeInFlight: otherHomeKeyframeInFlight,
                                     besideCalm: calmHome - (c.homePacing.calm(now: uptime) ? 1 : 0) > 0,
                                     oneOff: c.homePacing.asksSoon)
        }) {
            homeKeyframeRequests.recordRequest(now: uptime)
            for c in homeWaiting { c.homePacing.requested() }
            ask = true
        }
        if !waiting.isEmpty, remoteKeyframeDue(now) {
            lastRemoteKeyframeRequest = now
            for client in waiting { client.keyframeWanted = false }
            ask = true
        }
        if ask { onKeyframeNeeded?() }
    }

    /// When each registered client was last heard from (the header of any message, a ping included),
    /// by the repeat's clock (InputInjector.clock, seconds of system uptime): a held key repeats only
    /// while its device is heard (KeyRepeat.silence). Written on `queue`, read from the main actor.
    private let heardLock = NSLock()
    private var heardAt: [ObjectIdentifier: Double] = [:]

    /// On `queue`: `id` was heard from now.
    private func heard(_ id: ObjectIdentifier) {
        let now = ProcessInfo.processInfo.systemUptime
        heardLock.lock(); heardAt[id] = now; heardLock.unlock()
    }

    /// Input (kind 8) from the registered client `id`, by the repeat's clock: while the person uses the stream
    /// the Mac's files to that device go in a smaller window (FileFlow.active, FileHub).
    private var inputAt: [ObjectIdentifier: Double] = [:]
    private func inputHeard(_ id: ObjectIdentifier) {
        let now = ProcessInfo.processInfo.systemUptime
        heardLock.lock(); inputAt[id] = now; heardLock.unlock()
    }

    /// When the registered client `id` last sent input (kind 8), by the repeat's clock; nil for none. From any
    /// thread.
    func lastInput(from id: ObjectIdentifier) -> Double? {
        heardLock.lock(); defer { heardLock.unlock() }
        return inputAt[id]
    }

    /// When the registered client `id` was last heard from, by the repeat's clock; nil for one that
    /// is not registered (it left, or is not admitted yet). From any thread.
    func lastHeard(from id: ObjectIdentifier) -> Double? {
        heardLock.lock(); defer { heardLock.unlock() }
        return heardAt[id]
    }

    /// On `queue`: forgets a registered client, once ("Client left" and the callbacks). A
    /// connection that was never registered (refused, or failed before it was ready) leaves no line.
    private func unregister(_ id: ObjectIdentifier) {
        guard let client = clients.removeValue(forKey: id) else { return }
        heardLock.lock(); heardAt[id] = nil; inputAt[id] = nil; heardLock.unlock()
        pointerWatch?.clientLeft(id)
        print("Client left: \(client.connection.endpoint)")
        if let event = client.jumps.leaves(now: ProcessInfo.processInfo.systemUptime) { say(event, of: client) }
        lookAtRadio()
        if let link = client.weakLink { print(link.summary) }
        let now = Date().timeIntervalSince1970
        onClientDisconnected?(client.connection, DarkenPolicy.Departure(byMac: client.endedByMac, heardAgo: now - client.lastHeardAt,
                                                                       stuckFor: client.pendingBytes > 0 || client.sendFailed ? now - client.lastProgressAt : 0))
        onClientCountChanged?(clients.count)
        directDevicesChanged()
        updateTicking()
        updateSweep()
        updatePictureRests()
        if client.audioCodec != nil { updateAudioListeners() }
        if client.statsOn { statsSubscribersChanged() }
        if test.owner == id { endTest(told: nil) }
    }

    /// The source is changing: forget the old parameter sets and make every client wait for
    /// the next keyframe, so nobody decodes frames of the new window with the old format. Each
    /// client's link keeps its judgement (`resetLinks` is the coordinator's to call).
    func resetForNewStream() {
        queue.async { [self] in
            lastParameterSets = nil
            for client in clients.values {
                client.needsKeyframe = true
                client.awaitingFirstKeyframe = true
                client.kept = nil
                client.catalog.pictureDue(now: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    /// The stream runs at another quality, or stopped (LinkJudge.judgedAfresh): each client's link is
    /// judged afresh (LinkJudge.reset), and one that was not fine is reported fine, marked as a
    /// reset. A restart that keeps the quality never calls it. Thread-safe.
    func resetLinks() {
        queue.async { [self] in
            for client in clients.values {
                client.sentThisSecond = 0
                client.withheldThisSecond = 0
                if let verdict = client.judge.reset() { onClientLinkChanged?(client.connection, verdict) }
            }
        }
    }

    /// Each connection its own message (the devices' settings states, kind 16, one per connection):
    /// a registered, ready connection gets its own; any other is skipped without a word, as
    /// `broadcast` skips it, where `send(_:to:)` would print "send: no client for …" (a state can be
    /// built for a connection the server has just forgotten, before the coordinator hears it left).
    /// Thread-safe.
    func send(each messages: [(NWConnection, StreamMessage)]) {
        let items = messages.map { (ObjectIdentifier($0.0), $0.1.kind, $0.1.serialized(), CatalogHold.item($0.1.kind, $0.1.payload)) }
        queue.async { [self] in
            for (id, kind, data, item) in items {
                guard let client = clients[id], client.connection.state == .ready else { continue }
                if lockGate.withholds(kind) { withheld(kind, for: id); continue }   // a locked Mac (LockPolicy)
                if let item, holds(item, data, for: client) { continue }            // away: the picture first
                send(data, to: client)
            }
        }
    }

    // MARK: Stats for Nerds (kind 58, MacStats.swift; docs/stats-plan.md)

    /// Some connection subscribed to the Mac's figures: the coordinator builds them at its next second only then.
    /// Thread-safe.
    var statsWanted: Bool { statsWantedLock.withLock { statsWantedNow } }
    private let statsWantedLock = NSLock()
    /// Guarded by `statsWantedLock`; written on `queue` alone.
    private var statsWantedNow = false

    /// On `queue`: whether any connection subscribes, after one subscribed, stopped or left.
    private func statsSubscribersChanged() {
        let any = clients.values.contains { $0.takesStats && $0.statsOn }
        statsWantedLock.withLock { statsWantedNow = any }
    }

    /// The Mac's last second to every connection that subscribed (and whose hello said it takes it), one small message
    /// each, with that connection's own frames and link; nothing for any other. A locked Mac's too: the figures show nothing
    /// of the Mac's contents. Thread-safe.
    func sendMacStats(_ stats: MacStats) {
        let now = Date().timeIntervalSince1970
        queue.async { [self] in
            for client in clients.values where client.takesStats && client.statsOn && client.connection.state == .ready {
                var own = stats
                own.sent = client.lastSecond.sent
                own.dropped = client.lastSecond.withheld
                own.link = linkWord(client)
                own.linkMbps = client.linkMbps
                let payload = Wire.encode(own)
                guard payload.count <= StatsWire.maxPayload else { continue }
                send(StreamMessage(kind: .macStats, timestamp: now, isKeyframe: false, payload: payload).serialized(), to: client)
            }
        }
    }

    /// TEST ONLY (SILL_TEST_CABLE_MBPS, CableLink.testSpeed): every device counts as on a USB cable of this speed. Set
    /// before the server starts.
    var testCableMbps: Int?

    /// TEST ONLY (SILL_TEST_LINK, TestLinkShape.read): the weak link each device's bytes cross, both ways. Set before the
    /// server starts.
    var weakLink: TestLinkShape?

    /// The Mac's end of a client's link in kind 58's words; nil away from home and where it cannot be told.
    private func linkWord(_ client: Client) -> String? {
        guard !client.route.isRemote else { return nil }
        if client.onCable || testCableMbps != nil { return MacStats.cable }
        switch client.link {
        case .wired?: return MacStats.cable
        case .ethernet?: return MacStats.ethernet
        case .wifi?: return MacStats.wifi
        case .direct?: return MacStats.direct
        case nil: return nil
        }
    }

    /// The speed of the Mac's end of a client's link, in Mb/s: its cable's, read as it was admitted, or that of the wired
    /// interface its connection runs over; nil for any other, and where macOS says none.
    private func linkSpeed(_ client: Client, path: NWPath?) -> Int? {
        if let testCableMbps { return testCableMbps }
        if client.onCable { return client.route.cableMbps }
        guard !client.route.isRemote, client.link == .wired || client.link == .ethernet,
              let wired = path?.availableInterfaces.first(where: { $0.type == .wiredEthernet }) else { return nil }
        return InterfaceSnapshot.readCable(wired.name).linkSpeed.map { $0 / 1_000_000 }
    }

    /// One message to one client (catalog on connect). Thread-safe.
    func send(_ message: StreamMessage, to connection: NWConnection) {
        let data = message.serialized()
        let kind = message.kind
        let item = CatalogHold.item(kind, message.payload)
        queue.async { [self] in
            guard let client = clients[ObjectIdentifier(connection)] else {
                print("send: no client for \(connection.endpoint) (\(clients.count) known)")
                return
            }
            if lockGate.withholds(kind) { withheld(kind, for: ObjectIdentifier(connection)); return }   // a locked Mac (LockPolicy)
            if let item, holds(item, data, for: client) { return }      // away: the picture first (CatalogHold)
            if kind == .windowList { listed(message, to: [client]) }
            send(data, to: client)
        }
    }

    /// A device that takes kind 64 wants it from now on (its hello, or its own switch on again) or no longer (off): the
    /// coordinator looks at the Mac's focus only while one does, and tells it what is so now. On the network queue.
    /// `places`: and the kind of place, only while that device's own switch asks (TextPlacePolicy).
    var onTextFocusWanted: ((NWConnection, _ on: Bool, _ places: Bool) -> Void)?

    /// On `queue`.
    private func textFocusAsked(_ on: Bool, places: Bool = false, by client: Client) {
        guard client.takesTextFocus, on != client.textFocusOn || places != client.textFocusPlaces else { return }
        client.textFocusOn = on
        client.textFocusPlaces = places
        client.lastTextFocus = nil
        onTextFocusWanted?(client.connection, on, places)
    }

    /// A stable focus change, the current state for a connection that wants it from now on, or a tap for the one that
    /// made it (TextFocus.tapped: said however often). The one way kind 64 leaves this host, so a connection that did not
    /// opt in gets none. Thread-safe.
    /// Recheck the live lock gate here, after the main-actor hop; never send even a reset while withheld.
    /// `why` and `joined`: for the log (TextFocusWhy, TextFocusLines).
    func sendTextFocus(_ focus: TextFocus, to connection: NWConnection? = nil, why: String?, joined: Bool = false) {
        let target = connection.map(ObjectIdentifier.init)
        let now = Date().timeIntervalSince1970
        queue.async { [self] in
            guard !lockGate.withholds(.textFocus) else {
                for client in clients.values { client.lastTextFocus = nil }
                textFocusLines.withheld()
                return
            }
            var sent = false
            for (id, client) in clients where target == nil || target == id {
                let focus = client.textFocusPlaces ? focus : focus.withoutPlace
                guard client.textFocusOn, !client.revoked, !client.evicted, client.connection.state == .ready,
                      focus.tap == true || client.lastTextFocus != focus else { continue }
                client.lastTextFocus = focus.state
                send(StreamMessage(kind: .textFocus, timestamp: now, isKeyframe: false, payload: Wire.encode(focus)).serialized(), to: client)
                sent = true
            }
            // Log only: adding keyboard hints must not add bytes to the CLI's stdout.
            if sent { textFocusLines.told(focus, why: why, joined: joined, at: ProcessInfo.processInfo.systemUptime).forEach { HostLog.shared.append($0) } }
        }
    }
    private var textFocusLines = TextFocusLines()     // on `queue`

    /// A transfer's message to one device (kind 49, from FileHub on `sill.files`), skipped without a word
    /// once the device is gone. While the gate withholds files (a locked Mac, the off-console view) only a
    /// refusal or a cancel goes (LockPolicy.passesLocked), so a device hears at once why its transfer
    /// stopped. Thread-safe.
    func sendFileMessage(_ t: FileTransfer, to connection: NWConnection) {
        guard let payload = t.payload else { return }
        let data = StreamMessage(kind: .fileTransfer, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload).serialized()
        let passes = LockPolicy.passesLocked(t)
        queue.async { [self] in
            guard let client = clients[ObjectIdentifier(connection)], client.connection.state == .ready else { return }
            if !passes, lockGate.withholds(.fileTransfer) { withheld(.fileTransfer, for: ObjectIdentifier(connection)); return }
            send(data, to: client)
        }
    }

    // MARK: The Mac's files to a device (kind 34; docs/files-plan.md §6.3 and §7.2)
    //
    // A send path of its own, as the sound's: never in `inflight`, `inflightFrames` or the drain eviction, which
    // stay the picture's; counted in `pendingBytes` and, once taken, in `takenThisSecond`, so each device's link
    // judge sees the link carry it. FileHub hands one part at a time (`sendFilePart`); it waits in the device's
    // slot until FileFlow.hostMaySend says the picture needs nothing of the link (the connection holds no more
    // than 64 KiB, no keyframe is wanted while frames go, none is on its way), is handed to the connection, and
    // only then does FileHub hear `onFileRoom` and read the next. So a frame queues behind at most one part in
    // Sill's own queue, a keyframe behind none, and the acknowledgement window (FileSender) bounds the rest. A
    // transfer's kind 49s go through `sendFileMessage`, after the part before them (FileHub waits for the room).

    /// When a frame last went to any device (systemUptime); nil before the first. On `queue`.
    private var lastFrameAt: Double?

    /// One part (a whole kind 34) of the Mac's file to `connection`, from FileHub on `sill.files`: into its slot,
    /// and on as soon as the link allows. Dropped without a word when the device is gone, its slot is full
    /// (FileHub never does that), or the Mac reads locked (the gate withholds kind 34; the lock stops the
    /// transfer anyway). Thread-safe.
    func sendFilePart(_ data: Data, to connection: NWConnection) {
        queue.async { [self] in
            guard let client = clients[ObjectIdentifier(connection)], client.connection.state == .ready, client.fileSlot == nil else { return }
            client.fileSlot = data
            pumpFileSlot(client)
        }
    }

    /// On `queue`: the slot's part handed to the connection when the link allows (FileFlow.hostMaySend), then
    /// FileHub told there is room.
    private func pumpFileSlot(_ client: Client) {
        guard let data = client.fileSlot else { return }
        if lockGate.withholds(.fileChunk) {
            client.fileSlot = nil
            withheld(.fileChunk, for: ObjectIdentifier(client.connection))
            return
        }
        let since = lastFrameAt.map { ProcessInfo.processInfo.systemUptime - $0 }
        guard client.connection.state == .ready,
              FileFlow.hostMaySend(pendingBytes: client.pendingBytes, needsKeyframe: client.needsKeyframe && client.takes.takesPicture,
                                   keyframesInFlight: client.keyframesInFlight.count, sinceFrame: since) else { return }
        client.fileSlot = nil
        client.lastSentAt = Date().timeIntervalSince1970
        client.handed += Self.wireBytes(data.count)
        client.pendingBytes += data.count
        client.send(content: data, completion: .contentProcessed { [weak self, weak client] _ in
            guard let client else { return }
            client.pendingBytes -= data.count
            client.takenThisSecond += data.count
            if !client.route.isRemote {
                client.homePacing.bytesTaken(pendingBytes: client.pendingBytes)
                if client.oldestUnackedFrameAt != nil {
                    client.oldestUnackedFrameAt = (client.inflightFrames <= 0 && client.pendingBytes <= 0)
                        ? nil : Date().timeIntervalSince1970
                }
            }
            if client.fileSlot != nil { self?.pumpFileSlot(client) }
        })
        Stats.shared.bump("file.sent")
        onFileRoom?(client.connection)
    }

    /// A window list in two forms (StreamCoordinator.listMessages; docs/off-console-plan.md): the off-console
    /// view's to each device whose hello said it shows it (`Client.viewsOffConsole`), the plain one, as Sill for
    /// Mac 0.6.0 sends it, to every other. Thread-safe.
    func broadcastList(view: StreamMessage, plain: StreamMessage) {
        let viewData = view.serialized(), plainData = plain.serialized()
        queue.async { [self] in
            let ready = clients.values.filter { $0.connection.state == .ready }
            listed(view, to: ready.filter { $0.viewsOffConsole && !$0.catalog.isEmpty })
            listed(plain, to: ready.filter { !$0.viewsOffConsole && !$0.catalog.isEmpty })
            for client in ready {
                send(client.viewsOffConsole ? viewData : plainData, to: client)
            }
        }
    }

    /// The same to one device (the catalog on connect). Thread-safe.
    func sendList(view: StreamMessage, plain: StreamMessage, to connection: NWConnection) {
        let viewData = view.serialized(), plainData = plain.serialized()
        queue.async { [self] in
            guard let client = clients[ObjectIdentifier(connection)] else {
                print("send: no client for \(connection.endpoint) (\(clients.count) known)")
                return
            }
            listed(client.viewsOffConsole ? view : plain, to: [client])
            send(client.viewsOffConsole ? viewData : plainData, to: client)
        }
    }

    /// The client line's camera (docs/camera-plan.md §11), from ClientStats' camera fields, which a device sends while
    /// its camera runs (display only): ", camera 30 fps 2.4 Mbps" and its drops that second, or the
    /// pause it said, one of CameraFormat.pauses (anything else reads as `unavailable`: never a device's own text in the
    /// log). Nothing for a device whose camera does not run, so the line of every other device is as it was.
    static func cameraPart(_ stats: ClientStats) -> String {
        if let pause = stats.cameraPause {
            return ", camera paused (\(CameraFormat.pauses.contains(pause) ? pause : CameraFormat.unavailable))"
        }
        guard let fps = stats.cameraFps else { return "" }
        let mbps = stats.cameraKbps.map { String(format: " %.1f Mbps", Double(min(max(0, $0), 10_000_000)) / 1000) } ?? ""
        let dropped = (stats.cameraDropped ?? 0) > 0 ? ", \(stats.cameraDropped ?? 0) dropped" : ""
        return ", camera \(fps) fps\(mbps)\(dropped)"
    }

    /// A camera's type 3 to one device (CameraReceiver, from `sill.camera`): only to a device whose hello said it
    /// reads them (`Client.camera`), skipped without a word once it is gone, and withheld while the Mac is locked
    /// (LockPolicy: a device's camera is refused then). Thread-safe.
    func sendCamera(_ message: StreamMessage, to connection: NWConnection) {
        let data = message.serialized()
        queue.async { [self] in
            guard let client = clients[ObjectIdentifier(connection)], client.camera >= CameraCodec.generation,
                  client.connection.state == .ready else { return }
            if lockGate.withholds(.camera) { withheld(.camera, for: ObjectIdentifier(connection)); return }
            send(data, to: client)
        }
    }

    /// A message the gate withheld (LockPolicy): counted, and an icon's or the apps' reported
    /// (`onCatalogWithheld`). On the network queue.
    private func withheld(_ kind: StreamMessageKind, for id: ObjectIdentifier?) {
        Stats.shared.bump("lock.withheld")
        if kind == .appIcon || kind == .appList { onCatalogWithheld?(id) }
    }

    // MARK: The picture before the icons, away from home (CatalogHold; issues #427 and #484)
    //
    // An app's icon and a window's thumbnail for a device at the remote door never go straight to its connection:
    // they wait in its hold (`holds`) for its first picture; then the strip's go, and the rest while its link is idle
    // (`lookAtCatalogs`, every CatalogHold.look while any hold has something). Whatever kind of message brought them
    // (the catalog at connect, a pass of thumbnails, the unlock's) meets the same rule. The lock is asked again as each
    // goes, and drops what waits.

    /// Runs while any device's hold has something. On `queue`.
    private var catalogTimer: DispatchSourceTimer?

    /// On `queue`: true when `client` is away from home, and the message (an icon's or a thumbnail's) waits in its hold.
    private func holds(_ item: CatalogHold.Item, _ data: Data, for client: Client) -> Bool {
        guard client.route.isRemote else { return false }
        guard !client.evicted else { return true }
        client.catalog.hold(item, data, now: ProcessInfo.processInfo.systemUptime)
        if catalogTimer == nil {
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now(), repeating: CatalogHold.look, leeway: .milliseconds(5))
            t.setEventHandler { [weak self] in self?.lookAtCatalogs() }
            t.resume()
            catalogTimer = t
        }
        return true
    }

    /// On `queue`: these devices were just sent this window list; away, its apps' icons go first.
    private func listed(_ list: StreamMessage, to devices: [Client]) {
        let away = devices.filter { $0.route.isRemote }
        guard !away.isEmpty, let l = Wire.decode(WindowList.self, from: list.payload) else { return }
        let windows = l.windows.map { (id: $0.id, app: $0.bundleID) }
        for client in away { client.catalog.listed(windows) }
    }

    /// On `queue`, every CatalogHold.look while anything waits: each device's next ones, as many as its hold says.
    private func lookAtCatalogs() {
        let now = ProcessInfo.processInfo.systemUptime
        var waits = false
        for (id, client) in clients where !client.catalog.isEmpty {
            // A locked Mac (LockPolicy): nothing that waits may go. The unlock sends the device every icon and the apps
            // again (`onCatalogWithheld`), and every thumbnail is taken anew.
            if lockGate.withholds(.appIcon) || lockGate.withholds(.thumbnail) {
                withheld(client.catalog.drop() ? .appIcon : .thumbnail, for: id)
                continue
            }
            waits = true
            // A Connection Test measures this connection's speed: they wait as the picture does (`testHolds`).
            guard client.connection.state == .ready, !client.evicted, !client.testHolds else { continue }
            // Frames go, or it has just taken the picture again (`pictureTaken`) and its keyframe is due.
            let framesGo = lastFrameAt.map { now - $0 < FileFlow.keyframeWait } ?? false
                || now - client.pictureBackAt < CatalogHold.pictureWait
            let link = CatalogHold.Link(awaitsPicture: client.awaitingFirstKeyframe,
                                        keyframeBusy: !client.keyframesInFlight.isEmpty || client.imageBusy
                                            || (client.needsKeyframe && !client.awaitingFirstKeyframe && framesGo),
                                        waiting: client.pendingBytes, reached: reached(client))
            let n = client.catalog.ready(link, now: now)
            guard n > 0 else { continue }
            for _ in 0..<n {
                guard let data = client.catalog.next() else { break }
                send(data, to: client)
                client.catalog.went(end: client.handed, now: now)
            }
            if !client.catalog.iconsWait, !client.catalogSaid, client.catalog.iconsGone > 0 {
                client.catalogSaid = true
                print(CatalogHold.line(client.catalog, endpoint: "\(client.connection.endpoint)",
                                       after: Date().timeIntervalSince1970 - client.connectedAt))
            }
        }
        if !waits { catalogTimer?.cancel(); catalogTimer = nil }
    }

    /// On `queue`: how far into everything it was handed (`Client.handed`) this device has acknowledged, by TCP's count of
    /// what it has not; nil when TCP does not say. What the connection has not taken yet is not even sent.
    private func reached(_ client: Client) -> Int? {
        if let link = client.weakLink { return client.handed - client.pendingBytes - link.unacknowledged }
        guard let tcp = client.connection.metadata(definition: NWProtocolTCP.definition) as? NWProtocolTCP.Metadata else { return nil }
        return client.handed - client.pendingBytes - Int(tcp.availableSendBuffer)
    }

    /// `n` bytes of one message as TLS 1.3 puts them on the wire: 22 more for each record of at most 16 KB (its header, the
    /// content type and the tag). A tick of 14 bytes is 36.
    private static func wireBytes(_ n: Int) -> Int { n + 22 * (n / 16_384 + 1) }

    /// Client → host messages share the same framing. Small and rare, so read them one at a time.
    /// `"touches"`, as a kind 57 that carries fingers has it (TouchFrame).
    private static let touchesKey = Data("\"touches\"".utf8)

    private func receiveLoop(_ client: Client) {
        let c = client.connection
        client.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            guard let data, let header = StreamMessage.parseHeader(data) else {
                // EOF or a read error: the client closed (or was killed). Nothing else would notice
                // while no frames are being sent, so cancel here; the state handler prints and forgets it.
                if isComplete || error != nil { c.cancel() }
                return
            }
            client.lastHeardAt = Date().timeIntervalSince1970
            if self.clients[ObjectIdentifier(c)] === client { self.heard(ObjectIdentifier(c)) }
            // A header can announce up to 4 GiB and the read below would wait for all of it. No
            // client message comes near a megabyte but a clipboard image (12 MiB at most, and only from a
            // connection whose clipboard subscription takes them), so a bigger one is a broken or hostile peer.
            let cap = StreamMessage.maxClientPayload(for: header.kind, clipboardImages: client.clipboardImages)
            if header.payloadLength > cap {
                print("Closing \(c.endpoint): it announced a \(header.payloadLength)-byte message (the limit is \(cap >> 20) MB).")
                client.endedByMac = .cutOff
                c.cancel()
                return
            }
            let deliver = { (payload: Data) in
                // The lock's reading as this message arrived (LockPolicy): the coordinator judges it by the
                // more restrictive of this and the reading when it handles it.
                let arrived = self.lockGate.reading
                if client.revoked {
                    // The Mac no longer serves it (`closeSessions`): until its connection closes, only a
                    // key's or a button's up goes on, which the coordinator posts only if it lets go of
                    // something this device holds down (RevokedInput), and an Apple Pencil's up, cancel or
                    // leave, which it posts only while that device's pen has its tip down or is in range
                    // (PenTablet.stillGoes). No pong, no stats line, no pointer handed to it; the rest of
                    // its input is counted (`in.revoked`).
                    if header.kind == .input, let event = Wire.decode(InputEvent.self, from: payload), RevokedInput.mayLetGo(event) {
                        self.onMessage?(StreamMessage(kind: header.kind, timestamp: header.timestamp, isKeyframe: header.isKeyframe, payload: payload), c, arrived)
                    } else if header.kind == .pen, let pen = Wire.decode(PenInput.self, from: payload)?.checked(),
                              PenTablet.mayLetGo(pen) {
                        self.onMessage?(StreamMessage(kind: header.kind, timestamp: header.timestamp, isKeyframe: header.isKeyframe, payload: payload), c, arrived)
                    } else if header.kind == .input || header.kind == .gesture || header.kind == .pen || header.kind == .gamepad || header.kind == .touches {
                        // A revoked device's controllers: nothing more of them (PadHub lets its players go as the
                        // pairing's removal reaches it).
                        Stats.shared.bump("in.revoked")
                    }
                    self.receiveLoop(client)
                    return
                }
                // An Apple Pencil's message (kind 45) is input as kind 8 is: the ticks, the count
                // kind 26's `seen` carries (the device counts both, SessionLink) and the pointer.
                if header.kind == .input || header.kind == .pen {
                    self.lastInputAt = Date().timeIntervalSince1970
                    self.inputHeard(ObjectIdentifier(c))
                    if self.tickTimer == nil { self.updateTicking() }
                    // This device moves the Mac's pointer now. The count and the controller change
                    // in the same queue turn as every sample, so no kind 26 carries the new count
                    // with the old controller (docs/pointer-visibility-plan.md §3.3).
                    client.inputsRead += 1
                    let moves = header.kind == .pen ? PenTablet.movesPointer(payload: payload)
                                                    : PointerControl.movesPointer(payload: payload)
                    self.pointerWatch?.inputArrived(from: ObjectIdentifier(c), movesPointer: moves)
                }
                // A finger as a finger (kind 57) moves the Mac's pointer to where it lands and lifts (the coordinator's
                // pointerFollowsFinger), so its device is the one moving the pointer, as with kind 8, and is sent no kind 26
                // meanwhile: the Mac's arrow never shows under the finger. The count kind 26's `seen` carries stays kind 8's
                // and 45's alone, on both sides. A message that only says the device's Touch Mode moves nothing.
                if header.kind == .touches, NativeTouchSettings.pointerFollow != .off, payload.range(of: Self.touchesKey) != nil {
                    self.pointerWatch?.inputArrived(from: ObjectIdentifier(c), movesPointer: true)
                }
                // A controller's state, and a finger as a finger (kind 57), are the person's input too: they keep the ticks
                // going, as kind 8 does.
                if header.kind == .gamepad || header.kind == .touches {
                    self.lastInputAt = Date().timeIntervalSince1970
                    if self.tickTimer == nil { self.updateTicking() }
                }
                if header.kind == .ping {
                    // Echo straight back from the network queue: the round trip should measure the
                    // network and nothing else.
                    self.send(StreamMessage(kind: .pong, timestamp: header.timestamp, isKeyframe: false, payload: payload).serialized(), to: client)
                } else if header.kind == .clientStats {
                    // What the device sees, printed here so the latency number is in the Mac's log.
                    // The client reports every second; every other report (~2 s) is enough. The gate
                    // is 1.5 s, not 2, so arrival jitter on a 1 s cadence cannot stretch it to 3 s.
                    // A skipped report's maxima still reach the next line.
                    // Every report goes to `onClientStats` (the app's menu shows it live).
                    if let stats = Wire.decode(ClientStats.self, from: payload) {
                        // The device names itself: one clean line of at most 64 characters, never
                        // its raw text (a newline would forge a log line).
                        let name = SafeText.label(stats.device)
                        client.device = name.isEmpty ? nil : name
                        client.worstFrameAgeSincePrint = max(client.worstFrameAgeSincePrint, stats.frameAgeMaxMs ?? -1)
                        client.worstRttSincePrint = max(client.worstRttSincePrint, stats.rttMaxMs ?? -1)
                        if !client.route.isRemote,
                           let event = client.jumps.report(median: stats.rttMs, worst: stats.rttMaxMs, now: ProcessInfo.processInfo.systemUptime) {
                            self.say(event, of: client)
                        }
                        if client.link == .wifi || self.airSaid != nil { self.lookAtRadio() }
                        // The device's own count, added without overflow (ClientStats.lateSince): two
                        // reports of Int.max within a line's 1.5 s trapped here and ended Sill.
                        client.audioLateSincePrint = ClientStats.lateSince(client.audioLateSincePrint, adding: stats.audioLate)
                        let now = CFAbsoluteTimeGetCurrent()
                        // A device's own line for this log: a paired one's alone, and two a second at most (it reports once).
                        if now - client.lastNotePrint >= 0.5,
                           let line = DeviceNote.line(stats.note, device: client.device ?? "\(c.endpoint)", paired: client.route.pairedName != nil) {
                            client.lastNotePrint = now
                            print(line)
                        }
                        if now - client.lastStatsPrint >= 1.5 {
                            client.lastStatsPrint = now
                            let age = Self.medianAndWorst(stats.frameAgeMs, worst: stats.frameAgeMaxMs.map { _ in client.worstFrameAgeSincePrint })
                            let rtt = Self.medianAndWorst(stats.rttMs, worst: stats.rttMaxMs.map { _ in client.worstRttSincePrint })
                            // The Mac's sound, from a device that plays it: how far it trailed the picture
                            // that second, and the packets too late to play since the line before
                            // (docs/audio-plan.md §4.10).
                            var sound = ""
                            if let behind = stats.audioBehindMs, behind >= 0 {
                                sound = ", sound \(behind) ms behind" + (client.audioLateSincePrint > 0 ? ", \(client.audioLateSincePrint) late" : "")
                            }
                            client.audioLateSincePrint = 0
                            print("client \(client.device ?? "\(c.endpoint)"): \(stats.fps) fps, frame age \(age), rtt \(rtt)\(sound)\(Self.cameraPart(stats))")
                            client.worstFrameAgeSincePrint = -1
                            client.worstRttSincePrint = -1
                        }
                        if client.route.isRemote {
                            client.catalog.reported(rttMs: stats.rttMs, now: ProcessInfo.processInfo.systemUptime)
                        }
                        self.onClientStats?(c, stats)
                    }
                } else if header.kind == .hello {
                    // The device's hello: the first of this connection counts, a second is skipped
                    // without a line. Never a refusal here (see `took`).
                    if !client.helloSeen {
                        client.helloSeen = true
                        if let hello = Wire.decode(Hello.self, from: payload) { self.took(hello, from: client) }
                    }
                } else if header.kind == .macStats {
                    // Stats for Nerds: a device's ask, from one whose hello said it takes the figures; any other's,
                    // and one that is not an ask, changes nothing. Read here, never by the coordinator.
                    if client.takesStats, let on = StatsWire.subscribes(payload), on != client.statsOn {
                        client.statsOn = on
                        self.statsSubscribersChanged()
                    }
                } else if header.kind == .identityProof {
                    if !client.proofSeen, client.route.pairedName != nil {
                        client.proofSeen = true
                        self.onIdentityProof?(c, payload)
                    }
                } else if header.kind == .deviceTakes {
                    // What the device takes from now on (DeviceTakes). Read here, never by the coordinator.
                    if let takes = DeviceTakes.read(payload), takes != client.takes {
                        let before = client.takes
                        client.takes = takes
                        self.takesChanged(client, from: before)
                    }
                } else if header.kind == .textFocus {
                    // Text focus: the device's own switch, from one whose hello said it takes the kind (`textFocusAsked`);
                    // anything else changes nothing. Read here, never by the coordinator.
                    if let on = TextFocusAsk.wants(payload) { self.textFocusAsked(on, places: TextFocusAsk.wantsPlaces(payload), by: client) }
                } else if header.kind == .connectionTest {
                    // Connection Test: a device's step or its padding, from one whose hello said it takes the kind.
                    if client.takesTest { self.testMessage(payload, from: client) }
                } else if header.kind == .pairingWanted && client.route.isRemote {
                    // "Show your pairing code" comes only from a device near the Mac: ignored here.
                } else if header.kind == .gamepad {
                    // Game controllers (PadHub): off this queue at once, with the reading as they arrived.
                    if let onPad = self.onPadMessage {
                        onPad(StreamMessage(kind: header.kind, timestamp: header.timestamp, isKeyframe: header.isKeyframe, payload: payload), c, arrived)
                    } else {
                        Stats.shared.bump("pad.noHub")
                    }
                } else if header.kind == .camera, let onCamera = self.onCameraMessage {
                    // The device's camera (CameraReceiver): off this queue at once, in order; it drops a frame
                    // rather than queue too much of them, so this loop never waits for it.
                    onCamera(StreamMessage(kind: header.kind, timestamp: header.timestamp, isKeyframe: header.isKeyframe, payload: payload), c, arrived)
                } else if header.kind == .fileChunk || header.kind == .fileTransfer, let onFile = self.onFileMessage {
                    // Files (FileHub): off this queue at once; the loop reads on unless too much of them waits.
                    let size = payload.count
                    client.filesQueued += size
                    onFile(StreamMessage(kind: header.kind, timestamp: header.timestamp, isKeyframe: header.isKeyframe, payload: payload),
                           c, arrived) { self.fileHandled(client, size) }
                    if client.filesQueued > Self.fileBacklog { client.readPaused = true; return }
                } else if header.kind == .microphone, let onMicrophone = self.onMicrophoneMessage {
                    // A device's microphone (MicrophoneReceiver): off this queue at once, in order; it drops packets
                    // rather than queue too much of them, so this loop never waits for it.
                    onMicrophone(StreamMessage(kind: header.kind, timestamp: header.timestamp, isKeyframe: header.isKeyframe, payload: payload), c, arrived)
                } else {
                    self.onMessage?(StreamMessage(kind: header.kind, timestamp: header.timestamp, isKeyframe: header.isKeyframe, payload: payload), c, arrived)
                }
                self.receiveLoop(client)
            }
            if header.payloadLength == 0 { deliver(Data()); return }
            self.readPayload(client, length: header.payloadLength, into: nil, deliver: deliver)
        }
    }

    /// On `queue`: `client` said it takes something else of the stream than `before` (kind 65).
    private func takesChanged(_ client: Client, from before: DeviceTakes) {
        if client.takes.takesPicture != before.takesPicture {
            saysTakes(client, client.takes.takesPicture ? "takes the picture again" : "takes no picture for now")
            pictureTaken(by: client)
            onPictureTaken?(client.connection, client.takes.takesPicture)
        } else if client.audioCodec != nil, client.takes.takesSound != before.takesSound {
            saysTakes(client, client.takes.takesSound ? "takes the sound again" : "takes no sound for now")
        }
        updateAudioListeners()
    }

    /// On `queue`: `client` takes no picture from now on, or takes it again (its person left Sill, or is back). While it
    /// takes none, nothing is asked for it and nothing counts against its link, as before its first keyframe; back, it
    /// starts with a keyframe asked for at once, as when a device joins (at most one a second for each).
    private func pictureTaken(by client: Client) {
        updatePictureRests()
        client.keyframeWanted = false
        client.needsKeyframe = true
        client.awaitingFirstKeyframe = !client.takes.takesPicture
        guard client.takes.takesPicture else { return }
        let uptime = ProcessInfo.processInfo.systemUptime
        let wait = client.pictureBackAt + 1 - uptime
        client.pictureBackAt = uptime + max(0, wait)
        guard wait > 0 else { askKeyframeBack(for: client); return }
        queue.asyncAfter(deadline: .now() + wait) { [weak self, weak client] in
            guard let self, let client, self.clients[ObjectIdentifier(client.connection)] === client,
                  client.takes.takesPicture, client.needsKeyframe else { return }
            self.askKeyframeBack(for: client)
        }
    }

    /// The keyframe `client`'s picture comes back with, counted as asked for on its behalf, so the pacing asks for
    /// another only if this one does not come.
    private func askKeyframeBack(for client: Client) {
        if client.route.isRemote {
            lastRemoteKeyframeRequest = Date().timeIntervalSince1970
        } else {
            homeKeyframeRequests.recordRequest(now: ProcessInfo.processInfo.systemUptime)
            client.homePacing.requested()
        }
        onKeyframeNeeded?()
    }

    /// Whether there are devices and none of them takes the picture now: the encoder then keeps the newest frame and
    /// encodes none (HEVCEncoder.rests). Read from the capture's queue, written on `queue`.
    private let restLock = NSLock()
    private var rests = false
    var pictureRests: Bool { restLock.withLock { rests } }
    private func updatePictureRests() {
        let now = !clients.isEmpty && !clients.values.contains { $0.takes.takesPicture }
        restLock.withLock { rests = now }
    }

    /// One line of what a device takes, once a second at most for each.
    private func saysTakes(_ client: Client, _ what: String) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - client.lastTakesPrint >= 1 else { return }
        client.lastTakesPrint = now
        print("\(client.device ?? "\(client.connection.endpoint)") \(what).")
    }

    /// The most of a client's payload one read asks for: every message but a clipboard image is one read,
    /// as before; an image's is many, each a sign of life.
    static let payloadPiece = 256 * 1024

    /// A message's payload that grows over reads (`readPayload`).
    private final class PayloadBuffer {
        var data = Data()
        init(capacity: Int) { data.reserveCapacity(capacity) }
    }

    /// On `queue`: the payload of a message from `client`, `length` bytes, in reads of at most
    /// `payloadPiece`, then `deliver`. Each read is a sign of life as a header is (`lastHeardAt`, `heard`):
    /// read whole, an image of 11 MB from a device on a slow uplink was one read of more than 8 s while
    /// its pings waited behind it, and the remote door dropped the device as silent in the middle of its
    /// Paste (#300's D3). The device reads the Mac's messages the same way (MessageReader). The end or an
    /// error in the middle of a payload closes the connection, as between messages.
    private func readPayload(_ client: Client, length: Int, into buffer: PayloadBuffer?, deliver: @escaping (Data) -> Void) {
        let c = client.connection
        let want = min(length - (buffer?.data.count ?? 0), Self.payloadPiece)
        client.receive(minimumIncompleteLength: want, maximumLength: want) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            guard let data, !data.isEmpty else {
                if isComplete || error != nil { c.cancel() }
                return
            }
            // The whole payload in one read (every message but an image): delivered as it came, no copy.
            if buffer == nil, data.count == length { deliver(data); return }
            client.lastHeardAt = Date().timeIntervalSince1970
            if self.clients[ObjectIdentifier(c)] === client { self.heard(ObjectIdentifier(c)) }
            let into = buffer ?? PayloadBuffer(capacity: length)
            into.data.append(data)
            if into.data.count >= length {
                let payload = into.data
                into.data = Data()
                deliver(payload)
            } else if isComplete || error != nil {
                c.cancel()
            } else {
                self.readPayload(client, length: length, into: into, deliver: deliver)
            }
        }
    }

    /// FileHub dealt with `size` bytes of `client`'s files: a loop waiting for it reads on once half the
    /// backlog is left. Any queue.
    private func fileHandled(_ client: Client, _ size: Int) {
        queue.async { [self] in
            client.filesQueued -= size
            guard client.readPaused, client.filesQueued <= Self.fileBacklog / 2 else { return }
            client.readPaused = false
            if clients[ObjectIdentifier(client.connection)] === client { receiveLoop(client) }
        }
    }

    /// On `queue`: the log's line as a device's round trips begin to jump, or end, with what the Mac's radio says then.
    private func say(_ event: RoundTripJumps.Event, of client: Client) {
        var radio = RadioState.now()
        radio.air = self.radio?.look()
        let c = client.connection
        let link: String
        switch client.link {
        case .wifi?: link = "Wi-Fi"
        case .direct?: link = "Direct Wireless"
        case .ethernet?: link = "Ethernet"
        case .wired?: link = "the USB cable"
        case nil: link = "not known"
        }
        print(RoundTripJumps.line(event, device: client.device ?? "\(c.endpoint)", link: link + (arrival(of: c).interface.map { " (\($0))" } ?? ""),
                                  direct: direct.word, radio: radio, then: client.jumpsBegan))
        if case .began = event { client.jumpsBegan = radio.packets }
    }

    /// On `queue`: with each report while a device is connected over this Mac's Wi-Fi, as one leaves, and as RadioWatch hears of a
    /// change. What is read of the radio goes into the second's line, and whether it costs a device something to Settings.
    private func lookAtRadio() {
        guard let radio else { return }
        let over = clients.values.filter { !$0.route.isRemote && $0.link == .wifi }
        guard !over.isEmpty || airSaid != nil else { return }
        let air = over.isEmpty ? nil : radio.look()
        if air != airSaid {
            airSaid = air
            Stats.shared.say(air?.counters ?? [:])
        }
        let leaves = over.contains { radioLeaves(for: $0, air) }
        guard leaves != radioLeaves else { return }
        radioLeaves = leaves
        onRadioLeaves?(leaves)
    }

    /// Whether `client`'s round trips jump now while this Mac's radio leaves the channel they come by. Not with Direct Wireless on:
    /// that is Sill's own, and has a sentence of its own (ConnectionTest.directWirelessCosts).
    private func radioLeaves(for client: Client, _ air: RadioAir?) -> Bool {
        air?.leaves == true && !direct.on && !client.route.isRemote && client.link == .wifi
            && client.jumps.goesOn(now: ProcessInfo.processInfo.systemUptime)
    }

    /// One number of a client stats line. A current client reports each second's median and max:
    /// "7/80 ms" is the last second's median over the worst since the previous line, "–" a second
    /// without a sample (no frame arrived, no pong came back), "–/80 ms" such a second after one
    /// that had samples. An older client sends one sample and no max (`worst` nil): "7 ms", as the
    /// line always read.
    private static func medianAndWorst(_ median: Int, worst: Int?) -> String {
        guard let worst else { return "\(median) ms" }
        if median < 0 { return worst < 0 ? "–" : "–/\(worst) ms" }
        return "\(median)/\(max(worst, median)) ms"
    }

    /// Thread-safe: hops onto the network queue. `picture`: what a frame or its parameter sets show
    /// (LockPolicy.Picture; nil counts as a window's), for the gate: from the moment the Mac reads locked
    /// nothing of it goes out but the placeholder (a frame withheld here is never counted against a link).
    /// `hdr`: a 10-bit picture in an HDR curve, which goes to no device that did not say it takes one: the coordinator
    /// starts the stream again in 8 bits for it (HDRPolicy), and it waits for that stream's first keyframe.
    ///
    /// `note`: a frame's own word for the devices that ask for fewer (DevicePace): one no later frame needs is left out for them as their rate says.
    /// It is kept, and goes to that device alone (`only`) when no newer one came in time: the last frame of a movement always arrives.
    func broadcast(_ message: StreamMessage, picture: LockPolicy.Picture? = nil, hdr: Bool = false, note: HEVCEncoder.Note? = nil) {
        let data = message.serialized()
        queue.async { self.pass(message, data, picture: picture, hdr: hdr, note: note, only: nil) }
    }

    /// Each device's own frame rate (`asks`), of a stream of `stream` a second (DevicePace). Thread-safe.
    func setPaces(_ asks: [ObjectIdentifier: Int], stream: Int) {
        queue.async { [self] in
            for (id, client) in clients {
                let pace = DevicePace(asks: asks[id] ?? stream, stream: stream)
                guard pace?.rate != client.pace?.rate || pace?.stream != client.pace?.stream else { continue }
                client.pace = pace
            }
        }
    }

    /// On `queue`: whether this frame is left out for `client`, which asks for fewer than there are; then it is kept for `DevicePace.wait`.
    private func leavesOut(_ client: Client, note: HEVCEncoder.Note, key: Bool, again: @escaping () -> Void) -> Bool {
        client.kept = nil
        guard client.pace?.came(note.pts, key: key, leavable: note.leavable) == false, let wait = client.pace?.wait else { return false }
        Stats.shared.bump("net.paced")
        client.kept = again
        client.leftOut += 1
        let n = client.leftOut
        queue.asyncAfter(deadline: .now() + wait) { [weak client] in
            guard let client, client.leftOut == n, let kept = client.kept else { return }
            client.kept = nil
            client.pace?.keptGoes()
            kept()
        }
        return true
    }

    /// On `queue`: `message` (`data`, on the wire) to every device it is for, or to `only`.
    private func pass(_ message: StreamMessage, _ data: Data, picture: LockPolicy.Picture?, hdr: Bool, note: HEVCEncoder.Note?, only: ObjectIdentifier?) {
        do {     // the body as it stood inside `broadcast`
            if lockGate.withholds(message.kind, picture: picture) { withheld(message.kind, for: nil); return }
            // An icon or a thumbnail: a device away gets it behind its picture (CatalogHold).
            let item = CatalogHold.item(message.kind, message.payload)
            if message.kind == .windowList { listed(message, to: clients.values.filter { !$0.catalog.isEmpty }) }
            if message.kind == .parameterSets { lastParameterSets = data }
            let now = Date().timeIntervalSince1970
            let uptime = ProcessInfo.processInfo.systemUptime
            // At home, as each frame comes: whether another home client is still taking a keyframe, and
            // how many keep up (HomePacing.calm), read before any of them is paced for this frame.
            var otherHomeInFlight = false
            var calmHome = 0
            if message.kind == .frame {
                for c in clients.values where !c.route.isRemote && c.connection.state == .ready && !c.evicted {
                    if c.homePacing.keyframesInFlight > 0 { otherHomeInFlight = true }
                    if c.homePacing.calm(now: uptime) { calmHome += 1 }
                }
                if message.isKeyframe {
                    lastKeyframeAt = now
                    homeKeyframeRequests.recordKeyframe(now: uptime)
                }
            }
            var homeAsked = false
            var wantKeyframe = false
            defer {
                if homeAsked {
                    homeKeyframeRequests.recordRequest(now: uptime)
                    wantKeyframe = true
                }
                if wantKeyframe { onKeyframeNeeded?() }
            }
            for (id, client) in clients where client.connection.state == .ready && !client.evicted && (only == nil || only == id) {
                if let item, holds(item, data, for: client) { continue }
                // Nobody sees its picture now (DeviceTakes): it comes back with a keyframe (`pictureTaken`).
                if message.kind == .frame || message.kind == .parameterSets, !client.takes.takesPicture {
                    if message.kind == .frame { Stats.shared.bump("net.rest") }
                    continue
                }
                if hdr, !client.takesHDR {
                    Stats.shared.bump("net.notHDR")
                    client.needsKeyframe = true
                    continue
                }
                if message.kind == .parameterSets, !client.route.isRemote {
                    // Every admitted home keyframe sends `lastParameterSets` right ahead of itself,
                    // so parameter sets never raise `inflight` before `decide` or go out alone.
                    continue
                }
                if message.kind == .frame, client.imageBusy {
                    // A clipboard image waits for this connection or crosses it: the picture waits for it, not
                    // counted against its link, and comes back through a keyframe (`imageCrossed`).
                    Stats.shared.bump("net.waitKey")
                    client.needsKeyframe = true
                    continue
                }
                if message.kind == .frame, client.testHolds {
                    // A Connection Test measures this connection's speed: the picture waits, not counted against its
                    // link, and comes back through a keyframe (`testReleases`).
                    Stats.shared.bump("net.waitKey")
                    client.needsKeyframe = true
                    continue
                }
                // It asks for fewer frames than there are, and no later one needs this one (DevicePace). Not counted against its link.
                if message.kind == .frame, only == nil, let note, !client.needsKeyframe || message.isKeyframe,
                   leavesOut(client, note: note, key: message.isKeyframe, again: { [weak self] in
                       self?.pass(message, data, picture: picture, hdr: hdr, note: note, only: id)
                   }) { continue }
                // Too far behind, or no longer reading: dropped once, before this frame is queued for it.
                if message.kind == .frame, evicts(client, now: now, uptime: uptime) { continue }
                if message.kind == .frame, client.route.isRemote {
                    if paceRemote(client, message: message, data: data) { wantKeyframe = true }
                    continue
                }
                if message.kind == .frame {
                    // A request on its behalf by its own terms: a one-off at once, else spaced, later
                    // beside another home client that keeps up (HomePacing.Requests.due).
                    let mayAsk = homeKeyframeRequests.due(
                        now: uptime, otherHomeKeyframeInFlight: otherHomeInFlight,
                        besideCalm: calmHome - (client.homePacing.calm(now: uptime) ? 1 : 0) > 0,
                        oneOff: client.homePacing.asksSoon)
                    switch client.homePacing.decide(
                        isKeyframe: message.isKeyframe,
                        hasParameterSets: lastParameterSets != nil,
                        needsKeyframe: &client.needsKeyframe,
                        awaitingFirstKeyframe: &client.awaitingFirstKeyframe,
                        inflight: client.inflight,
                        inflightFrames: client.inflightFrames,
                        pendingBytes: client.pendingBytes,
                        mayAskKeyframe: mayAsk,
                        now: uptime,
                        lateWait: client.frameTimes.lateWait(now: uptime)
                    ) {
                    case .waitKey(let countWithheld, let askKeyframe):
                        Stats.shared.bump("net.waitKey")
                        if countWithheld {
                            client.withheldThisSecond += 1
                            if client.pendingBytes > 0, client.oldestUnackedFrameAt == nil {
                                client.oldestUnackedFrameAt = now
                            }
                        }
                        if askKeyframe { homeAsked = true }
                    case .drop:
                        Stats.shared.bump("net.dropped")
                        client.withheldThisSecond += 1
                        if client.pendingBytes > 0, client.oldestUnackedFrameAt == nil {
                            client.oldestUnackedFrameAt = now
                        }
                    case .send(let sendParameterSets):
                        if sendParameterSets, let ps = lastParameterSets {
                            send(ps, to: client, now: now)
                        }
                        Stats.shared.bump("net.sent")
                        client.sentThisSecond += 1
                        send(data, to: client, isFrame: true, isKeyframe: message.isKeyframe, now: now)
                    }
                    continue
                }
                send(data, to: client, now: now)
            }
        }
    }

    // MARK: The clipboard's images (kind 32; HostClipboard, docs/clipboard-plan.md "Generation 2")
    //
    // An image copied on the Mac (or sent by another device) is one message of up to 11 MB of JSON, and
    // nothing else reaches the device while it crosses. Sent like any message it held every frame behind
    // it, and the device was dropped as not draining, at home within 4 s (#300's D4). So it goes on a path
    // of its own, as the sound's: never counted in `inflight`, `inflightFrames` or the drain eviction, its
    // bytes counted in `pendingBytes` and, once taken, `takenThisSecond`, so the link judge and remote
    // pacing see the link carry it. It waits for the connection to be idle
    // (ClipboardPolicy.hostMaySendImage); from the moment it waits until it has been taken, the device's
    // frames are withheld (not counted against its link: the picture waits for the image, as for a first
    // keyframe), and a keyframe brings the picture back after. Only the newest image waits: a newer copy
    // replaces one not yet started. Meanwhile the home drain eviction never meets a device that has gone,
    // so the sweep drops one of either door that has been silent (`dropsSilentWhileImage`).

    /// Whether `connection`'s clipboard subscription takes images while the Mac's Include images is on
    /// (HostClipboard): its kind 32 may then be up to 12 MiB. Thread-safe.
    func setClipboardImages(_ connection: NWConnection, _ on: Bool) {
        let id = ObjectIdentifier(connection)
        queue.async { [self] in clients[id]?.clipboardImages = on }
    }

    /// A clipboard image (a whole kind 32) to each of `connections`, on the path above: withheld from all
    /// while the Mac reads locked (LockPolicy), as `send(each:)` withholds a kind 32. Thread-safe.
    func sendClipboardImage(_ message: StreamMessage, to connections: [NWConnection]) {
        let data = message.serialized()
        let ids = connections.map(ObjectIdentifier.init)
        queue.async { [self] in
            for id in ids {
                guard let client = clients[id], client.connection.state == .ready else { continue }
                if lockGate.withholds(.clipboard) { withheld(.clipboard, for: id); continue }
                if !client.imageBusy { client.imageSince = Date().timeIntervalSince1970 }
                client.pendingImage = data
                client.needsKeyframe = true      // its frames wait from now on (`imageBusy`)
                pumpImage(client)
            }
        }
    }

    /// On `queue`: starts `client`'s waiting image once its connection is idle (ClipboardPolicy
    /// .hostMaySendImage) and none crosses; once that one is taken, the picture's keyframe is asked for
    /// (at once at home; away as remote pacing asks, `keyframeWanted`) and the next waiting image, if any,
    /// is looked at. Called when one is queued, after every message the connection takes, and by the sweep.
    private func pumpImage(_ client: Client) {
        guard client.imageBytesInFlight == 0, let data = client.pendingImage else { return }
        guard ClipboardPolicy.hostMaySendImage(pendingBytes: client.pendingBytes, keyframesInFlight: client.keyframesInFlight.count) else { return }
        client.pendingImage = nil
        let id = ObjectIdentifier(client.connection)
        // Locked since it was queued: dropped, as the gate drops every kind 32 then.
        if lockGate.withholds(.clipboard) {
            withheld(.clipboard, for: id)
            imageCrossed(client)
            return
        }
        client.imageBytesInFlight = data.count
        client.handed += Self.wireBytes(data.count)
        client.pendingBytes += data.count
        client.lastSentAt = Date().timeIntervalSince1970
        client.send(content: data, completion: .contentProcessed { [weak self, weak client] _ in
            guard let self, let client else { return }
            client.imageBytesInFlight = 0
            client.pendingBytes -= data.count
            client.takenThisSecond += data.count
            if !client.route.isRemote {
                client.homePacing.bytesTaken(pendingBytes: client.pendingBytes)
                if client.oldestUnackedFrameAt != nil {
                    client.oldestUnackedFrameAt = (client.inflightFrames <= 0 && client.pendingBytes <= 0)
                        ? nil : Date().timeIntervalSince1970
                }
            }
            self.imageCrossed(client)
        })
        Stats.shared.bump("clip.sent")
    }

    /// On `queue`: `client`'s image has crossed (or was dropped): the next one if one waits, else its picture
    /// back through a keyframe.
    private func imageCrossed(_ client: Client) {
        if client.pendingImage != nil {
            // Progress: the next one is timed from now, so images copied one after another never add up to a
            // stall (`imageStalls`).
            client.imageSince = Date().timeIntervalSince1970
            pumpImage(client)
            return
        }
        guard !client.imageBusy, clients[ObjectIdentifier(client.connection)] === client else { return }
        client.imageSince = nil
        client.needsKeyframe = true
        if client.route.isRemote {
            client.keyframeWanted = true     // asked for when its queue is idle and one is due (`paceRemote`, `sweep`)
        } else {
            onKeyframeNeeded?()
        }
    }

    // MARK: The Mac's sound (kind 43; docs/audio-plan.md §4.6)
    //
    // A send path of its own, as the tick and kind 26 have: never counted in `inflight`,
    // `inflightFrames` or the drain eviction, which stay the picture's, so a hundred small messages a
    // second never make the picture drop a frame at home. Its bytes count in `pendingBytes` and, once
    // taken, in `takenThisSecond`, as every message's do, because the link carries them: each
    // client's link judge sees them (what waits, what the link carried), and away from home the
    // budget, the slack, the hold behind a keyframe and the idle mark see them too. `paceRemote`
    // decides for frames only, so it drops frames and never the sound, and never touches
    // `keyframesInFlight` or `backlogFloor` for it (the floor follows `pendingBytes` down by itself).
    // Each message sets `lastSentAt`, so a TLS client (every remote one, and a TLS home one) skips its
    // tick while sound flows (the sound keeps the radio awake instead). Only a cap on what a device
    // has not taken (`audioCap`) skips a packet: a stalled link's safety valve, not pacing.

    /// Sound messages a device may leave untaken before a packet is skipped (`aud.drop`). At home a
    /// second: the picture never queues there (the delta-drop rule), so a longer queue of sound is a
    /// link that no longer carries it. Away as long as the drain backstop (`Backlog.remoteDeadAfter`, 15 s):
    /// remote pacing lets the picture's own queue hold a keyframe, the hold behind it and the budget,
    /// which on a link that cannot carry the stream is seconds of it (the harness: 2.8 s behind at 8
    /// Mbit/s and 5 s at 4 with 1.5 MB keyframes, where 3 s of sound skipped a fifth of its packets at
    /// 4), and the sound waits with the picture rather than be cut; past that the device is dropped
    /// anyway. 100 messages a second, about 190 bytes each.
    static let audioCapHome = 100
    static let audioCapRemote = 1500

    /// On `queue`: the count of devices that play the sound, and whether each of them takes a rest of it, reported when
    /// they changed.
    private func updateAudioListeners() {
        let listeners = clients.values.filter { $0.audioCodec == AudioCodec.aacELD }
        let hearing = listeners.filter(\.takes.takesSound)
        // While none hears it, as it would be for all of them.
        let quiet = !listeners.isEmpty && (hearing.isEmpty ? listeners : hearing).allSatisfy(\.soundRests)
        if quiet != audioQuiet { audioQuiet = quiet; onAudioQuietChanged?(quiet) }
        // The count first: when the last device leaves while muted there is nobody left to hear it, which `heard` calls heard,
        // and heard first the coordinator could start a capture for the device that has just gone.
        let n = listeners.count
        if n != audioListeners { audioListeners = n; onAudioListenersChanged?(n) }
        let heard = AudioIdle.heard(playing: listeners.count, hearing: hearing.count)
        if heard != audioHeard { audioHeard = heard; onAudioHeardChanged?(heard) }
    }

    /// The format message of a new epoch (a whole kind 43): kept, and sent to each device before its
    /// first packet of that epoch, never skipped. Thread-safe.
    func broadcastAudio(format: Data, epoch: Int) {
        queue.async { [self] in audioFormat = (epoch, format) }
    }

    /// One packets message (a whole kind 43) of `epoch`, to every ready device that plays the sound and takes it now:
    /// the epoch's format first to a device that has not had it, then the packet, unless the device
    /// has `audioCap` messages untaken. None while the Mac reads locked (LockPolicy). Thread-safe.
    func broadcastAudio(packets: Data, epoch: Int) {
        queue.async { [self] in
            if lockGate.withholds(.audio) { withheld(.audio, for: nil); return }
            for client in clients.values where client.audioCodec == AudioCodec.aacELD && client.takes.takesSound && client.connection.state == .ready {
                if client.audioEpochSent != epoch {
                    guard let format = audioFormat, format.epoch == epoch else { continue }
                    sendAudio(format.data, to: client)
                    client.audioEpochSent = epoch
                }
                if client.audioUnsent >= (client.route.isRemote ? Self.audioCapRemote : Self.audioCapHome) {
                    Stats.shared.bump("aud.drop")
                    continue
                }
                sendAudio(packets, to: client)
            }
        }
    }

    /// On `queue`: one sound message to one device, counted as the section above says; nothing to one
    /// that was dropped (`evicts`).
    private func sendAudio(_ data: Data, to client: Client) {
        guard !client.evicted else { return }
        let remote = client.route.isRemote
        client.audioUnsent += 1
        client.lastSentAt = Date().timeIntervalSince1970
        if client.pendingBytes == 0 { client.lastProgressAt = client.lastSentAt }
        client.handed += Self.wireBytes(data.count)
        client.pendingBytes += data.count
        client.send(content: data, completion: .contentProcessed { [weak self, weak client] error in
            guard let client else { return }
            client.audioUnsent -= 1
            if error == nil { client.lastProgressAt = Date().timeIntervalSince1970 } else { client.sendFailed = true }
            client.pendingBytes -= data.count
            client.takenThisSecond += data.count
            if client.pendingImage != nil { self?.pumpImage(client) }
            if client.fileSlot != nil { self?.pumpFileSlot(client) }
            if !remote {
                client.homePacing.bytesTaken(pendingBytes: client.pendingBytes)
                if client.oldestUnackedFrameAt != nil {
                    client.oldestUnackedFrameAt = (client.inflightFrames <= 0 && client.pendingBytes <= 0)
                        ? nil : Date().timeIntervalSince1970
                }
            }
        })
        Stats.shared.bump("aud.sent")
    }

    /// Remote clients' frames (home clients keep the rule above byte for byte). What is queued is
    /// counted in bytes the connection has not taken yet (`pendingBytes`), never in messages
    /// (docs/remote-bundle-plan.md §3):
    /// - Behind a keyframe the connection is still taking, frames go out up to `remoteHoldCap`:
    ///   every delta references that keyframe, so dropping them for its sake wasted it and looped
    ///   (drop, a keyframe 2 s later, the next delta dropped behind it: 2026-09-25, 0–3 fps and
    ///   rtt up to 12 s at 150 Mbps on a phone's hotspot). What counts against the cap is what
    ///   waits beyond every keyframe still being taken: a restarted stream's first keyframe goes
    ///   out at once, behind the old stream's if that one is still crossing, and its deltas
    ///   reference it alone.
    /// - Otherwise a frame is dropped only when the backlog exceeds both `remoteBacklogBudget` and
    ///   what the last keyframe left behind it (`backlogFloor`, following the backlog down) plus
    ///   `remoteBacklogSlack`: a backlog that shrinks is a link catching up, one that grows is a
    ///   stream the link cannot carry.
    /// - A client that lost a frame asks for a keyframe only once the connection has taken
    ///   everything but control messages (`remoteIdleBytes`), so the keyframe leads the queue
    ///   instead of queueing behind the backlog that caused the drop; at most every
    ///   `remoteKeyframeSpacing` for all remote clients together (later beside a home client:
    ///   `remoteKeyframeDue`). It asks when a later frame comes, or, once the window has gone
    ///   still and none does, at the sweep (`sweep`).
    /// - The keyframe it waits for goes out when the backlog fits the budget, or at once when it
    ///   has had none since it was admitted or the stream changed (the first keyframe).
    /// Returns whether to ask for one now. On `queue`. No new Stats key: skipped frames count as
    /// net.waitKey, dropped ones as net.dropped, sent ones as net.sent.
    private func paceRemote(_ client: Client, message: StreamMessage, data: Data) -> Bool {
        var ask = false
        client.backlogFloor = min(client.backlogFloor, client.pendingBytes)
        if client.needsKeyframe {
            guard message.isKeyframe else {
                Stats.shared.bump("net.waitKey")
                if !client.awaitingFirstKeyframe { client.withheldThisSecond += 1 }
                let now = Date().timeIntervalSince1970
                if client.keyframeWanted, client.pendingBytes <= Self.remoteIdleBytes, remoteKeyframeDue(now) {
                    lastRemoteKeyframeRequest = now
                    client.keyframeWanted = false
                    ask = true
                }
                return ask
            }
            guard client.awaitingFirstKeyframe || client.pendingBytes <= Self.remoteBacklogBudget, let ps = lastParameterSets else {
                // Its queue is still full: this keyframe is lost to it too. Ask again once it has
                // drained (within the spacing) rather than wait for the encoder's own periodic one.
                Stats.shared.bump("net.waitKey")
                client.withheldThisSecond += 1
                client.keyframeWanted = true
                return false
            }
            send(ps, to: client)
            client.needsKeyframe = false
            client.awaitingFirstKeyframe = false
        } else {
            let tooMuch: Bool
            if !client.keyframesInFlight.isEmpty {
                tooMuch = client.pendingBytes - client.keyframeBytesInFlight > Self.remoteHoldCap
            } else {
                tooMuch = client.pendingBytes > max(Self.remoteBacklogBudget, client.backlogFloor + Self.remoteBacklogSlack)
            }
            if tooMuch {
                Stats.shared.bump("net.dropped")
                client.withheldThisSecond += 1
                client.needsKeyframe = true
                client.keyframeWanted = true
                return false
            }
        }
        Stats.shared.bump("net.sent")
        client.sentThisSecond += 1
        send(data, to: client, isFrame: true, isKeyframe: message.isKeyframe)
        return false
    }

    /// A remote client's backlog that never drops a frame: about a quarter second at 8 Mbps, 30
    /// frames of the Low preset.
    static let remoteBacklogBudget = 256 * 1024
    /// Growth over what a keyframe left behind that still counts as noise (a thumbnail pass is 11
    /// small JPEGs).
    static let remoteBacklogSlack = 128 * 1024
    /// How much may queue behind a keyframe the connection is still taking: about a second of the
    /// Low preset's deltas (60 × ~8 KB), what piles up while a large keyframe is taken on a hotspot;
    /// past it the stream is more than the link carries.
    static let remoteHoldCap = 512 * 1024
    /// A queue this short holds nothing but control messages (pongs, a settings reply): a
    /// keyframe asked for now leads it.
    static let remoteIdleBytes = 16 * 1024

    /// Spacing across home clients for recovery keyframe requests (`HomePacing.Requests`).
    private var homeKeyframeRequests = HomePacing.Requests()
    /// When a keyframe was last asked for on behalf of a remote client.
    private var lastRemoteKeyframeRequest: TimeInterval = 0
    /// When the last keyframe went out, of any kind (the encoder's own, or one asked for).
    private var lastKeyframeAt: TimeInterval = 0
    static let remoteKeyframeSpacing: TimeInterval = 2
    /// The encoder's own keyframe interval: HEVCEncoder's `fps * 4` frames.
    static let remoteKeyframeSpacingBesideHome: TimeInterval = 4

    /// Whether a keyframe may be asked for on a remote client's behalf now: alone, 2 s after the
    /// last such request. It is encoded once and goes to every client, though, so while a home
    /// client is connected the request also waits until 4 s have passed since the last keyframe of
    /// any kind. The encoder's own is due by then, so a slow remote link gives a device on the LAN
    /// no more keyframes than the encoder's interval would, where each one showed as a 50–100 ms
    /// hitch (the trackpad stutter's cause 2); it only brings one forward when frames come slower
    /// than the stream's rate. The remote device waits longer after a drop in exchange. On `queue`.
    private func remoteKeyframeDue(_ now: TimeInterval) -> Bool {
        guard clients.values.contains(where: { !$0.route.isRemote }) else {
            return now - lastRemoteKeyframeRequest >= Self.remoteKeyframeSpacing
        }
        return now - lastRemoteKeyframeRequest >= Self.remoteKeyframeSpacingBesideHome
            && now - lastKeyframeAt >= Self.remoteKeyframeSpacingBesideHome
    }

    /// On `queue`: drops `client` when it is too far behind or no longer reading (Backlog.eviction: the
    /// ceiling, 64 MiB queued or its oldest frame waiting 10 s at home and 30 s away, and the drain
    /// backstop on the one drain clock, `oldestUnackedFrameAt`): once, with one line, its connection
    /// cancelled (its state handler then forgets it, "Client left", and the device reconnects as from
    /// any drop), and nothing more queued for it meanwhile (`evicted`). Looked at before every frame
    /// (`broadcast`) and at the sweep. Until 2026-11-29 only the drain backstop dropped a client, only
    /// as a frame was sent to it, and it printed its line and cancelled again at every frame and sweep
    /// until the cancel was through: 258 lines in 4 s for a reporter's five connections with 12 GB
    /// queued (issue #359). `now` by the date, `uptime` the frames' clock. True when it is dropped, now
    /// or before.
    private func evicts(_ client: Client, now: TimeInterval, uptime: TimeInterval) -> Bool {
        guard !client.evicted else { return true }
        guard let why = Backlog.eviction(away: client.route.isRemote, connectedFor: now - client.connectedAt,
                                         noFrameTakenFor: client.oldestUnackedFrameAt.map { now - $0 },
                                         bytes: client.pendingBytes,
                                         oldestFrameWait: client.frameTimes.oldestWait(now: uptime)) else { return false }
        client.evicted = true
        print(Backlog.line(why, endpoint: "\(client.connection.endpoint)"))
        client.endedByMac = .stalled   // the darkening's drop (run 9 of PR #400): the Mac ended it, its link stuck
        client.connection.cancel()   // its state handler removes it from `clients`
        return true
    }

    // MARK: Connection Test (kind 62, ConnectionTestWire.swift; docs/connection-test-plan.md)
    //
    // A device's steps, one test at a time (ConnectionTestTurn, which holds each to its order, its bytes and its seconds). The
    // speeds are measured here, on the stream's own connection: padding of 64 KB a piece for 2 s, no more of it waiting than 50 ms
    // of what goes through, each way; the device's frames wait meanwhile (`testHolds`). The rest is the coordinator's
    // (`onTestAsk`). Nothing of it runs without a device's `start`.

    /// The running test; on `queue`, its clock the system's uptime.
    private var test = ConnectionTestTurn<ObjectIdentifier>()
    /// A step for the coordinator: `start`, with why the speeds will not be done as far as the server knows, `picture`, `result`.
    /// Called on the network queue.
    var onTestAsk: ((NWConnection, ConnectionTestWire.Ask, ConnectionTest.Skip?) -> Void)?
    /// The test is over, whoever ended it: its picture stops. Called on the network queue.
    var onTestEnded: (() -> Void)?

    /// The Mac's padding on its way out.
    private final class TestBurst {
        let test: Int
        let piece = ConnectionTestWire.padding(now: Date().timeIntervalSince1970)
        let most: Int
        let began = ProcessInfo.processInfo.systemUptime
        let report: NWConnection.PendingDataTransferReport
        var handed = 0, waiting = 0, taken = 0
        var over = false
        init(test: Int, most: Int, report: NWConnection.PendingDataTransferReport) { self.test = test; self.most = most; self.report = report }
    }
    private var testBurst: TestBurst?

    /// On `queue`: kind 62 from a device that takes it.
    private func testMessage(_ payload: Data, from client: Client) {
        let id = ObjectIdentifier(client.connection), now = ProcessInfo.processInfo.systemUptime
        switch ConnectionTestWire.Message.parse(payload) {
        case .padding(let bytes)?:
            if !test.padding(bytes + StreamMessage.headerLength, from: id, now: now) { endTest(told: .other) }
        case .ask(let ask)?:
            guard let step = ask.step.flatMap(ConnectionTestWire.Step.init(rawValue:)), let n = ask.test else { return }
            let away = client.route.isRemote || ask.away == true
            if step == .start {
                let skip: ConnectionTest.Skip? = clients.count > 1 ? .streaming : nil
                if test.owner == id { endTest(told: nil) }
                guard test.start(id, test: n, away: away, speedSkip: skip, now: now) else {
                    var no = ConnectionTestWire.Answer(test: n, to: .start)
                    no.speedSkip = ConnectionTest.Skip.streaming.rawValue; no.pictureSkip = no.speedSkip
                    answer(no, client)
                    return
                }
                onTestAsk?(client.connection, ask, skip)
                return
            }
            guard test.takes(step, from: id, test: n, now: now) else {
                // A speed it will not do: said, so the device never waits for it.
                if step == .down || step == .up || step == .upEnd {
                    var no = ConnectionTestWire.Answer(test: n, to: step)
                    no.speedSkip = ConnectionTest.Skip.other.rawValue
                    answer(no, client)
                }
                return
            }
            switch step {
            case .down:
                client.testHolds = true
                let b = TestBurst(test: n, most: ConnectionTest.Limits.burstBytes(away: test.away, up: false),
                                  report: client.connection.startDataTransferReport())
                testBurst = b
                pumpTest(client, b)
            case .up:
                client.testHolds = true
                answer(ConnectionTestWire.Answer(test: n, to: .up), client)
            case .upEnd:
                var a = ConnectionTestWire.Answer(test: n, to: .upEnd)
                a.mbps = test.burst.mbps
                answer(a, client)
                testReleases(client)
            case .picture, .result:
                testReleases(client)
                onTestAsk?(client.connection, ask, nil)
            case .end: endTest(told: nil)
            case .start: break
            }
        case .answer?, nil: break
        }
    }

    private func answer(_ a: ConnectionTestWire.Answer, _ client: Client) {
        let payload = ConnectionTestWire.payload(a)
        guard payload.count <= ConnectionTestWire.maxJSON else { return }
        send(StreamMessage(kind: .connectionTest, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload).serialized(), to: client)
    }

    /// The coordinator's answer to the test's device; dropped once that test is over. `refuses`: why the speeds are not done
    /// after all. Thread-safe.
    func answerTest(_ a: ConnectionTestWire.Answer, to connection: NWConnection, refuses: ConnectionTest.Skip? = nil) {
        queue.async { [self] in
            guard test.owner == ObjectIdentifier(connection), a.test == test.test, let client = clients[ObjectIdentifier(connection)] else { return }
            if let refuses { test.refuseSpeeds(refuses) }
            test.works(now: ProcessInfo.processInfo.systemUptime)
            answer(a, client)
        }
    }

    /// The Mac's end of the test's connection: its interface, kind 58's word for it, its speed, whether the device is away, and
    /// whether this Mac's radio leaves it now (`radioLeaves`).
    func testLink(of connection: NWConnection) async -> (interface: String?, link: String?, speed: Int?, away: Bool, radioLeaves: Bool)? {
        await withCheckedContinuation { done in
            queue.async { [self] in
                guard let client = clients[ObjectIdentifier(connection)] else { done.resume(returning: nil); return }
                done.resume(returning: (arrival(of: connection).interface, linkWord(client), client.linkMbps, client.route.isRemote, radioLeaves(for: client, radio?.look())))
            }
        }
    }

    /// On `queue`: the next pieces, as long as little enough waits; at the burst's end what TCP had to send again, and the answer.
    /// Counted as a part of a file is (`pumpFileSlot`): the picture's own counts never see it.
    private func pumpTest(_ client: Client, _ b: TestBurst) {
        guard testBurst === b, !b.over, clients[ObjectIdentifier(client.connection)] === client, !client.evicted else { return }
        while true {
            let ran = ProcessInfo.processInfo.systemUptime - b.began
            guard ran < ConnectionTest.Limits.burst, b.handed + b.piece.count <= b.most else { finishTestBurst(client, b); return }
            guard b.waiting < ConnectionTest.Limits.waiting(bytesPerSecond: Double(b.taken) / max(ran, 0.05)) else { return }
            let count = b.piece.count
            b.handed += count; b.waiting += count
            client.handed += Self.wireBytes(count)
            client.pendingBytes += count
            client.lastSentAt = Date().timeIntervalSince1970
            client.send(content: b.piece, completion: .contentProcessed { [weak self, weak client] _ in
                guard let client else { return }
                b.waiting -= count; b.taken += count
                client.pendingBytes -= count
                client.takenThisSecond += count
                client.lastProgressAt = Date().timeIntervalSince1970
                if !client.route.isRemote { client.homePacing.bytesTaken(pendingBytes: client.pendingBytes) }
                if client.oldestUnackedFrameAt != nil {
                    client.oldestUnackedFrameAt = (client.inflightFrames <= 0 && client.pendingBytes <= 0) ? nil : Date().timeIntervalSince1970
                }
                self?.pumpTest(client, b)
            })
        }
    }

    private func finishTestBurst(_ client: Client, _ b: TestBurst) {
        b.over = true
        var said = false
        let say = { [weak self, weak client] (resent: Double?) in
            guard let self, let client, !said else { return }
            said = true
            guard self.testBurst === b, self.test.test == b.test, self.test.owner == ObjectIdentifier(client.connection) else { return }
            self.testBurst = nil
            var a = ConnectionTestWire.Answer(test: b.test, to: .down)
            a.resent = resent
            self.test.works(now: ProcessInfo.processInfo.systemUptime)
            self.answer(a, client)
        }
        b.report.collect(queue: queue) { r in
            let p = r.aggregatePathReport
            say(p.sentTransportByteCount > 0 ? (Double(p.retransmittedTransportByteCount) / Double(p.sentTransportByteCount) * 1000).rounded() / 10 : nil)
        }
        queue.asyncAfter(deadline: .now() + 1) { say(nil) }
    }

    /// On `queue`: the device's frames go again, from a keyframe.
    private func testReleases(_ client: Client) {
        guard client.testHolds else { return }
        client.testHolds = false
        client.needsKeyframe = true
        onKeyframeNeeded?()
    }

    /// On `queue`: the test is over; `told`: the Mac ended it, and why, for a device still there.
    private func endTest(told: ConnectionTest.Skip?) {
        guard let owner = test.owner else { return }
        let n = test.test
        test.end()
        testBurst = nil
        if let client = clients[owner] {
            testReleases(client)
            if let told {
                var a = ConnectionTestWire.Answer(test: n, to: .end)
                a.speedSkip = told.rawValue; a.pictureSkip = told.rawValue
                answer(a, client)
            }
        }
        onTestEnded?()
    }

    /// One message to one client, counted (`inflight`, `pendingBytes`, a frame's clocks; away, the
    /// keyframes it is taking); nothing to one that was dropped (`evicts`). Who is dropped is decided
    /// before a frame is paced (`broadcast`) and at the sweep, never here.
    private func send(_ data: Data, to client: Client, isFrame: Bool = false, isKeyframe: Bool = false,
                      now: TimeInterval = Date().timeIntervalSince1970) {
        guard !client.evicted else { return }
        let remote = client.route.isRemote
        client.inflight += 1
        client.lastSentAt = now
        if client.pendingBytes == 0 { client.lastProgressAt = now }
        client.handed += Self.wireBytes(data.count)
        client.pendingBytes += data.count
        var keyframeSeq: Int?
        if remote {
            if isKeyframe {
                client.keyframeSeq += 1
                keyframeSeq = client.keyframeSeq
                client.keyframesInFlight.append((client.keyframeSeq, data.count))
                client.keyframeBytesInFlight += data.count
            }
        } else if isKeyframe {
            client.homePacing.keyframeSent(bytes: data.count)
        }
        if isFrame {
            client.inflightFrames += 1
            if client.oldestUnackedFrameAt == nil { client.oldestUnackedFrameAt = now }
            lastFrameAt = ProcessInfo.processInfo.systemUptime
            client.frameTimes.handed(at: ProcessInfo.processInfo.systemUptime, keyframe: isKeyframe)
        }
        client.send(content: data, completion: .contentProcessed { [weak self, weak client] error in
            guard let client else { return }
            client.inflight -= 1
            if error == nil { client.lastProgressAt = Date().timeIntervalSince1970 } else { client.sendFailed = true }
            client.pendingBytes -= data.count
            client.takenThisSecond += data.count
            if client.fileSlot != nil { self?.pumpFileSlot(client) }
            if remote {
                if let seq = keyframeSeq, let i = client.keyframesInFlight.firstIndex(where: { $0.seq == seq }) {
                    client.keyframeBytesInFlight -= client.keyframesInFlight.remove(at: i).bytes
                    // The last of them taken: what they left behind them.
                    if client.keyframesInFlight.isEmpty { client.backlogFloor = client.pendingBytes }
                }
            } else {
                client.homePacing.bytesTaken(pendingBytes: client.pendingBytes)
                if isKeyframe {
                    client.homePacing.keyframeTaken(bytes: data.count, pendingBytes: client.pendingBytes)
                }
            }
            if isFrame {
                // In order: the frame taken is the oldest one it had (Backlog.FrameTimes).
                client.frameTimes.taken(at: ProcessInfo.processInfo.systemUptime)
                client.inflightFrames -= 1
                if client.inflightFrames <= 0 {
                    client.inflightFrames = 0
                    client.oldestUnackedFrameAt = (!remote && client.pendingBytes > 0 && client.needsKeyframe)
                        ? Date().timeIntervalSince1970 : nil
                } else {
                    // Progress: a slow but live peer on a saturated link never drains to zero.
                    client.oldestUnackedFrameAt = Date().timeIntervalSince1970
                }
            } else if !remote, client.oldestUnackedFrameAt != nil {
                client.oldestUnackedFrameAt = (client.inflightFrames <= 0 && client.pendingBytes <= 0)
                    ? nil : Date().timeIntervalSince1970
            }
            // A clipboard image waiting for the connection to be idle looks again (`pumpImage`), once this
            // message's bytes and keyframe are off the books.
            if client.pendingImage != nil { self?.pumpImage(client) }
        })
    }
}

/// Which door admitted a client and from where. The home door's origin is decided at `.ready`,
/// with the peer's key when the door speaks TLS; a remote session carries the paired device's
/// fingerprint and name and the route's label ("through Tailscale", "over the internet", "by
/// address").
enum ClientRoute: Equatable {
    /// A TLS home session's key: its fingerprint, its paired name (nil for an unpaired key while
    /// Require pairing is off), and the iPhone or iPad it runs over by the USB cable
    /// (CableLink.deviceID, never the serial; nil off the cable).
    struct Peer: Equatable {
        var fingerprint: Data
        var name: String?
        var cableDevice: String?
        /// The speed that cable runs at, in Mb/s; nil off the cable and when macOS says none.
        var cableMbps: Int?
    }
    /// `peer` nil: the plain door, which sees no key.
    case home(OriginPolicy.Origin, peer: Peer?)
    case remote(origin: OriginPolicy.Origin, label: String, fingerprint: Data, name: String)

    var isRemote: Bool { if case .remote = self { return true }; return false }
    var origin: OriginPolicy.Origin {
        switch self {
        case .home(let o, _): return o
        case .remote(let o, _, _, _): return o
        }
    }
    /// The label a remote route shows on the Mac's card; nil at home.
    var label: String? { if case .remote(_, let l, _, _) = self { return l }; return nil }
    /// The peer's key, at either door; nil on the plain home door.
    var fingerprint: Data? {
        switch self {
        case .home(_, let peer): return peer?.fingerprint
        case .remote(_, _, let f, _): return f
        }
    }
    /// The paired name, at either door; nil on the plain home door and for an unpaired key.
    var pairedName: String? {
        switch self {
        case .home(_, let peer): return peer?.name
        case .remote(_, _, _, let n): return n
        }
    }
    /// A home session over the USB cable: the device's CableLink.deviceID.
    var cableDevice: String? { if case .home(_, let peer) = self { return peer?.cableDevice }; return nil }
    /// The speed of the USB cable it runs over, in Mb/s.
    var cableMbps: Int? { if case .home(_, let peer) = self { return peer?.cableMbps }; return nil }
    /// The session is TLS: every remote one, and every home one with a peer.
    var encrypted: Bool {
        switch self {
        case .home(_, let peer): return peer != nil
        case .remote: return true
        }
    }
}
