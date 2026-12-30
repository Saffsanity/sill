import CoreGraphics
import Foundation

// The check of FullScreenExit (README.md). Run from the repository's root: it reads the catalog and the coordinator.

typealias X = FullScreenExit
var passes = 0, fails = 0
func check(_ what: String, _ ok: Bool) {
    if ok { passes += 1 } else { fails += 1; if fails < 40 { print("FAIL \(what)") } }
}
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }

struct Win { var id: UInt32; var pid: Int32 = 7; var title = "A title"; var frame: CGRect }
func tab(_ w: Win) -> CatalogWindows.Tab {
    .init(id: w.id, pid: w.pid, x: w.frame.minX, y: w.frame.minY, width: w.frame.width, height: w.frame.height)
}

/// One display with a desktop and a full-screen Space, which shows while it has a window.
func spaces(showing full: Set<UInt32>, other: Set<UInt32> = []) -> MacSpaces {
    MacSpaces(screens: [.init(key: "Main", shown: full.isEmpty ? 1 : 2, spaces: [
        .init(id: 1, desktop: true, open: [9]), .init(id: 2, fullScreen: true, open: full), .init(id: 3, fullScreen: true, open: other)])])
}

/// The catalog's look, as WindowCatalog.refreshWindows takes its steps, around the real functions.
struct Catalog {
    var exit = X()
    var last: [CatalogWindows.Tab] = []
    var swaps: [UInt32: UInt32] = [:]
    var fullScreen: Set<UInt32> = []
    var listed: Set<UInt32> = [], away: Set<UInt32> = []
    var said: [X.Said] = []
    var raw: [UInt32: UInt32] = [:]

    /// `full`: the windows that fill the full-screen Space that shows, macOS's own for its slide too where it is there.
    /// `readable`: the window server says its Spaces. `hidden`: the watched window's app is.
    mutating func look(_ on: [Win], full: Set<UInt32>, exists: Set<UInt32>, watched: UInt32?, readable: Bool = true, hidden: Bool = false, now: Double) {
        let ids = Set(on.map(\.id)), was = fullScreen
        raw = CatalogWindows.tabSwaps(from: last, to: on.map(tab))
        let titled = Set(on.filter { !$0.title.isEmpty }.map(\.id))
        let next = exit.sift(raw, fullScreen: was, onScreen: ids, titled: titled,
                             tabs: X.tabs(titled: titled, filling: full, spaces: readable ? spaces(showing: full) : nil), now: now)
        swaps = CatalogWindows.mergedSwaps(existing: swaps, next: next, onScreen: ids, streaming: watched)
        fullScreen = full
        var visible = on.filter { !exit.hidden.contains($0.id) }
        let r = exit.follow(watched: watched, listed: watched.map { w in visible.contains { $0.id == w } } ?? false,
                            wasFullScreen: watched.map(was.contains) ?? false, exists: watched.map(exists.contains) ?? false, hidden: hidden,
                            followed: watched.map { next[$0] != nil } ?? false, now: now)
        away = []
        if r.keeps, let w = watched {
            visible.append(Win(id: w, frame: lastFrame(w)))
            away = [w]
        }
        if let s = r.said { said.append(s) }
        listed = Set(visible.map(\.id))
        last = visible.map(tab)
    }
    func lastFrame(_ id: UInt32) -> CGRect { last.first { $0.id == id }.map { rect($0.x, $0.y, $0.width, $0.height) } ?? .zero }
}

// MARK: The five of 2026-12-24, by the log

let whole = rect(0, 0, 2560, 1440), duo = rect(2560, 0, 1402, 850)
for (at, app, old, new, frame) in [("00:39:33.659", "Safari", 6460, 6905, whole), ("01:35:35.431", "Claude", 93, 7599, whole),
                                   ("01:54:52.034", "Claude", 93, 8033, whole), ("01:58:55.056", "Claude", 93, 8264, whole),
                                   ("02:09:17.704", "Google Chrome", 7067, 8418, duo)] as [(String, String, UInt32, UInt32, CGRect)] {
  for its in [[], [new]] as [Set<UInt32>] {        // macOS's own window, in the full-screen Space or in none: the log does not say
    var c = Catalog()
    let w = Win(id: old, frame: frame), macs = Win(id: new, title: "", frame: frame)
    c.look([w], full: [old], exists: [old], watched: old, now: 0)
    check("\(at): nothing before", c.exit == X() && c.listed == [old] && c.away.isEmpty && !c.exit.looksSoon(now: 0))
    c.look([macs], full: its, exists: [old, new], watched: old, now: 0.08)
    check("\(at) \(app): the tab rule alone goes to macOS's own window, as the log had it", c.raw == [old: new])
    check("\(at) \(app): not followed", c.swaps.isEmpty)
    check("\(at) \(app): the window stays listed, as one no screen shows, and macOS's own is no tile", c.listed == [old] && c.away == [old])
    check("\(at): said once", c.said == [.left])
    check("\(at): looked for again soon", c.exit.looksSoon(now: 0.08))
    for i in 1...8 {
        c.look([macs], full: its, exists: [old, new], watched: old, now: 0.08 + Double(i) * X.look)
        check("\(at): still so, look \(i)", c.swaps.isEmpty && c.listed == [old] && c.said.count == 1)
    }
    c.look([Win(id: old, frame: rect(0, 30, 1003, 582))], full: [], exists: [old], watched: old, now: 2.33)
    check("\(at) \(app): back, on a screen, and nothing else came of it", c.listed == [old] && c.away.isEmpty && c.swaps.isEmpty && c.exit.owed.isEmpty)
    if case .back(let s)? = c.said.last { check("\(at): after 2.25 s", abs(s - 2.25) < 0.001 && c.said.count == 2) } else { check("\(at): said to be back", false) }
  }
}

// MARK: Another tab

func sifted(_ held: Double, titled: Bool, full: Bool = true) -> [UInt32: UInt32] {
    var e = X()
    let first = e.sift([1: 2], fullScreen: full ? [1] : [], onScreen: [2], titled: titled ? [2] : [], tabs: [], now: 10)
    if !full { return first }
    check("nothing at the first look", first.isEmpty && e.owed[1] == X.Owed(to: 2, since: 10, titled: titled))
    return e.sift([:], fullScreen: [], onScreen: [2], titled: titled ? [2] : [], tabs: [], now: 10 + held)
}
check("an ordinary window's tab at once, with a title or not", sifted(0, titled: true, full: false) == [1: 2] && sifted(0, titled: false, full: false) == [1: 2])
check("a tab with a title after a second", sifted(0.99, titled: true).isEmpty && sifted(1.0, titled: true) == [1: 2])
check("one without after three", sifted(2.99, titled: false).isEmpty && sifted(3.0, titled: false) == [1: 2])
check("longer than macOS's own was seen, sooner than the window is given up", X.untitledHolds > 2.45 && X.untitledHolds + 2 * X.look < X.longest)
do {
    var e = X()
    _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [], tabs: [], now: 0)
    check("macOS's own is hidden", e.hidden == [2])
    check("its title came: a tab, a second after it came", e.sift([:], fullScreen: [], onScreen: [2], titled: [2], tabs: [], now: 1.2) == [1: 2] && e.owed.isEmpty)
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [2], tabs: [], now: 0)
    check("one with a title is a tile", e.hidden.isEmpty && !e.owed.isEmpty)
    check("the window is back: nothing owed", e.sift([:], fullScreen: [], onScreen: [1, 2], titled: [1, 2], tabs: [], now: 5).isEmpty && e.owed.isEmpty)
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [2], tabs: [], now: 0)
    check("what took its place is gone: nothing owed", e.sift([:], fullScreen: [], onScreen: [], titled: [], tabs: [], now: 5).isEmpty && e.owed.isEmpty)
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [2], tabs: [], now: 0)
    check("seen again, it counts from the first look", e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [2], tabs: [], now: 1.0) == [1: 2])
    // A chain: the window's tab gives way to a third.
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [2], tabs: [], now: 0)
    check("a third in the second's place counts afresh", e.sift([2: 3], fullScreen: [2], onScreen: [3], titled: [3], tabs: [], now: 0.9).isEmpty && e.owed[1] == X.Owed(to: 3, since: 0.9, titled: true))
    check("and is followed from the first", e.sift([:], fullScreen: [], onScreen: [3], titled: [3], tabs: [], now: 1.95) == [1: 3, 2: 3])
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [], tabs: [], now: 0)
    check("one that waits, in no full screen itself, gives way at once; the first waits on", e.sift([2: 3], fullScreen: [], onScreen: [3], titled: [3], tabs: [], now: 0.5) == [2: 3]
          && e.owed == [1: X.Owed(to: 3, since: 0.5, titled: true)])
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [], tabs: [], now: 0)
    check("seen as new at the next look, in no full screen any more: still not followed", e.sift([1: 2], fullScreen: [], onScreen: [2], titled: [], tabs: [], now: 0.25).isEmpty
          && e.owed[1] == X.Owed(to: 2, since: 0, titled: false))
    e = X(); _ = e.follow(watched: 1, listed: false, wasFullScreen: true, exists: true, hidden: false, followed: false, now: 0)
    check("nor what comes while the window is on its way", e.sift([1: 3], fullScreen: [], onScreen: [3], titled: [], tabs: [], now: 0.5).isEmpty && e.owed[1]?.to == 3)
    e = X()
    check("another window's is its own", e.sift([1: 2, 5: 6], fullScreen: [1], onScreen: [2, 6], titled: [6], tabs: [], now: 0) == [5: 6])
}

// A window that is surely the app's own in full screen: at once.
do {
    let s = spaces(showing: [2, 3], other: [4])
    check("sure: with a title, filling the full-screen Space that shows", X.tabs(titled: [2, 4, 5], filling: [2, 3, 4, 5], spaces: s) == [2])
    check("not one that fills nothing", X.tabs(titled: [2, 3], filling: [3], spaces: s) == [3])
    check("none where the Spaces cannot be read", X.tabs(titled: [2], filling: [2], spaces: nil).isEmpty)
    check("nor while a desktop shows", X.tabs(titled: [4, 9], filling: [4, 9], spaces: spaces(showing: [], other: [4])).isEmpty)
    var e = X()
    check("followed at the look that finds it, nothing owed", e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [2], tabs: [2], now: 0) == [1: 2]
          && e.owed.isEmpty && e.hidden.isEmpty && !e.looksSoon(now: 0))
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [], tabs: [], now: 0)
    check("its title came: at once then", e.sift([:], fullScreen: [], onScreen: [2], titled: [2], tabs: [2], now: 0.25) == [1: 2] && e.owed.isEmpty)
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [2], tabs: [], now: 0)
    check("not once the window is back", e.sift([:], fullScreen: [], onScreen: [1, 2], titled: [1, 2], tabs: [1, 2], now: 0.25).isEmpty && e.owed.isEmpty)
    var c = Catalog()
    c.look([Win(id: 1, frame: whole)], full: [1], exists: [1], watched: 1, now: 0)
    c.look([Win(id: 2, frame: whole)], full: [2], exists: [1, 2], watched: 1, now: 2)
    check("the catalog: the next tab, and the last one no tile, not waited for", c.swaps == [1: 2] && c.listed == [2] && c.away.isEmpty && c.said.isEmpty && c.exit == X())
}

// MARK: The watched window

do {
    func step(_ e: inout X, _ now: Double, listed: Bool = false, was: Bool = false, exists: Bool = true, hidden: Bool = false, followed: Bool = false,
              watched: UInt32? = 1) -> (Bool, X.Said?) {
        let r = e.follow(watched: watched, listed: listed, wasFullScreen: was, exists: exists, hidden: hidden, followed: followed, now: now)
        return (r.keeps, r.said)
    }
    var e = X()
    check("one never in full screen is not kept", step(&e, 0) == (false, nil) && e.lost == nil && e.leaving == nil)
    check("one that was is", step(&e, 0, was: true) == (true, .left) && e.leaving?.window == 1)
    check("up to four seconds", step(&e, 3.99) == (true, nil))
    check("then given up", step(&e, 4) == (false, .gaveUp) && e.lost == 1 && e.leaving == nil)
    check("and stays so, whatever the last look said", step(&e, 5, was: true) == (false, nil) && e.lost == 1)
    check("until it is listed", step(&e, 6, listed: true) == (false, nil) && e.lost == nil)
    check("looked for at the usual pace again", !e.looksSoon(now: 6))
    e = X(); _ = step(&e, 0, was: true)
    check("closed on the way: gone at once", step(&e, 0.25, exists: false) == (false, nil) && e.lost == 1 && e.leaving == nil)
    e = X()
    check("closed in full screen: gone at the first look", step(&e, 0, was: true, exists: false) == (false, nil) && e.lost == 1)
    e = X()
    check("its app hidden in full screen: gone at the first look, and said", step(&e, 0, was: true, hidden: true) == (false, .hidden) && e.lost == 1 && e.leaving == nil)
    check("said once, and at the usual pace", step(&e, 2, hidden: true) == (false, nil) && e.lost == 1 && !e.looksSoon(now: 2))
    check("shown again: as any window", step(&e, 4, listed: true) == (false, nil) && e.lost == nil)
    e = X(); _ = step(&e, 0, was: true)
    check("hidden on the way: gone at once", step(&e, 0.25, hidden: true) == (false, .hidden) && e.lost == 1 && e.leaving == nil)
    e = X()
    check("an ordinary window's app hidden: the old rule's, and nothing said", step(&e, 0, hidden: true) == (false, nil) && e.lost == nil)
    e = X()
    check("closed as its app hides: closed", step(&e, 0, was: true, exists: false, hidden: true) == (false, nil) && e.lost == 1)
    e = X()
    check("on a screen still, its app about to be hidden: listed", step(&e, 0, listed: true, was: true, hidden: true) == (false, nil) && e.lost == nil)
    e = X()
    check("an ordinary window closed: the old rule's", step(&e, 0, exists: false) == (false, nil) && e.lost == nil)
    e = X(); _ = step(&e, 0, was: true)
    check("back", step(&e, 1.25, listed: true) == (false, .back(1.25)))
    check("looked at closely a moment longer", e.looksSoon(now: 1.25) && e.looksSoon(now: 2.7) && !e.looksSoon(now: 2.75))
    e = X(); _ = step(&e, 0, was: true)
    check("its next tab followed: not kept, not lost", step(&e, 1, followed: true) == (false, nil) && e.leaving == nil && e.lost == nil)
    e = X(); _ = step(&e, 0, was: true)
    check("another watched: its own rule", step(&e, 1, watched: 2) == (false, nil) && e.leaving == nil)
    e = X(); _ = step(&e, 0, was: true); _ = step(&e, 4)
    check("another watched: no longer lost", step(&e, 5, listed: true, watched: 2) == (false, nil) && e.lost == nil)
    e = X(); _ = step(&e, 0, was: true); _ = step(&e, 4)
    check("one picked after a lost one, off every list at its first look: waited for all the same", step(&e, 5, was: true, watched: 2) == (true, .left)
          && e.leaving?.window == 2 && e.lost == nil)
    e = X(); _ = step(&e, 0, was: true)
    check("none watched: nothing", step(&e, 1, watched: nil) == (false, nil) && e == X())
    e = X()
    check("every window is asked for: only for one off the screen that was in full screen, or is on its way",
          e.asks(watched: 1, fullScreen: [1], onScreen: []) && !e.asks(watched: 1, fullScreen: [1], onScreen: [1])
          && !e.asks(watched: 1, fullScreen: [2], onScreen: []) && !e.asks(watched: nil, fullScreen: [1], onScreen: []))
    _ = step(&e, 0, was: true)
    check("on its way", e.asks(watched: 1, fullScreen: [], onScreen: []) && !e.asks(watched: 2, fullScreen: [], onScreen: []))
    e = X(); _ = e.sift([1: 2], fullScreen: [1], onScreen: [2], titled: [], tabs: [], now: 0)
    check("looked at closely while something waits", e.looksSoon(now: 0))
}

// MARK: It rests

do {
    var r = X.Rest()
    let a = rect(0, 30, 1000, 600)
    check("one look says nothing", !r.rests(frame: a, fullScreen: false, elapsed: 0))
    check("two alike do", r.rests(frame: a, fullScreen: false, elapsed: 0.1))
    r = X.Rest(); _ = r.rests(frame: a, fullScreen: false, elapsed: 0)
    check("on the move it does not", !r.rests(frame: a.offsetBy(dx: 0, dy: 40), fullScreen: false, elapsed: 0.1) && r.rests(frame: a.offsetBy(dx: 0, dy: 40), fullScreen: false, elapsed: 0.2))
    r = X.Rest(); _ = r.rests(frame: a, fullScreen: true, elapsed: 0)
    check("nor while Accessibility says full screen", !r.rests(frame: a, fullScreen: true, elapsed: 0.1) && r.rests(frame: a, fullScreen: false, elapsed: 0.2))
    r = X.Rest(); _ = r.rests(frame: nil, fullScreen: false, elapsed: 0)
    check("nor with no frame", !r.rests(frame: nil, fullScreen: false, elapsed: 0.1))
    check("a second and a half at most", !r.rests(frame: nil, fullScreen: true, elapsed: 1.49) && r.rests(frame: nil, fullScreen: true, elapsed: 1.5))
}

// MARK: A start tried again

typealias A = X.Again
check("the log's error, and no other", A.passes(domain: "CoreGraphicsErrorDomain", code: 1003) && !A.passes(domain: "CoreGraphicsErrorDomain", code: 1001)
      && !A.passes(domain: "com.apple.ScreenCaptureKit.SCStreamErrorDomain", code: 1003))
check("three more tries", (1...5).map { A.wait(tries: $0, passes: true, open: true, picked: false) } == [0.3, 0.6, 1.0, nil, nil] && A.wait(tries: 0, passes: true, open: true, picked: false) == nil)
check("over more than macOS's slide, in under two seconds", A.waits.reduce(0, +) > 1.5 && A.waits.reduce(0, +) < 2)
check("never for another error, a window that is gone, or past a pick", A.wait(tries: 1, passes: false, open: true, picked: false) == nil
      && A.wait(tries: 1, passes: true, open: false, picked: false) == nil && A.wait(tries: 1, passes: true, open: true, picked: true) == nil)
check("its line", A.line("Safari — A", error: "E", wait: 0.3, tries: 1) == "Could not start streaming Safari — A: E. Trying again in 0.3 s (1 of 3).")
check("the lines", X.line(.left, app: "Claude", window: 93) == "Full screen: Claude's window 93 left every list as the Mac's full screen changed; its picture stays until a screen shows it again."
      && X.line(.back(1.1304), app: "Claude", window: 93) == "Full screen: Claude's window 93 is back after 1130 ms."
      && X.line(.hidden, app: "Claude", window: 93) == "Full screen: Claude was hidden, and its window 93 in full screen with it."
      && X.line(.gaveUp, app: "Claude", window: 93) == "Full screen: Claude's window 93 did not come back in 4 s."
      && X.notATab(app: "Claude", window: 93, by: 7599, titled: false) == "Full screen: Claude's window 7599, untitled, is where window 93 was; not followed as its next tab unless it stays."
      && X.notATab(app: "Claude", window: 93, by: 7599, titled: true) == "Full screen: Claude's window 7599 is where window 93 was; not followed as its next tab unless it stays.")

// MARK: Random exits

struct Random: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
var cameBack = 0, closed = 0, putAway = 0, tabs = 0, atOnce = 0, hid = 0
for seed in 0..<20_000 {
    var g = Random(state: UInt64(seed) &* 2654435761 &+ 11)
    var c = Catalog()
    let frame = [whole, duo].randomElement(using: &g)!, w = Win(id: 1, frame: frame), other = Win(id: 9, pid: 8, frame: rect(10, 40, 800, 600))
    let kind = Int.random(in: 0..<5, using: &g)
    let slide = Double.random(in: 0.2...3.5, using: &g)
    let macsFrom = Double.random(in: 0...0.3, using: &g), macsTo = macsFrom + Double.random(in: 0.1...2.4, using: &g)
    let titled = Bool.random(using: &g), readable = Int.random(in: 0..<4, using: &g) > 0, macsFills = Bool.random(using: &g)
    let hides = Double.random(in: 0..<slide, using: &g)
    var now = 0.0, followedAt: Double?, lostAt: Double?
    c.look([w, other], full: [1], exists: [1, 9], watched: 1, now: now)
    let start = Double.random(in: 0.01...2, using: &g)
    now = start
    while now < start + 7 {
        let t = now - start
        var on = [other], exists: Set<UInt32> = [1, 9], full: Set<UInt32> = []
        switch kind {
        case 0:     // out of full screen, macOS's own window in its place for a part of it
            if t >= slide { on.append(Win(id: 1, frame: rect(0, 30, 1003, 582))) }
            if t >= macsFrom, t < macsTo { on.append(Win(id: 2, title: "", frame: frame)); if macsFills { full = [2] } }
        case 4:     // the same, and its app hidden before it is back
            if t >= macsFrom, t < macsTo, t < hides { on.append(Win(id: 2, title: "", frame: frame)); if macsFills { full = [2] } }
        case 1:     // closed
            exists = [9]
            if t < macsTo { on.append(Win(id: 2, title: "", frame: frame)) }
        case 2: break       // put away, open still
        default: on.append(Win(id: 2, title: titled ? "Another" : "", frame: frame)); full = [2]       // a tab
        }
        c.look(on, full: full, exists: exists, watched: 1, readable: readable, hidden: kind == 4 && t >= hides, now: now)
        if c.swaps[1] != nil, followedAt == nil { followedAt = t; break }
        if c.exit.lost == 1, lostAt == nil { lostAt = t; break }
        check("seed \(seed): the watched window is listed at \(t)", c.listed.contains(1))
        check("seed \(seed): macOS's own window is no tile at \(t)", !((kind == 0 || kind == 4) && t < slide && c.listed.contains(2)))
        now += c.exit.looksSoon(now: now) ? X.look : 2
    }
    switch kind {
    case 0:
        check("seed \(seed): back after \(slide), nothing followed (\(String(describing: followedAt))), nothing lost (\(String(describing: lostAt)))", followedAt == nil && lostAt == nil && c.listed.contains(1) && c.away.isEmpty)
        if c.said.count == 2 { cameBack += 1 }
        check("seed \(seed): seen back within a look", c.said.compactMap { if case .back(let s) = $0 { return s } else { return nil } }.allSatisfy { $0 >= slide - 0.001 && $0 < slide + X.look + 0.001 })
    case 1: check("seed \(seed): closed: gone at the first look", lostAt == 0); closed += 1
    case 2: check("seed \(seed): put away: given up at four seconds", lostAt.map { $0 >= X.longest && $0 < X.longest + X.look + 0.001 } == true); putAway += 1
    case 4: check("seed \(seed): hidden at \(hides): gone at the next look", lostAt.map { $0 >= hides && $0 < hides + X.look + 0.001 } == true && c.said.last == .hidden); hid += 1
    case 3 where titled && readable: check("seed \(seed): a tab in full screen: at the first look", followedAt == 0 && lostAt == nil && c.said.isEmpty); atOnce += 1
    default:
        let holds = titled ? X.tabHolds : X.untitledHolds
        check("seed \(seed): a tab that stays is followed", lostAt == nil && followedAt.map { $0 >= holds && $0 < holds + X.look + 0.001 } == true); tabs += 1
    }
}
check("the exits had something in them: \(cameBack) back, \(closed) closed, \(putAway) put away, \(hid) hidden, \(atOnce) tabs at once, \(tabs) in time",
      cameBack > 3000 && closed > 3000 && putAway > 3000 && hid > 3000 && atOnce > 1000 && tabs > 2000)

// MARK: The host goes by it

let root = FileManager.default.currentDirectoryPath
func text(_ p: String) -> String { (try? String(contentsOfFile: root + "/" + p, encoding: .utf8)) ?? "" }
let host = text("Sources/SillHost/StreamCoordinator.swift"), catalog = text("Sources/SillHost/WindowCatalog.swift")
func within(_ a: String, _ b: String, _ t: String, _ has: [String]) -> Bool {
    guard let from = t.range(of: a), let to = t.range(of: b, range: from.upperBound..<t.endIndex) else { return false }
    var at = from.upperBound
    for h in has { guard let r = t.range(of: h, range: at..<to.lowerBound) else { return false }; at = r.upperBound }
    return true
}
check("the catalog sifts every tab switch before anything goes by it", within("func refreshWindows(", "private func lookAtWindows(", catalog,
      ["let there = CatalogWindows.look(onScreen: shown, all: [], spaces: spaces,", "let seenSwaps = CatalogWindows.tabSwaps(", "let swaps = exit.sift(seenSwaps, fullScreen: wasFullScreen,",
       "tabs: FullScreenExit.tabs(titled: titled, filling: Set(there.fullScreen.keys), spaces: spaces), now: now)", "var staged = stagedWindowID"]))
check("whether its app is hidden is asked for the watched window alone, off every screen, and handed on", within("fullScreen = look.fullScreen\n", "private func lookAtWindows(", catalog,
      ["let hiddenApp = asksForLeaving && leaver?.owningApplication.map { NSRunningApplication(processIdentifier: $0.processID)?.isHidden == true } ?? false",
       "exit.follow(watched: watched", "hidden: hiddenApp,"]))
check("what is kept is kept once the look is applied, the watched window listed and marked as away before the tabs are remembered",
      within("appliedSeq = seq\n", "private func lookAtWindows(", catalog, ["let hidden = exit.hidden\n        visible.removeAll { hidden.contains($0.windowID) }", "exit.follow(watched: watched",
      "visible.append(leaver)\n            away.insert(leaver.windowID)", "fullScreenExit = exit\n", "lastTabs = visible.map(Self.tab)"]))
check("it is found among every window", catalog.contains("if staged != nil || asksForAll || asksForLeaving || asksForMinimized {"))
check("the catalog looks sooner meanwhile", catalog.contains("await nap(soon ? .seconds(FullScreenExit.look) : Self.pollInterval, watching: !soon)"))
check("one given up is not held by the looks of before", host.contains("if catalog.fullScreenExit.lost != id,\n                       WindowRestore.keepsStreaming("))
check("the picture is made again once the window rests, and not in full screen again", within("private func restartForFullScreen()", "private func bringSpaceForward(", host,
      ["if asItIs != nil, catalog.fullScreen[id] == nil {", "await restsOutOfFullScreen(id)", "await catalog.refreshWindows()", "catalog.fullScreen[id] == nil else { return }", "await select(active)"]))
check("a touch in the middle of the slide raises nothing until the window is there", within("private func comesBack(_ w: SCWindow, at now", "private func landsElsewhere()", host,
      ["while self.catalog.fullScreenExit.leaving?.window == w.windowID,", "guard self.active == .window(w.windowID) else { return }", "let came = await self.bringSpaceForward(w)"]))
check("each of a window's three failed starts is tried again", host.components(separatedBy: "await startWindowAgain(").count - 1 == 3)
check("a try looks at the windows afresh, and the lock is asked after every wait", within("private func startWindowAgain(", "private func startPipeline(", host,
      ["await catalog.refreshWindows()", "if !lockAllowed.windows { await lockedMidSwitch(.window(id)); return }", "await catalog.resolveWindow(id: id)",
       "if !lockAllowed.windows { await lockedMidSwitch(.window(id)); return }", "try await startPipeline(", "active = .none"]))
check("a pick meanwhile is kept", host.contains("if let r = restartOf ?? startingAgain, source != r"))

print("\(passes) passed, \(fails) failed; \(cameBack) back, \(closed) closed, \(putAway) put away, \(hid) hidden, \(atOnce) tabs at once, \(tabs) in time")
exit(fails == 0 ? 0 : 1)
