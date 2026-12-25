// TEST ONLY (Tests/touchprobe/README.md): Sill Touch Probe, a tiny Mac app that finds out whether macOS takes a
// virtual HID touchscreen as a real one. Never part of Sill.app, never shipped.
//
//   TouchProbe                       the window alone: logs whatever reaches it (touch it over Sidecar for a baseline)
//   TouchProbe --send [options]      the trials: one virtual device at a time plays a tap, a drag and a pinch
//   TouchProbe --list-displays       the displays and their IDs, then quits
//
// Options for --send (run.sh trials passes them on):
//   --kinds touchscreen,touchscreen-plain,touchscreen-unlabelled,pen,touchpad   which devices, in order (default: the
//                                    touchscreen, then touchscreen-plain only where that got no real touches)
//   --displays main,second,virtual,ID,…   which display each device is meant for: the main one, the first other one,
//                                    Sill's own (its Virtual Desktop, while a stream uses it), or a CGDirectDisplayID
//                                    (default: main,second,virtual; one that is not there is skipped)
//   --steps tap,drag,pinch,corners,cancel   (default: all of them)
//   --lock                           instead of the trials: what a touchscreen's touches do while this Mac is locked
//   --settle S                       seconds between making a device and its first report (default 1.5)
//   --out DIR                        where report.txt, events.log and summary.json go
import AppKit
import Foundation

struct ProbeConfig {
    var send = false
    var listDisplays = false
    var kinds: [ProbeKind] = [.touchscreen, .touchscreenPlain]
    /// touchscreen-plain runs only where the touchscreen got no real touches, unless --kinds named it.
    var kindsAsked = false
    var lock = false
    var displays: [String] = ["main", "second", "virtual"]
    var steps: [ProbeStep] = ProbeStep.allCases
    var settle = 1.5
    var out: String?
    var problems: [String] = []

    init(_ args: [String]) {
        var i = 0
        func value() -> String? { i += 1; return i < args.count ? args[i] : nil }
        while i < args.count {
            switch args[i] {
            case "--send": send = true
            case "--lock": lock = true
            case "--list-displays": listDisplays = true
            case "--kinds":
                let names = (value() ?? "").split(separator: ",").map(String.init)
                kinds = names.compactMap(ProbeKind.init(rawValue:))
                kindsAsked = true
                if kinds.count != names.count { problems.append("--kinds takes \(ProbeKind.allCases.map(\.rawValue).joined(separator: ","))") }
            case "--displays": displays = (value() ?? "").split(separator: ",").map(String.init)
            case "--steps":
                let names = (value() ?? "").split(separator: ",").map(String.init)
                steps = names.compactMap(ProbeStep.init(rawValue:))
                if steps.count != names.count { problems.append("--steps takes tap,drag,pinch,corners,cancel") }
            case "--settle": settle = Double(value() ?? "") ?? settle
            case "--out": out = value()
            // LaunchServices may add its own (-NSDocumentRevisionsDebugMode, -psn_…): ignored.
            case let a where a.hasPrefix("-psn_") || a.hasPrefix("-NS") || a.hasPrefix("-Apple"): _ = a.hasPrefix("-psn_") ? nil : value()
            default: problems.append("unknown argument \(args[i])")
            }
            i += 1
        }
    }
}

struct TrialResult {
    var index: Int
    var kind: ProbeKind
    var displayLabel: String
    var displayID: CGDirectDisplayID
    var created: Bool
    var why: String
    var registry: [String] = []
    var registryAfter: [String] = []
    var touchWhile: [String] = []
    var steps: [StepSummary] = []
    var reportsSent = 0
    var reportErrors: [String] = []
    var verdict: Verdict { created ? ProbeReport.trialVerdict(steps) : .nothing }
    /// Every placed event of a played step on the display it was meant for.
    var onTarget: Bool { steps.filter(\.played).allSatisfy { $0.displays.isEmpty || $0.displays == [displayID] } }
}

@MainActor
final class ProbeApp: NSObject, NSApplicationDelegate {
    let config: ProbeConfig
    var windows: [ProbeWindow] = []
    var results: [TrialResult] = []
    var lockLines: [String] = []
    var aborted = false
    var finished = false
    let startDate = Date()
    var permissionsBefore = ""
    var screensBefore: [String] = []
    var monitors: [Any] = []
    var redraw: Timer?
    var dirty = false
    var signalSources: [DispatchSourceSignal] = []

    init(config: ProbeConfig) { self.config = config }

    func applicationDidFinishLaunching(_ notification: Notification) {
        permissionsBefore = ProbePermissions.snapshot()
        screensBefore = NSScreen.screens.map(Geo.describe)
        installMonitors()
        ProbeLog.shared.onChange = { [weak self] in self?.dirty = true }
        redraw = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.dirty else { return }
                self.dirty = false
                for w in self.windows { w.contentView?.needsDisplay = true }
            }
        }
        for sig in [SIGINT, SIGTERM] {
            signal(sig, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            s.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.stop("stopped by a signal") } }
            s.resume(); signalSources.append(s)
        }
        ProbeLog.shared.note("probe: \(ProcessInfo.processInfo.operatingSystemVersionString); NSIsTouchNative \(Self.touchNative); entitlement \(ProbeEntitlement.present() ? "present" : "absent")")
        for s in screensBefore { ProbeLog.shared.note(s) }
        if !config.problems.isEmpty {
            for p in config.problems { ProbeLog.shared.note("argument: \(p)") }
        }
        NSApp.activate(ignoringOtherApps: true)
        if config.send {
            Task { @MainActor in if self.config.lock { await self.runLockTrial() } else { await self.runTrials() } }
        } else {
            openWindowAlone()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        if !finished { writeReport(note: config.send ? "the run ended before its last trial" : nil) }
    }

    static var touchNative: String {
        (Bundle.main.object(forInfoDictionaryKey: "NSIsTouchNative") as? Bool) == true ? "YES" : "NO"
    }

    func stop(_ why: String) {
        guard !aborted else { return }
        aborted = true
        ProbeLog.shared.note("probe: \(why)")
        if !config.send { writeReport(note: nil); finished = true; NSApp.terminate(nil) }
    }

    // MARK: Listening

    func installMonitors() {
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .any) { e in
            MainActor.assumeIsolated {
                var r = ProbeEvent(t: e.timestamp, source: .local, kind: "event", type: Int(e.type.rawValue))
                if e.type == .directTouch { r.kind = "touch.directTouchEvent"; r.touchType = "direct" }
                ProbeLog.shared.add(r)
            }
            return e
        } as Any)
        let pointer: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp,
            .rightMouseDragged, .otherMouseDown, .otherMouseUp, .otherMouseDragged, .mouseMoved, .scrollWheel, .magnify,
            .rotate, .swipe, .smartMagnify, .gesture, .beginGesture, .endGesture, .tabletPoint, .tabletProximity, .pressure,
            .directTouch]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: pointer, handler: { e in
            MainActor.assumeIsolated { Record.pointEvent(e, kind: Self.kindName(e), source: .global) }
        }) { monitors.append(m) }
    }

    static func kindName(_ e: NSEvent) -> String {
        switch e.type {
        case .leftMouseDown: return "mouse.down"
        case .leftMouseUp: return "mouse.up"
        case .leftMouseDragged: return "mouse.dragged"
        case .mouseMoved: return "mouse.moved"
        case .rightMouseDown: return "right.down"
        case .rightMouseUp: return "right.up"
        case .rightMouseDragged: return "right.dragged"
        case .otherMouseDown: return "other.down"
        case .otherMouseUp: return "other.up"
        case .otherMouseDragged: return "other.dragged"
        case .scrollWheel: return "scroll"
        case .magnify: return "magnify"
        case .rotate: return "rotate"
        case .tabletPoint: return "tablet.point"
        case .tabletProximity: return "tablet.proximity"
        case .directTouch: return "touch.directTouchEvent"
        default: return "event.\(e.type.rawValue)"
        }
    }

    // MARK: Windows

    func makeWindow(frame: NSRect, borderless: Bool, target: Bool) -> ProbeWindow {
        let w = ProbeWindow(contentRect: frame, styleMask: borderless ? [.borderless] : [.titled, .closable, .resizable, .miniaturizable],
                            backing: .buffered, defer: false)
        w.setFrame(frame, display: false)
        w.title = "Sill Touch Probe"
        w.isReleasedWhenClosed = false
        let v = ProbeView(frame: NSRect(origin: .zero, size: frame.size))
        v.isTarget = target
        v.autoresizingMask = [.width, .height]
        v.onEscape = { [weak self] in self?.stop("Esc pressed") }
        w.contentView = v
        if borderless { w.level = .floating }
        w.acceptsMouseMovedEvents = true
        return w
    }

    func openWindowAlone() {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let f = screen.visibleFrame
        let size = NSSize(width: min(1000, f.width * 0.8), height: min(700, f.height * 0.8))
        let w = makeWindow(frame: NSRect(x: f.midX - size.width / 2, y: f.midY - size.height / 2, width: size.width, height: size.height),
                           borderless: false, target: true)
        windows = [w]
        ProbeLog.shared.status = "Listening. Touch, click or draw here; close the window to write the report."
        w.makeKeyAndOrderFront(nil)
        w.makeFirstResponder(w.contentView)
    }

    /// One window over each display's visible frame: the target's shows the log, every other one catches what lands
    /// there instead of another app.
    func cover(target: CGDirectDisplayID) -> ProbeWindow? {
        for w in windows { w.orderOut(nil) }
        windows = []
        var targetWindow: ProbeWindow?
        for screen in NSScreen.screens {
            let isTarget = Geo.displayID(screen) == target
            let w = makeWindow(frame: screen.visibleFrame, borderless: true, target: isTarget)
            windows.append(w)
            w.orderFrontRegardless()
            if isTarget { targetWindow = w }
        }
        NSApp.activate(ignoringOtherApps: true)
        targetWindow?.makeKeyAndOrderFront(nil)
        targetWindow?.makeFirstResponder(targetWindow?.contentView)
        return targetWindow
    }

    // MARK: Trials

    /// The vendor number of every virtual display Sill makes (VirtualDisplay.swift).
    static let sillVendor: UInt32 = 0x5111

    func resolveDisplays() -> [(label: String, id: CGDirectDisplayID)] {
        var out: [(label: String, id: CGDirectDisplayID)] = []
        let main = CGMainDisplayID()
        for d in config.displays {
            switch d {
            case "main": out.append(("the main display (\(main))", main))
            case "second":
                if let other = NSScreen.screens.map(Geo.displayID).first(where: { $0 != main }) {
                    out.append(("a second display (\(other))", other))
                } else {
                    ProbeLog.shared.note("probe: no second display, so its trials are skipped")
                }
            case "virtual":
                // Sill's own displays carry its vendor number (SillDisplayRole); the Virtual Desktop is one of them.
                let mine = NSScreen.screens.map(Geo.displayID).filter { CGDisplayVendorNumber($0) == Self.sillVendor }
                if mine.isEmpty { ProbeLog.shared.note("probe: no display of Sill's now, so the Virtual Desktop's trials are skipped (stream to the Virtual Desktop first)") }
                for id in mine where id != main { out.removeAll { $0.id == id }; out.append(("Sill's display (\(id))", id)) }
            default:
                if let id = UInt32(d), Geo.screen(for: id) != nil { out.append(("display \(id)", id)) }
                else { ProbeLog.shared.note("probe: no display with ID \(d) has a screen now, so its trials are skipped") }
            }
        }
        return out
    }

    func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
    }

    func runTrials() async {
        guard #available(macOS 15, *) else {
            ProbeLog.shared.note("probe: CoreHID's HIDVirtualDevice needs macOS 15")
            finish(); return
        }
        let displays = resolveDisplays()
        let total = displays.count * config.kinds.count
        var index = 0
        for (label, id) in displays {
            for kind in config.kinds {
                if aborted { break }
                index += 1
                if kind == .touchscreenPlain, !config.kindsAsked,
                   results.contains(where: { $0.displayID == id && $0.kind == .touchscreen && $0.verdict == .realTouches }) { continue }
                await runTrial(index: index, of: total, kind: kind, label: label, display: id)
            }
        }
        finish()
    }

    @available(macOS 15, *)
    func runTrial(index: Int, of total: Int, kind: ProbeKind, label: String, display: CGDirectDisplayID) async {
        let log = ProbeLog.shared
        log.status = "Trial \(index) of \(total): \(kind.rawValue) for \(label)"
        log.note("trial \(index): \(kind.rawValue) for \(label)")
        log.liveTouches = [:]
        guard let target = cover(target: display), let view = target.contentView else {
            results.append(TrialResult(index: index, kind: kind, displayLabel: label, displayID: display, created: false,
                                       why: "no screen for display \(display)"))
            return
        }
        await sleep(0.8)
        let mm = CGDisplayScreenSize(display)
        let bounds = CGDisplayBounds(display)
        let (made, why) = await ProbeDevice.make(kind, display: display, widthMM: Double(mm.width), heightMM: Double(mm.height), trial: index) { line in
            DispatchQueue.main.async { MainActor.assumeIsolated { ProbeLog.shared.note(line) } }
        }
        log.note("trial \(index): device \(why)")
        var result = TrialResult(index: index, kind: kind, displayLabel: label, displayID: display, created: made != nil, why: why)
        guard let device = made else { results.append(result); return }
        await sleep(config.settle)
        result.registry = ProbeDevice.registry(serial: device.serial)
        for line in result.registry { log.note("registry: \(line)") }
        result.touchWhile = NSScreen.screens.map { "display \(Geo.displayID($0)): touch \(Geo.touchWords($0))" }

        let started = ProcessInfo.processInfo.systemUptime
        for step in config.steps {
            if aborted { break }
            // The window's content in Quartz's global space, read again before each step in case it moved.
            let window = Geo.quartzRect(target.convertToScreen(view.frame))
            let aim = ProbeScript.globalPoint(x: ProbeScript.aim(step).x, y: ProbeScript.aim(step).y, window: window)
            let before = Geo.pointer()
            guard let frames = ProbeScript.frames(step, maxContacts: kind.maxContacts) else {
                result.steps.append(StepSummary(step: step, played: false))
                continue
            }
            log.status = "Trial \(index) of \(total): \(kind.rawValue) for \(label): \(step.words)"
            let t0 = ProcessInfo.processInfo.systemUptime
            var down: [Contact] = []
            for frame in frames {
                if aborted {
                    // Stopped with a finger down: it lifts before the device goes.
                    let up = down.map { c in var c = c; c.touching = false; return c }
                    if !up.isEmpty { await device.send(Digitizer.report(kind.descriptorKind, contacts: up, scanTime: 0)) }
                    break
                }
                let wait = t0 + frame.t - ProcessInfo.processInfo.systemUptime
                if wait > 0 { await sleep(wait) }
                let contacts = frame.contacts.map { c -> Contact in
                    var d = c
                    let f = ProbeScript.displayFraction(x: c.x, y: c.y, window: window, display: bounds)
                    d.x = f.x; d.y = f.y
                    return d
                }
                let scan = Int((ProcessInfo.processInfo.systemUptime - started) * 10_000)
                await device.send(Digitizer.report(kind.descriptorKind, contacts: contacts, scanTime: scan))
                down = contacts.filter(\.touching)
            }
            let t1 = ProcessInfo.processInfo.systemUptime
            await sleep(ProbeScript.gap)
            let after = Geo.pointer()
            var played = PlayedStep(step: step, start: t0, end: t1, aimX: Double(aim.x), aimY: Double(aim.y), played: true,
                                    pointerBefore: (Double(before.x), Double(before.y)), pointerAfter: (Double(after.x), Double(after.y)))
            if step == .corners {
                played.corners = ProbeScript.cornerAims.map { let p = ProbeScript.globalPoint(x: $0.x, y: $0.y, window: window); return (Double(p.x), Double(p.y)) }
                played.origin = (Double(bounds.minX), Double(bounds.minY))
            }
            let summary = ProbeReport.summarize(played, events: log.events)
            log.note("trial \(index): " + ProbeReport.stepLine(summary).trimmingCharacters(in: .whitespaces))
            result.steps.append(summary)
        }
        result.reportsSent = device.sent
        result.reportErrors = device.reportErrors
        device.remove()
        await sleep(0.7)
        result.registryAfter = ProbeDevice.registry(serial: device.serial)
        log.note("trial \(index): device removed; registry now: \(result.registryAfter.first ?? "")")
        results.append(result)
    }

    // MARK: The lock screen

    /// Whether this Mac's screen is locked, from the session's own dictionary (read only).
    static func locked() -> Bool {
        guard let d = CGSessionCopyCurrentDictionary() as? [String: Any], let v = d["CGSSessionScreenIsLocked"] else { return false }
        return (v as? NSNumber)?.boolValue ?? true
    }

    /// Seconds since anything reached macOS's input system from hardware: a touch it took sets it back to 0.
    static func idle() -> Double {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Where the lock trial taps: a quarter across, a bit below the middle, where the lock screen has only its picture.
    static let lockAim = (x: 0.25, y: 0.55)

    /// What a touchscreen's touches do while this Mac is locked (Noah's condition for the default, 2026-12-25). It taps
    /// an empty part of the lock screen's picture and watches; it types nothing and aims at no control. Two devices:
    /// one made before the lock and kept through it, one made while locked. The person watches the screen meanwhile,
    /// since the lock screen's own reaction is something no app can read; run.sh asks for it afterwards.
    func runLockTrial() async {
        guard #available(macOS 15, *) else { finish(); return }
        let log = ProbeLog.shared
        func say(_ s: String) { log.note("lock: " + s); lockLines.append(s) }
        let main = CGMainDisplayID()
        guard cover(target: main) != nil else { say("no screen"); finish(); return }
        let mm = CGDisplayScreenSize(main)
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "the lock screen trial")
        defer { ProcessInfo.processInfo.endActivity(activity) }

        func make(_ trial: Int) async -> ProbeDevice? {
            let (d, why) = await ProbeDevice.make(.touchscreen, display: main, widthMM: Double(mm.width), heightMM: Double(mm.height), trial: trial) { line in
                DispatchQueue.main.async { MainActor.assumeIsolated { ProbeLog.shared.note(line) } }
            }
            say("touchscreen \(trial) " + (d == nil ? "NOT MADE: " : "") + why)
            await sleep(config.settle)
            return d
        }
        func taps(_ device: ProbeDevice, _ name: String) async {
            for k in 1...3 {
                let count = log.events.count
                let c = Contact(id: 20 + k, touching: true, x: Self.lockAim.x, y: Self.lockAim.y)
                var up = c; up.touching = false
                let state = Self.locked() ? "locked" : "unlocked"
                let before = Self.idle()
                for (i, contacts) in ([[Contact]](repeating: [c], count: 10) + [[up], []]).enumerated() {
                    await device.send(Digitizer.report(.touchscreen, contacts: contacts, scanTime: i * 80))
                    await sleep(ProbeScript.interval)
                }
                await sleep(0.15)
                let after = Self.idle()
                await sleep(1.2)
                let mine = log.events[count...].filter { $0.touchType == "direct" }.count
                say("\(name), tap \(k) (\(state)): macOS's input clock \(String(format: "%.1f s before, %.1f s after", before, after))"
                    + (after < 0.6 && before > 0.9 ? " (it took the touch)" : "") + "; \(mine) touch updates in the probe's own window; \(device.sent) reports sent so far"
                    + (device.reportErrors.isEmpty ? "" : "; errors: " + device.reportErrors.joined(separator: "; ")))
            }
        }
        func gone(_ device: ProbeDevice) async {
            device.remove()
            await sleep(0.7)
            say("removed: " + (ProbeDevice.registry(serial: device.serial).first ?? ""))
        }

        log.status = "Wait: three taps with the Mac unlocked first."
        guard let first = await make(1) else { finish(); return }
        await sleep(1)
        await taps(first, "before the lock")
        log.status = "NOW LOCK THIS MAC (Control-Command-Q). Do not touch it. Watch the lock screen for 25 seconds, then unlock."
        let asked = ProcessInfo.processInfo.systemUptime
        while !Self.locked(), !aborted, ProcessInfo.processInfo.systemUptime - asked < 120 { await sleep(0.2) }
        guard Self.locked(), !aborted else { say("this Mac was not locked within two minutes: nothing learned about the lock screen"); await gone(first); finish(); return }
        say("this Mac is locked")
        await sleep(4)
        await taps(first, "made before the lock")
        await gone(first)
        if Self.locked(), let second = await make(2) {
            await taps(second, "made while locked")
            await gone(second)
        }
        say(Self.locked() ? "still locked at the end of the taps" : "UNLOCKED before the taps ended (by you, or run again if you did nothing)")
        let done = ProcessInfo.processInfo.systemUptime
        while Self.locked(), !aborted, ProcessInfo.processInfo.systemUptime - done < 300 { await sleep(0.5) }
        finish()
    }

    func finish() {
        guard !finished else { return }
        finished = true
        for w in windows { w.orderOut(nil) }
        writeReport(note: aborted ? "stopped early" : nil)
        NSApp.terminate(nil)
    }

    // MARK: The report

    func outputFolder() -> URL {
        if let o = config.out { return URL(fileURLWithPath: o, isDirectory: true) }
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/SillTouchProbe/\(f.string(from: startDate))", isDirectory: true)
    }

    func writeReport(note: String?) {
        let dir = outputFolder()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let log = ProbeLog.shared
        var r: [String] = []
        let stamp = ISO8601DateFormatter().string(from: startDate)
        r.append("Sill Touch Probe report, \(stamp)")
        r.append("macOS \(ProcessInfo.processInfo.operatingSystemVersionString). Mode: \(config.send ? "trials (--send)" : "window alone").")
        r.append("This probe: NSIsTouchNative \(Self.touchNative); HID Virtual Device entitlement \(ProbeEntitlement.present() ? "present" : "ABSENT").")
        let sel = NSSelectorFromString("disablesDirectTouchSystemGestures")
        r.append("NSWindow.disablesDirectTouchSystemGestures (macOS 27.3): \(NSWindow.instancesRespond(to: sel) ? "present on this macOS" : "absent on this macOS") (read only, never set).")
        if let note { r.append("Note: \(note).") }
        r.append("")
        r.append("Permissions before: \(permissionsBefore)")
        let permissionsAfter = ProbePermissions.snapshot()
        r.append("Permissions after:  \(permissionsAfter)")
        r.append(permissionsAfter == permissionsBefore
                 ? "No permission changed while the probe ran. The probe cannot see a prompt itself: say in the table whether one came up."
                 : "A PERMISSION CHANGED while the probe ran (see above): macOS asked, and it was answered.")
        r.append("")
        r.append("Displays when it started:")
        for s in screensBefore { r.append("  " + s) }
        if config.lock {
            r.append("")
            r.append("The lock screen trial:")
            for l in lockLines { r.append("  " + l) }
        } else if config.send {
            for t in results {
                r.append("")
                r.append("Trial \(t.index): \(t.kind.rawValue) for \(t.displayLabel)")
                r.append("  device: \(t.created ? "made" : "NOT MADE"): \(t.why)")
                if t.created {
                    r.append("  reports sent: \(t.reportsSent)" + (t.reportErrors.isEmpty ? "" : "; errors: " + t.reportErrors.joined(separator: "; ")))
                    r.append("  what macOS attached to it (I/O Registry):")
                    for line in t.registry { r.append("    " + line) }
                    r.append("  displays' touch while it existed: " + t.touchWhile.joined(separator: "; "))
                    for s in t.steps { r.append(ProbeReport.stepLine(s)) }
                    r.append("  verdict: \(t.verdict.rawValue): \(t.verdict.words).")
                    r.append("  on the display it was meant for: \(t.onTarget ? "yes" : "NO")")
                    r.append("  after removing it, the registry: \(t.registryAfter.first ?? "")")
                }
            }
            r.append("")
            r.append("What it means for Sill:")
            let screens = results.filter { $0.kind == .touchscreen || $0.kind == .touchscreenPlain }
                .map { (display: "\($0.displayLabel) as \($0.kind.rawValue)", created: $0.created, verdict: $0.verdict, onTarget: $0.onTarget) }
            for line in ProbeReport.meaning(touchscreenTrials: screens) { r.append("  " + line) }
            for t in results where t.kind == .pen || t.kind == .touchpad {
                r.append("  For comparison, the \(t.kind.rawValue) for \(t.displayLabel): \(t.created ? t.verdict.rawValue : "not made").")
            }
        } else {
            let all = log.events.filter { $0.source != .local }
            let direct = all.filter { $0.touchType == "direct" }.count
            let indirect = all.filter { $0.touchType == "indirect" }.count
            let fromTouch = all.filter { $0.subtype == 3 }.count
            r.append("")
            r.append("What reached the window: \(direct) direct touch updates, \(indirect) indirect touch updates, \(fromTouch) mouse events marked touch, \(all.count) events in all (events.log has each).")
        }
        r.append("")
        r.append("System log: run.sh adds it below when it ran the probe.")
        let text = r.joined(separator: "\n") + "\n"
        try? text.write(to: dir.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        try? (log.lines.joined(separator: "\n") + "\n").write(to: dir.appendingPathComponent("events.log"), atomically: true, encoding: .utf8)
        let json: [String: Any] = [
            "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
            "touchNative": Self.touchNative == "YES",
            "lock": lockLines,
            "entitlement": ProbeEntitlement.present(),
            "permissionsBefore": permissionsBefore, "permissionsAfter": permissionsAfter,
            "trials": results.map { t -> [String: Any] in
                ["kind": t.kind.rawValue, "display": t.displayLabel, "displayID": t.displayID, "created": t.created, "why": t.why,
                 "verdict": t.verdict.rawValue, "onTarget": t.onTarget, "registry": t.registry,
                 "steps": t.steps.map { s -> [String: Any] in
                     ["step": s.step.rawValue, "verdict": s.verdict.rawValue, "direct": s.directTouches, "indirect": s.indirectTouches,
                      "mouse": s.mouse, "mouseFromTouch": s.mouseFromTouch, "scrolls": s.scrolls, "magnify": s.magnify,
                      "rotate": s.rotate, "tablet": s.tablet, "outside": s.outsideWindows, "displays": s.displays,
                      "cancelled": s.cancelledTouches,
                      "landing": s.landing.map { [$0.scaleX, $0.scaleY, $0.offsetX, $0.offsetY, Double($0.points)] } ?? [],
                      "recognizers": s.recognizers, "pointerMoved": s.pointerMoved, "nearestMiss": s.nearestMiss ?? -1]
                 }]
            },
        ]
        if let data = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: dir.appendingPathComponent("summary.json"))
        }
        FileHandle.standardError.write(Data("Sill Touch Probe: report in \(dir.path)\n".utf8))
    }
}

// MARK: - Start

let config = ProbeConfig(Array(CommandLine.arguments.dropFirst()))
if config.listDisplays {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &count)
    for id in ids.prefix(Int(count)) {
        let b = CGDisplayBounds(id), mm = CGDisplayScreenSize(id)
        print(String(format: "%u%@: %.0f x %.0f pt at %.0f,%.0f, %.0f x %.0f mm, vendor %u model %u",
                     id, CGDisplayIsMain(id) != 0 ? " (main)" : "", b.width, b.height, b.minX, b.minY, mm.width, mm.height,
                     CGDisplayVendorNumber(id), CGDisplayModelNumber(id)))
    }
    exit(0)
}
// The process's first thread is the main thread, where AppKit runs.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = ProbeApp(config: config)
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    // The one menu: Quit (⌘Q), which writes the report and, in trials, drops the device as the process ends.
    let menu = NSMenu(), appItem = NSMenuItem()
    menu.addItem(appItem)
    appItem.submenu = NSMenu()
    appItem.submenu?.addItem(withTitle: "Quit Sill Touch Probe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    app.mainMenu = menu
    withExtendedLifetime(delegate) { app.run() }
}
