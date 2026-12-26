import AppKit

// Stand-ins for what the guard and the menu name.
final class Stats {
    static let shared = Stats()
    var counts: [String: Int] = [:]
    func bump(_ key: String, by n: Int = 1) { counts[key, default: 0] += n }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var quits = 0, settings = 0
    @objc func showSettings(_ sender: Any?) { settings += 1 }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply { quits += 1; return .terminateCancel }
}
var printed: [String] = []
func print(_ line: String) { printed.append(line) }      // the guard's line, as Sill.app's print shadow keeps it

var checks = 0, failures = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if !ok { failures += 1; Swift.print("FAIL \(what)") }
}

@MainActor func runChecks() {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)            // never in front, no Dock icon, no window
    let delegate = AppDelegate()
    app.delegate = delegate
    app.mainMenu = MainMenu.make()

    /// A key event with `tag` as its source's userData, as InputInjector's source gives it (0: a person's keyboard).
    func key(_ code: CGKeyCode, tag: Int64, down: Bool = true, flags: CGEventFlags = .maskCommand) -> NSEvent {
        let source = CGEventSource(stateID: .privateState)!
        source.userData = tag
        let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)!
        event.flags = flags
        return NSEvent(cgEvent: event)!
    }
    /// Through this process's own queue, as a key that reached Sill comes: nothing is posted to the Mac.
    func arrives(_ event: NSEvent) {
        app.postEvent(event, atStart: false)
        while let next = app.nextEvent(matching: .any, until: Date(timeIntervalSinceNow: 0.02), inMode: .default, dequeue: true) { app.sendEvent(next) }
    }
    let device = DarkenPolicy.eventTag
    let q: CGKeyCode = 12, w: CGKeyCode = 13, m: CGKeyCode = 46, comma: CGKeyCode = 43

    // The fault, as it was: with nothing in between, a device's ⌘Q is Sill's own Quit and its ⌘, opens Settings.
    arrives(key(q, tag: device)); arrives(key(comma, tag: device))
    check(delegate.quits == 1, "without the guard a device's ⌘Q quits Sill (the fault this mends): \(delegate.quits)")
    check(delegate.settings == 1, "without the guard a device's ⌘, opens Settings: \(delegate.settings)")

    DeviceKeyGuard.start()
    DeviceKeyGuard.start()                          // once only: a second start adds no second look
    for code in [q, w, m, comma] {
        arrives(key(code, tag: device)); arrives(key(code, tag: device, down: false))
    }
    check(delegate.quits == 1, "a device's ⌘Q quits nothing: \(delegate.quits)")
    check(delegate.settings == 1, "a device's ⌘, opens nothing: \(delegate.settings)")
    check(Stats.shared.counts == [DeviceKeys.counter: 4], "each key down is counted once, no up: \(Stats.shared.counts)")
    check(printed == [DeviceKeys.Words.window], "said once in the log: \(printed)")

    // Every kind of key event a device's keys make: a look asked after the guard's sees none of them, and each of the Mac's own.
    var passed: [NSEvent.EventType] = []
    let look = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { passed.append($0.type); return nil }
    for tag in [device, 0] {
        passed = []
        arrives(key(0, tag: tag, flags: [])); arrives(key(0, tag: tag, down: false, flags: [])); arrives(key(55, tag: tag))
        check(passed == (tag == 0 ? [.keyDown, .keyUp, .flagsChanged] : []), "what passes the guard, tag \(tag): \(passed.map(\.rawValue))")
    }
    NSEvent.removeMonitor(look as Any)
    Stats.shared.counts = [DeviceKeys.counter: 4]

    // The Mac's own keyboard, and another app's posted key: as before.
    arrives(key(q, tag: 0)); check(delegate.quits == 2, "⌘Q at the Mac quits Sill: \(delegate.quits)")
    arrives(key(comma, tag: 0)); check(delegate.settings == 2, "⌘, at the Mac opens Settings: \(delegate.settings)")
    arrives(key(q, tag: 0x1234)); check(delegate.quits == 3, "another app's key is not a device's: \(delegate.quits)")
    check(Stats.shared.counts == [DeviceKeys.counter: 4] && printed.count == 1, "the Mac's own keys are neither counted nor said")

    // Rule 1 alone.
    check(DeviceKeys.turnsAway(userData: device), "the tag is a device's")
    check(!DeviceKeys.turnsAway(userData: 0) && !DeviceKeys.turnsAway(userData: device &+ 1), "no tag, or another, is not")

    // Rule 2: an open menu of Sill's own.
    check(DeviceKeys.trackingMode == RunLoop.Mode.eventTracking.rawValue, "AppKit's name of the mode")
    for (mode, takes) in [(RunLoop.Mode.default, false), (.eventTracking, true), (.modalPanel, false)] {
        var read: Bool?
        DispatchQueue.main.async { read = DeviceKeys.menuTakes(mode: RunLoop.main.currentMode?.rawValue, locked: false) }
        let end = Date(timeIntervalSinceNow: 2)
        while read == nil, Date() < end { RunLoop.main.run(mode: mode, before: Date(timeIntervalSinceNow: 0.05)) }
        check(read == takes, "a device's message handled in \(mode.rawValue): \(String(describing: read))")
    }
    check(!DeviceKeys.menuTakes(mode: nil, locked: false), "a host with no run loop has no menu")
    check(!DeviceKeys.menuTakes(mode: DeviceKeys.trackingMode, locked: true), "a locked Mac's keys are the lock screen's")
    let down = InputEvent.key(hidUsage: 0x14, down: true, modifiers: 0), up = InputEvent.key(hidUsage: 0x14, down: false, modifiers: 0)
    for held in [false, true] {
        check(DeviceKeys.holdsBack(down, menuTakes: true, upOfSomethingDown: held), "a key down is held back from the menu")
        check(DeviceKeys.holdsBack(.text("q"), menuTakes: true, upOfSomethingDown: held), "text is held back from the menu")
        for event in [down, up, .text("q")] {
            check(!DeviceKeys.holdsBack(event, menuTakes: false, upOfSomethingDown: held), "with no menu open everything goes: \(event)")
        }
    }
    check(!DeviceKeys.holdsBack(up, menuTakes: true, upOfSomethingDown: true), "the up of a key that is down goes")
    check(DeviceKeys.holdsBack(up, menuTakes: true, upOfSomethingDown: false), "the up of a key held back does not")
    for event in [InputEvent.pointer(.leftDown, x: 0.5, y: 0.5), .scroll(x: 0, y: 0, dx: 0, dy: 1), .specialKey(name: "play", modifiers: 0)] {
        check(!DeviceKeys.holdsBack(event, menuTakes: true, upOfSomethingDown: false), "not a key of the menu's: \(event)")
    }
    for line in [DeviceKeys.Words.window, DeviceKeys.Words.menu] {
        check(line.hasPrefix("Keys: a device typed while ") && line.contains("Sill takes no key from a device"), "the line says what and why: \(line)")
    }

    // Where the rule is used (the files as they stand under the root given).
    let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
    func source(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
    func inOrder(_ text: String, _ parts: [String]) -> Bool {
        var from = text.startIndex
        for part in parts {
            guard let r = text.range(of: part, range: from..<text.endIndex) else { return false }
            from = r.upperBound
        }
        return true
    }
    let injector = source("Sources/SillHost/InputInjector.swift")
    check(injector.contains("source?.userData = DarkenPolicy.eventTag"), "every event of a device's carries the tag")
    check(inOrder(injector, ["func apply(_ event: InputEvent", "if heldFromOwnMenu(event) { return }", "switch event {", "type(string, from: device)"]),
          "the injector asks before it posts a key or text")
    check(injector.contains("DeviceKeys.menuTakes(mode: RunLoop.main.currentMode?.rawValue, locked: lockReading?().locked == true)"),
          "it reads the main run loop and the lock")
    check(injector.contains("landing: ownMenuTakesKeys() ? .nowhere :"), "a held key does not repeat into the menu")
    check(inOrder(source("Sources/SillMenuBar/AppDelegate.swift"), ["func finishLaunching() {", "DeviceKeyGuard.start()", "model.start()"]),
          "Sill.app starts the guard before the host")
    check(source("Sources/SillHost/TextFocusReader.swift").contains("owner != getpid() else { return look }"),
          "a field of Sill's own brings up no device's keyboard")

    Swift.print(failures == 0 ? "ALL PASS (\(checks) checks)" : "\(failures) of \(checks) checks failed")
    exit(failures == 0 ? 0 : 1)
}
MainActor.assumeIsolated { runChecks() }
