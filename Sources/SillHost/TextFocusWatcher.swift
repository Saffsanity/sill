import AppKit
import ApplicationServices
import Carbon.HIToolbox
import StreamProtocol

/// Whether the cursor on this Mac stands in a text field, for the devices that take it (kind 64), and whether a device's
/// own click was in one: what `TextFocusTracker` makes of `TextFocusReader`'s looks.
///
/// Like CursorShapeWatcher, lifecycle and state belong to the main actor; the questions go to the app in front on the
/// reader's queue, so one that hangs holds nothing of Sill's. A look is made when the app says its focus moved, when
/// another app comes to the front, every half second (dispatch timers also work under the CLI's dispatchMain, where the AX
/// run-loop source may not be serviced), and a few times after a click (TextFocusPolicy.looks). Callbacks hop with Task,
/// never assumeIsolated, because the CLI can drain the main queue on a worker thread. Only metadata is read, never the
/// field's value; the log says "editable", "none" or "a tap" and why (TextFocusWhy): at most a role, no app's name. The one
/// exception is a device's checked correction or a word picked there (`check`), for which what stands before the cursor is
/// compared with what the device typed.
@MainActor
final class TextFocusWatcher {
    typealias Tracker = TextFocusTracker<ObjectIdentifier>
    /// The state for every device that takes it, or a tap for the one that made it; and why, for the log.
    var onSend: ((Tracker.Send, TextFocusWhy?) -> Void)?
    var frontmostPID: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    /// The coordinator's live lock gate, checked before every look and again when it comes back.
    var mayRead: () -> Bool = { false }
    /// What the devices were last told: a device that joins is told it too.
    var current: TextFocus { tracker.current }
    var why: TextFocusWhy? { tracker.why }
    /// Why it is about to stop looking, set before `running` goes false; for the log alone.
    var stopped = TextFocusWhy.Stopped.nothingStreams

    var running = false {
        didSet {
            guard running != oldValue else { return }
            if running { start() } else { stop() }
        }
    }

    /// A device asks for the kind of place too (TextPlacePolicy).
    var places = false {
        didSet {
            guard places != oldValue else { return }
            if places {
                let d = UserDefaults.standard
                tracker.lists = .init(off: Set(d.stringArray(forKey: TextPlacePolicy.Lists.offKey) ?? []),
                                      on: Set(d.stringArray(forKey: TextPlacePolicy.Lists.onKey) ?? []))
            }
            look()
        }
    }

    private var source: StreamSource = .none
    private var windowPID: pid_t?
    private var tracker = Tracker()
    private var clicks = TextFocusClicks<ObjectIdentifier>()
    private let reader = TextFocusReader()
    /// A look is out; another was asked for meanwhile. `epoch`: a look of another source's, or from before a stop, is not taken.
    private var looking = false, again = false
    private var epoch = 0
    private var activation: NSObjectProtocol?
    private var timer: DispatchSourceTimer?
    private var settle: DispatchSourceTimer?
    private var terminal: (pid: pid_t, is: Bool, bundle: String?)?
    private var loggedUntrusted = false
    /// TEST ONLY: a synthetic host's made-up fields, in place of this Mac's (TextFocusTestHook), and since when.
    private var test: TextFocusTestApp?
    private var testBegan = 0.0

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    init() {
        reader.onMoved = { [weak self] in Task { @MainActor in self?.look() } }
    }

    /// TEST ONLY.
    func use(_ app: TextFocusTestApp?) {
        test = app
        testBegan = Self.now
    }
    var isTest: Bool { test != nil }

    deinit {
        timer?.cancel()
        settle?.cancel()
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
    }

    func setSource(_ source: StreamSource, pid: pid_t?) {
        guard self.source != source || windowPID != pid else { return }
        self.source = source
        windowPID = pid
        // Forget what was found in the previous source, for a device that joins meanwhile too (devices already told keep
        // it until the new source's reading settles).
        forget()
        if running { look() }
    }

    /// A device's input as it goes to the Mac, `place` where it lands: a click is judged by the looks after it. `wanted`:
    /// the device wants to hear of it; one that does not still moves the cursor, a test host's made-up one as a real one.
    func input(_ event: InputEvent, at place: CGPoint, by device: ObjectIdentifier, wanted: Bool) {
        guard running, let click = clicks.took(event, at: place, by: device) else { return }
        test?.click(at: click, at: Self.now - testBegan)
        guard wanted else { return }
        tracker.clicked(at: click, by: device, at: Self.now)
        schedule()
    }

    func left(_ device: ObjectIdentifier) {
        clicks.left(device)
        tracker.left(device)
    }

    private func start() {
        activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in self?.look() }
        }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now(), repeating: .milliseconds(500), leeway: .milliseconds(50))
        t.setEventHandler { [weak self] in self?.look() }
        timer = t
        t.resume()
    }

    private func stop() {
        timer?.cancel(); timer = nil
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        activation = nil
        reader.queue.async { [reader] in reader.observe(nil) }
        clicks = TextFocusClicks()
        forget()
        onSend?(.state(TextFocus(editable: false)), TextFocusWhy(stopped: stopped)) // the network gate withholds this too while locked
    }

    private func forget() {
        settle?.cancel(); settle = nil
        tracker.reset()
        epoch += 1
        looking = false
        again = false
    }

    // MARK: A look

    private func look() {
        guard running else { return }
        guard !looking else { again = true; return }
        let now = Self.now, click = tracker.judging
        if let test {
            took(test.look(at: now - testBegan, click: click, places: places), app: 1, of: click, at: now)
            return
        }
        // A lock between the coordinator's calls: read nothing, and keep the timer, since an unlock
        // that settles back before lockChanged runs may never call textFocusFollow again.
        let app: pid_t
        switch mayRead() ? appToAsk() : .no(.locked) {
        case .app(let pid): app = pid
        case .no(let why): took(TextFocusLook(notAsked: why), app: nil, of: click, at: now); return
        }
        let ask = TextFocusReader.Ask(app: app, anyApp: source == .desktop, ownKey: NSApp?.keyWindow != nil,
                                      terminal: isTerminal(app), secureInput: IsSecureEventInputEnabled(), click: click,
                                      places: places, bundle: places ? terminal?.bundle : nil)
        looking = true
        let epoch = epoch
        reader.queue.async { [weak self, reader] in
            reader.observe(app)
            let look = reader.look(ask)
            Task { @MainActor [weak self] in
                guard let self, self.epoch == epoch else { return }
                self.looking = false
                // The app may have lost the foreground, or the Mac been locked, while an answer was waited for.
                if self.mayRead(), self.appToAsk() == .app(app) {
                    self.took(look, app: app, of: click, at: now)
                } else {
                    self.again = true
                }
                if self.again { self.again = false; self.look() }
            }
        }
    }

    private func took(_ look: TextFocusLook, app: pid_t?, of click: CGPoint?, at now: Double) {
        for s in tracker.took(look, app: app, of: click, at: now) { onSend?(s, tracker.why) }
        if let role = tracker.missed { HostLog.shared.append("Text focus: a tap on text that says it takes none (\(role))") }
        schedule()
    }

    /// The next look a click or the settling needs, before the timer's.
    private func schedule() {
        settle?.cancel(); settle = nil
        guard let next = tracker.next(at: Self.now) else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + max(0.001, next))
        t.setEventHandler { [weak self] in self?.look() }
        settle = t
        t.resume()
    }

    /// The app whose focus is the source's: the one in front for the Desktop, a window's owner while it is in front.
    /// None without the Accessibility permission.
    private func appToAsk() -> ToAsk {
        guard AXIsProcessTrusted() else {
            if !loggedUntrusted {
                HostLog.shared.append("Text focus: Accessibility is not allowed")
                loggedUntrusted = true
            }
            return .no(.noPermission)
        }
        let front = frontmostPID()
        switch source {
        case .none: return .no(.nothingStreams)
        case .desktop: return front.map { .app($0) } ?? .no(.noAppInFront)
        case .window:
            guard let windowPID else { return .no(.unknownApp) }
            return windowPID == front ? .app(windowPID) : .no(front == nil ? .noAppInFront : .anotherInFront)
        }
    }

    private enum ToAsk: Equatable {
        case app(pid_t), no(TextFocusWhy.NotAsked)
    }

    private func isTerminal(_ pid: pid_t) -> Bool {
        if let terminal, terminal.pid == pid { return terminal.is }
        let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        let now = id.map(TextFocusPolicy.terminals.contains) ?? false
        terminal = (pid, now, id)
        return now
    }

    // MARK: A checked correction (kind 56, CaretCheck)

    /// Whether what stands before the cursor ends with `after`, once the app had its time to take the keys sent before it:
    /// `.matches`, `.completed` or `.no`. Always answered, by the last look's time and a little, an app that hangs included.
    /// `blind`: a field that cannot be read is trusted, and a terminal is not read.
    func check(after: String, blind: Bool, _ done: @escaping (CaretCheck.Verdict) -> Void) {
        let began = Self.now
        var answered = false
        func answer(_ verdict: CaretCheck.Verdict) {
            guard !answered else { return }
            answered = true
            done(verdict)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(CaretCheck.hold - 0.02))
            answer(.no)
        }
        Task { @MainActor [weak self] in
            for (i, at) in CaretCheck.looks.enumerated() where !answered {
                let wait = began + at - Self.now
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard let self, !answered else { return answer(.no) }
                let verdict = CaretCheck.judge(await self.before(after.utf16.count, blind: blind), after: after, blind: blind,
                                               last: i == CaretCheck.looks.count - 1)
                if verdict != .wait { return answer(verdict) }
            }
        }
    }

    private func before(_ count: Int, blind: Bool) async -> CaretCheck.Read {
        if let test { return test.before(count, at: Self.now - testBegan) }
        // A window of Sill's own has the keyboard: nobody is asked, as in a look (OwnApp).
        guard running, mayRead(), case .app(let app) = appToAsk(), OwnApp.asksFocus(front: app, ownKey: NSApp?.keyWindow != nil) else { return .noAnswer }
        if isTerminal(app), blind { return .unreadable }
        let anyApp = source == .desktop, bundle = terminal?.bundle
        return await withCheckedContinuation { [reader] waiting in
            reader.queue.async { waiting.resume(returning: reader.before(count, app: app, anyApp: anyApp, bundle: bundle)) }
        }
    }

    /// TEST ONLY: text typed on a synthetic host, for its made-up fields.
    func typed(_ text: String) { test?.type(text, at: Self.now - testBegan) }
}
