import Foundation

/// Sill for Mac's side of Sill Camera's feed (docs/camera-plan.md §7, step 8), beside the extension's own rules
/// (CameraFeedPolicy) because both speak the same encodings: what Sill.app's CameraSink says through its feed for what the
/// receiver says Sill Camera shows, which app uses Sill Camera by the `demand` the extension publishes, and the sink's two
/// frames, the newest winning. Pure: Foundation and CameraFeedPolicy, checked with swiftc
/// (Tests/checks/camera-app). CameraSink carries it out with CoreMediaIO's C API.
///
/// - The state: what the receiver says (CameraHostPolicy.Feed) as CameraFeedPolicy's JSON, in a buffer of its own through
///   the feed (CameraFeedPolicy.wordsLuma, since 2026-12-21), before any frame (Sill Camera counts a frame only while the
///   state names a live device), and again each time it changes, ahead of a frame that waits. The Mac's
///   switch never reaches here: with it off Sill does not feed Sill Camera at all, so the extension shows its own words
///   for no feeder ("Open Sill on this Mac, and turn on Use iPhone and iPad cameras in its Settings.").
/// - The app: Sill Camera's demand lists the apps running its source stream by signing identifier and pid; Sill names
///   them (the running app's name, else the identifier's last part), cleaned as the extension cleans a device's name,
///   one ("FaceTime"), two ("FaceTime and Zoom") or more ("FaceTime and 2 more"), at most 40 characters.
/// - The frames: Sill Camera's sink queue holds two (`CameraFeedPolicy.sinkQueueSize`). A frame goes in while there is
///   room; otherwise it waits as the one pending, in place of any older one (the newest wins: latency beats quality),
///   and goes in when the extension takes one, unless it is a second old by then (Sill Camera would not show it).
/// - The answer (2026-11-29, after Noah's first try stayed on "Starting Sill Camera…" in silence): Sill's feed counts as
///   taken only once Sill Camera's demand names Sill's pid as its feeder, and as refused when it names Sill's pid as
///   refused, with the reason; a Sill Camera from before then (no `v`) refused every Sill, and one from before 2026-12-21
///   (`v` 2) takes its words from any program and none through the feed, so Sill does not feed either and waits for macOS
///   to put this Sill's in its place. No answer within `answerWait`, or no Sill Camera within `deviceWait` of its
///   activation, is said too, and a Sill Camera that takes the feed but has none of its words by then (`unheard`).
/// - This account's place on the Mac's screen, and the bound on every call (2026-12-21, docs/camera-plan.md §22): Sill
///   feeds Sill Camera only while its account is on the screen (`Screen`), because a user switch with the feed running
///   can hang CoreMediaIO inside Sill, and Sill's main thread with it; and each call of CoreMediaIO's has a name and a
///   bound (`Call`, `Calls`), past which Sill says so and asks it nothing more until it comes back.
package enum CameraSinkPolicy {
    // MARK: The answer

    /// How long Sill waits for Sill Camera to take its feed once it asked, and for Sill Camera's device to show up once
    /// macOS activated it, before Settings and the log say so.
    package static let answerWait: Double = 5
    package static let deviceWait: Double = 10

    // MARK: The first look (2026-12-21)

    /// A program's CoreMediaIO lists the camera extensions that were registered when it first read the list, and never
    /// one that registers later (seen on macOS 27.3: a program that read the list before Sill Camera was replaced lost
    /// it for good, while every program started afterwards listed it). macOS replaces Sill Camera at Sill's start
    /// after every update, so Sill reads the list for the first time only once macOS has said Sill Camera is active
    /// and a program started just now lists it (`listed`); and where Sill's own list still lacks it later, Sill says
    /// that it must be opened again (`CameraExtensionPolicy.Sink.stale`), which is what cures it.
    ///
    /// While no fresh program lists Sill Camera, Sill does not read the list at all (it would never see Sill Camera
    /// come), says "hasn't shown up" after `deviceWait` as before, and goes on asking: every `listPoll` for the first
    /// `listWait` seconds, then every `listSlowPoll`, then every `listRarePoll` (each ask makes macOS try to start
    /// Sill Camera). Where it cannot ask at all it reads the list `listFallback` after macOS's word. One ask may take
    /// `listAnswerWait`.
    package static let listWait: Double = 15
    package static let listPoll: Double = 1
    package static let listSlowWait: Double = 120
    package static let listSlowPoll: Double = 10
    package static let listRarePoll: Double = 60
    package static let listFallback: Double = 3
    package static let listAnswerWait: Double = 5

    package enum FirstLook: Equatable {
        /// Read CoreMediaIO's list now.
        case look
        /// Ask a fresh program again after this many seconds.
        case wait(Double)
    }

    /// What to do `elapsed` seconds after macOS said Sill Camera is active, when a fresh program says it is listed
    /// (true), is not (false), or could not be asked (nil).
    package static func firstLook(listed: Bool?, elapsed: Double) -> FirstLook {
        switch listed {
        case true?: return .look
        case false?: return .wait(elapsed < listWait ? listPoll : elapsed < listSlowWait ? listSlowPoll : listRarePoll)
        case nil: return elapsed >= listFallback ? .look : .wait(min(listPoll, max(0.1, listFallback - elapsed)))
        }
    }

    /// How long after macOS's word a Sill Camera that no program lists is taken as one macOS will not start by itself: a
    /// kept one is then replaced (CameraExtensionPolicy, `notStarting`). Well past a Mac that is still starting up.
    package static let notStartingWait: Double = 30

    package enum Missing: Equatable {
        /// Listed, not known, or too soon to say.
        case no
        /// Say that it didn't start.
        case say
        /// Say so, and that macOS does not start it by itself.
        case notStarting
    }

    /// What a fresh program's answer `elapsed` seconds after macOS's word means for a Sill Camera that is not there.
    package static func missing(listed: Bool?, elapsed: Double) -> Missing {
        guard listed == false, elapsed >= deviceWait - 0.05 else { return .no }
        return elapsed >= notStartingWait ? .notStarting : .say
    }

    /// Whether Sill, whose own list lacks Sill Camera after `looks` looks since it was last found missing, asks a fresh
    /// program again whether it is listed (which would mean Sill's list is stale): at the 1st, 2nd, 4th, 8th… look.
    package static func asksWhetherStale(looks: Int) -> Bool { looks > 0 && looks & (looks - 1) == 0 }

    /// Whether `system_profiler SPCameraDataType -json`'s output lists the camera whose unique ID is `uid`; nil when
    /// it is not that output.
    package static func listed(profile: Data, uid: String) -> Bool? {
        guard let top = try? JSONSerialization.jsonObject(with: profile) as? [String: Any],
              let cameras = top["SPCameraDataType"] as? [[String: Any]] else { return nil }
        return cameras.contains { ($0["spcamera_unique-id"] as? String) == uid }
    }

    // MARK: This account off the Mac's screen (2026-12-21, docs/camera-plan.md §22)

    /// How long this account is back on the Mac's screen before Sill feeds Sill Camera again (macOS brings the cameras
    /// back, and may lock the screen, in the first two seconds), and how soon Sill asks again while CoreMediaIO still
    /// counts this account as switched away.
    package static let backSettle: Double = 3
    package static let suspendedPoll: Double = 2
    /// How long after this account left the screen Sill asks CoreMediaIO one harmless question: it suspends the cameras
    /// about a second after the leaving, and a hang there shows itself only at the return otherwise.
    package static let leftCheck: Double = 4

    /// Whether Sill may ask Sill Camera to take its feed now.
    package enum Ask: Equatable {
        case now
        /// Not yet: look again after this many seconds.
        case wait(Double)
        /// Not while this account is off the screen: its return asks again.
        case whenBack
    }

    /// This account's place on the Mac's screen, as the console's own witness says it (SessionLock.onScreen). On the
    /// screen until told otherwise.
    package struct Screen: Equatable, Sendable {
        package private(set) var here = true
        /// When it came back; nil when it never left, or is away.
        package private(set) var backAt: Double?

        package init() {}

        /// The witness's word at `now`: whether it changed anything.
        package mutating func saw(here isHere: Bool, at now: Double) -> Bool {
            guard isHere != here else { return false }
            here = isHere
            backAt = isHere ? now : nil
            return true
        }

        package func ask(at now: Double) -> Ask {
            guard here else { return .whenBack }
            guard let backAt, now - backAt < CameraSinkPolicy.backSettle else { return .now }
            return .wait(CameraSinkPolicy.backSettle - (now - backAt))
        }
    }

    // MARK: The bound on every call (2026-12-21, docs/camera-plan.md §22)

    /// What Sill has CoreMediaIO do, in the log's words. CoreMediaIO's calls have no time limit of their own and some never
    /// return, so each runs on `sill.camera.cmio`, one at a time, and is watched from `sill.camera`.
    package enum Call: String, CaseIterable, Sendable {
        case look = "looking for Sill Camera"
        case start = "starting Sill's feed"
        case stop = "stopping Sill's feed"
        case devices = "listing the Mac's cameras"
        case read = "reading what Sill Camera asks for"
        case check = "a check that it still answers"

        /// Queued even while an earlier call is stuck: what Sill started must be stopped once CoreMediaIO comes back.
        /// Anything else is asked afresh then.
        var waitsItsTurn: Bool { self == .stop }
    }

    /// How long a call may run before it counts as stuck.
    package static let callWait: Double = answerWait

    /// The calls on `sill.camera.cmio`: the one that runs, and whether it is stuck.
    package struct Calls: Equatable, Sendable {
        package private(set) var running: Call?
        package private(set) var since: Double = 0
        /// The running call passed `callWait` and was said: nothing more is asked until it returns.
        package private(set) var stuck = false

        package init() {}

        /// Whether `call` may be queued now.
        package func takes(_ call: Call) -> Bool { !stuck || call.waitsItsTurn }

        package mutating func began(_ call: Call, at now: Double) {
            running = call
            since = now
        }

        /// The running call returned: the call and how long it took when it had been said stuck, else nil.
        package mutating func ended(at now: Double) -> (call: Call, seconds: Double)? {
            defer { running = nil; stuck = false }
            guard stuck, let running else { return nil }
            return (running, now - since)
        }

        /// The running call once it has passed `callWait`, once: stuck from here on.
        package mutating func late(at now: Double) -> (call: Call, seconds: Double)? {
            guard !stuck, let running, now - since >= CameraSinkPolicy.callWait else { return nil }
            stuck = true
            return (running, now - since)
        }

        /// How long until the running call would be late: a look that found it still in time looks again then. Nil when none
        /// runs, or the one that does is stuck already.
        package func dueIn(at now: Double) -> Double? {
            guard !stuck, running != nil else { return nil }
            return max(0, CameraSinkPolicy.callWait - (now - since))
        }
    }

    // MARK: The lines of both

    package static let leftLine = "Camera: this account is no longer on the Mac's screen; Sill stops feeding Sill Camera until it is back."
    package static let backLine = "Camera: this account is back on the Mac's screen; Sill feeds Sill Camera again in \(Int(backSettle)) s."
    package static let suspendedLine = "Camera: macOS still counts this account as switched away; Sill feeds Sill Camera once it does not."

    /// A call that has not come back: what, for how long, and what it means. Off the screen (or in the check that follows a
    /// leaving) it is the hang of 2026-12-21, which stops Sill's main thread at the return: said before it does.
    package static func lateLine(_ call: Call, seconds: Double, onScreen: Bool) -> String {
        let what = "Camera: CoreMediaIO has not come back from \(call.rawValue) in \(Int(seconds.rounded(.down))) s; Sill asks it nothing more until it does."
        return onScreen ? what + " If Sill Camera stays silent, quit Sill and open it again."
            : what + " Sill may stop answering devices once this account is back on the Mac's screen: quit Sill and open it again."
    }

    package static func cameBackLine(_ call: Call, seconds: Double) -> String {
        "Camera: CoreMediaIO came back from \(call.rawValue) after \(Int(seconds.rounded(.down))) s."
    }

    /// What Sill Camera's demand says of the feed of the Sill whose pid is `me`.
    package enum Answer: Equatable {
        /// A Sill Camera from before 2026-12-21 (its demand's `v` is under `demandVersion`, or missing): never fed.
        case old
        /// It names `me` as its feeder.
        case taken
        /// It names `me` as the client it refused last, and why (a CameraFeedPolicy.Refusal's raw value).
        case refused(String)
        /// Nothing about `me` yet (or no demand that reads).
        case nothing
    }

    package static func answer(_ demandText: String?, me: Int32) -> Answer {
        guard let text = demandText, let d = CameraFeedPolicy.decodeDemand(text) else { return .nothing }
        guard (d.v ?? 0) >= CameraFeedPolicy.demandVersion else { return .old }
        if d.feeder == me { return .taken }
        if let r = d.refused, r.pid == me { return .refused(r.reason) }
        return .nothing
    }

    /// Whether the Sill Camera that `me` feeds no longer takes its feed: its demand names no feeder, or another one. macOS
    /// can stop the feed's stream by itself (a user switch did, 2026-12-21), and Sill Camera then forgets Sill and what it
    /// was told to show, with no word to Sill but this. A demand that could not be read says nothing either way.
    package static func lost(_ demandText: String?, me: Int32) -> Bool {
        guard let text = demandText, let d = CameraFeedPolicy.decodeDemand(text) else { return false }
        return d.feeder != me
    }

    /// How long until Sill feeds a Sill Camera again that lost it, the `times`th time in a row: 1 s, then twice as long each
    /// time, a minute at most. One that took the feed for `keptFeed` counts as the first again.
    package static let keptFeed = 60.0
    package static func feedsAgain(times: Int) -> Double { min(60, pow(2, Double(min(max(times, 1), 10) - 1))) }

    /// Whether the Sill Camera that `me` feeds since `since` still has none of its words: said in the log, since it then
    /// shows no picture either.
    package static func unheard(_ demandText: String?, me: Int32, since: Double, at now: Double) -> Bool {
        guard now - since >= answerWait, let text = demandText, let d = CameraFeedPolicy.decodeDemand(text), d.feeder == me else { return false }
        return d.told != true
    }

    /// A refusal's reason in the log's words, for any reason Sill Camera may give (one this Sill does not know too).
    package static func refusalWords(_ reason: String?) -> String {
        switch reason.flatMap(CameraFeedPolicy.Refusal.init(rawValue:)) {
        case .notSill?: return "it says this copy of Sill isn’t signed by Sill’s developer"
        case .changed?: return "it says the Sill that runs isn’t the one in the Applications folder now, so Sill was replaced since it was opened"
        case .elsewhere?: return "it looks for Sill only in the Applications folder"
        case .unchecked?: return "it couldn’t check that this is Sill"
        case .busy?: return "another Sill feeds it"
        case nil: return reason.map { "it said \"\(String($0.unicodeScalars.filter { $0.isASCII && $0.value >= 0x20 && $0.value < 0x7F }.prefix(32).map(Character.init)))\"" } ?? "it gave no reason"
        }
    }

    // MARK: The pass, asked again (2026-12-22, docs/camera-plan.md §24)

    /// macOS lets one process at a time control a camera's properties: an app takes that for the moment in which it chooses
    /// a camera's size or stops it (Photo Booth, 0.4 to 173 ms at a time), and every other program's write is refused
    /// meanwhile with paramErr (-50; "Invalid deviceControlPID" in macOS's log). Sill's one write, the read pass Sill Camera
    /// checks it with, is made again after this many seconds; nil: not (it went, another failure, or tried long enough).
    package static let passTries = 12
    package static func passAgain(after status: Int32, tries: Int) -> Double? {
        status == -50 && tries < passTries ? 0.05 : nil
    }

    /// Sill Camera could not check that this is Sill, which a pass that never reached it also gives: Sill asks again this
    /// many seconds later, a few times. Any other refusal stands until something changes.
    package static let uncheckedTries = 5
    package static func asksAgain(refusedFor reason: String?, tries: Int) -> Double? {
        reason == CameraFeedPolicy.Refusal.unchecked.rawValue && tries < uncheckedTries ? 5 : nil
    }

    // MARK: What the app sees

    /// Why the device's pictures are not shown though they come (the demand's `why`), in the log's words, for any word
    /// Sill Camera may say; nil when it says none.
    package static func whyWords(_ why: String?) -> String? {
        guard let why else { return nil }
        switch why {
        case CameraFeedPolicy.Trouble.size.word: return "they aren't of the size the app takes"
        case CameraFeedPolicy.Trouble.format.word: return "they aren't in the format apps take"
        case CameraFeedPolicy.Trouble.notLive.word: return "Sill's word that this camera is live hasn't reached it"
        default:
            if why.hasPrefix("status "), let status = Int32(why.dropFirst(7)) { return "macOS made no picture of them for apps (\(status))" }
            return "it says \"\(why)\""
        }
    }

    /// An app has seen Sill Camera's words for this many seconds while the device's pictures went in: Settings says so.
    package static let unseenAfter = 3

    // MARK: The state

    /// What the receiver says Sill Camera shows while no frame is live, as it reaches the sink: nothing of anyone
    /// (the switch is on but Sill Camera is not usable: not ready, the Mac locked, another user on its screen),
    /// "Turn on Share Camera…" (nobody holds the camera), or the holder's name and its pause.
    package enum Feed: Equatable {
        case unavailable
        case waiting
        case device(name: String, pause: String?)
    }

    /// CameraFeedPolicy's state for `feed`: a holder that pauses is `paused`; anything else as it is.
    package static func show(_ feed: Feed) -> CameraFeedPolicy.Show {
        switch feed {
        case .unavailable: return .unavailable
        case .waiting: return .waiting
        case .device(let name, let pause): return .device(name: name, paused: pause != nil, why: pause)
        }
    }

    /// The text the sink says to Sill Camera for `feed`.
    package static func state(_ feed: Feed) -> String { CameraFeedPolicy.encode(show(feed)) }

    // MARK: The app

    /// An app's use of Sill Camera as the receiver takes it: who (nil when no app could be named) and the format it
    /// chose, one Sill Camera offers.
    package struct Use: Equatable {
        package var name: String?
        package var width: Int
        package var height: Int
        package var fps: Int
        package init(name: String?, width: Int, height: Int, fps: Int) {
            self.name = name; self.width = width; self.height = height; self.fps = fps
        }
    }

    /// The use the demand's text says, nil while no app runs Sill Camera or when the text is not one Sill Camera could
    /// have written (CameraFeedPolicy.decodeDemand). `name` gives a running app's name by its pid (nil when none runs).
    package static func use(_ demandText: String?, name: (Int32) -> String?) -> Use? {
        guard let text = demandText, let d = CameraFeedPolicy.decodeDemand(text), d.running else { return nil }
        return Use(name: appNames(d.apps, name: name), width: d.width, height: d.height, fps: d.fps)
    }

    /// The apps' names in the demand's order, each once: "FaceTime", "FaceTime and Zoom", "FaceTime and 2 more", at most
    /// `CameraFeedPolicy.nameCap` characters; nil when none could be named.
    package static func appNames(_ apps: [CameraFeedPolicy.App], name: (Int32) -> String?) -> String? {
        var names: [String] = []
        for app in apps {
            let raw = name(app.pid) ?? app.id.map(lastPart) ?? ""
            let clean = CameraFeedPolicy.cleanName(raw)
            if !clean.isEmpty, !names.contains(clean) { names.append(clean) }
        }
        guard let first = names.first else { return nil }
        let joined: String
        switch names.count {
        case 1: joined = first
        case 2: joined = "\(first) and \(names[1])"
        default: joined = "\(first) and \(names.count - 1) more"
        }
        return joined.count > CameraFeedPolicy.nameCap ? CameraFeedPolicy.cleanName(String(joined.prefix(CameraFeedPolicy.nameCap))) : joined
    }

    /// "com.apple.FaceTime" → "FaceTime": an identifier's last part, for an app that is not running any more.
    package static func lastPart(_ identifier: String) -> String {
        identifier.split(separator: ".").last.map(String.init) ?? identifier
    }

    // MARK: The frames

    /// The sink's frames: Sill Camera's queue, and the one frame waiting for room in it.
    package struct Slots: Equatable {
        /// When the frame waiting for room came; nil when none waits.
        package private(set) var pendingSince: Double?

        package init() {}

        package enum Arrival: Equatable {
            /// Into Sill Camera's queue now.
            case enqueue
            /// Kept as the one pending: the queue is full.
            case hold
            /// Kept as the one pending, in place of the older one, which is dropped.
            case replace
        }

        /// How many frames may stand in a queue of `capacity`: CameraFeedPolicy.sinkQueueSize, whatever it could hold.
        /// CoreMediaIO makes it for ten (its log of 2026-12-21), which would be a third of a second of old pictures, and
        /// 30 MB, in front of an app once Sill Camera stops taking them.
        private static func room(_ capacity: Int) -> Int { min(max(1, capacity), CameraFeedPolicy.sinkQueueSize) }

        /// A decoded frame arrives while Sill Camera's queue holds `count` of its `capacity`.
        package mutating func arrive(count: Int, capacity: Int, at now: Double) -> Arrival {
            guard count >= Self.room(capacity) else {
                // Room: an older pending frame would be older than this one, so it goes (never two in a row out of order).
                pendingSince = nil
                return .enqueue
            }
            let had = pendingSince != nil
            pendingSince = now
            return had ? .replace : .hold
        }

        /// Sill Camera took a frame from its queue: whether the pending one goes in now (it was waiting, there is room,
        /// and it is under `CameraFeedPolicy.frameLifetime` old). Either way nothing waits after this.
        package mutating func freed(count: Int, capacity: Int, at now: Double) -> Bool {
            guard let since = pendingSince else { return false }
            guard count < Self.room(capacity) else { return false }
            pendingSince = nil
            return now - since < CameraFeedPolicy.frameLifetime
        }

        /// The feed stopped, or its format changed: nothing waits any more.
        package mutating func clear() { pendingSince = nil }
    }
}
