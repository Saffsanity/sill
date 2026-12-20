// TEST ONLY (Tests/touchprobe/README.md): Sill Touch Probe, a tiny Mac app that finds out whether macOS takes a
// virtual HID touchscreen as a real one. Never part of Sill.app, never shipped.
//
//   TouchProbe                       the window alone: logs whatever reaches it (touch it over Sidecar for a baseline)
//   TouchProbe --send [options]      the trials: one virtual device at a time plays a tap, a drag and a pinch
//   TouchProbe --list-displays       the displays and their IDs, then quits
//
// Options for --send (run.sh trials passes them on):
//   --kinds touchscreen,touchscreen-builtin,pen,touchpad   which devices, in order (default: all four)
//   --displays main,second,ID,…      which display each device is meant for: the main one, the first other one,
//                                    or a CGDirectDisplayID (Sill's Virtual Desktop: run.sh displays lists it)
//                                    (default: main,second; second is skipped when there is none)
//   --steps tap,drag,pinch           (default: all three)
//   --settle S                       seconds between making a device and its first report (default 1.5)
//   --out DIR                        where report.txt, events.log and summary.json go
import AppKit
import Foundation

struct ProbeConfig {
    var send = false
    var listDisplays = false
    var kinds: [ProbeKind] = ProbeKind.allCases
    var displays: [String] = ["main", "second"]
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
            case "--list-displays": listDisplays = true
            case "--kinds":
                let names = (value() ?? "").split(separator: ",").map(String.init)
                kinds = names.compactMap(ProbeKind.init(rawValue:))
                if kinds.count != names.count { problems.append("--kinds takes \(ProbeKind.allCases.map(\.rawValue).joined(separator: ","))") }
            case "--displays": displays = (value() ?? "").split(separator: ",").map(String.init)
            case "--steps":
                let names = (value() ?? "").split(separator: ",").map(String.init)
                steps = names.compactMap(ProbeStep.init(rawValue:))
                if steps.count != names.count { problems.append("--steps takes tap,drag,pinch") }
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
            Task { @MainActor in await self.runTrials() }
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
        let (made, why) = await ProbeDevice.make(kind, widthMM: Double(mm.width), heightMM: Double(mm.height), trial: index) { line in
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
            for frame in frames {
                if aborted { break }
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
            }
            let t1 = ProcessInfo.processInfo.systemUptime
            await sleep(ProbeScript.gap)
            let after = Geo.pointer()
            let played = PlayedStep(step: step, start: t0, end: t1, aimX: Double(aim.x), aimY: Double(aim.y), played: true,
                                    pointerBefore: (Double(before.x), Double(before.y)), pointerAfter: (Double(after.x), Double(after.y)))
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
        if config.send {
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
            r.append("What it means for Sill (docs/native-touch-plan.md, route B):")
            let screens = results.filter { $0.kind == .touchscreen || $0.kind == .touchscreenBuiltIn }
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
            "entitlement": ProbeEntitlement.present(),
            "permissionsBefore": permissionsBefore, "permissionsAfter": permissionsAfter,
            "trials": results.map { t -> [String: Any] in
                ["kind": t.kind.rawValue, "display": t.displayLabel, "displayID": t.displayID, "created": t.created, "why": t.why,
                 "verdict": t.verdict.rawValue, "onTarget": t.onTarget, "registry": t.registry,
                 "steps": t.steps.map { s -> [String: Any] in
                     ["step": s.step.rawValue, "verdict": s.verdict.rawValue, "direct": s.directTouches, "indirect": s.indirectTouches,
                      "mouse": s.mouse, "mouseFromTouch": s.mouseFromTouch, "scrolls": s.scrolls, "magnify": s.magnify,
                      "rotate": s.rotate, "tablet": s.tablet, "outside": s.outsideWindows, "displays": s.displays,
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
