// TEST ONLY (Tests/touchprobe/README.md): the probe's windows, everything they log, and the trials. Never part of
// Sill, never shipped; bundle ID me.saffer.sill.touchprobe.
//
// What it listens to, all of it read only (no event is posted, no permission asked):
// - a gesture recognizer of its own (`TouchLogRecognizer`) whose touchesBegan…Cancelled log every NSTouch, direct
//   or indirect: on macOS 27 direct touches reach gesture recognizers only, never the responder chain;
// - AppKit's own recognizers (pan, click, press, magnification, rotation), their state changes;
// - the view itself: touches (direct and indirect allowed), mouse, right and other buttons, moves, scrolls with
//   their phases, magnify, rotate, swipe, smart magnify, pressure, tablet point and proximity, mouse cancelled;
// - a local event monitor for every event the app dequeues (type 37, a direct touch, would show here if AppKit ever
//   routed one), and a global monitor for pointer and gesture events that went to another app instead.
// Each event's time, global place (Quartz points), display and the process that posted it (CGEvent's source PID: a
// HID device's events carry none of an app's) go to the log and the report.
import AppKit
import Foundation

// MARK: - The log

@MainActor
final class ProbeLog {
    static let shared = ProbeLog()
    private(set) var events: [ProbeEvent] = []
    private(set) var lines: [String] = []
    var status = ""
    var onChange: (() -> Void)?
    /// Direct touches down now, global Quartz points, for the dots.
    var liveTouches: [ObjectIdentifier: CGPoint] = [:]

    func add(_ e: ProbeEvent) {
        events.append(e)
        lines.append(e.line)
        onChange?()
    }

    func note(_ s: String) {
        lines.append(String(format: "%.4f ", ProcessInfo.processInfo.systemUptime) + s)
        onChange?()
    }
}

// MARK: - Geometry

@MainActor
enum Geo {
    /// The height of the screen that holds the menu bar, which Cocoa's and Quartz's global spaces share.
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    static func quartz(_ cocoa: NSPoint) -> CGPoint { CGPoint(x: cocoa.x, y: primaryHeight - cocoa.y) }

    static func quartzRect(_ cocoa: NSRect) -> CGRect {
        CGRect(x: cocoa.minX, y: primaryHeight - cocoa.maxY, width: cocoa.width, height: cocoa.height)
    }

    static func displayID(_ screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    static func display(at p: CGPoint) -> CGDirectDisplayID {
        var id: CGDirectDisplayID = 0, count: UInt32 = 0
        CGGetDisplaysWithPoint(p, 1, &id, &count)
        return count > 0 ? id : 0
    }

    static func screen(for id: CGDirectDisplayID) -> NSScreen? { NSScreen.screens.first { displayID($0) == id } }

    static func pointer() -> CGPoint { quartz(NSEvent.mouseLocation) }

    /// Whether macOS says the screen takes touches (NSScreen.touchCapabilities, macOS 27).
    static func touchWords(_ screen: NSScreen) -> String {
        if #available(macOS 27, *) { return screen.touchCapabilities.contains(.multiTouch) ? "multi-touch" : "none" }
        return "unknown before macOS 27"
    }

    static func describe(_ screen: NSScreen) -> String {
        let id = displayID(screen)
        let mm = CGDisplayScreenSize(id)
        let b = CGDisplayBounds(id)
        return String(format: "display %u \"%@\"%@: %.0f x %.0f pt at %.0f,%.0f, %.0f x %.0f mm, scale %.0f, touch %@",
                      id, screen.localizedName, CGDisplayIsMain(id) != 0 ? " (main)" : "", b.width, b.height, b.minX, b.minY,
                      mm.width, mm.height, screen.backingScaleFactor, touchWords(screen))
    }
}

// MARK: - Events to records

@MainActor
enum Record {
    static func pointEvent(_ e: NSEvent, kind: String, source: ProbeEvent.Source, detail: String = "") {
        var r = ProbeEvent(t: e.timestamp, source: source, kind: kind, type: Int(e.type.rawValue), detail: detail)
        let p: CGPoint
        if let cg = e.cgEvent {
            p = cg.location
            r.senderPID = Int(cg.getIntegerValueField(.eventSourceUnixProcessID))
            switch e.type {
            case .leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .rightMouseDragged,
                 .otherMouseDown, .otherMouseUp, .otherMouseDragged, .mouseMoved:
                r.subtype = Int(cg.getIntegerValueField(.mouseEventSubtype))
            default: break
            }
        } else if let w = e.window {
            p = Geo.quartz(w.convertPoint(toScreen: e.locationInWindow))
        } else {
            p = Geo.quartz(e.locationInWindow)
        }
        r.x = Double(p.x); r.y = Double(p.y)
        r.displayID = Geo.display(at: p)
        ProbeLog.shared.add(r)
    }

    static func touches(_ e: NSEvent, in view: NSView, source: ProbeEvent.Source) {
        for touch in e.touches(matching: .any, in: view) {
            let phase: String
            switch touch.phase {
            case .began: phase = "began"
            case .moved: phase = "moved"
            case .stationary: phase = "stationary"
            case .ended: phase = "ended"
            case .cancelled: phase = "cancelled"
            default: phase = "phase \(touch.phase.rawValue)"
            }
            var r = ProbeEvent(t: e.timestamp, source: source, kind: "touch.\(phase)", type: Int(e.type.rawValue))
            let key = ObjectIdentifier(touch.identity as AnyObject)
            if touch.type == .direct {
                r.touchType = "direct"
                let local = touch.location(in: view)
                if let w = view.window {
                    let p = Geo.quartz(w.convertPoint(toScreen: view.convert(local, to: nil)))
                    r.x = Double(p.x); r.y = Double(p.y)
                    r.displayID = Geo.display(at: p)
                    if touch.phase == .ended || touch.phase == .cancelled { ProbeLog.shared.liveTouches[key] = nil }
                    else { ProbeLog.shared.liveTouches[key] = p }
                }
                r.detail = "identity \(touch.identity.hash)"
            } else {
                r.touchType = "indirect"
                r.detail = String(format: "identity %d normalized %.3f,%.3f device %.0fx%.0f", touch.identity.hash,
                                  touch.normalizedPosition.x, touch.normalizedPosition.y, touch.deviceSize.width, touch.deviceSize.height)
            }
            ProbeLog.shared.add(r)
        }
    }

    static func gesture(_ g: NSGestureRecognizer, name: String) {
        let state: String
        switch g.state {
        case .possible: state = "possible"
        case .began: state = "began"
        case .changed: state = "changed"
        case .ended: state = "ended"
        case .cancelled: state = "cancelled"
        case .failed: state = "failed"
        @unknown default: state = "state \(g.state.rawValue)"
        }
        var r = ProbeEvent(t: ProcessInfo.processInfo.systemUptime, source: .recognizer, kind: "gesture.\(name).\(state)", type: -1)
        if let v = g.view, let w = v.window {
            let p = Geo.quartz(w.convertPoint(toScreen: v.convert(g.location(in: v), to: nil)))
            r.x = Double(p.x); r.y = Double(p.y); r.displayID = Geo.display(at: p)
        }
        if let m = g as? NSMagnificationGestureRecognizer { r.detail = String(format: "magnification %.3f", m.magnification) }
        if let ro = g as? NSRotationGestureRecognizer { r.detail = String(format: "rotation %.3f", ro.rotation) }
        ProbeLog.shared.add(r)
    }
}

// MARK: - The recognizer that logs every touch

final class TouchLogRecognizer: NSGestureRecognizer {
    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        allowedTouchTypes = [.direct]
    }
    required init?(coder: NSCoder) { fatalError() }

    // It never recognizes: it only watches, and never holds back the view's own events.
    override func touchesBegan(with event: NSEvent) { log(event) }
    override func touchesMoved(with event: NSEvent) { log(event) }
    override func touchesEnded(with event: NSEvent) { log(event) }
    override func touchesCancelled(with event: NSEvent) { log(event) }
    override func canPrevent(_ preventedGestureRecognizer: NSGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: NSGestureRecognizer) -> Bool { false }

    private func log(_ event: NSEvent) {
        guard let view else { return }
        Record.touches(event, in: view, source: .recognizer)
    }
}

// MARK: - The view

final class ProbeView: NSView, NSGestureRecognizerDelegate {
    var isTarget = false
    var onEscape: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        allowedTouchTypes = [.direct, .indirect]
        wantsRestingTouches = false
        addGestureRecognizer(TouchLogRecognizer(target: nil, action: nil))
        let pan = NSPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        let click = NSClickGestureRecognizer(target: self, action: #selector(click(_:)))
        let press = NSPressGestureRecognizer(target: self, action: #selector(press(_:)))
        press.minimumPressDuration = 0.5
        let magnify = NSMagnificationGestureRecognizer(target: self, action: #selector(magnify(_:)))
        let rotate = NSRotationGestureRecognizer(target: self, action: #selector(rotate(_:)))
        for g in [pan, click, press, magnify, rotate] as [NSGestureRecognizer] {
            g.delegate = self
            addGestureRecognizer(g)
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }

    func gestureRecognizer(_ g: NSGestureRecognizer, shouldRecognizeSimultaneouslyWith other: NSGestureRecognizer) -> Bool { true }

    @objc func pan(_ g: NSGestureRecognizer) { Record.gesture(g, name: "pan") }
    @objc func click(_ g: NSGestureRecognizer) { Record.gesture(g, name: "click") }
    @objc func press(_ g: NSGestureRecognizer) { Record.gesture(g, name: "press") }
    @objc func magnify(_ g: NSGestureRecognizer) { Record.gesture(g, name: "magnification") }
    @objc func rotate(_ g: NSGestureRecognizer) { Record.gesture(g, name: "rotation") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func touchesBegan(with event: NSEvent) { Record.touches(event, in: self, source: .view) }
    override func touchesMoved(with event: NSEvent) { Record.touches(event, in: self, source: .view) }
    override func touchesEnded(with event: NSEvent) { Record.touches(event, in: self, source: .view) }
    override func touchesCancelled(with event: NSEvent) { Record.touches(event, in: self, source: .view) }

    override func mouseDown(with e: NSEvent) { Record.pointEvent(e, kind: "mouse.down", source: .view, detail: "clicks \(e.clickCount)") }
    override func mouseUp(with e: NSEvent) { Record.pointEvent(e, kind: "mouse.up", source: .view) }
    override func mouseDragged(with e: NSEvent) { Record.pointEvent(e, kind: "mouse.dragged", source: .view, detail: String(format: "delta %.1f,%.1f", e.deltaX, e.deltaY)) }
    override func mouseMoved(with e: NSEvent) { Record.pointEvent(e, kind: "mouse.moved", source: .view, detail: String(format: "delta %.1f,%.1f", e.deltaX, e.deltaY)) }
    override func mouseEntered(with e: NSEvent) { Record.pointEvent(e, kind: "pointer.entered", source: .view) }
    override func mouseExited(with e: NSEvent) { Record.pointEvent(e, kind: "pointer.exited", source: .view) }
    override func rightMouseDown(with e: NSEvent) { Record.pointEvent(e, kind: "right.down", source: .view) }
    override func rightMouseUp(with e: NSEvent) { Record.pointEvent(e, kind: "right.up", source: .view) }
    override func rightMouseDragged(with e: NSEvent) { Record.pointEvent(e, kind: "right.dragged", source: .view) }
    override func otherMouseDown(with e: NSEvent) { Record.pointEvent(e, kind: "other.down", source: .view) }
    override func otherMouseUp(with e: NSEvent) { Record.pointEvent(e, kind: "other.up", source: .view) }
    override func otherMouseDragged(with e: NSEvent) { Record.pointEvent(e, kind: "other.dragged", source: .view) }
    override func scrollWheel(with e: NSEvent) {
        Record.pointEvent(e, kind: "scroll", source: .view, detail: String(format: "dy %.2f dx %.2f precise %@ phase %lu momentum %lu",
            e.scrollingDeltaY, e.scrollingDeltaX, e.hasPreciseScrollingDeltas ? "yes" : "no", e.phase.rawValue, e.momentumPhase.rawValue))
    }
    override func magnify(with e: NSEvent) { Record.pointEvent(e, kind: "magnify", source: .view, detail: String(format: "%.3f phase %lu", e.magnification, e.phase.rawValue)) }
    override func rotate(with e: NSEvent) { Record.pointEvent(e, kind: "rotate", source: .view, detail: String(format: "%.2f", e.rotation)) }
    override func swipe(with e: NSEvent) { Record.pointEvent(e, kind: "swipe", source: .view) }
    override func smartMagnify(with e: NSEvent) { Record.pointEvent(e, kind: "smartMagnify", source: .view) }
    override func pressureChange(with e: NSEvent) { Record.pointEvent(e, kind: "pressure", source: .view, detail: String(format: "%.2f stage %ld", e.pressure, e.stage)) }
    override func tabletPoint(with e: NSEvent) {
        Record.pointEvent(e, kind: "tablet.point", source: .view, detail: String(format: "pressure %.2f", e.pressure))
    }
    override func tabletProximity(with e: NSEvent) {
        Record.pointEvent(e, kind: "tablet.proximity", source: .view, detail: "entering \(e.isEnteringProximity) pointer \(e.pointingDeviceType.rawValue)")
    }
    @available(macOS 26, *)
    override func mouseCancelled(with e: NSEvent) { Record.pointEvent(e, kind: "mouse.cancelled", source: .view) }
    override func keyDown(with e: NSEvent) {
        if e.keyCode == 53 { onEscape?() } else { super.keyDown(with: e) }
    }

    override func draw(_ dirtyRect: NSRect) {
        (isTarget ? NSColor.textBackgroundColor : NSColor.windowBackgroundColor.withAlphaComponent(0.92)).setFill()
        bounds.fill()
        let log = ProbeLog.shared
        let big: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 22), .foregroundColor: NSColor.labelColor]
        let small: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor]
        var y = bounds.maxY - 40
        let title = isTarget ? "Sill Touch Probe (test only). Esc stops." : "Sill Touch Probe: catching anything that lands on this display"
        title.draw(at: NSPoint(x: 20, y: y), withAttributes: big)
        y -= 30
        log.status.draw(at: NSPoint(x: 20, y: y), withAttributes: big)
        if isTarget {
            for line in log.lines.suffix(Int(max(0, (y - 20) / 14))) .reversed() {
                y -= 14
                String(line.prefix(220)).draw(at: NSPoint(x: 20, y: y), withAttributes: small)
            }
            // The script's aims, so a person sees where the device means to touch.
            NSColor.systemBlue.withAlphaComponent(0.35).setStroke()
            for step in ProbeStep.allCases {
                let a = ProbeScript.aim(step)
                let p = NSPoint(x: bounds.minX + a.x * bounds.width, y: bounds.maxY - a.y * bounds.height)
                NSBezierPath(ovalIn: NSRect(x: p.x - 18, y: p.y - 18, width: 36, height: 36)).stroke()
            }
        }
        NSColor.systemRed.setFill()
        if let w = window {
            for q in log.liveTouches.values {
                let cocoa = NSPoint(x: q.x, y: Geo.primaryHeight - q.y)
                let inWindow = w.convertPoint(fromScreen: cocoa)
                let p = convert(inWindow, from: nil)
                if bounds.contains(p) { NSBezierPath(ovalIn: NSRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28)).fill() }
            }
        }
    }
}

final class ProbeWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
