// The Desktop button takes the Mac back from an app in its full screen (DesktopReturn; Noah, 2026-12-23), compiled with
// MacSpaces as one module (module.txt, ../module.py).
import Foundation

var passes = 0, fails = 0
func check(_ what: @autoclosure () -> String, _ ok: Bool, line: Int = #line) {
    if ok { passes += 1 } else { fails += 1; if fails <= 40 { print("FAIL \(what()) (line \(line))") } }
}
typealias S = MacSpaces.Space
typealias R = DesktopReturn
func desk(_ id: UInt64, _ open: Set<UInt32> = []) -> S { S(id: id, desktop: true, open: open) }
func full(_ id: UInt64, _ open: Set<UInt32>) -> S { S(id: id, fullScreen: true, open: open) }
func mac(_ screens: (String, UInt64, [S])...) -> MacSpaces { MacSpaces(screens: screens.map { .init(key: $0.0, shown: $0.1, spaces: $0.2) }) }

// Noah's case: four desktops, the app opened from the third. Its own Space (90) is beside the first, where it went full screen.
let four = [desk(1, [10]), full(90, [100, 101]), desk(2, [20]), desk(3, [30, 31, 32, 99]), desk(4, [40, 99])]
let third = mac(("A", 3, four)), inApp = mac(("A", 90, four))
let last = third.desktops(after: [:])
check("the desktop a display showed last: the third", last == ["A": 3] && inApp.desktops(after: last) == ["A": 3])

var r = R()
check("nothing picked: nothing to go back from", r.returns(inApp, stop: "A", leaving: nil).isEmpty && r.returns(inApp, stop: "A", leaving: 100).isEmpty)
r.picked(100, in: third, front: [77, 31, 30, 99])
check("picked: the display is marked, with the desktop and its windows, front to back: \(r)", r.opened == ["A": .init(spaces: [90], desktop: 3, front: [31, 30, 99])])
check("while the app streams, the press goes back", r.returns(inApp, stop: "A", leaving: 100) == ["A"])
check("and when the Desktop shows it", r.returns(inApp, stop: "A", leaving: nil) == ["A"])
check("whichever display the Desktop is on, while the app streams", r.returns(inApp, stop: "B", leaving: 100) == ["A"] && r.returns(inApp, stop: nil, leaving: 100) == ["A"])
check("not when the Desktop shows another display: that press steps", r.returns(inApp, stop: "B", leaving: nil).isEmpty)
check("not once a desktop shows (a swipe, the app out of full screen)", r.returns(third, stop: "A", leaving: 100).isEmpty && r.returns(third, stop: "A", leaving: nil).isEmpty)
let together = mac((R.together, 90, four))
var t = R(); t.picked(100, in: mac((R.together, 3, four)), front: [])
check("the displays' Spaces together: whichever stop", t.returns(together, stop: "B", leaving: nil) == [R.together])

func way(_ r: R, _ spaces: MacSpaces, _ last: [String: UInt64], _ listed: [UInt32]) -> R.Going? { r.way("A", in: spaces, last: last, listed: listed) }
let w = way(r, inApp, last, [30, 31, 32, 99, 10, 100])
check("the way: the third desktop, by the window that was in front there, then the next: \(String(describing: w))", w?.desktop == 3 && w?.windows == [31, 30])
check("a window open on every desktop brings none, one no device's list has is no window to bring", way(r, inApp, last, [99, 20])?.windows == [])
check("the front ones first, then any other there", way(r, inApp, last, [32, 30])?.windows == [30, 32])
var far = r; far.picked(100, in: third, front: [])
check("none known to be in front: any there, in the list's order", way(far, inApp, last, [32, 30, 31])?.windows == [32, 30])
// Swiped out, to the fourth, and back into the app: the desktop shown last, not the first one's windows.
let after = mac(("A", 4, four)).desktops(after: last)
check("the desktop shown last, when the person went elsewhere meanwhile", way(r, inApp, after, [40, 30])?.desktop == 4 && way(r, inApp, after, [40, 30])?.windows == [40])
let removed = mac(("A", 90, [desk(1, [10, 31]), full(90, [100]), desk(2, [20])]))
check("the third removed meanwhile: the nearest on the app's left, and a window there", way(r, removed, last, [10, 20])?.desktop == 1 && way(r, removed, last, [10, 20])?.windows == [10])
check("a display with no desktop, or gone: no way", way(r, mac(("A", 90, [full(90, [100])])), last, []) == nil && r.way("B", in: inApp, last: last, listed: []) == nil)
check("and no press there goes back", r.returns(mac(("A", 90, [full(90, [100])])), stop: "A", leaving: 100).isEmpty)

// One app from another.
let twoApps = four + [full(91, [200])]
var chain = R(); chain.picked(100, in: mac(("A", 3, twoApps)), front: [30]); chain.picked(200, in: mac(("A", 90, twoApps)), front: [100])
check("one picked from another: the desktop before both", chain.opened == ["A": .init(spaces: [90, 91], desktop: 3, front: [30])]
      && chain.returns(mac(("A", 91, twoApps)), stop: "A", leaving: nil) == ["A"] && way(chain, mac(("A", 91, twoApps)), last, [30])?.desktop == 3)
chain.picked(200, in: mac(("A", 4, twoApps)), front: [40])
check("picked again from a desktop: that one", chain.opened == ["A": .init(spaces: [91], desktop: 4, front: [40])])
var already = R(); already.picked(100, in: inApp, front: [100])
check("picked while it showed already: marked, its windows not known", already.opened == ["A": .init(spaces: [90], desktop: nil, front: [])] && already.returns(inApp, stop: "A", leaving: 100) == ["A"])
check("then to the desktop shown last, else the nearest on its left", way(already, inApp, ["A": 4], [40])?.desktop == 4 && way(already, inApp, [:], [10])?.desktop == 1)
// Another app in full screen, no device picked it.
let other = mac(("A", 91, twoApps))
check("another app's full screen shows, not picked: the streamed one's press still goes back, the Desktop's steps",
      r.returns(other, stop: "A", leaving: 100) == ["A"] && r.returns(other, stop: "A", leaving: nil).isEmpty)
check("a window that streams from no full screen leaves nothing", r.returns(other, stop: "B", leaving: 30).isEmpty)

// Two displays.
let two = mac(("A", 90, four), ("B", 51, [desk(50, [500]), full(51, [510])]))
var both = r; both.picked(510, in: mac(("A", 90, four), ("B", 50, [desk(50, [500]), full(51, [510])])), front: [500])
check("an app on each: a press goes back on the one that streams and on the one the Desktop is on", both.returns(two, stop: "A", leaving: 510) == ["A", "B"]
      && both.returns(two, stop: "B", leaving: 510) == ["B"] && both.returns(two, stop: "B", leaving: nil) == ["B"])
both.done("A")
check("gone back on one: that one no more", both.opened.keys.sorted() == ["B"] && both.returns(two, stop: "A", leaving: 100).isEmpty)
var looked = r; looked.looked(inApp); looked.looked(third)
check("a look changes nothing while the app is in full screen, shown or not", looked == r)
looked.looked(mac(("A", 1, [desk(1, [10, 100]), desk(3)])))
check("out of full screen, or quit: marked no more", looked.opened.isEmpty)
looked = r; looked.looked(mac(("B", 50, [desk(50)])))
check("its display gone: marked no more", looked.opened.isEmpty)
looked = chain; looked.looked(mac(("A", 91, [desk(1), full(91, [200])])))
check("one of two gone: still marked", looked.opened.count == 1)
var none = R(); none.picked(30, in: third, front: []); none.picked(999, in: third, front: [])
check("a window on a desktop, or in no Space, marks nothing", none.opened.isEmpty)

// MARK: Going back, asked every 50 ms

/// A stand-in display on its way back. `comes`: the windows that bring their desktop, `slide` how long macOS takes; `shortcuts`: on.
func go(_ going: R.Going, from: MacSpaces, comes: Set<UInt32> = [], shortcuts: Bool = true, slide: Double = 0.7, removes: UInt64? = nil)
    -> (steps: [R.Going.Step], end: R.Going.Step, shown: UInt64, time: Double) {
    var g = going, now = from, steps: [R.Going.Step] = [], t = 0.0, asked = 0.0, refused = false
    var due: (at: Double, to: UInt64)?
    for _ in 0..<3000 {
        if let d = due, t >= d.at { now.screens[0].shown = d.to; due = nil }
        let step = g.next(now, elapsed: t - asked, refused: refused)
        refused = false
        switch step {
        case .window(let id):
            steps.append(step)
            if comes.contains(id), let to = now.screens[0].spaces.first(where: { $0.open.contains(id) }) { t += slide; now.screens[0].shown = to.id } else { t += 2.5; refused = true }
            asked = t
        case .left, .right:
            steps.append(step)
            asked = t
            let at = now.screens[0].spaces.firstIndex { $0.id == now.screens[0].shown }!, to = at + (step == .left ? -1 : 1)
            if !shortcuts { refused = true } else if now.screens[0].spaces.indices.contains(to) { due = (t + slide, now.screens[0].spaces[to].id) }
            if let removes { now.screens[0].spaces.removeAll { $0.id == removes }; if due?.to == removes { due?.to = now.screens[0].spaces.first { $0.desktop }!.id } }
        case .wait: t += R.Going.look
        case .here, .givenUp: return (steps, step, now.screens[0].shown, t)
        }
    }
    return (steps, .wait, now.screens[0].shown, t)
}
typealias G = R.Going
let byWindow = go(G(key: "A", desktop: 3, windows: [31, 30]), from: inApp, comes: [31, 30])
check("the front window comes: that is all", byWindow.steps == [.window(31)] && byWindow.end == .here && byWindow.shown == 3 && byWindow.time < 0.8)
let bySecond = go(G(key: "A", desktop: 3, windows: [31, 30]), from: inApp, comes: [30])
check("it does not: the other", bySecond.steps == [.window(31), .window(30)] && bySecond.end == .here && bySecond.time < 3.3)
let byKeys = go(G(key: "A", desktop: 3, windows: [31]), from: inApp)
check("neither: by the shortcut, one Space at a time, to the right: \(byKeys)", byKeys.steps == [.window(31), .right, .right] && byKeys.end == .here && byKeys.shown == 3)
let empty = go(G(key: "A", desktop: 1, windows: []), from: inApp)
check("an empty desktop: by the shortcut at once, to the left", empty.steps == [.left] && empty.end == .here && empty.shown == 1 && empty.time < 0.8)
let off = go(G(key: "A", desktop: 1, windows: []), from: inApp, shortcuts: false)
check("the shortcut off: given up at once, asked once", off.steps == [.left] && off.end == .givenUp && off.time == 0)
let deaf = go(G(key: "A", desktop: 1, windows: []), from: inApp, slide: 99)
check("the shortcut does nothing: given up after 1.2 s", deaf.steps == [.left] && deaf.end == .givenUp && deaf.time >= 1.2 && deaf.time < 1.3)
let slow = go(G(key: "A", desktop: 3, windows: []), from: inApp, slide: 1.1)
check("a slow slide is waited for, step by step", slow.steps == [.right, .right] && slow.end == .here)
let vanishes = go(G(key: "A", desktop: 3, windows: []), from: inApp, removes: 3)
check("its desktop removed on the way: any other that shows is back", vanishes.end == .here && vanishes.shown != 90)
var here = G(key: "A", desktop: 3, windows: [31])
check("it shows already: nothing asked", here.next(third, elapsed: 0) == .here)
var lost = G(key: "A", desktop: 3, windows: [31])
check("the display gone, or the window server says nothing: given up", lost.next(mac(("B", 50, [desk(50)])), elapsed: 0) == .givenUp && lost.next(nil, elapsed: 0) == .givenUp)
var nowhere = G(key: "A", desktop: 77, windows: [31])
check("its desktop gone while the app shows: given up", nowhere.next(inApp, elapsed: 0) == .givenUp)
let long = mac(("A", 1, (1...40).map { desk(UInt64($0)) }))
let tooFar = go(G(key: "A", desktop: 40, windows: []), from: long, slide: 0.1)
check("never past \(G.mostSteps) steps", tooFar.steps.count == G.mostSteps && tooFar.end == .givenUp)

check("numbered as Mission Control numbers them, the full-screen Spaces not counted", R.number(of: 3, on: "A", in: inApp).map { $0 == (3, 4) } == true
      && R.number(of: 90, on: "A", in: inApp) == nil && R.number(of: 3, on: "B", in: inApp) == nil)
check("the lines", R.backLine((3, 4), device: "iPhone", ms: 712, byShortcut: false) == "Desktop: back from the full-screen app to desktop 3 of 4 after 712 ms (a window there came forward), asked by iPhone."
      && R.backLine(nil, device: "iPhone", ms: 9, byShortcut: true) == "Desktop: back from the full-screen app to desktop ? after 9 ms (the Mac's shortcut for a space), asked by iPhone."
      && R.stayedLine(device: "iPhone") == "Desktop: iPhone asked to go back from the full-screen app, and this Mac's screen stayed on it (no window on the desktop came forward, and Move left a space and Move right a space did nothing).")

// MARK: Random sessions: a person swipes, picks apps in full screen, presses the button; by the rule in words, kept beside

struct Random: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; var x = state; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33; return x }
}
var pressesBack = 0, byShortcuts = 0, noted = 0
for seed in 0..<4000 {
    var g = Random(state: UInt64(seed) &* 2654435761 &+ 11)
    // One to four desktops with none to three windows, one to three apps in full screen among them.
    var spaces: [S] = [], id: UInt32 = 1
    for d in 1...UInt64.random(in: 1...4, using: &g) {
        let n = UInt32.random(in: 0...3, using: &g)
        spaces.append(desk(d, Set(id..<id + n))); id += n
    }
    for f in 0..<Int.random(in: 1...3, using: &g) { spaces.insert(full(UInt64(90 + f), [UInt32(900 + f)]), at: Int.random(in: 1...spaces.count, using: &g)) }
    var m = mac(("A", 1, spaces)), ret = R(), lastShown: [String: UInt64] = [:], streams: UInt32?
    // In words: the desktop this display showed last, and whether a device picked an app since the last way back.
    var wordsLast: UInt64 = 1, wordsPicked: Set<UInt64> = []
    for _ in 0..<30 {
        lastShown = m.desktops(after: lastShown); ret.looked(m)
        let s = m.screens[0]
        if s.showing!.desktop { wordsLast = s.shown }
        switch Int.random(in: 0..<8, using: &g) {
        case 0...2: m.screens[0].shown = s.spaces.randomElement(using: &g)!.id
        case 3...4:     // a device picks an app in full screen
            let f = s.spaces.filter(\.fullScreen).randomElement(using: &g)!
            ret.picked(f.open.first!, in: m, front: s.showing!.desktop ? s.showing!.open.sorted().reversed() : [])
            wordsPicked = s.showing!.desktop ? [f.id] : wordsPicked.union([f.id])
            m.screens[0].shown = f.id; streams = f.open.first
        case 5: streams = nil
        default:        // the button
            let shows = s.showing!
            let expected = shows.fullScreen && (streams != nil && !wordsPicked.isEmpty || wordsPicked.contains(shows.id))
            let keys = ret.returns(m, stop: "A", leaving: streams)
            check("seed \(seed): a press goes back \(expected): \(keys)", keys == (expected ? ["A"] : []))
            guard keys == ["A"], let going = ret.way("A", in: m, last: lastShown, listed: Array(1..<id)) else { continue }
            check("seed \(seed): to the desktop shown last, \(wordsLast): \(going.desktop)", going.desktop == wordsLast)
            let comes = Bool.random(using: &g) ? Set(going.windows) : []
            let went = go(going, from: m, comes: comes)
            check("seed \(seed): it gets there: \(went)", went.end == .here && went.shown == wordsLast && went.steps.count <= s.spaces.count + 2)
            pressesBack += 1; if went.steps.contains(.left) || went.steps.contains(.right) { byShortcuts += 1 }
            m.screens[0].shown = went.shown; ret.done("A"); wordsPicked = []; streams = nil
            check("seed \(seed): the next press steps", ret.returns(m, stop: "A", leaving: nil).isEmpty)
        }
        noted += 1
    }
}
check("the sessions went back often, by both ways: \(pressesBack), \(byShortcuts)", pressesBack > 3000 && byShortcuts > 500 && byShortcuts < pressesBack)

// MARK: What the repository has around it

func text(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
let host = text("Sources/SillHost/StreamCoordinator.swift"), device = text("iOSClient/StreamClient.swift")
check("only the button's own message goes back: kind 47's handler, nowhere else", host.components(separatedBy: "await goBackFromFullScreen(").count == 2
      && host.range(of: "private func nextDesktopDisplay(askedBy who: String) async {").map { a in host[a.upperBound...].prefix(700).contains("await goBackFromFullScreen(back, askedBy: who)") } == true)
check("a pick of a window in the Mac's full screen marks its display before its Space is brought",
      host.range(of: "catalog.fullScreen[id] != nil { catalog.openingFullScreen(id) }").map { a in host[a.upperBound...].prefix(200).contains("isAway(id) {") } == true)
check("the device's button sends kind 47 when the list says so, before anything else; its picks of the Desktop do not",
      device.range(of: "func tapDesktop() {").map { a in
          let body = device[a.upperBound...].prefix(1500)
          guard let said = body.range(of: "if hostDesktopReturns {"), let hold = body.range(of: "DesktopDisplays.stepHold(") else { return false }
          return said.lowerBound < hold.lowerBound && body[said.upperBound...].prefix(260).contains("sendAfterInput(.nextDisplay, Data())")
      } == true && device.components(separatedBy: "if hostDesktopReturns {").count == 2)

print("desktop-return: \(passes) checks passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
