import AppKit
import AVFoundation
import CameraFeed
import CoreMedia
import CoreMediaIO
import CoreVideo
import os
import SillHostCore

/// Sill.app's feed into Sill Camera (docs/camera-plan.md §6.4, §7, §9, §20): the CameraOutput the host's CameraReceiver
/// hands each decoded frame of the device that shares its camera. Through CoreMediaIO's C API it finds Sill Camera's
/// device by its fixed UID, starts the device's sink stream, says what Sill Camera shows through that stream before any
/// frame (`writeState`: a buffer of its own, CameraWords, since any program may write a camera's properties) and reads back
/// its `demand` (whether Sill Camera took Sill's feed, which app uses it, at what size and rate, and whether that app sees
/// the pictures or words, and why), fits each frame into that size (CameraFit: an upright picture cropped to fill it, or
/// whole with black at its sides), and queues it, stamped with this Mac's host clock as it goes in (CameraSamples): two
/// frames held in Sill Camera's queue, the newest winning (CameraSinkPolicy.Slots).
///
/// It never waits in silence (Noah's first try, 2026-11-29, stayed on "Starting Sill Camera…" with nothing in the log):
/// the feed counts as taken only once Sill Camera's demand names Sill's pid as its feeder, a refusal it names is said
/// with its reason, and no answer within CameraSinkPolicy.answerWait, or no device within deviceWait of looking (or of
/// macOS's activation), is said too, each with a line in the log. An older Sill Camera (CameraSinkPolicy.answer) is not fed
/// at all: Sill waits for macOS to put this Sill's in its place.
///
/// It feeds only while this account is on the Mac's screen (`accountOnScreen`, SessionLock's console witness; 2026-12-21,
/// docs/camera-plan.md §22). When macOS switches users, CoreMediaIO suspends every camera of this process: with the feed's
/// stream running it stops that stream holding the device's lock and waits, with no limit, for an answer that arrives on a
/// queue where Sill Camera's own notice may already wait for that lock. At the return CoreMediaIO takes the same lock on
/// Sill's main thread, and Sill answers no device again until it is reopened. So the stream is stopped at the first sign of
/// the switch, about 0.9 s before CoreMediaIO suspends, and none runs until the account is back.
///
/// Off while Use iPhone and iPad cameras is off: nothing of CoreMediaIO is touched then (no device lookup, no stream),
/// so Sill Camera, if installed, shows its own words for no feeder. A dry run in the bare SillMenuBar binary (previews,
/// gates): it says once what it would look for and never touches CoreMediaIO, so it is never ready.
///
/// Threading: the state, the frames and the receiver's calls run on `queue`, `sill.camera`, which the receiver adopts as
/// its own (CameraOutput.queue); every CoreMediaIO call runs, in order, on `cmio`, `sill.camera.cmio`, and brings its
/// answer back to `queue`, because CMIODeviceStartStream did not return when Sill Camera refused Sill, and nothing on
/// `queue` may wait on CoreMediaIO: so the receiver goes on, and the watchdogs (asyncAfter on `queue`) can speak. Each goes
/// through `call`, which names it and bounds it (CameraSinkPolicy.Calls): one that has not returned within `callWait` is
/// said, Settings says Sill Camera isn't answering, and nothing but a stop is queued behind it until it does. The
/// listeners' blocks and the queue-altered callback are delivered on `queue`. `setEnabled` and `activated` come from the
/// main actor, `accountOnScreen` from SessionLock's queue, and hop onto `queue`; `onStatus` is called on it. CoreMediaIO
/// also does work of its own on the main thread (its lists of cameras, a camera's resuming), which nothing here can bound:
/// hence the rule above, and MainWatch in case it ever hangs again.
final class CameraSink: CameraOutput, @unchecked Sendable {
    let queue: DispatchQueue? = DispatchQueue(label: "sill.camera", qos: .userInitiated)
    private var q: DispatchQueue { queue! }
    private let cmio = DispatchQueue(label: "sill.camera.cmio", qos: .userInitiated)
    private let dryRun: Bool
    private static let me: Int32 = getpid()

    // CameraOutput: set by the receiver before `start`, called on `queue`.
    var onApp: ((CameraAppUse?) -> Void)?
    var onReady: ((Bool) -> Void)?
    var pixelFormat: OSType { kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange }
    private(set) var ready = false

    /// The feed's status for Settings › Streaming, called on `queue` whenever it changes.
    var onStatus: ((CameraExtensionPolicy.Sink) -> Void)?
    /// No program lists Sill Camera, CameraSinkPolicy.notStartingWait after macOS said it is active: called on `queue` at
    /// each ask from then on.
    var onNotStarting: (() -> Void)?

    // Everything below on `queue`, except where it says `cmio`.
    private var enabled = false
    private var status: CameraExtensionPolicy.Sink = .stopped
    private var show: CameraSinkPolicy.Feed = .unavailable
    private var connection: Connection?
    /// Each look and each start is numbered; an answer for an older number (the switch went off, or another look began)
    /// is set aside, and a start it made is stopped again.
    private var round = 0
    /// A look or a start is on its way through `cmio`, and since when.
    private var asking: (what: Asking, since: Double)?
    private var lookingSince: Double?
    private var relookScheduled = false
    /// Whether this process has read CoreMediaIO's list of cameras yet: the first read fixes which camera extensions it
    /// will ever list (CameraSinkPolicy, "The first look"), so it waits for macOS's word that Sill Camera is active
    /// and for a fresh program to list it.
    private var listRead = false
    /// The wait for a fresh program to list Sill Camera is on, and since when (macOS's newest word).
    private var awaitingList = false
    /// Each wait is numbered: macOS's next word, or the switch in System Settings, begins one that asks at once, and the
    /// asks of the one before are set aside.
    private var listRound = 0
    private var listSince: Double = 0
    /// Looks that did not find Sill Camera since it was last said missing (CameraSinkPolicy.asksWhetherStale).
    private var missingLooks = 0
    /// The devices changed while a look or a start was on its way: look again once it has answered.
    private var devicesDirty = false
    /// This account's place on the Mac's screen, and a look it put off until the account is back (or has settled).
    private var screen = CameraSinkPolicy.Screen()
    private var lookWhenBack = false
    private var saidSuspended = false
    /// The calls on `cmio` (CameraSinkPolicy.Calls): written there as each begins and ends, read on `queue` for the bound.
    private let calls = OSAllocatedUnfairLock(initialState: CameraSinkPolicy.Calls())
    /// A read of the demand is on its way: one at a time, so none pile up behind a call that hangs; a notice that came
    /// meanwhile reads once more after it.
    private var readingDemand = false
    private var readDemandAgain = false
    /// Sill Camera's device as last found, for the check after a leaving.
    private var lastDevice: CMIOObjectID?
    private var demandTimer: DispatchSourceTimer?
    private var lastDemand: String?
    private var use: CameraSinkPolicy.Use?
    private var slots = CameraSinkPolicy.Slots()
    private var pending: CVPixelBuffer?
    /// What to show, waiting for room in Sill Camera's queue (`sendWords`), and since when Sill Camera takes Sill's feed.
    private var words: String?
    private var takenAt: Double = 0
    /// How often in a row Sill Camera lost Sill's feed (CameraSinkPolicy.feedsAgain).
    private var losses = 0
    private let fitter = CameraFit()
    private var samples = CameraSamples()
    private var fillsUpright = true
    /// What the app sees, as Sill Camera last said it, the pictures handed to it since the receiver last asked (`sight`),
    /// how the last was fitted, and for how many seconds words have stood in front of pictures that came.
    private var shows: CameraFeedPolicy.Shows?
    private var whyNot: String?
    private var handed = 0
    private var fitted: String?
    private var unseenSeconds = 0
    private var reported: CameraExtensionPolicy.Sink = .stopped
    private var uncheckedTries = 0
    private var saidDryRun = false
    private var saidProblem: String?
    /// On `cmio` only: the devices listener.
    private var devicesListener: CMIOObjectPropertyListenerBlock?

    private enum Asking: Equatable { case look, start }

    /// Sill Camera's device, fixed in the extension (SillCameraDevice.deviceID), and its sink stream's name.
    static let deviceUID = "E839B629-E61D-49BE-A432-1A5D122456D0"
    static let sinkName = "\(CameraFeedPolicy.Copy.title) Input"

    init(dryRun: Bool) { self.dryRun = dryRun }

    // MARK: From the app

    /// Use iPhone and iPad cameras, as it is at launch and as the person turns it (main actor).
    func setEnabled(_ on: Bool) {
        q.async { [self] in
            guard on != enabled else { return }
            enabled = on
            round += 1
            asking = nil
            if on {
                lookingSince = Self.now
                uncheckedTries = 0
                // The first read of the cameras waits for `activated`: macOS replaces Sill Camera at Sill's start after
                // an update, and a list read before that never shows the new one.
                if dryRun || listRead { look() } else { setStatus(.looking) }
            } else {
                awaitingList = false
                listRound += 1
                lookWhenBack = false
                stopFeeding()
                stopLooking()
                lookingSince = nil
                setStatus(.stopped)
            }
        }
    }

    /// Crop an upright picture to fill the frame, as it is at launch and as the person turns it (main actor).
    func setFillsUpright(_ on: Bool) { q.async { [self] in fillsUpright = on } }

    /// This account came onto the Mac's screen, or left it (SessionLock.onScreen, at once from its queue): the feed stops
    /// before CoreMediaIO suspends the cameras, and runs again once the account is back (the type's note).
    func accountOnScreen(_ here: Bool) {
        q.async { [self] in
            guard screen.saw(here: here, at: Self.now), enabled else { return }
            saidSuspended = false
            print(here ? CameraSinkPolicy.backLine : CameraSinkPolicy.leftLine)
            if here {
                lookingSince = Self.now
                // Refused before (another account's Sill fed Sill Camera, say): a return is a fair time to ask again.
                if case .refused = status { lookWhenBack = true; setStatus(.looking) }
                if lookWhenBack { look() }
                return
            }
            // Feeding, or a look or a start on its way: again at the return. What is on its way is set aside: its answer is
            // for an older round, and a stream it started is stopped as it returns.
            if connection != nil || asking != nil {
                lookWhenBack = true
                setStatus(.looking)
            }
            round += 1
            asking = nil
            stopFeeding()
            guard let device = lastDevice, !dryRun else { return }
            q.asyncAfter(deadline: .now() + CameraSinkPolicy.leftCheck) { [weak self] in
                guard let self, !self.screen.here, self.enabled else { return }
                self.call(.check) { _ = SinkCMIO.string(device, selector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceUID)) }
            }
        }
    }

    // MARK: The calls, each with its bound

    /// Queues one CoreMediaIO call (or a few that belong together) on `cmio`, and looks `callWait` later whether the call
    /// that runs there has come back. False, with nothing queued, while an earlier one is stuck. On `queue`.
    @discardableResult
    private func call(_ what: CameraSinkPolicy.Call, _ body: @escaping () -> Void) -> Bool {
        guard calls.withLock({ $0.takes(what) }) else { return false }
        cmio.async { [self] in
            calls.withLock { $0.began(what, at: Self.now) }
            body()
            if let was = calls.withLock({ $0.ended(at: Self.now) }) {
                q.async { self.cameBack(was.call, seconds: was.seconds) }
            }
        }
        // While Sill feeds, the demand is read once a second, and that timer looks instead (`readDemand`).
        if what != .read || connection == nil { q.asyncAfter(deadline: .now() + CameraSinkPolicy.callWait + 0.05) { [weak self] in self?.lookAtCalls() } }
        return true
    }

    /// Says a call that has not come back within its bound, once; one still in time (it waited behind another) is looked at
    /// again when it is due.
    private func lookAtCalls() {
        let now = Self.now
        guard let late = calls.withLock({ $0.late(at: now) }) else {
            guard let wait = calls.withLock({ $0.dueIn(at: now) }) else { return }
            q.asyncAfter(deadline: .now() + wait + 0.05) { [weak self] in self?.lookAtCalls() }
            return
        }
        // On the screen, a look's and a start's own watch says theirs, with what Sill Camera says of it (`watch`).
        let watched = enabled && screen.here && (late.call == .look || late.call == .start)
        if !watched { print(CameraSinkPolicy.lateLine(late.call, seconds: late.seconds, onScreen: screen.here)) }
        guard enabled else { return }
        if ready { ready = false; onReady?(false) }
        setStatus(.noAnswer)
    }

    /// A stuck call returned: Sill goes on from where it is.
    private func cameBack(_ what: CameraSinkPolicy.Call, seconds: Double) {
        print(CameraSinkPolicy.cameBackLine(what, seconds: seconds))
        readingDemand = false
        guard enabled else { return }
        guard connection != nil else {
            // Not where Sill Camera refused the feed meanwhile, or a look or a start has gone on by itself.
            if asking == nil, status == .noAnswer || status == .looking {
                lookingSince = Self.now
                setStatus(.looking)
                look()
            }
            return
        }
        lastDemand = nil            // what it says now counts afresh: the feed is taken again, or refused, or said silent
        setStatus(.connecting)
        writeState()
        readDemand()
        let n = round
        q.asyncAfter(deadline: .now() + CameraSinkPolicy.answerWait) { [weak self] in self?.watch(n) }
    }

    /// macOS says Sill Camera is active: the wait for its device counts from now (an approval may have taken minutes).
    func activated() {
        q.async { [self] in
            guard enabled, connection == nil else { return }
            waitAnew()
            if listRead || dryRun, asking == nil { look() }
        }
    }

    /// Sill Camera's switch went on again in System Settings, which starts one macOS had not started (2026-12-24): looked for
    /// at once and every second for CameraSinkPolicy.listWait, not at the next of the slow looks.
    func switchedOn() {
        q.async { [self] in
            guard enabled, connection == nil, !dryRun else { return }
            waitAnew()
            guard listRead else { return }
            if asking == nil { look() }
            askWhetherStale(listRound, until: Self.now + CameraSinkPolicy.listWait)
        }
    }

    /// The wait for Sill Camera begins again: from now, asking a fresh program at once while Sill has not read the list.
    private func waitAnew() {
        lookingSince = Self.now
        listRound += 1
        if status == .notFound || status == .oldExtension { setStatus(.looking) }
        saidProblem = nil
        guard !listRead, !dryRun else { return }
        listSince = Self.now
        awaitingList = true
        askListed(listRound)
    }

    /// Once a second until `end`: a fresh program lists Sill Camera, and a second later Sill's own list still does not, so
    /// Sill has to be opened again (`tellIfStale` says the same at the slow looks).
    private func askWhetherStale(_ n: Int, until end: Double) {
        Self.fresh.async { [self] in
            let listed = Self.listedToFreshProgram() == true
            q.async { [self] in
                guard n == listRound, enabled, connection == nil else { return }
                if listed, asking == nil { look() }
                q.asyncAfter(deadline: .now() + CameraSinkPolicy.listPoll) { [weak self] in
                    guard let self, n == self.listRound, self.enabled, self.connection == nil else { return }
                    if listed, self.status == .looking || self.status == .notFound { self.sayStale() }
                    else if self.status != .stale, Self.now < end { self.askWhetherStale(n, until: end) }
                }
            }
        }
    }

    /// Asks a fresh program whether it lists Sill Camera, off this queue, until it does or CameraSinkPolicy.firstLook
    /// says to look anyway; then Sill reads CoreMediaIO's list for the first time.
    private func askListed(_ n: Int) {
        Self.fresh.async { [self] in
            let listed = Self.listedToFreshProgram()
            q.async { [self] in
                guard n == listRound, awaitingList, enabled, !listRead else { return }
                let elapsed = Self.now - listSince
                switch CameraSinkPolicy.firstLook(listed: listed, elapsed: elapsed) {
                case .wait(let seconds):
                    let missing = CameraSinkPolicy.missing(listed: listed, elapsed: elapsed)
                    if missing != .no, status == .looking {
                        say("Camera: no program lists Sill Camera \(Int(CameraSinkPolicy.deviceWait)) s after macOS activated it, so macOS has not started it (turning it off and on in System Settings does); Sill goes on asking.")
                        setStatus(.notFound)
                    }
                    if missing == .notStarting, screen.here { onNotStarting?() }
                    q.asyncAfter(deadline: .now() + seconds) { [weak self] in
                        guard let self, n == self.listRound, self.awaitingList, self.enabled else { return }
                        self.askListed(n)
                    }
                case .look:
                    awaitingList = false
                    if listed == nil {
                        print("Camera: Sill could not ask whether Sill Camera is listed yet (system_profiler); it looks now.")
                    }
                    if status == .notFound { setStatus(.looking) }
                    lookingSince = Self.now
                    if asking == nil { look() }
                }
            }
        }
    }

    private static let fresh = DispatchQueue(label: "sill.camera.listed", qos: .utility)

    /// Whether a program started now lists Sill Camera among the Mac's cameras (`system_profiler SPCameraDataType
    /// -json`, which opens no camera); nil when it could not be asked. Blocks for up to listAnswerWait: on `fresh`.
    private static func listedToFreshProgram() -> Bool? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPCameraDataType", "-json"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        // Stopped at its time, and killed two seconds later if it ignores that: neither the read nor the wait outlasts it.
        let stop = DispatchWorkItem { if p.isRunning { p.terminate() } }
        let end = DispatchWorkItem { if p.isRunning { kill(p.processIdentifier, SIGKILL) } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + CameraSinkPolicy.listAnswerWait, execute: stop)
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + CameraSinkPolicy.listAnswerWait + 2, execute: end)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        stop.cancel(); end.cancel()
        guard p.terminationStatus == 0 else { return nil }
        return CameraSinkPolicy.listed(profile: data, uid: deviceUID)
    }

    // MARK: CameraOutput

    func start() {}

    func feedChanged(_ show: CameraShow) {
        switch show {
        case .unavailable: self.show = .unavailable
        case .waiting: self.show = .waiting
        case .device(let name, let pause): self.show = .device(name: name, pause: pause)
        }
        writeState()
    }

    func frame(_ image: CVPixelBuffer, captured: Double) {
        guard let c = connection, status == .feeding, use != nil else { return }
        switch slots.arrive(count: Int(CMSimpleQueueGetCount(c.queue)), capacity: Int(CMSimpleQueueGetCapacity(c.queue)), at: Self.now) {
        case .enqueue:
            pending = nil
            enqueue(image, into: c)
        case .hold, .replace:
            pending = image
        }
    }

    /// Once a second, from the receiver.
    func sight() -> CameraSight {
        defer { handed = 0 }
        // Pictures go in and the app sees words: Settings says so too, and no longer once it sees one.
        unseenSeconds = shows == .words && handed > 0 ? unseenSeconds + 1 : 0
        report()
        return CameraSight(shows: shows.map { $0 == .picture ? .picture : .words }, why: CameraSinkPolicy.whyWords(whyNot), handed: handed, fitted: fitted)
    }

    // MARK: Looking for Sill Camera

    private struct Found { let device: CMIOObjectID; let sink: CMIOStreamID }

    /// Asks `cmio` whether Sill Camera's device is there, and what its demand says of this Sill (an older Sill Camera
    /// is not fed); the answer comes back to `looked`.
    private func look() {
        guard enabled, connection == nil, asking == nil else { return }
        lookWhenBack = false
        switch screen.ask(at: Self.now) {
        case .now:
            break
        case .whenBack:
            lookWhenBack = true
            return
        case .wait(let seconds):
            lookWhenBack = true
            q.asyncAfter(deadline: .now() + seconds + 0.01) { [weak self] in
                guard let self, self.lookWhenBack else { return }
                self.look()
            }
            return
        }
        if dryRun {
            if !saidDryRun {
                saidDryRun = true
                print("Camera (dry run): Sill would look for Sill Camera's device \(Self.deviceUID) and feed it; this binary never touches CoreMediaIO.")
            }
            setStatus(.looking)
            return
        }
        listRead = true
        round += 1
        let n = round
        asking = (.look, Self.now)
        let asked = call(.look) { [self] in
            if SinkCMIO.uint32(CMIOObjectID(kCMIOObjectSystemObject), CMIOObjectPropertySelector(kCMIOHardwarePropertySuspendedBySystem)) == 1 {
                q.async { self.suspended(n) }
                return
            }
            if devicesListener == nil {
                // The feed's stream runs for as long as the switch is on, and CoreMediaIO refuses the Mac's idle sleep
                // while any stream of a process runs unless the process allows it: Sill does, always.
                SinkCMIO.setUInt32(1, on: CMIOObjectID(kCMIOObjectSystemObject), CMIOObjectPropertySelector(kCMIOHardwarePropertySleepingIsAllowed))
                var address = SinkCMIO.address(CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices))
                let listener: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in self?.devicesChanged() }
                if CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &address, q, listener) == noErr {
                    devicesListener = listener
                }
            }
            let found = SinkCMIO.sillCamera(uid: Self.deviceUID, sinkName: Self.sinkName).map { Found(device: $0.device, sink: $0.sink) }
            let answer = found.map { CameraSinkPolicy.answer(SinkCMIO.string($0.device, selector: SinkCMIO.demandSelector), me: Self.me) }
            q.async { self.looked(n, found, answer) }
        }
        // An earlier call is stuck: its return looks again (`cameBack`).
        guard asked else { asking = nil; return }
        q.asyncAfter(deadline: .now() + CameraSinkPolicy.answerWait) { [weak self] in self?.watch(n) }
    }

    /// CoreMediaIO still counts this account as switched away: nothing starts now, so Sill looks again shortly.
    private func suspended(_ n: Int) {
        guard n == round, enabled, connection == nil else { return }
        asking = nil
        if !saidSuspended {
            saidSuspended = true
            print(CameraSinkPolicy.suspendedLine)
        }
        scheduleRelook(after: CameraSinkPolicy.suspendedPoll)
    }

    private func looked(_ n: Int, _ found: Found?, _ answer: CameraSinkPolicy.Answer?) {
        guard n == round, enabled, connection == nil else { return }
        asking = nil
        devicesDirty = false
        lastDevice = found?.device ?? lastDevice
        guard let found else {
            if status != .notFound, status != .stale { setStatus(.looking) }
            scheduleRelook(after: CameraSinkPolicy.deviceWait)
            return
        }
        if case .old? = answer {
            say("Camera: the Sill Camera that runs is an older one; Sill feeds it once macOS has put this version's in its place.")
            setStatus(.oldExtension)
            scheduleRelook(after: 2)
            return
        }
        startFeeding(found)
    }

    /// Looks again after `seconds` (the device list's notice may not come for a Sill Camera replaced in place), and says
    /// once that the device has not shown up, `deviceWait` after looking began.
    private func scheduleRelook(after seconds: Double) {
        guard !relookScheduled else { return }
        relookScheduled = true
        q.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            self.relookScheduled = false
            guard self.enabled, self.connection == nil, self.asking == nil else { return }
            guard self.screen.here else { self.lookWhenBack = true; return }
            if self.status == .looking, let since = self.lookingSince, Self.now - since >= CameraSinkPolicy.deviceWait - 0.05 {
                self.say("Camera: Sill Camera's device hasn't shown up \(Int(CameraSinkPolicy.deviceWait)) s after Sill began looking for it.")
                self.setStatus(.notFound)
                self.missingLooks = 0
            }
            if self.status == .notFound {
                self.missingLooks += 1
                if CameraSinkPolicy.asksWhetherStale(looks: self.missingLooks) { self.tellIfStale() }
            }
            self.look()
        }
    }

    /// Sill Camera is not in this Sill's list: whether a program started now lists it, which means Sill read the list
    /// too early (the switch turned on again after Sill Camera was removed, or Sill Camera switched off and on in
    /// System Settings while Sill ran) and must be opened again.
    private func tellIfStale() {
        Self.fresh.async { [self] in
            guard Self.listedToFreshProgram() == true else { return }
            q.async { [self] in
                guard enabled, connection == nil, status == .notFound else { return }
                sayStale()
            }
        }
    }

    private func sayStale() {
        say("Camera: a program started now lists Sill Camera, but this Sill read the Mac's cameras before Sill Camera started, and macOS shows it no camera that came later. Quit Sill and open it again.")
        setStatus(.stale)
    }

    private func stopLooking() {
        call(.stop) { [self] in
            guard let listener = devicesListener else { return }
            var address = SinkCMIO.address(CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices))
            CMIOObjectRemovePropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &address, q, listener)
            devicesListener = nil
        }
    }

    /// The devices changed: Sill Camera came (look again) or went (its feed ends).
    private func devicesChanged() {
        guard enabled else { return }
        guard let c = connection else {
            if asking == nil { look() } else { devicesDirty = true }
            return
        }
        call(.devices) { [self] in
            let there = SinkCMIO.devices().contains(c.device)
            q.async {
                guard self.connection === c, !there else { return }
                print("Camera: Sill Camera went away; Sill feeds it again when it comes back.")
                self.stopFeeding()
                self.setStatus(.looking)
                self.lookingSince = Self.now
                self.look()
            }
        }
    }

    // MARK: Feeding it

    private final class Connection {
        let device: CMIOObjectID
        let stream: CMIOStreamID
        let queue: CMSimpleQueue
        /// On `cmio` only.
        var demandListener: CMIOObjectPropertyListenerBlock?
        init(device: CMIOObjectID, stream: CMIOStreamID, queue: CMSimpleQueue) { self.device = device; self.stream = stream; self.queue = queue }
    }

    /// Asks Sill Camera's sink to start, on `cmio`; the feed is taken only once Sill Camera's demand names Sill.
    private func startFeeding(_ found: Found) {
        round += 1
        let n = round
        asking = (.start, Self.now)
        startDevice = (n, found.device)
        setStatus(.connecting)
        print("Camera: Sill Camera found; Sill asks it to take its feed.")
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let asked = call(.start) { [self] in
            var made: Unmanaged<CMSimpleQueue>?
            let copied = CMIOStreamCopyBufferQueue(found.sink, { _, _, refcon in
                guard let refcon else { return }
                let me = Unmanaged<CameraSink>.fromOpaque(refcon).takeUnretainedValue()
                me.q.async { me.queueAltered() }
            }, refcon, &made)
            guard copied == noErr, let bufferQueue = made?.takeRetainedValue() else {
                q.async { self.startReturned(n, found, copied: copied, started: nil, queue: nil) }
                return
            }
            // Sill Camera checks Sill's program in the Applications folder before it takes the feed, and reads it only
            // with a pass from Sill (CameraFeedPass): handed over first, a new one each time Sill asks.
            let pass = Self.handPass(to: found.device)
            if let pass { q.async { self.say(pass) } }
            let started = CMIODeviceStartStream(found.device, found.sink)
            if started != noErr { Self.unregister(found.sink) }
            q.async { self.startReturned(n, found, copied: copied, started: started, queue: started == noErr ? bufferQueue : nil) }
        }
        guard asked else { asking = nil; setStatus(.noAnswer); return }      // a stuck call's return looks again (`cameBack`)
        q.asyncAfter(deadline: .now() + CameraSinkPolicy.answerWait) { [weak self] in self?.watch(n) }
    }

    /// Makes the read pass for the Applications folder and writes it to Sill Camera; nil when it went, else the line
    /// to log (Sill Camera then refuses Sill as "unchecked", and its own line says what it lacked). No pass is made for
    /// a Sill outside the Applications folder: Sill Camera looks for Sill nowhere else. On `cmio`.
    private static func handPass(to device: CMIOObjectID) -> String? {
        guard Bundle.main.bundlePath.hasPrefix(CameraFeedPolicy.readableFolder) else { return nil }
        let made = CameraFeedPass.make(folder: CameraFeedPolicy.readableFolder)
        guard let pass = made.pass else {
            return made.errno == 0 ? "Camera: this macOS makes no read pass for Sill Camera to check Sill with."
                                   : "Camera: macOS made no read pass for Sill Camera to check Sill with (errno \(made.errno))."
        }
        var status = SinkCMIO.setString(pass, on: device, selector: SinkCMIO.passSelector)
        var tries = 1
        while let wait = CameraSinkPolicy.passAgain(after: status, tries: tries) {
            usleep(UInt32(wait * 1_000_000))
            status = SinkCMIO.setString(pass, on: device, selector: SinkCMIO.passSelector)
            tries += 1
        }
        if status == noErr { return tries > 1 ? "Camera: Sill Camera took the read pass it checks Sill with at try \(tries): an app had the camera's settings to itself until then." : nil }
        return "Camera: Sill Camera did not take the read pass it checks Sill with (\(status)\(tries > 1 ? ", \(tries) tries: an app has the camera's settings to itself" : ""))."
    }

    private func startReturned(_ n: Int, _ found: Found, copied: OSStatus, started: OSStatus?, queue: CMSimpleQueue?) {
        guard n == round, enabled else {
            // Set aside: the switch went off or another round began. What it started is stopped again, unless the feed
            // runs on that very stream now.
            if queue != nil, connection?.stream != found.sink {
                call(.stop) { CMIODeviceStopStream(found.device, found.sink); Self.unregister(found.sink) }
            }
            return
        }
        asking = nil
        guard copied == noErr else {
            refused(nil, line: "Camera: Sill Camera's queue did not open (\(copied)).")
            return
        }
        if let started, started != noErr {
            // Starting a camera's stream may need Sill's own camera access (docs/camera-plan.md §17, V2): read, never asked.
            if AVCaptureDevice.authorizationStatus(for: .video) == .denied || AVCaptureDevice.authorizationStatus(for: .video) == .restricted {
                say("Camera: Sill Camera's feed did not start: macOS denies Sill access to cameras (\(started)).")
                setStatus(.cameraDenied)
                return
            }
            // Said at once; then why, as Sill Camera's demand says it, read on `cmio`.
            refused(nil, line: "Camera: Sill Camera's feed did not start (\(started)).")
            call(.read) { [self] in
                let answer = CameraSinkPolicy.answer(SinkCMIO.string(found.device, selector: SinkCMIO.demandSelector), me: Self.me)
                q.async {
                    guard n == self.round, self.enabled, self.connection == nil, self.status == .refused(nil),
                          case .refused(let reason) = answer else { return }
                    self.say("Camera: Sill Camera refused Sill's feed: \(CameraSinkPolicy.refusalWords(reason)).")
                    self.setStatus(.refused(reason))
                    guard let wait = CameraSinkPolicy.asksAgain(refusedFor: reason, tries: self.uncheckedTries) else { return }
                    self.uncheckedTries += 1
                    self.scheduleRelook(after: wait)
                }
            }
            return
        }
        guard let queue else { return }
        let c = Connection(device: found.device, stream: found.sink, queue: queue)
        connection = c
        saidProblem = nil
        // What it shows first, before any frame: a frame counts only while the state says a device is live.
        writeState()
        watchDemand(c)
    }

    /// `answerWait` after a look or a start: if its answer has not come, Settings and the log say so (CoreMediaIO's
    /// start has not returned, or Sill Camera did not name Sill), then what Sill Camera's demand says, if anything,
    /// read beside `cmio` (a start that hangs holds it).
    private func watch(_ n: Int) {
        guard enabled, status != .feeding else { return }
        let waitingLook = asking?.what == .look && n == round
        let waitingStart = (asking?.what == .start && n == round) || (status == .connecting && connection != nil && n == round)
        guard waitingLook || waitingStart else { return }
        setStatus(.noAnswer)
        if waitingLook {
            say("Camera: CoreMediaIO hasn't answered Sill's look for Sill Camera in \(Int(CameraSinkPolicy.answerWait)) s.")
            return
        }
        say("Camera: Sill Camera hasn't taken Sill's feed \(Int(CameraSinkPolicy.answerWait)) s after Sill asked (\(connection == nil ? "CoreMediaIO's start has not returned" : "its start returned, but Sill Camera doesn't name Sill as its feeder")).")
        guard let device = connection?.device ?? lastFound(n) else { return }
        DispatchQueue.global(qos: .utility).async { [self] in
            let answer = CameraSinkPolicy.answer(SinkCMIO.string(device, selector: SinkCMIO.demandSelector), me: Self.me)
            q.async {
                guard n == self.round, self.status == .noAnswer, case .refused(let reason) = answer else { return }
                self.refused(reason, line: "Camera: Sill Camera refused Sill's feed: \(CameraSinkPolicy.refusalWords(reason)).")
            }
        }
    }

    /// The device the round `n` start asked, while it has not returned.
    private var startDevice: (round: Int, device: CMIOObjectID)?
    private func lastFound(_ n: Int) -> CMIOObjectID? { startDevice?.round == n ? startDevice?.device : nil }

    /// Sill Camera named Sill as its feeder: the feed works.
    private func taken(_ c: Connection) {
        guard connection === c, status != .feeding else { return }
        saidProblem = nil
        uncheckedTries = 0
        takenAt = Self.now
        print("Camera: Sill Camera took Sill's feed (its queue holds \(CMSimpleQueueGetCapacity(c.queue)) frames).")
        ready = true
        onReady?(true)
        setStatus(.feeding)
    }

    /// Sill Camera did not take Sill's feed: its reason (nil when it gave none), the log's line, and the feed stopped.
    /// If the devices changed meanwhile (Sill Camera replaced by an update), the new one is asked at once.
    private func refused(_ reason: String?, line: String) {
        say(line)
        asking = nil
        stopFeeding()
        setStatus(.refused(reason))
        if devicesDirty {
            devicesDirty = false
            look()
        } else if let wait = CameraSinkPolicy.asksAgain(refusedFor: reason, tries: uncheckedTries) {
            uncheckedTries += 1
            scheduleRelook(after: wait)
        }
    }

    /// Sill Camera no longer names Sill as its feeder: the feed is ended on Sill's side too, so devices are no longer
    /// offered a camera no app sees and Settings no longer says Ready, and Sill feeds it anew.
    private func lostFeed() {
        losses = Self.now - takenAt >= CameraSinkPolicy.keptFeed ? 1 : losses + 1
        let wait = CameraSinkPolicy.feedsAgain(times: losses)
        print("Camera: Sill Camera no longer takes Sill's feed (macOS stopped it, or another Sill feeds it); Sill asks again in \(Int(wait)) s.")
        stopFeeding()
        lookingSince = Self.now
        setStatus(.looking)
        scheduleRelook(after: wait)
    }

    private func stopFeeding() {
        guard let c = connection else { return }
        connection = nil
        demandTimer?.cancel(); demandTimer = nil
        readingDemand = false
        call(.stop) {
            if let l = c.demandListener {
                var address = SinkCMIO.address(SinkCMIO.demandSelector)
                CMIOObjectRemovePropertyListenerBlock(c.device, &address, self.q, l)
                c.demandListener = nil
            }
            CMIODeviceStopStream(c.device, c.stream)
            Self.unregister(c.stream)
        }
        slots.clear(); pending = nil
        words = nil
        lastDemand = nil
        shows = nil
        whyNot = nil
        fitted = nil
        if use != nil { use = nil; onApp?(nil) }
        if ready { ready = false; onReady?(false) }
        print("Camera: Sill no longer feeds Sill Camera.")
    }

    /// The stream's queue callback taken off again; the copy that call returns released at once. On `cmio`.
    private static func unregister(_ stream: CMIOStreamID) {
        var none: Unmanaged<CMSimpleQueue>?
        CMIOStreamCopyBufferQueue(stream, nil, nil, &none)
        none?.release()
    }

    // MARK: What it shows, and what apps do with it

    /// What Sill Camera shows, said through the feed: only the program whose code Sill Camera checked can put anything there.
    private func writeState() {
        guard connection != nil else { return }
        words = CameraSinkPolicy.state(show)
        sendWords()
    }

    /// The newest words go into Sill Camera's queue once it has room, before any frame that waits.
    private func sendWords() {
        guard let c = connection, let text = words, CMSimpleQueueGetCount(c.queue) < CMSimpleQueueGetCapacity(c.queue) else { return }
        words = nil
        guard let image = CameraWords.image(text) else { say("Camera: what Sill Camera should show did not fit its feed."); return }
        _ = put(image, fps: CameraFeedPolicy.defaultFps, into: c)
    }

    /// The demand: on every change Sill Camera announces, and read once a second besides (a change notice is
    /// CoreMediaIO's to deliver; a missed one costs a second at most). Each read on `cmio`, its text back here.
    private func watchDemand(_ c: Connection) {
        call(.read) { [self] in
            var address = SinkCMIO.address(SinkCMIO.demandSelector)
            let listener: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in self?.readDemand() }
            if CMIOObjectAddPropertyListenerBlock(c.device, &address, q, listener) == noErr { c.demandListener = listener }
        }
        let t = DispatchSource.makeTimerSource(queue: q)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(200))
        t.setEventHandler { [weak self] in self?.readDemand() }
        t.resume()
        demandTimer = t
        readDemand()
    }

    private func readDemand() {
        guard let c = connection else { return }
        guard !readingDemand else {
            readDemandAgain = true
            if calls.withLock({ $0.dueIn(at: Self.now) }) == 0 { lookAtCalls() }     // the read before it is late
            return
        }
        readDemandAgain = false
        readingDemand = call(.read) { [self] in
            let text = SinkCMIO.string(c.device, selector: SinkCMIO.demandSelector)
            q.async { self.demandRead(text, for: c) }
        }
    }

    private func demandRead(_ text: String?, for c: Connection) {
        guard connection === c else { return }
        readingDemand = false
        defer { if readDemandAgain, connection === c { readDemand() } }
        if status == .feeding, CameraSinkPolicy.unheard(text, me: Self.me, since: takenAt, at: Self.now) {
            say("Camera: Sill Camera took Sill's feed, but none of what Sill says to show has reached it in \(Int(CameraSinkPolicy.answerWait)) s, so it shows no picture.")
        }
        guard text != lastDemand else { return }
        lastDemand = text
        if status == .feeding, CameraSinkPolicy.lost(text, me: Self.me) {
            lostFeed()
            return
        }
        if status != .feeding {
            switch CameraSinkPolicy.answer(text, me: Self.me) {
            case .taken: taken(c)
            // An older Sill Camera started Sill's stream all the same: it would show nothing Sill says.
            case .old:
                stopFeeding()
                setStatus(.oldExtension)
                scheduleRelook(after: 2)
                return
            case .refused(let reason):
                refused(reason, line: "Camera: Sill Camera refused Sill's feed: \(CameraSinkPolicy.refusalWords(reason)).")
                return
            case .nothing: return
            }
        }
        let said = text.flatMap(CameraFeedPolicy.decodeDemand)
        shows = said?.shows.flatMap(CameraFeedPolicy.Shows.init(rawValue:))
        whyNot = said?.why
        if shows == .picture { unseenSeconds = 0; report() }
        let next = CameraSinkPolicy.use(text) { pid in NSRunningApplication(processIdentifier: pid)?.localizedName }
        guard next != use else { return }
        if next?.width != use?.width || next?.height != use?.height { slots.clear(); pending = nil }
        use = next
        onApp?(next.map { CameraAppUse(name: $0.name, width: $0.width, height: $0.height, fps: $0.fps) })
    }

    // MARK: The frames

    /// Sill Camera took a frame from its queue: the one waiting goes in, if it still may.
    private func queueAltered() {
        guard let c = connection else { return }
        sendWords()
        if slots.freed(count: Int(CMSimpleQueueGetCount(c.queue)), capacity: Int(CMSimpleQueueGetCapacity(c.queue)), at: Self.now),
           let image = pending {
            pending = nil
            enqueue(image, into: c)
        } else if slots.pendingSince == nil {
            pending = nil
        }
    }

    /// Fits `image` into the size the app chose (CameraFit) and queues it.
    private func enqueue(_ image: CVPixelBuffer, into c: Connection) {
        guard let use else { return }
        switch fitter.fit(image, width: use.width, height: use.height, fillsUpright: fillsUpright) {
        case .success(let picture):
            guard put(picture, fps: use.fps, into: c) else { return }
            handed += 1
            fitted = CameraFitPolicy.words(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image),
                                           into: (use.width, use.height), fillsUpright: fillsUpright)
        case .failure(let why):
            say("Camera: the device's picture could not be fitted into \(use.width)×\(use.height) for Sill Camera (\(why)).")
        }
    }

    /// Stamps `image` with this Mac's host clock and queues it for Sill Camera; whether it went.
    private func put(_ image: CVPixelBuffer, fps: Int, into c: Connection) -> Bool {
        switch samples.make(image, fps: fps, at: CMClockGetTime(CMClockGetHostTimeClock())) {
        case .success(let sample):
            // The queue takes a reference of its own, which Sill Camera's side gives back.
            let element = Unmanaged.passRetained(sample).toOpaque()
            guard CMSimpleQueueEnqueue(c.queue, element: element) == noErr else {
                Unmanaged<CMSampleBuffer>.fromOpaque(element).release()
                return false
            }
            return true
        case .failure(let why):
            say("Camera: Sill could not hand Sill Camera a picture (\(why)).")
            return false
        }
    }

    // MARK: Small things

    private func setStatus(_ s: CameraExtensionPolicy.Sink) {
        guard s != status else { return }
        status = s
        report()
    }

    /// The status as Settings hears it: with the feed taken, whether the app that uses Sill Camera sees the pictures.
    private func report() {
        let now: CameraExtensionPolicy.Sink = status == .feeding && unseenSeconds >= CameraSinkPolicy.unseenAfter ? .unseen : status
        guard now != reported else { return }
        reported = now
        onStatus?(now)
    }

    /// A problem's line, once until the feed starts again.
    private func say(_ line: String) {
        guard line != saidProblem else { return }
        saidProblem = line
        print(line)
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }
}

/// The few CoreMediaIO C calls the sink makes, by property address.
private enum SinkCMIO {
    /// Sill Camera's custom properties (SillCameraProvider: "4cc_SilD_glob_0000", "4cc_SilP_glob_0000").
    static let demandSelector = fourCC("SilD")
    /// The read pass Sill hands over before it asks to feed ("4cc_SilP_glob_0000").
    static let passSelector = fourCC("SilP")

    static func fourCC(_ s: String) -> CMIOObjectPropertySelector {
        s.utf8.reduce(0) { ($0 << 8) | CMIOObjectPropertySelector($1) }
    }

    static func address(_ selector: CMIOObjectPropertySelector) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: selector, mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    static func ids(_ object: CMIOObjectID, _ selector: CMIOObjectPropertySelector) -> [CMIOObjectID] {
        var a = address(selector)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(object, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(object, &a, 0, nil, size, &used, &list) == noErr else { return [] }
        return Array(list.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size))
    }

    static func devices() -> [CMIOObjectID] {
        ids(CMIOObjectID(kCMIOObjectSystemObject), CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices))
    }

    /// A CFString property (a copy: released here).
    static func string(_ object: CMIOObjectID, selector: CMIOObjectPropertySelector) -> String? {
        var a = address(selector)
        var value: Unmanaged<CFString>?
        var used: UInt32 = 0
        let status = withUnsafeMutablePointer(to: &value) { p in
            CMIOObjectGetPropertyData(object, &a, 0, nil, UInt32(MemoryLayout<Unmanaged<CFString>?>.size), &used, p)
        }
        guard status == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    static func setString(_ text: String, on object: CMIOObjectID, selector: CMIOObjectPropertySelector) -> OSStatus {
        var a = address(selector)
        var value = text as CFString
        return withUnsafePointer(to: &value) { p in
            CMIOObjectSetPropertyData(object, &a, 0, nil, UInt32(MemoryLayout<CFString>.size), p)
        }
    }

    @discardableResult
    static func setUInt32(_ value: UInt32, on object: CMIOObjectID, _ selector: CMIOObjectPropertySelector) -> OSStatus {
        var a = address(selector)
        var value = value
        return CMIOObjectSetPropertyData(object, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    static func uint32(_ object: CMIOObjectID, _ selector: CMIOObjectPropertySelector) -> UInt32? {
        var a = address(selector)
        var value: UInt32 = 0
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(object, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &value) == noErr else { return nil }
        return value
    }

    /// Sill Camera's device and its sink stream: the device by its UID; its stream named as the extension names the
    /// sink, else the one a client feeds (an output stream, direction 0: CMIOHardwareStream.h), else the second of two.
    static func sillCamera(uid: String, sinkName: String) -> (device: CMIOObjectID, sink: CMIOStreamID)? {
        guard let device = devices().first(where: { string($0, selector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceUID)) == uid }) else { return nil }
        let streams = ids(device, CMIOObjectPropertySelector(kCMIODevicePropertyStreams))
        if let s = streams.first(where: { string($0, selector: CMIOObjectPropertySelector(kCMIOObjectPropertyName)) == sinkName }) { return (device, s) }
        if let s = streams.first(where: { uint32($0, CMIOObjectPropertySelector(kCMIOStreamPropertyDirection)) == 0 }) { return (device, s) }
        return streams.count == 2 ? (device, streams[1]) : nil
    }
}
