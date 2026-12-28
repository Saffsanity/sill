import Foundation

/// A list this device keeps (the saved Macs, their groups, names and favorites, the Macs with Direct Wireless), the one way
/// Sill's windows read and write it. Each window (a StreamClient) has its own copy and stores the whole list, so a window
/// whose copy was older than what is stored took away what another window had stored since: a Mac just paired in one of two
/// windows on an iPad was gone from the list the next time the other window stored its own (2026-12-26). Now what one window
/// stores every other has at once, before anything else runs, so no copy is ever older than what is stored.
/// Pure: `Tests/checks/stored-list`. Main thread only.
final class StoredList<Value> {
    private struct Window {
        weak var owner: AnyObject?
        let take: (Value) -> Void
    }
    private let read: () -> Value
    private let write: (Value) -> Void
    private var windows: [Window] = []
    private var latest: Value?

    /// `read` and `write`: what is stored on the device, in the form every build before this one reads.
    init(read: @escaping () -> Value, write: @escaping (Value) -> Void) {
        self.read = read
        self.write = write
    }

    /// A window opens: what is stored now, its copy from here on; `take` gives it what another window stores. Held weakly:
    /// a window that is gone is told nothing.
    func join(_ window: AnyObject, take: @escaping (Value) -> Void) -> Value {
        windows.removeAll { $0.owner == nil || $0.owner === window }
        windows.append(Window(owner: window, take: take))
        return read()
    }

    /// `window` stores its copy, `value`, and every other window has it before this returns. Should one of them store
    /// something of its own as it takes it, the ones told after it are given that newer list, never the older one again.
    func store(_ value: Value, from window: AnyObject) {
        latest = value
        write(value)
        for other in windows {
            guard let owner = other.owner, owner !== window, let latest else { continue }
            other.take(latest)
        }
    }
}
