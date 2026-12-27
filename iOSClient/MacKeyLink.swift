import Combine
import Foundation
import StreamProtocol

/// This device's side of the keys that its Mac does itself (kind 67, StreamProtocol's MacKeys.swift): which of them the
/// connected Mac does now, how its toggles stand, and each ask with its answer. It draws nothing. The key row shows a key
/// only while `offered` has it, presses it with `press`, and its editor reads the person's shortcuts with `look`.
///
/// An object of its own, so that a change here redraws the keys and not the screen around them. Main thread only.
///
///     client.macKeys.press(.soundOutput) { answer in … answer?.say … }        // "Studio Display"
///     client.macKeys.look(.shortcut) { answer in … answer?.items … }
///     client.macKeys.press(.shortcut, with: id) { … }
///
/// `Tests/checks/mac-keys`.
final class MacKeyLink: ObservableObject {
    /// What the Mac's last window list named (`WindowList.macKeys`); nil from a Mac before the keys, a locked one, and
    /// while there is no Mac.
    @Published private(set) var offered: [String]?
    /// Each toggle as the Mac last said it; none for one not asked about in this session.
    @Published private(set) var on: [MacKey: Bool] = [:]

    /// No Mac's, for the rows that are only drawn.
    static let none = MacKeyLink()

    /// Sends an ask to the Mac: StreamClient's.
    var send: ((MacKeyAsk) -> Void)?
    /// Runs `then` in so many seconds; checks bring their own clock.
    var after: (Double, @escaping () -> Void) -> Void = { DispatchQueue.main.asyncAfter(deadline: .now() + $0, execute: $1) }

    /// One ask's answer; nil when none came in time or the session ended first.
    typealias Then = (MacKeyAnswer?) -> Void
    private var waiting: [Int: (key: MacKey, then: Then)] = [:]
    private var last = 0

    /// How long an answer may take. The Mac answers most keys at once; a list of shortcuts takes it a few seconds, a disk as
    /// long as it writes, and a color as long as the person looks for one (nil: until the session ends).
    static func patience(_ key: MacKey) -> Double? {
        switch key {
        case .pickColor: return nil
        case .ejectDisks: return 180
        case .shortcut: return 20
        default: return 12
        }
    }

    func offers(_ key: MacKey) -> Bool { key.offered(by: offered) }

    /// Presses a key. Nothing goes to a Mac that does not offer it: the answer is nil at once. `on` for a toggle: what it
    /// should be, else the other way from how it stands here.
    func press(_ key: MacKey, with: String? = nil, on wanted: Bool? = nil, then: @escaping Then = { _ in }) {
        ask(key, look: nil, with: with, on: wanted ?? (key.isToggle ? on[key].map { !$0 } : nil), then)
    }

    /// Asks how a key stands (`on`, `say`) or what it can be given (`items`); nothing is done on the Mac.
    func look(_ key: MacKey, then: @escaping Then = { _ in }) { ask(key, look: true, with: nil, on: nil, then) }

    private func ask(_ key: MacKey, look: Bool?, with: String?, on wanted: Bool?, _ then: @escaping Then) {
        guard offers(key), let send else { then(nil); return }
        last += 1
        let n = last
        waiting[n] = (key, then)
        send(MacKeyAsk(key: key.rawValue, n: n, look: look, with: with, on: wanted))
        if let patience = Self.patience(key) {
            after(patience) { [weak self] in self?.waiting.removeValue(forKey: n)?.then(nil) }
        }
    }

    /// The Mac's window list came.
    func listed(_ keys: [String]?) { if offered != keys { offered = keys } }

    /// The Mac's kind 67: an ask's answer, or a toggle that something else changed.
    func received(_ answer: MacKeyAnswer) {
        let asked = answer.n.flatMap { waiting[$0] }
        // An answer to nothing that waits (it came too late) still says how a toggle stands.
        if let key = MacKey(rawValue: answer.key), key.isToggle, let now = answer.on, on[key] != now { on[key] = now }
        guard let n = answer.n, let asked, asked.key.rawValue == answer.key else { return }
        waiting[n] = nil
        asked.then(answer)
    }

    /// The session ended: nothing of that Mac's stays, and nobody waits for it.
    func ended() {
        if offered != nil { offered = nil }
        if !on.isEmpty { on = [:] }
        let left = waiting.sorted { $0.key < $1.key }
        waiting = [:]
        for (_, ask) in left { ask.then(nil) }
    }
}
