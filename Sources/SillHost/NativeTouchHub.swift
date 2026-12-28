import Foundation
import Network
import StreamProtocol

/// Native touch on this Mac (kind 57, NativeTouch.swift; NativeTouchPolicy's rules): the touchscreen made, fed and removed
/// (VirtualTouchscreen) as NativeTouchState says.
///
/// The coordinator handles kind 57 as it does every input (the lock, a revoked device, a display asleep, the window brought
/// forward) and hands the fingers on here with the rectangle they are over; it also pushes what it knows (`update`).
///
/// Threading: everything on `sill.touch` (user-interactive: input's priority). `onSay`, the window list's new word, comes on
/// it too, and its owner hops. At rest nothing runs: the timer ticks only while a finger is down.
final class NativeTouchHub: @unchecked Sendable {
    let queue = DispatchQueue(label: "sill.touch", qos: .userInteractive)
    private var state = NativeTouchState()
    private var tally = NativeTouchTally()
    private let screen: VirtualTouchscreen
    private var timer: DispatchSourceTimer?
    /// Its switch as a test host has it, else nil: the Mac's own (HostConfig.nativeTouch).
    let testHook: String?
    var onSay: ((Int) -> Void)?
    /// A device took its whole touch back (NativeTouchState.Effect.cancelled); on `sill.touch`, as `onSay`.
    var onCancelled: ((ObjectIdentifier) -> Void)?

    init(synthetic: Bool, testHook: String?) {
        self.testHook = testHook
        screen = VirtualTouchscreen(mode: VirtualTouchscreen.mode(synthetic: synthetic, testHook: testHook), queue: queue)
    }

    var canMake: Bool { screen.canMake }

    /// TEST ONLY: SILL_TEST_NATIVE_TOUCH=log (no device; each report printed), refuse (macOS turns every one away) or cannot
    /// (a build that can't). Honoured only on a synthetic host; nothing printed when unset.
    static func testHook(synthetic: Bool, environment env: [String: String]) -> (value: String?, line: String?) {
        guard synthetic, let v = env["SILL_TEST_NATIVE_TOUCH"], ["log", "refuse", "cannot"].contains(v) else { return (nil, nil) }
        let words = v == "log" ? "each report printed, no touchscreen made" : v == "refuse" ? "every touchscreen turned away, none made" : "a build that can't make one"
        return (v, "Test touch: \(words)")
    }

    func update(_ mac: NativeTouchPolicy.Mac) { queue.async { [self] in apply(state.update(mac)) } }
    func update(shown: Bool, target: NativeTouchPolicy.Target?) { queue.async { [self] in apply(state.update(shown: shown, target: target)) } }
    func sourceChanged() { queue.async { [self] in apply(state.sourceChanged()) } }
    func keep(_ sessions: Set<ObjectIdentifier>) { queue.async { [self] in apply(state.keep(sessions)) } }
    func asks(_ on: Bool, _ session: ObjectIdentifier) { queue.async { [self] in apply(state.asks(on, session)) } }
    func bar(_ session: ObjectIdentifier) { queue.async { [self] in apply(state.bar(session)) } }
    func gone(_ session: ObjectIdentifier) { queue.async { [self] in apply(state.gone(session)) } }

    func took(_ fingers: [TouchFrame.Finger], from session: ObjectIdentifier, in rect: CGRect) {
        queue.async { [self] in
            Stats.shared.bump("touch.frames")
            apply(state.took(fingers, from: session, in: rect, at: now))
        }
    }

    /// Sill quits: the fingers lifted and the touchscreen gone before it does.
    func quit() {
        queue.sync {
            apply(state.quit())
            timer?.cancel(); timer = nil
        }
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private func count(_ fingers: [TouchscreenReports.Finger]) {
        let n = tally.took(fingers)
        Stats.shared.bump("touch.landed", by: n.landed)
        Stats.shared.bump("touch.lifted", by: n.lifted)
        Stats.shared.bump("touch.cancelled", by: n.cancelled)
    }

    private func apply(_ effects: [NativeTouchState.Effect]) {
        for e in effects {
            switch e {
            case .make(let target):
                screen.make(target) { [weak self] taken in
                    guard let self else { return }
                    self.apply(self.state.made(target, taken: taken, at: self.now))
                }
            case .remove:
                screen.remove()
                if let line = state.removedLine { print(line) }
            case .report(let fingers):
                screen.report(fingers)
                count(fingers)
            case .say(let v): onSay?(v)
            case .line(let l): print(l)
            case .cancelled(let session): onCancelled?(session)
            }
        }
        for l in state.takeLost() { LostInputs.count(l.why, from: l.session) }
        if state.down.isEmpty { timer?.cancel(); timer = nil } else if timer == nil {
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now() + 0.1, repeating: 0.1, leeway: .milliseconds(20))
            t.setEventHandler { [weak self] in
                guard let self else { return }
                self.apply(self.state.tick(at: self.now))
            }
            timer = t
            t.resume()
        }
    }
}
