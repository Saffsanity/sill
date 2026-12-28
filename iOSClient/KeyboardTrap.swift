#if DEBUG
import AVFoundation
import SwiftUI
import UIKit
#if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
import ScreenCaptureKit
#endif

/// The keyboard trap (docs/steps/2026-12-26-keyboard-flash-trap.md; `KeyboardTrapRules` has its rules): what makes the Debug
/// record (`KeyboardRecorder`, Documents/keyboard-flash.log) able to show the flash of the keyboard that Noah sees on his iPhone
/// Duo and that no record so far has any sign of. It finds nothing by itself. Only in Debug Mode, Settings' switch that Debug
/// builds alone have (`KeyboardTrapRules.switchKey`); off, nothing here listens, runs or writes. Nothing leaves the device.
///
/// What it adds to the record while Debug Mode is on:
/// - **A mark.** A screenshot (the side button and volume up together, or Back Tap set to Screenshot) writes `MARK n`, the whole
///   of what the trap sees at that moment, and keeps the seconds round it from the next trim (`trim`).
/// - **Every refresh while a keyboard is up or on its way** (a display link, `KeyboardTrapRules.Running`; none at any other
///   time): `f <uptime> #n | …`, only what changed since the refresh before. It looks at every window of the app (the keyboard's
///   own two among them: where each is, hidden or not, its scene in front or not, which is the key one), the views of the
///   keyboard's windows as they are on screen (place and opacity, of the presentation layers, so a move is seen as it is
///   drawn), Sill's rows over the keyboard (`keyboardTrapProbe`), the picture's input view (the one in a window, where it is,
///   whether it is first responder, which input view and accessory it gives iOS), who else is first responder, the picture's
///   own layer, whether the screen is being recorded, and how often a key was typed and the text system told that the document
///   changed (counts, never what).
/// - **Each ask of UIKit's, as it is made** (`asked`: first responder taken or given up, the input views reloaded), so the
///   refreshes begin with the ask and not after iOS's answer; and from the ask to iOS's report, when each turn of the main
///   thread ended (`watchTurns`).
/// - **The console's lines** about the keyboard, the rows, the fold, the picture and Picture in Picture (`ConsoleTee`,
///   `KeyboardTrapRules.Console`): what a Debug build already prints and no file kept. Never a line with what was typed.
/// - **Scenes and key windows** as they change, and the screen's being recorded.
/// - With `-SillKeyboardTrapClip 1` on a device with iOS 27: **a video of the whole screen**, the system keyboard in it, the
///   last seconds of it kept at a mark and nothing otherwise (`KeyboardTrapClip`).
///
/// Looking can change what is looked at: a display link runs code of Sill's at every refresh, which on 2026-12-21 made the
/// flash rarer. `-SillKeyboardTrapFrames 0` leaves the link out.
///
/// Main thread, but for the console's reader.
final class KeyboardTrap: NSObject {
    static let shared = KeyboardTrap()

    private var rule = KeyboardTrapRules.Running()
    private var started = false
    private var observers: [NSObjectProtocol] = []
    private var link: CADisplayLink?
    /// The link's refreshes since it last started, and what the last one saw.
    private var number = 0
    private var last: [String: String] = [:]
    /// When the refresh before this one was looked at, and how many came late since Sill opened (`tick`).
    private var lastTick: Double?
    private var late = 0
    /// Refreshes' lines not yet handed to the recorder, and the hand-over that is due.
    private var pending: [String] = []
    private var flushDue: DispatchWorkItem?
    private var marks = 0
    private let launch = Int(Date().timeIntervalSince1970)
    /// Sill's rows over the keyboard (`KeyboardTrapProbeView`), while they are in a window.
    private let probes = NSHashTable<KeyboardTrapProbeView>.weakObjects()
    /// What happened since Sill opened, by name: a refresh's line says a count as it changes.
    private var counts: [String: Int] = [:]
    private let console = ConsoleTee()
    /// The picture's own view, found from the input view, and the input view it was found from.
    private weak var picture: HEVCDisplayView?
    private weak var pictureOf: InputOverlayView?
    private var pictureSought = 0.0
    /// After an ask, until iOS's next report (`watchTurns`): the main thread's turns, each of which is a moment at which Sill
    /// could hand iOS a change of its own layers before iOS has placed the keyboard.
    private var turnWatch: CFRunLoopObserver?
    private var turnsSince = 0.0
    private var turnEnds: [Double] = []
    private var turnsOver: DispatchWorkItem?
    /// The first responder that answered `sillKeyboardTrapFirstResponder`.
    fileprivate weak var answered: UIResponder?
    private var clipAsked = false

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss.SSS"
        return f
    }()

    private static func now() -> Double { CACurrentMediaTime() }

    // MARK: On and off

    /// Once, as the first stream screen's keyboard monitor is made: from then on the switch is read at each change of it.
    func start() {
        guard !started else { return }
        started = true
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.readSwitches()
        }
        readSwitches()
    }

    private func readSwitches() {
        let defaults = UserDefaults.standard
        let on = KeyboardTrapRules.on(stored: defaults.object(forKey: KeyboardTrapRules.switchKey), fallback: false)
        let frames = KeyboardTrapRules.on(stored: defaults.object(forKey: KeyboardTrapRules.framesKey), fallback: true)
        guard on != rule.on || frames != rule.frames else { return }
        let was = rule.on
        rule.switches(on: on, frames: frames)
        if on, !was { install() } else if !on, was { uninstall() }
        evaluate()
    }

    private func install() {
        let center = NotificationCenter.default
        let screen = InputScript.overlay?.window?.screen
        KeyboardRecorder.note("trap: on (Debug Mode); refreshes \(rule.frames ? "looked at while a keyboard is up" : "not looked at (-SillKeyboardTrapFrames 0)")"
                              + String(format: "; uptime %.4f", Self.now())
                              + (screen.map { "; the screen \(Int($0.bounds.width))×\(Int($0.bounds.height)) at up to \($0.maximumFramesPerSecond) a second" } ?? "")
                              + "; iOS \(UIDevice.current.systemVersion)")
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardDidShowNotification,
                     UIResponder.keyboardWillHideNotification, UIResponder.keyboardDidHideNotification,
                     UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidChangeFrameNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in self?.reported(note) })
        }
        observers.append(center.addObserver(forName: UIApplication.userDidTakeScreenshotNotification, object: nil, queue: .main) { [weak self] _ in
            self?.mark("a screenshot")
        })
        for (name, word) in [(UIScene.willDeactivateNotification, "no longer active"), (UIScene.didEnterBackgroundNotification, "in the background"),
                             (UIScene.willEnterForegroundNotification, "coming to the front"), (UIScene.didActivateNotification, "active")] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] said in
                let size = ((said.object as? UIWindowScene)?.windows.first?.bounds.size).map { " \(Int($0.width))×\(Int($0.height))" } ?? ""
                self?.event("trap: a scene\(size) is \(word)")
                if name == UIScene.didEnterBackgroundNotification { self?.flush() }
            })
        }
        for (name, word) in [(UIWindow.didBecomeKeyNotification, "is the key window now"), (UIWindow.didResignKeyNotification, "is the key window no more")] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] said in
                guard let window = said.object as? UIWindow else { return }
                self?.event("trap: \(Self.name(window)) \(word)")
            })
        }
        observers.append(center.addObserver(forName: UITextInputMode.currentInputModeDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.event("trap: iOS says the keyboard's input mode changed")
        })
        console.onLine = { [weak self] line in self?.heard(line) }
        console.start()
        // A keyboard that is up already as Debug Mode is turned on.
        if let frame = KeyboardFrameMonitor.shared.frame { rule.reported(height: Double(frame.height), hiding: false, at: Self.now()) }
        if KeyboardTrapRules.on(stored: UserDefaults.standard.object(forKey: KeyboardTrapRules.clipKey), fallback: false) { askForClip() }
    }

    private func uninstall() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        console.stop()
        stopLink()
        stopClip()
        endTurns("Debug Mode turned off")
        KeyboardRecorder.note("trap: off (Debug Mode)")
    }

    // MARK: Signs, asks, counts and marks

    private func reported(_ note: Notification) {
        let info = note.userInfo ?? [:]
        if let local = info[UIResponder.keyboardIsLocalUserInfoKey] as? Bool, !local { return }
        let end = info[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        let hiding = note.name == UIResponder.keyboardWillHideNotification || note.name == UIResponder.keyboardDidHideNotification
        rule.reported(height: Double(end?.height ?? 0), hiding: hiding, at: Self.now())
        endTurns("iOS's report (" + note.name.rawValue.replacingOccurrences(of: "UIKeyboard", with: "").replacingOccurrences(of: "Notification", with: "") + ")")
        evaluate()
    }

    /// Sill is about to ask UIKit for something that moves the keyboard (first responder taken or given up, the input views
    /// reloaded): written with its own time, and the refreshes begin here, before iOS answers. Nothing with Debug Mode off.
    func asked(_ what: String) {
        guard rule.records else { return }
        event("ask: " + what)
        rule.sign(at: Self.now())
        evaluate()
        watchTurns()
    }

    /// From an ask to iOS's next keyboard report, a second at most: when each turn of the main thread's run loop ended, in
    /// milliseconds since the ask (an observer that runs after Core Animation's own at the end of a turn, so each is a moment
    /// by which Sill's changed layers, if any, have gone to iOS). One line when it is over. On 2026-12-21 holding the main
    /// thread still for 300 ms after the ask gave 0 flashes in 34 openings and 10 in 16 without: this says, for an opening
    /// that is marked and for one that is not, what the main thread did in that time.
    private func watchTurns() {
        endTurns("another ask")
        turnsSince = Self.now()
        turnEnds = []
        let watch = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 2_000_001) { [weak self] _, _ in
            guard let self, self.turnEnds.count < 60 else { return }
            self.turnEnds.append((Self.now() - self.turnsSince) * 1000)
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), watch, .commonModes)
        turnWatch = watch
        let over = DispatchWorkItem { [weak self] in self?.endTurns("a second passed with no report") }
        turnsOver = over
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: over)
    }

    private func endTurns(_ why: String) {
        guard let watch = turnWatch else { return }
        CFRunLoopRemoveObserver(CFRunLoopGetMain(), watch, .commonModes)
        turnWatch = nil
        turnsOver?.cancel()
        turnsOver = nil
        event(String(format: "turns: from the ask to %@, %.1f ms: the main thread's turns ended at ", why, (Self.now() - turnsSince) * 1000)
              + (turnEnds.isEmpty ? "no time (none ended)" : turnEnds.map { String(format: "%.1f", $0) }.joined(separator: ", ") + " ms"))
    }

    /// Something that happened, by name (a key typed, the text system told that the document changed): counted, and the next
    /// refresh's line says the count. Never what was typed. Nothing with Debug Mode off.
    func count(_ name: String) {
        guard rule.records else { return }
        counts[name, default: 0] += 1
    }

    private func event(_ line: String) {
        KeyboardRecorder.note(line + String(format: "  (uptime %.4f)", Self.now()))
    }

    /// One line of the console, on the reader's queue: into the record with the time it was read, and on the main queue a
    /// sign for the link where it is one.
    private func heard(_ line: String) {
        guard KeyboardTrapRules.Console.takes(line) else { return }
        KeyboardRecorder.raw(Self.stamp.string(from: Date()) + " " + KeyboardTrapRules.Console.written(line) + "\n")
        guard KeyboardTrapRules.Console.isSign(line) else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.rule.records else { return }
            self.rule.sign(at: Self.now())
            self.evaluate()
        }
    }

    /// A mark: the person saw a flash. Its line, everything the trap sees now, and the video's last seconds where one is kept.
    private func mark(_ how: String) {
        guard rule.records else { return }
        marks += 1
        let at = Self.now()
        KeyboardRecorder.note("\(KeyboardTrapRules.Trim.mark) \(marks): \(how); the \(Int(KeyboardTrapRules.Trim.before)) s before it and the \(Int(KeyboardTrapRules.Trim.after)) s after it are kept"
                              + String(format: "  (uptime %.4f)", at))
        if let line = KeyboardTrapRules.frameLine(uptime: at, number: number, changes: KeyboardTrapRules.changes(from: [:], to: look())) {
            pending.append(Self.stamp.string(from: Date()) + " " + line + "  (the whole look, at the mark)")
        }
        last = [:]
        flush()
        rule.marked(at: at)
        evaluate()
        exportClip(mark: marks)
    }

    // MARK: The display link

    private func evaluate() {
        if rule.runs(at: Self.now()) { startLink() } else { stopLink() }
    }

    private func startLink() {
        guard link == nil else { return }
        number = 0
        last = [:]
        lastTick = nil
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        tick()      // now: what is so as the link starts, before the first refresh
    }

    private func stopLink() {
        guard let link else { return }
        link.invalidate()
        self.link = nil
        flush()
    }

    @objc private func tick() {
        let at = Self.now()
        guard rule.runs(at: at) else { stopLink(); return }
        number += 1
        var seen = look()
        // A refresh that came much later than the screen's own step after the one before: Sill's main thread was held, or iOS
        // slowed the screen. Said with its length, so a gap in the refreshes is not read as a still keyboard.
        if let before = lastTick, let step = link?.duration, step > 0, at - before > step * 2.5 {
            late += 1
            seen["a late refresh"] = String(format: "number %d: %.0f ms after the one before (the screen's own step is %.1f ms)", late, (at - before) * 1000, step * 1000)
        } else if let was = last["a late refresh"] {
            seen["a late refresh"] = was
        }
        lastTick = at
        if let line = KeyboardTrapRules.frameLine(uptime: at, number: number, changes: KeyboardTrapRules.changes(from: last, to: seen)) {
            pending.append(Self.stamp.string(from: Date()) + " " + line)
            if flushDue == nil {
                let due = DispatchWorkItem { [weak self] in self?.flush() }
                flushDue = due
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: due)
            }
        }
        last = seen
    }

    private func flush() {
        flushDue?.cancel()
        flushDue = nil
        guard !pending.isEmpty else { return }
        KeyboardRecorder.raw(pending.joined(separator: "\n") + "\n")
        pending = []
    }

    // MARK: What a refresh sees

    /// A short name for an object, the same for as long as it lives: a few digits of where it is in memory.
    private static func id(_ object: AnyObject) -> String {
        String(UInt(bitPattern: Unmanaged.passUnretained(object).toOpaque()) >> 4 & 0xFFFF, radix: 16)
    }

    private static func name(_ object: AnyObject) -> String { "\(NSStringFromClass(type(of: object)))#\(id(object))" }

    private static func place(_ rect: CGRect) -> String {
        KeyboardTrapRules.place(x: Double(rect.minX), y: Double(rect.minY), width: Double(rect.width), height: Double(rect.height))
    }

    /// Where a view is drawn on its screen now (its presentation layer's, so a move is read as it is drawn), and how much of it
    /// shows through everything above it: its own and its ancestors' opacity multiplied, nothing where one is hidden.
    private static func drawn(_ view: UIView) -> (rect: CGRect, opacity: Double)? {
        guard let window = view.window else { return nil }
        let layer = view.layer.presentation() ?? view.layer
        let top = window.layer.presentation() ?? window.layer
        var rect = layer.convert(layer.bounds, to: top)
        rect = rect.offsetBy(dx: window.frame.minX, dy: window.frame.minY)
        var opacity = 1.0
        var walk: CALayer? = view.layer
        while let one = walk {
            let shown = one.presentation() ?? one
            if shown.isHidden { opacity = 0 }
            opacity *= Double(shown.opacity)
            if one === window.layer { break }
            walk = one.superlayer
        }
        return (rect, opacity)
    }

    private static func words(_ drawn: (rect: CGRect, opacity: Double)?) -> String {
        guard let drawn else { return "in no window" }
        return place(drawn.rect) + String(format: " a%.2f", drawn.opacity)
    }

    /// Everything the trap looks at, as words by key. Public properties only; it changes nothing it looks at, and asks iOS
    /// for nothing about the keyboard itself (no input mode, no assistant item: reading those at the wrong moment was once
    /// suspected of the flash).
    private func look() -> [String: String] {
        var seen: [String: String] = [:]
        let overlay = InputScript.overlay
        let own = overlay?.window
        // The app, and whether its screen is being recorded.
        switch UIApplication.shared.applicationState {
        case .active: seen["app"] = "active"
        case .inactive: seen["app"] = "inactive"
        case .background: seen["app"] = "in the background"
        @unknown default: seen["app"] = "unknown"
        }
        if let own { seen["recorded"] = own.traitCollection.sceneCaptureState == .active ? "the screen is being recorded" : "the screen is not being recorded" }
        // Every window, the keyboard's among them, and the views of every window but Sill's own.
        var views = 0
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        seen["scenes"] = String(scenes.count)
        for scene in scenes {
            let state: String
            switch scene.activationState {
            case .foregroundActive: state = "in front"
            case .foregroundInactive: state = "in front, inactive"
            case .background: state = "in the background"
            case .unattached: state = "unattached"
            @unknown default: state = "unknown"
            }
            for window in scene.windows {
                let layer = window.layer.presentation() ?? window.layer
                seen["window " + Self.name(window) + (window === own ? " (Sill's)" : "")] =
                    Self.place(layer.frame) + (window.isHidden ? " hidden" : " shown") + String(format: " a%.2f", Double(layer.opacity))
                    + (window.isKeyWindow ? " KEY" : "") + " level \(Int(window.windowLevel.rawValue)), its scene \(state)"
                guard window !== own, !window.isHidden else { continue }
                // Its views, outermost first, 48 at most in all: each where it is drawn now, and how much of it shows through
                // what is above it (the opacity handed down level by level, so each view's layer is read once).
                let origin = window.frame.origin
                var level: [(view: UIView, path: String, above: Double)] = window.subviews.enumerated().map { ($0.element, "\($0.offset)", Double(layer.opacity)) }
                for _ in 0..<7 where views < 48 {
                    var next: [(view: UIView, path: String, above: Double)] = []
                    for (view, path, above) in level where views < 48 {
                        let shown = view.layer.presentation() ?? view.layer
                        let rect = shown.convert(shown.bounds, to: layer).offsetBy(dx: origin.x, dy: origin.y)
                        guard rect.width > 0.5 || rect.height > 0.5 else { continue }
                        let opacity = shown.isHidden ? 0 : above * Double(shown.opacity)
                        views += 1
                        seen["view \(Self.id(window))/\(path) \(NSStringFromClass(type(of: view)))"] = Self.words((rect, opacity)) + (view.isHidden ? " hidden" : "")
                        next.append(contentsOf: view.subviews.enumerated().map { ($0.element, path + ".\($0.offset)", opacity) })
                    }
                    level = next
                }
            }
        }
        // The picture's input view: the one in a window, where it is, what it holds and gives iOS.
        if let overlay {
            seen["input view"] = "#\(Self.id(overlay)) " + Self.words(Self.drawn(overlay))
                + (overlay.isFirstResponder ? ", first responder" : ", NOT first responder")
                + (overlay.holdsForHardwareKeyboard ? ", holds with nothing drawn" : ", holds the person's keyboard")
            seen["its input views"] = (overlay.inputView.map { "an input view of its own #\(Self.id($0)) \(Int($0.bounds.width))×\(Int($0.bounds.height))" } ?? "iOS's keyboard")
                + (overlay.inputAccessoryView.map { ", an accessory #\(Self.id($0))" } ?? ", no accessory")
        } else {
            seen["input view"] = "none in a window"
        }
        // Who is first responder when the picture's input view is not.
        if overlay?.isFirstResponder != true {
            answered = nil
            UIApplication.shared.sendAction(#selector(UIResponder.sillKeyboardTrapFirstResponder(_:)), to: nil, from: self, for: nil)
            // A view that is no window: UIKit hands an action nobody is first responder for to the window and the app.
            if let view = answered as? UIView, !(view is UIWindow) {
                seen["first responder"] = Self.name(view) + (view.window.map { " in " + Self.name($0) } ?? "")
            } else {
                seen["first responder"] = "nobody"
            }
        } else {
            seen["first responder"] = "the picture's input view"
        }
        // Sill's rows over the keyboard.
        for probe in probes.allObjects where probe.window != nil {
            seen["row " + probe.name + " #" + Self.id(probe)] = Self.words(Self.drawn(probe))
        }
        // The picture's own layer.
        if let overlay, pictureOf !== overlay || (picture == nil && Self.now() - pictureSought > 1) {
            pictureOf = overlay
            pictureSought = Self.now()
            picture = Self.picture(near: overlay)
        }
        if let picture, picture.window != nil, let video = picture.layer as? AVSampleBufferDisplayLayer {
            let status: String
            switch video.status {
            case .rendering: status = "rendering"
            case .failed: status = "FAILED"
            case .unknown: status = "nothing yet"
            @unknown default: status = "unknown"
            }
            seen["picture"] = Self.words(Self.drawn(picture)) + ", its layer " + status + (video.error != nil ? ", an error" : "")
        }
        for (name, count) in counts { seen["count " + name] = String(count) }
        return seen
    }

    /// The picture's view: the first one found from the top of the input view's own window, 400 views looked at at most.
    private static func picture(near overlay: UIView) -> HEVCDisplayView? {
        guard let top = overlay.window else { return nil }
        var level: [UIView] = [top]
        var looked = 0
        for _ in 0..<24 {
            var next: [UIView] = []
            for view in level {
                looked += 1
                if looked > 400 { return nil }
                if let found = view as? HEVCDisplayView { return found }
                next.append(contentsOf: view.subviews)
            }
            level = next
        }
        return nil
    }

    // MARK: Sill's rows

    fileprivate func joined(_ probe: KeyboardTrapProbeView) {
        if !probes.contains(probe) { probes.add(probe) }
    }

    // MARK: The record's trim

    /// The record over its limit as Sill opens (`KeyboardRecorder.note`): the seconds round each mark and the newest lines
    /// stay (`KeyboardTrapRules.Trim`); a file that cannot be read or written goes whole, as every file did before the trap.
    static func trim(_ url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { try? FileManager.default.removeItem(at: url); return }
        let kept = KeyboardTrapRules.Trim.kept(text.components(separatedBy: "\n"))
        do {
            try (kept.isEmpty ? "" : kept.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        } catch {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: The video kept at a mark

    #if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
    private var clipHeld: AnyObject?
    #endif

    /// `-SillKeyboardTrapClip 1`: iOS's own picker, once; the person chooses the whole screen there.
    private func askForClip() {
        guard !clipAsked else { return }
        clipAsked = true
        #if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
        if #available(iOS 27.0, *) {
            let clip = KeyboardTrapClip { [weak self] line in self?.event("clip: " + line) }
            clipHeld = clip
            // A moment later: the stream screen is still coming up, and the picker is iOS's own sheet.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { clip.ask() }
            return
        }
        #endif
        event("clip: no video on this device (it needs iOS 27 on a device; a simulator has none)")
    }

    private func exportClip(mark: Int) {
        #if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
        if #available(iOS 27.0, *), let clip = clipHeld as? KeyboardTrapClip {
            let folder = SillDocuments.keyboardClips
            let name = KeyboardTrapRules.Clip.name(launch: launch, number: mark)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            for stale in KeyboardTrapRules.Clip.stale(names) { try? FileManager.default.removeItem(at: folder.appendingPathComponent(stale)) }
            clip.export(to: folder.appendingPathComponent(name), seconds: KeyboardTrapRules.Clip.seconds, name: name, mark: mark)
        }
        #endif
    }

    private func stopClip() {
        #if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
        if #available(iOS 27.0, *) { (clipHeld as? KeyboardTrapClip)?.stop() }
        clipHeld = nil
        #endif
        clipAsked = false
    }
}

extension UIResponder {
    /// Sent to nobody in particular, so UIKit hands it to the first responder, which says who it is (`KeyboardTrap.look`).
    @objc fileprivate func sillKeyboardTrapFirstResponder(_ sender: Any?) {
        (sender as? KeyboardTrap)?.answered = self
    }
}

// MARK: - Sill's rows over the keyboard

/// A view that draws nothing and takes no touch, behind one of Sill's rows (`keyboardTrapProbe`): the trap reads where the row
/// is drawn and how much of it shows, at each refresh while a keyboard is up.
final class KeyboardTrapProbeView: UIView {
    var name = ""

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { KeyboardTrap.shared.joined(self) }
    }
}

private struct KeyboardTrapProbe: UIViewRepresentable {
    let name: String

    func makeUIView(context: Context) -> KeyboardTrapProbeView {
        let view = KeyboardTrapProbeView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.backgroundColor = .clear
        view.isOpaque = false
        view.name = name
        return view
    }

    func updateUIView(_ view: KeyboardTrapProbeView, context: Context) { view.name = name }
}

extension View {
    /// One of Sill's rows over the keyboard, by name, for the keyboard trap: where it is drawn and how much of it shows goes
    /// into the Debug record at each refresh while a keyboard is up and Debug Mode is on. Behind the row, the row's size; it
    /// draws nothing, takes no touch and is nothing to VoiceOver.
    func keyboardTrapProbe(_ name: String) -> some View {
        background { KeyboardTrapProbe(name: name).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

// MARK: - The console's lines

/// Sill's own console (what `print` writes) read as it is written, each line handed on (`onLine`, on this reader's queue) and
/// written on to where it went before, so a console that watches Sill sees it as ever. Only while the trap is on. A reader that
/// falls behind loses lines; it never holds up a `print`.
private final class ConsoleTee {
    var onLine: ((String) -> Void)?
    private var saved: Int32 = -1
    private var reading: Int32 = -1
    private var source: DispatchSourceRead?
    private var carry = Data()
    private let queue = DispatchQueue(label: "me.saffer.sill.keyboard-trap.console")

    func start() {
        guard saved < 0 else { return }
        var ends: [Int32] = [0, 0]
        guard pipe(&ends) == 0 else { return }
        fflush(stdout)
        saved = dup(STDOUT_FILENO)
        guard saved >= 0, dup2(ends[1], STDOUT_FILENO) >= 0 else { close(ends[0]); close(ends[1]); saved = -1; return }
        close(ends[1])
        // Each line as it is printed, not when a buffer is full; and a full pipe drops a line where it would hold `print` up.
        setvbuf(stdout, nil, _IOLBF, 0)
        _ = fcntl(STDOUT_FILENO, F_SETFL, fcntl(STDOUT_FILENO, F_GETFL) | O_NONBLOCK)
        _ = fcntl(ends[0], F_SETFL, fcntl(ends[0], F_GETFL) | O_NONBLOCK)
        reading = ends[0]
        let source = DispatchSource.makeReadSource(fileDescriptor: ends[0], queue: queue)
        source.setEventHandler { [weak self] in self?.read() }
        source.resume()
        self.source = source
    }

    func stop() {
        guard saved >= 0 else { return }
        fflush(stdout)
        dup2(saved, STDOUT_FILENO)      // `print` writes where it did before, from here on
        let was = (saved: saved, reading: reading)
        saved = -1
        reading = -1
        // Both ends are closed on the reader's own queue, after whatever it was reading: never under it.
        source?.setCancelHandler { close(was.reading); close(was.saved) }
        source?.cancel()
        source = nil
        queue.async { [weak self] in self?.carry.removeAll() }
    }

    private func read() {
        let from = reading, to = saved
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while from >= 0 {
            let count = Darwin.read(from, &buffer, buffer.count)
            guard count > 0 else { break }
            if to >= 0 { _ = write(to, buffer, count) }
            carry.append(buffer, count: count)
        }
        while let end = carry.firstIndex(of: 10) {
            let line = String(decoding: carry[carry.startIndex..<end], as: UTF8.self)
            carry.removeSubrange(carry.startIndex...end)
            onLine?(line)
        }
        if carry.count > 65_536 { carry.removeAll() }       // no line is that long
    }
}

// MARK: - The video kept at a mark

#if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
/// `-SillKeyboardTrapClip 1`, iOS 27 on a device: the whole screen as iOS itself captures it (ScreenCaptureKit, which a person
/// allows in iOS's own picker by choosing the whole screen), kept in memory as its last seconds alone (`SCClipBufferingOutput`,
/// 15 s at most, nothing on disk); at a mark the last `KeyboardTrapRules.Clip.seconds` are written beside the record, and nothing
/// at any other time. The system keyboard is in such a video, as it is in iOS's own Screen Recording: it is another process's
/// drawing, which no picture an app makes of its own views holds. NOT tried on any device (2026-12-26).
@available(iOS 27.0, *)
final class KeyboardTrapClip: NSObject, SCContentSharingPickerObserver, SCStreamDelegate, SCClipBufferingOutputDelegate {
    private let say: (String) -> Void
    private var stream: SCStream?
    private var output: SCClipBufferingOutput?
    private var picking = false

    init(say: @escaping (String) -> Void) { self.say = say }

    /// iOS's picker, for the whole screen.
    func ask() {
        guard stream == nil, !picking else { return }
        let picker = SCContentSharingPicker.shared
        guard picker.isAvailable else { say("iOS says the screen cannot be recorded on this device now"); return }
        picking = true
        picker.add(self)
        picker.isActive = true
        picker.present()
        say("iOS's picker is shown: choose the whole screen")
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        picking = false
        start(filter)
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        picking = false
        say("the picker was closed with nothing chosen: no video is kept")
    }

    func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        picking = false
        say("the picker could not start: \(error.localizedDescription)")
    }

    private func start(_ filter: SCContentFilter) {
        stop()
        let whole = filter.style == .display
        let configuration = SCStreamConfiguration()
        configuration.capturesAudio = false
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        let output = SCClipBufferingOutput(delegate: self)
        do {
            try stream.addClipBufferingOutput(output)
        } catch {
            say("the video's buffer could not be added: \(error.localizedDescription)")
            return
        }
        self.stream = stream
        self.output = output
        stream.startCapture { [weak self] error in
            DispatchQueue.main.async {
                if let error {
                    self?.say("the video could not start: \(error.localizedDescription)")
                    self?.stream = nil
                    self?.output = nil
                } else {
                    self?.say("a video of " + (whole ? "the whole screen" : "Sill's own windows ALONE (the keyboard may not be in it: choose the whole screen)")
                              + " is kept in memory, its last \(Int(KeyboardTrapRules.Clip.seconds)) s written at a mark")
                }
            }
        }
    }

    /// The last `seconds` of the video, to `url`.
    func export(to url: URL, seconds: Double, name: String, mark: Int) {
        guard let output else { say("mark \(mark): no video is running"); return }
        let asked = CACurrentMediaTime()
        output.exportClip(to: url, duration: seconds) { [weak self] error in
            DispatchQueue.main.async {
                self?.say(error.map { "mark \(mark): its video was not written: \($0.localizedDescription)" }
                          ?? String(format: "mark \(mark): its video is \(name): at most the %.0f s that end at uptime %.4f", seconds, asked))
            }
        }
    }

    func stop() {
        guard let stream else { return }
        if let output { try? stream.removeClipBufferingOutput(output) }
        stream.stopCapture { _ in }
        self.stream = nil
        output = nil
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.stream === stream else { return }
            self.stream = nil
            self.output = nil
            self.say("the video stopped (\(error.localizedDescription)): none is kept until Sill is opened again with -SillKeyboardTrapClip 1")
        }
    }

    func clipBufferingOutput(_ clipBufferingOutput: SCClipBufferingOutput, didFailWithError error: any Error) {
        DispatchQueue.main.async { [weak self] in self?.say("the video's buffer failed: \(error.localizedDescription)") }
    }
}
#endif
#endif
