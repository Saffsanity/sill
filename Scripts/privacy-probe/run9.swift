import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Darwin

// TEST ONLY. Run 9's probe (PR #459, the darkening's known defects 4 and 5), for Noah to run himself in Terminal.app
// (Scripts/privacy-probe/run9.sh): two answers only a real Mac gives. Never run by an agent.
//   run9 keys SECONDS   nothing goes dark: a window with a field and a password field. Every tenth of a second it reads
//                       the window server's count of key downs (CGEventSourceCounterForEventType, the HID system's state,
//                       as Sill's DarkenPolicy.hiddenKey does) and whether secure input is on (IsSecureEventInputEnabled),
//                       and says how far the count rose while each field had the keyboard; at its end it posts five key
//                       presses of its own into its first field (a source of the HID system's state carrying Sill's tag,
//                       as Sill's InputInjector posts) and says whether the count counted them too.
//   run9 plug SECONDS   the black windows (Sill's recipe: opaque, borderless, at level 1501, ignoring the mouse) on every
//                       screen for SECONDS (40 at most); a screen plugged in meanwhile gets its own at the reconfiguration
//                       callback, and the probe says how long after the callback it was made and listed on screen.
// It prints no key or character, only counts and times; the black windows go with the process whatever happens.

setvbuf(stdout, nil, _IOLBF, 0)
let tag: Int64 = 0x5349_4C4C_5052_5631          // DarkenPolicy.eventTag
let argv = Array(CommandLine.arguments.dropFirst())
let command = argv.first ?? ""
let seconds = min(40, max(5, Double(argv.dropFirst().first ?? "30") ?? 30))
let start = Date()
func now() -> Double { Date().timeIntervalSince(start) }
func say(_ s: String) { print(String(format: "%6.2f s  ", now()) + s) }

// The deadline: the process ends itself whatever the main thread does, and its windows with it.
let deadline = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "run9.deadline"))
deadline.schedule(deadline: .now() + seconds + 0.5)
deadline.setEventHandler { print("deadline: the probe ends itself"); fflush(stdout); _exit(3) }
deadline.resume()

let app = NSApplication.shared
app.setActivationPolicy(command == "keys" ? .regular : .accessory)

func keyCount() -> UInt32 { CGEventSource.counterForEventType(.hidSystemState, eventType: .keyDown) }

// MARK: keys

final class KeysProbe: NSObject, NSWindowDelegate {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 230), styleMask: [.titled], backing: .buffered, defer: false)
    let plain = NSTextField(frame: NSRect(x: 20, y: 120, width: 480, height: 24))
    let secret = NSSecureTextField(frame: NSRect(x: 20, y: 80, width: 480, height: 24))
    var last = keyCount()
    var rosePlain: UInt32 = 0, roseSecret: UInt32 = 0, roseOther: UInt32 = 0, secureSeen = false

    func run() {
        window.title = "Sill run 9 probe: keys"
        let label = NSTextField(wrappingLabelWithString: "1. Click the first field and type five letters.\n2. Click the password field and type five letters.\n3. Then wait: the probe types five letters into the first field itself.")
        label.frame = NSRect(x: 20, y: 150, width: 480, height: 70)
        for v in [label, plain, secret] { window.contentView?.addSubview(v) }
        plain.placeholderString = "Five letters here"
        secret.placeholderString = "Five letters here (a password field)"
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in self.look() }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds - 6) { self.post() }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds - 1) { self.report(); exit(0) }
        say("keys: the window is up; follow its three lines")
    }

    func look() {
        let c = keyCount(), rose = c &- last
        last = c
        let secure = IsSecureEventInputEnabled()
        if secure && !secureSeen { secureSeen = true; say("secure input is on (the password field has the keyboard)") }
        guard rose > 0 else { return }
        let editing = window.firstResponder as? NSView
        if secure || editing.map({ $0 === secret || $0.isDescendant(of: secret) }) == true {
            roseSecret &+= rose; say("the count rose \(rose) (the password field; secure input \(secure ? "on" : "off"))")
        } else if editing.map({ $0 === plain || $0.isDescendant(of: plain) }) == true {
            rosePlain &+= rose; say("the count rose \(rose) (the first field)")
        } else {
            roseOther &+= rose; say("the count rose \(rose) (no field of the probe had the keyboard)")
        }
    }

    var posted: UInt32 = 0
    func post() {
        app.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(plain)
        // Only while the probe is the front app with its first field ready: its five keys must never reach another app.
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid(), window.isKeyWindow else {
            say("the probe is not in front: it posts nothing (click its window, then run the probe again for this part)")
            return
        }
        let before = keyCount()
        let source = CGEventSource(stateID: .hidSystemState)
        source?.userData = tag
        for _ in 0..<5 {
            CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_X), keyDown: true)?.post(tap: .cghidEventTap)
            CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_X), keyDown: false)?.post(tap: .cghidEventTap)
            usleep(50_000)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.posted = keyCount() &- before
            self.last = keyCount()
            say("the probe posted five key presses (Sill's tag, the HID system's state): the count rose \(self.posted)")
        }
    }

    func report() {
        say("RESULT keys: the first field \(rosePlain), the password field (secure input) \(roseSecret), elsewhere \(roseOther), the probe's own five \(posted)")
        say(roseSecret >= 4 ? "ANSWER: the count rises under secure input, so Sill notices a key a password field keeps from the observer."
                            : "ANSWER: the count did not rise under secure input (or no letters were typed there), so such a key stays unnoticed.")
    }
}

// MARK: plug

final class PlugProbe {
    var windows: [CGDirectDisplayID: NSWindow] = [:]
    var callbackAt: [CGDirectDisplayID: Double] = [:]

    static func screens() -> [CGDirectDisplayID] {
        var n: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &n) == .success, n > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(n))
        guard CGGetOnlineDisplayList(n, &ids, &n) == .success else { return [] }
        return ids.prefix(Int(n)).filter { CGDisplayVendorNumber($0) != 0x5111 && CGDisplayBounds($0).width > 0 }
    }

    static func frame(_ d: CGDirectDisplayID) -> NSRect {
        let b = CGDisplayBounds(d), main = CGDisplayBounds(CGMainDisplayID())
        return NSRect(x: b.minX, y: main.height - b.maxY, width: b.width, height: b.height)
    }

    func cover(_ d: CGDirectDisplayID) {
        guard windows[d] == nil else { return }
        let w = NSWindow(contentRect: Self.frame(d), styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.backgroundColor = .black; w.isOpaque = true; w.hasShadow = false
        w.ignoresMouseEvents = true; w.level = NSWindow.Level(rawValue: 1501)
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        w.animationBehavior = .none
        w.setFrame(Self.frame(d), display: false)
        w.orderFrontRegardless()
        windows[d] = w
        guard let at = callbackAt[d] else { return }
        let made = now()
        say("display \(d): its black window made \(Int((made - at) * 1000)) ms after the reconfiguration callback")
        let number = CGWindowID(w.windowNumber)
        func listed() {
            let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], number) as? [[String: Any]] ?? []
            if list.first?[kCGWindowIsOnscreen as String] as? Bool == true {
                say("display \(d): its black window listed on screen \(Int((now() - at) * 1000)) ms after the callback")
            } else if now() - at < 3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { listed() }
            } else {
                say("display \(d): its black window not listed on screen 3 s after the callback")
            }
        }
        listed()
    }

    func run() {
        for d in Self.screens() { cover(d) }
        say("plug: every screen black for \(Int(seconds)) s at most; plug a monitor in now (or connect Sidecar), and watch it")
        CGDisplayRegisterReconfigurationCallback({ display, flags, _ in
            guard !flags.contains(.beginConfigurationFlag) else { return }
            let t = now()
            DispatchQueue.main.async {
                if flags.contains(.addFlag) || flags.contains(.enabledFlag) {
                    plug.callbackAt[display] = plug.callbackAt[display] ?? t
                    say("display \(display): added (the reconfiguration callback)")
                }
                for d in PlugProbe.screens() where plug.windows[d] == nil { plug.cover(d) }
                for (d, w) in plug.windows where !PlugProbe.screens().contains(d) { w.orderOut(nil); plug.windows[d] = nil; say("display \(d): gone") }
                for (d, w) in plug.windows { w.setFrame(PlugProbe.frame(d), display: true) }
            }
        }, nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds - 0.2) { say("plug: lit again"); exit(0) }
    }
}

let keys = KeysProbe()
let plug = PlugProbe()
switch command {
case "keys": keys.run()
case "plug": plug.run()
default: print("usage: run9 keys|plug SECONDS"); exit(2)
}
app.run()
