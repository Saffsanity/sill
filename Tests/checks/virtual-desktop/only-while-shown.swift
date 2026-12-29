import Foundation

/// VirtualDesktopLife as it was until 2026-12-24 (5590de9a8), its code alone, without comments and lines: the rule that
/// Settings' "Remove it when no device shows it" brings back. main.swift runs it beside the new one with `stays` off over the
/// same 5,000 random sessions, whose every decision must be the same. Frozen: it changes only if that rule is changed on purpose
/// (2026-12-25: HDR turned on or off, which main has since 2026-12-23; 2026-12-29: a swap's new display has its own 2 s as
/// the main one, as the new rule's).
struct LifeBefore: Equatable {
    static let spacing: Double = 3
    static let perMinute = 10
    static let minute: Double = 60
    static let mainAfter: Double = 2
    static let handBacksMax = 3
    struct Seen: Equatable {
        var switchOn = false
        var shown = false
        var locked = false
        var offConsole = false
        var available = true
        var guardHolds = false
        var exists = false
        var isMain = false
        var realScreens = 1
        var shares = false
        var remakes = false
        var inPlace = false
    }
    enum Role: Equatable { case headless, virtualDesktop }
    enum Why: Equatable {
        case grace
        case switchedOff
        case offConsole
        case main
        case shares
        case hdr
    }
    enum Change: Equatable {
        case make
        case remove(Why)
        case swap(Why)
        case inPlace(Why)
    }
    enum Decision: Equatable {
        case idle
        case headless
        case keep(until: Double?)
        case make
        case handBack
        case remove(Why)
        case swap(Why)
        case inPlace(Why)
        case spaced(Change, until: Double)
    }
    private(set) var role: Role?
    private(set) var madeAt: Double?
    private(set) var lastShown: Double?
    private(set) var wasShown = false
    private(set) var unlockedAt: Double?
    private(set) var wasLocked = false
    private(set) var realSince: Double?
    private var lastReal: Int?
    private(set) var mainSince: Double?
    private(set) var handBacks = 0
    private(set) var handBackRefused = false
    private(set) var changes: [Double] = []
    var graceSeconds: Double
    init(grace: Double) { graceSeconds = grace }
    mutating func look(_ s: Seen, at now: Double) -> Decision {
        if s.shown || wasShown { lastShown = now }
        wasShown = s.shown
        if wasLocked, !s.locked { unlockedAt = now }
        wasLocked = s.locked
        if s.realScreens > 0 {
            if (lastReal ?? 0) == 0 { realSince = now }
        } else {
            realSince = nil
        }
        lastReal = s.realScreens
        if s.exists, s.isMain, s.realScreens > 0 {
            if mainSince == nil { mainSince = now }
        } else {
            mainSince = nil
        }
        if !s.exists {
            role = nil
        } else if s.realScreens == 0 || role == nil {
            role = .headless
        } else if role == .headless, shownBesideAScreen(s), !s.isMain || !mayHandBack {
            role = .virtualDesktop
        }
        guard s.exists else {
            guard s.realScreens > 0, s.shown, s.switchOn, s.available, !s.locked, !s.offConsole, !s.guardHolds else { return .idle }
            return spaced(.make, now: now)
        }
        guard role == .virtualDesktop else { return .headless }
        if s.offConsole { return .remove(.offConsole) }
        if s.isMain, !s.shown {
            let due = (realSince ?? now) + Self.mainAfter
            return now >= due ? spaced(.remove(.main), now: now) : .keep(until: due)
        }
        if s.isMain, s.switchOn, mayHandBack {
            let due = max(realSince ?? now, mainSince ?? now) + Self.mainAfter
            return now >= due ? .handBack : .keep(until: due)
        }
        if s.locked { return .keep(until: nil) }
        if !s.switchOn { return spaced(.remove(.switchedOff), now: now) }
        if s.remakes, s.inPlace, s.available { return spaced(.inPlace(.hdr), now: now) }
        if s.remakes { return spaced(s.shown && s.available && !s.guardHolds ? .swap(.hdr) : .remove(.hdr), now: now) }
        if s.shares { return spaced(.remove(.shares), now: now) }
        if s.shown { return .keep(until: nil) }
        let end = max(lastShown ?? madeAt ?? now, unlockedAt ?? -Double.infinity) + graceSeconds
        return now >= end ? spaced(.remove(.grace), now: now) : .keep(until: end)
    }
    private var mayHandBack: Bool { !handBackRefused && handBacks < Self.handBacksMax }
    private func shownBesideAScreen(_ s: Seen) -> Bool {
        s.exists && s.realScreens > 0 && s.switchOn && s.shown && !s.locked && !s.offConsole
    }
    func handsBackAtMake(_ s: Seen) -> Bool { s.isMain && s.realScreens > 0 && mayHandBack }
    func staysInstead(_ s: Seen) -> Bool { role == .headless && shownBesideAScreen(s) && s.isMain && mayHandBack }
    mutating func handedBack(took: Bool) {
        handBacks += 1
        if !took { handBackRefused = true }
        mainSince = nil
    }
    mutating func made(_ role: Role, at now: Double) {
        self.role = role
        madeAt = now
        handBacks = 0
        mainSince = nil
        handBackRefused = false
        record(now)
    }
    mutating func removed(at now: Double) {
        role = nil
        record(now)
    }
    var nextAllowed: Double {
        var t = -Double.infinity
        if let last = changes.last { t = last + Self.spacing }
        if changes.count >= Self.perMinute { t = max(t, changes[changes.count - Self.perMinute] + Self.minute) }
        return t
    }
    func startWait(at now: Double) -> Double {
        let left = nextAllowed - now
        return left > 0 && left <= Self.spacing ? left : 0
    }
    /// Another took its place (2026-12-25): the old one's going, a change of its own.
    mutating func swapped(at now: Double) { record(now) }
    mutating func changedInPlace(at now: Double) { record(now) }

    private func spaced(_ c: Change, now: Double) -> Decision {
        let next = nextAllowed
        guard now >= next else { return .spaced(c, until: next) }
        switch c {
        case .make: return .make
        case .remove(let why): return .remove(why)
        case .swap(let why): return .swap(why)
        case .inPlace(let why): return .inPlace(why)
        }
    }
    private mutating func record(_ t: Double) {
        changes.append(t)
        if changes.count > Self.perMinute { changes.removeFirst(changes.count - Self.perMinute) }
    }
}
