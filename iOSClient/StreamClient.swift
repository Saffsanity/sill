import Combine
import Foundation
import Network
import QuartzCore
import UIKit
import StreamProtocol

/// A Mac on the connect screen: one the network browser lists, one seen only over peer-to-peer
/// Wi-Fi (Direct: its Direct Wireless Connection is on and no network is shared), or a saved Mac
/// that neither browser lists (Remote: dialed at its saved addresses through the remote door).
/// Constructible, unlike NWBrowser.Result, so the DEBUG harness can seed the list.
struct FoundMac: Identifiable, Hashable {
    enum Route: String, Hashable { case network, direct, remote }

    let name: String
    /// The browser's endpoint; nil for a Remote row.
    let endpoint: NWEndpoint?
    let route: Route
    /// The saved Mac this row is: a network or Direct row whose TXT tag this device resolved, or
    /// a Remote row. Nil for any other Mac.
    let macID: String?
    /// A network or Direct row whose tag names no saved Mac, under the Bonjour name a saved Mac was
    /// last reached by: that Mac, taken by name alone (DiscoveryPolicy.rowMac). A tap dials it
    /// pinned to that Mac's key, as the automatic reconnect does, and its word is that Mac's. Not
    /// a sighting of the saved Mac (its Remote row stays), and no context menu: it may be a
    /// stranger's until its key says otherwise.
    let savedByName: String?
    /// The row's TXT record carries a recognition tag (any, a saved Mac's or not). A row whose tag
    /// names no saved Mac is never one (DiscoveryPolicy.rowMac, `reconnectMatches`). The record is
    /// the result's own, else the last one that result carried while its browser listed it
    /// (DiscoveryPolicy.rowRecords; a browser made again starts afresh), and so is `door`'s.
    let carriesTag: Bool
    /// How the Mac is reachable, the word at the end of a network or Direct row ("Wired", "Wi-Fi",
    /// "Direct"), or nil when the interfaces it was seen on do not say (DiscoveryPolicy.method), and
    /// for a Remote row. Only shown: which route a tap takes is `route`'s and `wired`'s.
    let method: DiscoveryPolicy.Method?
    /// The wired Ethernet interface the network browser saw the Mac on, which a tap, an automatic
    /// reconnect and a move dial it on first (DiscoveryPolicy.dialInterface, `wiredDial`): set
    /// exactly when a network row says "Wired", nil for the rest, which are dialled as listed.
    let wired: NWInterface?
    /// The Wi-Fi interface the network browser saw the Mac on (DiscoveryPolicy.wifiInterface), which
    /// a session that lost the cable dials it on (`wifiDial`); nil for none, for a Direct row and for
    /// a Remote row.
    let wifi: NWInterface?
    /// Its wired interface is the USB cable, not an Ethernet adapter of this device's (DiscoveryPolicy.isUSB).
    let usb: Bool
    /// Where the Mac's own Ethernet is dialled (DiscoveryPolicy.ethernetDial), with this device's interface to it: a paired
    /// Mac on Ethernet and Wi-Fi at once says so in its record. Nil for every other row, dialled as before.
    let ethernet: DiscoveryPolicy.EthernetDial?
    let ethernetInterface: NWInterface?
    /// How the Mac's home door speaks, from its TXT record's `p` (HomeDoorTXT, docs/home-pairing-plan.md
    /// §7.3): plain, TLS for paired devices only, or TLS for any device. What a tap on the row and
    /// the automatic reconnect do follows from it (DiscoveryPolicy.homeDial). `.plain` for a Remote row.
    let door: DiscoveryPolicy.HomeDoor
    /// The row's word, and VoiceOver's label and hint for it (DiscoveryPolicy.rowWord): how the Mac is
    /// reachable, as before, or "Not paired", "Wired" for an unpaired Mac over the cable, "Update Sill".
    let homeWord: DiscoveryPolicy.RowWord
    /// The Mac's version of Sill from its TXT record (`v`, #496), shown beside how it is reached: "Wi‑Fi · 0.7.1". Nil
    /// for a Mac before 0.7.1, a Remote row (no Bonjour record) and a value not in VersionTXT's form.
    let version: String?
    /// It is at the other end of a USB cable: a Wired row whose interface carries only link-local addresses.
    let onCable: Bool
    /// The Mac asks its person before it pairs over that cable (`c`, CableAskPolicy).
    let cableAsks: Bool

    init(name: String, endpoint: NWEndpoint?, route: Route, macID: String? = nil, savedByName: String? = nil,
         carriesTag: Bool = false, method: DiscoveryPolicy.Method? = nil, wired: NWInterface? = nil, wifi: NWInterface? = nil,
         usb: Bool = true, ethernet: DiscoveryPolicy.EthernetDial? = nil, ethernetInterface: NWInterface? = nil,
         door: DiscoveryPolicy.HomeDoor = .plain, homeWord: DiscoveryPolicy.RowWord? = nil, version: String? = nil,
         onCable: Bool = false, cableAsks: Bool = false) {
        self.version = version
        self.onCable = onCable; self.cableAsks = cableAsks
        self.usb = usb; self.ethernet = ethernet; self.ethernetInterface = ethernetInterface
        self.name = name; self.endpoint = endpoint; self.route = route; self.macID = macID; self.savedByName = savedByName
        self.carriesTag = carriesTag
        self.method = method; self.wired = wired; self.wifi = wifi
        self.door = door; self.homeWord = homeWord ?? .method(method)
    }

    /// Reached over peer-to-peer Wi-Fi alone: the one kind of row connected with includePeerToPeer.
    var direct: Bool { route == .direct }
    /// The saved Mac a tap dials this row as: its tag's, else its Bonjour name's (`savedByName`).
    var savedID: String? { macID ?? savedByName }
    /// A network "Mac mini" and a Remote "Mac mini" are two rows. Names are unique per route
    /// (DiscoveryPolicy.rows lists a name once), Mac IDs among Remote rows.
    var id: String { route == .remote ? "remote:\(macID ?? name)" : "\(route.rawValue):\(name)" }
    /// The word at the end of its row: "Remote" for a saved Mac dialed away from home, else its home
    /// word (`homeWord`): how its Mac is reachable (`method`), "Not paired" or "Update Sill", or nil.
    /// With the Mac's version beside a word that says how it is reached (#496): "Wi‑Fi · 0.7.1".
    var word: String? {
        route == .remote ? String(localized: "Remote", comment: "How a device reaches the Mac: a remote connection") : homeWord.word.map { VersionTXT.beside($0, version: version, saysRoute: homeWord.saysRoute) }
    }
}

/// How the current connection runs (`Session.route`): set when it starts, again at `.ready` and by
/// a move to the network. A remote one's way in becomes `remoteRoute` (the Settings panel's route
/// line) and the saved Mac's `lastRoute` at its first window list; the rest reads `isRemote`.
enum SessionRoute: Equatable {
    case network
    /// Over peer-to-peer Wi-Fi (Direct Wireless).
    case direct
    /// Through the remote door.
    case remote(RemoteRoute)

    var isRemote: Bool { if case .remote = self { return true }; return false }
}

/// Finds Macs over Bonjour, connects, and splits the byte stream into messages.
/// Frame callbacks fire on the network queue; published state hops to main.
final class StreamClient: ObservableObject {
    // Connection. The setters of what the connect screen shows are internal: the DEBUG harness
    // seeds them.
    enum StatusKind {
        case searchingNetwork, searchingNearby, localNetworkPermission, homeAsk, message

        var followsDiscovery: Bool {
            self == .searchingNetwork || self == .searchingNearby || self == .localNetworkPermission
        }
        var isQuietSearch: Bool { self == .searchingNetwork || self == .searchingNearby }
    }
    // Discovery and pairing own their status lines by kind, independently of the displayed words.
    private(set) var statusKind: StatusKind = .searchingNetwork
    @Published var status = StreamClient.lookingOnNetwork {
        didSet {
            statusKind = .message
            if notice != nil { notice = nil }
            #if DEBUG
            if status != oldValue { print("status: \(status)") }    // the simulator tests read the status line here
            #endif
        }
    }

    func setStatus(_ text: String, kind: StatusKind) {
        status = text
        statusKind = kind
    }

    /// The connect screen's rows (DiscoveryPolicy.rows): every Mac the network browser lists, then
    /// those seen only over peer-to-peer Wi-Fi.
    @Published var macs: [FoundMac] = []
    @Published var connected = false {
        didSet {
            guard connected != oldValue else { return }
            DeviceIdleTimer.shared.update()          // auto-lock (PR #230)
            PictureInPictureHub.shared.update()      // Picture in Picture's offer (#291)
            gamepads.connectionChanged()             // game controllers: nothing in flight on a new session
            gamepadsChanged()
            nativeTouchAsked = false
            nativeTouchChanged()
            MicrophoneHub.shared.update()            // the window the microphone goes from
            LiveActivityKeeper.shared.look()         // the way back, and the microphone's card
        }
    }
    /// The nearby (peer-to-peer) browser runs: the status line says so, or under the hint the line
    /// in Search Nearby's place.
    @Published var searchingNearby = false
    /// No Mac listed after the network's first seconds: the connect screen says why, and offers
    /// Search Nearby while the nearby browser is not running.
    @Published var showsNearbyHint = false
    /// This connection runs over peer-to-peer Wi-Fi: the Settings panel warns that turning Direct
    /// Wireless off disconnects this device. It lasts only while the network does not list the
    /// Mac: once it has for 2 s the session moves there (`moveToNetworkIfListed`).
    @Published var connectedDirectly = false
    /// How the session's connection reaches the Mac, the word the Settings panel's readout ends in
    /// (DiscoveryPolicy.route): "Wired", "Wi-Fi" or "Direct", nil when its path does not say and
    /// while disconnected. It follows the connection that carries the session: read when it is
    /// ready, again when a move hands the session over, and on each path update of that
    /// connection that describes it (`followRoute`; the others keep the word). Shown, and read by
    /// `followBestPath` for the path the session runs on (the cable or Wi-Fi); the move from AWDL
    /// reads `connectedDirectly`. Never set on a remote session: its route line says how instead
    /// (`remoteRoute`), and such a session never follows a path here (DiscoveryPolicy.pathPlan).
    @Published var route: DiscoveryPolicy.Method?
    /// A remote session's way in (the panel's route line, "Connected through Tailscale · 48 ms",
    /// the frame rate request and the slow-link callout); nil at home and while disconnected. Set at
    /// its first window list, with `connected`.
    @Published var remoteRoute: RemoteRoute?
    /// Whether the session's connection is quantum-safe, as this device's own observer read its two hellos (KeyExchange;
    /// docs/post-quantum-plan.md, step 2): the panel's header and Stats for Nerds say it. Read as the connection becomes the
    /// session's (`macTrustChanged`); nil between sessions, on a plain connection and where the hellos were not read. Never
    /// acted on.
    @Published var keyExchange: KeyExchange?
    /// Whether the session's Mac proved its post-quantum identity on this connection (StreamClient+QuantumIdentity; step 3).
    @Published var quantumStanding = QuantumIdentity.Standing.none
    /// The connection this device's own proof and wait are for, and the one whose Mac's proof was judged (main thread); the one
    /// whose Mac's proof came (the network queue).
    weak var quantumAsked: NWConnection?
    /// Whether that connection's Mac says it proves an identity.
    var quantumTakes = false
    weak var quantumJudged: NWConnection?
    weak var quantumHeard: NWConnection?

    // Remote access (StreamClient+Remote.swift). Published on main; the DEBUG harness seeds them.
    /// The Macs this device paired with (SavedMacs), persisted in `SavedMacs.defaultsKey`.
    @Published var savedMacs: [SavedMac] = [] {
        didSet { macTrustChanged() }      // paired with, or forgotten, while its session runs (StreamClient+Trust)
    }
    /// Custom group names assigned to saved Macs (ConnectionList), persisted in `ConnectionList.groupsKey`.
    @Published var macGroups: [String: String] = [:]
    /// This device's favorite apps on each Mac (FavoriteApps), persisted in `FavoriteApps.key`; the connected Mac's: `favorites`.
    @Published var favoriteApps: [String: [String]] = [:]
    /// Last-stream preview pictures for saved Macs (ConnectionList), stored in Caches/SillPreviews: those
    /// shown, which is none while the list shows (the files stay: `syncPreviews`).
    @Published var macPreviews: [String: UIImage] = [:]
    /// The style the shown pictures follow (`syncPreviews`); nil before the first look at launch.
    var previewStyle: ConnectionList.Style?
    /// This connection's latest kind 18: who the Mac is and how to reach it from afar. Verified
    /// against the pin when the Mac is a saved one; otherwise decoded unverified, shown in the
    /// panel's Away from home group and never saved.
    @Published var macInfo: MacInfo?
    /// This connection's Mac is a saved one: its kind 18 verified against the saved pin.
    @Published var macInfoSaved = false
    /// This connection's latest kind 18 when its signature checked, with the key that signed it:
    /// what tells a pairing made over this session (the overlay) whether it paired this very Mac.
    var macInfoVerified: (info: MacInfo, fingerprint: Data)?
    /// The key the session's connection showed in its handshake, and what follows from it (StreamClient+Trust, MacTrust):
    /// nil before it is ready, on a plain connection and between sessions.
    var sessionKey: Data?
    /// The saved Mac last said to be this session's (`macTrustChanged`), and the Mac's last kind 16 as it came, read
    /// through MacTrust.heard each time the first changes.
    var macTrustSaid: String?
    var settingsAsSent: HostSettingsState?
    /// When this connection's first kind 18 arrived (the panel hides Away from home without one).
    @Published var macInfoAt: Date?
    /// Pairing, as the Add a Mac card, the home card and the overlay show it.
    @Published var pairing = PairingPhase.idle {
        didSet {
            #if DEBUG
            // The simulator gates read what the card or the overlay says here.
            if pairing != oldValue, case .failed(let p) = pairing { print("pairing: \(p.text)") }
            #endif
        }
    }
    /// A sill://pair link from outside the app (Camera, Messages, simctl openurl): never acted on
    /// until the person confirms it.
    @Published var pendingLink: PairLink?

    // Pairing at home (StreamClient+Home.swift). Published on main.
    /// The ask a tap on a row that pairs first made, and what the Mac answered; the home card
    /// follows it.
    @Published var homeAsk: HomeAsk?

    /// A quick launch under way, and whether it is what taps now (StreamClient+QuickOpen).
    var quickOpening: QuickOpenPolicy.Pending?
    var quickOpenActs = false
    /// Counts the quick launches to the Mac this session is with already: the stream screen shows itself (`quickOpenShown`).
    @Published var quickOpenTaps = 0
    /// The connected Mac's icons already beside the widgets' shelf, by app.
    var quickIcons: [String: (image: UIImage, name: String)] = [:]
    var sharpAsks = SharpIcons.Asks()
    /// The home door's pairing dial in flight (an ask, or a proof): one at a time.
    var homeDialer: HomeDialer?
    /// The Cancel of an ask the Mac answered "shown", on its way to the Mac (`withdrawAsk`): kept
    /// here until it is done, beside whatever the next tap dials.
    var homeWithdrawal: HomeDialer?
    /// The ask's connection while the Mac asks its person (`HomeAsk.Phase.waiting`), and which cables have had this device's
    /// own ask (CableAskPolicy).
    var cableWait: NWConnection?
    var cablePlugIn = CableAskPolicy.PlugIn()
    /// Pair This iPad…'s ask over a session at home that speaks TLS (`askOverStream`): the line the
    /// overlay shows under its title, from what the Mac answered; nil over any other session, where
    /// kind 21 asks as before (a plain door always opens a window for it).
    @Published var overlayAskLine: String? {
        didSet { overlayAskIsPending = false }
    }
    // The initial request stays silent; an answer's words do not decide whether it is pending.
    var overlayAskIsPending = false
    /// That ask's dial while it runs, and, once the Mac showed a code for it, where the overlay's
    /// Cancel withdraws it (`endOverlayAsk`).
    var overlayAskDialer: HomeDialer?
    var overlayAskShown: (target: HomeDialer.Target, key: Data)?
    /// Rows taken by their Bonjour name alone (a tap's or the automatic reconnect's) whose key was
    /// another's (-9808): the reconnect skips them until a session connects (docs/home-pairing-plan.md §7.3).
    var pinRefusedRows = Set<String>()
    /// The connection that says nothing and asks why a saved Mac's reset one (StreamClient+Home, `askWhyReset`), and when the
    /// last was made (systemUptime). Main thread.
    var refusalAsk: NWConnection?
    var refusalAskedAt: TimeInterval?
    #if DEBUG
    /// `-SillTapRow <prefix>`: the first network or Direct row whose name starts so is tapped once,
    /// as soon as it is listed (the gates drive no UI).
    var pendingTapRow = UserDefaults.standard.string(forKey: "SillTapRow")
    /// `-SillOverlayCode` was typed (once per launch).
    var overlayCodeTyped = false
    #endif

    /// The connect screen's idle status lines: only these follow the nearby search and Local Network
    /// access (updateDiscovery); any other status (a disconnect, a failure) stays as it was set.
    static var lookingOnNetwork: String { String(localized: "Looking for Macs on this network") }
    static var lookingNearby: String { String(localized: "Looking for Macs on this network and nearby") }
    static var allowLocalNetwork: String { String(localized: "To find your Mac, allow Local Network for Sill in Settings.") }

    // Switcher catalog, as the host sends it. Published on main.
    /// The session's title for the Mac (MacTitles.session): this device's own name for it (Rename…) while the
    /// session is pinned to that saved Mac's key, else the Mac's own name from its window list, cleaned.
    @Published var macName = ""
    /// The Mac's own name as its window list (kind 2) gives it: what the window order is kept by.
    private(set) var listedMacName = ""
    /// This device's names for its saved Macs (`Sill.macNicknames`, Mac ID to name; MacTitles): Rename… in a
    /// saved Mac's menu. Never sent.
    @Published var macNicknames: [String: String] = [:]
    @Published var windows: [WindowInfo] = []          // front to back, in the host's order
    /// The device's own arrangement of the bar (press, hold and drag), persisted per Mac. Windows
    /// the user has not arranged follow in the host's order.
    @Published private(set) var windowOrder: [UInt32] = []
    /// When the Desktop was last picked on the device's own initiative (see the window list).
    private var lastAutoDesktop: Date = .distantPast
    /// `choicesSent` right after that request: a pick, a launch or a pick made again after a move moves
    /// it on, and then the re-check stands down (DiscoveryPolicy.autoDesktop's `choseSinceLastAuto`).
    private var choicesAtLastAuto = 0
    /// The one re-check of the Desktop (DiscoveryPolicy's `askIn`) waiting for the spacing to end, set
    /// when a list within the spacing still says nothing streams after this device's own request.
    /// Cancelled by the next automatic request (its spacing is over) and at a session's end or move.
    private var desktopRecheck: DispatchWorkItem?
    /// What the first-time setup picked for this Mac (StreamClient+Setup): sent on this connection; the Desktop's first ask held for
    /// it, and its release; and the notice that this Mac kept a choice of its own. Main thread.
    var setupSent = false
    var setupHoldsDesktop = false
    var setupRelease: DispatchWorkItem?
    @Published var setupKept = false
    /// DEBUG `-SillNoAutoDesktop 1`: the device never picks the Desktop by itself, so a live gate's
    /// session streams nothing and no host encodes (a test host's software encoder included) while
    /// it runs. Always false in a Release build.
    #if DEBUG
    private static let noAutoDesktop = UserDefaults.standard.bool(forKey: "SillNoAutoDesktop")
    #else
    private static let noAutoDesktop = false
    #endif
    /// Picks and launches sent from this device (main thread). The automatic Desktop request that
    /// waits out a closed window stands down if this moved meanwhile: the user chose something,
    /// and the host cannot tell that request from a Desktop tap, so it could replace the choice.
    private var choicesSent = 0
    @Published var active: StreamSource = .none {
        didSet {
            // The pointer sprite shows nothing while nothing streams.
            let streaming = active != .none
            if presence.streaming != streaming {
                presence.streaming = streaming
                renderPointer()
            }
            if active != oldValue {
                currentStreamZoom = StreamZoom()
                pictureInPicture.activeSourceChanged()
                DeviceIdleTimer.shared.update()          // auto-lock (PR #230)
                PictureInPictureHub.shared.update()      // Picture in Picture's offer (#291)
            }
        }
    }
    @Published var thumbnails: [UInt32: UIImage] = [:] // by window ID
    /// What each was made from, as it came, to know the same one again. Main thread.
    private var thumbnailData: [UInt32: Data] = [:]
    @Published var icons: [String: UIImage] = [:]      // by bundle ID
    @Published var apps: [AppInfo] = []                // installed apps, for "All apps"

    // The Mac's streaming settings (kinds 16 and 17; see the Host settings section below and
    // HostSettingsLedger.swift). Published on main.
    /// What the Settings panel shows: the Mac's last state on this connection with this device's
    /// unanswered picks laid over it. Internal setter: the DEBUG harness seeds it.
    @Published var settings = SettingsLedger()
    /// "Mac mini didn't answer. Try again.", shown inline in the panel; the next pick or answer clears it.
    @Published var settingsProblem: String?
    /// Bumped once per answer that refused something: the panel plays the warning haptic and
    /// announces it.
    @Published var settingsRefusals = 0
    /// When this session's connection became ready (a remote one: its first window list, since with TLS 1.3
    /// the device is ready before the Mac has judged its certificate), and when the session did, which a move to
    /// another connection keeps (SessionClock); nil while disconnected.
    @Published var sessionClock = SessionClock()
    /// The connection's: the panel gives its first state two seconds before it calls the Mac an older one.
    var connectedAt: Date? { sessionClock.connectedAt }
    /// The session's: what it does once is marked by it (StreamScreen).
    var sessionBeganAt: Date? { sessionClock.beganAt }
    /// The next pick's token: strictly increasing for the life of the process, never reset, so an
    /// answer can never be taken for one to an earlier connection's pick.
    private var settingsToken = 1
    /// The pending picks' timeout check (one at a time, for the oldest).
    private var settingsExpiry: DispatchWorkItem?
    /// The worst round trip of the last second that had a pong (`linkStats.rtt.max`), for the pick
    /// timeout. Kept across seconds without one: a stalled slow link reports no rtt at all, and
    /// that must not shrink the timeout back to 4 s. Nil until measured; cleared on tear-down. Read by
    /// the clipboard's Paste too (ClipboardPolicy.receiptWait).
    private(set) var lastRttMaxMs: Int?
    #if DEBUG
    /// Harness `pending` case: the mock never answers and never times out.
    var mockFrozen = false
    /// The harness's settings cases at home over TLS (`paired`, `pairedoff`, `openpair`): the
    /// mock's session counts as one (`sessionAtHomeOverTLS`), having none of its own.
    var mockHomeTLS: Bool?
    /// The harness's remote cases: one second's numbers, as the network queue would publish them,
    /// and whether five of them made a slow link.
    func showMockLinkStats(_ stats: LinkStats, slow: Bool = false) { linkStats = stats; slowLink = slow }
    #endif

    // The Mac's menus (kinds 24, 25 and 27; see the Mac's menus section below, MacMenuState.swift
    // and MacMenuElements.swift). Main thread.
    /// This connection's menus: the Mac's top level (the streamed app's menu bar), the menus this
    /// device asked for and waits on, and the choices it sent. Reset on every tear-down.
    @Published private(set) var menus = MacMenuState()
    /// Each opened menu's completion, by its key, until `menus` settles it: exactly once.
    private var menuCompletions: [Int: (MacMenuState.Content) -> Void] = [:]
    private var menuKey = 0
    /// The next kind 25 or 27's token: strictly increasing for the life of the process, never reset,
    /// as the settings' are, so an answer can never be taken for one to an earlier connection's.
    private var menuToken = 1
    /// The waiting fetches' timeout check (one at a time, for the oldest).
    private var menusExpiry: DispatchWorkItem?
    #if DEBUG
    /// What each waiting completion opened, for the console ("menus: File (2) in 41 ms, 24 items").
    private var menuAsked: [Int: (title: String, id: String, at: Double)] = [:]
    /// The harness's Mac menus (`-SillMacMenu`): what the mock Mac answers its fetches and choices with.
    var mockMenus: MockCatalog.MacMenus?
    /// `-SillMenuPress` has run on this client.
    private var menuPressArgumentDone = false
    #endif

    /// Pixel size of the frames the host is sending, from the HEVC parameter sets. Input positions
    /// are fractions of this, so the overlay needs it to letterbox touches the way the layer does.
    /// Known: the picture has come, for Picture in Picture's offer (#291).
    @Published var videoSize: CGSize = .zero {
        didSet {
            if (videoSize == .zero) != (oldValue == .zero) { PictureInPictureHub.shared.update() }
            if videoSize != oldValue { pictureInPicture.syncPresentation() }
        }
    }
    // The pointer sprite (docs/pointer-visibility-plan.md §7.3; the rules are PointerPresence.swift's).
    // One sprite in the display view shows the Mac's pointer while the Mac, or another device, moved it
    // last (kind 26 says where), and this device's own only for the portrait trackpad (and the Pencil,
    // with Q2's flip). None of it is @Published: a SwiftUI re-render per move is the lag the sprite
    // exists to avoid, so `renderPointer` hands it straight to the view. Main thread, but the feed.
    /// What the sprite shows: the feed as main last read it, this device's own pointer (`presence.own`,
    /// written only by `setOwnPointer`: the trackpad's cursor or the Pencil's position, nil after a
    /// finger on the stream, typing, a key or the iPad's own pointer), the layout and whether anything
    /// streams (`active`).
    private(set) var presence = PointerPresence()
    /// The network queue's half: who moved the pointer last as this device knows it (its own input,
    /// the Mac's fresh reports), where the Mac's pointer is, the anchor and the pad's re-seeds.
    /// Written on `queue` (and reset on main), read on main; lock-protected.
    private let pointerFeed = PointerFeed()
    /// Where the sprite's tip goes, a fraction of the video frame, or nil to hide it: the display
    /// view's `setPointer`, set by `StreamView.wirePointer`. Up to 120 times a second. Main thread.
    var onPointerChange: ((CGPoint?) -> Void)?
    /// Keyboard for Text Fields: what the session says of the Mac's text fields and of the person's clicks, for the stream
    /// screen's keyboard (TextFieldKeyboardLink). Set by StreamScreen. Main thread.
    var onTextField: ((TextFieldEvent) -> Void)?
    /// Something that may move the Mac's caret is about to go to the Mac: a click or a key going down
    /// (TextInputRules.movesCaret), whichever view sent it, a pick, a launch, a window's button, a menu
    /// item or a gesture. Called before it is queued, so what the stream screen's input view sends of a
    /// composition still in progress goes out first, where the caret still is; the view then forgets what
    /// it remembers of what was typed (InputOverlayProxy.caretMayHaveMoved, #138). Typed text never calls
    /// it, a Return or a Tab among it neither: the input view keeps what was typed, and what came before
    /// the Return final (TextComposition.fence). Set by StreamScreen. Main thread.
    var onCaretMayMove: (() -> Void)?
    /// Q1's flip only (`PointerPresence.trackpadLinger`): the one timer that re-renders when the
    /// trackpad's pointer is due to go. Idle while the linger is nil, as it is by default.
    private var lingerRender: DispatchWorkItem?
    #if DEBUG
    /// The DEBUG console's pointer lines (§7.8), on `queue`: when each "ignored" line last printed
    /// (at most once a second each), and whether this session has heard the Mac yet.
    private var pointerStaleLoggedAt = -Double.infinity
    private var pointerRestatementLoggedAt = -Double.infinity
    private var pointerHeard = false
    #endif
    /// When this device last sent the Mac input (`sendInput`; systemUptime). Not @Published: the
    /// tour's rule reads it when it decides. Main thread.
    var lastInputAt: Double?
    /// When the person last sent the Mac input: every input `lastInputAt` counts but the device's own
    /// move of its pointer to a new frame's middle (`pointerFrameChanged`), which nobody at the device
    /// made. The device's auto-lock hold reads it (DeviceIdleTimer; DeviceIdlePolicy.Uses.input).
    /// Main thread.
    private(set) var lastPersonInputAt: Double?
    /// The start of this session as the person started it, carried across the automatic reconnect's
    /// (DeviceIdlePolicy.sessionStart; systemUptime), for the device's auto-lock hold. Main thread.
    private(set) var personSessionAt: Double?
    /// When the person last used one of the stream screen's controls, by whatever means: a tap, or
    /// VoiceOver's double tap, Switch Control, Voice Control or Full Keyboard Access, none of which
    /// makes a touch (a pick, a launch, a window's command or place in the bar, a settings change;
    /// StreamScreen stamps its own buttons with `noteAction`). systemUptime, not @Published: the
    /// tour's rule reads it when it decides. The device's own requests (the Desktop at a
    /// connection's start) are not the person's and leave it alone. Main thread.
    private(set) var lastActionAt: Double?
    func noteAction() {
        lastActionAt = ProcessInfo.processInfo.systemUptime
        DeviceIdleTimer.shared.used()
        PictureInPictureHub.shared.used(self)     // with several windows, the one used last offers it (#291)
        MicrophoneHub.shared.used(self)           // …and sends the microphone
    }
    /// This device's lines waiting for the Mac's log, the newest few, each in one report (ClientStats.note).
    private var notesForMac: [String] = []
    func noteForMac(_ text: String) { notesForMac = Array((notesForMac + [text]).suffix(5)) }
    /// The next one to send; none to a Mac this device is not paired with.
    func takeNoteForMac() -> String? {
        guard sessionPinnedMacID != nil, !notesForMac.isEmpty else { return nil }
        return notesForMac.removeFirst()
    }
    /// The tour is on screen (StreamScreen): nothing this device does reaches the Mac as input
    /// meanwhile. The one input it makes on its own, the pointer's move to the middle of a new frame
    /// size (`pointerFrameChanged`), waits for the pause to end, and goes then only if this device
    /// still has the pointer and its own still shows (the Mac, or another device, may have taken it
    /// since); the DEBUG tripwire in `sendInput` names anything else. Cleared with the session.
    /// Main thread.
    var inputPaused = false {
        didSet { if oldValue, !inputPaused { releaseOwedPointerMove() } }
    }
    /// A pointer move `pointerFrameChanged` held back while input was paused, or while Picture in Picture
    /// showed the picture outside Sill's window (`deviceInputHeld`).
    private var pointerMoveOwed = false

    /// The pointer move `pointerFrameChanged` held back, once nothing holds the device's own input any more
    /// (the tour gone, Sill's window in front again): only if this device still has the pointer and its own
    /// still shows (the Mac, or another device, may have taken it since), and only with its window in front,
    /// never as Picture in Picture stops while Sill is away (#291). Main thread.
    private func releaseOwedPointerMove() {
        guard pointerMoveOwed, !deviceInputHeld, sceneInFront else { return }
        pointerMoveOwed = false
        presence.follow(pointerFeed.current)
        guard presence.recentresOnNewFrame(now: ProcessInfo.processInfo.systemUptime), let p = presence.own else { return }
        sendInput(.pointer(.move, x: Double(p.x), y: Double(p.y)), byPerson: false)
    }
    /// What the automatic tour decided (TourPolicy.nextSession): this session's, kept here rather
    /// than with the stream screen, which goes with its session, so the automatic reconnect's
    /// session can go on with it. StreamScreen reads and writes it. Published: Start in Full Screen waits for its
    /// decision (FullScreenPolicy.Start). Main thread.
    @Published var tourSession = TourSession()

    /// A session is connected (markConnected, remoteSessionReady), `reconnected` when the automatic
    /// reconnect made it: the tour's decision and the device's auto-lock hold both carry the session
    /// before it then, and start afresh for a session the person started. Main thread.
    func sessionConnected(reconnected: Bool) {
        // The automatic reconnect's session goes back to what the lost one showed, once the Mac lists
        // it (`resumeSource`): where it started on the Desktop, which made a trip to the background look
        // like starting over. A window that has closed meanwhile is the Desktop.
        if reconnected, let watched = watchedAtLoss { resumeSource = watched }
        // What this run is doing, for the next launch to read should it end by itself (LastClose), and the last such end, once,
        // for the log of a Mac this device is paired with.
        if let route = session?.route { LastCloseKeeper.shared.connected(route) }
        if let note = LastCloseKeeper.shared.takeNote() { noteForMac(note) }
        watchedAtLoss = nil
        startTourSession(reconnected: reconnected)
        personSessionAt = DeviceIdlePolicy.sessionStart(previous: personSessionAt, reconnected: reconnected,
                                                        now: ProcessInfo.processInfo.systemUptime)
        windowChanged()          // one that came up with its window out of sight is looked at like any other (#359)
    }

    /// A session is connected: the automatic reconnect's goes on with the last one's tour decision
    /// (TourPolicy.nextSession), any other decides afresh. Main thread.
    func startTourSession(reconnected: Bool) {
        tourSession = TourPolicy.nextSession(after: tourSession, reconnected: reconnected)
        #if DEBUG
        if tourSession.decided {
            let layouts = [TourLayout.landscape, .portrait, .phone].filter { tourSession.offered.contains($0) }.map(\.rawValue)
            print("tour: the automatic reconnect's session keeps the last one's decision (decided in: \(layouts.joined(separator: ", ")))")
        }
        #endif
    }
    /// The last Viewport this session sent, so the local-cursor flag can be re-sent without
    /// re-measuring; nil once the session ends (`forgetViewport`). Main thread.
    var lastViewport: Viewport?

    // The Mac's sound (kind 43; docs/audio-plan.md §7.5, StreamClient+Audio.swift, AudioOutput).
    /// This device's mute, the Settings panel's Mute switch (right under Send Audio; off by default) and the key row's Sound (SoundKey): local, remembered
    /// (`Sill.soundMuted`; the switch saves it through `setSoundMuted`), told to the Mac only as the
    /// sound not taken now (`updateTakes`), so it is not sent. Main thread.
    @Published var soundMuted = UserDefaults.standard.bool(forKey: StreamClient.soundMutedKey) {
        didSet { if soundMuted != oldValue { sound.setMuted(soundMuted); updateTakes() } }
    }
    /// Send Audio as it was (`sendsSound`) when a move handed the session over: the panel's Mute switch and the key row's
    /// Sound stay as they are until the new connection's first kind 16 says (the same Mac). Nil outside a move. Main.
    var soundAcrossMove: Bool?
    /// The line that the sound is off for every device shows (SoundKey.tellsOff), and what takes it away. Main thread.
    @Published var soundOffNotice = false
    var soundOffExpiry: DispatchWorkItem?
    /// The sound's output: its queue, the playout, the decoder and the engine. The panel's refresh is
    /// this device's screen's, as the viewport reads it (`screenMaximumFPS`: the scene's screen, not
    /// `UIScreen.main`), once, as the client is made on the main thread.
    let sound = AudioOutput(refresh: 1 / Double(StreamClient.screenMaximumFPS()))

    /// The Mac's current cursor image (hotspot and size in points), for the pointer sprite, whichever
    /// pointer it shows. Not @Published for the same reason as `presence`. Main thread.
    struct CursorShape { let image: UIImage; let hotspot: CGPoint; let size: CGSize }
    var cursorShape: CursorShape? { didSet { onCursorShapeChange?(cursorShape) } }
    var onCursorShapeChange: ((CursorShape?) -> Void)?
    /// On `queue`: the kind 50 just read, until the kind 14 it comes before.
    private var pendingCursorKind: CursorKind?

    /// What this device measured over the last second: frames, frame age and round trip. The
    /// network queue closes a window every second while connected and publishes it here; nil
    /// before the first one closes and after a disconnect. The HUD shows it, and
    /// `ClientStatsReporter` sends each one to the host exactly once. Announced by `linkSecond` alone, to the
    /// few that show it: published here, it drew the whole stream screen again every second for figures nobody
    /// saw (the battery audit's A5). Main thread.
    private(set) var linkStats: LinkStats? {
        get { linkSecond.stats }
        set { linkSecond.stats = newValue }
    }
    let linkSecond = LinkSecond()

    /// Settings covers the stream screen, from its opening until it has gone (SettingsCovers). Meanwhile what only the
    /// screen under it shows is not published: each publish draws that whole screen and Settings anew, which is a frame or
    /// more late in whatever Settings is moving (Noah, 2026-12-23: "The settings menu looks low frame rate when it appears and
    /// is in use"). The windows' pictures wait here and are shown as Settings goes. Main thread.
    var underSettings = false {
        didSet {
            guard !underSettings, !waitingThumbnails.isEmpty else { return }
            let live = Set(windows.map(\.id)), came = waitingThumbnails.filter { live.contains($0.key) }
            waitingThumbnails = [:]
            if !came.isEmpty { thumbnails.merge(came) { $1 } }
        }
    }
    private var waitingThumbnails: [UInt32: UIImage] = [:]

    /// A window's new picture. Main thread.
    func showThumbnail(_ image: UIImage, of window: UInt32) {
        if underSettings { waitingThumbnails[window] = image } else { thumbnails[window] = image }
    }

    /// The Settings panel's slow-link callout (docs/remote-access-plan.md §7.11): on a remote route,
    /// the median of the last five one-second round-trip medians is over 250 ms
    /// (`isSlowLink`). Main thread.
    @Published private(set) var slowLink = false
    /// The last five seconds' round-trip medians that had a pong, oldest first. Main thread.
    private var recentRttMedians: [Int] = []

    /// The last second's measurements, an object of their own so that only what shows them follows them.
    final class LinkSecond: ObservableObject {
        @Published fileprivate(set) var stats: LinkStats?
    }

    /// One second of measurements.
    struct LinkStats: Equatable {
        /// Frames received per second, frames discarded while waiting for a keyframe included.
        var fps: Int
        /// Host encode output → received here, over every frame of the second. Assumes synced
        /// clocks; it is the transport part of latency, not glass-to-glass. nil: no frame arrived.
        var frameAge: MedianMax?
        /// Ping round trips, over the pongs that came back during the second. nil: none did.
        var rtt: MedianMax?
        /// The Mac's sound: how far it trailed the picture over the last second the sound closed (ms,
        /// -1 for one with none played), and the packets too late to play since the last report; both
        /// nil before any sound played this session (ClientStats' `audioBehindMs`, `audioLate`).
        var soundBehindMs: Int? = nil
        var soundLate: Int? = nil
        /// Stats for Nerds (StatsOverlay), counted on the network queue as each message comes, nothing more: how much the
        /// round trip varied (StatsForNerds.jitter), the picture's bytes and keyframes that came, the frames thrown away
        /// waiting for a keyframe in the second, and all the session's bytes so far.
        var jitterMs: Int? = nil
        var videoBytes = 0
        var keyframes = 0
        var waited = 0
        var received: Int64 = 0
        /// What became of the second's frames between arriving and the screen (FramePace, FrameClock).
        var pace: FramePace.Second? = nil
    }

    /// The typical and the worst of one second's samples, in whole milliseconds.
    struct MedianMax: Equatable {
        let median: Int
        let max: Int

        /// nil for no samples: a second without a frame or a pong must not read as a fast one.
        init?(_ samples: [Double]) {
            guard !samples.isEmpty else { return nil }
            let sorted = samples.sorted()
            let mid = sorted.count / 2
            let median = sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
            self.median = Int(median.rounded())
            self.max = Int(sorted[sorted.count - 1].rounded())
        }
    }

    /// Picture in Picture for this window's session (#291, docs/picture-in-picture-plan.md): AVKit's
    /// video-call controller anchored on `pipSourceView`, made only once the picture is offered (the switch
    /// on), and what it does to the session. Main thread.
    private(set) lazy var pictureInPicture = PictureInPicture(client: self)
    /// Its state as the client last heard it (`pictureInPictureChanged`): what counts as watched, heard and
    /// running reads it. Main thread.
    private(set) var pictureInPictureState = PictureInPicturePolicy.State.off
    /// Current foreground pinch-zoom (`StreamView`), carried into Picture in Picture as a cropped ROI.
    var currentStreamZoom = StreamZoom()
    /// Permanent unscaled inline anchor inside `ZoomedStreamView` (never moves out of Sill's `UIWindow`).
    private(set) lazy var pipSourceView: PiPSourceAnchorView = {
        let view = PiPSourceAnchorView(frame: .zero)
        view.onAnchorReady = { [weak self] in self?.pictureInPicture.sourceAnchorChanged() }
        return view
    }()
    /// Inline container inside `StreamView` that holds `displayView` whenever PiP is not active.
    let inlineContainerView = StreamInlineContainerView(frame: .zero)
    /// Sill's own window scene for this session (never AVKit's remote PiP scene while `displayView` is in PiP).
    var inlineWindowScene: UIWindowScene? {
        pipSourceView.window?.windowScene
            ?? inlineContainerView.window?.windowScene
            ?? (pictureInPictureState.active ? nil : displayView.window?.windowScene)
    }

    // MARK: Picture Smoothing (issue #106, addhumal's #107; PictureSmoothing)

    /// This device's Picture Smoothing as last set (This iPad's row in Settings; Automatic unless chosen, never
    /// sent). Main thread.
    private(set) var smoothing = PictureSmoothing.automatic
    /// Its renderer, made when a level other than Automatic is first chosen, let go at Automatic. Main thread.
    private var smoothingRenderer: MetalStreamRenderer?
    /// Whether this window's picture is offered to Picture in Picture now (PictureInPicture.setOffered): with
    /// Picture Smoothing, the system's layer is fed then too (PictureSmoothing.route). Main thread.
    var pictureInPictureOffered = false {
        didSet { if oldValue != pictureInPictureOffered { routeSmoothing() } }
    }

    /// The curve of the picture that streams, as its own format says (HEVCDisplayView.onHDR): `off` is today's 8-bit one. The
    /// system's layer alone draws an HDR one, whatever Picture Smoothing says. Main thread.
    @Published private(set) var hdrPicture = HDRChoice.off {
        didSet { if oldValue.isOn != hdrPicture.isOn { routeSmoothing() } }
    }
    /// The notice when the Mac's encoder can't hold the rate in HDR (HDRNotice), of this session. Main thread.
    @Published var hdrNotice = HDRNotice()

    /// Picture Smoothing (PictureSmoothing): Automatic draws with the system's video layer, today's path exactly;
    /// every other level with Sill's own renderer and that level's filter. A change between those levels draws
    /// the last frame again; a change of who draws starts at a keyframe (`HEVCDisplayView.useRoute`). Main thread.
    func setSmoothing(_ level: PictureSmoothing) {
        smoothing = level
        if let filter = level.filter {
            if let renderer = smoothingRenderer {
                renderer.setFilter(filter)
            } else if let made = MetalStreamRenderer(filter: filter) {
                smoothingRenderer = made
            } else {
                print("smoothing: \(level.title) needs Metal; the system's layer draws instead")
            }
        } else {
            smoothingRenderer = nil
        }
        routeSmoothing()
    }

    /// Who is fed the frames now (PictureSmoothing.route), told to the display view: its layers on main, its
    /// frames on the stream's queue. From the level, Picture in Picture's offer and its state. Main thread.
    func routeSmoothing() {
        let route = PictureSmoothing.route(smoothing, metal: smoothingRenderer != nil, pipOffered: pictureInPictureOffered,
                                           pipActive: pictureInPictureState.active, hdr: hdrPicture.isOn)
        // The picture on screen stays until the path that takes over has a frame (PictureSmoothing.handover).
        let handover = PictureSmoothing.handover(from: smoothingRoute, to: route)
        smoothingRoute = route
        let own = route.own ? smoothingRenderer : nil
        let view = displayView
        view.showRenderer(own, handover: handover)
        queue.async { view.useRoute(system: route.system, own: own, handover: handover) }
    }
    /// The route last told to the display view. Main thread.
    private(set) var smoothingRoute = PictureSmoothing.Route.systemOnly

    /// When the device asks the Mac for a keyframe after its picture was interrupted (issue #101).
    /// Main thread.
    private var keyframeRecovery = KeyframeRecovery()
    /// The next look at the recovery: an ask the spacing holds back, when it is due, or an ask that is
    /// out, when its keyframe is overdue. Main thread.
    private var keyframeAskWork: DispatchWorkItem?

    /// The one display view for the whole session. Landscape and portrait both host it, so a
    /// rotation reparents the same layer (and its last decoded image) instead of creating a fresh
    /// view that would sit black until the next keyframe, up to 4 s later. Main thread.
    private(set) lazy var displayView: HEVCDisplayView = {
        let view = HEVCDisplayView(frame: .zero)
        view.renderQueue = queue
        view.onVideoSize = { [weak self] size in
            self?.videoSize = size
            if size != .zero { LastCloseKeeper.shared.picture() }
        }
        view.onHDR = { [weak self] curve in self?.hdrPicture = curve }
        // The picture interrupted, then back (HEVCDisplayView.checkLayer): KeyframeRecovery decides
        // when to ask the Mac for a keyframe, which a still window never sends by itself.
        view.onNeedsKeyframe = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.keyframeRecovery.interrupted(now: ProcessInfo.processInfo.systemUptime)
                self.considerKeyframeAsk()
            }
        }
        view.onPictureBack = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                // A keyframe that comes while the window is away is the background's (KeyframeRecovery).
                self.keyframeRecovery.pictureBack(now: ProcessInfo.processInfo.systemUptime, active: self.pictureActive)
                self.keyframeAskWork?.cancel(); self.keyframeAskWork = nil
            }
        }
        onParameterSets = { ps in view.apply(ps) }
        onFrame = { data, isKey, stamp in view.enqueue(data, isKeyframe: isKey, stamp: stamp) }
        onBlank = { view.blank() }
        takeWaited = { view.takeWaited() }
        takePace = { view.clock.close(elapsed: $0) }
        return view
    }()
    /// On `queue`: the picture removed until the next keyframe (a locked Mac, docs/locked-mac-plan.md).
    /// Nil until the display view exists: then there is no picture to remove.
    var onBlank: (() -> Void)?
    /// On `queue`: the frames the display view threw away waiting for a keyframe since the last call (Stats for Nerds);
    /// nil until the display view exists.
    private var takeWaited: (() -> Int)?
    /// On `queue`: what became of the frames of the second that just ended, this long (FrameClock); nil as `takeWaited`.
    private var takePace: ((Double) -> FramePace.Second)?

    var onParameterSets: ((ParameterSets) -> Void)? {
        didSet {
            // The display view is only created once the UI switches to the stream screen, which
            // can land after the host's parameter sets have already arrived. Replay the last ones
            // so a stream that is already running is not stuck waiting for the next set.
            let callback = onParameterSets
            queue.async { [weak self] in
                guard let self, let ps = self.lastParameterSets else { return }
                callback?(ps)
            }
        }
    }
    var onFrame: ((_ data: Data, _ isKeyframe: Bool, _ stamp: Double) -> Void)?

    // Discovery (main thread). Two browsers: the network one always runs and never uses
    // peer-to-peer; the nearby one runs only when DiscoveryPolicy says, never while connected.
    // Both read the TXT record, whose `r` tag names a saved Mac whatever its Bonjour name.
    /// `_sill._tcp`. DEBUG `-SillServiceType _silltest._tcp`: the browsers look for that type
    /// instead, so a test host registered with SILL_TEST_SERVICE_TYPE shows as a real row with its
    /// TXT record, and no real Mac is listed (the Debug build's Info.plist declares it).
    static var serviceType: String {
        #if DEBUG
        if let type = UserDefaults.standard.string(forKey: "SillServiceType"), !type.isEmpty { return type }
        #endif
        return "_sill._tcp"
    }
    private var networkBrowser: NWBrowser?
    private var nearbyBrowser: NWBrowser?
    /// A browse result and the browser that delivered it, by its number (`browsersMade`).
    private struct Listing {
        let result: NWBrowser.Result
        let browser: Int
    }
    /// What the rows are read from (DiscoveryPolicy.browserResults): each browser's own results, and
    /// while a browser made again settles, those of the one it replaced beside them.
    private var networkResults: [Listing] = []
    private var nearbyResults: [Listing] = []
    /// The TXT record each result those show is read with (DiscoveryPolicy.rowRecords): its own, else
    /// the last one it carried while its browser listed it. Keyed by the browser that delivered it as
    /// well as the service, so a browser made again reads its own results with what it delivers
    /// itself, and the records of the one it replaced serve only that one's results while they are
    /// shown beside them: the replaced browser may have been suspended, its connection defunct, and
    /// reported no removal.
    private var rowRecordMemory: [DiscoveryPolicy.RowRecordKey: DiscoveryPolicy.RowRecord] = [:]
    /// Browsers made so far, of either kind; each browser's results carry its number.
    private var browsersMade = 0
    /// The two browsers across their rebuilds (issue #69): iOS makes a suspended app's connection to
    /// mDNSResponder defunct, so each is made again on the return from the background and after it
    /// fails (DiscoveryPolicy.rebuildBrowser).
    private enum BrowserKind: String { case network, nearby }
    private struct BrowserLife {
        /// When the running browser was made.
        var startedAt = 0.0
        /// Its failures in a row (DiscoveryPolicy.browserFailures), and when the last came while it
        /// waits to be made again; nil while it runs.
        var failures = 0
        var failedAt: Double?
        /// Its own results, and those of the browser it replaced, shown beside them until `settleEnds`.
        var fresh: [Listing] = []
        var kept: [Listing] = []
        var settleEnds: Double?
        /// The rebuild a failure waits for, and the settle's end.
        var rebuildWork: DispatchWorkItem?
        var settleWork: DispatchWorkItem?
        /// The running browser said it is ready; since when it waits (any error but PolicyDenied), and the
        /// look at that wait's end (DiscoveryPolicy.waitingBrowserFails); it was made at the return from the
        /// background and the app has not become active since (DiscoveryPolicy.watchAtActive).
        var ready = false
        var waitingSince: Double?
        var waitError: NWError?
        var waitWork: DispatchWorkItem?
        var madeAtReturn = false
        #if DEBUG
        /// Browsers of this kind made so far (`-SillBrowserFail`, `-SillBrowserWait`).
        var made = 0
        #endif
    }
    private var networkLife = BrowserLife()
    private var nearbyLife = BrowserLife()
    /// `startBrowsing` has run: this client looks for Macs (the harness's mock clients never do).
    private(set) var browsing = false
    /// The app is in the background (UIApplication's notifications). Main thread.
    private(set) var appInBackground = UIApplication.shared.applicationState == .background
    /// Sill runs as in the foreground (PictureInPicturePolicy.running): the app is not in the background, or
    /// this window's picture is in Picture in Picture, which keeps it running (#291). The automatic reconnect
    /// dials a listed row, and a failed browser is made again, only then (issue #69); and a return from a
    /// stay in the background that Picture in Picture covered throughout is no return from the background:
    /// iOS never suspended the app, so no browser is made again (`cameForward`). Main thread.
    private(set) var appInForeground = UIApplication.shared.applicationState != .background
    /// The time iOS grants a session going to the background (BackgroundGrace): asked for as Sill leaves
    /// with a session, so a trip to the Home Screen, another app or another Space keeps it (the
    /// connection, its pings and its picture going on as iOS lets the app run), where before iOS suspended
    /// Sill at once and the Mac let the silent device go 4 s on (8 s away). Ended on the return, at the
    /// session's end, and as iOS's time runs out: the session then ends cleanly from this side and its
    /// reconnect waits for the return (`endSessionInBackground`), as after Picture in Picture. Main thread.
    private var backgroundGrace = UIBackgroundTaskIdentifier.invalid
    /// This window over time, for its session (WindowSessionPolicy, issue #359; StreamClient+Window): on screen, out of
    /// sight or gone; its scene, once its screen is in one; and the next look at a session nobody can see. Main thread.
    var windowLife = WindowSessionPolicy.Life()
    weak var windowScene: UIWindowScene?
    var windowLook: DispatchWorkItem?
    #if DEBUG
    /// `-SillBrowserFail N`: each of the first N network browsers is reported failed with
    /// kDNSServiceErr_DefunctConnection (-65569) half a second after it starts, as iOS reports a
    /// suspended app's: the simulator's browsers use the Mac's own mDNSResponder, which never makes an
    /// app's connection defunct.
    private static let browserFailCount = UserDefaults.standard.integer(forKey: "SillBrowserFail")
    /// `-SillBrowserWait N`: each of the first N network browsers is reported waiting with ENETDOWN half a
    /// second after it starts, as one made before Wi-Fi is back might be, so it is made again
    /// DiscoveryPolicy.browserWaitLimit later (after the failures' back-off).
    private static let browserWaitCount = UserDefaults.standard.integer(forKey: "SillBrowserWait")
    /// The automatic reconnect's last "next dial" line on the console, so that each prints once.
    var lastRedialNote: String?
    #endif
    /// Launch, the last connection ending, or Local Network access coming back: the network gets its
    /// first seconds from here.
    var searchingSince = ProcessInfo.processInfo.systemUptime
    /// Search Nearby tapped since the last connection.
    var askedNearby = false
    /// The network browser waits with PolicyDenied: Local Network access is off for Sill.
    var localNetworkDenied = false
    /// The policy's next look (its 3 s mark).
    private var discoveryRecheck: DispatchWorkItem?
    /// When each Direct row was first seen as one (DiscoveryPolicy.directSince): an automatic
    /// reconnect takes a Direct row only once it has stayed Direct for `directWait`.
    var directSince: [String: Double] = [:]
    /// What the network browser has shown of each Mac, by Bonjour name (DiscoveryPolicy.sightings):
    /// an automatic reconnect does not take a Mac's Direct row within `networkGrace` of the network
    /// last listing it, and a session over AWDL moves to the network once it has listed the Mac for
    /// `moveAfter`.
    var sightings = DiscoveryPolicy.NetworkSightings()
    /// A move under way: the connection opened beside the session's, until it has shown it reaches
    /// this session's host and takes over (`finishMove`), or gives up (`moveEnded`), and what the
    /// move is for. A session at home follows its path (DiscoveryPolicy.pathPlan); a remote one moves
    /// only home, once the network lists its Mac (`moveHomeIfListed`).
    private var moving: Move?
    private struct Move {
        let connection: NWConnection
        let kind: MoveKind
        /// Its dial is of the Mac's own Ethernet (`FoundMac.ethernet`).
        let ethernet: DiscoveryPolicy.EthernetDial?
    }
    /// What a move does: brings a session over AWDL to the network (`fromDirect`,
    /// `moveToNetworkIfListed`), or, `followBestPath`'s, one over Wi-Fi to the cable that came
    /// (`toCable`) or from the Mac's Wi-Fi to its Ethernet (`toEthernet`), one over the cable that went
    /// to the network, or off the Mac's Ethernet that went (`toWifi`), or brings a session through the
    /// remote door home to the network door once the network lists its Mac (`fromRemote`,
    /// `moveHomeIfListed`, docs/remote-bundle-plan.md §7).
    private enum MoveKind { case fromDirect, toCable, toEthernet, toWifi, fromRemote }
    /// A move is under way, or carries on a session whose connection has gone (`sessionDead`): the
    /// automatic reconnect (StreamClient+Remote's `reconnectIfListed`) never runs meanwhile, so it
    /// cannot dial beside the move. Main thread.
    var moveUnderWay: Bool { moving != nil || sessionDead }
    /// When this session's last move from AWDL started, so one that did not complete waits `moveRetry`.
    private var lastMoveAttempt: Double?
    /// The move's look at the moment the network row has been listed for `moveAfter`.
    private var moveCheck: DispatchWorkItem?
    /// This connection has delivered a window list, and the host's launch ID it carried
    /// (`WindowList.launchID`; nil from an older host): a move hands the session only to a
    /// connection whose first list names the same host (`moveProbed`), so none starts before.
    private var sessionListed = false
    private var sessionHost: String?
    /// The network listing (its `sightings.since`) a move found to be another Mac: not tried again
    /// while it lasts (DiscoveryPolicy.moveToNetwork).
    private var refusedListing: Double?

    // The move home (docs/remote-bundle-plan.md §7): a session through the remote door moves to the
    // home door once the network has listed its saved Mac, by Mac ID, for DiscoveryPolicy.moveAfter.
    // Main thread; all of it forgotten with the session (`resetHomeMove`).
    /// When the last move home started (DiscoveryPolicy.moveHome's `lastAttempt`).
    private var lastHomeMove: Double?
    /// Moves home in a row to one listing (its `savedSightings.since`) that did not complete.
    private var failedHomeMoves: (listing: Double, count: Int)?
    /// The rows that carry the saved Mac's tag, by row (DiscoveryPolicy.HomeRows): each one's tries,
    /// and those found not to be this session's Mac (another key at the pin, another launch, a kind 18
    /// not the Mac's, a goodbye), never dialed again while listed. A row's is forgotten once it is no
    /// longer listed (`moveHomeIfListed`).
    private var homeMoveRows = DiscoveryPolicy.HomeRows()
    /// The listing the move under way went to, and its row's Bonjour name (the session's afterwards).
    private var homeMoveListing: Double?
    private var homeMoveName: String?
    /// The home viewport the move sends first on its connection: this session's last, at this
    /// device's full rate (no cap away from home), taken as the move starts.
    private var homeMoveViewport: Viewport?
    /// How the move's connections speak to the home door: TLS `sill/1` pinned to the saved Mac's key
    /// (DiscoveryPolicy.moveHomeTrust), the session's trust once it is home; and the row it went to,
    /// the session's row afterwards (a pin that fails later, docs/home-pairing-plan.md §7.6).
    private var homeMoveTrust: DiscoveryPolicy.HomeTrust?
    private var homeMoveRow: HomeRow?
    /// This remote session's verified kind 18s (StreamClient+Remote's `receiveMacInfo`: the newest
    /// `issuedAt`) and, while a move home is under way, the newest as it started, which the move's
    /// own kind 18, signed by the saved Mac's key, must reach (DiscoveryPolicy.HomeMoveInfo): a tag
    /// and a kind 18 captured before this session cannot take it over, and a kind 18 the Mac
    /// broadcasts during the move (read on the remote connection before the probe is judged) cannot
    /// refuse the Mac's own row (the adversarial review's race).
    var homeInfo = DiscoveryPolicy.HomeMoveInfo()
    /// The move home's next look (the listing's 2 s, the back-off).
    private var homeMoveCheck: DispatchWorkItem?
    #if DEBUG
    /// The listing whose "is on this network" line the console has printed.
    private var homeMoveAnnounced: Double?
    #endif
    /// How long a move's hand-over waits for the Mac to have read everything sent on the direct
    /// connection before what waits goes out anyway (SessionLink): past the worst direct round trip
    /// of Noah's sessions on 2026-09-24 (2.4 s), and no longer, since input waits meanwhile.
    private static let fenceTimeout = 3.0

    // Following the best path (DiscoveryPolicy.pathPlan, `followBestPath`). Main thread.
    /// What the network browser has shown of each Mac's paths: on a wired interface since when, on
    /// Wi-Fi now or moments ago.
    private var paths = DiscoveryPolicy.PathSightings()
    /// Each Mac's last network row that listed it on Wi-Fi, which a session that lost the cable dials
    /// while the browser lists no such row for a moment (DiscoveryPolicy.wifiFresh).
    private var lastWifiRow: [String: FoundMac] = [:]
    /// What iOS has said of the session connection's path since it became the session's.
    private var pathSignals = PathSignals()
    /// When the session connection last brought back a pong, or became the session's.
    private var lastPongAt = 0.0
    /// The session connection failed or closed, and a move carries the session on
    /// (DiscoveryPolicy's `reconnectNow`: over the cable again, or to Wi-Fi): the stream screen stays
    /// until the move takes over, and the session ends if it does not (`moveEnded`).
    private var sessionDead = false
    /// When this session's last move up (to the cable, or from AWDL, or a reconnect over the cable)
    /// and down (to Wi-Fi) started.
    private var lastMoveUp: Double?
    private var lastMoveDown: Double?
    /// The listing of the cable (its `paths.wiredSince`) the last move up went to; the one a move
    /// up found to reach another Mac, or another launch of Sill, which is not tried again while it
    /// lasts; and the moves up to one listing that did not complete, in a row, after which the next
    /// waits longer (DiscoveryPolicy.upWait).
    private var upListing: Double?
    private var refusedCable: Double?
    private var failedUps: (listing: Double, count: Int)?
    /// The plan's next look: the cable's 2 s, the hysteresis, the pong silence mark.
    private var pathCheck: DispatchWorkItem?

    // The Mac's own Ethernet (DiscoveryPolicy, "The Mac's Ethernet"). Main thread.
    /// Which Macs' rows say one now, and since when; and those that did not answer this device, since Sill opened: left out
    /// of a tap's and a reconnect's dial for a while, and tried less and less often by a session.
    private var ethernets = DiscoveryPolicy.EthernetSightings()
    private var ethernetMisses = DiscoveryPolicy.EthernetMisses()
    /// The connection a session is being dialled on at the Mac's Ethernet, until it is ready or gives way.
    private var ethernetDialing: (connection: NWConnection, dial: DiscoveryPolicy.EthernetDial)?
    /// What this session's connection was dialled at when that was the Mac's Ethernet, and when it became the session's.
    private var sessionEthernet: DiscoveryPolicy.EthernetDial?
    private var sessionSince: Double?
    /// Its Mac's row has said one this session (DiscoveryPolicy.pathRoute's `offered`).
    private var ethernetOffered = false
    /// The sighting the last move to it went to, and the one a move found to reach another Mac, or another launch of Sill.
    private var ethernetListing: Double?
    private var refusedEthernet: Double?
    /// After a move without a fence, what the session was watching: the Mac may have counted no
    /// device for a moment (the old connection closed before the new one came), and at zero devices
    /// it stops the stream (a staged window goes home). The new connection's first window list picks
    /// it again if nothing streams, the Desktop for a window that has gone. Nil otherwise.
    private var resumeSource: StreamSource?
    #if DEBUG
    /// The reason last printed as "path: kept: …", so that each prints once.
    private var lastKept: DiscoveryPolicy.Keep?
    #endif

    /// What iOS says of the session connection's path. `reported` is DiscoveryPolicy's
    /// `pathReported`: a path update that is not satisfied and names the Mac's address, the
    /// connection not viable, or back to waiting. `hinted` is `pathHinted`: an unsatisfied update
    /// that names only the service. A satisfied update naming the Mac's address, or the connection
    /// viable again, clears what it answers.
    private struct PathSignals {
        var unsatisfied = false
        var notViable = false
        var waiting = false
        var hinted = false
        var reported: Bool { unsatisfied || notViable || waiting }
    }
    #if DEBUG
    /// `-SillMoveTest` with `-SillConnect host:port`: rows the network browser did not list, so the
    /// move to the network runs against synthetic hosts, which no browser lists and which are not
    /// on AWDL (see `beginMoveTest`).
    private var testNetworkRows: [(name: String, endpoint: NWEndpoint)] = []
    /// `-SillMoveHomeTest`: the remote session's saved Mac as a network row, with its Mac ID (see
    /// `beginMoveHomeTest`).
    private var testHomeRows: [(name: String, endpoint: NWEndpoint, macID: String)] = []
    /// `-SillPathTest`: the session's Mac as a network row whose interfaces the test changes, and
    /// the addresses its "cable" and "Wi-Fi" are dialled at (see `beginPathTest`).
    private var pathTest: PathTest?
    #endif
    /// Macs this device last saw with Direct Wireless on, most recent first (DiscoveryPolicy.remember),
    /// keyed by the Bonjour name the connection was made to, the name both browsers list the Mac
    /// under. A discovery hint only: the panel never reads it, so a Mac's settings are still only ever
    /// the ones it sent on this connection. A launch argument seeds it for one run:
    /// -Sill.directWirelessMacs '("Mac mini")', or '()' to clear it.
    var directWirelessMacs: [String] = []
    static let directWirelessMacsKey = "Sill.directWirelessMacs"
    /// What the network browser has shown of each saved Mac, by Mac ID (DiscoveryPolicy.sightings,
    /// the rule `sightings` follows by Bonjour name; the ID outlasts a rename to "Mac mini (2)"): a
    /// lost saved Mac gets no remote dial within `networkGrace` of the moment its network row went,
    /// since a Mac the network listed moments ago is taken to be blinking, not gone
    /// (DiscoveryPolicy.remoteDialDue).
    var savedSightings = DiscoveryPolicy.NetworkSightings()
    #if DEBUG
    /// Harness connect cases: the discovery state is seeded, no browser ever runs, and Search Nearby
    /// or a row's tap only change what is shown.
    var mockDiscovery = false
    #endif

    // Sessions and reconnecting (main thread; StreamClient+Remote.swift).
    /// Why a remote dial was made: its failure copy and its retries depend on it.
    enum DialReason: Equatable { case tap, automatic, connectRemotely, afterPairing, launchArgument }

    /// The current connection's facts: set when it starts, cleared when it ends.
    struct Session {
        var route: SessionRoute
        /// The saved Mac it is with: its row's, its dial's, or learned from a verified kind 18.
        var macID: String?
        /// The Bonjour name it was made to (network and Direct rows).
        var bonjourName: String?
        /// Remote: the address that won, and why it was dialed.
        var candidate: RemoteDialPolicy.Candidate?
        var why: DialReason?
        /// At home: how its connections speak to the Mac's door (docs/home-pairing-plan.md §7.2),
        /// plain or TLS, and the key each is pinned to; nil for a remote session.
        var home: DiscoveryPolicy.HomeTrust? = nil
        /// The row it was dialed from, for a pin that fails (§7.6); nil for an address.
        var row: HomeRow? = nil
        /// The endpoint dialed (the DEBUG move and path tests start from it).
        var endpoint: NWEndpoint? = nil
        /// Remote: every address its dial tried and the way each went (DialReport, issue #525).
        var dial: DialReport? = nil
    }
    var session: Session?

    /// The row a session at home was dialed from.
    struct HomeRow: Equatable {
        /// FoundMac.id.
        let id: String
        /// Its TXT tag named the saved Mac; a row taken by its Bonjour name alone (a tap's or the
        /// automatic reconnect's) did not.
        let tagNamed: Bool
        /// Rows of that Mac whose pin already failed in this dial (§7.6).
        var tried: [String] = []
        /// A tap dialed it (not the automatic reconnect): a pin that fails there gets words.
        var tapped = false
    }

    /// An automatic reconnect after a session ended on its own (docs/remote-access-plan.md §7.4).
    struct Reconnect {
        /// A saved Mac: its network row, its Direct row, then its saved addresses. Nil: today's
        /// rules, by exact Bonjour name.
        var macID: String?
        var bonjourName: String?
        /// What the status line calls the Mac.
        var name: String
        /// systemUptime of the loss, and this device's path then.
        var lostAt: Double
        var pathAtLoss: String
        /// False after goodbye `remoteOff` or `internetOff`: the rows only.
        var remoteAllowed: Bool
        var rememberedDirect: Bool
        var remoteFailures = 0
        var nextRemoteAt = 0.0
        /// The session ended with goodbye `quit`: a row listed since before `lostAt` is the Mac's
        /// registration that is going, left alone for DiscoveryPolicy.quitWait (`reconnectRow`).
        var afterQuit = false
        /// The listing of the Mac's row the reconnect dials (its `sightings.since`, `directSince` for a
        /// Direct row), the dials of it so far, none of which connected, and when the last started
        /// (DiscoveryPolicy.redialRow, issue #69). A listing seen afresh, and the app's return from
        /// the background, start again.
        var rowListing: Double?
        var rowDials = 0
        var lastRowDialAt: Double?
        /// An unsaved Mac on an open door (`p=0`): the key its lost session saw, which every dial of
        /// its row pins (DiscoveryPolicy.reconnectKey, reconnectTrust: the security scan's finding 3,
        /// 2026-10-29); another key ends the reconnect, and a tap takes any key. A plain door under the
        /// name is never dialed while it is set (a DEBUG build's; the review of #255). For a session
        /// that never saw one (a tap's dial that ended before its handshake), the key the last session
        /// under its name saw (`openKeys`; the review of #255). Nil for a saved Mac (pinned to its
        /// saved key), a plain door, and a session that never saw one under a name none saw one.
        var openKey: Data?
        /// The last remote dial that did not connect, for the line under "Stopped trying to reach…" (`noteDial`).
        var lastDial: Dial?
        struct Dial {
            let failure: RemoteDialPolicy.Failure
            let candidate: RemoteDialPolicy.Candidate?
            let report: DialReport
        }
    }
    var reconnect: Reconnect?
    /// Under the status line of a remote dial that failed: which way it went, and its report for Copy (DialReport, issue
    /// #525). The connect screen shows it while the status line is still that dial's. Main thread.
    @Published var dialNote: DialNote?
    /// The reconnect of a session that ended because Picture in Picture ended with Sill in the background
    /// (`endSessionInBackground`, #379), held until Sill is back (`cameForward`): it becomes `reconnect`
    /// then, its loss counted from then. Main thread.
    var reconnectAtReturn: Reconnect?
    /// What the session that ended was showing, for its automatic reconnect's session to show again
    /// (`sessionConnected`); nil after a tap, which starts afresh, and with no reconnect. Main thread.
    var watchedAtLoss: StreamSource?
    /// The key the last session at home under each Bonjour name saw on an open door (`p=0`), in
    /// memory: DiscoveryPolicy.reconnectKey's `earlier`. A tap clears the reconnect and dials any
    /// key, so a tap whose dial ended before its handshake (one the reconnect's own words invite
    /// while the Mac is away) left a reconnect that took any key under that name, the pin of the
    /// session before it lost (the review of #255, 2026-10-29); that reconnect pins this key instead.
    /// Set as a session's first connection is ready. Main thread.
    var openKeys: [String: Data] = [:]
    /// The reconnect's retry timer chain now running (`scheduleReconnectRetry`).
    private var reconnectRetryChain = 0
    /// The dial in flight, remote or pairing: one at a time each.
    var remoteDial: RemoteConnector?
    var pairingDial: RemoteConnector?
    /// The next look at the reconnect (a Direct row's `directWait` and `networkGrace`, a remote
    /// dial's due time, the end of `redialWindow`).
    var reconnectCheck: DispatchWorkItem?
    /// A remote session's first window list must come within 10 s of `.ready`.
    var firstListDeadline: DispatchWorkItem?
    /// A kind 22 on the current connection: why the Mac is about to close it, and what to do then
    /// (GoodbyePolicy). One that does not decode reads as reason "", a reason this build does not know.
    var goodbye: Goodbye?
    /// The Mac's own words from the goodbye that ended the last session, when it was a notice
    /// ("update", or a reason this build does not know): the connect screen's status line
    /// (GoodbyePolicy), and for "update" the App Store link under it, shown while the status line
    /// still says it: the next status (a tap, a dial, Forget) takes the link away via status.didSet.
    /// Also cleared by the next session's tear-down.
    struct Notice: Equatable {
        var storeLink = false
    }
    @Published var notice: Notice?
    /// The Mac's version and protocol from this session's window lists (`WindowList.hostVersion`,
    /// `protocol`): nil from SillHost and from Macs before 2026-09-25. Shown nowhere yet; kept so a
    /// later device can tell a Mac from the first public build from what it needs (§14). Cleared
    /// with the session.
    @Published var hostVersion: String?
    /// Stats for Nerds (docs/stats-plan.md), none of it published, so a second's figures never redraw the stream screen:
    /// the Mac's window list's `stats` (it sends its figures to a device that asks; nil from a Mac before it), whether
    /// this connection asked (StatsForNerds.ask), the Mac's last figures (kind 58) with when they came, and the keyframes
    /// this session asked for. Main thread; cleared with the session.
    var hostStats: Int?
    /// Whether this session's Mac takes part in a Connection Test (`WindowList.connectionTest`, kind 62); nil from a Mac before
    /// it, with which this device tests its own side. Cleared with the session.
    @Published var hostConnectionTest: Int?
    /// Connection Test (docs/connection-test-plan.md), made when its page is first opened.
    @MainActor private(set) lazy var connectionTester: ConnectionTester = {
        let tester = ConnectionTester(self)
        testerStops = { [weak tester] in MainActor.assumeIsolated { tester?.stop() } }
        testerHears = { [weak tester] stats in MainActor.assumeIsolated { if tester?.running == true { tester?.second(stats) } } }
        return tester
    }()
    /// The session ended; a second closed: nil until the page is first opened. Main thread.
    private var testerStops: (() -> Void)?
    private var testerHears: ((LinkStats) -> Void)?
    var statsAsked = false
    /// The window list's `deviceTakes`, and what this connection's Mac was last told this device takes (kind 65,
    /// DeviceTakes): everything, as each connection starts. Main thread.
    private var hostTakes: Int?
    private var takesSaid = DeviceTakes.everything
    /// Sill has been away for `BackgroundStay.settle` with nothing keeping it running, and the look that says so.
    private var leftSill = false
    private var leaveWork: DispatchWorkItem?
    /// Whether this session's Mac says where taps land in text fields (`WindowList.textFocus`, kind 64): 1 from a Mac that
    /// does, nil from one before it, whose Keyboard for Text Fields shows dimmed. Cleared with the session. And whether
    /// this connection's Mac was told to stop looking (TextFieldKeyboard.ask); each connection starts on.
    @Published var hostTextFocus: Int? {
        didSet {
            guard hostTextFocus != oldValue else { return }
            if hostTextFocus == nil { macTextFocus = nil }
            onTextField?(textPlace)
        }
    }
    /// The Mac's last word on its text fields (kind 64), for a stream screen that opens after it.
    var macTextFocus: TextFocus?
    var textPlace: TextFieldEvent { .mac(saysPlaces: TextFocus.hostSaysPlaces(hostTextFocus), focus: macTextFocus) }
    var textFocusStopped = false
    /// The Mac's last word of its cursor on this connection, for Swipe to Type; no field until it says one, nor once told to stop.
    var textField = TextFocus(editable: false)
    /// Swipe to Type wants that word, with Keyboard for Text Fields off too (LaptopKeyboardPlace).
    var swipeAsksTextFocus = false
    /// And whether it was asked for the kind of place (SystemSuggestions.asksPlaces); each connection starts with none.
    var textFocusPlaces = false
    var macStats: (figures: MacStats, at: TimeInterval)?
    var keyframeAsks = 0
    @Published var hostProtocol: Int?
    /// Which trackpad gestures this session's Mac takes (`WindowList.gestures`): 1 for kind 28's
    /// six, nil from a Mac before 2026-09-27, which is sent none (`sendGesture`). Cleared with the
    /// session.
    @Published var hostGestures: Int?
    /// Whether this session's Mac takes a two-finger pinch and turn as its own trackpad gestures
    /// (`WindowList.pinch`: `InputEvent.magnify` and `.rotate`, PinchRouting); nil from a Mac before it,
    /// which is sent neither. Cleared with the session.
    @Published var hostPinch: Int?
    /// Whether this session's Mac takes a switch of its input source (`WindowList.inputSource`: 1, InputSource), and
    /// whether its own Caps Lock switches it (`capsLockSwitches`), which Settings' Caps Lock row says (issue #482). Nil
    /// and false from a Mac before them and while it is locked. Cleared with the session.
    var hostInputSource: Int?
    @Published var hostCapsLockSwitches = false
    /// Both as the hardware keyboard's rules take them.
    var macSwitching: HardwareKeyMap.Mac {
        HardwareKeyMap.Mac(takesInputSource: InputSource.macTakes(hostInputSource), capsLockSwitches: hostCapsLockSwitches)
    }
    /// Whether this session's Mac takes a press of the function row as its icons say (`WindowList.specialKeys`: 1, SpecialKey);
    /// nil from a Mac before it and while it is locked, which gets the plain F1 to F12. Cleared with the session.
    @Published var hostSpecialKeys: Int?
    /// What this session's Mac types with each key where that is not a US keyboard's (`WindowList.keyLegends`): the caps of
    /// Sill's own keyboard in the laptop pose (LaptopKeyboard, #403). Nil for a US layout and from a Mac before it.
    @Published var hostKeyLegends: KeyLegends?
    /// Whether this session's Mac takes a combination by its key's character (`WindowList.combinations`: 1, KeyCombination);
    /// nil from one before it, and from a locked one. Read as one is sent. Cleared with the session.
    var hostCombinations: Int?
    /// What a key the Mac did itself has to say (KeyRowMac.Notice), over the picture for a moment. Main thread.
    @Published var keyNotice: KeyRowMac.Notice?
    var keyNoticeExpiry: DispatchWorkItem?
    /// Whether this session's Mac repeats a key held down (`WindowList.keyRepeat`, KeyRepeat on the host):
    /// 1 from a Mac with key repeat, 2 from one that also has the ISO keyboards' two extra keys (ISOKeys),
    /// nil from one before key repeat. The stream's input view sends a hardware keyboard's characters as
    /// keys only to a Mac that says 1 or more (KeyTyping), and ⌥ with one of those two keys only to one
    /// that says 2 or more; to one before they go through iPadOS's text system. Cleared with the session.
    var hostKeyRepeat: Int?
    /// Whether this session's Mac answers kind 56 (`WindowList.dictatedBreaks`, DictatedBreaks.swift): 1 from a
    /// Mac that says whether a dictated line break's ⇧Return went to a chat box and types a correction across
    /// one only there; nil from one before it, which is sent no kind 56. Cleared with the session.
    var hostDictatedBreaks: Int?
    /// Whether this session's Mac says when its apps were last used and updated (`WindowList.appDates`, kind 63): 1 from a
    /// Mac that does, nil from one before it, whose Last Used and Last Updated the Apps list shows dimmed. And its answers
    /// in this session, by `AppDates.of`, so the list opened again shows its last order at once. Cleared with the session.
    @Published var hostAppDates: Int?
    @Published var appDates: [String: AppDates] = [:]
    /// The keys of the key row that this session's Mac does itself (kind 67, MacKeyLink): which it offers, how its toggles
    /// stand, and what is asked of it. An object of its own, never published here: only the keys watch it.
    let macKeys = MacKeyLink()
    #if DEBUG
    var macKeyScriptRan = false
    #endif
    /// The stream's input view's handler of the Mac's kind 56, on the main queue (`dictatedBreakLink`).
    private var dictatedBreakReceived: ((DictatedBreak) -> Void)?
    /// Whether this session's Mac shows that a device records the stream (`WindowList.recordings`, #284): 1 from a
    /// Mac whose menu and log say it, nil from one before it. Settings' recording footnote says which. Cleared
    /// with the session.
    @Published var hostRecordings: Int?
    /// Whether this session's Mac brings a window to the Desktop this device shows (`WindowList.desktopPick`, kind 54;
    /// DesktopPick): 1 from a Mac that does, nil from one before it, whose Bring Windows to the Desktop shows dimmed and
    /// which is sent no kind 54. Cleared with the session.
    @Published var hostDesktopPick: Int?
    /// Whether this session's Mac starts a device on the Virtual Desktop when its hello asks (`WindowList.desktopStart`,
    /// DesktopDisplays): 1 from a Mac that does, nil from one before it, whose Start on the Virtual Desktop shows dimmed
    /// and whose stops the Desktop button counts from the main display. Cleared with the session.
    @Published var hostDesktopStart: Int?
    /// Whether it takes the Virtual Desktop by its name (`WindowList.desktopByName`): a quick launch's ask alone goes by it.
    var hostDesktopByName: Int?
    /// Whether this session's Mac types a device's password at its own lock screen itself (`WindowList.unlockTyping`,
    /// kind 51, UnlockTyping): 1 from a Mac that does, nil from one before it, which the unlock chip offers nothing
    /// on (UnlockPolicy.hostTypes). Cleared with the session.
    @Published var hostUnlockTyping: Int?
    /// The Mac's last answer to this device's kind 51 (UnlockModel reads it by its token). Cleared with the session.
    @Published var unlockAnswer: UnlockAnswer?
    /// The last kind 51's token, so each answer names its own request.
    private var unlockToken = 0
    /// This session's Mac's battery (`WindowList.macBattery`): its percent and whether it charges, `{}` for a Mac without
    /// one, nil from a Mac that says nothing (before 2026-12-20). The iPhone Duo's Mac Battery style around the cover's
    /// camera (CameraCorner) is offered only while it says a battery. Cleared with the session.
    @Published var macBattery: MacBattery?
    /// How many stops this session's Mac's Desktop has and which it shows, or comes back to, from 1 (the
    /// main display), with their names (`WindowList.desktopDisplays`, `desktopDisplay`,
    /// `desktopDisplayNames`; DesktopDisplays): the Desktop button's "Desktop 2", its dots, VoiceOver's
    /// "Display 2 of 3, DELL U2723QE" and its tap's kind 47. Nil from a Mac before them, with one stop and
    /// while the Mac is locked. Cleared with the session.
    @Published var hostDesktopDisplays: Int?
    @Published var hostDesktopDisplay: Int?
    @Published var hostDesktopDisplayNames: [String]?
    /// Which of those stops is the Mac's Virtual Desktop, from 1 (`WindowList.desktopVirtual`, phase 2b): the button shows
    /// `rectangle.dashed` over "Virtual" on it, and VoiceOver "Virtual Desktop, 3 of 3". Nil from a Mac before it, with its
    /// switch off, or one stop. Cleared with the session.
    @Published var hostDesktopVirtual: Int?
    /// Whether the Desktop button takes the Mac back from an app in its full screen now (`WindowList.desktopReturns`).
    @Published var hostDesktopReturns = false
    /// This device's own step (kind 47) waits for the Mac's list that shows where it landed, which VoiceOver
    /// then says ("Display 2 of 3, DELL U2723QE"): the stop shown when the tap went out, and when. Another
    /// device's step moves this button unannounced.
    private var desktopStepSentFrom: (stop: Int?, at: Date)?
    /// This device's own step kept on the Desktop button (DesktopDisplays.StepHold) until the Mac's list shows the
    /// stop asked for or `stepHoldSeconds` pass: the button never says another stop in between (a Virtual Desktop
    /// being made). Published, so the button redraws when it is kept and when it is let go.
    @Published private var desktopStepHold: DesktopDisplays.StepHold?
    private var desktopStepHoldAt = Date.distantPast
    private var desktopStepHoldEnd: DispatchWorkItem?
    /// The clipboard (kind 32, StreamClient+Clipboard, docs/clipboard-plan.md): what this session's
    /// Mac takes and sends (`WindowList.clipboard`, 1 for text), nil from a Mac before it or with Share
    /// clipboard with devices off. Cleared with the session.
    @Published var hostClipboard: Int?
    // This device's microphone as Sill Microphone (StreamClient+Microphone, docs/microphone-plan.md). Main thread.
    /// The window list's `microphone`: generation 1 or more, 0, or nil (an older Mac, the CLI, a locked Mac).
    @Published var hostMicrophone: Int?
    /// This connection's kind 16 `microphone`, kept across a move's hand-over until the new connection says.
    @Published var micState: MicrophoneState?
    /// The offers and ends this connection has sent (MicrophonePolicy.DeviceLink).
    var micDeviceLink = MicrophonePolicy.DeviceLink()
    /// MicrophoneHub's word: this window is the one, or another of Sill's windows sends the microphone.
    var micChosen = true
    @Published var micOtherWindow = false
    /// What keeps the microphone from recording though the Mac wants it: a call, or a voice engine that would not start
    /// (DeviceMicrophone.Hold), and when it is tried again.
    @Published var micHold = DeviceMicrophone.Hold()
    /// How often the Mac's word started the recording lately (DeviceMicrophone.Starts). Main thread.
    var micStarts = DeviceMicrophone.Starts()
    /// The next look at a call whose end iOS may never say (DeviceMicrophone.Hold.lookEvery).
    var micLookWork: DispatchWorkItem?
    /// The microphone is to record and send now (`startMicrophone`), and its engine runs, so it does.
    @Published var micRecording = false
    @Published var micRuns = false
    /// When it last stopped after it ran (systemUptime): the device's auto-lock counts from it (DeviceMicrophone.lastUse).
    var micStoppedAt: Double?
    var micCapture: MicrophoneCapture?
    /// Share Camera (kind 46, StreamClient+Camera, docs/camera-plan.md): what this session's Mac takes of the
    /// device's camera (`WindowList.camera`: 1 generation 1, 0 its switch off or Sill Camera not ready; nil from
    /// a Mac before it, the CLI, a locked Mac), this connection's word on it (kind 16's `camera`), and what the
    /// views read of it. Cleared with the session.
    @Published var hostCamera: Int?
    @Published var cameraState: CameraState?
    @Published var cameraLook = CameraLook()
    /// The camera's session state and the stream's runner (StreamClient+Camera). Main thread.
    var cameraSession = CameraSessionState()
    var cameraPipeline: DeviceCamera?
    /// Files and photos (StreamClient+Files, docs/files-plan.md): what this session's Mac does with files
    /// (`WindowList.files`: 0 its switch off, 1 it takes them from a paired device, 2 it also gives them),
    /// nil from a Mac before it, from the CLI's plain door and while the Mac is locked. Cleared with the
    /// session.
    @Published var hostFiles: Int?
    /// The Sill Folder (StreamClient+Files, docs/files-sync-plan.md): the Mac's word (`WindowList.sync`: 1 its Sync the
    /// Sill Folder with Devices on, 0 off), nil from a Mac before it, the CLI's plain door and a locked Mac; and this
    /// device's side of it as the Files rows show it. Cleared with the session.
    @Published var hostSync: Int?
    @Published var syncStatus = DeviceFiles.SyncStatus()
    /// What the folder's sync did, as the chip says it (SyncNotices, docs/files-sync-plan.md §12): the notice that shows
    /// now, nil for none; what waits, gathered; and the timer that looks at it again. Main thread.
    @Published var syncNotice: SyncNotices.Notice?
    var syncBoard = SyncNotices.Board()
    var syncBoardLook: DispatchWorkItem?
    /// The notice whose chip is on the screen, and the last one VoiceOver was told.
    var syncNoticeOnScreen: Int?
    var syncNoticeSpoken: Int?
    #if DEBUG
    /// The harness's (`-SillSyncNotice`): its notice stays, whatever the board says.
    var syncNoticeHeld = false
    #endif
    /// This device's transfer to the Mac as the chip and the Files rows show it (DeviceFiles), kept for
    /// `DeviceFilesCopy.resultLifetime` after it ends.
    @Published var fileOut: OutgoingFiles?
    /// A transfer from the Mac to this device (or this device's Get Files waiting for the Mac's panel), as the chip
    /// and the rows show it, kept for `DeviceFilesCopy.incomingResultLifetime` after it ends.
    @Published var fileIn: IncomingFiles?
    /// What Save to Photos did with the last transfer from the Mac, on the chip until it goes.
    @Published var photosResult: DeviceFilesCopy.PhotosResult?
    var fileInExpiry: DispatchWorkItem?
    /// What the notice's Preview or Open asks to put over the stream, until FilesOverStream takes it; and whether one is up,
    /// while which the notice waits and a hardware keyboard's keys stay from the Mac.
    @Published var filesAsk: FilesAsk?
    @Published var filesUp = false
    /// A file shared into Sill from another app, waiting for the person's Send (StreamClient+Files).
    @Published var filesShared: FilesShared?
    var fileOutExpiry: DispatchWorkItem?
    var filesSharedExpiry: DispatchWorkItem?
    /// Files on their way after Sill has left (StreamClient+LiveActivities): iOS's own task and card for them, which transfers it
    /// was last asked for, the one from the Mac the person accepted, and photos that wait for the unlock to be saved.
    private(set) lazy var continuedFiles: ContinuedTransfer = {
        let c = ContinuedTransfer()
        c.onStopped = { [weak self] in self?.continuedFilesStopped() }
        c.onChange = { [weak self] in
            LiveActivityKeeper.shared.look()        // the way back's card gives way to iOS's own
            self?.liveKeepChanged()
        }
        return c
    }()
    var continuedAskedFor: String?
    var fileInAccepted: Int?
    var photosSaveOwed = false
    /// This window's microphone has Sill's Live Activity (LiveActivityKeeper).
    var liveCard = false
    /// The Mac's sound goes on with it (`liveSoundChanged`).
    var liveSound = false
    /// Until when iOS lets this session wait in the background (`backgroundGrace`).
    private(set) var liveUntil: Date?
    /// What `liveKeeps` said last (`liveKeepChanged`).
    private var liveKept = false
    /// While a transfer runs: the background task that lets it go on for a while after Sill leaves the screen.
    var filesBackgroundTask: UIBackgroundTaskIdentifier = .invalid
    /// Bumped by the chip's Cancel while the Photos picker's items still load (`showFilesLocally`): the send
    /// they would lead to is dropped.
    var filesLocalToken = 0
    /// When this session's transfer last moved (systemUptime): the device's auto-lock stays off meanwhile
    /// (DeviceIdlePolicy.Uses.transfer).
    var lastFileProgressAt: Double?
    /// The device's sender, on this client's link (DeviceFiles): made in init on the main thread.
    private(set) lazy var deviceFiles: DeviceFiles = {
        let files = DeviceFiles(link: link)
        files.onSnapshot = { [weak self] s in DispatchQueue.main.async { self?.fileSnapshot(s) } }
        files.onDropped = { [weak self] in DispatchQueue.main.async { self?.filesDropped() } }
        files.onIncoming = { [weak self] s in DispatchQueue.main.async { self?.incomingSnapshot(s) } }
        files.onSync = { [weak self] s in DispatchQueue.main.async { if self?.syncStatus != s { self?.syncStatus = s } } }
        files.onSyncEvents = { [weak self] e in DispatchQueue.main.async { self?.tellSyncBoard { $0.add(e, now: $1) } } }
        files.onSyncMoving = { [weak self] m in DispatchQueue.main.async { self?.tellSyncBoard { $0.move(m, now: $1) } } }
        files.onSyncSettled = { [weak self] in DispatchQueue.main.async { self?.tellSyncBoard { $0.settled(now: $1) } } }
        return files
    }()
    /// Why this session's Mac shows nothing of itself (`WindowList.locked`, `offConsole`;
    /// docs/locked-mac-plan.md): its screen is locked, or it is switched to another user. Its lists have no
    /// windows then, it streams a black placeholder, and the Apps drawer and the Settings panel's header
    /// say why where the windows would be (`LockedMac.line`). Nil from a Mac before it. Cleared with the
    /// session.
    @Published var lockWhy: LockedMac.Why?
    var macLocked: Bool { lockWhy != nil }
    /// The Mac is off console and shows this session anyway, its user's switch on (`WindowList.offConsoleView`,
    /// LockedMac.view; docs/off-console-plan.md): the picture is live and not the Mac's screen, nothing typed
    /// here reaches it, and the stream, the drawer and the Settings panel say so (`LockedMac.viewLine`). With
    /// `lockWhy` `.otherUser`. Cleared with the session.
    @Published var lockView = false
    /// The Mac's lock screen streams from Sill's own display with no real screen working (`WindowList.lockOnSills`,
    /// LockedMac.blind): its password field may not show, and a paired device says it can be typed anyway
    /// (`LockedMac.blindLine`). Cleared with the session.
    @Published var lockBlind = false
    /// What covers the stream (`LockedMac.Shade`): the Mac locked, then "Unlocking…" until the first
    /// keyframe after the unlock (`unlockingTimeout` at most). The picture under it was cleared at the
    /// lock (`HEVCDisplayView.blank`), so the last frame from before the lock never shows. Cleared with
    /// the session. While one shows the picture is not offered to Picture in Picture (#291).
    @Published var lockShade: LockedMac.Shade? {
        didSet {
            if (lockShade == nil) != (oldValue == nil) { PictureInPictureHub.shared.update() }
            if lockShade != oldValue { pictureInPicture.syncPresentation() }
        }
    }
    /// "Unlocking…"'s timeout.
    private var lockShadeExpiry: DispatchWorkItem?
    /// The chip "Paste on ‹Mac›" is offered (ClipboardPolicy.chipLook) until it is used, dismissed or
    /// its time is up; the stream screen hides it while something is open over the stream.
    @Published var clipboardChip = false
    /// "Sent to ‹Mac›’s clipboard…" or "Too long to send…", for a moment after a Paste.
    @Published var clipboardNote: ClipboardNote?
    /// The stream's recording on this device (#284, docs/recording-plan.md; StreamClient+Recording): its phase and
    /// the light's numbers, and the note after it (its own, never the clipboard's). Main thread.
    @Published var recording = RecordingStatus() {
        didSet { if recording.phase != oldValue.phase { updateTakes() } }
    }
    @Published var recordingNote: RecordingNote?
    /// The recording's recorder, from "1" until its stop; its endings' observers; what its count and its
    /// "Starting…" scheduled (cancelled by a newer generation). Main thread.
    var recorder: StreamRecorder?
    var recordingObservers: [NSObjectProtocol] = []
    var recordingGeneration = 0
    var recordingStart = RecordingStart()
    var recordingNoteExpiry: DispatchWorkItem?
    /// When the last recording ended (systemUptime): the device's auto-lock counts from it (DeviceIdlePolicy).
    var recordingEndedAt: TimeInterval?
    /// When anybody on this connection last asked the Mac for a keyframe (kind 44: the picture's recovery,
    /// Disconnect's fresh picture, the recording), systemUptime: the recording keeps the Mac's second from it
    /// (RecordingPolicy.keyframeAsk). Main thread.
    var lastKeyframeAskAt: TimeInterval?
    /// This connection sent its subscription and no stop since (ClipboardPolicy.deviceSubscription), and
    /// what the last one said of images (Include Images, `{"accepts":2}` or `{}`).
    var clipboardSubscribed = false
    var clipboardSubscribedImages = false
    /// When Sill last became active: a session that starts soon after gets the chip's look too.
    var clipboardActivatedAt: TimeInterval?
    /// What this device sent last, and its clipboard's change count right after: the Mac's echo of it
    /// is not written again (ClipboardPolicy.deviceWrites).
    var clipboardSent: ClipboardPolicy.Sent?
    var clipboardChipExpiry: DispatchWorkItem?
    var clipboardNoteExpiry: DispatchWorkItem?
    /// The chip is on screen (StreamScreen: nothing open over the stream, no note in its place), its time
    /// on screen so far, since when that counts, and whether VoiceOver was told it came; Sill is active
    /// (ClipboardPolicy.chipCounts: its 20 s run only while all say so, and VoiceOver is off).
    var clipboardChipOnScreen = false
    var clipboardChipShownFor: TimeInterval = 0
    var clipboardChipCountingSince: TimeInterval?
    var clipboardChipAnnounced = false
    /// The change count the chip was offered for, and the last one's with its time on screen when Sill left or the
    /// session ended (StreamClient+Clipboard, `settleClipboardChip`).
    var clipboardChipChange: Int?
    var clipboardChipSpent: (changeCount: Int, shownFor: Double)?
    var clipboardAppActive = UIApplication.shared.applicationState == .active
    /// A Paste waiting for the pong that says the Mac has read it (ClipboardPolicy.receiptLength), and
    /// its timeout (`receiptWait`).
    var clipboardReceipt: ClipboardReceipt?
    var clipboardReceiptExpiry: DispatchWorkItem?
    /// Whether the Mac takes an Apple Pencil as a pen (`WindowList.pencil`); nil from a Mac before it.
    @Published var hostPencil: Int?
    /// Whether the Mac makes game controllers of this device's (`WindowList.gamepads`; GamepadPolicy): nil from a
    /// Mac before 2026-12-15 and while it is locked, 0 with its switch off or a version that can't, 1 when it does.
    @Published var hostGamepads: Int? { didSet { if hostGamepads != oldValue { gamepadsChanged() } } }
    /// What the Mac says of native touch (`WindowList.nativeTouch`): nil from a Mac without it, 0 not now, 1 it can, 2 its
    /// touchscreen is there.
    @Published var hostNativeTouch: Int? { didSet { if hostNativeTouch != oldValue { nativeTouchChanged() } } }
    /// This session's Mac was told that this device's fingers are fingers (kind 57's `on`).
    private var nativeTouchAsked = false
    /// What the Mac makes of this device's controllers (kind 55 type 4): its reason, and each controller's player.
    @Published var padStatus: PadStatus?
    /// This device's controllers as Settings lists them (GamepadLink).
    @Published var padsSeen = GamepadPolicy.Seen()
    /// Sill's window is in front and active, for the controllers (GamepadPolicy.sends). Main thread.
    var gamepadActive = true { didSet { if gamepadActive != oldValue { gamepadsChanged(); nativeTouchChanged() } } }
    /// Something covers the stream (Settings, the tour, pairing, the drawer, the menus: StreamScreen's takers), for
    /// the controllers. Main thread.
    var gamepadCovered = false { didSet { if gamepadCovered != oldValue { gamepadsChanged() } } }
    /// This device's game controllers (kind 55, StreamClient+Gamepad): read and sent on their own queue.
    private(set) lazy var gamepads: GamepadLink = GamepadLink(
        send: { [weak self] data, taken in self?.link.sendPad(data, taken: taken) ?? false },
        onSeen: { [weak self] seen in DispatchQueue.main.async { self?.padsSeen = seen } },
        onUse: { [weak self] in DispatchQueue.main.async { self?.gamepadUsed() } },
        onReadings: { [weak self] lines in DispatchQueue.main.async { self?.padReadings.lines = lines } })
    /// The touch controller shows (GamepadPolicy.touchShown; TouchPadLayer). Main thread.
    @Published var touchPadShown = false
    /// The controllers' live readings, for Settings (GamepadLink.onReadings).
    let padReadings = PadReadings()

    /// A controller pressed or moved while its states go to the Mac: the person's use, for the tour's rule and the
    /// device's auto-lock hold, as `sendInput` counts it. Main thread.
    func gamepadUsed() {
        lastInputAt = ProcessInfo.processInfo.systemUptime
        lastPersonInputAt = lastInputAt
        DeviceIdleTimer.shared.used()
    }
    /// A receipt's ⌘V (paste right away: ClipboardPolicy.pastesOnReceipt) during its `pasteDelay`;
    /// the session's end cancels it.
    var clipboardPasteWork: DispatchWorkItem?
    /// This device's path (status, interfaces, cost), for "did it leave home since the loss".
    var pathSignature = ""
    var pathMonitor: NWPathMonitor?
    /// After a pairing: no session within 10 s leaves the Mac as a saved row.
    var afterPairingWatch: DispatchWorkItem?
    /// The secret of the code the scanner last started a pairing with: after that pairing failed,
    /// the scanner's own re-readings of the same code are ignored (StreamClient.scanned).
    var lastScannedSecret: Data?
    /// Counts pairings started and cancelled: the silent retry after a "busy" answer runs only if
    /// no other pairing started, and nobody cancelled, while it waited.
    var pairingAttempt = 0

    /// The session's connection, kept by `link`: read on `queue` (receive loop, sends) and written
    /// on main (connect, disconnect, loss, a move's hand-over), so it is locked there.
    var connection: NWConnection? {
        get { link.connection }
        set { link.connection = newValue }
    }
    /// Where every message to the Mac goes, in the order sent, also across a move's hand-over from
    /// the direct connection to the network one (SessionLink).
    private let link = SessionLink()
    /// The session's link, for the microphone's packets (StreamClient+Microphone: `sendMicrophone`).
    var sessionLink: SessionLink { link }
    let queue = DispatchQueue(label: "sill.net", qos: .userInteractive)
    private var lastParameterSets: ParameterSets?
    /// The last parameter sets as they came (kind 0's payload): the recording compares them. On `queue`.
    private var lastParameterSetsData: Data?
    /// Frames since the session's last keyframe, new parameter sets counting as one: a recording starts from
    /// that keyframe only when it is still the picture (RecordingPolicy.start). On `queue`.
    private var framesSinceKeyframe = 0
    /// The session's latest sound format (kind 43 type 1): a recorder's first. On `queue`.
    var lastAudioFormat: AudioFormat?
    /// The recorder that taps the stream from "1" until its stop (StreamClient+Recording), every frame before
    /// the display sees it. Set and cleared on `queue`.
    var recordingTap: StreamRecorder?
    /// The session's last keyframe with the parameter sets it came with (the Mac sends them before
    /// every keyframe): a saved Mac's tile picture, decoded when the session ends (KeyframePicture),
    /// since no snapshot of the screen can take the display layer's video on a device. One frame,
    /// replaced at each keyframe, dropped with the session (`tearDown`). On `queue`.
    private var lastKeyframe: (frame: Data, parameterSets: ParameterSets, stamp: Double, arrival: Double)?
    /// Disconnect waits for a keyframe (`freshPictureWait`'s token): the next to come is told to the
    /// main thread. On `queue`.
    private var keyframeWanted: Int?
    /// A locked Mac (docs/locked-mac-plan.md), on `queue`: the last window list said `locked` (the picture
    /// was cleared then), and, after a list that no longer does, the first keyframe ends the cover.
    private var lockListed = false
    /// The last list said another user has the console (the cover, and the picture cleared once).
    private var offConsoleListed = false
    private var unlockWaitsForKeyframe = false

    // Liveness, on `queue` (docs/remote-access-plan.md §7.6). The host answers every ping, so a
    // live connection never goes quiet for long; a dead path used to keep a frozen picture.
    /// When the last bytes came (CACurrentMediaTime): every header and every piece of a payload
    /// (MessageReader, at most 256 KB a read), so a session is live while any byte arrives.
    private var lastReceivedAt = 0.0
    /// The worst round trip of the last second that measured one, ms.
    private var worstRecentRttMs: Double?
    /// A remote connection's path stopped being viable at this time; nil while viable.
    private var unviableSince: Double?
    /// The current connection is a remote one (the viability rule applies).
    private var remoteOnQueue = false
    /// No byte for this long (or four times the worst recent round trip) is a lost connection.
    static let livenessFloor = 6.0
    /// A remote path that is not viable for this long is a lost connection.
    static let viabilityLimit = 3.0
    /// The automatic reconnect's dial of a row that is not ready this long after it started is let
    /// go, and the reconnect looks again (`connect(to:)`), as a connection waiting that long is.
    static let reconnectDialWait = 5.0

    // Measurement, all of it on `queue`: the open window's frames, frame ages and round trips, and
    // the two timers. Dispatch timers on the queue that counts the frames rather than main run loop
    // timers, which stop while a scroll is tracked: the numbers froze, and the next tick then
    // counted several seconds of frames as one ("222 fps").
    private var frameCounter = 0
    /// Stats for Nerds: the second's picture bytes and keyframes, and every byte of the session (counters only).
    private var videoBytesCounter = 0
    private var keyframeCounter = 0
    private var receivedBytes: Int64 = 0
    private var frameAgeSamples: [Double] = []   // ms, one per frame
    private var rttSamples: [Double] = []        // ms, one per pong
    /// A running Connection Test's ear on this queue; nil at every other time. On `queue`.
    private var testProbe: ConnectionProbe?
    func setTestProbe(_ probe: ConnectionProbe?) { queue.async { self.testProbe = probe } }
    /// One of a Connection Test's own pings: kind 10 as `sendPing`'s, counted by the test. Any thread.
    func sendTestPing(on c: NWConnection, _ probe: ConnectionProbe) {
        queue.async {
            guard c === self.connection, c.state == .ready else { return }
            let sent = CACurrentMediaTime().bitPattern
            var v = sent.bigEndian
            probe.pinged(sent)
            let message = StreamMessage(kind: .ping, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                        payload: Swift.withUnsafeBytes(of: &v) { Data($0) })
            c.send(content: message.serialized(), completion: .contentProcessed { _ in })
        }
    }
    private var windowOpenedAt = 0.0             // CACurrentMediaTime
    private var windowTimer: DispatchSourceTimer?
    private var pingTimer: DispatchSourceTimer?
    /// Four pings per one-second window, so a report has a median and a max: a single sample either
    /// landed in a stall or did not, and said nothing about the rest of the second.
    private static let pingInterval = 0.25
    /// A day. A sample beyond it is a broken clock, and clamping keeps an infinity away from `Int()`.
    private static let sampleCeilingMs = 86_400_000.0

    // Pointer-move coalescing, all touched on `queue` only.
    private var movePace = FramePace.MovePace()   // 125 Hz ceiling; a Pencil can report at 120+ Hz
    private var pendingMove: (kind: StreamMessageKind, payload: Data)?   // a pointer move, or a Pencil's hover
    private var moveFlushScheduled = false

    /// DEBUG: saved Macs seeded for this run by `-Sill.savedMacs '<JSON>'`; nothing is written back.
    private(set) var savedMacsSeeded = false
    /// DEBUG: Mac groups seeded for this run by `-Sill.macGroups '<JSON>'`; nothing is written back.
    private(set) var macGroupsSeeded = false
    /// DEBUG: nicknames seeded for this run by `-Sill.macNicknames '<JSON>'`; nothing is written back.
    private(set) var macNicknamesSeeded = false

    /// This window's client let go: SwiftUI drops it with its window. The window's end has ended everything already
    /// (`windowGone`); this is for one that went without a word, so no connection and no search outlives it (#359).
    deinit {
        connection?.cancel()
        remoteDial?.cancel()
        pairingDial?.cancel()
        networkBrowser?.cancel()
        nearbyBrowser?.cancel()
        pathMonitor?.cancel()
        #if DEBUG
        print("window: its client is let go")
        #endif
    }

    init() {
        // The hello is built here, on the main thread: it reads UIDevice (the device's name), which
        // the network queue, where connections become ready and send it, must not be first to touch.
        _ = Self.helloBase
        linkMacKeys()
        AppIconNow.refresh()                // iOS's own word for the app icon, which the hello carries too
        #if DEBUG
        // The person's input alone (kinds 8, 28, 45 and 57): the viewport, the settings and the pings wait for nobody.
        link.onUnsent = { kind in if [8, 28, 45, 57].contains(kind) { UnsentInput.note(.noSession) } }
        // Read from the command line itself: the argument domain drops a value that starts like a
        // property list but is not one, and JSON's "[" is such a start.
        let arguments = CommandLine.arguments
        if let i = arguments.firstIndex(of: "-" + SavedMacs.defaultsKey), i + 1 < arguments.count {
            savedMacs = SavedMacs.decode(arguments[i + 1])
            savedMacsSeeded = true
        }
        if let i = arguments.firstIndex(of: "-" + ConnectionList.groupsKey), i + 1 < arguments.count {
            macGroups = ConnectionList.decodeGroups(arguments[i + 1])
            macGroupsSeeded = true
        }
        // `-Sill.macNicknames '{"HOMEPAIRING6":"Studio"}'` for this run alone, as the groups (nothing written back).
        if let i = arguments.firstIndex(of: "-" + MacTitles.nicknamesKey), i + 1 < arguments.count {
            macNicknames = MacTitles.decode(arguments[i + 1])
            macNicknamesSeeded = true
        }
        // A bracketed IPv6 address starts so too (`-SillConnect '[::1]:P'`): an address argument
        // the argument domain dropped goes into the registration domain (this run's memory, never
        // saved), where every reader of UserDefaults finds it. Its readers are this client's
        // methods, and statics first touched once it exists, so this runs before any of them.
        for key in ["SillConnect", "SillWiredTest", "SillPairAddress"] {
            guard UserDefaults.standard.object(forKey: key) == nil,
                  let i = arguments.firstIndex(of: "-" + key), i + 1 < arguments.count else { continue }
            UserDefaults.standard.register(defaults: [key: arguments[i + 1]])
        }
        #endif
        joinSavedLists()
        // Whether this screen shows HDR, for the hello; again as Sill comes back in front (another display, another screen of
        // the Duo's).
        HDRScreen.look()
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in HDRScreen.look() }
        // Picture Smoothing (PictureSmoothing): this device's level, as stored; and again whenever any window's
        // Settings changes it, since it is the device's, not one window's.
        let storedSmoothing = PictureSmoothing.stored(UserDefaults.standard.string(forKey: PictureSmoothing.defaultsKey))
        if storedSmoothing.usesOwnRenderer { setSmoothing(storedSmoothing) }
        NotificationCenter.default.addObserver(forName: PictureSmoothing.changed, object: nil, queue: .main) { [weak self] _ in
            self?.setSmoothing(PictureSmoothing.stored(UserDefaults.standard.string(forKey: PictureSmoothing.defaultsKey)))
        }
        syncPreviews(to: connectionStyle)
        // Back from the background: the pings stopped while the app was suspended, which is no loss;
        // and the browsers, whose connection to mDNSResponder iOS may have made defunct meanwhile, are
        // made again (`cameForward`, issue #69).
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.endBackgroundGrace(why: "Sill is back")
            self?.resetLiveness()
            self?.cameForward()
            self?.filesSeenAgain()
        }
        // And once the app is active, the network browser is looked at again (`becameActive`): the one made at
        // the return may have been made before Wi-Fi was back.
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.becameActive()
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.appInBackground = true
            self?.runningChanged()
            self?.beginBackgroundGrace()
        }
        // Sill's one Live Activity hears of every window (LiveActivityKeeper).
        LiveActivityKeeper.shared.add(self)
        // This window going out of sight, coming back and closing (StreamClient+Window).
        observeWindow()
        // The clipboard's chip looks when Sill becomes active (StreamClient+Clipboard).
        observeClipboardActivation()
        // Files and photos (StreamClient+Files): the sender exists before any connection reads a kind 49.
        _ = deviceFiles
        // Share Camera follows Sill's scene and the pairing scanner (StreamClient+Camera).
        observeCameraActivation()
        sound.setMuted(soundMuted)
        sound.onRouteMuted = { [weak self] in self?.headphonesOut() }
        // The picture's window going away and coming back (KeyframeRecovery).
        observePictureActivation()
        // A call pausing the microphone (StreamClient+Microphone).
        observeMicrophoneInterruptions()
        // Game Controller's and Touch Controller's switches, turned in another window (StreamClient+Gamepad).
        observeGamepadSwitches()
    }

    // MARK: - The picture's recovery

    /// Sill (or the picture's own window: each Sill window has its own client) going away and coming
    /// back. From init.
    private func observePictureActivation() {
        let center = NotificationCenter.default
        // A scene's notification counts only for this session's window (any, before it has one).
        let ours: (Notification) -> Bool = { [weak self] note in
            guard let scene = note.object as? UIScene, let own = self?.inlineWindowScene else { return true }
            return scene === own
        }
        for name in [UIApplication.didBecomeActiveNotification, UIScene.didActivateNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self, ours(note) else { return }
                // A layer iOS stopped meanwhile is flushed now: a still window sends no frame that
                // would show it. And an ask held back while away goes out.
                let view = self.displayView
                self.queue.async { view.checkLayer("as its window became active") }
                self.considerKeyframeAsk()
                // The person is at Sill again: the device's own pointer move and viewport held while Picture in
                // Picture showed the picture elsewhere go now (#291), once the scene reads its new state.
                DispatchQueue.main.async { self.pictureBackInSill() }
                self.gamepadActive = true            // game controllers send again (GamepadPolicy)
            }
        }
        for name in [UIApplication.willResignActiveNotification, UIScene.willDeactivateNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self, ours(note) else { return }
                self.keyframeRecovery.leftForeground()
                self.keyframeAskWork?.cancel(); self.keyframeAskWork = nil
                self.gamepadActive = false           // game controllers go neutral before Sill leaves (GamepadPolicy)
                self.tellWidgets()                   // what they show changed: drawn again, once
            }
        }
    }

    /// Whether the picture can be shown now: its window's scene is in the foreground and active (or,
    /// while it is in no window, Sill is active), or Picture in Picture shows it playing
    /// (PictureInPicturePolicy.pictureWatched, #291). Main thread.
    private var pictureActive: Bool {
        PictureInPicturePolicy.pictureWatched(sceneForegroundActive: sceneInFront, pip: pictureInPictureState)
    }

    /// This window's scene is in the foreground and active, or, while the picture is in no window, Sill is
    /// active. Main thread. Share Camera reads it too (StreamClient+Camera: the camera runs only in front).
    var sceneInFront: Bool {
        if let scene = inlineWindowScene { return scene.activationState == .foregroundActive }
        return UIApplication.shared.applicationState == .active
    }

    // MARK: - Picture in Picture (#291)

    /// This device's switch for Picture in Picture (the Settings panel's This iPad group;
    /// docs/picture-in-picture-plan.md): `PictureInPicturePolicy.defaultOn` (off) unless set. The device's
    /// own preference, never sent to the Mac; PictureInPictureHub reads it at each look.
    static let pictureInPictureKey = "Sill.pictureInPicture"
    static var pictureInPictureOn: Bool {
        // `bool(forKey:)`, not `as? Bool`: a launch argument's "1" is a string, which it reads as @AppStorage
        // does, so the switch and the rule always agree.
        let defaults = UserDefaults.standard
        return defaults.object(forKey: pictureInPictureKey) == nil ? PictureInPicturePolicy.defaultOn
            : defaults.bool(forKey: pictureInPictureKey)
    }

    /// This device's switch for Stay Connected in the Background (BackgroundStay): on unless turned off. Read as Sill
    /// goes to the background (`beginBackgroundGrace`); never sent to the Mac.
    static var keepInBackgroundOn: Bool { BackgroundStay.on(stored: UserDefaults.standard.object(forKey: BackgroundStay.key)) }

    /// This session, as Picture in Picture's offer reads it (PictureInPicturePolicy.qualifies). Main thread.
    var pictureInPictureSession: PictureInPicturePolicy.Session {
        PictureInPicturePolicy.Session(switchOn: Self.pictureInPictureOn, supported: PictureInPicture.supported,
                                       connected: connected, streaming: active != .none,
                                       pictureCame: videoSize != .zero, covered: lockShade != nil)
    }

    /// Picture in Picture's state changed (PictureInPicture): the picture frozen or not, the sound heard or
    /// not, what runs as in the foreground, the keyframe asks for a picture watched again or no longer, and
    /// the device's own pointer move held or let go (PictureInPicturePolicy). Main thread.
    func pictureInPictureChanged(from old: PictureInPicturePolicy.State, to new: PictureInPicturePolicy.State) {
        pictureInPictureState = new
        if old.active != new.active { routeSmoothing() }    // Picture Smoothing yields to it while it shows
        let frozen = PictureInPicturePolicy.frozen(new)
        let view = displayView
        queue.async { view.setFrozen(frozen) }
        sound.setPictureInPicture(new)
        runningChanged()
        let front = sceneInFront
        let watchedBefore = PictureInPicturePolicy.pictureWatched(sceneForegroundActive: front, pip: old)
        let watchedNow = PictureInPicturePolicy.pictureWatched(sceneForegroundActive: front, pip: new)
        if watchedNow, !watchedBefore {
            // Shown again, in the Picture in Picture window: a layer iOS interrupted as Sill left is flushed and
            // asked for (KeyframeRecovery), as when its window becomes active.
            queue.async { view.checkLayer("as Picture in Picture shows it") }
            considerKeyframeAsk()
        } else if watchedBefore, !watchedNow {
            // Seen nowhere now (paused, or stopped with Sill away): as when its window leaves the foreground.
            keyframeRecovery.leftForeground()
            keyframeAskWork?.cancel(); keyframeAskWork = nil
        }
        pictureBackInSill()
        endSessionIfAway(from: old, to: new)
        windowChanged()          // it keeps a window's session out of sight, for as long as it shows (#359)
        LiveActivityKeeper.shared.look()    // and is a way back of its own
    }

    /// Picture in Picture ended with Sill in the background (PictureInPicturePolicy.endsSession, #379): the
    /// session ends `endSettle` later (`endSessionInBackground`) if the rule still says so then and its
    /// connection is still this one, so a return that lands just after the stop (the window's return
    /// button) keeps it. Main thread.
    private func endSessionIfAway(from old: PictureInPicturePolicy.State, to new: PictureInPicturePolicy.State) {
        guard PictureInPicturePolicy.endsSession(from: old, to: new, appForeground: !appInBackground), !liveKeeps,
              connected, let c = connection else { return }
        #if DEBUG
        // Both looks on the console, so a device shows which order iOS used (the return button's stop before
        // or after Sill comes forward) and whether the second look kept a session.
        print("pip: Picture in Picture ended with Sill in the background: looked at again in \(PictureInPicturePolicy.endSettle) s")
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + PictureInPicturePolicy.endSettle) { [weak self] in
            guard let self else { return }
            guard self.connected, self.connection === c, !self.liveKeeps,
                  PictureInPicturePolicy.endsSession(from: old, to: self.pictureInPictureState, appForeground: !self.appInBackground)
            else {
                #if DEBUG
                let why = !self.connected || self.connection !== c ? "the session ended another way, or moved to another connection"
                    : !self.appInBackground ? "Sill is in front again: the session goes on"
                    : "Picture in Picture is on again: the session goes on"
                print("pip: Picture in Picture's end, looked at again: \(why)")
                #endif
                return
            }
            self.endSessionInBackground()
        }
    }

    /// What waited while the picture showed only in Picture in Picture goes, once it no longer does and
    /// Sill's window is in front: the device's own pointer move (`releaseOwedPointerMove`) and the last
    /// viewport the stream screen asked for (`viewportHeld`). Main thread.
    private func pictureBackInSill() {
        guard !shownOnlyInPictureInPicture, sceneInFront else { return }
        releaseOwedPointerMove()
        if let v = viewportHeld {
            viewportHeld = nil
            sendViewport(v)
        }
    }

    /// The picture shows only in Picture in Picture: it is there and its window is not in front
    /// (PictureInPicturePolicy.onlyInPictureInPicture). Nothing of the device's own goes to the Mac then,
    /// no viewport, and the Mac's copies are not written to this device's clipboard. Main thread.
    var shownOnlyInPictureInPicture: Bool {
        PictureInPicturePolicy.onlyInPictureInPicture(sceneForegroundActive: sceneInFront, pip: pictureInPictureState)
    }

    /// A viewport the stream screen asked for while the picture showed only in Picture in Picture
    /// (`sendViewport`): a layout iOS makes for its snapshots must not resize the Mac's window or restart its
    /// stream. Sent once Sill's window is in front again (`pictureBackInSill`); forgotten with the session.
    /// Main thread.
    var viewportHeld: Viewport?

    /// `appInForeground` from the app's background state and Picture in Picture (PictureInPicturePolicy.running).
    /// Main thread.
    private func runningChanged() {
        let running = PictureInPicturePolicy.running(appForeground: !appInBackground, pip: pictureInPictureState)
        guard running != appInForeground else { return }
        appInForeground = running
        // Nobody sees the picture once Sill has been away for a moment with nothing keeping it running: the Mac stops
        // sending it (`updateTakes`), and sends a full frame as soon as someone does again.
        leaveWork?.cancel(); leaveWork = nil
        if running {
            leftSill = false
            updateTakes()
        } else {
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.appInForeground else { return }
                self.leftSill = true
                self.updateTakes()
            }
            leaveWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + BackgroundStay.settle, execute: work)
        }
        #if DEBUG
        if appInBackground, Self.pictureInPictureOn {
            print("pip: Sill " + (running ? "runs as in the foreground: Picture in Picture keeps it running" : "is in the background"))
        }
        #endif
    }

    /// Sill went to the background with a session: the time iOS grants is asked for (`backgroundGrace`).
    /// None while the device's switch is off (`keepInBackgroundOn`), none without a session,
    /// none while Picture in Picture (`appInForeground`) or something with a Live Activity (`liveKeeps`) keeps Sill
    /// running anyway.
    /// `forCall`: a call has the microphone, whose card says so: asked for whatever the switch says.
    private func beginBackgroundGrace(forCall: Bool = false) {
        guard BackgroundStay.asks(switchOn: Self.keepInBackgroundOn || forCall, connected: connected, runsAnyway: appInForeground || liveKeeps,
                                  asked: backgroundGrace != .invalid) else { return }
        backgroundGrace = UIApplication.shared.beginBackgroundTask(withName: "Keep the Mac's session") { [weak self] in
            // iOS's time is up: the session ends cleanly now, rather than the Mac seeing a silent device
            // later, and its reconnect starts as Sill comes back. Called on the main thread.
            guard let self else { return }
            #if DEBUG
            print("background: iOS's time is up; the session ends and reconnects when Sill is back")
            #endif
            if !self.appInForeground, !self.liveKeeps { self.endSessionInBackground() }
            // Its card's last word first: iOS puts Sill to sleep as soon as the time is given back.
            let task = self.backgroundGrace
            LiveActivityKeeper.shared.afterWords { [weak self] in
                guard let self, self.backgroundGrace == task else { return }
                self.endBackgroundGrace(why: "iOS's time is up")
            }
        }
        liveUntil = backgroundGrace == .invalid ? nil
            : LiveActivities.until(remaining: UIApplication.shared.backgroundTimeRemaining, now: Date())
        LiveActivityKeeper.shared.look()
        #if DEBUG
        print("background: Sill left with a session; iOS gives it \(backgroundGrace == .invalid ? "no" : "its") time to keep it")
        #endif
    }

    /// What keeps the session away from the screen began or ended (`liveKeeps`). Ended with Sill away: iOS's time is asked for
    /// now, as when Sill leaves; without Stay Connected in the Background the session ends, once the transfer's last word is out.
    func liveKeepChanged() {
        guard liveKeeps != liveKept else { return }
        liveKept = liveKeeps
        guard appInBackground, !appInForeground else { return }
        if liveKept { endBackgroundGrace(why: "a Live Activity keeps Sill running"); return }
        guard connected else { return }
        let forCall = liveMicrophone == .paused && LiveActivityKeeper.shared.goesOn(self)
        if Self.keepInBackgroundOn || forCall { beginBackgroundGrace(forCall: forCall); return }
        var task = UIBackgroundTaskIdentifier.invalid, over = false
        let end = { [weak self] in
            guard !over else { return }
            over = true
            if let self, self.appInBackground, !self.appInForeground, !self.liveKeeps { self.endSessionInBackground() }
            if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
        }
        task = UIApplication.shared.beginBackgroundTask(withName: "End the Mac's session", expirationHandler: end)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.lastWord, execute: end)
    }
    private static let lastWord = 1.0

    private func endBackgroundGrace(why: String) {
        guard backgroundGrace != .invalid else { return }
        #if DEBUG
        print("background: the session's time in the background ends (\(why))")
        #endif
        UIApplication.shared.endBackgroundTask(backgroundGrace)
        backgroundGrace = .invalid
        liveUntil = nil
    }

    /// The device's own input waits: the tour shows, or the picture shows only in Picture in Picture
    /// (`shownOnlyInPictureInPicture`). Main thread.
    private var deviceInputHeld: Bool { inputPaused || shownOnlyInPictureInPicture }

    /// Asks the Mac for one keyframe (kind 44) when KeyframeRecovery says one is owed and due, and looks
    /// again when an ask the spacing holds back is due, or when the keyframe of an ask that is out is
    /// overdue (`answerWait`: 4 s, or four of the worst round trips), so it can ask again. Never a pick
    /// of the source again, which would restart every device's stream and, in regular mode, raise the
    /// window on the Mac. A Mac from before kind 44 skips every ask, and the picture waits for the
    /// stream's next keyframe, as it did. Main thread.
    private func considerKeyframeAsk() {
        keyframeAskWork?.cancel(); keyframeAskWork = nil
        let now = ProcessInfo.processInfo.systemUptime
        let wait = KeyframeRecovery.answerWait(worstRttMs: lastRttMaxMs)
        let wasOut = keyframeRecovery.asked
        let decision = keyframeRecovery.consider(now: now, active: pictureActive, streaming: active != .none, wait: wait)
        #if DEBUG
        // An ask that was out and is owed again (it goes now, or waits for the spacing): no keyframe came.
        var unanswered = false
        if wasOut { switch decision { case .askNow, .askAt: unanswered = true; case .nothing, .keyframeDue: break } }
        let why = unanswered ? "no keyframe \(String(format: "%.1f", wait)) s after the last ask" : "the picture was interrupted"
        #endif
        switch decision {
        case .nothing:
            break
        case .askNow:
            sendKeyframeRequest()
            lookAtKeyframeRecovery(at: now + wait, from: now)
            #if DEBUG
            print("keyframe: \(why); asked the Mac for a keyframe (spacing \(Int(keyframeRecovery.spacingNow)) s)")
            #endif
        case .askAt(let at):
            lookAtKeyframeRecovery(at: at, from: now)
            #if DEBUG
            print("keyframe: \(why); the ask waits \(String(format: "%.1f", at - now)) s for the spacing")
            #endif
        case .keyframeDue(let at):
            lookAtKeyframeRecovery(at: at, from: now)
        }
    }

    /// `considerKeyframeAsk` again at `at` (uptime seconds). Main thread.
    private func lookAtKeyframeRecovery(at: TimeInterval, from now: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in self?.considerKeyframeAsk() }
        keyframeAskWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, at - now), execute: work)
    }

    /// Kind 44, noted as this connection's last ask (`lastKeyframeAskAt`) for the recording's spacing: the Mac
    /// takes one a second and drops the rest. Main thread.
    func sendKeyframeRequest() {
        send(.keyframeRequest, payload: Data())
        keyframeAsks += 1
        lastKeyframeAskAt = ProcessInfo.processInfo.systemUptime
    }

    /// While the picture recovery's ask is out and its interruption open: when its keyframe stops being due (its
    /// ask plus `answerWait`), so a recording's ask waits for it (RecordingPolicy.keyframeAsk); nil otherwise.
    /// Main thread.
    var recoveryAskDueUntil: TimeInterval? {
        guard keyframeRecovery.open, keyframeRecovery.asked, let last = keyframeRecovery.lastAsk else { return nil }
        return last + KeyframeRecovery.answerWait(worstRttMs: lastRttMaxMs)
    }

    /// The recovery's last ask (systemUptime), which an awaited recording ask counts from. Main thread.
    var recoveryLastAsk: TimeInterval? { keyframeRecovery.lastAsk }

    /// How long an ask waits for its keyframe on this link (KeyframeRecovery.answerWait). Main thread.
    var keyframeAnswerWait: TimeInterval { KeyframeRecovery.answerWait(worstRttMs: lastRttMaxMs) }

    /// "1": `rec` taps the stream from here on, the session's newest parameter sets, last keyframe and sound
    /// format first. On `queue`.
    func installRecordingTap(_ rec: StreamRecorder) {
        rec.begin(sets: lastParameterSetsData, lastKeyframe: keptKeyframe(), audioFormat: lastAudioFormat)
        recordingTap = rec
    }

    /// The light, now: where the movie starts (StreamRecorder.light). On `queue`.
    func recordingLight(_ rec: StreamRecorder) -> RecordingPolicy.StartPoint {
        rec.light(arrival: CACurrentMediaTime(), lastKeyframe: keptKeyframe(), framesSinceKeyframe: framesSinceKeyframe)
    }

    /// The session's last keyframe as the recorder takes it. On `queue`.
    private func keptKeyframe() -> StreamRecorder.Frame? {
        lastKeyframe.map { StreamRecorder.Frame(id: -1, data: $0.frame, stamp: $0.stamp, arrival: $0.arrival, isKeyframe: true) }
    }

    /// Starts the network browser, once; from then on it is only made again (`rebuildBrowser`). The
    /// nearby one follows the policy (`updateDiscovery`). Not while a new person's setup holds it (SetupMemory): the first
    /// browser is what makes iOS ask for the local network. ContentView calls again as the setup lets go.
    func startBrowsing() {
        guard !browsing, !SetupMemory.shared.holdsSearch else { return }
        browsing = true
        searchingSince = ProcessInfo.processInfo.systemUptime
        startPathMonitor()
        makeBrowser(.network)
        discoveryChanged()
    }

    /// Makes `kind`'s browser and starts it. The network one never peer-to-peer: includePeerToPeer stays
    /// at its default, false. A peer-to-peer browse makes the kernel bring AWDL up, which takes the radio
    /// off its Wi-Fi channel up to ~100 ms twice a second (CLAUDE.md, trackpad stutter), and on a shared
    /// network AWDL carries nothing of Sill's. Direct Wireless Connection is the Mac's opt-in for that
    /// route: the nearby browser, for a Mac whose Direct Wireless Connection is on and that shares no
    /// network with this device, started and stopped by `updateDiscovery` only. Each browser's results
    /// and state reach main, and only while it is still that kind's browser. Main thread.
    private func makeBrowser(_ kind: BrowserKind) {
        let params = NWParameters()
        if kind == .nearby { params.includePeerToPeer = true }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: params)
        let key = browserKey(kind)
        browsersMade += 1
        let number = browsersMade
        browser.browseResultsChangedHandler = { [weak self, weak browser] results, _ in
            DispatchQueue.main.async {
                guard let self, let browser, self[keyPath: key] === browser else { return }
                self[keyPath: self.lifeKey(kind)].fresh = results.map { Listing(result: $0, browser: number) }
                self.showResults(kind)
            }
        }
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            DispatchQueue.main.async {
                guard let self, let browser, self[keyPath: key] === browser else { return }
                self.browserChanged(kind, state)
            }
        }
        self[keyPath: lifeKey(kind)].startedAt = ProcessInfo.processInfo.systemUptime
        self[keyPath: lifeKey(kind)].ready = false
        self[keyPath: lifeKey(kind)].waitingSince = nil
        self[keyPath: lifeKey(kind)].waitWork?.cancel()
        self[keyPath: lifeKey(kind)].waitWork = nil
        browser.start(queue: queue)
        self[keyPath: key] = browser
        #if DEBUG
        self[keyPath: lifeKey(kind)].made += 1
        if kind == .network, self[keyPath: lifeKey(kind)].made <= Self.browserFailCount {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self, weak browser] in
                guard let self, let browser, self.networkBrowser === browser else { return }
                print("browser: -SillBrowserFail: the network browser reported failed (-65569), as a suspended app's is")
                self.browserChanged(.network, .failed(.dns(DNSServiceErrorType(kDNSServiceErr_DefunctConnection))))
            }
        } else if kind == .network, self[keyPath: lifeKey(kind)].made <= Self.browserFailCount + Self.browserWaitCount {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self, weak browser] in
                guard let self, let browser, self.networkBrowser === browser else { return }
                print("browser: -SillBrowserWait: the network browser reported waiting (ENETDOWN), as one made before Wi-Fi is back might be")
                self.browserChanged(.network, .waiting(.posix(.ENETDOWN)))
            }
        }
        #endif
    }

    private func browserKey(_ kind: BrowserKind) -> ReferenceWritableKeyPath<StreamClient, NWBrowser?> {
        kind == .network ? \.networkBrowser : \.nearbyBrowser
    }
    private func lifeKey(_ kind: BrowserKind) -> ReferenceWritableKeyPath<StreamClient, BrowserLife> {
        kind == .network ? \.networkLife : \.nearbyLife
    }
    private func resultsKey(_ kind: BrowserKind) -> ReferenceWritableKeyPath<StreamClient, [Listing]> {
        kind == .network ? \.networkResults : \.nearbyResults
    }

    /// What `kind`'s rows are read from now (DiscoveryPolicy.browserResults), and the look that follows
    /// (`discoveryChanged`): its browser's own results, with those of the one it replaced beside them
    /// while it settles. Main thread.
    private func showResults(_ kind: BrowserKind) {
        let key = lifeKey(kind)
        let now = ProcessInfo.processInfo.systemUptime
        let life = self[keyPath: key]
        self[keyPath: resultsKey(kind)] = DiscoveryPolicy.browserResults(kept: life.kept, fresh: life.fresh, name: { Self.serviceName(of: $0.result) },
                                                                         settleEnds: life.settleEnds, now: now)
        if let ends = life.settleEnds, now >= ends {
            self[keyPath: key].kept = []
            self[keyPath: key].settleEnds = nil
            #if DEBUG
            print("browser: the new \(kind.rawValue) browser has settled: \(life.fresh.map { Self.serviceName(of: $0.result) }.sorted())")
            #endif
        }
        discoveryChanged()
    }

    /// Back from the background (issue #69): the network browser is made again, and the nearby one if it runs
    /// (DiscoveryPolicy.rebuildBrowser: iOS may have made their connection to mDNSResponder defunct while the
    /// app was suspended, and said nothing yet), and the automatic reconnect's count of dials starts again:
    /// the person is back, so a listed row is dialled at once. Only after the app was seen going to the
    /// background with nothing keeping it running: a stay that Picture in Picture covered throughout is none
    /// (`appInForeground` stayed true, #291). Main thread.
    private func cameForward() {
        let wasInBackground = !appInForeground
        appInBackground = false
        runningChanged()
        // Not for a window still out of sight behind another (#359): its own return does (`windowSeen`).
        if windowPlace == .shown { resumeHeldReconnect() }
        guard browsing, wasInBackground else { return }
        rebuildIfDue(.network, cameForward: true)
        if nearbyBrowser != nil { rebuildIfDue(.nearby, cameForward: true) }
        if var r = reconnect {
            r.rowDials = 0
            r.lastRowDialAt = nil
            reconnect = r
        }
        discoveryChanged()
    }

    /// A session that ended while nobody could see it (`endSessionInBackground`: Picture in Picture ended with Sill in
    /// the background, #379, or its window stayed out of sight, #359): its reconnect starts now, as for a loss seen now, as
    /// a session the Mac dropped while iOS had Sill suspended is seen on the return. Main thread.
    func resumeHeldReconnect() {
        guard var r = reconnectAtReturn else { return }
        reconnectAtReturn = nil
        guard !connected, reconnect == nil else { return }
        r.lostAt = ProcessInfo.processInfo.systemUptime
        r.pathAtLoss = pathSignature
        reconnect = r
        scheduleReconnectRetry()
        #if DEBUG
        print("window: seen again: the reconnect of the session that ended out of sight starts")
        #endif
    }

    /// A browser's state. A failed one, of either kind, is made again after DiscoveryPolicy's back-off
    /// (`browserFailed`). The network browser's Local Network rule: access denied shows as waiting with
    /// PolicyDenied (TN3179), at launch or after Don't Allow, and every Bonjour browse is refused then,
    /// the nearby one too: the status says what to do instead of the hint, whose advice about the
    /// network would be wrong. The browser becomes ready once Settings allows it. Main thread.
    private func browserChanged(_ kind: BrowserKind, _ state: NWBrowser.State) {
        if case .failed(let e) = state {
            browserFailed(kind, e)
            return
        }
        guard kind == .network else { return }
        switch state {
        case .waiting(let e):
            guard case .dns(let code) = e, code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) else {
                browserWaiting(kind, e)   // any other wait: made again if it lasts (DiscoveryPolicy.waitingBrowserFails)
                return
            }
            browserStoppedWaiting(kind)   // Local Network's denial is the status's, never a failure
            guard !localNetworkDenied else { return }
            localNetworkDenied = true
            updateDiscovery()
        case .ready:
            browserStoppedWaiting(kind)
            networkLife.ready = true
            guard localNetworkDenied else { return }
            localNetworkDenied = false
            searchingSince = ProcessInfo.processInfo.systemUptime   // no hint before the network answers
            updateDiscovery()
        default:
            break
        }
    }

    /// `kind`'s browser waits with `error` (anything but Local Network's PolicyDenied): from the first such
    /// word, DiscoveryPolicy.browserWaitLimit in the foreground, or the app becoming active, makes it count as
    /// failed (`lookAtWaitingBrowser`). Main thread.
    private func browserWaiting(_ kind: BrowserKind, _ error: NWError) {
        let key = lifeKey(kind)
        self[keyPath: key].waitError = error
        guard self[keyPath: key].waitingSince == nil else { return }
        self[keyPath: key].waitingSince = ProcessInfo.processInfo.systemUptime
        #if DEBUG
        print("browser: the \(kind.rawValue) browser waits (\(error)); made again if it still waits in "
              + "\(Int(DiscoveryPolicy.browserWaitLimit)) s" + (appInForeground ? "" : " in the foreground"))
        #endif
        lookAtWaitingBrowser(kind, becameActive: false)
    }

    /// `kind`'s browser no longer waits (ready, or Local Network's denial). Main thread.
    private func browserStoppedWaiting(_ kind: BrowserKind) {
        let key = lifeKey(kind)
        self[keyPath: key].waitingSince = nil
        self[keyPath: key].waitWork?.cancel()
        self[keyPath: key].waitWork = nil
    }

    /// A waiting browser counts as failed when DiscoveryPolicy.waitingBrowserFails says so, and is made
    /// again as a failed one is (`browserFailed`: its count of failures and back-off); else looked at again
    /// when it says. Main thread.
    private func lookAtWaitingBrowser(_ kind: BrowserKind, becameActive: Bool) {
        let key = lifeKey(kind)
        self[keyPath: key].waitWork?.cancel()
        self[keyPath: key].waitWork = nil
        let now = ProcessInfo.processInfo.systemUptime
        let life = self[keyPath: key]
        let due = DiscoveryPolicy.waitingBrowserFails(waitingSince: life.waitingSince, foreground: appInForeground,
                                                      becameActive: becameActive, now: now)
        if due.fails {
            self[keyPath: key].waitingSince = nil
            browserFailed(kind, life.waitError ?? .posix(.ENETDOWN))
        } else if let at = due.recheckAt {
            let work = DispatchWorkItem { [weak self] in self?.lookAtWaitingBrowser(kind, becameActive: false) }
            self[keyPath: key].waitWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
        }
    }

    /// Sill became active. A network browser that waits counts as failed at once (DiscoveryPolicy.waitingBrowserFails);
    /// the one made at the return from the background that has not said it is ready is watched as a waiting one
    /// from now (DiscoveryPolicy.watchAtActive), so it is made again unless it is ready within the wait's limit.
    /// Main thread.
    private func becameActive() {
        guard browsing else { return }
        askIfPluggedIn()
        let madeAtReturn = networkLife.madeAtReturn
        networkLife.madeAtReturn = false
        if networkLife.waitingSince != nil {
            lookAtWaitingBrowser(.network, becameActive: true)
        } else if DiscoveryPolicy.watchAtActive(madeAtReturn: madeAtReturn, ready: networkLife.ready), networkLife.failedAt == nil {
            networkLife.waitingSince = ProcessInfo.processInfo.systemUptime
            #if DEBUG
            print("browser: Sill became active and the network browser made at the return is not ready; made again if it is not in "
                  + "\(Int(DiscoveryPolicy.browserWaitLimit)) s")
            #endif
            lookAtWaitingBrowser(.network, becameActive: false)
        }
    }

    /// `kind`'s browser failed (the connection iOS made defunct, -65569, or anything else). It is
    /// cancelled (Network.framework releases a failed browser only then) but stays `kind`'s until the
    /// new one replaces it, so the nearby search still counts as running and the rows stay as they
    /// were; the new one comes after DiscoveryPolicy's back-off, in the foreground. The status line is
    /// left alone: before, it said "Browse failed: …" and nothing ever made the browser again. Main
    /// thread.
    private func browserFailed(_ kind: BrowserKind, _ error: NWError) {
        let key = lifeKey(kind)
        guard self[keyPath: key].failedAt == nil else { return }   // waiting to be made again already
        let now = ProcessInfo.processInfo.systemUptime
        let failures = DiscoveryPolicy.browserFailures(previous: self[keyPath: key].failures, startedAt: self[keyPath: key].startedAt, now: now)
        self[keyPath: key].failures = failures
        self[keyPath: key].failedAt = now
        // Until the new one comes, the rows stay as they are now: a settle still running for this
        // browser (it was made again moments ago) does not end while it waits, and a result it still
        // delivers only joins them.
        self[keyPath: key].settleWork?.cancel()
        self[keyPath: key].settleWork = nil
        self[keyPath: key].waitWork?.cancel()
        self[keyPath: key].waitWork = nil
        self[keyPath: key].waitingSince = nil
        self[keyPath: key].kept = self[keyPath: resultsKey(kind)]
        self[keyPath: key].fresh = []
        self[keyPath: key].settleEnds = .infinity
        self[keyPath: browserKey(kind)]?.cancel()
        #if DEBUG
        let wait = DiscoveryPolicy.browserRetryDelay(afterFailures: failures)
        print("browser: the \(kind.rawValue) browser failed (\(error)); making it again in \(Int(wait)) s"
              + (appInForeground ? "" : ", once back in the foreground"))
        #endif
        rebuildIfDue(kind, cameForward: false)
    }

    /// Makes `kind`'s browser again now when DiscoveryPolicy.rebuildBrowser says so, or looks again
    /// when it says to. Main thread.
    private func rebuildIfDue(_ kind: BrowserKind, cameForward: Bool) {
        let key = lifeKey(kind)
        self[keyPath: key].rebuildWork?.cancel()
        self[keyPath: key].rebuildWork = nil
        let now = ProcessInfo.processInfo.systemUptime
        let life = self[keyPath: key]
        let due = DiscoveryPolicy.rebuildBrowser(failedAt: life.failedAt, failures: life.failures, cameForward: cameForward,
                                                foreground: appInForeground, now: now)
        if due.rebuild {
            rebuildBrowser(kind, cameForward: cameForward)
        } else if let at = due.recheckAt {
            let work = DispatchWorkItem { [weak self] in self?.rebuildIfDue(kind, cameForward: false) }
            self[keyPath: key].rebuildWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
        }
    }

    /// `kind`'s browser, made again: the rows' results so far kept beside the new one's until it
    /// settles (DiscoveryPolicy.rebuildSettle), so a Mac that stays listed never leaves them and its
    /// sightings keep their times. The return from the background starts the count of failures again.
    /// Main thread.
    private func rebuildBrowser(_ kind: BrowserKind, cameForward: Bool) {
        let key = lifeKey(kind)
        var life = self[keyPath: key]
        let why = cameForward ? "back from the background"
            : "after \(life.failures) failure\(life.failures == 1 ? "" : "s") in a row"
        life.rebuildWork?.cancel()
        life.rebuildWork = nil
        life.settleWork?.cancel()
        life.kept = self[keyPath: resultsKey(kind)]
        life.fresh = []
        life.settleEnds = ProcessInfo.processInfo.systemUptime + DiscoveryPolicy.rebuildSettle
        life.failedAt = nil
        if cameForward { life.failures = 0 }
        life.madeAtReturn = cameForward   // looked at again as the app becomes active (`becameActive`)
        let settle = DispatchWorkItem { [weak self] in self?.showResults(kind) }
        life.settleWork = settle
        self[keyPath: key] = life
        self[keyPath: browserKey(kind)]?.cancel()
        self[keyPath: browserKey(kind)] = nil
        makeBrowser(kind)
        DispatchQueue.main.asyncAfter(deadline: .now() + DiscoveryPolicy.rebuildSettle, execute: settle)
        #if DEBUG
        print("browser: rebuilt the \(kind.rawValue) browser (\(why)); \(life.kept.map { Self.serviceName(of: $0.result) }.sorted()) kept beside it for "
              + "\(Int(DiscoveryPolicy.rebuildSettle)) s")
        #endif
    }

    /// Stops the nearby browser and forgets its life (`updateDiscovery`). Main thread.
    private func stopNearbyBrowser() {
        nearbyBrowser?.cancel()
        nearbyBrowser = nil
        nearbyResults = []
        nearbyLife.rebuildWork?.cancel()
        nearbyLife.settleWork?.cancel()
        nearbyLife = BrowserLife()
    }

    /// The search nearby runs (WindowSessionPolicy.Session.busy). Main thread.
    var searchesNearby: Bool { nearbyBrowser != nil }

    /// The search nearby ends with its window out of sight (`endUnseen`); the policy starts it again once the window is
    /// seen, if it is still wanted. Main thread.
    func endNearbySearch() {
        guard nearbyBrowser != nil else { return }
        stopNearbyBrowser()
        recomputeMacs()
        #if DEBUG
        print("discovery: nearby search off (its window is out of sight)")
        #endif
    }

    /// This window is gone (`windowGone`): nothing of its search runs on, and nothing looks again. `startBrowsing` starts
    /// afresh. Main thread.
    func stopBrowsing() {
        guard browsing else { return }
        browsing = false
        stopNearbyBrowser()
        networkBrowser?.cancel()
        networkBrowser = nil
        networkResults = []
        networkLife.rebuildWork?.cancel()
        networkLife.settleWork?.cancel()
        networkLife.waitWork?.cancel()
        networkLife = BrowserLife()
        discoveryRecheck?.cancel()
        discoveryRecheck = nil
        pathMonitor?.cancel()
        pathMonitor = nil
    }

    /// A browser's results changed, or what the policy reads did (the saved Macs, the network's
    /// 3 s mark). Main thread.
    func discoveryChanged() {
        recomputeMacs()
        updateDiscovery()
        reconnectIfListed()
        moveToNetworkIfListed()
        followBestPath()
        moveHomeIfListed()
        continueQuickOpen()
        askIfPluggedIn()
    }

    /// The rows, each with the endpoint of the browser that listed it: a network row always the
    /// network browser's, so at home a Mac is never reached over AWDL. Each row's word comes from
    /// the interfaces that same browser saw its Mac on (DiscoveryPolicy.method), and so does the
    /// wired interface a "Wired" row is dialled on (DiscoveryPolicy.dialInterface): a browser reports
    /// one result per Mac with every interface it is seen on, and reports it again when one comes
    /// or goes, so plugging the cable in or out changes both. The same results say which paths the
    /// session's Mac is on (DiscoveryPolicy.pathSightings), which `followBestPath` follows. A row
    /// whose TXT tag this device resolves is that saved Mac, whatever its Bonjour name; a result
    /// without a tag is no saved Mac (an older host, or briefly during a re-registration: the
    /// reconnect still finds it by the Bonjour name last used with it). A result without a TXT
    /// record at all is read with the last one it carried while its browser has listed it
    /// (DiscoveryPolicy.rowRecords): with the USB cable pulled, iPadOS listed the Mac on its other
    /// interfaces with none, and its row read "Update Sill" (2026-10-27). A browser made again starts
    /// afresh: a name it lists is read with what it delivers itself. Then a Remote row for each
    /// saved Mac neither browser lists, once the network has had its 3 s. Each row also carries its
    /// home door, from its TXT record's `p`, and the word that follows from it and from what this
    /// device knows of that Mac (DiscoveryPolicy.rowWord: "Not paired", "Update Sill"…); a saved Mac
    /// seen with `p` is remembered as one whose door speaks TLS (`homeTLS`, docs/home-pairing-plan.md
    /// §7.3). Main thread.
    func recomputeMacs() {
        #if DEBUG
        if mockDiscovery { return }
        #endif
        // Each result's interfaces twice, as NWInterface, to dial on, and as the policy spells them,
        // its key (the browser that delivered it, its name and domain: DiscoveryPolicy.RowRecordKey)
        // and its TXT record (its tag, which names a saved Mac, and its home door, `p`), nil when it
        // carries none. The DEBUG test rows, which no browser lists (browser 0), carry a record of their
        // own making, no tag and the door they stand for, so a kept record never changes them; `stands`
        // is their saved Mac: the one a `-SillConnect` address counts as, and the remote session's for
        // `-SillMoveHomeTest`'s row.
        typealias Seen = (name: String, endpoint: NWEndpoint, interfaces: [NWInterface], policy: [DiscoveryPolicy.Interface],
                          key: DiscoveryPolicy.RowRecordKey, record: DiscoveryPolicy.RowRecord?, stands: String?)
        func seen(_ listing: Listing) -> Seen {
            let r = listing.result, name = Self.serviceName(of: r)
            return (name, r.endpoint, Array(r.interfaces), r.interfaces.map(Self.policyInterface),
                    DiscoveryPolicy.RowRecordKey(browser: listing.browser, name: name, domain: Self.serviceDomain(of: r)), Self.record(of: r), nil)
        }
        var network: [Seen] = networkResults.map(seen)
        #if DEBUG
        // The move and path tests' rows are the -SillConnect address's Mac: with `-SillHomeDoor`, the
        // one saved Mac when exactly one is saved (docs/home-pairing-plan.md §7.9).
        let stands = Self.testHomeDoor != .plain && savedMacs.count == 1 ? savedMacs[0].macID : nil
        let testKey = { (name: String) in DiscoveryPolicy.RowRecordKey(browser: 0, name: name, domain: "local.") }
        network += testNetworkRows.map {
            ($0.name, $0.endpoint, [], [], testKey($0.name), DiscoveryPolicy.RowRecord(tag: nil, door: Self.testHomeDoor), stands)
        }
        // The move home test's row is the remote session's saved Mac at a home door that speaks TLS
        // (`-SillMoveHomeTest`: its host runs --pairing, as Sill.app's home door does).
        network += testHomeRows.map {
            ($0.name, $0.endpoint, [], [], testKey($0.name), DiscoveryPolicy.RowRecord(tag: nil, door: .pairingRequired), $0.macID)
        }
        if let row = pathTest?.row {
            network.append((row.name, row.endpoint, [], row.interfaces, testKey(row.name), DiscoveryPolicy.RowRecord(tag: nil, door: Self.testHomeDoor),
                            stands))
        }
        #endif
        let nearby: [Seen] = nearbyResults.map(seen)
        let rows = DiscoveryPolicy.rows(network: network.map(\.name), nearby: nearby.map { ($0.name, $0.policy.map(\.name)) })
        let now = ProcessInfo.processInfo.systemUptime
        directSince = DiscoveryPolicy.directSince(directSince, rows: rows, now: now)
        sightings = DiscoveryPolicy.sightings(sightings, listed: Set(network.map(\.name)), now: now)
        paths = DiscoveryPolicy.pathSightings(paths, network: network.map { ($0.name, $0.policy) }, now: now)
        // The record each result is read with: its own, else the last one it carried while its browser
        // listed it (DiscoveryPolicy.rowRecords; by browser, so one made again starts afresh). A row is
        // read with the record of the result it is built from, its name's first.
        rowRecordMemory = DiscoveryPolicy.rowRecords(rowRecordMemory, listed: (network + nearby).map { ($0.key, $0.record) })
        let records = rowRecordMemory
        let record = { (row: (name: String, direct: Bool)) in (row.direct ? nearby : network).first { $0.name == row.name }.flatMap { records[$0.key] } }
        // A saved Mac seen with `p` has a door that speaks TLS: remembered first, so a row of it
        // without `p` (a replayed tag, or an older Sill.app put back) reads "Update Sill" at once.
        let seenTLS = Set(rows.compactMap(record).filter { $0.door != .plain }.compactMap { SavedMacs.recognize(tag: $0.tag, in: savedMacs) })
        if let marked = SavedMacs.seenOverTLS(seenTLS, in: savedMacs) {
            savedMacs = marked
            storeSavedMacs()
            #if DEBUG
            print("home: \(seenTLS.sorted()) seen with p: never dialed plain again")
            #endif
        }
        // This device's own addresses: whether a Wired row's interface carries only link-local ones
        // (the USB cable to the Mac) or a network's (a USB Ethernet adapter), for its word.
        let networks = Self.ownNetworks()
        let own = networks.map { (interface: $0.interface, address: $0.address) }
        // The saved Macs by the Bonjour name each was last reached under, most recently used first:
        // a row whose tag names none of them is the one of its name (DiscoveryPolicy.rowMac).
        let byName = savedMacs.sorted { ($0.lastConnectedAt ?? $0.pairedAt) > ($1.lastConnectedAt ?? $1.pairedAt) }
            .map { (macID: $0.macID, bonjourName: $0.bonjourName) }
        var next = rows.compactMap { row -> FoundMac? in
            guard let seen = (row.direct ? nearby : network).first(where: { $0.name == row.name }) else { return nil }
            let wired = DiscoveryPolicy.dialInterface(direct: row.direct, interfaces: seen.policy)
            let wifi = DiscoveryPolicy.wifiInterface(direct: row.direct, interfaces: seen.policy)
            let read = records[seen.key]
            let macID = SavedMacs.recognize(tag: read?.tag, in: savedMacs) ?? seen.stands
            let carriesTag = !(read?.tag ?? "").isEmpty
            let named = DiscoveryPolicy.rowMac(tagged: macID, carriesTag: carriesTag, name: row.name, saved: byName)
            let savedByName = named?.tagNamed == false ? named?.macID : nil
            let saved = named.flatMap { n in savedMacs.first { $0.macID == n.macID } }
            // A tag that names no saved Mac under a saved Mac's name: a Mac set up again (a new key),
            // or a look-alike; either way a tap asks, whatever its `p` (DiscoveryPolicy.rowDoor).
            let door = DiscoveryPolicy.rowDoor(read?.door ?? .plain, otherTagUnderSavedName: DiscoveryPolicy.otherTagUnderSavedName(
                tagged: macID, carriesTag: carriesTag, name: row.name, saved: byName))
            let method = DiscoveryPolicy.method(direct: row.direct, interfaces: seen.policy)
            let cable = wired.map { DiscoveryPolicy.carriesOnlyLinkLocal($0, own: own) } ?? false
            let word = DiscoveryPolicy.rowWord(door: door, saved: saved != nil, revoked: saved?.revoked == true,
                                               homeTLS: saved?.homeTLS == true, debug: Self.debugBuild, method: method,
                                               cable: cable,
                                               newKey: saved?.newKey == true)
            // The Mac's own Ethernet, which only its record says, to the devices paired with it (EthernetTXT).
            let key = macID.flatMap { id in savedMacs.first { $0.macID == id }?.recognitionKeyData }
            let place = key.flatMap { EthernetTXT.open(read?.ethernet, recognitionKey: $0, tag: read?.tag) }.flatMap { $0.usable() ? $0 : nil }
            let said = DiscoveryPolicy.ethernetDial(place: place.map { (address: $0.address, port: $0.port, link: $0.link) }, direct: row.direct,
                                                    interfaces: seen.policy, networks: networks)
            #if DEBUG
            let ethernet = pathTest?.name == row.name ? pathTest?.ethernetDial : said
            #else
            let ethernet = said
            #endif
            return FoundMac(name: row.name, endpoint: seen.endpoint, route: row.direct ? .direct : .network,
                            macID: macID, savedByName: savedByName, carriesTag: carriesTag, method: method,
                            wired: wired.flatMap { name in seen.interfaces.first { $0.name == name } },
                            wifi: wifi.flatMap { name in seen.interfaces.first { $0.name == name } },
                            usb: wired.map { DiscoveryPolicy.isUSB($0, own: own) } ?? true,
                            ethernet: ethernet, ethernetInterface: ethernet.flatMap { e in seen.interfaces.first { $0.name == e.interface } },
                            door: door, homeWord: word, version: read?.version,
                            onCable: method == .wired && cable, cableAsks: read?.cableAsks == true)
        }
        for mac in next where mac.route == .network && paths.wifi[mac.name] != nil { lastWifiRow[mac.name] = mac }
        ethernets = DiscoveryPolicy.ethernetSightings(ethernets, rows: next.filter { $0.route == .network }.map { ($0.name, $0.ethernet) }, now: now)
        // The moment a saved Mac's network row goes is what holds back its remote dial; the last
        // look while it was listed can be the connect, hours before the loss.
        let networkIDs = Set(next.filter { $0.route == .network }.compactMap(\.macID))
        savedSightings = DiscoveryPolicy.sightings(savedSightings, listed: networkIDs, now: now)
        let names = SavedMacs.displayNames(savedMacs)
        let saved = SavedMacs.remoteOrder(savedMacs).map { (macID: $0.macID, name: names[$0.macID] ?? $0.name) }
        let remote = DiscoveryPolicy.remoteRows(saved: saved, listedIDs: Set(next.compactMap(\.macID)), now: now,
                                                searchingSince: searchingSince, localNetworkDenied: localNetworkDenied)
        next += remote.map { FoundMac(name: $0.name, endpoint: nil, route: .remote, macID: $0.macID) }
        guard next != macs else { return }
        #if DEBUG
        // What each row's word was read from, to check it on a device (the cable in and out): its
        // interfaces, its door and, when its result carries no TXT record, whether the row keeps the
        // last one that result carried (DiscoveryPolicy.rowRecords).
        for mac in next where mac.route != .remote {
            let seen = (mac.direct ? nearby : network).first { $0.name == mac.name }
            let named = seen.map { s in s.interfaces.isEmpty ? s.policy.map { "\($0.name) (\($0.type))" } : s.interfaces.map { "\($0.name) (\($0.type))" } } ?? []
            let word = mac.homeWord == .method(mac.method) ? "" : ", \(mac.homeWord.word ?? "no word")"
            let door = mac.door == .plain ? (word.isEmpty ? "" : " (no p\(word))") : " (p=\(mac.door == .open ? "0" : "1")\(word))"
            let byName = mac.savedByName.map { " (saved Mac \($0) by its name alone)" } ?? ""
            let kept = seen == nil || seen?.record != nil ? ""
                : seen.flatMap({ records[$0.key] }) == nil ? " (no TXT record)" : " (TXT record kept: this result carries none)"
            let ethernet = mac.ethernet.map { ", its Ethernet at \(DiscoveryPolicy.addressText($0.address))\($0.link == nil ? "" : " and link-local") over \($0.interface)" } ?? ""
            print("discovery: \(mac.name): \(mac.method?.word ?? "no word"), seen on \(named.joined(separator: ", "))\(ethernet)\(byName)\(door)\(kept)")
        }
        #endif
        macs = next
        #if DEBUG
        if let prefix = pendingTapRow, let mac = macs.first(where: { $0.route != .remote && $0.name.hasPrefix(prefix) }) {
            pendingTapRow = nil
            print("harness: tapping \(mac.name)")
            DispatchQueue.main.async { self.connect(to: mac) }
        }
        #endif
    }

    /// An interface as DiscoveryPolicy spells it, case for case.
    static func policyInterface(_ interface: NWInterface) -> DiscoveryPolicy.Interface {
        let type: DiscoveryPolicy.Interface.Kind
        switch interface.type {
        case .wifi: type = .wifi
        case .wiredEthernet: type = .wiredEthernet
        case .cellular: type = .cellular
        case .loopback: type = .loopback
        case .other: type = .other
        @unknown default: type = .other   // a type newer than this code: no word rather than a wrong one
        }
        return DiscoveryPolicy.Interface(name: interface.name, type: type)
    }

    /// Runs the policy on what is known now: starts or stops the nearby browser, shows the hint,
    /// keeps an idle status line in step, and looks again at the network's 3 s mark. Main thread.
    func updateDiscovery() {
        #if DEBUG
        if mockDiscovery { return }
        #endif
        let now = ProcessInfo.processInfo.systemUptime
        let out = DiscoveryPolicy.decide(DiscoveryPolicy.Input(
            now: now, connected: connected, onNetwork: Set(networkResults.map { Self.serviceName(of: $0.result) }),
            remembered: Set(directWirelessMacs), searchingSince: searchingSince, askedNearby: askedNearby,
            nearbyRunning: nearbyBrowser != nil, listed: macs.count, localNetworkDenied: localNetworkDenied))
        // Never started for a window nobody can see (WindowSessionPolicy.searchesNearby).
        if out.browseNearby, nearbyBrowser == nil, WindowSessionPolicy.searchesNearby(windowPlace) {
            nearbyLife = BrowserLife()
            makeBrowser(.nearby)
            #if DEBUG
            print("discovery: nearby search on")
            #endif
        } else if !out.browseNearby, nearbyBrowser != nil {
            stopNearbyBrowser()
            recomputeMacs()
            #if DEBUG
            print("discovery: nearby search off")
            #endif
        }
        if searchingNearby != out.browseNearby { searchingNearby = out.browseNearby }
        if showsNearbyHint != out.showHint { showsNearbyHint = out.showHint }
        // "…and nearby" while the nearby search runs, but not under the hint: the line in Search
        // Nearby's place says it there (ConnectScreen), and the status would only repeat it.
        if statusKind.followsDiscovery {
            let kind: StatusKind = localNetworkDenied ? .localNetworkPermission
                : (out.browseNearby && !out.showHint ? .searchingNearby : .searchingNetwork)
            if statusKind != kind {
                let text = kind == .localNetworkPermission ? Self.allowLocalNetwork
                    : (kind == .searchingNearby ? Self.lookingNearby : Self.lookingOnNetwork)
                setStatus(text, kind: kind)
            }
        }
        discoveryRecheck?.cancel()
        discoveryRecheck = nil
        if let at = out.recheckAt {
            // The whole look, not only the policy: the Remote rows appear at the same mark.
            let work = DispatchWorkItem { [weak self] in self?.discoveryChanged() }
            discoveryRecheck = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
        }
    }

    /// The connect screen's Search Nearby: also look over peer-to-peer Wi-Fi until a connection is
    /// ready. Main thread.
    func searchNearby() {
        askedNearby = true
        #if DEBUG
        if mockDiscovery {
            // The button shows only under the hint, where updateDiscovery leaves the status alone.
            searchingNearby = true
            return
        }
        #endif
        updateDiscovery()
    }

    /// What the status line calls the Mac we are connected to (or were, if it dropped): its Bonjour
    /// name, its saved name, or the address dialed.
    var hostName = "Mac" { didSet { followedRow = nil } }

    /// The name the network lists this session's Mac under now, once that is no longer `hostName` (SessionRow: the Mac got a
    /// new name while this device streams); nil until then, and again with each session.
    private var followedRow: String?
    /// The network row the session's moves look for.
    private var sessionRowName: String { followedRow ?? hostName }

    /// The session's Mac may be listed under another name than before (`sessionRowName`). A reconnect goes by it too, where
    /// the row is proven to be the saved Mac's. Main thread.
    private func followSessionRow() {
        guard connected, sessionListed else { return }
        let rows = macs.filter { $0.route == .network }.map { (name: $0.name, macID: $0.macID) }
        guard let row = SessionRow.find(rows, pinned: sessionPinnedMacID, known: sessionRowName, said: listedMacName),
              row.name != sessionRowName else { return }
        #if DEBUG
        print("path: the network lists this session's Mac as \(row.name) now, no longer \(sessionRowName)\(row.proven ? "" : " (by the name it gives itself)")")
        #endif
        followedRow = row.name
        if row.proven { session?.bonjourName = row.name }
    }

    static func serviceName(of result: NWBrowser.Result) -> String {
        if case .service(let name, _, _, _) = result.endpoint { return name }
        return "\(result.endpoint)"
    }

    /// A result's Bonjour domain ("local."), or "" when its endpoint is not a service.
    static func serviceDomain(of result: NWBrowser.Result) -> String {
        if case .service(_, _, let domain, _) = result.endpoint { return domain }
        return ""
    }

    /// A row of the connect screen. Only a Direct row is connected with peer-to-peer allowed; a row
    /// that says "Wired" is dialled over its wired interface first (`wiredDial`); a Remote row dials
    /// the saved Mac's addresses through the remote door. At home the row's door decides the rest
    /// (`dial`): a pinned session, the ask, a session on an open door, a plain one, or nothing.
    /// `quick`: a quick launch's own dial, not the person's tap, which ends one.
    func connect(to mac: FoundMac, quick: Bool = false) {
        if !quick { endQuickOpen() }
        #if DEBUG
        if mockDiscovery {
            switch mac.route {
            case .direct: status = "Connecting to \(mac.name) directly…"
            case .remote: status = "Connecting to \(mac.name) remotely…"
            case .network: status = "Connecting to \(mac.name)…"
            }
            return
        }
        #endif
        // Its Mac is asking already, since this device was plugged in: the tap connects after Allow.
        if let ask = homeAsk, ask.isWaiting, ask.target.row == mac.id {
            homeAsk?.plugged = false
            hostName = ask.name
            return
        }
        reconnect = nil      // a tap starts afresh
        watchedAtLoss = nil
        cancelHomeAsk()      // …and so does an ask still under way
        if mac.route == .remote, let id = mac.macID {
            dialSaved(id, why: .tap)
            return
        }
        // As strict as the automatic reconnect: a row named like a saved Mac, without a tag of a
        // saved Mac's, is dialed as that Mac, pinned to its key (FoundMac.savedByName).
        dial(mac, macID: mac.savedID, tap: true)
    }

    /// A network or Direct row's dial, a tap's or the automatic reconnect's (which keeps its
    /// `reconnect` until the connection is ready), by the row's home door and what this device knows
    /// of its Mac (DiscoveryPolicy.homeDial, docs/home-pairing-plan.md §7.4): a saved Mac's session
    /// pinned to its key; an unsaved Mac's on an open door with any key; the ask (a tap's only) for
    /// a Mac that requires pairing or removed this device; a plain one to a plain door (a DEBUG
    /// build, a Mac never seen with `p`); nothing for a Mac whose Sill is too old for this build.
    /// `macID`: the saved Mac it is (its tag's, or the reconnect's by Bonjour name). `seen`: the
    /// reconnect's, the key its lost session saw (Reconnect.openKey), which its dial of an unsaved
    /// Mac on an open door pins (DiscoveryPolicy.reconnectTrust); a tap takes any key there. True
    /// when it dialed something. Main thread.
    @discardableResult
    func dial(_ mac: FoundMac, macID: String?, tap: Bool, seen: Data? = nil) -> Bool {
        let saved = macID.flatMap { savedMac($0) }
        let decision = homeDecision(mac, macID: macID, tap: tap)
        switch decision {
        case .updateSill:
            status = DiscoveryPolicy.updateSillStatus(mac: mac.name)
            return false
        case .waitForTap:
            return false
        case .ask(let pinned):
            ask(mac, savedID: pinned ? saved?.macID : nil, tagNamed: mac.macID != nil,
                replaces: saved?.newKey == true ? saved?.macID : nil)
            return true
        case .pinned, .anyKey, .plain:
            // A tap takes any key at an open door; the automatic reconnect pins the key its lost session saw.
            let wanted = tap ? DiscoveryPolicy.sessionTrust(decision, savedPin: saved?.fingerprintData)
                             : DiscoveryPolicy.reconnectTrust(decision, savedPin: saved?.fingerprintData, seen: seen)
            guard let trust = wanted else { return false }
            return dialRow(mac, macID: saved?.macID, trust: trust, tagNamed: mac.macID != nil, tap: tap)
        }
    }

    /// DiscoveryPolicy.homeDial for a row, from what this device knows of its Mac (`macID`).
    func homeDecision(_ mac: FoundMac, macID: String?, tap: Bool) -> DiscoveryPolicy.HomeDial {
        let saved = macID.flatMap { savedMac($0) }
        return DiscoveryPolicy.homeDial(door: mac.door, saved: saved != nil, revoked: saved?.revoked == true,
                                        homeTLS: saved?.homeTLS == true, debug: Self.debugBuild, tap: tap,
                                        newKey: saved?.newKey == true)
    }

    /// A row's session dial with `trust`: over the USB cable first, else to the Mac's Ethernet, else
    /// over this device's own Ethernet adapter (`firstDial`), else as listed. `tried`: rows of the same
    /// saved Mac whose pin already failed (§7.6). True when it dialed. Main thread.
    @discardableResult
    func dialRow(_ mac: FoundMac, macID: String?, trust: DiscoveryPolicy.HomeTrust, tagNamed: Bool, tried: [String] = [],
                 tap: Bool = false) -> Bool {
        guard let endpoint = mac.endpoint else { return false }
        let row = HomeRow(id: mac.id, tagNamed: tagNamed, tried: tried, tapped: tap)
        if let first = firstDial(for: mac) {
            #if DEBUG
            print("dialing \(mac.name) on \(first.via)")
            #endif
            return connect(to: first.endpoint, name: mac.name, macID: macID, fallback: endpoint, trust: trust, row: row, ethernet: first.ethernet)
        }
        return connect(to: endpoint, name: mac.name, peerToPeer: mac.direct, macID: macID, trust: trust, row: row)
    }

    /// Where a row whose Mac the network browser saw on a wired interface (`FoundMac.wired`, the
    /// row says "Wired") is dialled first: its Bonjour service resolved on that interface alone, so
    /// the connection runs over the cable (with Wi-Fi up too, an unconstrained dial took either,
    /// 2026-09-25), and how the DEBUG console names it. Nil for any other row, dialled as listed.
    /// Main thread.
    func wiredDial(for mac: FoundMac) -> (endpoint: NWEndpoint, via: String)? {
        guard mac.route == .network else { return nil }
        #if DEBUG
        if let test = Self.wiredTest { return (test, "\(test) (wired test)") }
        if let test = pathTest, mac.name == test.name {
            return mac.method == .wired ? (test.cable, "\(PathTest.cableName) (wired; path test: \(test.cable))") : nil
        }
        #endif
        guard let wired = mac.wired, case .service(let name, let type, let domain, _)? = mac.endpoint else { return nil }
        return (.service(name: name, type: type, domain: domain, interface: wired), "\(wired.name) (wired)")
    }

    /// What a network row's Mac is dialled on first for a session, by a tap, a reconnect and a move to the network
    /// (DiscoveryPolicy.firstDial; Noah, 2026-12-22: "USB > Ethernet > Wi-Fi > Direct > VPN"), and how the DEBUG console
    /// names it; `ethernet` for a dial of the Mac's Ethernet. The row as listed is the fallback of each; nil for one dialled
    /// as listed at once. Main thread.
    func firstDial(for mac: FoundMac) -> (endpoint: NWEndpoint, via: String, ethernet: DiscoveryPolicy.EthernetDial?)? {
        guard mac.route == .network else { return nil }
        #if DEBUG
        if let test = Self.wiredTest { return (test, "\(test) (wired test)", nil) }
        #endif
        let held = mac.ethernet.map { ethernetMisses.held($0, now: ProcessInfo.processInfo.systemUptime) } ?? false
        switch DiscoveryPolicy.firstDial(wired: mac.method == .wired, usb: mac.usb, ethernet: mac.ethernet != nil && !held) {
        case .usb, .adapter: return wiredDial(for: mac).map { ($0.endpoint, $0.via, nil) }
        case .ethernet: return ethernetDial(for: mac)
        case .listed: return nil
        }
    }

    /// The Mac's own Ethernet for a row that says one (`FoundMac.ethernet`): one of its two addresses there
    /// (`EthernetMisses.address`) and its home door's port, on this device's interface to that network, so no VPN takes it (a
    /// link-local address means nothing without it). Main thread.
    private func ethernetDial(for mac: FoundMac) -> (endpoint: NWEndpoint, via: String, ethernet: DiscoveryPolicy.EthernetDial?)? {
        guard mac.route == .network, let e = mac.ethernet, let port = NWEndpoint.Port(rawValue: e.port) else { return nil }
        let bytes = Data(ethernetMisses.address(e))
        let via = "\(DiscoveryPolicy.addressText(Array(bytes))) over \(e.interface) (the Mac's Ethernet)"
        #if DEBUG
        if let test = pathTest, mac.name == test.name { return test.ethernet.map { ($0, "\(via); path test: \($0)", e) } }
        #endif
        guard let interface = mac.ethernetInterface else { return nil }
        let host: NWEndpoint.Host? = bytes.count == 4 ? IPv4Address(bytes, interface).map { .ipv4($0) }
                                                      : IPv6Address(bytes, interface).map { .ipv6($0) }
        return host.map { (.hostPort(host: $0, port: port), via, e) }
    }

    /// A move up to this device's wired interface (DiscoveryPolicy.pathPlan's `.wired`): the USB cable, or over an Ethernet
    /// adapter of this device's the Mac's own Ethernet when it is on that very network. Main thread.
    private func wiredMoveDial(for mac: FoundMac) -> (endpoint: NWEndpoint, via: String, ethernet: DiscoveryPolicy.EthernetDial?)? {
        if !mac.usb, let e = mac.ethernet, e.interface == mac.wired?.name,
           !ethernetMisses.held(e, now: ProcessInfo.processInfo.systemUptime), let dial = ethernetDial(for: mac) { return dial }
        return wiredDial(for: mac).map { ($0.endpoint, $0.via, nil) }
    }

    /// Where a session that lost the cable dials its Mac (`followBestPath`'s move down): the row's
    /// Bonjour service resolved on the Wi-Fi interface the browser saw it on (`FoundMac.wifi`), the
    /// form a Wired row's cable is dialled in, so nothing races the cable that just went, with the
    /// row as listed, unconstrained, as the fallback (`moveUnconstrained`); the row as listed when it
    /// names no Wi-Fi interface. And how the DEBUG console names it. Nil for a Direct or Remote row,
    /// which a session never moves to. Main thread.
    private func wifiDial(for mac: FoundMac) -> (endpoint: NWEndpoint, via: String, fallback: NWEndpoint?)? {
        guard mac.route == .network, let endpoint = mac.endpoint else { return nil }
        #if DEBUG
        if let test = pathTest, mac.name == test.name { return (test.wifi, "\(PathTest.wifiName) (path test: \(test.wifi))", nil) }
        #endif
        if let wifi = mac.wifi, case .service(let name, let type, let domain, _) = endpoint {
            return (.service(name: name, type: type, domain: domain, interface: wifi), "\(wifi.name) (Wi\u{2011}Fi)", endpoint)
        }
        return (endpoint, "the row as listed", nil)
    }

    /// Connects to a Bonjour result's endpoint through the home door, or straight to an address
    /// (DEBUG `-SillConnect`). `name` is what the status line calls the Mac until its window list
    /// brings its own name. `peerToPeer` only for a Mac seen over peer-to-peer Wi-Fi alone. `macID`:
    /// the saved Mac the row is, when its tag said so. With a `fallback` this is a first dial
    /// (`firstDial`): not ready within DiscoveryPolicy.wiredWait (one of the Mac's Ethernet, `ethernet`,
    /// within `ethernetWait`), or unable to go on, it gives way
    /// to `fallback`, the row as listed, dialled unconstrained (`dialUnconstrained`). `trust`: how
    /// the session speaks to the door (docs/home-pairing-plan.md §7.2): plain, connected at `.ready`
    /// as before; or TLS, pinned as the trust says, and connected at its first window list
    /// (`homeSessionReady`), since with TLS 1.3 the connection is ready before the Mac has judged
    /// this device's key. `row`: the row it was dialed from. False when a TLS dial finds no key and
    /// none can be made (the status says so).
    @discardableResult
    func connect(to endpoint: NWEndpoint, name: String, peerToPeer: Bool = false, macID: String? = nil, fallback: NWEndpoint? = nil,
                 trust: DiscoveryPolicy.HomeTrust = .plain, row: HomeRow? = nil, ethernet: DiscoveryPolicy.EthernetDial? = nil) -> Bool {
        // A TLS dial's parameters need this device's key, made now at its first one. A pin refused
        // (-9808) ends the dial as its `.waiting` would have: a Bonjour row's connection never says
        // so itself, it prepares again and again (DeviceTLS.options), and the tap's "Connecting to…"
        // stayed for good (Noah, 2026-09-27).
        let refused = WeakConnection()
        guard let params = sessionParameters(trust, peerToPeer: peerToPeer, onPinRefused: { [weak self] in
            guard let self, let c = refused.connection else { return }
            refused.connection = nil   // once per connection
            #if DEBUG
            print("home: this device's pin refused the key that answered as \(name) (-9808)")
            #endif
            DispatchQueue.main.async {
                guard self.connection === c, !self.connected else { return }
                if let fallback {
                    self.dialUnconstrained(after: c, fallback, name: name, macID: macID, trust: trust, row: row, why: "met another key (-9808)")
                    return
                }
                self.connectionLost(c, error: .tls(DiscoveryPolicy.pinRefused))
                c.cancel()
            }
        }) else { return false }
        // One connection at a time. A tap on the connect screen racing the reconnect timer used to
        // open two: both then read from whichever `connection` pointed at, interleaving headers
        // and payloads, while the other was never read and the host evicted it after 4 s.
        if let old = connection {
            connection = nil
            old.cancel()      // its .cancelled callback is ignored: connectionLost checks identity
        }
        cancelRemoteDial()
        abandonMove()         // a new session: an old one's move to the network is moot
        resetPath()           // …and so is what the old one knew of its path
        sessionListed = false // …and its host is not yet known
        sessionHost = nil
        refusedListing = nil
        resetHomeMove()       // …and what a remote session knew of its move home
        resetPointerFeed()    // …and the Mac has the pointer until this device's first input (Q6)
        sound.sessionStarted(away: false)   // …and its sound starts afresh (a move's hand-over keeps it)
        microphoneSessionStarted()          // …and its microphone's offers (a move's hand-over keeps the recording)
        hostName = name
        // An address of the Mac's own (its Ethernet) goes under its row's Bonjour name, the fallback's.
        let bonjourName = Self.bonjourName(endpoint) ?? fallback.flatMap(Self.bonjourName)
        session = Session(route: peerToPeer ? .direct : .network, macID: macID, bonjourName: bonjourName, home: trust, row: row,
                          endpoint: endpoint)
        sessionKeyForgotten() // …and which Mac this is, until its connection shows its key
        goodbye = nil
        LastCloseKeeper.shared.dials(true)
        status = peerToPeer ? String(localized: "Connecting to \(name) directly…") : String(localized: "Connecting to \(name)…")
        #if DEBUG
        if trust.tls { print("home: dialing \(name) over TLS, \(DiscoveryPolicy.pin(trust) == .anyKey ? "any key" : "pinned")") }
        #endif
        let c = NWConnection(to: endpoint, using: params)
        // The hello first, written to `c` before it becomes the session's connection below: from
        // then on the session can send through the link before `.ready` (a coast's end as the
        // stream screen goes, the pointer's viewport 200 ms after a tear-down), and a send made
        // before `.ready` goes out once it is ready, in the order made. Sent at `.ready`, the hello
        // came after such a message, and a Mac with a device floor refuses a device whose first
        // message is not its hello. Over TLS (a TLS home door) the send waits for the handshake, so
        // the hello is the first message inside TLS.
        sendHello(on: c, pinned: Self.pinsSavedKey(trust))
        var wasReady = false   // the handler runs on `queue`, one state at a time
        c.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                // Ready again after waiting: the session reads `c` already (a second read loop would
                // split its messages), and its path is back.
                guard !wasReady else { self.sessionReadyAgain(c); return }
                wasReady = true
                let direct = peerToPeer && Self.runsPeerToPeer(c.currentPath)
                let path = c.currentPath
                let seen = trust.tls ? Self.keyShown(on: c, trust: trust) : nil
                DispatchQueue.main.async {
                    guard self.connection === c else { c.cancel(); return }   // replaced while connecting
                    self.connectedDirectly = direct
                    self.session?.route = direct ? .direct : .network
                    // An open door's session keeps the key its first connection saw: every later one pins it,
                    // and so does a reconnect after a tap under its name that sees none (`openKeys`).
                    if let t = self.session?.home { self.session?.home = DiscoveryPolicy.trust(t, readyWith: seen) }
                    self.sessionKeyKnown(seen)      // before its first message is acted on: which Mac this is
                    if let name = self.session?.bonjourName, let key = DiscoveryPolicy.reconnectKey(lost: self.session?.home) {
                        self.openKeys[name] = key
                    }
                    self.setRoute(from: path, fresh: true)
                    self.pathSignals = PathSignals()
                    self.lastPongAt = ProcessInfo.processInfo.systemUptime
                    self.sessionCameIn(ethernet)
                    if trust.tls {
                        self.awaitFirstList(c)   // connected at its first window list (`homeSessionReady`)
                    } else {
                        self.markConnected(endpoint: endpoint, name: name)
                    }
                }
                self.startMeasuring(c, remote: false)   // before the first read, so the first window is this connection's alone
                self.startReading(c)
            case .waiting(let e):
                print("connection waiting: \(e)")
                // Once `c` carries the session (a wired dial's too), waiting again means its path is gone.
                self.sessionWaiting(c)
                if let fallback {   // a wired dial that cannot go on (the cable just pulled, say)
                    DispatchQueue.main.async {
                        self.dialUnconstrained(after: c, fallback, name: name, macID: macID, trust: trust, row: row, why: "is waiting (\(e))")
                    }
                    return
                }
                // A TLS error while connecting (this device's pin refused the Mac's key, -9808): the
                // dial is over at once, and its end says what it means (`homeSessionEnded`).
                if trust.tls, RemoteTLS.status(of: e) != nil {
                    DispatchQueue.main.async {
                        guard self.connection === c, !self.connected else { return }
                        self.connectionLost(c, error: e)
                        c.cancel()
                    }
                    return
                }
                // A tap's dial says so; the automatic reconnect's keeps its own line (DiscoveryPolicy.
                // reconnectLine), which would otherwise flip with every dial.
                DispatchQueue.main.async {
                    if self.connection === c, self.reconnect == nil { self.status = String(localized: "Waiting for \(name)…") }
                }
                // A connection that never gets past waiting would block every reconnect path
                // (they all require `connection == nil`): give it five seconds, then let it go. Its
                // end is one dial that did not connect when it is the automatic reconnect's
                // (StreamClient+Remote's `sessionEnded`).
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                    guard let self, self.connection === c, !self.connected else { return }
                    c.cancel()
                }
            case .failed(let e):
                print("connection failed: \(e)")
                if let fallback {
                    // Queued before the cancel's .cancelled, whose connectionLost then finds `c`
                    // replaced by the unconstrained dial.
                    DispatchQueue.main.async {
                        self.dialUnconstrained(after: c, fallback, name: name, macID: macID, trust: trust, row: row, why: "failed (\(e))")
                    }
                } else {
                    self.connectionLost(c, error: e)
                }
                c.cancel()   // Network.framework releases a failed connection only once cancelled
            case .cancelled:
                // Either disconnect() cancelled it (state already cleaned up) or the host closed it.
                self.connectionLost(c)
            default:
                break
            }
        }
        refused.connection = c
        followRoute(of: c)
        connection = c        // before start: .ready can be delivered before the next line runs
        c.start(queue: queue)
        if reconnect == nil {
            // Not the automatic reconnect's dial (a tap's, the session after a pairing, `-SillConnect`):
            // its first window list within DiscoveryPolicy.tapDialDeadline, or it ends with words, so
            // "Connecting to…" never stays (a wired dial's fallback counts afresh from its own dial).
            DispatchQueue.main.asyncAfter(deadline: .now() + DiscoveryPolicy.tapDialDeadline) { [weak self] in
                guard let self, self.connection === c, !self.connected, self.reconnect == nil else { return }
                #if DEBUG
                print("session: \(name) not connected in \(DiscoveryPolicy.tapDialDeadline) s (\(c.state)); giving up")
                #endif
                self.connection = nil
                c.cancel()                                   // its .cancelled finds it replaced
                self.tearDown(status: DiscoveryPolicy.HomeCopy.noAnswer(mac: name))
                self.updateDiscovery()
            }
        }
        ethernetDialing = ethernet.map { (c, $0) }
        if let fallback {
            let wait = ethernet == nil ? DiscoveryPolicy.wiredWait : DiscoveryPolicy.ethernetWait
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                self?.dialUnconstrained(after: c, fallback, name: name, macID: macID, trust: trust, row: row,
                                        why: "did not connect in \(wait) s")
            }
        } else if reconnect != nil {
            // The automatic reconnect's dial (a tap clears `reconnect` first) must get ready. Every
            // look of the reconnect needs `connection == nil` (its remote dial too), so a dial that
            // never does would hold it for good, and one can: a row dialed as its registration goes
            // (Sill quit or died without a goodbye, the row's last second) leaves the Bonjour resolve
            // waiting with no end, in `.preparing`, where only `.waiting` has a limit (above), and so
            // does one to a Mac a Bonjour Sleep Proxy answers for (its record stays while the Mac
            // sleeps, issue #69), or a Mac stopped mid-handshake. Let go after reconnectDialWait,
            // the reconnect keeps what it was (its loss, its remote dials' timing, its count of
            // dials of the row), and looks again: the Mac's row listed by then (back under another
            // name, say) when DiscoveryPolicy.redialRow says, else its remote dial when due. Until
            // 2026-10 nothing looked again (tearDown never does), and a row that stayed listed was
            // dialled twice in all. A wired dial gets this through its fallback, which has none.
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.reconnectDialWait) { [weak self] in
                guard let self, self.connection === c, !self.connected, self.reconnect != nil, c.state != .ready else { return }
                #if DEBUG
                print("reconnect: \(name) not ready in \(Self.reconnectDialWait) s (\(c.state)); letting it go and looking again")
                #endif
                self.connection = nil
                c.cancel()                                                 // its .cancelled finds it replaced
                self.tearDown(status: self.status, restartSearch: false)
                self.reconnectIfListed()
            }
        }
        return true
    }

    /// The session is connected: at `.ready` for a plain door, at its first window list over TLS
    /// (`homeSessionReady`). The automatic reconnect's session (its `reconnect` is kept until now; a
    /// tap clears it) goes on with the last session's tour decision. The reconnect ends, the nearby
    /// search stops, and a session over AWDL or on Wi-Fi with the cable listed may move at once. Main
    /// thread.
    func markConnected(endpoint: NWEndpoint?, name: String) {
        sessionConnected(reconnected: reconnect != nil)
        reconnect = nil
        // Connected: no ask is left waiting (a pairing through a link's addresses leaves one), so the
        // home card never comes back for it with the connect screen.
        cancelHomeAsk(idleStatus: false)
        connected = true
        UnsentInput.sessionBegan()
        askedNearby = false
        sessionClock.began(at: Date())
        pinRefusedRows = []
        status = String(localized: "Connected to \(name)")
        updateDiscovery()   // stops the nearby browser; the network one keeps running
        #if DEBUG
        if let endpoint, let test = UserDefaults.standard.string(forKey: "SillMoveTest") {
            beginMoveTest(endpoint: endpoint, name: name, mode: test)
        }
        if let test = UserDefaults.standard.string(forKey: "SillPathTest") {
            beginPathTest(name: name, spec: test)
        }
        #endif
        moveToNetworkIfListed()   // over AWDL: the network may list this Mac already
        followBestPath()
    }

    /// A first dial, `c`, that has not connected: cancelled, and `fallback`, the row as listed,
    /// dialled unconstrained, as it was before the wired preference, once (it has no fallback of
    /// its own), under the status line the dial showed ("Reconnecting…" stays). Only while `c` is
    /// still the connection and not ready: a tap may have replaced it meanwhile, or it connected at
    /// the last moment. A Mac's Ethernet that did not answer is remembered (EthernetMisses). Main thread.
    private func dialUnconstrained(after c: NWConnection, _ fallback: NWEndpoint, name: String, macID: String?,
                                   trust: DiscoveryPolicy.HomeTrust, row: HomeRow?, why: String) {
        guard connection === c, !connected, c.state != .ready else { return }
        if let e = ethernetDialing, e.connection === c { ethernetMisses.missed(e.dial, at: ProcessInfo.processInfo.systemUptime) }
        #if DEBUG
        print("\(ethernetDialing?.connection === c ? "the dial of the Mac's Ethernet" : "wired dial") \(why); dialing unconstrained")
        #endif
        let shown = status
        // Cancels `c`, whose .cancelled finds it replaced; the same trust, so never plain for a TLS door.
        connect(to: fallback, name: name, macID: macID, trust: trust, row: row)
        status = shown
    }

    /// A move's connection (from AWDL, to the cable, to Wi-Fi, a reconnect over the cable): as the
    /// session's own connections are dialed (`sessionParameters`), never peer-to-peer (a move goes
    /// to the network), pinned to the key the session trusts. The move home's (`fromRemote`) has a
    /// trust of its own, the saved Mac's key pinned (`homeMoveTrust`: a remote session has no home
    /// trust, and its door is the remote one), and a pin refused ends it at once
    /// (`homeMovePinRefused` through `refused`, the connection these parameters are for), where a
    /// Bonjour row's connection would prepare again and again until the move's 5 s. Should this
    /// device's key be unreadable (it cannot be: the session's first connection was made with it,
    /// and it stays in memory), parameters that never connect, so the move fails as any failed move
    /// does and nothing goes out plain to a TLS door.
    private func moveParameters(_ kind: MoveKind, refused: WeakConnection) -> NWParameters {
        if kind == .fromRemote {
            if let trust = homeMoveTrust, let params = sessionParameters(trust, peerToPeer: false, onPinRefused: { [weak self] in
                guard let self, let c = refused.connection else { return }
                refused.connection = nil   // once per connection
                DispatchQueue.main.async { self.homeMovePinRefused(c) }
            }) { return params }
            return DeviceTLS.refusing(peerToPeer: false, queue: queue)
        }
        let trust = session?.home ?? .plain
        if let params = sessionParameters(trust, peerToPeer: false) { return params }
        return DeviceTLS.refusing(peerToPeer: false, queue: queue)
    }

    /// This device's hello (kind 23) but for its name and its app icon: its version, build, protocol and model description, built
    /// once. DEBUG: `-SillHelloVersion <v>` replaces the version, for a host's device floor under test.
    private static let helloBase: Hello = {
        var version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        #if DEBUG
        if let v = UserDefaults.standard.string(forKey: "SillHelloVersion"), !v.isEmpty { version = v }
        #endif
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        // The codecs of the Mac's sound it plays: a Mac sends kind 43 only to a device that lists one.
        // `files`: it takes files from the Mac (docs/files-plan.md §5.1): a Mac offers it the files its person sends
        // (asked about here first, unless Ask Before Receiving Files is off) and answers its Get Files.
        // `desktopPick`: it has Bring Windows to the Desktop (DesktopPick), so a Mac that says it too takes its launches as
        // plain picks, its own switch deciding (on, it sends kind 54 instead).
        // `sync`: it takes the Sill Folder's messages (docs/files-sync-plan.md §5), folders inside it too (2, §11); it
        // lists its folder only with its own Sync the Sill Folder on.
        // `gamepads`: it sends its game controllers and reads the Mac's answer (kind 55; GamepadPolicy), whatever its
        // own Game Controller switch says.
        // `stats`: it shows a Mac's own figures in its Stats for Nerds (kind 58, docs/stats-plan.md), asked for only while
        // its switch is on.
        var hello = Hello(appVersion: version, build: build, protocol: SillProtocol.current, device: ClientStatsReporter.deviceName,
                          audio: AudioCodec.devicePlays, offConsoleView: LockedMac.viewGeneration, files: FilePolicy.deviceTakes)
        hello.desktopPick = DesktopPick.generation
        hello.sync = SyncPolicy.current
        hello.gamepads = Gamepad.generation
        // Share Camera (docs/camera-plan.md §5): this device sends its camera as generation 1 and reads type 3, so
        // a Mac that takes cameras sends it kind 46's demands; whether the camera ever runs is the switch's.
        hello.camera = CameraCodec.generation
        hello.stats = StatsWire.generation
        // Connection Test: a Mac that takes part answers its steps with kind 62.
        hello.connectionTest = ConnectionTestWire.generation
        // Silence is not sent to it: a sound that wakes its output plays from its start (AudioOutput, AudioPlayout).
        hello.soundRests = AudioRest.generation
        // Keyboard for Text Fields: this device takes kind 64, whatever its own switch says (TextFocusAsk).
        hello.textFocus = TextFocus.generation
        // Its post-quantum identity (kind 66): 1 from iOS 26 on, 0 before, where iOS has no ML-DSA.
        hello.pqIdentity = QuantumIdentity.said
        return hello
    }()

    /// The hello for one connection: with this device's own name only when the connection is pinned to a saved
    /// Mac's key (`pinned`; CustomDeviceName.sent), and with the app icon this device shows now
    /// (AppIconNow, issue #495), both read as it is made, so a change since goes with it.
    /// `starts`: the connection begins a session, so Start on the Virtual Desktop goes with it while it is on
    /// (`desktopStart`, DesktopDisplays); not on a connection a running session moves to, which shows what it showed.
    /// `hdr`: this device's screen shows HDR (HDRScreen), so a Mac may send it a 10-bit picture.
    /// `virtual`: a quick launch goes to the Virtual Desktop, so the connection asks for it outright.
    static func helloPayload(pinned: Bool, starts: Bool = true, virtual: Bool = false) -> Data {
        var hello = helloBase
        if HDRScreen.shows { hello.hdr = HDRWire.generation }
        if starts, virtual { hello.desktopStart = DesktopDisplays.startOutright } else if starts, startsOnVirtualDesktop { hello.desktopStart = DesktopDisplays.startGeneration }
        hello.name = CustomDeviceName.sent(stored: UserDefaults.standard.string(forKey: CustomDeviceName.key), pinned: pinned)
        hello.appIcon = AppIconNow.name
        return Wire.encode(hello)
    }

    /// The hello, the first thing on every session connection, written straight to `c` before
    /// anything else can go out on it: a Mac with a device floor judges the device by its first
    /// message. A tap's, a reconnect's, a wired dial's and its fallback's as the connection is
    /// made, before it becomes the session's (`connect(to:)`: a send made before `.ready` waits
    /// for it, in order, and over TLS for the handshake, so it is the first message inside TLS); a
    /// move's as it is made (`startMove`: from AWDL, to the cable, to Wi-Fi, a rescue's reconnect,
    /// and each one's fallback; nothing else goes out on it before the hand-over); a remote dial's
    /// winner before it becomes the session's (`adopt`). Never on a pairing connection, whose one
    /// message is kind 19. Older Macs skip it. Any thread.
    private func sendHello(on c: NWConnection, pinned: Bool, starts: Bool = true) {
        let payload = Self.helloPayload(pinned: pinned, starts: starts, virtual: starts && quickOpenStartsOnVirtual)
        let message = StreamMessage(kind: .hello, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload)
        c.send(content: message.serialized(), completion: .contentProcessed { _ in })
        #if DEBUG
        if let hello = Wire.decode(Hello.self, from: payload) {
            print("hello: sent Sill \(hello.appVersion ?? "?") (\(hello.build ?? "?")), protocol \(hello.protocol ?? 0)\(hello.name == nil ? "" : ", with this device's name")\(hello.desktopStart == nil ? "" : ", starting on the Virtual Desktop")")
        }
        #endif
    }

    /// Whether a trust pins a saved Mac's key: a home connection with `.saved`; a remote one always is.
    static func pinsSavedKey(_ trust: DiscoveryPolicy.HomeTrust?) -> Bool {
        if case .saved = trust { return true }
        return false
    }

    /// The saved Mac this session is with, by the key its connection showed (StreamClient+Trust), else nil: what the
    /// session's title and the own name sent go by.
    var sessionPinnedMacID: String? { provenMacID }

    /// The session's title again (MacTitles.session): after its window list, and when a nickname changes.
    func retitleSession() {
        guard !listedMacName.isEmpty else { return }
        let title = MacTitles.session(listed: listedMacName, pinnedMacID: sessionPinnedMacID, nicknames: macNicknames)
        if macName != title { macName = title }
    }

    // MARK: Moving a session over AWDL to the network

    /// This session runs over peer-to-peer Wi-Fi and the network lists the same Mac by its Bonjour
    /// name: once it has for `moveAfter` without a break, move the session there
    /// (DiscoveryPolicy.moveToNetwork). The device is then on the Mac's network, where AWDL only
    /// costs; a reconnect can land on AWDL at home when the network browser stays silent for a
    /// while (2026-09-24, twice). Not before this connection's first window list, which names the
    /// host the move must reach again (`moveProbed`). Main thread.
    private func moveToNetworkIfListed() {
        moveCheck?.cancel()
        moveCheck = nil
        followSessionRow()
        guard connected, connectedDirectly, sessionListed, moving == nil, connection != nil,
              let mac = macs.first(where: { $0.name == sessionRowName && $0.route == .network }) else { return }
        // A transfer of files belongs to this connection: the move waits for its end (`filesMovesResume`).
        guard !DeviceFilesCopy.movesWait(out: fileOut, incoming: fileIn) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let decision = DiscoveryPolicy.moveToNetwork(listedSince: sightings.since[mac.name], lastAttempt: lastMoveAttempt,
                                                     refusedListing: refusedListing, now: now)
        if decision.move {
            move(to: mac)
        } else if let at = decision.recheckAt {
            let work = DispatchWorkItem { [weak self] in self?.moveToNetworkIfListed() }
            moveCheck = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
        }
    }

    /// Opens a network connection to `mac` beside the direct one, and hands the session over once
    /// its first window list shows it reaches the same host (`moveProbed`, `finishMove`): make
    /// before break. The Mac keeps a connected device throughout, so it never stops the stream,
    /// which it does at zero devices (a staged window would go home), and the new connection is
    /// sent the running stream: no connect screen, no Desktop restart. A network connection that
    /// fails, has not shown its host within 5 s, or reaches another Mac changes nothing: the
    /// session stays direct and the next try waits `moveRetry` (after another Mac, a new listing
    /// too). The row is dialled first as a tap dials it (`firstDial`: the cable, the Mac's Ethernet);
    /// that connection, not ready within DiscoveryPolicy.wiredWait (2.5 s; `ethernetWait`, 1 s), or
    /// failing or waiting (at once), does not end the move but gives way to the row as listed,
    /// dialled unconstrained with 5 s of its own (`moveUnconstrained`), so a move whose wired dial
    /// did not connect can take up to 7.5 s in all. It is a move up, so `followBestPath` counts its
    /// hysteresis from it. Main thread.
    private func move(to mac: FoundMac) {
        guard let endpoint = mac.endpoint else { return }
        let now = ProcessInfo.processInfo.systemUptime
        lastMoveAttempt = now
        lastMoveUp = now
        status = String(localized: "Switching to Wi\u{2011}Fi…")
        if let first = firstDial(for: mac) {
            #if DEBUG
            print("discovery: moving the session to the network on \(first.via)")
            #endif
            startMove(to: first.endpoint, kind: .fromDirect, fallback: endpoint, ethernet: first.ethernet)
        } else {
            #if DEBUG
            print("discovery: moving the session to the network")
            #endif
            startMove(to: endpoint, kind: .fromDirect, fallback: nil)
        }
    }

    // MARK: Moving a remote session home

    /// A move home is under way (`fromRemote`). Main thread.
    var moveHomeUnderWay: Bool { moving?.kind == .fromRemote }

    /// This session runs through the remote door (a saved Mac dialed away from home) and the network
    /// lists that same Mac, by its Mac ID (a TXT tag this device resolves), never by name: once it has
    /// for DiscoveryPolicy.moveAfter without a break, move the session home to the network door
    /// (DiscoveryPolicy.moveHome), by the make-before-break move from AWDL, over the door's TLS pinned
    /// to the saved Mac's key (DiscoveryPolicy.moveHomeTrust: never plain; a plain door, a Mac that
    /// removed this device or one to pair with again keeps the session remote). The row is chosen one
    /// by one among those with the Mac's tag (DiscoveryPolicy.moveHomeRow, `homeMoveRows`): a plain
    /// door is passed over, a row found not to be the Mac is not dialed again while listed, and the
    /// fewest tries go first, so a look-alike replaying the tag cannot keep the session from the Mac's
    /// own row (the merge's review, 2026-10-08). The Mac then runs the home quality in one restart,
    /// at this device's full rate (docs/remote-bundle-plan.md §7). Never
    /// for a session made with Connect Remotely (it tests the VPN path from home), never to a Direct
    /// row (not home), never beside another move, and not before the session's first window list and
    /// its own verified kind 18. Main thread.
    func moveHomeIfListed() {
        homeMoveCheck?.cancel()
        homeMoveCheck = nil
        // A row no longer listed is forgotten, its refusal and its tries: listed again, it is tried afresh.
        homeMoveRows = homeMoveRows.keeping(listed: Set(macs.filter { $0.route == .network }.map(\.id)))
        guard connected, let s = session, s.route.isRemote, s.why != .connectRemotely, sessionListed, moving == nil, !sessionDead,
              connection != nil, homeInfo.latest != nil, let id = s.macID, let saved = savedMac(id) else { return }
        // A transfer of files belongs to this connection: the move home waits for its end.
        guard !DeviceFilesCopy.movesWait(out: fileOut, incoming: fileIn) else { return }
        // Every network row whose tag names the session's saved Mac, by row: one not refused, at a door
        // that speaks TLS, dialed pinned to the saved Mac's key, never plain, never an ask (a plain door
        // is passed over; a Mac that removed this device or has a new key keeps the session remote).
        let rows = macs.filter { $0.route == .network && $0.macID == id }
        guard let pick = DiscoveryPolicy.moveHomeRow(rows: rows.map { (id: $0.id, door: $0.door) }, known: homeMoveRows,
                                                     revoked: saved.revoked == true, newKey: saved.newKey == true,
                                                     savedPin: saved.fingerprintData),
              let mac = rows.first(where: { $0.id == pick.id }) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let listing = savedSightings.since[id]
        let failures = failedHomeMoves.map { $0.listing == listing ? $0.count : 0 } ?? 0
        let decision = DiscoveryPolicy.moveHome(listedSince: listing, lastAttempt: lastHomeMove, failures: failures, now: now)
        if decision.move {
            moveHome(to: mac, listing: listing, trust: pick.trust)
        } else if let at = decision.recheckAt {
            #if DEBUG
            if failures == 0, homeMoveAnnounced != listing {
                homeMoveAnnounced = listing
                print("remote: \(mac.name) (\(id)) is on this network: moving the session home in \(String(format: "%.1f", at - now)) s")
            }
            #endif
            let work = DispatchWorkItem { [weak self] in self?.moveHomeIfListed() }
            homeMoveCheck = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
        }
    }

    /// Opens a network connection to the saved Mac's row beside the remote one (`firstDial`: the cable
    /// or the Mac's Ethernet first, as a tap dials it), with `trust`, TLS pinned to the saved Mac's key, its
    /// hello first inside TLS (`startMove`), sends it the home viewport, reads it to its window list
    /// and kind 18 (`probeMove`, `moveProbed`), and hands the session over with a fence
    /// (`finishMove`). It counts as a move up for `followBestPath`. Main thread.
    private func moveHome(to mac: FoundMac, listing: Double?, trust: DiscoveryPolicy.HomeTrust) {
        guard let endpoint = mac.endpoint else { return }
        let now = ProcessInfo.processInfo.systemUptime
        lastHomeMove = now
        lastMoveUp = now
        homeMoveRows.tries[mac.id, default: 0] += 1
        homeMoveListing = listing
        homeMoveName = mac.name
        homeMoveTrust = trust
        homeMoveRow = HomeRow(id: mac.id, tagNamed: true)
        homeInfo.moveStarted()
        homeMoveViewport = lastViewport.map { v -> Viewport in
            var home = v
            home.fps = StreamClient.wantedFPS(own: ownFrameRate)
            return home
        }
        if let first = firstDial(for: mac) {
            #if DEBUG
            print("remote: moving the session home on \(first.via)")
            #endif
            startMove(to: first.endpoint, kind: .fromRemote, fallback: endpoint, ethernet: first.ethernet)
        } else {
            #if DEBUG
            print("remote: moving the session home (the row as listed)")
            #endif
            startMove(to: endpoint, kind: .fromRemote, fallback: nil)
        }
    }

    /// The move home's kind 18 speaks for the saved Mac this session is with: its signature checks, the
    /// key that signed it is the saved pin, its Mac ID is the session's, and it is at least as new as
    /// the newest one this remote session had received when the move started (DiscoveryPolicy.
    /// HomeMoveInfo's floor; the Mac signs one afresh for every catalog). Main thread.
    private func homeInfoChecks(_ signed: SignedMacInfo?) -> Bool {
        guard let verified = signed?.verified(), let id = session?.macID, let saved = savedMac(id),
              saved.fingerprintData == verified.fingerprint, verified.info.macID == id else { return false }
        return homeInfo.accepts(verified.info.issuedAt)
    }

    /// The move home's pinned dial met another key (-9808, DeviceTLS's `onPinRefused`): not the
    /// saved Mac, whose key this session holds through the remote door right now, so nothing is
    /// paired again (DiscoveryPolicy.afterPinRefused is a session dial's, and a new key there would
    /// end this working session's Mac): a look-alike replaying the Mac's tag, or another Mac. Its row
    /// is refused as another launch's is (`refuseHomeMove`: not dialed again while listed), and the
    /// session stays remote unless another row with the Mac's tag is the Mac. Main thread.
    private func homeMovePinRefused(_ c: NWConnection) {
        guard let move = moving, move.connection === c, move.kind == .fromRemote else { return }
        refuseHomeMove(c, why: "\(homeMoveName ?? hostName) on the network answered with another key (-9808)")
    }

    /// Forgets what a remote session knew of its move home (a new session, or none). Main thread.
    private func resetHomeMove() {
        homeMoveCheck?.cancel()
        homeMoveCheck = nil
        lastHomeMove = nil
        failedHomeMoves = nil
        homeMoveRows = DiscoveryPolicy.HomeRows()
        homeMoveListing = nil
        homeMoveName = nil
        homeMoveViewport = nil
        homeMoveTrust = nil
        homeMoveRow = nil
        homeInfo = DiscoveryPolicy.HomeMoveInfo()
        #if DEBUG
        testHomeRows = []
        homeMoveAnnounced = nil
        #endif
    }

    #if DEBUG
    /// `-SillMoveHomeTest to:HOST:PORT|refused|other:PORT` with `-SillDialSaved 1` (docs/remote-bundle-
    /// plan.md S4): a second after the remote session's first window list, the saved Mac is listed as
    /// a network row with the session's Mac ID at a door that requires pairing, so the move home runs
    /// for real against a synthetic host (`SillHost --synthetic --remote --pairing`, its remote door
    /// counting loopback as a VPN, SILL_TEST_REMOTE_ORIGIN=vpn, and its home door at home, speaking
    /// TLS: the move dials it pinned to the saved Mac's key). `to:` lists that address (the host's home
    /// door, 127.0.0.1:PORT); `refused` lists port 1 of the remote session's own host, where nothing
    /// listens (each try fails; the back-off); `other:PORT` that host's PORT, another synthetic host:
    /// another launch (the same identity) or another key, refused once and not again while listed.
    /// Main thread.
    private func beginMoveHomeTest(_ mode: String) {
        guard session?.route.isRemote == true, let id = session?.macID, testHomeRows.isEmpty,
              let host = session?.candidate?.host else { return }
        let listed: NWEndpoint
        if mode == "refused" {
            listed = .hostPort(host: NWEndpoint.Host(host), port: 1)
        } else if mode.hasPrefix("other:"), let number = UInt16(mode.dropFirst(6)), let port = NWEndpoint.Port(rawValue: number) {
            listed = .hostPort(host: NWEndpoint.Host(host), port: port)
        } else if mode.hasPrefix("to:"), let address = Self.address(String(mode.dropFirst(3))) {
            listed = address
        } else {
            print("remote: move home test: \(mode)? (to:HOST:PORT, refused or other:PORT)")
            return
        }
        // A name of its own: on this Mac the simulator's browser also lists Sill.app under the Mac's
        // name, and a row of the same name would hide this one.
        let name = hostName + " (home test)"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.connected, self.session?.route.isRemote == true else { return }
            self.testHomeRows = [(name, listed, id)]
            print("remote: move home test: \(name) (\(id)) listed on the network at \(listed)")
            self.discoveryChanged()
        }
    }
    #endif

    /// The move's connection, to `endpoint`, with its own 5 s. With a `fallback` its first dial is
    /// pinned to an interface (the cable, for a move from AWDL to a Wired row; Wi-Fi, for a move off
    /// the cable), and gives way to `fallback` dialled unconstrained when not ready within
    /// DiscoveryPolicy.wiredWait, or unable to go on (`moveUnconstrained`). A move to the cable has
    /// none (the row as listed could be Wi-Fi again, and never Wi-Fi to Wi-Fi): its wired dial not
    /// ready within wiredWait, or unable to go on, ends the move (`giveUpMove`), and so does one from
    /// the Mac's Wi-Fi to its Ethernet. `ethernet`: the dial is the Mac's Ethernet's, which has
    /// `ethernetWait`. Main thread.
    private func startMove(to endpoint: NWEndpoint, kind: MoveKind, fallback: NWEndpoint?, ethernet: DiscoveryPolicy.EthernetDial? = nil) {
        let refused = WeakConnection()
        let c = NWConnection(to: endpoint, using: moveParameters(kind, refused: refused))
        refused.connection = c
        // Its own hello first, written to `c` as it is made, as `connect(to:)` does: every move's
        // connection (from AWDL, to the cable, to Wi-Fi, a rescue's, each fallback's) is a new
        // session connection to the Mac, and a Mac with a device floor judges it by its first
        // message (inside TLS at a TLS home door). Nothing else goes out on it before the
        // hand-over: what the session sends meanwhile waits in SessionLink (a fence, a hold), which
        // releases it onto `c` only after.
        sendHello(on: c, pinned: Self.pinsSavedKey(kind == .fromRemote ? homeMoveTrust : session?.home), starts: false)
        moving = Move(connection: c, kind: kind, ethernet: ethernet)
        // A move up gives up; a reconnect over the cable (`sessionDead`) has the row as listed for
        // its fallback instead, whose own dial has the move's 5 s.
        let givesUp = (kind == .toCable || kind == .toEthernet) && !sessionDead
        // The move home's first message after the hello, at `.ready` and before the probe: the home
        // viewport, straight to `c` (not through SessionLink: a viewport reorders no input, and the
        // Mac keeps a rate per connection). It is the new connection's first viewport, which the Mac
        // waits for to take the home quality and this device's full rate in one restart. Built here,
        // on the main thread (UIScreen, `lastViewport`).
        let homeViewport: Data? = kind == .fromRemote
            ? homeMoveViewport.map { StreamMessage(kind: .viewport, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                                   payload: Wire.encode($0)).serialized() }
            : nil
        var wasReady = false   // the handler runs on `queue`, one state at a time
        // One handler for both lives of `c`: until it takes over, `moveEnded` acts (it checks
        // `moving`); after, `connectionLost` and `sessionWaiting` do (they check `connection`).
        c.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                guard !wasReady else { self.sessionReadyAgain(c); return }   // as in `connect`
                wasReady = true
                if let homeViewport { c.send(content: homeViewport, completion: .contentProcessed { _ in }) }
                self.probeMove(c, untilMacInfo: kind == .fromRemote)
            case .waiting(let e):
                self.sessionWaiting(c)
                if let fallback {
                    DispatchQueue.main.async { self.moveUnconstrained(after: c, fallback, why: "is waiting (\(e))") }
                } else if givesUp {
                    DispatchQueue.main.async { self.giveUpMove(c, why: "is waiting (\(e))") }
                }
            case .failed(let e):
                print(kind == .fromDirect ? "move to the network failed: \(e)"
                      : kind == .fromRemote ? "remote: the move home's connection failed: \(e)" : "path: the move's connection failed: \(e)")
                if let fallback {   // queued first: the moveEnded below then finds the move gone on
                    DispatchQueue.main.async { self.moveUnconstrained(after: c, fallback, why: "failed (\(e))") }
                }
                c.cancel()
                self.connectionLost(c, error: e)
                DispatchQueue.main.async { self.moveEnded(c) }
            case .cancelled:
                self.connectionLost(c)
                DispatchQueue.main.async { self.moveEnded(c) }
            default:
                break
            }
        }
        followRoute(of: c)   // from the hand-over on
        c.start(queue: queue)
        let wait = ethernet == nil ? DiscoveryPolicy.wiredWait : DiscoveryPolicy.ethernetWait
        if let fallback {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                self?.moveUnconstrained(after: c, fallback, why: "did not connect in \(wait) s")
            }
        } else if givesUp {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                self?.giveUpMove(c, why: "did not connect in \(wait) s")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.moving?.connection === c else { return }
            // Not taken over in 5 s: the session stays where it is. The move ends before `c` is
            // cancelled: a `.ready` can still be delivered after the cancel, and a list read meanwhile
            // must find the move over (`moveProbed` checks `moving`) rather than hand the session to
            // a dead connection.
            self.moveEnded(c)
            c.cancel()
        }
    }

    /// The move's pinned dial, `c`, has not connected: the move goes on over the network row as
    /// listed, dialled unconstrained, once, with 5 s of its own, and `c` is cancelled. Only while
    /// `c` is still the move's and not ready. Main thread.
    private func moveUnconstrained(after c: NWConnection, _ fallback: NWEndpoint, why: String) {
        guard let move = moving, move.connection === c, c.state != .ready else { return }
        if let e = move.ethernet { ethernetMisses.missed(e, at: ProcessInfo.processInfo.systemUptime) }
        #if DEBUG
        let first = move.ethernet == nil ? "the cable" : "the Mac's Ethernet"
        switch move.kind {
        case .fromRemote: print("remote: the move home's dial on \(first) \(why); dialing the row as listed")
        case .fromDirect: print("discovery: the move on \(first) \(why); moving unconstrained")
        case .toCable, .toEthernet: print("path: the dial on \(first) \(why); dialing the row as listed")
        case .toWifi: print("path: the dial on \(move.ethernet == nil ? "Wi\u{2011}Fi" : first) \(why); dialing the row as listed")
        }
        #endif
        startMove(to: fallback, kind: move.kind, fallback: nil)   // `moving` from here: `c`'s moveEnded does nothing
        c.cancel()
    }

    /// A move to the cable, or to the Mac's Ethernet, whose dial, `c`, has not connected: the move ends,
    /// the session stays on Wi-Fi, and `c` is cancelled. Only while `c` is still the move's and not
    /// ready. Main thread.
    private func giveUpMove(_ c: NWConnection, why: String) {
        guard moving?.connection === c, c.state != .ready else { return }
        #if DEBUG
        print("path: the dial on \(moving?.ethernet == nil ? "the cable" : "the Mac's Ethernet") \(why)")
        #endif
        moveEnded(c)   // before the cancel, as at the move's 5 s
        c.cancel()
    }

    /// On `queue`, once the network connection is ready: reads it up to its first window list,
    /// keeping every message for the session's read loop to replay should it take over, and hands
    /// the list's host to `moveProbed`. Ticks, frames or a broadcast can come before the list: the
    /// Mac adds a connection to its broadcasts before its catalog goes out. A goodbye (kind 22)
    /// before the list goes to `moveSaidGoodbye`, and the reading goes on to the Mac's close. A read
    /// that fails, a message cut short, or one bigger than the session's reader takes
    /// (MessageReader's caps), cancels `c`, which ends the move (`moveEnded`). Its own reads, whole
    /// messages at a time: its 5 s bound it, and it reads only up to the first window list. The move
    /// home (`untilMacInfo`) hands that list to `homeListProbed`, which reads on (`listed`: its launch
    /// ID) to the kind 18 that follows it when it comes from this session's launch (the catalog's
    /// order is 2, 16, 18: a millisecond more), and `moveProbed` checks that against the saved Mac.
    private func probeMove(_ c: NWConnection, kept: [(header: StreamHeader, payload: Data)] = [], untilMacInfo: Bool = false,
                           listed: String?? = nil) {
        c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            guard let data, let header = StreamMessage.parseHeader(data) else {
                if isComplete || error != nil { c.cancel() }
                return
            }
            // The session reader's caps (docs/remote-access-plan.md §3.7): nothing a Sill host sends
            // is bigger, and waiting for what such a header announces would hold whatever follows
            // until the move's 5 s run out.
            let cap = StreamMessage.maxHostPayload(for: header.kind)
            guard header.payloadLength <= cap else {
                print("move to the network: closing, the host announced a \(header.payloadLength)-byte message (kind \(header.kind.rawValue))")
                c.cancel()
                return
            }
            let next = { (payload: Data) in
                let kept = kept + [(header, payload)]
                if header.kind == .goodbye {
                    // Queued on main before the `.cancelled` that the Mac's close brings (read on
                    // below), so `moveEnded` finds what it said. One that does not decode is a
                    // reason this build does not know, as in `handle`.
                    let goodbye = Wire.decode(Goodbye.self, from: payload) ?? Goodbye(reason: "")
                    DispatchQueue.main.async { self.moveSaidGoodbye(c, goodbye) }
                }
                if untilMacInfo, let host = listed {
                    // The move home: after the window list, read on to kind 18.
                    guard header.kind == .macInfo else { self.probeMove(c, kept: kept, untilMacInfo: true, listed: listed); return }
                    let signed = Wire.decode(SignedMacInfo.self, from: payload)
                    DispatchQueue.main.async { self.moveProbed(c, kept: kept, host: host, macInfo: signed) }
                    return
                }
                guard header.kind == .windowList else { self.probeMove(c, kept: kept, untilMacInfo: untilMacInfo, listed: listed); return }
                guard let list = Wire.decode(WindowList.self, from: payload) else { c.cancel(); return }
                if untilMacInfo { DispatchQueue.main.async { self.homeListProbed(c, kept: kept, host: list.launchID) }; return }
                DispatchQueue.main.async { self.moveProbed(c, kept: kept, host: list.launchID) }
            }
            if header.payloadLength == 0 { next(Data()); return }
            c.receive(minimumIncompleteLength: header.payloadLength, maximumLength: header.payloadLength) { data, _, isComplete, error in
                // As in MessageReader: fewer bytes than announced is the connection ending
                // mid-message, never a message to keep.
                guard let data, data.count == header.payloadLength else {
                    if isComplete || error != nil || data != nil { c.cancel() }
                    return
                }
                next(data)
            }
        }
    }

    /// The move home's first window list is in: another launch of Sill, or another Mac, is refused at
    /// once (a host without an identity sends no kind 18 to wait for); the same launch is read on
    /// to its kind 18 (`probeMove`, then `moveProbed`). Main thread.
    private func homeListProbed(_ c: NWConnection, kept: [(header: StreamHeader, payload: Data)], host: String?) {
        guard let move = moving, move.connection === c else { c.cancel(); return }   // given up meanwhile
        guard c.state == .ready else { c.cancel(); return }                          // its moveEnded follows
        guard DiscoveryPolicy.sameHost(sessionHost, host) else {
            refuseHomeMove(c, why: "\(hostName) on the network is another launch of Sill, or another Mac")
            return
        }
        probeMove(c, kept: kept, untilMacInfo: true, listed: .some(host))
    }

    /// A row the move home found not to be this session's Mac: not dialed again while it is listed
    /// (DiscoveryPolicy.HomeRows); another row with the Mac's tag is tried at once. Main thread.
    private func refuseHomeMove(_ c: NWConnection, why: String) {
        print("remote: move home refused: \(why)")
        if let row = homeMoveRow { homeMoveRows.refused.insert(row.id) }
        c.cancel()   // moveEnded, from .cancelled
    }

    /// The move's connection's first window list is in: the session goes over if the list comes
    /// from the host this session runs on (DiscoveryPolicy.sameHost). Main thread.
    private func moveProbed(_ c: NWConnection, kept: [(header: StreamHeader, payload: Data)], host: String?,
                            macInfo: SignedMacInfo? = nil) {
        guard let move = moving, move.connection === c else { c.cancel(); return }   // given up meanwhile (its 5 s, a new session)
        // Failed since its list came: its handler's `moveEnded` follows, so `moving` is left for it.
        guard c.state == .ready else { c.cancel(); return }
        if move.kind == .fromRemote {
            // The same launch of Sill, and a kind 18 the saved Mac signed at least as recently as this
            // session's own when the move began. The handshake, pinned to the saved Mac's key, has
            // proved the Mac already (pairing at home: the home door speaks TLS, and nothing of this
            // device reaches another key); this says it a second time, for a millisecond: a TXT tag
            // and a kind 18 captured before this session are not enough either way.
            let why: String?
            if !DiscoveryPolicy.sameHost(sessionHost, host) {
                why = "\(hostName) on the network is another launch of Sill, or another Mac"
            } else if !homeInfoChecks(macInfo) {
                why = "the home door's kind 18 is not this Mac's, or older than this session's"
            } else {
                why = nil
            }
            if let why {
                refuseHomeMove(c, why: why)
                return
            }
            finishMove(c, kind: move.kind, kept: kept)
            return
        }
        guard DiscoveryPolicy.sameHost(sessionHost, host) else {
            if move.kind == .fromDirect {
                // Another Mac of this name, on the network while this one is reached over AWDL: the
                // two share no link, so mDNS renamed neither. Not tried again while that listing lasts.
                print("move to the network refused: \(hostName) on the network is another Mac")
                refusedListing = sightings.since[sessionRowName]
            } else {
                // Sill relaunched on the Mac, most likely: the session's own connection is to the
                // launch that went, and the reconnect joins the new one when that connection ends.
                // Or another Mac of this name on the cable: a move up does not try that listing of
                // the cable again (DiscoveryPolicy's `refusedCable`).
                print("path: move refused: \(hostName) there is another Mac, or another launch of Sill")
                if move.kind == .toCable, !sessionDead { refusedCable = upListing }
                if move.kind == .toEthernet { refusedEthernet = ethernetListing }
            }
            c.cancel()   // moveEnded, from .cancelled
            return
        }
        finishMove(c, kind: move.kind, kept: kept)
    }

    /// The Mac said goodbye on the move's connection before its first window list: it closes that
    /// connection unserved (a device floor above this build refused it, "update", or Sill is
    /// quitting), and its close ends the move (`moveEnded`) right after this. A session whose own
    /// connection has gone (`sessionDead`: a rescue's reconnect, or a move to Wi-Fi that carries
    /// it) then ends as a refusal on any connection ends (StreamClient+Remote's `sessionEnded`): with
    /// the Mac's words, and without dialling that Mac again unless the goodbye asks for it. A
    /// session still running stays where it is, and a move up does not try the listing that
    /// refused it again while that lasts, as with another Mac (`moveProbed`). Main thread.
    private func moveSaidGoodbye(_ c: NWConnection, _ goodbye: Goodbye) {
        guard let move = moving, move.connection === c else { return }   // given up meanwhile
        let reason = goodbye.reason.isEmpty ? "unreadable" : goodbye.reason
        if sessionDead {
            print("path: the Mac said goodbye (\(reason)) on the new connection: the session ends with its words")
            self.goodbye = goodbye
            return
        }
        switch move.kind {
        case .fromRemote:
            print("remote: move home refused: \(homeMoveName ?? hostName) on the network said goodbye (\(reason))")
            if let row = homeMoveRow { homeMoveRows.refused.insert(row.id) }
        case .fromDirect:
            print("move to the network refused: \(hostName) on the network said goodbye (\(reason))")
            refusedListing = sightings.since[sessionRowName]
        case .toCable:
            print("path: move refused: \(hostName) on the cable said goodbye (\(reason))")
            refusedCable = upListing
        case .toEthernet:
            print("path: move refused: \(hostName) on its Ethernet said goodbye (\(reason))")
            refusedEthernet = ethernetListing
        case .toWifi:
            print("path: move refused: \(hostName) on Wi\u{2011}Fi said goodbye (\(reason))")
        }
    }

    /// The move's connection reaches this session's host: it takes the session over and the old one
    /// closes. The session reads it at once (first what `probeMove` kept). What this device sends
    /// waits until the Mac has read everything sent on the old connection (SessionLink's fence): a
    /// release sent now must not overtake its press still on the slow link. So for a move up (from
    /// AWDL, or to the cable) even when iOS has said the old connection's path is gone, which can
    /// pass: a fence that never comes back is let go after `fenceTimeout`. Not for a move to Wi-Fi,
    /// whose old path is gone, nor when the old connection is (a reconnect): what waited since the
    /// move began (SessionLink's hold) goes out on the new connection at once, and the old one is
    /// dropped with whatever it still held, which must not reach the Mac late should its path come
    /// back. What any new connection starts afresh starts afresh here too, the screen aside: the
    /// Mac's settings come again on this connection (the ledger's rule 7), the Desktop rule starts
    /// over, and the panel gives the first state its two seconds. Main thread.
    private func finishMove(_ c: NWConnection, kind: MoveKind, kept: [(header: StreamHeader, payload: Data)]) {
        let ethernet = moving?.ethernet
        moving = nil
        // The session this move was for must still run: over AWDL for a move from AWDL (a direct
        // session that ended meanwhile reconnects by itself, to the network row), not over it for
        // `followBestPath`'s, and through the remote door for the move home.
        guard connected, let old = connection, connectedDirectly == (kind == .fromDirect),
              kind != .fromRemote || session?.route.isRemote == true else { c.cancel(); return }
        // From here `c` is the session's: the old connection's pings and one-second windows stop at
        // their next turn, since each checks that it is still `connection`, and its read loop goes on
        // only until the fence's pong (`deliver`), or stops at once without a fence.
        let reconnected = sessionDead
        let fenced = kind != .toWifi && !reconnected
        // Which Mac this is, by the new connection's own key, before it takes the session over: what the person shares goes
        // on without a gap, and nothing goes to another Mac.
        sessionKey = Self.keyShown(on: c, trust: kind == .fromRemote ? homeMoveTrust : session?.home)
        link.prove(c, provenMacID != nil)
        if fenced {
            let nonce = withUnsafeBytes(of: UInt64.random(in: .min ... .max)) { Data($0) }
            let fencePing = StreamMessage(kind: .ping, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: nonce)
            link.handOver(from: old, to: c, fencePing: fencePing.serialized(), nonce: nonce)
        } else {
            let released = link.adopt(c)
            old.forceCancel()
            closeSoon(released?.close ?? [])
            resumeSource = active == .none ? nil : active
            #if DEBUG
            let waiting = (released?.waiting ?? 0) > 0 ? " (\(released!.waiting) wait for an earlier hand-over's fence)" : ""
            print("path: no fence (the old connection\(reconnected ? " is gone" : "'s path is gone")): \(released?.held ?? 0) held messages went out on the new connection\(waiting)")
            #endif
        }
        // The microphone's offer, with the recording's epoch, goes again on the new connection (behind the fence).
        microphoneMoved()
        // The Mac takes the new connection for a new device and reports the pointer to it at once,
        // having read nothing on it: while this device had the pointer, that report is its own doing
        // and must not bring up the Mac's arrow (docs/pointer-visibility-plan.md §7.3). Its control
        // carries over until its first input there (SessionLink has restarted the count already).
        if pointerFeed.handedOver() {
            #if DEBUG
            print("pointer: carried over to the new connection; this device keeps the pointer")
            #endif
        }
        if kind == .toCable, !reconnected { failedUps = nil }   // a move up that completed: the back-off starts again
        if kind == .fromRemote {
            // Home: the session is a network one from here, its route line gone and its readout's
            // word read from the new connection (below). Its liveness and pings are the home rule's
            // (`startMeasuring(remote: false)`). Its connections from now on, a move to the cable or
            // to Wi-Fi included, are pinned to the saved Mac's key as the move's were (`session.home`,
            // `moveParameters`), and how it ends is a session at home's (StreamClient+Home's
            // `homeSessionEnded`: a goodbye "removed" revokes, the Mac's key pinned); the row it came
            // to is its row. The saved Mac's home door speaks TLS: never dialed plain again.
            session?.candidate = nil
            if let name = homeMoveName { session?.bonjourName = name; hostName = name }
            session?.home = homeMoveTrust
            session?.row = homeMoveRow
            session?.endpoint = c.endpoint
            if let id = session?.macID, let next = SavedMacs.seenOverTLS([id], in: savedMacs) {
                savedMacs = next
                persistSavedMacs()
            }
            remoteRoute = nil
            sound.setAway(false)   // the jitter cover takes home's bounds, and nothing else resets (rules 2 and 7)
            homeInfo = DiscoveryPolicy.HomeMoveInfo()
            failedHomeMoves = nil
            homeMoveTrust = nil
            homeMoveRow = nil
        }
        connectedDirectly = false
        session?.route = .network
        sessionDead = false
        pathSignals = PathSignals()
        lastPongAt = ProcessInfo.processInfo.systemUptime
        sessionCameIn(ethernet)
        setRoute(from: c.currentPath, fresh: true)   // the new connection's, which carries the session now
        status = String(localized: "Connected to \(hostName)")
        soundAcrossMove = sendsSound
        settings.reset()
        resetSetupCarry()
        hdrNotice = HDRNotice()
        settingsProblem = nil
        settingsExpiry?.cancel()
        settingsExpiry = nil
        lastRttMaxMs = nil
        sessionClock.moved(at: Date())
        lastAutoDesktop = .distantPast
        desktopRecheck?.cancel()           // the new connection's first list decides afresh
        desktopRecheck = nil
        #if DEBUG
        switch kind {
        case .fromRemote: print(reconnected ? "remote: the session carried on over the move home (its remote connection went)" : "remote: the session moved home")
        case .fromDirect: print("discovery: the session moved to the network")
        case .toCable: print(reconnected ? "path: the session carried on over a new connection (the cable's dial)" : "path: the session moved to the cable")
        case .toEthernet: print("path: the session moved to the Mac's Ethernet")
        case .toWifi: print("path: the session moved to \(ethernet == nil ? "Wi\u{2011}Fi" : "the Mac's Ethernet")")
        }
        #endif
        queue.async {
            self.startMeasuring(c, remote: false)
            for m in kept { self.handle(m.header, m.payload, from: c) }
            self.startReading(c)
        }
        // The Mac keeps a frame rate per connection: this one's viewport is the first thing the new
        // connection carries once the fence is down, and the old one closes half a second after
        // that (`fenceEnded`), so the stream's rate never falls back to the default. After the move
        // home, the home viewport it already sent at `.ready` (a lower away rate would take the
        // new connection's rate down, and StreamScreen's re-send on `remoteRoute` up again: two more
        // restarts); through `sendViewport` it becomes `lastViewport`, and the Mac finds it unchanged.
        if let v = kind == .fromRemote ? (homeMoveViewport ?? lastViewport) : lastViewport { sendViewport(v) }
        if kind == .fromRemote { homeMoveViewport = nil }
        // Stats for Nerds: the Mac keeps an ask per connection, so the new one asks again.
        statsAsked = false
        updateStatsAsk()
        // And what this device takes: the new connection starts with everything.
        takesSaid = .everything
        updateTakes()
        // Keyboard for Text Fields: likewise, a connection starts on, so a switch that is off is said again; so is the ask
        // for the kind of place.
        textField = TextFocus(editable: false)
        textFocusPlaces = false
        textFocusStopped = false
        updateTextFocusAsk()
        // The Mac sends its menus only to a connection that asked, and answers a request on the
        // connection it came on, which the session no longer reads: the menus waiting settle, and
        // the new connection asks for the top level (the same Mac: its menus stay meanwhile).
        menusMoved()
        // The Mac keeps the clipboard's subscription per connection: the new one subscribes too.
        clipboardMoved()
        // And knows a camera's offer per connection: the new one hears it again (StreamClient+Camera).
        cameraMoved()
        // And this device's game controllers per connection: the list goes again on the new one, or a controller nobody
        // touches is unplugged from the game 10 s after the old one closes (StreamClient+Gamepad).
        gamepads.connectionChanged()
        // And that this device's fingers are fingers (kind 57), per connection.
        nativeTouchAsked = false
        nativeTouchChanged()
        // Its settings come afresh on this connection too, read by which Mac it is (StreamClient+Trust).
        settingsAsSent = nil
        macTrustChanged(always: true)
        if fenced {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.fenceTimeout) { [weak self] in
                guard let self, let released = self.link.release(old) else { return }
                self.fenceEnded(old, released, why: kind == .fromDirect ? "no pong on the direct connection"
                                : kind == .fromRemote ? "no pong on the remote connection" : "no pong on the old connection")
            }
        }
        updateDiscovery()
        followBestPath()
    }

    /// A move's fence is down: the Mac has read everything sent on the direct connection (or it
    /// closed, or never answered), and what waited has gone out on the network connection, unless
    /// another fence or a hold still stands (two hand-overs in a row). The old connections close
    /// once what waited has gone out (`Released.close`). Any thread.
    private func fenceEnded(_ old: NWConnection, _ released: SessionLink.Released, why: String) {
        #if DEBUG
        let waiting = released.waiting > 0 ? " (\(released.waiting) still wait for another fence, or a hold)" : ""
        print("discovery: fence down (\(why)) after \(Int((released.seconds * 1000).rounded())) ms; \(released.held) held messages went out over the network\(waiting)")
        #endif
        closeSoon(released.close)
    }

    /// Old connections whose fences are down, now that what waited has gone out on the session's
    /// connection: each closes half a second later, once the viewport, which went first, has
    /// reached the Mac. Any thread.
    private func closeSoon(_ olds: [NWConnection]) {
        guard !olds.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { for c in olds { c.cancel() } }
    }

    /// The move's connection closed before it took the session over, or reached another Mac or
    /// launch: the session stays where it was. From AWDL, the next try waits `moveRetry`; for
    /// `followBestPath`'s, the plan looks again (its hysteresis; after a move up, longer each time:
    /// DiscoveryPolicy.upWait). A move off the cable gives back what it held to the cable's
    /// connection, whose path may yet come back. A reconnect (the old connection gone) that did not
    /// complete ends the session. Main thread.
    private func moveEnded(_ c: NWConnection) {
        guard let move = moving, move.connection === c else { return }
        moving = nil
        if sessionDead {
            #if DEBUG
            print(move.kind == .toCable || move.kind == .toEthernet
                  ? "path: the reconnect over the cable did not complete, and the old connection is gone: the session ends"
                  : move.kind == .fromRemote ? "remote: the move home did not complete, and the remote connection is gone: the session ends"
                  : "path: the move to Wi\u{2011}Fi did not complete, and the old connection is gone: the session ends")
            #endif
            endSession()
            return
        }
        if connected { status = String(localized: "Connected to \(hostName)") }
        switch move.kind {
        case .fromRemote:
            // Still remote. A move that did not complete: the next try waits DiscoveryPolicy.upWait,
            // counted for this listing, and goes to the row tried least (DiscoveryPolicy.moveHomeRow). A
            // refused row is not a failure: another row with the Mac's tag is tried at once.
            if let listing = homeMoveListing, !(homeMoveRow.map { homeMoveRows.refused.contains($0.id) } ?? false) {
                let count = failedHomeMoves.map { $0.listing == listing ? $0.count + 1 : 1 } ?? 1
                failedHomeMoves = (listing, count)
                #if DEBUG
                print("remote: the move home did not complete (\(count) in a row); the next try in \(Int(DiscoveryPolicy.upWait(failures: count))) s")
                #endif
            }
            homeMoveViewport = nil
            homeMoveTrust = nil
            homeMoveRow = nil
            homeInfo.moveEnded()
            moveHomeIfListed()
        case .fromDirect:
            #if DEBUG
            print("discovery: the move did not complete; the session stays direct")
            #endif
            moveToNetworkIfListed()
        case .toCable:
            if let listing = upListing {
                failedUps = (listing, failedUps.map { $0.listing == listing ? $0.count + 1 : 1 } ?? 1)
            }
            if let e = move.ethernet { ethernetMisses.missed(e, at: ProcessInfo.processInfo.systemUptime) }
            #if DEBUG
            print("path: the move to the cable did not complete (\(failedUps?.count ?? 0) in a row); the session stays on Wi\u{2011}Fi")
            #endif
            followBestPath()
        case .toEthernet:
            // One that reached another Mac, or was sent away, is no miss: that sighting is not tried again.
            if let e = move.ethernet, refusedEthernet != ethernetListing { ethernetMisses.missed(e, at: ProcessInfo.processInfo.systemUptime) }
            #if DEBUG
            print("path: the move to the Mac's Ethernet did not complete; the session stays on Wi\u{2011}Fi")
            #endif
            followBestPath()
        case .toWifi:
            let released = connection.flatMap { link.unhold($0) }
            closeSoon(released?.close ?? [])
            #if DEBUG
            print("path: the move to Wi\u{2011}Fi did not complete; the session stays where it was (\(released?.held ?? 0) held messages went out on it)")
            #endif
            followBestPath()
        }
    }

    /// Stops a move under way and its timer (a new session, or none), and drops a hand-over still
    /// waiting for its fence, or a hold: what it held belonged to the session that ended. Main thread.
    private func abandonMove() {
        moveCheck?.cancel()
        moveCheck = nil
        if let move = moving {
            moving = nil
            move.connection.cancel()
        }
        for c in link.dropHandOver() { c.cancel() }
    }

    // MARK: Following the best path

    /// Runs DiscoveryPolicy.pathPlan on the session as it stands and acts on it (Noah, 2026-09-25):
    /// a session over Wi-Fi moves to the cable once the network browser has listed its Mac on it for
    /// `cableSettle`, one over the cable moves to Wi-Fi at once when the cable's path is gone, each by
    /// the make-before-break move a session over AWDL takes to the network, and at most once per
    /// `pathHysteresis` each way (up, longer after moves that did not complete, and never again to a
    /// listing of the cable that reached another Mac). A move may start while an earlier hand-over's
    /// fence is still up: SessionLink keeps what waits until every fence is down. Called when the
    /// browsers' results change, when iOS says something of the session connection's path, at the
    /// session's first window list, after a move, and at the plan's own look again. Main thread.
    private func followBestPath() {
        pathCheck?.cancel()
        pathCheck = nil
        followSessionRow()
        guard connected, connection != nil, sessionListed else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let input = pathInput(now: now)
        if let move = moving {
            // A move off the cable, or off the Mac's Ethernet, whose path has come back meanwhile: it
            // works, so the session stays on it, and what waited goes out on it.
            guard move.kind == .toWifi, !sessionDead, !DiscoveryPolicy.pathGone(input) else { return }
            moving = nil
            move.connection.cancel()
            let released = connection.flatMap { link.unhold($0) }
            closeSoon(released?.close ?? [])
            #if DEBUG
            print("path: \(input.route == .ethernet ? "the Mac's Ethernet answers again" : "the cable's path came back"): the move to Wi\u{2011}Fi is called off (\(released?.held ?? 0) held messages went out on it)")
            #endif
            // On the Ethernet its pongs are watched on (the plan's next look, below).
            guard input.route == .ethernet else { return }
        }
        switch DiscoveryPolicy.pathPlan(input) {
        case .stay(let why, let at):
            #if DEBUG
            if why != lastKept {
                lastKept = why
                print("path: kept: \(why.text)\(at.map { String(format: " (looking again in %.1f s)", $0 - now) } ?? "")")
            }
            #endif
            if let at {
                let work = DispatchWorkItem { [weak self] in self?.followBestPath() }
                pathCheck = work
                DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
            }
        case .moveTo(.wired, let interface):
            guard let mac = macs.first(where: { $0.name == sessionRowName && $0.route == .network }), let wired = wiredMoveDial(for: mac) else { return }
            // A move up while a transfer of files runs waits for its end; a path gone never waits.
            guard !DeviceFilesCopy.movesWait(out: fileOut, incoming: fileIn) else { return }
            #if DEBUG
            lastKept = nil
            print(input.upFailures > 0 ? "path: the cable is still listed: moving the session to \(interface) again (\(input.upFailures) did not complete)"
                  : "path: the cable appeared: moving the session to \(interface)")
            print("path: dialing \(sessionRowName) on \(wired.via)")
            #endif
            lastMoveUp = now
            upListing = input.wiredSince
            startMove(to: wired.endpoint, kind: .toCable, fallback: nil, ethernet: wired.ethernet)
        case .moveTo(.ethernet, _) where input.route == .wifi:
            // Up from the Mac's Wi-Fi to its Ethernet, by the cable's own move: made before the old one breaks, so
            // the picture goes on through it (a keyframe comes with the new connection).
            guard let mac = macs.first(where: { $0.name == sessionRowName && $0.route == .network }), let dial = ethernetDial(for: mac) else { return }
            guard !DeviceFilesCopy.movesWait(out: fileOut, incoming: fileIn) else { return }
            #if DEBUG
            lastKept = nil
            print("path: the Mac's Ethernet is there\(input.ethernetFailures > 0 ? " (\(input.ethernetFailures) dials of it did not answer)" : ""): moving the session to \(dial.via)")
            #endif
            lastMoveUp = now
            ethernetListing = input.ethernetSince
            startMove(to: dial.endpoint, kind: .toEthernet, fallback: nil, ethernet: dial.ethernet)
        case .moveTo(.ethernet, let interface):   // down, off the cable
            _ = moveToWifi(interface, now: now, ethernet: true, why: "the cable went away: moving to the Mac's Ethernet over \(interface)")
        case .moveTo(.wifi, let interface):
            _ = moveToWifi(interface, now: now, why: "\(input.route == .ethernet ? "the Mac's Ethernet" : "the cable") went away: moving to Wi\u{2011}Fi on \(interface)")
        case .reconnectNow(let method, let interface):
            if !reconnectNow(method, interface, now: now) { endSession() }
        case .moveTo(.direct, _):
            break   // never planned: nothing moves a session to Direct
        }
    }

    /// A transfer of files ended: the moves it held (`OutgoingFiles.holdsMoves`) look again. Main thread.
    func filesMovesResume() {
        guard connected else { return }
        moveToNetworkIfListed()
        followBestPath()
        moveHomeIfListed()
    }

    /// The session as DiscoveryPolicy.pathPlan reads it. Main thread.
    private func pathInput(now: Double) -> DiscoveryPolicy.PathInput {
        let listing = paths.wiredSince[sessionRowName]
        let ethernet = ethernets.dial[sessionRowName], miss = ethernet.flatMap { ethernetMisses.each[$0] }
        if ethernet != nil { ethernetOffered = true }
        let way = DiscoveryPolicy.pathRoute(route, onEthernet: onMacEthernet, offered: ethernetOffered)
        return DiscoveryPolicy.PathInput(now: now, route: connectedDirectly ? .direct : way, dead: sessionDead,
                                         pathReported: pathSignals.reported, pathHinted: pathSignals.hinted, lastPong: lastPongAt,
                                         wired: paths.wired[sessionRowName], wiredSince: listing,
                                         wifi: DiscoveryPolicy.freshWifi(paths, name: sessionRowName, now: now),
                                         lastUp: lastMoveUp, lastDown: lastMoveDown, refusedCable: refusedCable,
                                         upFailures: failedUps.map { $0.listing == listing ? $0.count : 0 } ?? 0,
                                         remote: session?.route.isRemote ?? false,
                                         ethernet: ethernet?.interface, ethernetSince: ethernets.since[sessionRowName],
                                         refusedEthernet: refusedEthernet, ethernetFailures: miss?.count ?? 0,
                                         lastEthernetMiss: miss?.at, sessionSince: sessionSince)
    }

    /// The session's connection came in at the Mac's Ethernet: as the Mac says (kind 16, which only it can tell), and until
    /// that is here by what was dialled. Main thread.
    private var onMacEthernet: Bool {
        settings.host?.cameInOn.map { $0 == HostSettingsState.CameIn.ethernet } ?? (sessionEthernet != nil)
    }

    /// A connection became the session's (ready, or handed a move): `ethernet`, the Mac's Ethernet it was dialled at, which
    /// then answers, nil for any other. Main thread.
    private func sessionCameIn(_ ethernet: DiscoveryPolicy.EthernetDial?) {
        ethernetDialing = nil
        sessionEthernet = ethernet
        sessionSince = ProcessInfo.processInfo.systemUptime
        if let ethernet { ethernetMisses.answered(ethernet) }
    }

    /// Moves the session off the cable, or off the Mac's Ethernet, to Wi-Fi: the Mac's network row, or the
    /// last one that listed it on Wi-Fi while the browser lists none for a moment (DiscoveryPolicy.wifiFresh),
    /// dialled on its Wi-Fi interface (`wifiDial`), or, off the cable, at the Mac's Ethernet when its row says
    /// one (`ethernet`), the row as listed then the fallback. From now on what this device sends waits
    /// (`holdSends`) and goes out on the new connection first. False when there is no row to dial. Main thread.
    private func moveToWifi(_ interface: String, now: Double, ethernet: Bool = false, why: String) -> Bool {
        let listed = macs.first { $0.name == sessionRowName && $0.route == .network && paths.wifi[sessionRowName] != nil }
        guard let mac = listed ?? lastWifiRow[sessionRowName], let old = connection else { return false }
        var dial = wifiDial(for: mac).map { (endpoint: $0.endpoint, via: $0.via, fallback: $0.fallback, ethernet: DiscoveryPolicy.EthernetDial?.none) }
        if ethernet, let e = ethernetDial(for: mac) { dial = (e.endpoint, e.via, mac.endpoint, e.ethernet) }
        guard let dial else { return false }
        #if DEBUG
        lastKept = nil
        print("path: \(why)")
        print("path: dialing \(sessionRowName) on \(dial.via)")
        #endif
        lastMoveDown = now
        holdSends(old)
        startMove(to: dial.endpoint, kind: .toWifi, fallback: dial.fallback, ethernet: dial.ethernet)
        return true
    }

    /// Carries a session whose connection has gone on over a new one at once (DiscoveryPolicy's
    /// `reconnectNow`): over the cable again when the browser still lists it and iOS said nothing
    /// of the path (the Mac closed the connection: it evicts a device that stopped reading, one
    /// suspended in the background for 4 s or more, say), dialled as a tap on its Wired row dials
    /// it, the cable first and the row as listed after DiscoveryPolicy.wiredWait or at once when the
    /// cable's dial cannot go on; else to Wi-Fi (`moveToWifi`). A move to Wi-Fi would bring the
    /// session back to the cable 2 s later. False when there is no row to dial. Main thread.
    private func reconnectNow(_ method: DiscoveryPolicy.Method, _ interface: String, now: Double) -> Bool {
        switch method {
        case .wifi, .ethernet:
            return moveToWifi(interface, now: now, ethernet: method == .ethernet,
                              why: "the path went away with the connection: reconnecting over Wi\u{2011}Fi on \(interface) now")
        case .wired:
            guard let mac = macs.first(where: { $0.name == sessionRowName && $0.route == .network }), let wired = wiredDial(for: mac),
                  let fallback = mac.endpoint, let old = connection else { return false }
            #if DEBUG
            lastKept = nil
            print("path: the connection went away, the cable did not: reconnecting over it on \(interface) now")
            print("path: dialing \(sessionRowName) on \(wired.via), then the row as listed")
            #endif
            lastMoveUp = now
            holdSends(old)
            startMove(to: wired.endpoint, kind: .toCable, fallback: fallback)
            return true
        case .direct:
            return false   // never planned
        }
    }

    /// From now on what this device sends waits (SessionLink's hold) for the move that carries the
    /// session on, also past a fence still up from an earlier hand-over. `old` is the session's
    /// connection; were it not, nothing it holds would be sent on it anyway. Main thread.
    private func holdSends(_ old: NWConnection) {
        guard !link.hold(old) else { return }
        #if DEBUG
        print("path: nothing held: the connection moved from is no longer the session's")
        #endif
    }

    /// The session connection, `c`, failed or closed. When it ran over the cable (the plan's
    /// `reconnectNow`), the session is not over: it goes on at once, without the connect screen or
    /// the reconnect's retry timer, over the cable again when the browser still lists it and iOS
    /// said nothing of its path, else over Wi-Fi when the Mac is listed there now or was within
    /// DiscoveryPolicy.wifiFresh (a move to Wi-Fi already under way carries it on), and ends only if
    /// that does not complete (`moveEnded`). False when the ordinary end applies: a remote session
    /// (the plan never moves one; its end is the remote reconnect's), and a connection the Mac said
    /// goodbye on (kind 22: it closed it on purpose, "quit" at home, and the session ends with the
    /// words that goodbye deserves rather than after a dial to a Mac that is going). Main thread.
    private func rescue(from c: NWConnection) -> Bool {
        guard connected, sessionListed, goodbye == nil else { return false }
        followSessionRow()
        // The remote connection went while the move home is under way (the hotspot dropped as the
        // home Wi-Fi joined): the move carries the session, without a fence (nothing sent on a dead
        // connection comes back). What the device sends waits from this moment: unlike a move to
        // Wi-Fi, this one held nothing when it started. Settings picks are not held but refused
        // meanwhile (`changeSettings`): made against the away state the panel shows, held they would
        // reach the Mac on the home connection and set the home quality.
        if let move = moving, move.kind == .fromRemote, session?.route.isRemote == true {
            sessionDead = true
            holdSends(c)
            #if DEBUG
            print("remote: the remote connection went while the move home is under way: the move carries the session")
            #endif
            return true
        }
        // A move off the cable, or off the Mac's Ethernet, is under way: it carries the session, whatever the plan would say
        // now (on the Ethernet, that the Mac still says it has one).
        if let move = moving, move.kind == .toWifi {
            sessionDead = true
            #if DEBUG
            print("path: the old connection is gone too; the move to Wi\u{2011}Fi under way carries the session")
            #endif
            return true
        }
        let now = ProcessInfo.processInfo.systemUptime
        var input = pathInput(now: now)
        input.dead = true
        guard case .reconnectNow(let method, let interface) = DiscoveryPolicy.pathPlan(input) else { return false }
        sessionDead = true
        if let move = moving {
            moving = nil   // a move to the cable cannot be, over the cable; one from AWDL neither
            move.connection.cancel()
        }
        if reconnectNow(method, interface, now: now) { return true }
        sessionDead = false
        return false
    }

    /// The session connection went back to waiting (any thread): when it is the session's, its path
    /// is gone (DiscoveryPolicy's `pathReported`) until it is ready again (`sessionReadyAgain`).
    private func sessionWaiting(_ c: NWConnection) {
        DispatchQueue.main.async {
            guard self.connected, self.connection === c, !self.pathSignals.waiting else { return }
            self.pathSignals.waiting = true
            #if DEBUG
            print("path: the session's connection is waiting again: its path is gone")
            #endif
            self.followBestPath()
        }
    }

    /// A connection that was ready is ready again, after waiting (any thread): when it is the
    /// session's, its path is back. Nothing else of `.ready` runs again. Main thread from here.
    private func sessionReadyAgain(_ c: NWConnection) {
        DispatchQueue.main.async {
            guard self.connected, self.connection === c, self.pathSignals.waiting else { return }
            self.pathSignals.waiting = false
            #if DEBUG
            print("path: the session's connection is ready again: its path is back")
            #endif
            self.followBestPath()
        }
    }

    /// What a path update of the session connection says of its path: gone when it is not satisfied
    /// (`reported` when it names the Mac's address, only `hinted` when it names the service), back
    /// when it is satisfied (a hint whatever it names; a report only when it names the address). An
    /// update that is satisfied and names only the service says nothing more of the connection
    /// (DiscoveryPolicy.describesFlow). Main thread.
    private func readPath(_ path: NWPath) {
        let before = pathSignals
        let address = Self.namesAddress(path)
        if path.status == .satisfied {
            pathSignals.hinted = false
            if address { pathSignals.unsatisfied = false }
        } else if address {
            pathSignals.unsatisfied = true
        } else {
            pathSignals.hinted = true
        }
        guard pathSignals.reported != before.reported || pathSignals.hinted != before.hinted else { return }
        #if DEBUG
        let interfaces = Self.listed(path.availableInterfaces)
        print("path: iOS says the session's path is \(path.status)\(address ? "" : " (for the service, not the Mac's address)"): \(interfaces)")
        #endif
        followBestPath()
    }

    /// The session connection's viability changed. Not viable: it can neither send nor receive now,
    /// its path is gone (`pathReported`). Main thread.
    private func viabilityChanged(_ viable: Bool) {
        guard pathSignals.notViable == viable else { return }
        pathSignals.notViable = !viable
        #if DEBUG
        print(viable ? "path: the session's connection is viable again" : "path: the session's connection is not viable: its path is gone")
        #endif
        followBestPath()
    }

    /// A pong came back on the session connection at `at` (systemUptime). Main thread.
    private func heardPong(_ at: Double) {
        #if DEBUG
        if pathTest?.muted == true { return }
        #endif
        lastPongAt = max(lastPongAt, at)
        // The Mac's Ethernet answers again while the session leaves it for its silence (`ethernetSilence`: this device's own
        // Wi-Fi was silent): it stays (`followBestPath` calls the move off).
        if moving?.kind == .toWifi, !sessionDead, onMacEthernet { followBestPath() }
    }

    /// Forgets what the session knew of its path (a new session, or none). Main thread.
    private func resetPath() {
        pathCheck?.cancel()
        pathCheck = nil
        pathSignals = PathSignals()
        sessionDead = false
        lastMoveUp = nil
        lastMoveDown = nil
        upListing = nil
        refusedCable = nil
        failedUps = nil
        ethernetDialing = nil
        sessionEthernet = nil
        sessionSince = nil
        ethernetOffered = false
        ethernetListing = nil
        refusedEthernet = nil
        resumeSource = nil
        #if DEBUG
        lastKept = nil
        #endif
    }

    #if DEBUG
    /// `-SillMoveTest <mode>` with `-SillConnect host:port`: the address connection counts as a
    /// direct one, and a second later an address is listed as that Mac's network row, so the move
    /// runs for real (policy, timer, second connection, its first window list, the fence, the
    /// hand-over) against synthetic hosts. `1` lists the same address. `refused` lists port 1 of
    /// that host, where nothing listens: every try waits, is given up after 5 s, and the session
    /// stays direct. `other:PORT` lists that port of the same host address: another synthetic host
    /// there is another launch (one try, refused at its first list, none again while it stays
    /// listed); the same host's own port, with `-SillConnect` through a proxy that delays each
    /// direction, is the same launch behind a slow direct link (moved once the fence has waited out
    /// the proxy's round trip). `to:HOST:PORT` lists that address, read as `-SillConnect`'s is
    /// (`address(_:)`, so `to:[::1]:P` lists ::1 rather than the name "[::1]", which never
    /// connected): the same host reached another way, so the route can change at the hand-over
    /// (from 127.0.0.1, no word, to this Mac's fe80::…%en0 address, "Wi-Fi"). Main thread.
    private func beginMoveTest(endpoint: NWEndpoint, name: String, mode: String) {
        guard case .hostPort(let host, _) = endpoint, testNetworkRows.isEmpty else { return }
        let listed: NWEndpoint
        if mode == "1" {
            listed = endpoint
        } else if mode == "refused" {
            listed = .hostPort(host: host, port: 1)
        } else if mode.hasPrefix("other:"), let number = UInt16(mode.dropFirst(6)), let port = NWEndpoint.Port(rawValue: number) {
            listed = .hostPort(host: host, port: port)
        } else if mode.hasPrefix("to:"), let address = Self.address(String(mode.dropFirst(3))) {
            listed = address
        } else {
            return
        }
        connectedDirectly = true
        print("discovery: move test: this session counts as direct")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.connected else { return }
            self.testNetworkRows = [(name, listed)]
            print("discovery: move test: \(name) listed on the network at \(listed)")
            self.discoveryChanged()
        }
    }

    /// `-SillPathTest '<spec>'` with `-SillConnect HOST:PORT`: the session's Mac is listed as a
    /// network row whose interfaces the test changes, so `followBestPath` runs for real against a
    /// synthetic host (the plan, its timers, the second connection, its first window list, the fence
    /// or the hold, the hand-over). The spec, space-separated: `wifi=HOST:PORT` (the row's endpoint,
    /// where a dial to its Wi-Fi goes) and `cable=HOST:PORT` (where a dial to its cable goes), then
    /// events `SECONDS:WHAT`, counted from the session's first `.ready`: `+cable` (the row gains a
    /// wired interface, anpi0, and a session on the cable has its path back), `-cable` (the row loses
    /// it, and a session on the cable is reported unsatisfied, as iOS reports a pulled cable), `cut`
    /// (the row loses it, and a session on the cable has its connection closed at once, with nothing
    /// reported first), `close` (the session's connection closed at once, the row as it is and
    /// nothing reported: the Mac closing it, as it evicts a device that stopped reading), `-row` (the
    /// row loses it, nothing else), `mute` (the session's pongs stop counting, as over a cable gone
    /// silent), `-wifi` and `+wifi` (the row loses or gains en0). On a Mac with the iPad on its
    /// cable, its own `fe80::…%en14` address reads "Wired" and `fe80::…%en0` "Wi-Fi" (the scope),
    /// so the route word changes at each hand-over as it would. A `cable=` that never answers
    /// (192.0.2.1:9), refuses (127.0.0.1:1), accepts and says nothing, or is another synthetic host
    /// (another launch) makes each move to the cable fail its way. `ethernet=HOST:PORT` (where a dial of
    /// the Mac's own Ethernet goes) with the events `+ethernet` and `-ethernet` (the row says one, or no longer): a session
    /// dialled at `ethernet=` counts as on it (its host's kind 16 says so too under SILL_TEST_ETHERNET), and `mute` after
    /// it is the Mac's Ethernet cable pulled, which iOS never hears of. `direct` makes the session count
    /// as one over AWDL (as `-SillMoveTest` does), so the row is where the move from AWDL takes it
    /// once listed for 2 s: behind delay proxies, a move to the cable can then land while that
    /// move's fence is still up.
    struct PathTest {
        static let cableName = "anpi0"
        static let wifiName = "en0"
        let name: String
        let wifi: NWEndpoint
        let cable: NWEndpoint
        let ethernet: NWEndpoint?
        var cableListed = false
        var ethernetListed = false
        var wifiListed = true
        var muted = false

        /// The session's Mac as the network browser would list it now: the cable first, as iPadOS
        /// lists it; nil while it is on neither.
        var row: (name: String, endpoint: NWEndpoint, interfaces: [DiscoveryPolicy.Interface])? {
            var interfaces: [DiscoveryPolicy.Interface] = []
            if cableListed { interfaces.append(DiscoveryPolicy.Interface(name: Self.cableName, type: .wiredEthernet)) }
            if wifiListed { interfaces.append(DiscoveryPolicy.Interface(name: Self.wifiName, type: .wifi)) }
            return interfaces.isEmpty ? nil : (name, wifi, interfaces)
        }

        /// The Mac's Ethernet as its row says it now; its address is one of documentation's, `ethernet` where a dial goes.
        var ethernetDial: DiscoveryPolicy.EthernetDial? {
            ethernetListed && wifiListed && ethernet != nil ? DiscoveryPolicy.EthernetDial(address: [192, 0, 2, 7], port: 9, interface: Self.wifiName) : nil
        }
    }

    private func beginPathTest(name: String, spec: String) {
        guard pathTest == nil else { return }
        var wifi: NWEndpoint?, cable: NWEndpoint?, ethernet: NWEndpoint?
        var events: [(at: Double, what: String)] = []
        var direct = false
        for token in spec.split(separator: " ").map(String.init) {
            if token == "direct" {
                direct = true
            } else if token.hasPrefix("wifi=") {
                wifi = Self.address(String(token.dropFirst(5)))
            } else if token.hasPrefix("cable=") {
                cable = Self.address(String(token.dropFirst(6)))
            } else if token.hasPrefix("ethernet=") {
                ethernet = Self.address(String(token.dropFirst(9)))
            } else if let colon = token.firstIndex(of: ":"), let at = Double(token[..<colon]) {
                events.append((at, String(token[token.index(after: colon)...])))
            }
        }
        guard let wifi, let cable else {
            print("path test: needs wifi=HOST:PORT and cable=HOST:PORT")
            return
        }
        pathTest = PathTest(name: name, wifi: wifi, cable: cable, ethernet: ethernet)
        print("path test: \(name) listed on \(PathTest.wifiName) (dialled at \(wifi)); its cable dialled at \(cable)"
              + (ethernet.map { "; its Ethernet at \($0)" } ?? ""))
        if direct {
            connectedDirectly = true
            print("path test: this session counts as direct")
        }
        discoveryChanged()
        for event in events {
            DispatchQueue.main.asyncAfter(deadline: .now() + event.at) { [weak self] in self?.pathTestEvent(event.what) }
        }
    }

    private func pathTestEvent(_ what: String) {
        guard var test = pathTest else { return }
        let onCable = connected && route == .wired
        print("path test: \(what)\(onCable ? " (the session is on the cable)" : "")")
        switch what {
        case "+cable":
            test.cableListed = true
            if onCable { pathSignals.unsatisfied = false }
        case "-cable":
            test.cableListed = false
            if onCable {
                pathSignals.unsatisfied = true
                print("path: iOS says the session's path is unsatisfied (path test)")
            }
        case "cut":
            test.cableListed = false
            if onCable, let c = connection { c.forceCancel() }   // its .cancelled reaches connectionLost
        case "close":
            connection?.forceCancel()   // its .cancelled reaches connectionLost
        case "+ethernet":
            test.ethernetListed = true
        case "-ethernet":
            test.ethernetListed = false
        case "-row":
            test.cableListed = false
        case "mute":
            test.muted = true
        case "-wifi":
            test.wifiListed = false
        case "+wifi":
            test.wifiListed = true
        default:
            print("path test: unknown event \(what)")
            return
        }
        pathTest = test
        discoveryChanged()   // the row as it is now, then followBestPath
    }
    #endif

    /// Whether an established connection runs over peer-to-peer Wi-Fi: its remote address is scoped
    /// to an awdl or llw interface (an IPv6 link-local address carries its interface), or, with no
    /// scope to read, its path offers such an interface. On the network queue.
    private static func runsPeerToPeer(_ path: NWPath?) -> Bool {
        guard let path else { return false }
        if case .hostPort(let host, _)? = path.remoteEndpoint, case .ipv6(let address) = host, let interface = address.interface {
            return DiscoveryPolicy.isPeerToPeer(interface.name)
        }
        return path.availableInterfaces.contains { DiscoveryPolicy.isPeerToPeer($0.name) }
    }

    /// The interface a link-local address of the Mac is scoped to (the USB cable, AWDL, a Wi-Fi
    /// link-local address); nil for IPv4 and a global IPv6 address, which carry none.
    private static func scopedInterface(_ path: NWPath) -> NWInterface? {
        guard case .hostPort(let host, _)? = path.remoteEndpoint, case .ipv6(let address) = host else { return nil }
        return address.interface
    }

    /// Whether the path names the Mac by its IP address, as the connection's own path does. A path
    /// update of a connection to a Bonjour row can name the service instead, or nothing: that path
    /// describes the service's resolution, not the connection (DiscoveryPolicy.describesFlow).
    private static func namesAddress(_ path: NWPath) -> Bool {
        switch path.remoteEndpoint {
        case .hostPort(.ipv4, _)?, .hostPort(.ipv6, _)?: return true
        default: return false
        }
    }

    /// The interface this device's own address on the connection is on, when the path's local
    /// endpoint names one (either family): the session route's witness after the Mac's scope, for
    /// a connection whose remote address carries none (IPv4, a global IPv6 address).
    private static func localInterface(_ path: NWPath) -> NWInterface? {
        guard case .hostPort(let host, _)? = path.localEndpoint else { return nil }
        return host.interface
    }

    /// `route` after a reading of the session connection's path (DiscoveryPolicy.sessionRoute):
    /// `fresh` for a connection that has just come to carry the session (ready, or handed a move),
    /// which always counts, else a path update, which counts only when it describes the connection
    /// (DiscoveryPolicy.describesFlow: satisfied, and naming the Mac's IP address); any other update
    /// keeps the word. The witness: the Mac's scoped address, else this device's own address's
    /// interface, else the path's interfaces, each as the address or path itself types it. Main
    /// thread.
    private func setRoute(from path: NWPath?, fresh: Bool = false) {
        let describes = DiscoveryPolicy.describesFlow(fresh: fresh, hasAddress: path.map(Self.namesAddress) ?? false,
                                                      satisfied: path?.status == .satisfied)
        let scope = path.flatMap(Self.scopedInterface)
        let local = path.flatMap(Self.localInterface)
        let next = DiscoveryPolicy.sessionRoute(current: route, scope: scope.map(Self.policyInterface),
                                                local: local.map(Self.policyInterface),
                                                path: path?.availableInterfaces.map(Self.policyInterface) ?? [],
                                                describesFlow: describes)
        #if DEBUG
        // What the word was read from, or why an update was not read, to check it on a device (the
        // cable in and out).
        let interfaces = path.map { Self.listed($0.availableInterfaces) } ?? "none"
        if !describes, let path {
            let status = path.status == .satisfied ? "" : " (\(path.status))"
            let endpoint = Self.namesAddress(path) ? ""
                : path.remoteEndpoint.map { " without an address (for \($0))" } ?? " without an endpoint"
            print("session: kept \(route?.word ?? "no word"); ignored a path update\(status)\(endpoint): \(interfaces)")
        } else if fresh || next != route {
            let witness = scope.map { "the Mac's address on \(Self.listed([$0])); " }
                ?? local.map { "this device's address on \(Self.listed([$0])); " } ?? ""
            print("session: \(next?.word ?? "no word"), read from \(witness)path \(interfaces)")
        }
        #endif
        if next != route { route = next }
    }

    #if DEBUG
    /// Interfaces as the DEBUG console names them: "en2 (wiredEthernet), en0 (wifi)", or "none".
    private static func listed(_ interfaces: [NWInterface]) -> String {
        interfaces.isEmpty ? "none" : interfaces.map { "\($0.name) (\($0.type))" }.joined(separator: ", ")
    }
    #endif

    /// Keeps `route` in step with `c`'s path while `c` carries the session: a move's network
    /// connection only from its hand-over on, the direct one it replaced no longer. Only an update
    /// that describes the connection may change the word (`setRoute`): iPadOS also sends ones that
    /// describe a Bonjour row's resolution instead, naming the service rather than the Mac's address
    /// ("en0 (wifi), en0 (wifi)" for a session on the cable's en2, 2026-09-25), and those keep it;
    /// the DEBUG console logs each.
    /// An established TCP connection keeps its interface, so an update that counts rarely changes
    /// the word: a cable pulled mid-session strands the connection instead, and `followBestPath`
    /// moves the session to Wi-Fi, whose connection reads its own word at the hand-over. The same
    /// updates, and the connection's viability, say when its path is gone (`readPath`,
    /// `viabilityChanged`).
    private func followRoute(of c: NWConnection) {
        c.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self, self.connected, self.connection === c else { return }
                self.setRoute(from: path)
                self.readPath(path)
            }
        }
        c.viabilityUpdateHandler = { [weak self] viable in
            DispatchQueue.main.async {
                guard let self, self.connected, self.connection === c else { return }
                self.viabilityChanged(viable)
            }
        }
    }

    /// A remote dial's winner, already `.ready` and pinned (StreamClient+Remote): the session
    /// connection from now on. `connected` waits for its first window list. Main thread.
    func adopt(_ c: NWConnection, session s: Session, key: Data) {
        if let old = connection {
            connection = nil
            old.cancel()
        }
        abandonMove()
        resetPath()      // a new session: what an old one knew of its path is moot
        sessionListed = false
        sessionHost = nil
        refusedListing = nil
        resetHomeMove()
        resetPointerFeed()   // the Mac has the pointer until this device's first input (Q6)
        // Away from home through a VPN or the internet: away's cover, its start and bounds (rule 2). By
        // address (a LAN address through the remote door) is home, as the Mac's AwayPolicy counts it.
        sound.sessionStarted(away: s.route != .remote(.address))
        microphoneSessionStarted()
        session = s
        goodbye = nil
        // Its way in is its route line's (`remoteRoute`, at its first window list), never a link word.
        if route != nil { route = nil }
        c.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed(let e):
                print("connection failed: \(e)")
                self.connectionLost(c, error: e)
                c.cancel()
            case .cancelled:
                self.connectionLost(c)
            default:
                break
            }
        }
        // A remote path that stops being viable for 3 s is gone (the Wi‑Fi dropped, the VPN went
        // down): the ping timer reads this.
        c.viabilityUpdateHandler = { [weak self] viable in
            guard let self else { return }
            self.unviableSince = viable ? nil : (self.unviableSince ?? CACurrentMediaTime())
        }
        // The winner is `.ready` already: its hello goes out before anything the session sends,
        // which only starts once it is `connection`.
        sendHello(on: c, pinned: true)   // a remote session is always pinned to a saved Mac's key
        sessionKeyForgotten()
        connection = c
        sessionKeyKnown(key)             // the winner's, checked against its pin as the handshake ran
        queue.async { [weak self] in
            self?.startMeasuring(c, remote: true)
            self?.startReading(c)
        }
    }

    /// The user chose to leave. No reconnect. With tiles on, a saved Mac's picture is the last thing
    /// on screen: the Mac is asked for a keyframe first, every Mac as the picture's recovery asks, and
    /// the session ends when it comes or after 300 ms, whichever is first (ConnectionList.freshPicture);
    /// meanwhile the stream screen stays, and a second tap does nothing. A Mac from before kind 44 skips
    /// the ask: its picture is the keyframe kept, 300 ms later.
    func disconnect() {
        endQuickOpen()
        guard freshPictureWait == nil else { return }
        switch freshPictureOnLeaving() {
        case .stored:
            finishDisconnect()
        case .ask:
            waitForFreshKeyframe(asked: true)
        case .awaitAsked:
            waitForFreshKeyframe(asked: false)
        }
    }

    private func finishDisconnect() {
        freshPictureWait = nil
        LastCloseKeeper.shared.ended("the person left")
        reconnect = nil
        cancelRemoteDial()
        let c = connection
        connection = nil
        c?.cancel()
        tearDown(status: Self.lookingOnNetwork)
        setStatus(Self.lookingOnNetwork, kind: .searchingNetwork)
        updateDiscovery()
        continueQuickOpen()     // a quick launch to another Mac waited for this one's end
    }

    /// Disconnect waiting for its keyframe (`waitForFreshKeyframe`): the wait's token. Main thread.
    private var freshPictureWait: Int?
    private var freshPictureToken = 0
    /// When the wait began (uptime), for the DEBUG line.
    private var freshPictureAskedAt: TimeInterval = 0

    /// What Disconnect does first for the tile's picture (ConnectionList.freshPicture). Main thread.
    private func freshPictureOnLeaving() -> ConnectionList.FreshPicture {
        guard connected, videoSize != .zero, let macID = session?.macID else { return .stored }
        let inFront = inlineWindowScene?.activationState == .foregroundActive
        let takes = ConnectionList.takesPreview(style: connectionStyle, sceneActive: inFront, saved: savedMac(macID) != nil)
        let now = ProcessInfo.processInfo.systemUptime
        let decision = ConnectionList.freshPicture(takesPreview: takes, streaming: active != .none,
                                                   sinceLastAsk: keyframeRecovery.lastAsk.map { now - $0 },
                                                   askOut: keyframeRecovery.asked)
        #if DEBUG
        if takes, decision == .stored {
            let why = active == .none ? "nothing streams" : "the picture's recovery asked for one under 2 s ago, and it came"
            print("tiles: no keyframe asked for the picture of \(macID): \(why)")
        }
        #endif
        return decision
    }

    /// Asks the Mac for a keyframe (`asked`; else one the picture's recovery asked for is due) and
    /// ends the session when it comes or after `ConnectionList.freshKeyframeWait`. The wait is told of
    /// the keyframe on `queue` (`keyframeWanted`), set there before the ask goes out, so its answer
    /// cannot slip past it. Main thread.
    private func waitForFreshKeyframe(asked: Bool) {
        freshPictureToken += 1
        let token = freshPictureToken
        freshPictureWait = token
        freshPictureAskedAt = ProcessInfo.processInfo.systemUptime
        queue.async { self.keyframeWanted = token }
        if asked {
            sendKeyframeRequest()
            // The picture's recovery asks nothing more: the session ends within the wait, and its own
            // ask, due meanwhile while an interruption's keyframe is overdue, would come within the
            // Mac's second of this one and be refused (KeyframeRecovery keeps asks 2 s apart for that).
            keyframeAskWork?.cancel(); keyframeAskWork = nil
        }
        #if DEBUG
        print("tiles: \(asked ? "asked the Mac for a keyframe" : "waiting for the keyframe the picture's recovery asked for") "
              + "before the session ends, for the picture of \(session?.macID ?? "?"); at most \(Int(ConnectionList.freshKeyframeWait * 1000)) ms")
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + ConnectionList.freshKeyframeWait) { [weak self] in
            self?.freshKeyframeCame(token, timedOut: true)
        }
    }

    /// The keyframe Disconnect waited for came (it is kept already: `lastKeyframe`), or the wait ran
    /// out: the session ends now. Nothing when that wait is over (the session ended another way, or
    /// the other of the two came first). Main thread.
    private func freshKeyframeCame(_ token: Int, timedOut: Bool) {
        guard freshPictureWait == token else { return }
        queue.async { if self.keyframeWanted == token { self.keyframeWanted = nil } }
        #if DEBUG
        let ms = Int(((ProcessInfo.processInfo.systemUptime - freshPictureAskedAt) * 1000).rounded())
        print(timedOut ? "tiles: no keyframe in \(ms) ms; the picture from the one kept"
                       : "tiles: the keyframe came \(ms) ms after the ask; the picture from it")
        #endif
        finishDisconnect()
    }

    /// How a tap on Save to Photos ended (a key of a row of one's own, KeyRowKey.Act.savePicture).
    enum SavedPicture: Equatable { case saved, refused, failed }

    /// The picture as it is now, whole: a keyframe asked for (kind 44, as the picture's own recovery asks) and decoded here. Nothing new
    /// is said to the Mac; one from before kind 44 sends none, and there is none to give. `done` on the main thread, once. Main thread.
    func pictureNow(_ done: @escaping (CGImage?) -> Void) {
        guard active != .none else { done(nil); return }
        let asked = CACurrentMediaTime()
        sendKeyframeRequest()
        queue.async { [weak self] in self?.pictureNow(after: asked, until: asked + 3, done) }
    }

    /// The first keyframe that came after `asked`, looked for ten times a second until `until`. On `queue`.
    private func pictureNow(after asked: Double, until: Double, _ done: @escaping (CGImage?) -> Void) {
        guard let kept = lastKeyframe, kept.arrival > asked else {
            guard CACurrentMediaTime() < until else { DispatchQueue.main.async { done(nil) }; return }
            queue.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.pictureNow(after: asked, until: until, done) }
            return
        }
        KeyframePicture.make(frame: kept.frame, parameterSets: kept.parameterSets, bound: 6, whole: true) { result in
            DispatchQueue.main.async { done(try? result.get()) }
        }
    }

    /// That picture into Photos, with the add-only access the files use. Main thread.
    func savePicture(_ done: @escaping (SavedPicture) -> Void) {
        pictureNow { picture in
            guard let picture else { done(.failed); return }
            DispatchQueue.global(qos: .userInitiated).async {
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("Sill \(UUID().uuidString).png")
                guard let png = UIImage(cgImage: picture).pngData(), (try? png.write(to: file)) != nil else {
                    DispatchQueue.main.async { done(.failed) }
                    return
                }
                DispatchQueue.main.async {
                    PhotoSaver.save([file]) { end in
                        try? FileManager.default.removeItem(at: file)
                        switch end {
                        case .saved: done(.saved)
                        case .denied: done(.refused)
                        case .failed: done(.failed)
                        }
                    }
                }
            }
        }
    }

    /// The tile's picture of `macID`: the keyframe kept (`lastKeyframe`), decoded off the main thread
    /// within ConnectionList.decodeBound (KeyframePicture), and kept when it lands while tiles are still
    /// on and the Mac still saved (ConnectionList.keepsDecodedPicture): `savePreview` puts it on the tile
    /// at once (the connect screen may be showing by then) and writes its JPEG. Nothing, and the old
    /// file stays, when no keyframe came, the decode fails or gives no answer in time, or the picture is
    /// black. From `tearDown`, whose next block on `queue` drops the keyframe. Main thread.
    private func takePreview(of macID: String) {
        queue.async { [weak self] in
            guard let kept = self?.lastKeyframe else {
                #if DEBUG
                print("tiles: no picture of \(macID) kept: no keyframe came in this session")
                #endif
                return
            }
            #if DEBUG
            let started = CACurrentMediaTime()
            #endif
            KeyframePicture.make(frame: kept.frame, parameterSets: kept.parameterSets, bound: ConnectionList.decodeBound) { result in
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    #if DEBUG
                    let ms = Int(((CACurrentMediaTime() - started) * 1000).rounded())
                    #endif
                    switch result {
                    case .success(let picture):
                        guard ConnectionList.keepsDecodedPicture(style: self.connectionStyle, saved: self.savedMac(macID) != nil) else {
                            #if DEBUG
                            print("tiles: no picture of \(macID) kept: decoded in \(ms) ms, but the list is on or the Mac is no longer saved")
                            #endif
                            return
                        }
                        #if DEBUG
                        print("tiles: decoded the picture of \(macID) from its \(kept.frame.count / 1024) KB keyframe in \(ms) ms, \(picture.width)×\(picture.height)")
                        #endif
                        self.savePreview(UIImage(cgImage: picture, scale: ConnectionList.previewScale, orientation: .up), for: macID)
                    case .failure(let why):
                        #if DEBUG
                        print("tiles: no picture of \(macID) kept: \(why) (\(ms) ms); the old one stays")
                        #else
                        _ = why
                        #endif
                    }
                }
            }
        }
    }

    /// The connection ended: the Mac went away (host quit, Wi-Fi dropped, connection reset, a
    /// goodbye), or a remote dial's winner failed before its window list. `end` overrides what the
    /// error says (a message no Sill sends). A session at home whose connection ran over the cable
    /// goes on at once over a new one when it can (`rescue`); otherwise StreamClient+Remote decides
    /// the words and whether and how to reconnect (`endSession`). Any thread.
    func connectionLost(_ c: NWConnection, error: NWError? = nil, end: RemoteDialPolicy.End? = nil) {
        // The direct connection of a move ended before its fence came back: nothing more of it can
        // reach the Mac, so what waited goes out on the network connection now. (A hold is left for
        // the move that carries the session on: SessionLink.release ends fences only.)
        if let released = link.release(c) { fenceEnded(c, released, why: "the direct connection closed") }
        DispatchQueue.main.async {
            guard self.connection === c else { return }   // stale callback from a connection we already replaced
            // A Disconnect waiting for its keyframe: the person's leave stands, with no reconnect.
            if self.freshPictureWait != nil { self.finishDisconnect(); return }
            // A move carries the session on (`rescue`), not when this device closed the connection
            // itself (`end`: a message no Sill sends): that one ends with the words it deserves.
            if self.sessionDead || (end == nil && self.rescue(from: c)) { return }
            self.endSession(error: error, end: end)
        }
    }

    /// The session is over, or a remote dial's winner failed before its window list: the words its
    /// end deserves and the reconnect, the network row, the Direct row, then a saved Mac's
    /// addresses (StreamClient+Remote's `sessionEnded`). From `connectionLost`, and when the move
    /// that was to carry a session whose connection had gone on did not (`moveEnded`,
    /// `followBestPath`). Main thread.
    private func endSession(error: NWError? = nil, end: RemoteDialPolicy.End? = nil) {
        if freshPictureWait != nil { finishDisconnect(); return }    // a Disconnect waiting for its keyframe stands
        connection = nil
        #if DEBUG
        if connected { print("session: over; back to the connect screen") }
        #endif
        sessionEnded(error: error, end: end)
    }

    /// The browse-results handlers reconnect when the Mac's Bonjour record comes back, and the
    /// reconnect looks again at its own due times. A record that never left (the host dropped us but
    /// kept running, or a Bonjour Sleep Proxy answers for a sleeping Mac) brings no browse event, so
    /// the reconnect also looks on this timer, 2, 4, 8, then every 10 s, for as long as it is wanted;
    /// whether a look dials is DiscoveryPolicy.redialRow's. Until 2026-10 the chain ended at its
    /// first look that dialled (issue #69). One chain at a time: a new one ends the last. Main thread.
    func scheduleReconnectRetry(after seconds: TimeInterval = 2) {
        reconnectRetryChain += 1
        retryReconnect(chain: reconnectRetryChain, after: seconds)
    }

    private func retryReconnect(chain: Int, after seconds: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, chain == self.reconnectRetryChain, !self.connected, self.reconnect != nil else { return }
            self.reconnectIfListed()
            self.retryReconnect(chain: chain, after: min(seconds * 2, 10))
        }
    }

    /// Clears everything the session owned. `restartSearch` false for a remote dial whose winner
    /// never delivered its window list: the connect screen never left, and its Remote rows must not
    /// vanish for another 3 s. Main thread.
    func tearDown(status: String, restartSearch: Bool = true) {
        LastCloseKeeper.shared.ended()       // unless its own reason was said before this
        endBackgroundGrace(why: "the session ended")
        // Picture in Picture shows nothing of a session that has ended: it stops (PictureInPicturePolicy.stops;
        // the reconnect runs when Sill comes back, as after any stay in the background).
        pictureInPicture.end(.sessionEnded, why: "the session ended (\(status))")
        // A recording ends with its session (RecordingPolicy.Ending.sessionEnded), its movie finished.
        stopRecording(.sessionEnded)
        abandonMove()
        resetPath()
        lastMoveAttempt = nil
        sessionListed = false
        sessionHost = nil
        refusedListing = nil
        resetHomeMove()
        // A saved Mac's tile shows its screen as the last session ended, kept only while tiles are on and
        // only from this session's own window in front (ConnectionList.takesPreview): the window's
        // scene, not the app, since one of two Sill windows can be behind while the app is active. The
        // picture is the session's last keyframe, decoded (KeyframePicture): never a snapshot of the
        // screen, where a device draws the video black. A Disconnect asked for a fresh one first; a
        // session lost or ended by the Mac gives the one kept.
        freshPictureWait = nil
        if connected, videoSize != .zero, let macID = session?.macID {
            let inFront = inlineWindowScene?.activationState == .foregroundActive
            if ConnectionList.takesPreview(style: connectionStyle, sceneActive: inFront, saved: savedMac(macID) != nil) {
                takePreview(of: macID)
            } else {
                #if DEBUG
                print("tiles: no picture of \(macID) kept: \(connectionStyle), window in front \(inFront), saved \(savedMac(macID) != nil)")
                #endif
            }
        }
        // After the picture's keyframe was taken (the block above queued first): nothing of this
        // session's stream outlives it.
        queue.async {
            self.lastParameterSets = nil; self.lastKeyframe = nil; self.keyframeWanted = nil
            self.lastParameterSetsData = nil; self.framesSinceKeyframe = 0; self.lastAudioFormat = nil; self.recordingTap = nil
            self.pendingMove = nil; self.pendingCursorKind = nil; self.stopMeasuring()
        }
        firstListDeadline?.cancel()
        firstListDeadline = nil
        // Last, the icons of this Mac's apps for the widgets, while there are any.
        publishQuickOpenShelf()     // what was watched, its titles too
        quickOpening = quickOpening.map(QuickOpenPolicy.sessionEnded)     // the next session's, unless the person left
        session = nil
        sessionKeyForgotten()
        goodbye = nil
        notice = nil
        hostVersion = nil
        hostProtocol = nil
        hostGestures = nil
        hostStats = nil
        if hostConnectionTest != nil { hostConnectionTest = nil }
        testerStops?()
        statsAsked = false
        hostTakes = nil
        takesSaid = .everything
        hostTextFocus = nil
        textFocusStopped = false
        textField = TextFocus(editable: false)
        textFocusPlaces = false
        macStats = nil
        keyframeAsks = 0
        hostPinch = nil
        hostInputSource = nil
        hostSpecialKeys = nil
        hostKeyLegends = nil
        hostCombinations = nil
        hostCapsLockSwitches = false
        hostPencil = nil
        hostGamepads = nil
        hostNativeTouch = nil
        padStatus = nil
        hostKeyRepeat = nil
        hostDictatedBreaks = nil
        hostAppDates = nil
        appDates = [:]
        macKeys.ended()
        hostRecordings = nil
        hostDesktopPick = nil
        hostDesktopStart = nil
        hostDesktopByName = nil
        hostUnlockTyping = nil
        unlockAnswer = nil
        macBattery = nil
        hostDesktopDisplays = nil
        hostDesktopDisplay = nil
        hostDesktopDisplayNames = nil
        hostDesktopVirtual = nil
        hostDesktopReturns = false
        desktopStepSentFrom = nil
        keepDesktopStep(nil)
        remoteRoute = nil
        macInfo = nil
        macInfoSaved = false
        macInfoVerified = nil
        macInfoAt = nil
        // Pair This iPad…'s ask was this session's: its window, if the Mac showed one, runs out.
        endOverlayAsk(withdraw: false)
        linkStats = nil
        recentRttMedians = []
        slowLink = false
        resetPointer()
        // A tour cut short by the session's end takes its pause with it, and a held pointer move.
        pointerMoveOwed = false
        inputPaused = false
        // After the pointer goes (hiding it re-sends the viewport 200 ms later): nothing of this
        // session's viewport may reach the next connection, which may already be dialling.
        forgetViewport()
        cursorShape = nil
        presence.cursorIsAppOwn = false
        connected = false
        connectedDirectly = false
        route = nil
        // The network gets its first seconds again before a remembered Mac is looked for nearby; the
        // callers then run the policy (updateDiscovery).
        if restartSearch {
            searchingSince = ProcessInfo.processInfo.systemUptime
            askedNearby = false
        }
        lastAutoDesktop = .distantPast     // the next connection starts on the Desktop again
        desktopRecheck?.cancel()           // and its re-check, if one waited, is this session's
        desktopRecheck = nil
        self.status = status
        macName = ""
        listedMacName = ""
        windows = []
        lockWhy = nil
        lockView = false
        lockBlind = false
        lockShade = nil
        lockShadeExpiry?.cancel()
        lockShadeExpiry = nil
        queue.async { [weak self] in self?.lockListed = false; self?.offConsoleListed = false; self?.unlockWaitsForKeyframe = false }
        active = .none
        thumbnails = [:]
        thumbnailData = [:]
        waitingThumbnails = [:]
        icons = [:]
        quickIcons = [:]
        sharpAsks = SharpIcons.Asks()
        apps = []
        videoSize = .zero
        displayView.clear()
        // Never frozen for the next session (its end stopped Picture in Picture, paused or not): on the
        // render queue, after a pause's freeze still queued there (#291).
        let view = displayView
        queue.async { view.setFrozen(false) }
        // Nor an interruption of its picture: the next session's starts afresh.
        keyframeRecovery = KeyframeRecovery()
        keyframeAskWork?.cancel()
        keyframeAskWork = nil
        lastKeyframeAskAt = nil
        // Nothing of a Mac's settings outlives its connection: the next one sends them afresh.
        settings.reset()
        resetSetupCarry()
        hdrNotice = HDRNotice()
        soundAcrossMove = nil
        soundOffNotice = false
        keyNotice = nil
        settingsProblem = nil
        sessionClock.ended()
        settingsExpiry?.cancel()
        settingsExpiry = nil
        lastRttMaxMs = nil
        // Nor its menus: an open one says "Not connected.", the button goes, and the iPad's bar
        // loses the Mac's menus at its next rebuild.
        resetMenus()
        // Nor its microphone: the recording stops, nothing more is sent.
        microphoneSessionEnded()
        // Nor its sound: the engine stops, and the next session's floor and cover start afresh.
        sound.sessionEnded()
        // Nor the clipboard's subscription, its chip or its note.
        resetClipboard()
        // Nor the camera: it stops at once (StreamClient+Camera).
        resetCamera()
        // Nor a transfer of files: it ends `lost`, and the Mac deletes what it had of it.
        filesSessionEnded()
    }

    /// The cover over the stream (a locked Mac, `LockedMac.Shade`): set, and "Unlocking…" given
    /// `LockedMac.unlockingTimeout` at most, should the picture not come back by itself. Main thread.
    private func lockShadeChanged(_ next: LockedMac.Shade?) {
        guard next != lockShade else { return }
        lockShade = next
        #if DEBUG
        print("lock: cover \(next.map { "\($0)" } ?? "none")")
        #endif
        lockShadeExpiry?.cancel()
        lockShadeExpiry = nil
        guard next == .unlocking else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.lockShade == .unlocking else { return }
            self.lockShade = nil
            #if DEBUG
            print("lock: cover none (Unlocking… timed out after \(LockedMac.unlockingTimeout) s)")
            #endif
            self.queue.async { self.unlockWaitsForKeyframe = false }
        }
        lockShadeExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + LockedMac.unlockingTimeout, execute: work)
    }

    // MARK: - Client → host

    /// A window's thumbnail tapped: brought to the Desktop shown with Bring Windows to the Desktop on (kind 54), else
    /// picked to stream by itself, as always.
    func pick(window id: UInt32) {
        if bringsToDesktop { bringToDesktop(window: id) } else { select(.window(id)) }
    }

    /// The person's pick (a thumbnail, Desktop, the Apps list): the host streams this source and
    /// answers with a fresh window list. It counts for the tour as something happening.
    func select(_ source: StreamSource) {
        endQuickOpen()
        noteAction()
        request(source)
    }

    /// The Desktop button: while the Desktop streams on a Mac with two stops or more, the Mac's next stop
    /// (kind 47, DesktopDisplays); else the Desktop picked, as before, which shows the stop the Mac keeps.
    /// Only the button: this device's own Desktop requests and a gesture's go through `select`, so nothing
    /// steps by itself. VoiceOver says where a step lands once the Mac's list shows it.
    func tapDesktop() {
        endQuickOpen()
        // Back from an app in the Mac's full screen, which streams or shows on the Desktop: only the button says so, never a
        // pick of the Desktop (one before a swipe must leave the Mac where it is). No step, so nothing is kept on the button.
        if hostDesktopReturns {
            noteAction()
            choicesSent += 1
            onCaretMayMove?()
            sendAfterInput(.nextDisplay, Data())
            return
        }
        // From what the button shows, a step still kept included: a second tap goes on from the first.
        let shown = desktopStops
        guard let hold = DesktopDisplays.stepHold(desktopStreams: active == .desktop, displays: shown.displays, current: shown.current,
                                                  names: shown.names, virtual: shown.virtual) else {
            select(.desktop)
            return
        }
        noteAction()
        choicesSent += 1
        desktopStepSentFrom = (hostDesktopDisplay, Date())
        keepDesktopStep(hold)
        sendAfterInput(.nextDisplay, Data())
    }

    /// A quick launch's step once more, for a Mac that did not show the last: the button lets that one go first, or it would
    /// count both.
    func stepDesktopAgain() {
        keepDesktopStep(nil)
        tapDesktop()
    }

    /// A quick launch asks for the Virtual Desktop by its name (DesktopDisplays.ask): only of a Mac that takes one
    /// (`hostDesktopByName`); an older one would step to its next display.
    func showVirtualDesktop() {
        noteAction()
        choicesSent += 1
        onCaretMayMove?()
        sendAfterInput(.nextDisplay, DesktopDisplays.virtualDesktopAsk)
    }

    /// The stops the Desktop button goes by: this device's own step while it is kept (DesktopDisplays.holds), else the
    /// Mac's list.
    private var desktopStops: (displays: Int?, current: Int?, names: [String]?, virtual: Int?) {
        if let hold = desktopStepHold,
           DesktopDisplays.holds(hold, current: hostDesktopDisplay, elapsed: Date().timeIntervalSince(desktopStepHoldAt)) {
            return (hold.displays, hold.expected, hold.names, hold.virtual)
        }
        return (hostDesktopDisplays, hostDesktopDisplay, hostDesktopDisplayNames, hostDesktopVirtual)
    }

    /// Keeps a step on the button, and lets it go by itself when the time is up (a step the Mac refused); nil lets go now.
    private func keepDesktopStep(_ hold: DesktopDisplays.StepHold?) {
        desktopStepHoldEnd?.cancel()
        desktopStepHoldEnd = nil
        if desktopStepHold != hold { desktopStepHold = hold }
        guard hold != nil else { return }
        desktopStepHoldAt = Date()
        let end = DispatchWorkItem { [weak self] in self?.keepDesktopStep(nil) }
        desktopStepHoldEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + DesktopDisplays.stepHoldSeconds + 0.05, execute: end)
    }

    /// The Desktop button as the Mac's stops have it now (DesktopDisplays.button): its label, its dots while
    /// the Desktop streams, VoiceOver's words and what a tap does.
    var desktopButton: DesktopDisplays.Button {
        let shown = desktopStops
        return DesktopDisplays.button(displays: shown.displays, current: shown.current, names: shown.names,
                                      desktopStreams: active == .desktop, virtual: shown.virtual,
                                      virtualFirst: virtualDesktopFirst(shown.virtual), returns: hostDesktopReturns)
    }

    /// Start on the Virtual Desktop, this device's own switch (its Settings, Picture and Display), off unless turned on.
    static var startsOnVirtualDesktop: Bool {
        let d = UserDefaults.standard
        return d.object(forKey: DesktopDisplays.startKey) == nil ? DesktopDisplays.startDefaultOn : d.bool(forKey: DesktopDisplays.startKey)
    }

    /// Whether the Desktop button counts from the Virtual Desktop (stop `virtual`): that switch on, and a Mac that takes it.
    func virtualDesktopFirst(_ virtual: Int?) -> Bool {
        DesktopDisplays.virtualFirst(on: Self.startsOnVirtualDesktop, host: hostDesktopStart, virtual: virtual)
    }

    /// The switch turned in Settings: stored, and the Desktop button drawn again in its order at once.
    func setStartsOnVirtualDesktop(_ on: Bool) {
        objectWillChange.send()
        UserDefaults.standard.set(on, forKey: DesktopDisplays.startKey)
    }

    /// A window list's stops: the button follows them; after this device's own step, the first list that
    /// shows another stop (within 5 s) is said once by VoiceOver.
    private func desktopStopsChanged(_ list: WindowList) {
        if hostDesktopDisplays != list.desktopDisplays { hostDesktopDisplays = list.desktopDisplays }
        if hostDesktopDisplay != list.desktopDisplay { hostDesktopDisplay = list.desktopDisplay }
        if hostDesktopDisplayNames != list.desktopDisplayNames { hostDesktopDisplayNames = list.desktopDisplayNames }
        if hostDesktopVirtual != list.desktopVirtual { hostDesktopVirtual = list.desktopVirtual }
        if hostDesktopReturns != (list.desktopReturns == true) { hostDesktopReturns = list.desktopReturns == true }
        // This device's own step, kept on the button: let go once the Mac shows it; until then nothing is said either
        // (a list from while the Virtual Desktop is made names another stop).
        if let hold = desktopStepHold {
            if DesktopDisplays.holds(hold, current: list.desktopDisplay, elapsed: Date().timeIntervalSince(desktopStepHoldAt)) { return }
            keepDesktopStep(nil)
        }
        guard let sent = desktopStepSentFrom else { return }
        guard Date().timeIntervalSince(sent.at) < 5 else { desktopStepSentFrom = nil; return }
        guard let count = list.desktopDisplays, let shown = list.desktopDisplay, shown != sent.stop else { return }
        desktopStepSentFrom = nil
        // The stop's own words, as VoiceOver reads the button: "Virtual Desktop, 3 of 3" on the Virtual Desktop's.
        let face = DesktopDisplays.button(displays: count, current: shown, names: list.desktopDisplayNames, desktopStreams: true,
                                          virtual: list.desktopVirtual, virtualFirst: virtualDesktopFirst(list.desktopVirtual))
        UIAccessibility.post(notification: .announcement,
                             argument: face.accessibilityValue ?? DesktopDisplays.value(shown, of: count, names: list.desktopDisplayNames))
    }

    /// Asks the host to stream this source: the person's pick (`select`), or this device's own
    /// request (the Desktop on a connection's first list, a pick made again after a move), which
    /// is not the person's doing.
    private func request(_ source: StreamSource) {
        choicesSent += 1
        onCaretMayMove?()   // the Mac raises what it picks: its caret is in another window
        sendAfterInput(.selectSource, Wire.encode(source))
        #if DEBUG
        // Layout harness (mock, no connection): show the pick locally so taps can be checked.
        if connection == nil { DispatchQueue.main.async { self.active = source } }
        #endif
    }

    /// The Desktop on this device's own initiative (DiscoveryPolicy.autoDesktop): a connection's first
    /// list, a Desktop the Mac stopped, a closed window, a re-check. Its spacing starts here, and a
    /// re-check of the spacing before is over.
    private func askForDesktopByItself() {
        desktopRecheck?.cancel()
        desktopRecheck = nil
        lastAutoDesktop = Date()
        choicesAtLastAuto = choicesSent
        guard !holdsDesktopForSetup() else { return }
        requestDesktopHeld()
    }

    /// The ask itself, at once or once a new person's answer has gone to the Mac (StreamClient+Setup).
    func requestDesktopHeld() {
        request(.desktop)
        choicesAtLastAuto = choicesSent
    }
    var choicesMade: Int { choicesSent }

    /// One re-check when the spacing ends (DiscoveryPolicy's `askIn`): a list within it still said
    /// nothing streams after this device's own Desktop request (on 2026-10-28 the Mac could not start
    /// it, and nothing asked again). Due, it asks only while nothing streams still, the person chose
    /// nothing and no other automatic request went out (`autoDesktopRecheck`); that request starts its
    /// own spacing and, if it brings no stream either, its own re-check: every 10 s, never faster.
    private func recheckDesktop(in wait: Double) {
        guard desktopRecheck == nil else { return }   // one re-check a spacing
        let choices = choicesSent, last = lastAutoDesktop
        #if DEBUG
        print("session: nothing streams after this device's Desktop request; asking again in \(String(format: "%.1f", wait)) s, when the 10 s spacing ends")
        #endif
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.desktopRecheck = nil
            guard self.connected,
                  DiscoveryPolicy.autoDesktopRecheck(nothingStreams: self.active == .none, choseSince: self.choicesSent != choices,
                                                     askedSince: self.lastAutoDesktop != last) else { return }
            #if DEBUG
            print("session: still nothing streams 10 s after this device's Desktop request; asking for it again")
            #endif
            self.askForDesktopByItself()
        }
        desktopRecheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    /// The bar's long-press menu: close, minimize or full-screen a window on the Mac. The yellow light of one in the Dock
    /// brings it back (MinimizedWindow.light): the pick that a tap on its thumbnail is, which every Mac that lists it takes.
    func command(_ action: WindowCommand.Action, window id: UInt32) {
        if action == .minimize, windows.first(where: { $0.id == id })?.minimized == true { pick(window: id); return }
        noteAction()
        onCaretMayMove?()
        sendAfterInput(.windowCommand, Wire.encode(WindowCommand(id: id, action: action)))
    }

    // MARK: Bar order

    /// `windows` in the device's arrangement: arranged ones first, the rest in the host's order.
    var orderedWindows: [WindowInfo] {
        let byID = WindowsByID.first(windows, id: \.id)
        let arranged = windowOrder.compactMap { byID[$0] }
        let rest = windows.filter { !windowOrder.contains($0.id) }
        return arranged + rest
    }

    /// Moves a window to `index` of the arranged bar (a drag in progress). Main thread.
    func moveWindow(_ id: UInt32, to index: Int) {
        noteAction()
        var order = orderedWindows.map(\.id)
        guard let from = order.firstIndex(of: id), index >= 0, index < order.count, from != index else { return }
        order.remove(at: from)
        order.insert(id, at: index)
        windowOrder = order
    }

    /// Saves the arrangement for this Mac (called when a drag ends). Stale ids are kept: a window
    /// that comes back keeps its place; the list is capped so it cannot grow without bound.
    func persistWindowOrder() {
        guard !macName.isEmpty else { return }
        let live = Set(windows.map(\.id))
        let kept = windowOrder.filter { live.contains($0) } + windowOrder.filter { !live.contains($0) }
        windowOrder = Array(kept.prefix(64))
        let key = WindowOrderKeys.key(macID: sessionPinnedMacID, listed: listedMacName)
        UserDefaults.standard.set(windowOrder.map { Int($0) }, forKey: key)
        // Another window of Sill with the same Mac has the same order from here on: its next drag moves one window of this
        // order, and does not store the older one over it.
        for other in SharedSwitches.others(than: self)
        where WindowOrderKeys.key(macID: other.sessionPinnedMacID, listed: other.listedMacName) == key && other.windowOrder != windowOrder {
            other.windowOrder = windowOrder
        }
    }

    private func loadWindowOrder() {
        let d = UserDefaults.standard
        let saved = WindowOrderKeys.reads(macID: sessionPinnedMacID, listed: listedMacName).lazy.compactMap { d.array(forKey: $0) as? [Int] }.first ?? []
        windowOrder = saved.map { UInt32(truncatingIfNeeded: $0) }
    }

    private static func orderKey(for mac: String) -> String { "Sill.windowOrder." + mac }

    /// Bring Windows to the Desktop (DesktopPick): a pick sends kind 54 while this device's switch is on and this Mac takes
    /// it (`hostDesktopPick`). Read where the pick is made, so a change in Settings counts from the next tap.
    var bringsToDesktop: Bool {
        let d = UserDefaults.standard
        let on = d.object(forKey: DesktopPick.switchKey) as? Bool ?? DesktopPick.defaultOn
        return DesktopPick.brings(on: on, host: hostDesktopPick)
    }

    /// Kind 54: a thumbnail's window (`window`) or an app from the Apps list (`app`) brought to the Desktop this device
    /// shows, filling it with Fill the Desktop on. The Mac shows the Desktop and answers with a window list. Only while
    /// `bringsToDesktop`; a pick then goes nowhere else.
    func bringToDesktop(window: UInt32? = nil, app: String? = nil) {
        let fill = UserDefaults.standard.object(forKey: DesktopPick.fillKey) as? Bool ?? DesktopPick.fillDefaultOn
        guard let payload = BringToDesktop(window: window, app: app, fill: fill).checked() else { return }
        endQuickOpen()
        rememberBrought(window: window, app: app)
        noteAction()
        choicesSent += 1   // the host changes what streams: a choice, like a pick
        onCaretMayMove?()
        sendAfterInput(.bringToDesktop, Wire.encode(payload))
    }

    /// Ask the host to launch an installed app; the host selects its first window itself.
    func launch(bundleID: String) {
        endQuickOpen()
        noteAction()
        choicesSent += 1   // the host picks the launched app's window: a choice, like a pick
        onCaretMayMove?()
        sendAfterInput(.launchApp, Wire.encode(LaunchApp(bundleID: bundleID)))
    }

    /// Send one input event to the Mac. Safe to call from the main thread; the work hops to the
    /// network queue, which is serial, so the host sees events in the order they were produced.
    ///
    /// Each event is its own small TCP message (noDelay is on), which is fine at click and keystroke
    /// rates. Pointer moves are not: a Pencil drag reports at 120+ Hz, so moves are coalesced to one
    /// every 8 ms, keeping only the latest position — an intermediate cursor position is worthless
    /// once a newer one exists, and queuing them would add latency to everything behind them.
    /// Nothing else is ever dropped, and a down/up/scroll/text/key first flushes any move still
    /// waiting, so the cursor is always where it should be before the button goes down.
    /// Any client → host message. Extensions (viewport, client stats) use this; frames never go this way.
    func send(_ kind: StreamMessageKind, payload: Data) {
        let message = StreamMessage(kind: kind, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload)
        link.send(message.serialized())
    }

    /// Tells the Mac what this device takes of the stream now, when that changed (kind 65): at each list, after a move,
    /// and wherever `takesNow` can change. A Mac from before it is told nothing and sends everything. Main thread.
    func updateTakes() {
        guard let next = DeviceTakes.next(hostSays: hostTakes, said: takesSaid, now: takesNow) else { return }
        takesSaid = next
        send(.deviceTakes, payload: Wire.encode(next))
        #if DEBUG
        print("takes: told the Mac: \(next.takesPicture ? "the picture" : "no picture"), \(next.takesSound ? "the sound" : "no sound")")
        #endif
    }

    /// A recording has the Mac's sound from its first frame, muted or not: asked for from its count on.
    private var takesNow: DeviceTakes {
        DeviceTakes.now(muted: soundMuted, recording: recording.phase != .idle, left: leftSill, inCall: liveSound)
    }

    /// Share Camera's way out (StreamClient+Camera, DeviceCamera on its own queue): an offer or an epoch's format
    /// (kind 46 type 1) through `link.send`, kept in order across a move's fence; a frame (type 2) through
    /// `link.sendCamera`, refused rather than kept at a fence or a hold; the uplink the camera's pacing reads.
    /// Any thread (SessionLink's lock).
    func sendCameraControl(_ data: Data) { link.send(data) }
    func sendCameraFrame(_ data: Data) -> Bool { link.sendCamera(data) }
    var cameraUplink: SessionLink.Uplink { link.uplink }

    func sendInput(_ event: InputEvent) { sendInput(event, byPerson: true) }

    /// Unlock with Face ID (kind 51, UnlockTyping): the Mac's password, which the Mac types at its own lock screen
    /// only if it is locked at that moment. Only to a Mac that says it does (UnlockPolicy.hostTypes; the caller
    /// asks). The token its answer will carry.
    func sendUnlock(password: String) -> Int {
        unlockToken += 1
        send(.unlockTyping, payload: Wire.encode(UnlockRequest(password: password, token: unlockToken)))
        noteAction()
        return unlockToken
    }

    /// `byPerson` false: the device's own input (its pointer's move to a new frame's middle), which
    /// the device's auto-lock hold does not count as the person's use.
    private func sendInput(_ event: InputEvent, byPerson: Bool) {
        if byPerson, QuickOpenPolicy.inputEnds(streaming: active != .none, locked: macLocked) { endQuickOpen() }
        // A two-finger pinch or turn for the Mac goes only to a Mac whose window list says it takes it
        // (`pinch`, PinchRouting): an older Mac could not decode it. The surfaces ask first; this is the last word.
        switch event {
        case .magnify, .rotate: guard PinchRouting.macTakes(hostPinch) else { UnsentInput.note(.noSuchInput); return }
        // Nor a switch of its input source, but to one that says it takes it (`inputSource`, InputSource).
        case .inputSource: guard InputSource.macTakes(hostInputSource) else { UnsentInput.note(.noSuchInput); return }
        // Nor a key of the function row as its icon says (`specialKeys`, SpecialKey).
        case .specialKey: guard SpecialKey.macTakes(hostSpecialKeys) else { UnsentInput.note(.noSuchInput); return }
        // A combination by its character goes to a Mac that takes one (`combinations`, KeyCombination); any other gets the key
        // a US keyboard has it on, pressed as it always was.
        case .combination(let character, let modifiers):
            guard KeyCombination.macTakes(hostCombinations) else {
                KeyChord.usPress(character, with: KeyModifiers(rawValue: modifiers)).forEach { sendInput($0, byPerson: byPerson) }
                return
            }
        default: break
        }
        // Every input passes here, a hover and a flick's coast included: the tour's rule counts it
        // as something happening (StreamScreen.considerTour).
        lastInputAt = ProcessInfo.processInfo.systemUptime
        if byPerson {
            lastPersonInputAt = lastInputAt
            DeviceIdleTimer.shared.used()      // the person is at the device: auto-lock held off again (PR #230)
            PictureInPictureHub.shared.used(self)   // with several windows, the one used last offers it (#291)
            MicrophoneHub.shared.used(self)         // …and sends the microphone
            displayView.clock.used()                // the screen's full rate, and with it the touches' (FrameClock)
        }
        // A click or a key from any view: what the input view remembers of what was typed goes (#138).
        if TextInputRules.movesCaret(event) { onCaretMayMove?() }
        textFieldInput(event)       // Keyboard for Text Fields
        #if DEBUG
        // The tour takes every touch and the keyboard while it shows, and holds back the pointer's
        // move to a new frame's middle, so nothing should get here then; the one case expected is a
        // flick's coast still running out under Take the Tour.
        if inputPaused { print("tour: INPUT SENT WHILE THE TOUR SHOWED: \(event)") }
        #endif
        queue.async { [weak self] in
            guard let self else { return }
            // Every input hands this device the pointer, coalesced moves included, here where the
            // Mac's reports are judged, so none can slip between an input and its count.
            self.pointerNoteSent(event)
            guard case .pointer(.move, _, _) = event else {
                self.flushPendingMove()
                self.send(.input, Wire.encode(event))
                return
            }
            self.sendLatest(.input, Wire.encode(event))
        }
    }

    /// On `queue`: a message of which only the newest matters (a pointer move, a Pencil's hover), as
    /// often as `movePace` lets it; one that comes sooner waits, replacing any that waited.
    private func sendLatest(_ kind: StreamMessageKind, _ payload: Data) {
        let now = CACurrentMediaTime()
        let wait = movePace.wait(at: now)
        if wait <= 0 {
            pendingMove = nil
            movePace.went(at: now)
            send(kind, payload)
        } else {
            pendingMove = (kind, payload)   // replaces any older pending move
            if !moveFlushScheduled {
                moveFlushScheduled = true
                queue.asyncAfter(deadline: .now() + wait) { [weak self] in
                    guard let self else { return }
                    self.moveFlushScheduled = false
                    self.flushPendingMove()
                }
            }
        }
    }

    /// This device's switch for three-finger gestures (the Settings panel's This iPad group): on
    /// unless turned off. The device's own preference, never sent to the Mac; read at each gesture.
    static let gesturesKey = "Sill.trackpadGestures"
    static var gesturesOn: Bool {
        // `bool(forKey:)`, not `as? Bool`: a launch argument's "0" is a string, which it reads as
        // @AppStorage does, so the switch and the panel always agree.
        let defaults = UserDefaults.standard
        return defaults.object(forKey: gesturesKey) == nil || defaults.bool(forKey: gesturesKey)
    }

    /// This device's switch for Reverse Scrolling (the Settings panel's This iPad group; issue #143): off
    /// unless turned on. While on, a finger dragged over the picture and two fingers on the on-screen
    /// trackpad scroll the content the other way, their coast too; a connected trackpad or mouse keeps
    /// iPadOS's own Natural Scrolling (`ScrollDirection`). The device's own preference, never sent to
    /// the Mac (a scroll it turned around says so: `reversedMark`); read as each scroll begins
    /// (`InputOverlayView`, `TrackpadSurface`).
    static let reverseScrollKey = "Sill.reverseScroll"
    static var reverseScrollOn: Bool { UserDefaults.standard.bool(forKey: reverseScrollKey) }

    /// This device's switch for Hold, Then Drag (the Settings panel's This iPad group; issue #178, PR #292):
    /// `TouchHold.defaultOn` (on, Noah 2026-11-20) unless set, so never set is on and turned off stays off.
    /// On, a finger held on the picture and then moved drags with the left button, and one lifted where it
    /// was pressed right-clicks at the lift; off, the hold right-clicks at once, as before. The device's
    /// own preference, never sent to the Mac; read as each hold on the picture begins (`InputOverlayView`).
    static var holdThenDragOn: Bool {
        // `bool(forKey:)`, not `as? Bool`: a launch argument's "0" or "1" is a string, which it reads as
        // @AppStorage does, so the switch and the picture always agree.
        let defaults = UserDefaults.standard
        return defaults.object(forKey: TouchHold.key) == nil ? TouchHold.defaultOn : defaults.bool(forKey: TouchHold.key)
    }

    /// This device's switch for Larger Picture (the Settings panel's This iPhone group; issue #58,
    /// docs/larger-picture-plan.md): off unless turned on. The device's own preference, never sent to
    /// the Mac; the stream screen reads it with what streams (`active`): it acts only while a window
    /// does (`PhonePortraitLayout.largerPicture(switchOn:streaming:)`).
    static let largerPictureKey = "Sill.largerPicture"

    /// A three- or four-finger gesture a surface decided (TrackpadGestures, StrokeObserver), to the
    /// Mac as kind 28, which turns it into its own shortcut (docs/trackpad-gestures-plan.md §6.3):
    /// only while this device's switch is on and the Mac says it takes gestures. While a window
    /// streams, the Desktop first, as its button picks it: none of the views a gesture opens
    /// (Mission Control, App Exposé, Apps, Show Desktop) is in a window's picture. A pointer move
    /// still waiting goes before the gesture, as before any input but a move. Nothing else: no
    /// pointer, no scroll, and a latched modifier stays latched. Main thread. True when it went.
    @discardableResult
    func sendGesture(_ gesture: TrackpadGestures.Gesture, fingers: Int) -> Bool {
        var windowStreams = false
        if case .window = active { windowStreams = true }
        let plan = TrackpadGestures.sending(switchOn: Self.gesturesOn, connected: connected, hostGestures: hostGestures,
                                            generation: TrackpadGesture.generation, windowStreams: windowStreams)
        guard plan.send else { UnsentInput.note(.noGesture); return false }
        if plan.desktopFirst { select(.desktop) }
        onCaretMayMove?()
        let payload = Wire.encode(TrackpadGesture(gesture: gesture.rawValue, fingers: fingers))
        queue.async { [weak self] in
            guard let self else { return }
            self.flushPendingMove()
            self.send(.gesture, payload)
        }
        return true
    }

    /// On `queue`.
    private func flushPendingMove() {
        guard let move = pendingMove else { return }
        pendingMove = nil
        movePace.went(at: CACurrentMediaTime())
        send(move.kind, move.payload)
    }

    // MARK: - Apple Pencil (docs/pencil-pressure-plan.md §5)

    /// This device's switch for the Pencil as a pen, Pencil Pressure and Tilt (the Settings panel's This
    /// iPad group): off unless turned on (PencilSettings). The device's own preference, never sent to the
    /// Mac; read as each stroke begins.
    static let pencilKey = PencilSettings.pressureKey
    /// Its four switches as the device keeps them, each its own default when never set.
    static var pencilSettings: PencilSettings {
        let defaults = UserDefaults.standard
        return PencilSettings(stored: { defaults.object(forKey: $0) == nil ? nil : defaults.bool(forKey: $0) })
    }

    /// Whether a Pencil's next stroke goes to the Mac as a pen's (kind 45) rather than the mouse's
    /// (kind 8): the switch on, and a Mac whose window list says it takes one. Main thread.
    var pencilAsPen: Bool {
        PenStrokes.penMode(switchOn: Self.pencilSettings.pressure, connected: connected, hostPencil: hostPencil,
                           generation: PenInput.generation)
    }

    /// One Pencil message to the Mac (kind 45), as `sendInput` sends kind 8: it counts as input for the
    /// tour's rule and hands this device the pointer; a hover goes as pointer moves do, the newest
    /// only, and everything else at once, after a move or hover still waiting. Main thread.
    func sendPen(_ input: PenInput) {
        lastInputAt = ProcessInfo.processInfo.systemUptime
        #if DEBUG
        if inputPaused { print("tour: INPUT SENT WHILE THE TOUR SHOWED: pen \(input.phase)") }
        #endif
        let payload = Wire.encode(input)
        let place = input.samples?.last.map { CGPoint(x: $0.x, y: $0.y) }
        if input.phase == PenInput.up { onTextField?(.click(place)) }       // Keyboard for Text Fields
        let latestOnly = input.phase == PenInput.hover
        queue.async { [weak self] in
            guard let self else { return }
            self.pointerNote(place.map { .pointer($0) } ?? .other, "a Pencil's \(input.phase)")
            if latestOnly {
                self.sendLatest(.pen, payload)
            } else {
                self.flushPendingMove()
                self.send(.pen, payload)
            }
        }
    }

    // MARK: - Native Touch (kind 57; NativeTouchStroke)

    private var touchModeNow: TouchMode {
        TouchMode.stored(UserDefaults.standard.string(forKey: TouchMode.defaultsKey), mac: hostNativeTouch)
    }

    /// A finger on the picture is a finger on the Mac now. Main thread.
    var nativeTouchActs: Bool { NativeTouchStroke.begins(mode: touchModeNow, mac: hostNativeTouch) }
    /// …or will in a moment: the Mac can, and makes its touchscreen as the device asks (the first tour's card, which comes with the
    /// first picture).
    var nativeTouchChosen: Bool { touchModeNow == .native && (hostNativeTouch ?? NativeTouch.not) >= NativeTouch.can }

    /// Tells the Mac that this device's Touch Mode is Native Touch, or no longer, when that changed: it then makes its
    /// touchscreen, or takes it away. Main thread.
    func nativeTouchChanged() {
        let asks = NativeTouchStroke.asks(mode: touchModeNow, mac: hostNativeTouch, connected: connected, inFront: gamepadActive)
        guard asks != nativeTouchAsked else { return }
        nativeTouchAsked = asks
        guard hostNativeTouch != nil else { return }        // a Mac that has none, or no longer: nothing to tell it
        send(.touches, payload: Wire.encode(TouchFrame(on: asks)))
    }

    /// The fingers on the picture, to the Mac: a move goes as pointer moves do, the newest only; a finger that lands or
    /// leaves at once, after a move still waiting. The Mac's pointer follows where a finger lands and lifts, so this device
    /// is the one moving it, as with a finger in Direct Touch: the sprite stays hidden (PointerPresence). Main thread.
    private func sendTouches(_ fingers: [TouchFrame.Finger], latest: Bool) {
        guard hostNativeTouch != nil else { UnsentInput.note(.noTouches); return }
        lastInputAt = ProcessInfo.processInfo.systemUptime
        lastPersonInputAt = lastInputAt
        DeviceIdleTimer.shared.used()
        PictureInPictureHub.shared.used(self)
        MicrophoneHub.shared.used(self)
        displayView.clock.used()
        #if DEBUG
        if inputPaused { print("tour: INPUT SENT WHILE THE TOUR SHOWED: \(fingers.count) fingers") }
        #endif
        // Keyboard for Text Fields comes up only after the person's own click (TextFieldKeyboard.click): a single finger that
        // lifts is one, as a click's up is in Direct Touch. Without this the Mac's "a tap in a text field" found nobody who
        // had clicked, and the keyboard never came in Native Touch (Noah, 2026-12-25).
        if fingers.count == 1, let f = fingers.first, f.end == TouchFrame.Finger.up { textFieldInput(.pointer(.leftUp, x: f.x, y: f.y)) }
        let payload = Wire.encode(TouchFrame(touches: fingers))
        let place = fingers.first.map { CGPoint(x: $0.x, y: $0.y) }
        queue.async { [weak self] in
            guard let self else { return }
            if let place { self.pointerNote(.pointer(place), "a finger") }
            if latest {
                self.sendLatest(.touches, payload)
            } else {
                self.flushPendingMove()
                self.send(.touches, payload)
            }
        }
    }

    /// A stroke begins: whether as fingers. One that does not, though Native Touch is chosen, is said (UnsentInput).
    private func nativeTouchBegins() -> Bool {
        if !nativeTouchActs, touchModeNow == .native { UnsentInput.note(.notNative) }
        return nativeTouchActs
    }

    var nativeTouchLink: NativeTouchLink {
        NativeTouchLink(begins: { [weak self] in self?.nativeTouchBegins() ?? false },
                        whyNot: { [weak self] in self.flatMap { NativeTouchStroke.whyNot(mode: $0.touchModeNow, mac: $0.hostNativeTouch) } },
                        send: { [weak self] in self?.sendTouches($0, latest: $1) })
    }

    /// The Pencil's tip on the glass, for the fingers that say nothing meanwhile (PenStrokes.Palm):
    /// shared by the stream's overlay, which sees the Pencil, and the portrait trackpad under it,
    /// where the hand that holds it rests. Main thread.
    private var palm = PenStrokes.Palm()

    /// The Pencil's tip landed (`true`) or lifted, at `time` (a touch's clock).
    func pencilTouching(_ touching: Bool, at time: TimeInterval) { palm.pencil(touching: touching, at: time) }

    /// Whether a finger stroke that began at `began` (a touch's clock) says nothing: a resting palm, while
    /// the Pencil goes as a pen and Ignore Fingers While Drawing is on (PencilSettings.palmRule). Else a
    /// finger is a finger, as with a Pencil that is the mouse.
    func fingersSilent(strokeBeganAt began: TimeInterval) -> Bool {
        Self.pencilSettings.palmRule(penMode: pencilAsPen) && palm.silent(strokeBeganAt: began)
    }

    /// What the stream's input view needs of this client for Dictated Line Breaks across a chat box's lines
    /// (kind 56): whether the Mac answers, a message behind the input on its way, and the Mac's answers.
    var dictatedBreakLink: DictatedBreakLink {
        DictatedBreakLink(macAnswers: { [weak self] in (self?.hostDictatedBreaks ?? 0) >= DictatedBreak.generation },
                          macChecks: { [weak self] in SystemSuggestions.macChecks(self?.hostDictatedBreaks) },
                          send: { [weak self] in self?.sendAfterInput(.dictatedBreak, Wire.encode($0)) },
                          listen: { [weak self] in self?.dictatedBreakReceived = $0 })
    }

    /// What the stream's surfaces need of this client for a Pencil.
    var penLink: PenLink {
        PenLink(asPen: { [weak self] in self?.pencilAsPen ?? false },
                send: { [weak self] in self?.sendPen($0) },
                touching: { [weak self] in self?.pencilTouching($0, at: $1) },
                fingersSilent: { [weak self] in self?.fingersSilent(strokeBeganAt: $0) ?? false },
                settings: { Self.pencilSettings })
    }

    private func send(_ kind: StreamMessageKind, _ payload: Data) {
        let message = StreamMessage(kind: kind, timestamp: Date().timeIntervalSince1970,
                                    isKeyframe: false, payload: payload)
        link.send(message.serialized())
    }

    /// A pick, a launch, a window's button or a menu item, behind the input already on its way
    /// (`sendInput` hops to `queue`, which is serial): what an input method was still composing, sent
    /// just before as `onCaretMayMove` let go of it, and anything typed a moment earlier reach the Mac
    /// before it moves the caret, where the caret was. Sent straight away, it could overtake them.
    private func sendAfterInput(_ kind: StreamMessageKind, _ payload: Data) {
        queue.async { [weak self] in self?.send(kind, payload) }
    }

    // MARK: - The pointer (docs/pointer-visibility-plan.md §7.3)
    //
    // Who moved the Mac's pointer last decides what the one sprite shows: the Mac (its own mouse, an
    // app warping it) or another device, and the sprite is the Mac's pointer where kind 26 says it is,
    // over the stream; this device, and the sprite is its own only for the portrait trackpad (the
    // Pencil's with Q2's flip), else nothing. This device's input makes it the one (on `queue`, in
    // sendInput's block); a fresh report from the Mac (kind 26, on `queue` too) makes it the Mac's.
    // `renderPointer` puts the result on screen.

    /// Hands the sprite what it shows now: the feed as it stands, this device's own pointer, the
    /// layout, `active` and the pad's fingers (PointerPresence.sprite). Runs when any of them changes,
    /// and at Q1's timer. Main thread.
    func renderPointer() {
        presence.follow(pointerFeed.current)
        let now = ProcessInfo.processInfo.systemUptime
        onPointerChange?(presence.sprite(now: now))
        // Q1's flip: one re-render when the trackpad's pointer is due to go. Never while the linger
        // is off (its end is then nil), and never again once that time has passed.
        lingerRender?.cancel()
        lingerRender = nil
        if let ends = presence.lingerEnds, ends >= now {
            let work = DispatchWorkItem { [weak self] in self?.renderPointer() }
            lingerRender = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (ends - now) + 0.01, execute: work)
        }
    }

    /// This device's own pointer and what drew it (§7.5): the trackpad's cursor, the Pencil's
    /// position, or nil for a finger on the stream, typing, a key or the iPad's own pointer (iPadOS
    /// draws that one). Called alongside the input that goes out anyway, never instead of it. A flip
    /// between none and some still tells the host (`setLocalCursor`), as it did; the Mac's arrow
    /// never does. Main thread.
    func setOwnPointer(_ p: CGPoint?, from origin: PointerPresence.Origin) {
        let flipped = (p == nil) != (presence.own == nil)
        presence.setOwn(p, from: origin)
        if flipped { setLocalCursor(p != nil) }
        renderPointer()
    }

    /// The feed, from one look, for the pad (§7.3): its anchor, where a trackpad stroke carries on from
    /// (the newer of the Mac's last position over the stream and this device's last pointer event),
    /// and its re-seeds, how many times the Mac or another device took the pointer from this device
    /// or moved it on, which the pad compares with its own count to re-seed from the anchor
    /// mid-stroke (PadCursor.catchUp). Any thread.
    var pointerFeedState: PointerFeedState { pointerFeed.current }

    /// The laptop layout (inner or outer portrait), where the trackpad's pointer shows. Main thread.
    func setPointerLayout(portrait: Bool) {
        guard presence.portrait != portrait else { return }
        presence.portrait = portrait
        renderPointer()   // a rotation: the trackpad's arrow goes in landscape and comes back in portrait
    }

    /// How many fingers are on the portrait pad; only Q1's flip reads it. Main thread.
    func trackpadFingers(_ n: Int) {
        presence.fingers(n, now: ProcessInfo.processInfo.systemUptime)
        renderPointer()
    }

    /// A key from the portrait key row: it hands this device the pointer, as every input does, and
    /// keeps what the sprite shows (PointerPresence.ownForKeyRow): the Mac's arrow stays where it is,
    /// as this device's own, instead of the pad's cursor from before the Mac took over. Main thread.
    func sendFromKeyRow(_ event: InputEvent) {
        presence.follow(pointerFeed.current)
        if let kept = presence.ownForKeyRow() { setOwnPointer(kept.own, from: kept.origin) }
        sendInput(event)
    }

    /// The frame's size changed (another source, an Aa resize): this device's own pointer, while it
    /// shows under this device's control, starts again in the middle and the Mac's goes there too, as
    /// before; the Mac's arrow waits for the host's next report, which is in the new geometry already
    /// (PointerPresence.recentresOnNewFrame). The display view calls it. Main thread.
    func pointerFrameChanged() {
        presence.follow(pointerFeed.current)
        guard presence.recentresOnNewFrame(now: ProcessInfo.processInfo.systemUptime) else { return }
        setOwnPointer(CGPoint(x: 0.5, y: 0.5), from: presence.origin)
        // While the tour shows nothing goes to the Mac as input, nor while Picture in Picture shows the
        // picture outside Sill's window (#291): its cursor follows at the end.
        if deviceInputHeld { pointerMoveOwed = true; return }
        sendInput(.pointer(.move, x: 0.5, y: 0.5), byPerson: false)
    }

    /// A new session, or none (a new dial, a remote dial's winner, tearDown): the Mac has the pointer
    /// until this device's first input (Q6), nowhere yet. Reset on main, so the sprite goes at once,
    /// and again on `queue`, behind anything of the old connection still being handled there, so no
    /// late report of it outlives the reset. Main thread.
    private func resetPointerFeed() {
        pointerFeed.reset()
        queue.async {
            self.pointerFeed.reset()
            #if DEBUG
            self.pointerStaleLoggedAt = -.infinity
            self.pointerRestatementLoggedAt = -.infinity
            self.pointerHeard = false
            #endif
            DispatchQueue.main.async { self.renderPointer() }
        }
        renderPointer()
    }

    /// The session is over (tearDown): the feed, this device's own pointer and the pad's fingers.
    private func resetPointer() {
        resetPointerFeed()
        presence.fingers(0, now: ProcessInfo.processInfo.systemUptime)
        setOwnPointer(nil, from: .none)
    }

    /// On `queue`, in sendInput's block: one input this device sends, coalesced moves included. It
    /// makes this device the one moving the pointer, a pointer event's position the anchor, and a
    /// position among those it sent lately (a hand-over's carry-over reads them); main is told only
    /// when the pointer came here with it.
    private func pointerNoteSent(_ event: InputEvent) {
        switch event {
        case .pointer(let action, let x, let y): pointerNote(.pointer(CGPoint(x: x, y: y)), "a pointer \(action)")
        case .scroll(let x, let y, _, _): pointerNote(.scroll(CGPoint(x: x, y: y)), "a scroll")
        case .scrollGesture(let phase, let x, let y, _): pointerNote(.scroll(CGPoint(x: x, y: y)), "a scroll's \(phase)")
        case .text: pointerNote(.other, "text")
        case .key(let usage, let down, _): pointerNote(.other, "key \(usage) \(down ? "down" : "up")")
        case .inputSource: pointerNote(.other, "a keyboard switch")
        case .specialKey(let name, _): pointerNote(.other, "the \(name) key")
        case .combination: pointerNote(.other, "a combination")
        case .magnify(let phase, let x, let y, _): pointerNote(.scroll(CGPoint(x: x, y: y)), "a pinch's \(phase)")
        case .rotate(let phase, let x, let y, _): pointerNote(.scroll(CGPoint(x: x, y: y)), "a turn's \(phase)")
        }
    }

    /// The same for what was sent, whichever kind carried it (a Pencil's message is a pointer event at
    /// its last sample; its leave has no place). `what` names it for a debug build's console only.
    private func pointerNote(_ sent: PointerFeedState.Sent, _ what: @autoclosure () -> String) {
        guard pointerFeed.sent(sent, now: CACurrentMediaTime()) else { return }
        #if DEBUG
        // What took it, so a console says which input went (full screen's swipe in sends none).
        print("pointer: this device has it (\(what()))")
        #endif
        DispatchQueue.main.async { self.renderPointer() }
    }

    /// On `queue`: kind 26, where the Mac's pointer is while this device is not the one moving it.
    /// Judged here, where this device's input is sent and counted: stale when the Mac built it before
    /// reading this device's latest input (its `seen` below what SessionLink counted on this
    /// connection, or a coalesced move still waiting to go out); during a hand-over's carry-over, this
    /// device's own position reported back; else news, the pointer the Mac's (§3.3, §7.3).
    private func receivePointer(_ data: Data) {
        guard let report = Wire.decode(MacPointer.self, from: data) else { return }
        let sentOnSession = link.inputsOnSession
        let movePending = pendingMove != nil
        let position = report.position.map { CGPoint(x: $0.x, y: $0.y) }
        let now = CACurrentMediaTime()
        switch pointerFeed.report(at: position, seen: report.seen, sentOnSession: sentOnSession, movePending: movePending, now: now) {
        case .stale:
            #if DEBUG
            if now - pointerStaleLoggedAt >= 1 {
                pointerStaleLoggedAt = now
                print("pointer: ignored a position the Mac sent before reading this device's input (seen \(report.seen ?? 0), sent \(sentOnSession)\(movePending ? ", a move waiting" : ""))")
            }
            #endif
        case .restatement:
            #if DEBUG
            if now - pointerRestatementLoggedAt >= 1 {
                pointerRestatementLoggedAt = now
                print("pointer: ignored the Mac restating this device's own position on the new connection")
            }
            #endif
        case .news(let tookOver, let changed):
            #if DEBUG
            // Once per hand-over, and the session's first report: not per position.
            if tookOver || !pointerHeard {
                print(position.map { String(format: "pointer: the Mac has it at %.4f,%.4f", Double($0.x), Double($0.y)) }
                      ?? "pointer: the Mac has it, off the stream")
            }
            pointerHeard = true
            #endif
            guard changed else { return }
            // Rendered whatever connection carries the session by then: the render only reads the
            // feed, which holds this report already, so it is never wrong. A report that lands just
            // before a move hands the session to a new connection (`finishMove`) was otherwise never
            // drawn: the new connection's first report says the same, which changes nothing, so
            // nothing rendered it until the Mac's pointer moved again (the review, 2026-09-27).
            DispatchQueue.main.async { self.renderPointer() }
        }
    }

    #if DEBUG
    /// The layout harness (`-SillPointer`, ContentView): the mock's pointer in one of the plan's
    /// states, as the feed and this device's input would leave it: `mac@X,Y` (the Mac has it, over
    /// the stream), `hidden` (the Mac has it, off the stream), `device@X,Y` (this device's trackpad),
    /// `pencil@X,Y` (its Pencil) or `pen@X,Y` (its Pencil hovering as a pen); `pencilShows` is Q2's
    /// flip (`-SillPencilPointer 1`). False for
    /// a state it does not know. Main thread.
    func debugSeedPointer(_ state: String, pencilShows: Bool) -> Bool {
        let parts = state.lowercased().split(separator: "@", maxSplits: 1).map(String.init)
        var at: CGPoint?
        if parts.count == 2 {
            let xy = parts[1].split(separator: ",").compactMap { Double($0) }
            guard xy.count == 2 else { return false }
            at = CGPoint(x: xy[0], y: xy[1])
        }
        presence.pencilShowsPointer = pencilShows
        switch (parts[0], at) {
        case ("mac", let p?):
            _ = pointerFeed.report(at: p, seen: 0, sentOnSession: 0, movePending: false, now: CACurrentMediaTime())
        case ("hidden", nil):
            _ = pointerFeed.report(at: nil, seen: 0, sentOnSession: 0, movePending: false, now: CACurrentMediaTime())
        case ("device", let p?):
            _ = pointerFeed.sent(.pointer(p), now: CACurrentMediaTime())
            presence.setOwn(p, from: .trackpad)
        case ("pencil", let p?):
            _ = pointerFeed.sent(.pointer(p), now: CACurrentMediaTime())
            presence.setOwn(p, from: .pencil)
        case ("pen", let p?):
            _ = pointerFeed.sent(.pointer(p), now: CACurrentMediaTime())
            presence.setOwn(p, from: .penHover)
            presence.cursorIsAppOwn = true   // over an app's own cursor (a brush outline), where it shows
        default:
            return false
        }
        renderPointer()
        return true
    }
    #endif

    // MARK: - Host → client

    /// Reads `c` (MessageReader) for as long as SessionLink reads it: a replaced connection's
    /// reading stops at its next read instead of reading from the new one, and the direct connection
    /// a move is leaving is read on until its fence's pong (`deliver`), by the same reader, so no
    /// message is split between two. Every header and every piece of a payload stamps liveness
    /// (`lastReceivedAt`), so a large message crossing a slow path keeps its session alive. On
    /// `queue`.
    private func startReading(_ c: NWConnection) {
        MessageReader(connection: c,
                      stillReads: { [weak self] in self?.link.reads(c) ?? false },
                      onBytes: { [weak self] _ in self?.lastReceivedAt = CACurrentMediaTime() },
                      onMessage: { [weak self] header, data in self?.deliver(header, data, from: c) },
                      onEnd: { [weak self] end in self?.readingEnded(c, end) }).start()
    }

    /// `c`'s reading ended by itself. On `queue`.
    private func readingEnded(_ c: NWConnection, _ end: MessageReader.End) {
        switch end {
        case .closed(let error):
            // EOF (the host closed cleanly) or a read error, between messages or in the middle of
            // one: both mean the Mac is gone.
            if let error { print("read error: \(error)") }
            connectionLost(c, error: error)
        case .tooBig(let header):
            // Nothing a Sill host sends is bigger (docs/remote-access-plan.md §3.7): closed, and on
            // a remote dial that is "not Sill".
            print("closing: the host announced a \(header.payloadLength)-byte message (kind \(header.kind.rawValue))")
            connectionLost(c, end: .notSill)
            c.cancel()
        }
    }

    /// On the network queue. A message from the session's connection is handled. One from the
    /// direct connection a move is leaving only matters if it is the fence's pong, which says the
    /// Mac has read everything sent there; the network connection brings all the rest.
    private func deliver(_ header: StreamHeader, _ data: Data, from c: NWConnection) {
        if c === connection {
            handle(header, data, from: c)
        } else if header.kind == .pong, let released = link.fenceReturned(data, on: c) {
            fenceEnded(c, released, why: "the Mac has read all the direct connection carried")
        }
    }

    /// On the network queue; `c` is the connection it came on (the session's, a moment ago: a move may take it over meanwhile).
    private func handle(_ header: StreamHeader, _ data: Data, from c: NWConnection) {
        receivedBytes += Int64(StreamMessage.headerLength + data.count)
        // What only a Mac this device paired with may say (its files, its copies, its wish for the camera…) is dropped
        // here from any other, whatever it says of itself (MacTrust.into).
        guard MacTrust.hears(header.kind, proven: link.proven) else {
            #if DEBUG
            if MacTrust.into(header.kind) == .proven {
                print("trust: a message of kind \(header.kind.rawValue) not heard: this Mac is not one this device paired with")
            }
            #endif
            return
        }
        #if DEBUG
        LatencyTest.shared?.heard(header, bytes: data.count)       // -SillLatency: the Mac's clock beside this one
        #endif
        testProbe?.heard(header, bytes: data.count)
        switch header.kind {
        case .parameterSets:
            if let ps = ParameterSets(encoded: data) {
                lastParameterSets = ps
                if data != lastParameterSetsData { framesSinceKeyframe += 1 }   // a new picture: the kept keyframe is not it
                lastParameterSetsData = data
                recordingTap?.parameterSets(data, arrival: CACurrentMediaTime())
                onParameterSets?(ps)
            }
        case .frame:
            // Every frame is a sample, stamped on arrival before the hand-off to the display layer:
            // the worst frame of a second is the stutter, and one sample in fifteen missed it.
            // Clocks that disagree can make an age negative; nothing arrives before it was sent, so
            // that reads as 0, which keeps -1 free on the wire for "no frame this second".
            let age = (Date().timeIntervalSince1970 - header.timestamp) * 1000
            if age.isFinite { frameAgeSamples.append(min(max(age, 0), Self.sampleCeilingMs)) }
            frameCounter += 1
            videoBytesCounter += data.count
            if header.isKeyframe { keyframeCounter += 1 }
            let arrival = CACurrentMediaTime()
            framesSinceKeyframe = header.isKeyframe ? 0 : framesSinceKeyframe + 1
            if header.isKeyframe, let ps = lastParameterSets {
                lastKeyframe = (data, ps, header.timestamp, arrival)   // the tile's picture (ConnectionList); its payload, not a copy
                if let token = keyframeWanted {
                    keyframeWanted = nil
                    DispatchQueue.main.async { self.freshKeyframeCame(token, timedOut: false) }
                }
            }
            // The first keyframe after a locked Mac's unlock: its picture is back, the cover goes.
            if header.isKeyframe, unlockWaitsForKeyframe {
                unlockWaitsForKeyframe = false
                DispatchQueue.main.async { self.lockShadeChanged(LockedMac.shade(self.lockShade, frameIsKeyframe: true)) }
            }
            frameForSound(header)
            // The recording takes every frame as it came, before the display's own waits (Picture in Picture's
            // pause, a flushed layer, a locked Mac's blank): docs/recording-plan.md, rule 5.
            recordingTap?.frame(data, stamp: header.timestamp, isKeyframe: header.isKeyframe, arrival: arrival)
            onFrame?(data, header.isKeyframe, header.timestamp)
        case .identityProof:
            quantumProofArrived(data, on: c)
        case .windowList:
            guard let list = Wire.decode(WindowList.self, from: data) else { return }
            let from = connection
            // A Mac switched to another user (docs/locked-mac-plan.md): its picture goes at once, here,
            // before any later frame (the Mac sends a black placeholder; an older one's last frame would stay
            // otherwise), and after the unlock the first keyframe ends the cover. This session's own screen
            // locked: the Mac streams its lock screen, so the picture stays.
            // The off-console view (docs/off-console-plan.md): the Mac shows this session anyway, so its picture
            // stays and nothing covers it (LockedMac.covers).
            let why = LockedMac.why(list)
            let view = LockedMac.view(list)
            let wasOffConsole = offConsoleListed
            let covered = LockedMac.covers(why, view: view)
            if covered, !wasOffConsole { onBlank?() }
            offConsoleListed = covered
            // The cover ends at the first keyframe after the Mac's picture comes back (LockedMac.shade): an
            // unlock, or this session back on the console with its screen locked, whose lock screen streams
            // (Noah's switch back of 2026-11-01: the list said locked, the lock screen's keyframe came, and
            // the cover sat its 4 s instead). Off console no frame of the Mac comes, so no keyframe ends it.
            switch why {
            case nil: if lockListed { unlockWaitsForKeyframe = true }
            case .screenLocked: if wasOffConsole { unlockWaitsForKeyframe = true }
            case .otherUser: unlockWaitsForKeyframe = false
            }
            lockListed = why != nil
            DispatchQueue.main.async {
                // Only from the current connection: a list queued by a replaced one must not
                // describe the next session.
                guard self.connection === from else { return }
                // A remote session, and one at home over TLS, is connected at its first window list,
                // not at `.ready`: the Mac has admitted this device's key.
                self.remoteSessionReady()
                self.homeSessionReady()
                // The host this session runs on, which a move to the network must reach again
                // (`moveProbed`); its first list is what lets a move start.
                self.sessionHost = list.launchID
                if self.hostVersion != list.hostVersion { self.hostVersion = list.hostVersion }
                self.hostStats = list.stats
                if self.hostConnectionTest != list.connectionTest { self.hostConnectionTest = list.connectionTest }
                self.updateStatsAsk()
                self.hostTakes = list.deviceTakes
                self.updateTakes()
                self.quantumListed(list.pqIdentity, on: from)
                self.hostTextFocusChanged(list.textFocus)
                if self.hostProtocol != list.protocol { self.hostProtocol = list.protocol }
                if self.hostGestures != list.gestures { self.hostGestures = list.gestures }
                if self.hostPinch != list.pinch { self.hostPinch = list.pinch }
                self.hostInputSource = list.inputSource
                if self.hostSpecialKeys != list.specialKeys { self.hostSpecialKeys = list.specialKeys }
                if self.hostKeyLegends != list.keyLegends { self.hostKeyLegends = list.keyLegends }
                self.hostCombinations = list.combinations
                if self.hostCapsLockSwitches != (list.capsLockSwitches == true) { self.hostCapsLockSwitches = list.capsLockSwitches == true }
                self.hostKeyRepeat = list.keyRepeat
                self.hostDictatedBreaks = list.dictatedBreaks
                if self.hostAppDates != list.appDates { self.hostAppDates = list.appDates }
                self.macKeys.listed(list.macKeys)
                #if DEBUG
                self.runMacKeyScript()      // -SillMacKey
                #endif
                if self.hostRecordings != list.recordings { self.hostRecordings = list.recordings }
                if self.hostDesktopPick != list.desktopPick { self.hostDesktopPick = list.desktopPick }
                if self.hostDesktopStart != list.desktopStart { self.hostDesktopStart = list.desktopStart }
                self.hostDesktopByName = list.desktopByName
                if self.hostUnlockTyping != list.unlockTyping { self.hostUnlockTyping = list.unlockTyping }
                if self.macBattery != list.macBattery { self.macBattery = list.macBattery }
                self.desktopStopsChanged(list)
                // A locked Mac's list has no windows: the drawer and the panel say why, the cover over the
                // stream too (LockedMac).
                if self.lockWhy != why { self.lockWhy = why }
                if self.lockView != view { self.lockView = view }
                if self.lockBlind != LockedMac.blind(list) { self.lockBlind = LockedMac.blind(list) }
                self.lockShadeChanged(LockedMac.shade(self.lockShade, list: why, view: view))
                #if DEBUG
                print("lock: list \(list.locked == true ? "locked" : "unlocked")\(list.offConsole == true ? ", off console" : "")\(view ? ", the off-console view" : ""); cover \(self.lockShade.map { "\($0)" } ?? "none")")
                #endif
                // The clipboard: subscribe (or stop) as the Mac's word and this device's switch say.
                self.hostClipboardChanged(list.clipboard)
                // Share Camera: offer (or not) as the Mac's word and this device's switch say.
                self.hostCameraChanged(list.camera)
                if self.hostPencil != list.pencil { self.hostPencil = list.pencil }
                // Game controllers: whether their states go (GamepadPolicy).
                if self.hostGamepads != list.gamepads { self.hostGamepads = list.gamepads }
                // Native Touch: whether it is a choice, and whether the Mac's touchscreen is there.
                if self.hostNativeTouch != list.nativeTouch { self.hostNativeTouch = list.nativeTouch }
                // Files and photos: what the rows and the share sheet's question offer.
                self.hostFilesChanged(list.files)
                self.hostSyncChanged(list.sync)
                // The microphone: offer, record or stop as the Mac's word and this device's switch say.
                self.hostMicrophoneChanged(list.microphone)
                if !self.sessionListed {
                    self.sessionListed = true
                    #if DEBUG
                    switch (list.hostVersion, list.protocol) {
                    case (nil, nil): print("host: no version (a Mac from before 2026-09-25)")
                    case (nil, let p?): print("host: no version, protocol \(p)")
                    case (let v?, let p): print("host: Sill \(v), protocol \(p.map(String.init) ?? "?")")
                    }
                    #endif
                    self.moveToNetworkIfListed()
                    self.followBestPath()
                    self.moveHomeIfListed()
                    // Once per connection, now that the Mac has let this device in: the Mac's menus,
                    // their top level now and again whenever it changes (a Mac from before them skips it).
                    self.subscribeToMenus()
                    #if DEBUG
                    InputScript.sessionListed(self)   // -SillInputScript: its clock starts here
                    SettingsScript.sessionListed(self)   // -SillSettingsScript: and this one's
                    if let test = UserDefaults.standard.string(forKey: "SillMoveHomeTest") { self.beginMoveHomeTest(test) }
                    #endif
                }
                if self.listedMacName != list.macName {
                    let loads = WindowOrderKeys.loads(was: self.listedMacName, now: list.macName)
                    self.listedMacName = list.macName
                    // The Mac renamed while connected keeps its order (WindowOrderKeys); a new session loads it.
                    if loads { self.loadWindowOrder() } else {
                        self.persistWindowOrder()
                        // Its row may have been listed under the new name before this list said it.
                        self.moveToNetworkIfListed()
                        self.followBestPath()
                    }
                }
                self.retitleSession()
                let previous = self.active
                // Under Settings only what changed (`underSettings`).
                if !self.underSettings || self.windows != list.windows { self.windows = list.windows }
                if !self.underSettings || self.active != list.active { self.active = list.active }
                // Forget thumbnails for windows that are gone.
                let live = Set(list.windows.map(\.id))
                if !self.underSettings || !self.thumbnails.keys.allSatisfy(live.contains) {
                    self.thumbnails = self.thumbnails.filter { live.contains($0.key) }
                }
                // The first list after a move without a fence: if the Mac stopped the stream meanwhile,
                // what this device was watching is picked again (`resumeSource`).
                if let resume = self.resumeSource {
                    self.resumeSource = nil
                    if list.active == .none {
                        var pick = resume
                        if case .window(let id) = resume, !list.windows.contains(where: { $0.id == id && $0.minimized != true }) { pick = .desktop }
                        #if DEBUG
                        print("path: nothing streams on the new connection: picking \(pick) again")
                        #endif
                        self.request(pick)
                        return
                    }
                }
                // A quick launch's next request (QuickOpenPolicy), which waits for the Desktop below to stream first.
                self.rememberForQuickOpen()
                if self.quickOpenList() { return }
                // The device starts on the Desktop, never on an empty panel (DiscoveryPolicy.autoDesktop):
                // on the first list of a connection, again when the Mac stopped the Desktop it streamed
                // (its capture stopped: issue #69), and when the window being watched has closed. Not
                // when a pick failed (the host still lists the window): that is the user's to retry. At
                // most once every 10 s, so a host that cannot start the Desktop does not loop; and once
                // more when those 10 s end if its own request brought nothing that lasted (`askIn`: on
                // 2026-10-28 the Mac could not start it, and the panel stayed black).
                if list.active == .none, !Self.noAutoDesktop {
                    let watched: DiscoveryPolicy.Watched
                    switch previous {
                    case .none: watched = .nothing
                    case .desktop: watched = .desktop
                    case .window(let id): watched = .window(listed: list.windows.contains { $0.id == id && $0.minimized != true })
                    }
                    switch DiscoveryPolicy.autoDesktop(watched: watched, sinceLastAuto: Date().timeIntervalSince(self.lastAutoDesktop),
                                                       choseSinceLastAuto: self.choicesSent != self.choicesAtLastAuto) {
                    case .ask:
                        #if DEBUG
                        if watched == .desktop { print("session: the Mac stopped the Desktop; asking for it again") }
                        #endif
                        self.askForDesktopByItself()
                    case .askIn(let wait):
                        self.recheckDesktop(in: wait)
                    case .askAfterWait:
                        guard case .window(let id) = previous else { break }
                        // A window can drop off the list for a second or two (a Space change,
                        // full screen): only a window still gone after that has really closed.
                        // Not if the user picked or launched something meanwhile: this request
                        // could reach the host after that choice has started and replace it.
                        // Two seconds plus the worst recent round trip: from afar the host's next
                        // list, which would bring the window back, takes that much longer.
                        let choices = self.choicesSent
                        let wait = 2 + Double(self.lastRttMaxMs ?? 0) / 1000
                        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                            guard let self, self.connected, self.active == .none, self.choicesSent == choices,
                                  !self.windows.contains(where: { $0.id == id && $0.minimized != true }) else { return }
                            self.askForDesktopByItself()
                        }
                    case .leave:
                        break
                    }
                }
            }
        case .thumbnail:
            guard let (windowID, jpeg) = ImageBlob.decodeThumbnail(data),
                  let image = UIImage(data: jpeg) else { return }
            DispatchQueue.main.async {
                // The same picture again (a Mac before 0.7.1 sends each anew): nothing to draw.
                guard self.thumbnails[windowID] == nil || self.thumbnailData[windowID] != jpeg else { return }
                self.thumbnailData[windowID] = jpeg
                self.showThumbnail(image, of: windowID)
            }
        case .appIcon:
            guard let (bundleID, png) = ImageBlob.decodeIcon(data),
                  let image = UIImage(data: png) else { return }
            DispatchQueue.main.async {
                // A larger one asked for stays (SharpIcons).
                let had = self.icons[bundleID].map { Int($0.size.width * $0.scale) }
                if SharpIcons.replaces(had, with: Int(image.size.width * image.scale)) { self.icons[bundleID] = image }
            }
        case .appList:
            guard let apps = Wire.decode([AppInfo].self, from: data) else { return }
            DispatchQueue.main.async { self.apps = apps; self.rememberForQuickOpen() }
        case .appDates:
            // The Mac's answer to the Apps list's ask (`askForAppDates`).
            guard let answer = AppDates.read(data) else { return }
            let from = connection
            DispatchQueue.main.async {
                guard self.connection === from, self.appDates[answer.of] != answer else { return }
                self.appDates[answer.of] = answer
            }
        case .macKey:
            // The Mac's answer to one of its own keys, or a toggle that changed (MacKeyLink).
            guard let answer = MacKeyAnswer.read(data) else { return }
            let from = connection
            DispatchQueue.main.async {
                guard self.connection === from else { return }
                self.macKeys.received(answer)
            }
        case .dictatedBreak:
            // The Mac's answer to a dictated line break's ask, or a correction it dropped (DictatedBreaks.swift):
            // for the stream's input view.
            guard let message = Wire.decode(DictatedBreak.self, from: data) else { return }
            DispatchQueue.main.async { [weak self] in
                self?.dictatedBreakReceived?(message)
                if message.dropped == DictatedBreak.checkedDropped { self?.onTextField?(.refused) }
            }
        case .cursorKind:
            // Kept until the kind 14 it comes before, so the shape and whether it is a standard cursor
            // change together (PointerPresence.cursorIsAppOwn).
            pendingCursorKind = Wire.decode(CursorKind.self, from: data)
        case .cursorShape:
            let kind = pendingCursorKind
            pendingCursorKind = nil
            guard let (hotspot, size, png) = CursorShapeBlob.decode(data), let image = UIImage(data: png) else { return }
            DispatchQueue.main.async {
                self.cursorShape = CursorShape(image: image, hotspot: hotspot, size: size)
                // None before it (a Mac from before kind 50): a standard cursor, as far as the Pencil goes.
                let appOwn = kind?.standard == false
                if self.presence.cursorIsAppOwn != appOwn { self.presence.cursorIsAppOwn = appOwn; self.renderPointer() }
            }
        case .macPointer:
            receivePointer(data)
        case .textFocus:
            // Whether the cursor on the Mac stands in a text field, and whether this device's tap was in it.
            receiveTextFocus(data)
        case .audio:
            // The Mac's sound: a format, or packets (StreamClient+Audio, AudioOutput).
            receiveAudio(header, data)
        case .macStats:
            // Stats for Nerds: the Mac's last second, kept for the overlay's next tick; never published (the overlay
            // reads it once a second), and dropped whole past its cap or from a replaced connection.
            guard let figures = StatsWire.figures(data) else { return }
            let from = connection
            DispatchQueue.main.async {
                guard self.connection === from, self.statsAsked else { return }
                self.macStats = (figures, ProcessInfo.processInfo.systemUptime)
            }
        case .connectionTest:
            // Connection Test: the Mac's answers and its padding, to the running test alone.
            testProbe?.came(data)
        case .hostSettings:
            guard let state = Wire.decode(HostSettingsState.self, from: data) else { return }
            let from = connection
            DispatchQueue.main.async {
                // A state from a connection that has since been replaced must not outlive its reset.
                guard self.connection === from else { return }
                self.receiveSettings(state)
            }
        case .pong:
            // A Paste's receipt (StreamClient+Clipboard): its own random payload, not a time.
            if data.count == ClipboardPolicy.receiptLength {
                DispatchQueue.main.async { self.clipboardReceiptCame(data) }
                return
            }
            // The host echoes the ping's payload unchanged: our own monotonic send time.
            guard data.count >= 8 else { return }
            let sent = Double(bitPattern: data.readBigEndianUInt64())
            let rtt = (CACurrentMediaTime() - sent) * 1000
            if rtt.isFinite, rtt >= 0 { rttSamples.append(min(rtt, Self.sampleCeilingMs)) }
            testProbe?.ponged(sent.bitPattern, ms: rtt)
            #if DEBUG
            LatencyTest.shared?.wentRound(rtt / 1000)
            #endif
            // For DiscoveryPolicy.pongSilence: over a cable the browser no longer lists, no pong means
            // no path.
            let at = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                self.heardPong(at)
                self.quickOpenHeard(sent: sent)
            }
        case .macInfo:
            // Who this Mac is and how to reach it from afar (StreamClient+Remote), with the key the
            // connection it came on showed in its handshake (nil on a plain one): only a kind 18
            // that key signed speaks for this session's Mac (DiscoveryPolicy.macInfoNamesSession).
            guard let signed = Wire.decode(SignedMacInfo.self, from: data) else { return }
            let from = connection
            let key = from.flatMap { RemoteTLS.peerFingerprint($0) }
            DispatchQueue.main.async {
                guard self.connection === from else { return }
                let name = from.map(\.endpoint).flatMap(Self.bonjourName) ?? (self.sessionEthernet == nil ? nil : self.session?.bonjourName)
                self.receiveMacInfo(signed, bonjourName: name, connectionKey: key)
            }
        case .unlockTyping:
            // The Mac's answer to this device's Unlock (kind 51, UnlockModel): typed at its lock screen, or why not.
            guard let answer = Wire.decode(UnlockAnswer.self, from: data) else { return }
            let from = connection
            DispatchQueue.main.async {
                guard self.connection === from else { return }
                self.unlockAnswer = answer
            }
        case .goodbye:
            // Why the Mac is about to close this connection: the words, and whether to reconnect
            // (GoodbyePolicy, when the connection ends). One that does not decode is a reason this
            // build does not know: its own words, and no reconnect.
            let goodbye = Wire.decode(Goodbye.self, from: data) ?? Goodbye(reason: "")
            let from = connection
            DispatchQueue.main.async {
                guard self.connection === from else { return }
                self.goodbye = goodbye
            }
        case .camera:
            // Share Camera (StreamClient+Camera): the Mac's demand (type 3), the only type it sends. Only from the
            // current connection.
            guard case .demand(let demand)? = CameraMessage.parse(data) else { return }
            let from = connection
            DispatchQueue.main.async {
                guard self.connection === from else { return }
                self.receiveCameraDemand(demand)
            }
        case .clipboard:
            // Text or an image copied on the Mac (StreamClient+Clipboard): written to this device's clipboard
            // while its switch is on. Only from the current connection. Decoded once, off the main thread and
            // off this connection's queue, in order (an image is up to 11 MB of JSON: #300's D7).
            let from = connection
            Self.clipboardDecoding.async {
                let clip = Wire.decode(Clipboard.self, from: data)
                DispatchQueue.main.async {
                    guard self.connection === from else { return }
                    self.receiveClipboard(clip)
                }
            }
        case .gamepad:
            // What the Mac makes of this device's controllers (StreamClient+Gamepad).
            gamepadMessage(data)
        case .fileTransfer:
            // A transfer either way (StreamClient+Files, DeviceFiles): to the Mac, its answer, acknowledgements,
            // `done` or a cancel; from it, its offer, each file's end or a cancel; for this connection only.
            guard let t = FileTransfer.parse(data), let from = connection else { return }
            deviceFiles.received(t, from: from)
        case .fileChunk:
            // A part of a file from the Mac (DeviceFiles writes it on its own queue, never this one or the main).
            guard let from = connection else { return }
            deviceFiles.receivedPart(data, from: from)
        case .macMenu:
            // The Mac's menus: a top level, or the answer to one of this connection's kind 27s or 25s
            // (MacMenuState). One that does not decode is dropped: its completion times out.
            guard let menu = Wire.decode(MacMenu.self, from: data) else { return }
            let from = connection
            DispatchQueue.main.async {
                // A replaced connection's answer must not settle, or describe, the next one's menus.
                guard self.connection === from else { return }
                self.receiveMenus(menu)
            }
        default:
            break // client → host kinds, and anything a newer host invents
        }
    }

    // MARK: - Measurement (on `queue`)

    /// Starts the one-second windows and the pings for `c`, dropping whatever an earlier connection
    /// left behind, and its liveness from now. On `queue`, from the connection's ready state.
    private func startMeasuring(_ c: NWConnection, remote: Bool) {
        guard c === connection else { return }   // replaced while connecting
        stopMeasuring()
        windowOpenedAt = CACurrentMediaTime()
        lastReceivedAt = windowOpenedAt
        worstRecentRttMs = nil
        unviableSince = nil
        remoteOnQueue = remote
        let window = DispatchSource.makeTimerSource(queue: queue)
        window.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(10))
        window.setEventHandler { [weak self, weak c] in
            guard let self, let c else { return }
            self.closeWindow(of: c)
        }
        window.resume()
        windowTimer = window
        let ping = DispatchSource.makeTimerSource(queue: queue)
        ping.schedule(deadline: .now() + Self.pingInterval, repeating: Self.pingInterval, leeway: .milliseconds(5))
        ping.setEventHandler { [weak self, weak c] in
            guard let self, let c else { return }
            self.sendPing(on: c)
        }
        ping.resume()
        pingTimer = ping
    }

    /// On `queue`.
    private func stopMeasuring() {
        windowTimer?.cancel()
        windowTimer = nil
        pingTimer?.cancel()
        pingTimer = nil
        frameCounter = 0
        videoBytesCounter = 0
        keyframeCounter = 0
        receivedBytes = 0
        frameAgeSamples.removeAll()
        rttSamples.removeAll()
    }

    /// Closes the open window and publishes it. On `queue`, once a second.
    private func closeWindow(of c: NWConnection) {
        guard c === connection else { return }   // replaced or gone: not this session's numbers
        let now = CACurrentMediaTime()
        let elapsed = now - windowOpenedAt
        windowOpenedAt = now
        // Per second of the window's real length, which is a second unless the app was suspended.
        let fps = elapsed > 0 ? Int((Double(frameCounter) / elapsed).rounded()) : frameCounter
        let audio = sound.takeSecond()
        let bytesPerSecond = elapsed > 0 ? Double(videoBytesCounter) / elapsed : Double(videoBytesCounter)
        let stats = LinkStats(fps: fps, frameAge: MedianMax(frameAgeSamples), rtt: MedianMax(rttSamples),
                              soundBehindMs: audio.map { $0.behindMs ?? -1 }, soundLate: audio?.late,
                              jitterMs: StatsForNerds.jitter(rttSamples),
                              videoBytes: Int(bytesPerSecond.rounded()),
                              keyframes: keyframeCounter, waited: takeWaited?() ?? 0, received: receivedBytes,
                              pace: takePace?(elapsed))
        frameCounter = 0
        videoBytesCounter = 0
        keyframeCounter = 0
        frameAgeSamples.removeAll(keepingCapacity: true)
        rttSamples.removeAll(keepingCapacity: true)
        if let rtt = stats.rtt { worstRecentRttMs = Double(rtt.max) }
        sound.rtt(median: stats.rtt?.median)
        DispatchQueue.main.async {
            guard self.connection === c else { return }   // torn down meanwhile: stay nil
            self.linkStats = stats
            self.secondClosed(stats)
            self.testerHears?(stats)
            if let rtt = stats.rtt {
                self.lastRttMaxMs = rtt.max   // for the settings timeout
                self.recentRttMedians = Array((self.recentRttMedians + [rtt.median]).suffix(5))
            }
            let slow = self.remoteRoute != nil && Self.isSlowLink(self.recentRttMedians)
            if slow != self.slowLink { self.slowLink = slow }
        }
    }

    /// The slow-link test: five seconds' round-trip medians whose median is over 250 ms. Judged by
    /// round trip, because a still window legitimately sends no frames; seconds without a pong do
    /// not count either way.
    static func isSlowLink(_ medians: [Int]) -> Bool {
        guard medians.count >= 5 else { return false }
        return medians.suffix(5).sorted()[2] > 250
    }

    /// Liveness, on every route: nothing received for `livenessFloor` seconds, or four times the
    /// worst recent round trip on a slow link, and the connection is gone; a remote path that has
    /// not been viable for `viabilityLimit` seconds too. Checked at each ping. On `queue`.
    private func checkLiveness(_ c: NWConnection) -> Bool {
        let now = CACurrentMediaTime()
        let limit = max(Self.livenessFloor, 4 * (worstRecentRttMs ?? 0) / 1000)
        let silent = now - lastReceivedAt > limit
        let unviable = remoteOnQueue && unviableSince.map { now - $0 > Self.viabilityLimit } == true
        guard silent || unviable else { return true }
        print(silent ? "connection silent for \(Int(now - lastReceivedAt)) s: lost" : "connection not viable for 3 s: lost")
        LastCloseKeeper.shared.lost(silent ? "nothing came for \(Int(now - lastReceivedAt)) s" : "its network was gone for 3 s")
        connectionLost(c)
        c.cancel()
        return false
    }

    /// Returning to the foreground is never a loss by itself: the pings stopped while suspended, so
    /// neither the silence (`lastReceivedAt`) nor the pongs that did not come back meanwhile
    /// (`lastPongAt`) say anything of the connection or its path. The pongs matter over the cable:
    /// the network browser made again on the return (`cameForward`) can list the Mac on Wi-Fi alone in
    /// its first report, and with a pong from before the trip DiscoveryPolicy.pathGone would move a
    /// working cable session to Wi-Fi, then back once the cable is listed again (issue #69's review).
    /// Main thread.
    func resetLiveness() {
        lastPongAt = ProcessInfo.processInfo.systemUptime
        queue.async { [weak self] in
            guard let self else { return }
            self.lastReceivedAt = CACurrentMediaTime()
            self.unviableSince = nil
        }
    }

    /// On `queue`. Stamped with the monotonic clock: a wall-clock correction between a ping and its
    /// pong would otherwise land in the round trip.
    private func sendPing(on c: NWConnection) {
        // A connection already closed sends nothing, and is not declared lost again at each ping:
        // while a move carries its session on (`rescue`) it stays the session's until the move
        // takes over or ends, and its liveness would otherwise report it lost four times a second.
        // Its own state handler has already reported the close (`connectionLost`).
        switch c.state {
        case .cancelled, .failed: return
        default: break
        }
        guard c === connection, checkLiveness(c) else { return }
        var payload = Data(capacity: 8)
        var v = CACurrentMediaTime().bitPattern.bigEndian
        Swift.withUnsafeBytes(of: &v) { payload.append(contentsOf: $0) }
        let message = StreamMessage(kind: .ping, timestamp: Date().timeIntervalSince1970, isKeyframe: false, payload: payload)
        c.send(content: message.serialized(), completion: .contentProcessed { _ in })
    }
}

// MARK: - Host settings

extension StreamClient {
    /// A control's action: its field set to an absolute value. Sends only what changes what is
    /// shown, and nothing before this connection's first state (an older Mac never sends one).
    /// Nothing else ever sends a change: not a connect, not a broadcast, not an `onChange`; but once for each Mac what a new
    /// person picked before it (StreamClient+Setup), which is marked as that. Main thread.
    func changeSettings(_ change: HostSettingsChange) {
        noteAction()
        // The move home carries a session whose remote connection went (`rescue`): a pick now was
        // made against the away state, and held it would reach the Mac on the home connection.
        guard !(sessionDead && moveHomeUnderWay) else { return }
        guard let out = settings.pick(change, token: settingsToken, now: ProcessInfo.processInfo.systemUptime) else { return }
        settingsToken += 1
        settingsProblem = nil
        send(.changeSettings, payload: Wire.encode(out))
        scheduleSettingsExpiry()
        #if DEBUG
        if connection == nil { mockAnswer(out) }
        #endif
    }

    /// The next change's token, for one that is no control's (StreamClient+Setup): the ledger holds nothing for it.
    func takeSettingsToken() -> Int {
        defer { settingsToken += 1 }
        return settingsToken
    }

    /// A state from the Mac: a broadcast, or the answer to one of this device's picks. Main thread.
    func receiveSettings(_ sent: HostSettingsState) {
        #if DEBUG
        let linkBefore = settings.host?.link
        #endif
        // As it came, for when this device learns, or forgets, which Mac this is; then as this Mac may be believed.
        settingsAsSent = sent
        let state = MacTrust.heard(sent, proven: !macUnproven)
        soundSettingsCame(state)     // before the ledger, which then has only the new word
        let refused = settings.receive(state)
        if let fps = state.stream?.fps { sound.setStreamFPS(fps); displayView.streamRate = fps }
        microphoneStateChanged(state.microphone)
        // Share Camera: this connection's word on the camera (StreamClient+Camera).
        cameraStateChanged(state.camera)
        hdrNotice.heard(state.hdr)
        if state.answering != nil { settingsProblem = nil }
        if !refused.isEmpty { settingsRefusals += 1 }
        scheduleSettingsExpiry()
        rememberDirectWireless(state)
        carrySetup(state)
        updateFilesContext()
        // Bring Windows to the Desktop starts as the Mac's Open Apps on the Virtual Desktop was, the first time a Mac says it
        // (DesktopPick.seed): off where the person had turned that off.
        let d = UserDefaults.standard
        if !macUnproven,      // kept for good, so only on the word of a Mac this device paired with
           let first = DesktopPick.seed(seeded: d.bool(forKey: DesktopPick.seededKey), macApps: state.settings.virtualDesktopApps) {
            d.set(first, forKey: DesktopPick.switchKey)
            d.set(true, forKey: DesktopPick.seededKey)
        }
        #if DEBUG
        logLink(from: linkBefore, to: state.link)
        #endif
    }

    #if DEBUG
    /// The console's link lines (docs/remote-bundle-plan.md §6.8), on a change of the Mac's report
    /// only: "link: behind (cannot carry Pro; suggesting Low · Standard)", "link: stalled (…)",
    /// "link: keeping up".
    private func logLink(from old: LinkReport?, to new: LinkReport?) {
        guard old?.state != new?.state || old?.suggestedBitrate != new?.suggestedBitrate
                || old?.suggestedCaptureScale != new?.suggestedCaptureScale else { return }
        guard let new else {
            print("link: keeping up")
            return
        }
        let quality = QualityPreset.name(forBitrate: new.bitrate)
        guard new.isBehind else {
            print("link: \(new.state) (cannot carry \(quality); the Mac's alone: nothing shown)")
            return
        }
        let suggesting = AwayCopy.suggestion(new).map { "suggesting \($0.title)" } ?? "nothing lower to suggest"
        print("link: behind (cannot carry \(quality); \(suggesting))")
    }
    #endif

    /// Direct Wireless as this Mac last reported it, for discovery (DiscoveryPolicy.remember): every
    /// state carries it. Keyed by the Bonjour name this connection was made to, which is what the
    /// policy compares with the browsers' results, not the window list's Mac name: Bonjour renames
    /// a registration that clashes ("Mac (2)") while the window list still says "Mac", and that Mac
    /// would then look missing from the network at every launch. A connection to the Mac's own Ethernet goes
    /// under its row's name; one by address
    /// (-SillConnect) has no such name and teaches nothing, and neither do the DEBUG mock's answers
    /// (no connection). Main thread.
    private func rememberDirectWireless(_ state: HostSettingsState) {
        guard let c = connection, let name = Self.bonjourName(c.endpoint) ?? (sessionEthernet == nil ? nil : session?.bonjourName) else { return }
        let next = DiscoveryPolicy.remember(directWirelessMacs, mac: name, directWireless: state.settings.directWireless)
        guard next != directWirelessMacs else { return }
        directWirelessMacs = next
        SavedLists.directWireless.store(next, from: self)
        updateDiscovery()
    }

    /// How long a pick waits for its answer: 4 s, or four round trips on a slow link (a Mac
    /// reached from afar), counting the worst round trip of the last second that measured one; an
    /// RTT not measured yet counts as 4 s.
    private var settingsTimeout: Double { lastRttMaxMs.map { max(4, 4 * Double($0) / 1000) } ?? 4 }

    /// Arms the timeout check for the oldest pending pick, replacing any armed one.
    private func scheduleSettingsExpiry() {
        settingsExpiry?.cancel()
        settingsExpiry = nil
        guard let oldest = settings.pending.values.map(\.sentAt).min() else { return }
        let work = DispatchWorkItem { [weak self] in self?.expireSettings() }
        settingsExpiry = work
        let due = oldest + settingsTimeout + 0.05 - ProcessInfo.processInfo.systemUptime
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, due), execute: work)
    }

    /// Picks the Mac never answered go back to its value, with the problem shown inline.
    private func expireSettings() {
        #if DEBUG
        if mockFrozen { return }
        #endif
        if settings.expire(now: ProcessInfo.processInfo.systemUptime, timeout: settingsTimeout) {
            settingsProblem = macName.isEmpty ? String(localized: "The Mac didn’t answer. Try again.")
                : String(localized: "\(macName) didn’t answer. Try again.")
        }
        scheduleSettingsExpiry()   // a later pick, or a timeout that grew with the RTT
    }

    #if DEBUG
    /// The layout harness has no Mac: answer a pick after 0.35 s the way a host would, over the
    /// mock's state at that moment, refusing the virtual display where the mock has none, and Direct
    /// Wireless on a session it says is not paired. The readout follows as a restart would make it.
    /// Nothing under `mockFrozen`.
    private func mockAnswer(_ out: HostSettingsChange) {
        guard !mockFrozen else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.connection == nil, var state = self.settings.host else { return }
            var ok = out
            if ok.virtualDisplay == true, !state.virtualDisplayAvailable { ok.virtualDisplay = nil }
            if !state.takesDirectWireless || self.remoteRoute != nil { ok.directWireless = nil }
            let before = state.settings
            state.settings = ok.applied(to: before)
            if var stream = state.stream {
                stream.mbps = state.settings.bitrate * stream.fps / 60 / 1_000_000
                if !state.softwareEncoder, state.settings.captureScale != before.captureScale {
                    let f = state.settings.captureScale / before.captureScale
                    stream.width = Int(Double(stream.width) * f) & ~1
                    stream.height = Int(Double(stream.height) * f) & ~1
                }
                state.stream = stream
            }
            state.answering = out.token
            self.receiveSettings(state)
        }
    }

    /// `-SillConnect host:port`: connect straight to an address, through the home door. The
    /// synthetic test hosts stay off Bonjour, so this is how the simulator reaches `SillHost
    /// --synthetic` and the bare `SillMenuBar --synthetic` (`address(argument:)` reads it). It never
    /// saves anything by itself. If such a connection drops, the reconnect timer looks for it on
    /// Bonjour, never finds it and backs off to 10 s (or, when its kind 18 named a saved Mac, dials
    /// that Mac remotely).
    ///
    /// An address has no TXT record, so `-SillHomeDoor paired|open|plain` says what it counts as
    /// (docs/home-pairing-plan.md §7.9), as a tap on a row with that door: `plain` (the default) a
    /// plain door, as before; `paired` the one saved Mac when exactly one is saved (dialed pinned,
    /// as its row would be; also a later launch), else an unsaved Mac whose door requires pairing
    /// (the ask); `open` that saved Mac, else an unsaved Mac on an open door (any key).
    func connectFromLaunchArgument() {
        guard let raw = UserDefaults.standard.string(forKey: "SillConnect"),
              let address = Self.address(argument: "SillConnect") else { return }
        var trust = DiscoveryPolicy.HomeTrust.plain
        var macID: String?
        if Self.testHomeDoor != .plain {
            let one = savedMacs.count == 1 ? savedMacs[0] : nil
            let decision = DiscoveryPolicy.homeDial(door: Self.testHomeDoor, saved: one != nil, revoked: one?.revoked == true,
                                                    homeTLS: one?.homeTLS == true, debug: true, tap: true, newKey: one?.newKey == true)
            print("home: -SillConnect \(raw) counts as a \(Self.testHomeDoor) door\(one.map { " of \($0.name) (saved)" } ?? ""): \(decision)")
            if case .ask(let pinned) = decision {
                startAsk(HomeAsk(target: HomeDialer.Target(endpoint: address, label: raw), name: raw, cableRow: false,
                                 savedID: pinned ? one?.macID : nil, tagNamed: true,
                                 replaces: one?.newKey == true ? one?.macID : nil,
                                 asks: UserDefaults.standard.bool(forKey: "SillCableAsks")))
                return
            }
            guard let t = DiscoveryPolicy.sessionTrust(decision, savedPin: one?.fingerprintData) else { return }
            trust = t
            macID = decision == .pinned ? one?.macID : nil
        }
        if let test = Self.wiredTest {
            print("dialing \(raw) on \(test) (wired test)")
            connect(to: test, name: raw, macID: macID, fallback: address, trust: trust)
        } else {
            connect(to: address, name: raw, macID: macID, trust: trust)
        }
    }

    /// `-SillHomeDoor paired|open|plain`: what a `-SillConnect` address, and the rows the move and
    /// path tests list, count as (§7.9). `plain` unless given.
    static var testHomeDoor: DiscoveryPolicy.HomeDoor {
        switch UserDefaults.standard.string(forKey: "SillHomeDoor") {
        case "paired": return .pairingRequired
        case "open": return .open
        default: return .plain
        }
    }

    /// `-SillWiredTest host:port`: the fallback of a wired dial, under test in the simulator against
    /// a synthetic host. `-SillConnect`'s dial, any network row's (each counts as Wired; a Direct or
    /// Remote row's never) and a move's under `-SillMoveTest` go to that address first, the way a
    /// "Wired" row's goes to its cable, with the address they would have dialled as the fallback:
    /// `192.0.2.1:9` (TEST-NET-1, never answers) is given up after DiscoveryPolicy.wiredWait,
    /// `127.0.0.1:1` (nothing listens) at once.
    private static let wiredTest = address(argument: "SillWiredTest")

    /// A `host:port` launch argument as an address (`address(_:)`).
    private static func address(argument key: String) -> NWEndpoint? {
        UserDefaults.standard.string(forKey: key).flatMap(address(_:))
    }

    /// `host:port` as an address (a launch argument's, `-SillPathTest`'s `wifi=` and `cable=`,
    /// `-SillMoveTest`'s `to:`): by the strict address parser, so `[::1]:P` works (a split at the
    /// last colon broke IPv6), else, for what the parser refuses, split at the last colon as
    /// before, so a scoped link-local address works too (`fe80::…%en0:P`: a zone means nothing to a
    /// saved address, which the parser is for, and everything to a test on this Mac's own link).
    private static func address(_ raw: String) -> NWEndpoint? {
        if case .success(let address) = AddressParser.parse(raw), let number = address.port,
           let port = NWEndpoint.Port(rawValue: UInt16(number)) {
            return .hostPort(host: NWEndpoint.Host(address.host), port: port)
        }
        guard let colon = raw.lastIndex(of: ":"),
              let number = UInt16(raw[raw.index(after: colon)...]),
              let port = NWEndpoint.Port(rawValue: number) else { return nil }
        return .hostPort(host: NWEndpoint.Host(String(raw[..<colon])), port: port)
    }
    #endif
}

// MARK: - The Mac's menus

extension StreamClient {
    /// The subscription: a kind 27 without an id, once per connection at its first window list (and
    /// on a move's new connection). The Mac then sends its top level and every later one; a Mac from
    /// before the menus skips it and sends nothing, so no Menus button shows. Main thread.
    func subscribeToMenus() {
        send(.fetchMenu, payload: Wire.encode(FetchMenu(token: nextMenuToken())))
    }

    /// A menu of the top level opened, in the iPad's bar or the Menus button's pull-down: built as
    /// `id` under `title` from the top level of `builtVersion` (another session's, perhaps), it asks
    /// by its title when the current top level's menu there has another (MacMenuState rule 11),
    /// since UIKit rebuilds the bar lazily. With no menu of that title now, the menus changed, and
    /// the bar is asked for a rebuild again. `completion` runs once, on the main queue. Main thread.
    func fetchTopMenu(id: String, title: String, builtVersion: Int, completion: @escaping (MacMenuState.Content) -> Void) {
        guard let current = menus.version else { completion(.message(MacMenuState.notConnected)); return }
        guard let asked = menus.barMenuID(builtID: id, title: title) else {
            #if DEBUG
            print("menubar: \(title) was built from version \(builtVersion); version \(current) has none")
            #endif
            completion(.message(MacMenuState.changedNote))
            MacMenuHub.shared.menusChanged(self)
            return
        }
        #if DEBUG
        if builtVersion != current || asked != id { print("menubar: \(title) was built from version \(builtVersion) as \(id); asked as \(asked) in version \(current)") }
        #endif
        fetchMenu(id: asked, version: current, title: title, completion: completion)
    }

    /// A submenu of a fetched menu opened: asked in the version its row came in. Main thread.
    func fetchMenu(_ row: MacMenuState.Row, completion: @escaping (MacMenuState.Content) -> Void) {
        guard let id = row.id else { completion(.message(MacMenuState.changedNote)); return }
        fetchMenu(id: id, version: row.version, title: row.title, completion: completion)
    }

    private func fetchMenu(id: String, version: Int?, title: String, completion: @escaping (MacMenuState.Content) -> Void) {
        menuKey += 1
        let key = menuKey
        let token = menuToken
        let now = ProcessInfo.processInfo.systemUptime
        switch menus.fetch(id, title: title, version: version, key: key, token: token, now: now) {
        case .send(let request):
            menuToken += 1
            menuCompletions[key] = completion
            #if DEBUG
            menuAsked[key] = (title, id, now)
            #endif
            send(.fetchMenu, payload: Wire.encode(request))
            scheduleMenusExpiry()
            #if DEBUG
            if connection == nil { mockAnswer(request) }
            #endif
        case .joined:
            menuCompletions[key] = completion
            #if DEBUG
            menuAsked[key] = (title, id, now)
            #endif
        case .settled(let content):
            completion(content)
        }
    }

    /// An item chosen in a menu: a kind 25 with the version its row came in and the title shown, or
    /// a refusal told at once (the app not answering on the Mac). Main thread.
    func pressMenuItem(_ row: MacMenuState.Row) {
        switch menus.press(row, token: menuToken) {
        case .send(let request)?:
            menuToken += 1
            onCaretMayMove?()
            sendAfterInput(.pressMenuItem, Wire.encode(request))
            #if DEBUG
            print("menus: chose \(row.title) (\(request.id ?? ""))")
            if connection == nil { mockAnswer(request) }
            #endif
        case .refused(let refusal)?:
            menuRefused(refusal)
        case nil:
            break
        }
    }

    /// A kind 24 from the Mac, on this connection. Main thread.
    private func receiveMenus(_ m: MacMenu) {
        let (done, topChanged, refusal) = menus.receive(m, now: ProcessInfo.processInfo.systemUptime)
        finishMenus(done)
        if topChanged {
            #if DEBUG
            let count = menus.menus.count
            let what = count == 0 && menus.app == nil ? "none" : "\(menus.app ?? "?"), \(count) menu\(count == 1 ? "" : "s")"
            print("menus: \(what) (version \(menus.version.map(String.init) ?? "?"))"
                  + (menus.stale ? ", stale" : "") + (menus.note.map { ": \($0)" } ?? ""))
            pressFromLaunchArgument()
            #endif
            MacMenuHub.shared.menusChanged(self)
        }
        if let refusal { menuRefused(refusal) }
        scheduleMenusExpiry()
    }

    /// A choice not made: the warning haptic (iPhones; an iPad has no Taptic Engine) and VoiceOver's
    /// announcement. Nothing on screen: the Mac's picture says what happened (plan's Q9).
    private func menuRefused(_ refusal: MacMenuState.Refusal) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        UIAccessibility.post(notification: .announcement, argument: refusal.announcement)
        #if DEBUG
        print(refusal.byMac ? "menus: the Mac refused \(refusal.title) (\(refusal.id)): \(refusal.note)"
                            : "menus: not sent: \(refusal.title) (\(refusal.id)): \(refusal.note)")
        #endif
    }

    /// Runs the completions `menus` settled, each once.
    private func finishMenus(_ done: [MacMenuState.Done]) {
        for d in done {
            #if DEBUG
            if let asked = menuAsked.removeValue(forKey: d.key) {
                let ms = Int(((ProcessInfo.processInfo.systemUptime - asked.at) * 1000).rounded())
                switch d.content {
                case .sections(let sections, let more):
                    let items = sections.flatMap { $0 }.filter { $0.kind != .note }.count
                    print("menus: \(asked.title) (\(asked.id)) in \(ms) ms, \(items) item\(items == 1 ? "" : "s")" + (more > 0 ? ", \(more) more" : ""))
                case .message(let text):
                    print("menus: \(asked.title) (\(asked.id)) after \(ms) ms: \(text)")
                }
            }
            #endif
            menuCompletions.removeValue(forKey: d.key)?(d.content)
        }
    }

    /// How long an opened menu waits for the Mac: 4 s, or four of the worst recent round trips on a
    /// slow link, as a settings pick does.
    private var menusTimeout: Double { settingsTimeout }

    /// Arms the timeout check for the oldest waiting fetch, replacing any armed one.
    private func scheduleMenusExpiry() {
        menusExpiry?.cancel()
        menusExpiry = nil
        guard let oldest = menus.oldestWait else { return }
        let work = DispatchWorkItem { [weak self] in self?.expireMenus() }
        menusExpiry = work
        let due = oldest + menusTimeout + 0.05 - ProcessInfo.processInfo.systemUptime
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, due), execute: work)
    }

    /// Menus the Mac never answered: "‹Mac› didn’t answer. Open the menu again."
    private func expireMenus() {
        finishMenus(menus.expire(now: ProcessInfo.processInfo.systemUptime, timeout: menusTimeout, mac: macName))
        scheduleMenusExpiry()
    }

    /// The connection ended: every open menu says "Not connected.", and nothing of the Mac's menus is
    /// kept. From `tearDown`. Main thread.
    func resetMenus() {
        finishMenus(menus.reset())
        // Every completion is the state's, so none is left; one that were would wait for ever.
        let left = menuCompletions
        menuCompletions = [:]
        for (_, completion) in left { completion(.message(MacMenuState.notConnected)) }
        menusExpiry?.cancel()
        menusExpiry = nil
        #if DEBUG
        menuAsked = [:]
        #endif
        MacMenuHub.shared.menusChanged(self)
    }

    /// A move handed the session to its new connection (`finishMove`): what waits settles, and the
    /// new connection subscribes. Main thread.
    func menusMoved() {
        finishMenus(menus.connectionReplaced())
        scheduleMenusExpiry()
        subscribeToMenus()
    }

    private func nextMenuToken() -> Int {
        defer { menuToken += 1 }
        return menuToken
    }

    #if DEBUG
    /// The harness's menus: the mock Mac's top level, as if the Mac had sent it on this connection.
    func showMockMenus(_ mock: MockCatalog.MacMenus) {
        mockMenus = mock
        receiveMenus(mock.topLevel)
    }

    /// The mock Mac answers a fetch after its delay (never, for `timeout`), as a host would.
    private func mockAnswer(_ request: FetchMenu) {
        guard let mock = mockMenus, let delay = mock.fetchDelay else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.connection == nil, self.mockMenus != nil else { return }
            self.receiveMenus(mock.answer(request))
        }
    }

    /// …and a choice after 0.2 s: pressed, or refused (`refuse`).
    private func mockAnswer(_ request: PressMenuItem) {
        guard let mock = mockMenus else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.connection == nil, self.mockMenus != nil else { return }
            self.receiveMenus(mock.answer(request))
        }
    }

    /// A menu or item by its titles from the top level ("File/Save"), each level fetched as a tap on
    /// it would fetch it: the harness's way to open a submenu or choose an item without a tap. The
    /// row, and the top level's version when it is one of the Mac's menus; nil when a title is not
    /// there.
    func resolveMenuPath(_ titles: [String], completion: @escaping ((row: MacMenuState.Row, topLevelVersion: Int?)?) -> Void) {
        guard let first = titles.first, let version = menus.version,
              let top = menus.menus.first(where: { $0.title == first }) else { completion(nil); return }
        var found: (row: MacMenuState.Row, topLevelVersion: Int?) = (top, version)
        func step(_ rest: ArraySlice<String>) {
            guard let next = rest.first else { completion(found); return }
            let open: (MacMenuState.Content) -> Void = { content in
                guard case .sections(let sections, _) = content,
                      let row = sections.flatMap({ $0 }).first(where: { $0.title == next }) else { completion(nil); return }
                found = (row, nil)
                step(rest.dropFirst())
            }
            if let v = found.topLevelVersion, let id = found.row.id {
                fetchTopMenu(id: id, title: found.row.title, builtVersion: v, completion: open)
            } else {
                fetchMenu(found.row, completion: open)
            }
        }
        step(titles.dropFirst())
    }

    /// Why the harness must not open menus by their path or choose an item in this session
    /// (`-SillMenusOpen 'File/…'`, `-SillMenuPress`), or nil when it may: the mock's menus, or the
    /// test app's (Scripts/menufixture.swift) through a test host, a session dialled to a loopback
    /// address whose Mac's window list gives no version (SillHost; Sill.app always gives one) and
    /// whose top level is menufixture's. Never a real Mac's menus: a choice there is made in whatever
    /// app it streams, and each menu opened is validated by that app.
    var menuHarnessRefusal: String? {
        guard connection != nil else { return nil }
        if let why = InputScript.refusal(endpoint: connection?.endpoint, hostVersion: hostVersion) {
            return why.replacingOccurrences(of: ", which posts input to this Mac", with: "")
        }
        guard menus.app == "menufixture" else { return "the menus are \(menus.app ?? "no app")'s, not the test app's (menufixture)" }
        return nil
    }

    /// `-SillMenuPress 'File/Save'`: once the first top level is in, the item at that path is chosen
    /// as a tap on it would choose it (the menus on the way fetched, the kind 25 sent), once per
    /// client. The harness cannot tap; against a synthetic host with SILL_TEST_MENU_PID this is the
    /// fixture's item pressed through the host. Only where `menuHarnessRefusal` lets it.
    private func pressFromLaunchArgument() {
        guard !menuPressArgumentDone, menus.version != nil, !menus.menus.isEmpty,
              let raw = UserDefaults.standard.string(forKey: "SillMenuPress"), !raw.isEmpty else { return }
        menuPressArgumentDone = true
        if let why = menuHarnessRefusal {
            print("menus: harness: -SillMenuPress \(raw) refused: \(why)")
            return
        }
        let path = raw.split(separator: "/").map { String($0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.resolveMenuPath(path) { [weak self] found in
                guard let self else { return }
                guard let found, found.row.kind == .item else { print("menus: harness: nothing to choose at \(path.joined(separator: " › "))"); return }
                self.pressMenuItem(found.row)
            }
        }
    }
    #endif
}

private extension Data {
    func readBigEndianUInt64() -> UInt64 {
        var v: UInt64 = 0
        _ = Swift.withUnsafeMutableBytes(of: &v) { copyBytes(to: $0, from: startIndex..<(startIndex + 8)) }
        return UInt64(bigEndian: v)
    }
}
