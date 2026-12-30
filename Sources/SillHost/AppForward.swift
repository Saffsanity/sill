import Foundation

/// An app and its window brought forward for a device's click, key, pick or menu, or a window's own button pressed: what is
/// asked, in which order, and when it stops. Each is a question to that app, which may be busy: its main thread answers in
/// milliseconds, or the call waits out its limit (1 s for the app, 0.5 s a window). Until 2026-12-30 they were asked on Sill's
/// main thread, where every device's taps, picks and window list wait behind them: an app that hangs held all of it for a
/// second, one that answers late for four and more (the active app, its windows, each one's title, the key window, the raise),
/// again at a click two seconds on. Now they are asked away from it (`AppReach`), and what the devices send to that window is
/// held until it has answered, as it was before.
///
/// Pure (Foundation), the calls themselves handed in: checked by `Tests/checks/app-forward`.
enum AppForward {
    /// Whether what is asked is still wanted. Another source chosen meanwhile ends it: an old window is not raised over the
    /// new one by an answer that comes late.
    final class Wanted: @unchecked Sendable {
        private let lock = NSLock()
        private var on = true
        var still: Bool { lock.lock(); defer { lock.unlock() }; return on }
        /// True for the first to end it.
        @discardableResult func end() -> Bool { lock.lock(); defer { on = false; lock.unlock() }; return on }
    }

    /// What is done with the window once its app has answered, in this order.
    enum Do { case key, raise }

    struct Came: Equatable {
        /// False: the app let a call run out its time, and nothing more was asked of it.
        var answered = true
        /// Accessibility has the window.
        var found = false
        var raised = false
    }

    /// One after the other, on the thread it is called on. `activate` nil: the app is in front already.
    static func run<Window>(_ steps: [Do], wanted: Wanted, activate: (() -> Bool)?, window: () -> Window?,
                            key: (Window) -> Void, raise: (Window) -> Bool) -> Came {
        var came = Came()
        guard wanted.still else { return came }
        if let activate { came.answered = activate() }
        guard came.answered, !steps.isEmpty, wanted.still, let w = window() else { return came }
        came.found = true
        for step in steps where wanted.still {
            switch step {
            case .key: key(w)
            case .raise: came.raised = raise(w)
            }
        }
        return came
    }

    /// How long input is held for an app that answers late, before it goes all the same: more than any answer within the
    /// limits takes (an app with a few windows), and an end if one never comes.
    static let longest: TimeInterval = 5

    /// `body` away from the caller's thread, waited for at most `limit`; then nil, and `body` goes on by itself, no longer wanted.
    static func away<T>(within limit: TimeInterval = longest, wanted: Wanted, on queue: DispatchQueue, _ body: @escaping () -> T) async -> T? {
        let open = Wanted()     // one answer, whichever comes first
        return await withCheckedContinuation { (done: CheckedContinuation<T?, Never>) in
            queue.async {
                let value = body()
                if open.end() { done.resume(returning: value) }
            }
            queue.asyncAfter(deadline: .now() + limit) {
                guard open.end() else { return }
                wanted.end()
                done.resume(returning: nil)
            }
        }
    }
}
