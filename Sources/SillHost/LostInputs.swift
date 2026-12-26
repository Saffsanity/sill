import Foundation

/// Counts a device's input that goes nowhere (LostInput), and says each cause once in a session (LostInputBook). From any
/// thread: input is dropped on the network's queue, the main actor, `sill.touch` and `sill.pad`.
enum LostInputs {
    private static let lock = NSLock()
    private static var book = LostInputBook()      // under `lock`

    /// `person` false: only counted, for what nobody would miss (a move, a key coming up).
    static func count(_ why: LostInput, from session: ObjectIdentifier? = nil, person: Bool = true) {
        Stats.shared.bump(why.rawValue)
        guard person else { return }
        lock.lock()
        let line = book.line(why, session)
        lock.unlock()
        if let line { print(line) }
    }

    /// A session begins, or is over.
    static func forget(_ session: ObjectIdentifier) {
        lock.lock(); defer { lock.unlock() }
        book.forget(session)
    }
}
