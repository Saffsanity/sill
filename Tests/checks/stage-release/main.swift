// StageRelease (Sources/SillHost/StageRelease.swift) on its own: when Sill's display (the stage, Virtual Display) may be
// removed after the staged window was sent home, and what the look after the removal does; a model of the window server
// and an app that commits an Accessibility move late, run through both orders (the display removed at once, as before
// 2026-11-12, and removed once the window has left it); the way out's wiring in VirtualStage.swift and
// StreamCoordinator.swift, read as text. Noah's test of PR #355 (2026-11-12, 04:30): Google Chrome, filling the Dell to the
// left of the main display, came back filling the main display instead.
//   swiftc -O Sources/SillHost/StageRelease.swift Tests/checks/stage-release/main.swift -o .build/checks/stage-release/check
import CoreGraphics
import Foundation

var passed = 0, failed = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { passed += 1 } else { failed += 1; print("FAIL \(what())") }
}

// Noah's desk, lid closed: the Lenovo, main, at 0,0; the Dell to its left; Sill's display to the right of the main one.
let lenovo = CGRect(x: 0, y: 0, width: 2560, height: 1440)
let dell = CGRect(x: -1920, y: 156, width: 1920, height: 1080)
let stage = CGRect(x: 2560, y: 0, width: 2234, height: 1250)
let chromeHome = CGRect(x: -1920, y: 186, width: 1920, height: 1050)        // filling the Dell below its menu bar
let chromeStaged = CGRect(x: 2560, y: 30, width: 2234, height: 1220)        // "Moved Google Chrome — … to (2560,30,2234×1220)"
let chromeOnMain = CGRect(x: 0, y: 30, width: 2560, height: 1410)           // where it came back: filling the main display

// MARK: leftStage

check(StageRelease.leftStage(listed: nil, home: chromeHome, stage: stage), "a window not listed (closed) has left")
check(StageRelease.leftStage(listed: chromeHome, home: chromeHome, stage: stage), "a window listed at its home has left")
check(!StageRelease.leftStage(listed: chromeStaged, home: chromeHome, stage: stage), "a window still listed on Sill's display has not left")
check(StageRelease.leftStage(listed: chromeHome.offsetBy(dx: 2, dy: -2), home: chromeHome, stage: stage), "2 pt from home is home")
check(StageRelease.leftStage(listed: chromeOnMain, home: chromeHome, stage: stage), "off the display anywhere (kept on the main display) has left")
let halfOn = CGRect(x: 2400, y: 100, width: 400, height: 300)               // half on the main display, half on Sill's
check(!StageRelease.leftStage(listed: halfOn, home: chromeHome, stage: stage), "a window half on Sill's display has not left")
check(StageRelease.leftStage(listed: halfOn, home: halfOn, stage: stage), "a home that itself reaches over Sill's display is home all the same")
check(!StageRelease.leftStage(listed: halfOn.offsetBy(dx: 3, dy: 0), home: halfOn, stage: stage), "3 pt from such a home, on the display, has not left")
let touching = CGRect(x: 2160, y: 100, width: 400, height: 300)            // its right edge on the display's left edge
check(StageRelease.leftStage(listed: touching, home: chromeHome, stage: stage), "a window touching the display's edge is off it")
let onePointIn = CGRect(x: 2161, y: 100, width: 400, height: 300)
check(!StageRelease.leftStage(listed: onePointIn, home: chromeHome, stage: stage), "a window one point onto the display is on it")
let below = CGRect(x: 2600, y: 1250, width: 400, height: 300)              // under the display, its top on the display's bottom
check(StageRelease.leftStage(listed: below, home: chromeHome, stage: stage), "a window touching the display's bottom edge is off it")

// MARK: decide

check(StageRelease.decide(elapsed: 0, listed: chromeStaged, home: chromeHome, stage: stage) == .wait, "still on the display at once: wait")
check(StageRelease.decide(elapsed: 0.999, listed: chromeStaged, home: chromeHome, stage: stage) == .wait, "still on it at 999 ms: wait")
check(StageRelease.decide(elapsed: 1.0, listed: chromeStaged, home: chromeHome, stage: stage) == .remove(left: false),
      "still on it at the deadline: remove it all the same, the window not off it")
check(StageRelease.decide(elapsed: 5, listed: chromeStaged, home: chromeHome, stage: stage) == .remove(left: false), "past the deadline: remove")
check(StageRelease.decide(elapsed: 0.03, listed: chromeHome, home: chromeHome, stage: stage) == .remove(left: true), "home at 30 ms: remove now")
check(StageRelease.decide(elapsed: 0, listed: nil, home: chromeHome, stage: stage) == .remove(left: true), "a closed window: remove at once")
check(StageRelease.decide(elapsed: 0, listed: chromeHome, home: chromeHome, stage: stage) == .remove(left: true), "home already: remove at once")
check(StageRelease.commitDeadline == 1.0, "the deadline is prepare's own 1 s")
check(StageRelease.pollInterval > 0 && StageRelease.pollInterval <= 0.02, "the list read every 20 ms or less")

// MARK: afterRemoval

check(StageRelease.afterRemoval(listed: nil, settled: chromeHome, home: chromeHome) == .gone, "closed after the removal: nothing to watch")
check(StageRelease.afterRemoval(listed: chromeHome, settled: chromeHome, home: chromeHome) == .stay, "still home: stay")
check(StageRelease.afterRemoval(listed: chromeOnMain, settled: chromeHome, home: chromeHome) == .putBack,
      "macOS moved it to the main display after the removal: put it back")
check(StageRelease.afterRemoval(listed: chromeOnMain, settled: nil, home: chromeHome) == .putBack,
      "never left in time and dumped on the main display: put it back")
check(StageRelease.afterRemoval(listed: chromeHome, settled: nil, home: chromeHome) == .stay, "never left in time but home after all: stay")
let kept = CGRect(x: 640, y: 300, width: 1280, height: 800)                // its home display unplugged: kept on the main display
check(StageRelease.afterRemoval(listed: kept, settled: kept, home: chromeHome) == .stay,
      "kept on the main display (its home gone) and still there: stay, never a put-back to a home on no display")
check(StageRelease.afterRemoval(listed: chromeHome.offsetBy(dx: -2, dy: 2), settled: chromeHome, home: chromeHome) == .stay, "2 pt: the same place")
check(StageRelease.afterRemoval(listed: chromeHome.offsetBy(dx: 3, dy: 0), settled: chromeHome, home: chromeHome) == .putBack, "3 pt: moved")
check(StageRelease.afterRemoval(listed: CGRect(x: chromeHome.minX, y: chromeHome.minY, width: chromeHome.width, height: chromeHome.height + 3),
                                settled: chromeHome, home: chromeHome) == .putBack, "3 pt taller: another frame")
check(StageRelease.afterLook >= 1.0 && StageRelease.afterLook <= 3, "watched 1 to 3 s after the removal (macOS handled it within 0.2 s)")
check(StageRelease.afterPoll > 0 && StageRelease.afterPoll <= 0.2, "looked at every 200 ms or less")

// MARK: The model: a window server and an app that commits a move late

/// One way out, in virtual time (milliseconds from the Accessibility writes that send the window home). The app commits
/// the move `commit` ms after the writes (nil: never); the window server, at the display's removal, moves a window still on
/// the display to the main one, where an app that filled its screen fills the main display, its own late commit lost.
/// `removeAtOnce`: the order before 2026-11-12. Returns where the window ends, when the display went, and whether it was
/// put back.
let pollMs = Int((StageRelease.pollInterval * 1000).rounded())
let afterPollMs = Int((StageRelease.afterPoll * 1000).rounded())
let afterLookMs = Int((StageRelease.afterLook * 1000).rounded())
let deadlineMs = Int((StageRelease.commitDeadline * 1000).rounded())
func wayOut(commit: Int?, removeAtOnce: Bool, home: CGRect = chromeHome) -> (end: CGRect, removedAt: Int, putBack: Bool) {
    var now = 0
    var listed = chromeStaged
    var dumped = false
    func advance(to t: Int) {
        now = t
        if !dumped, let c = commit, now >= c { listed = home }
    }
    advance(to: 0)
    // The display's wait, as releaseHome reads the list.
    var settled: CGRect? = nil
    if !removeAtOnce {
        while true {
            let d = StageRelease.decide(elapsed: Double(now) / 1000, listed: listed, home: home, stage: stage)
            if case .remove(let off) = d { if off { settled = listed }; break }
            advance(to: now + max(1, pollMs))
        }
    }
    let removedAt = now
    if !StageRelease.leftStage(listed: listed, home: home, stage: stage) {
        listed = chromeOnMain
        dumped = true
    }
    // The look after the removal (none before 2026-11-12).
    var putBack = false
    if !removeAtOnce {
        var t = removedAt
        while t - removedAt < afterLookMs {
            t += max(1, afterPollMs)
            advance(to: t)
            let a = StageRelease.afterRemoval(listed: listed, settled: settled, home: home)
            if a == .putBack { listed = home; putBack = true; break }      // the put-back's own commit lands home
            if a == .gone { break }
        }
    }
    return (listed, removedAt, putBack)
}

var oldOrderLost = 0, newOrderHome = 0, cases = 0
var commits: [Int?] = Array(stride(from: 0, through: 2000, by: 5))
commits.append(nil)
for c in commits {
    cases += 1
    let words = c.map { "commit at \($0) ms" } ?? "no commit"
    let before = wayOut(commit: c, removeAtOnce: true)
    if !StageRelease.same(before.end, chromeHome) { oldOrderLost += 1 }
    let after = wayOut(commit: c, removeAtOnce: false)
    if StageRelease.same(after.end, chromeHome) { newOrderHome += 1 }
    else { check(false, "\(words): the window ended at \(after.end), not home") }
    // The spec, not the constants: an app that commits within 1 s is waited for (the display gone within 20 ms of the
    // commit) and never needs a put-back, which shows on the Mac as a jump to the main display and back; a later commit, or
    // none, sees the display go at 1 s and the window put back.
    if let c, c <= 1000 {
        check(after.removedAt >= c && after.removedAt < c + 20, "\(words): removed at \(after.removedAt) ms, not right after it")
        check(!after.putBack, "\(words): put back, though the window was home before the display went")
    } else {
        check(after.removedAt >= 1000 && after.removedAt < 1020, "\(words): removed at \(after.removedAt) ms, not at the deadline")
        check(after.putBack, "\(words): not put back after the deadline")
    }
}
// The race as it was: the display removed in the same millisecond lost every window whose app had not committed yet.
check(oldOrderLost == cases - 1, "the old order lost \(oldOrderLost) of \(cases) ways out (all but a commit at 0 ms)")
check(newOrderHome == cases, "the new order brought \(newOrderHome) of \(cases) windows home")

// MARK: home: the window's place on its screen, wherever macOS has that screen (2026-12-22: Sill's display the main one)

typealias Display = StageRelease.Display
func shown(_ id: UInt32, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, uuid: String? = nil, stage: Bool = false) -> Display {
    Display(id: id, uuid: uuid ?? "U\(id)", frame: CGRect(x: x, y: y, width: w, height: h), stage: stage)
}
let safari = CGRect(x: 200, y: 120, width: 1100, height: 760)
let lg = shown(5, 0, 0, 1920, 1080), lgAside = shown(5, 1100, 0, 1920, 1080)
let sillMain = shown(9, 0, 0, 1100, 852, stage: true), sillBeside = shown(9, 1920, 0, 1100, 852, stage: true)
check(StageRelease.home(safari, then: [lg], now: [lg], main: 5) == .at(safari), "nothing moved: the frame as it was read")
check(StageRelease.home(safari, then: [lg], now: [lg, sillBeside], main: 5) == .at(safari), "Sill's display beside the monitor: the frame as it was read")
check(StageRelease.home(safari, then: [lg], now: [lgAside, sillMain], main: 9) == .at(safari.offsetBy(dx: 1100, dy: 0)),
      "Sill's display the main one, the monitor moved aside: the same place on the monitor, never \"on Sill's display\"")
check(StageRelease.home(safari.offsetBy(dx: 1100, dy: 0), then: [lgAside, sillMain], now: [lg], main: 5) == .at(safari),
      "read while Sill's display was the main one (another window picked then), home once it is not")
check(StageRelease.home(safari, then: [lg], now: [shown(5, 1100, -40, 1920, 1080), sillMain], main: 9) == .at(safari.offsetBy(dx: 1100, dy: -40)), "moved down or up too")
let left = shown(4, -1920, 156, 1920, 1080)
let across = CGRect(x: -300, y: 200, width: 1000, height: 600)             // 300 points on the left monitor, 700 on the LG
check(StageRelease.home(across, then: [left, lg], now: [shown(4, 4000, 0, 1920, 1080), lgAside, sillMain], main: 9) == .at(across.offsetBy(dx: 1100, dy: 0)),
      "over two monitors: it goes with the one that holds most of it")
let hanging = CGRect(x: 1500, y: 100, width: 1100, height: 760)            // 420 points on the LG, the rest past its edge
check(StageRelease.home(hanging, then: [lg], now: [lg, sillBeside], main: 5) == .at(hanging), "past its monitor's edge, where Sill's display is now: still its home")
// No place of its own any more.
let onStage = CGRect(x: 1920, y: 24, width: 1100, height: 760)
check(StageRelease.home(onStage, then: [lg, sillBeside], now: [lg, sillBeside], main: 5) == .onto(5), "found on Sill's display: onto the main one")
check(StageRelease.home(onStage, then: [lg, sillBeside], now: [lgAside, sillMain], main: 9) == .onto(5), "the same with Sill's the main one: onto the other")
check(StageRelease.home(onStage, then: [lg, sillBeside], now: [lg, shown(10, 4000, 0, 1100, 852, stage: true)], main: 5) == .onto(5),
      "found on a display of Sill's that was made again since, elsewhere: onto the main one")
check(StageRelease.home(safari, then: [lg], now: [shown(6, 1100, 0, 2560, 1440), sillMain], main: 9) == .onto(6),
      "its monitor unplugged, the place on Sill's display now: onto a real one")
check(StageRelease.home(CGRect(x: 2000, y: 100, width: 900, height: 600), then: [lg, shown(6, 1920, 0, 2560, 1440)], now: [lg, sillBeside], main: 5) == .onto(5),
      "the same with Sill's display where its monitor was, beside the main one: onto the main one")
check(StageRelease.home(chromeHome, then: [left, lg], now: [lg, sillBeside], main: 5) == .at(chromeHome), "its monitor unplugged, the place on none: as read (restore keeps it on a screen)")
check(StageRelease.home(chromeHome, then: [left, lg], now: [lgAside, sillMain], main: 9) == .onto(5), "the same with Sill's the main one, the points shifted: onto a real one")
check(StageRelease.home(safari, then: [shown(1, 0, 0, 1920, 1080)], now: [sillMain], main: 9) == .at(safari), "#426: Sill's display the Mac's only one: the stand-in's place")
check(StageRelease.home(safari, then: [shown(1, 0, 0, 1920, 1080)], now: [shown(2, 0, 0, 1920, 1080)], main: 2) == .at(safari), "#426: and on the new stand-in after")
// The same screen again.
check(StageRelease.home(safari, then: [lg], now: [shown(7, 1100, 0, 1920, 1080, uuid: "U5"), sillMain], main: 9) == .at(safari.offsetBy(dx: 1100, dy: 0)),
      "plugged in again with another ID: the same screen by its UUID")
check(StageRelease.home(safari, then: [lg], now: [shown(5, 3000, 0, 1920, 1080, uuid: "U6"), shown(6, 1100, 0, 1920, 1080, uuid: "U5"), sillMain], main: 9)
          == .at(safari.offsetBy(dx: 1100, dy: 0)), "its ID another screen's now: the one with its UUID")
let twins = [shown(5, 0, 0, 1920, 1080, uuid: "T"), shown(6, 1920, 0, 1920, 1080, uuid: "T")]
check(StageRelease.home(safari, then: twins, now: [shown(7, 1100, 0, 1920, 1080, uuid: "T"), sillMain], main: 9) == .onto(7), "twins under one UUID, one left: never guessed")
check(StageRelease.home(safari, then: twins, now: [shown(5, 1100, 0, 1920, 1080, uuid: "T"), shown(6, 3020, 0, 1920, 1080, uuid: "T"), sillMain], main: 9)
          == .at(safari.offsetBy(dx: 1100, dy: 0)), "twins with their IDs: each its own")
// When the displays can be believed after Sill's went.
check(StageRelease.atRest(last: [lg, sillBeside], now: [lg], gone: 9), "Sill's display was beside the monitor: believed at once")
check(StageRelease.atRest(last: [lg, sillBeside], now: [lg, sillBeside], gone: 9), "still listed, the monitor the main one all along: believed at once")
check(!StageRelease.atRest(last: [lgAside, sillMain], now: [lgAside, sillMain], gone: 9), "Sill's display was the main one and nothing is told yet: not yet")
check(!StageRelease.atRest(last: [lgAside, sillMain], now: [lgAside], gone: 9), "gone, the monitor still aside: not yet")
check(!StageRelease.atRest(last: [lgAside, sillMain], now: [lg], gone: 9), "the monitor's place just changed: one more look")
check(StageRelease.atRest(last: [lg], now: [lg], gone: 9), "the same at two looks: believed")
check(!StageRelease.atRest(last: [sillMain], now: [], gone: 9), "no display at all: not yet")

/// One pick and the way out, with Sill's display made the main one or not, on a random desk: the window server moves the
/// screens and the windows on them at once, and this process reads the displays `displaysLate` ms after that and the
/// window list `listLate` ms after. `follows` false: macOS leaves the window's points as they were as the displays move
/// back. `bare`: the home kept as points, as before 2026-12-22. Where the window ends, and how often it was put back.
struct Desk { var screens: [Display]; var window: CGRect }
func pickAndBack(_ desk: Desk, stageSize: CGSize, asMain: Bool, displaysLate: Int, listLate: Int, follows: Bool, bare: Bool) -> (end: CGRect, puts: Int) {
    let then = desk.screens
    // Sill's display comes.
    let room = then.map(\.frame).reduce(CGRect.null) { $0.union($1) }
    let shift = asMain ? CGPoint(x: stageSize.width - room.minX, y: -room.minY) : .zero
    let stage = Display(id: 99, uuid: "S", frame: CGRect(origin: asMain ? .zero : CGPoint(x: room.maxX, y: 0), size: stageSize), stage: true)
    let during = then.map { d in var m = d; m.frame = d.frame.offsetBy(dx: shift.x, dy: shift.y); return m } + [stage]
    func home(_ read: CGRect, _ then: [Display], _ now: [Display]) -> CGRect {
        let main = now.first { $0.frame.origin == .zero }?.id ?? 0
        func centred(_ id: UInt32) -> CGRect {
            let f = now.first { $0.id == id }!.frame
            return CGRect(x: f.midX - read.width / 2, y: f.midY - read.height / 2, width: read.width, height: read.height)
        }
        if bare {
            guard read.intersects(stage.frame), now.contains(stage), let other = StageRelease.homeDisplay(stage: 99, main: main, online: now.map(\.id)) else { return read }
            return centred(other)
        }
        switch StageRelease.home(read, then: then, now: now, main: main) {
        case .at(let f): return f
        case .onto(let id): return centred(id)
        }
    }
    let kept: (read: CGRect, then: [Display]) = bare ? (home(desk.window, then, during), then) : (desk.window, then)
    // The way out: home, listed there, the display gone.
    var truth = home(kept.read, kept.then, during)
    let settled = truth, before = during
    // Which screen holds it, for the window server: the one with most of it.
    func share(_ d: Display) -> CGFloat { let i = d.frame.intersection(truth); return i.isNull ? 0 : i.width * i.height }
    let holder = during.filter { !$0.stage }.max { share($0) < share($1) }!
    if follows {
        let back = then.first { $0.id == holder.id }!
        truth = truth.offsetBy(dx: back.frame.minX - holder.frame.minX, dy: back.frame.minY - holder.frame.minY)
    }
    var listed = settled, puts = 0, t = 0
    var last = before
    while t < afterLookMs {
        t += max(1, afterPollMs)
        let now = t >= displaysLate ? then : before
        if t >= listLate { listed = truth }
        defer { last = now }
        if !bare, !StageRelease.atRest(last: last, now: now, gone: 99) { continue }
        let expected = bare ? settled : home(settled, StageRelease.others(before, than: 99), now)
        let a = StageRelease.afterRemoval(listed: listed, settled: expected, home: home(kept.read, kept.then, now))
        if a == .putBack { truth = home(kept.read, kept.then, now); puts += 1; break }
    }
    return (truth, puts)
}
var seed: UInt64 = 0x576
func roll(_ n: Int) -> Int {                                               // the same desks at every run
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Int((seed >> 33) % UInt64(n))
}
var desks = 0, bareLost = 0, bareMain = 0
for _ in 0..<3000 {
    var screens = [shown(1, 0, 0, CGFloat(1280 + 160 * roll(9)), CGFloat(800 + 40 * roll(16)))]
    if roll(2) == 0 { let w = CGFloat(1280 + 160 * roll(9)); screens.append(shown(2, -w, CGFloat(roll(300) - 150), w, 1080)) }
    if roll(3) == 0 { screens.append(shown(3, screens[0].frame.maxX, CGFloat(roll(300) - 150), 1920, 1080)) }
    let on = screens[roll(screens.count)].frame
    let size = CGSize(width: 300 + roll(700), height: 200 + roll(500))
    let window = CGRect(origin: CGPoint(x: on.minX + CGFloat(roll(Int(on.width - size.width * 0.4))), y: on.minY + 24 + CGFloat(roll(200))), size: size)
    let desk = Desk(screens: screens, window: window), stageSize = CGSize(width: 800 + 2 * roll(800), height: 824 + 2 * roll(600))
    for asMain in [true, false] {
        let late = (roll(5) * 100, roll(5) * 100), follows = roll(4) != 0
        desks += 1
        let after = pickAndBack(desk, stageSize: stageSize, asMain: asMain, displaysLate: late.0, listLate: late.1, follows: follows, bare: false)
        let words = "a desk of \(screens.count), Sill's \(asMain ? "the main one" : "beside"), read \(late) ms late\(follows ? "" : ", the window left at its points")"
        // Where the window list is the later one by more than two looks a put-back may come first; it lands home all the same.
        check(StageRelease.same(after.end, window), "\(words): \(window) ended at \(after.end)")
        if !asMain { check(after.puts == 0, "\(words): put back though nothing moved it") }
        if asMain {
            bareMain += 1
            let was = pickAndBack(desk, stageSize: stageSize, asMain: true, displaysLate: 0, listLate: 0, follows: true, bare: true)
            if !StageRelease.same(was.end, window) { bareLost += 1 }
        }
    }
}
check(bareLost > bareMain / 4, "a home kept as bare points lost only \(bareLost) of \(bareMain)")
// The reproduction's own desk (576/stage.py): 410 of the window's 1100 points on the monitor before, home now.
let desk576 = Desk(screens: [lg], window: safari)
let was576 = pickAndBack(desk576, stageSize: CGSize(width: 1100, height: 852), asMain: true, displaysLate: 0, listLate: 0, follows: true, bare: true)
check(was576.end.minX == 1510 && was576.puts == 1, "the reproduction, with bare points: \(was576)")
let now576 = pickAndBack(desk576, stageSize: CGSize(width: 1100, height: 852), asMain: true, displaysLate: 0, listLate: 0, follows: true, bare: false)
check(now576.end == safari && now576.puts == 0, "the reproduction now: \(now576)")

// A window hanging past its monitor's edge, 420 of its 1100 points on it and the rest over Sill's display beside it: home,
// and not touched again, however late the displays and the window list are read.
check(StageRelease.others([lg, sillBeside], than: 9) == [lg], "the displays but Sill's")
for late in stride(from: 0, through: 500, by: 100) {
    let hung = pickAndBack(Desk(screens: [lg], window: hanging), stageSize: CGSize(width: 1100, height: 852), asMain: false, displaysLate: late, listLate: late,
                           follows: true, bare: false)
    check(hung.end == hanging && hung.puts == 0, "past its monitor's edge, Sill's display beside, read \(late) ms late: \(hung)")
}

// MARK: The wiring, read as text

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
func source(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
func occurrences(_ text: String, in s: String) -> Int { s.components(separatedBy: text).count - 1 }
let stageSource = source("Sources/SillHost/VirtualStage.swift")
let coordinator = source("Sources/SillHost/StreamCoordinator.swift")
let sizer = source("Sources/SillHost/WindowSizer.swift")
check(!stageSource.isEmpty && !coordinator.isEmpty && !sizer.isEmpty, "the sources read (\(root.path))")
check(stageSource.contains("func releaseHome() async"), "VirtualStage has its waiting way out")
check(stageSource.contains("StageRelease.decide(") && stageSource.contains("StageRelease.afterRemoval("),
      "releaseHome and its look after the removal follow StageRelease")
check(stageSource.contains("homeward = (p, display?.displayID)"), "releaseWindow notes the window on its way home and the display it left")
// select's Desktop or nothing: the display goes once the window is home, or waits, empty, for the next pick (StageWait).
check(coordinator.contains("                let waits = stageMayWait(desktop: source == .desktop)\n                await stage.leaveFullScreenIfNeeded()\n"
                           + "                await stage.releaseHome(keepingDisplay: waits)\n                if waits { stage.waitForPick() }\n            }"),
      "select's Desktop or nothing waits for the window to leave Sill's display, which then waits for a pick where it may")
check(coordinator.contains("        if stage.waits, !stageMayWait(desktop: (selecting?.target ?? active) == .desktop) { stage.destroyDisplay() }"),
      "a display that waits goes as soon as something speaks against it")
check(occurrences("lookAtWaitingStage()", in: coordinator) == 4 && coordinator.contains("        lookAtVirtualDesktop()\n        lookAtWaitingStage()                 // a display that waits")
      && coordinator.contains("            self.lookAtDisplays(changed: true)\n            self.lookAtWaitingStage() "),
      "…asked at each change of the lock, of the displays, and of their numbers")
check(coordinator.contains("allowed: lockAllowed.virtualDisplay,\n                                     realScreens: displayWatch.real, sillsDesktop: hasHeadlessDisplay || asksForSills,\n"
                           + "                                     shares: displays.sharing(.stage) != nil,\n"
                           + "                                     isMain: stage.display.map { $0.displayID != 0 && CGMainDisplayID() == $0.displayID } ?? false))")
      && coordinator.contains("let asksForSills = catalog.virtualDesktopStop && catalog.desktopDisplayUUID == DesktopDisplays.virtualDesktopChoice"),
      "…by what the coordinator sees of each")
check(stageSource.contains("try? await Task.sleep(for: .seconds(StageWait.seconds))\n            guard !Task.isCancelled, let self, self.waits else { return }\n            self.destroyDisplay("),
      "its wait over, it goes")
check(stageSource.contains("        guard waiting == nil, display != nil, placement == nil else { return }"), "a wait under way is not begun anew, nor one for a display with a window")
check(stageSource.contains("        self.refreshHz = refreshHz\n        endWait() "), "a window staged ends the wait before anything of the staging waits")
check(stageSource.contains("    func destroyDisplay(note: String? = nil) {\n        endWait()\n"), "…and so does the display's going")
check(stageSource.contains("        let waited = waiting != nil ") && stageSource.contains("        if !waited { onLost?() }"), "macOS taking an empty display away starts nothing again, and is no loss of a stream's")
check(coordinator.contains("await stage.leaveFullScreenIfNeeded(); await stage.releaseHome()\n                if case .window = source"),
      "Virtual Display turned off waits for the window too")
check(coordinator.contains("if virtualDisplay { await stage.releaseHome() }   // nothing streams"), "a stream that did not start waits too")
// The teardowns cannot wait: Quit and the signals keep the synchronous way out.
if let quit = coordinator.range(of: "package func shutdownForExit() {") {
    // The whole function, to its closing brace: a fixed length cut it short as other work added lines (2026-12-15).
    let rest = coordinator[quit.upperBound...]
    let body = rest[..<(rest.range(of: "\n    }\n")?.lowerBound ?? rest.endIndex)]
    check(body.contains("stage.release()") && !body.contains("releaseHome"), "Quit keeps the synchronous way out")
} else { check(false, "shutdownForExit not found") }
check(coordinator.contains("guard !shuttingDown else { stage.release(); active = .none; broadcastList(); return }"),
      "a shutdown mid-switch keeps the synchronous way out")
// A pick of another window keeps the display: the old window home, nothing removed; but for one in the Mac's own full screen,
// which streams from the Mac's screen (FullScreenPick): then it goes the way out's way, the old window watched after it.
check(coordinator.contains("if let staged = stage.placement, staged.windowID != id {\n                    await stage.leaveFullScreenIfNeeded()\n                    await stage.releaseHome(keepingDisplay: catalog.fullScreen[id] == nil)"),
      "a pick of another window waits for the home frame and normally keeps the display")

// MARK: The wait for another pick (StageWait, #333)

check(StageWait.seconds == 10, "ten seconds")
check(StageWait.waits(.init()), "the Desktop streams to a device from the Mac's own screen, unlocked: the empty display waits")
for (what, change) in [("nothing streams", { $0.desktop = false }), ("no device is there", { $0.devices = 0 }), ("locked, or off the console", { $0.allowed = false }),
                       ("no screen of the Mac's works", { $0.realScreens = 0 }), ("Sill's Desktop display is there, or asked for", { $0.sillsDesktop = true }),
                       ("another display has its number", { $0.shares = true }),
                       ("macOS made it the main display", { $0.isMain = true })] as [(String, (inout StageWait.Seen) -> Void)] {
    var seen = StageWait.Seen(desktop: true, devices: 2, allowed: true, realScreens: 3, sillsDesktop: false, shares: false, isMain: false)
    check(StageWait.waits(seen), "two devices, three screens: it waits")
    change(&seen)
    check(!StageWait.waits(seen), "\(what): it goes at once")
}
// Noah's log, 2026-11-14 to 12-21: the seconds from a display's removal for the Desktop until the next one was up, where that
// was under a minute (19 of 44). What waiting spares, a removal and a make each time.
let gaps: [Double] = [0.7, 0.7, 2.4, 3.1, 3.3, 3.6, 4.1, 4.6, 5.1, 5.5, 5.8, 6.3, 6.9, 8.1, 10.0, 24.4, 36.1, 40.4, 41.9]
check(gaps.filter { $0 < StageWait.seconds }.count == 14 && gaps.filter { $0 < 30 }.count == 16, "ten seconds spare 14 of the 16 that thirty would")

// Verify restoration after a cross-display move leaves the phone-sized window behind.
let restoreHome = CGRect(x: 30, y: 76, width: 1120, height: 550)
let phoneFrame = CGRect(x: 32, y: 20, width: 750, height: 832)
for mode in ["delayed", "fixed", "gone", "invalidated", "constrained", "exact"] {
    var live = mode == "exact" ? restoreHome : phoneFrame
    var samples = 0
    var sizes = 0
    var moves = 0
    let actual = await StageRelease.confirmHome(restoreHome, restoreSize: mode != "fixed", read: {
        if mode == "gone" || (mode == "invalidated" && samples >= 6) { return nil }
        return live
    }, size: { request in
        check(request == restoreHome.size, "size written is the original size")
        sizes += 1
    }, position: { request in
        moves += 1
        live.origin = request
    }, pause: {
        samples += 1
        if mode == "delayed", samples == 32 {
            live.size = restoreHome.size
            live.origin.y -= 42  // a height change can move the top edge
        }
    })
    switch mode {
    case "delayed":
        check(actual == restoreHome && sizes == 1 && moves == 1, "size commits before position is restored")
    case "fixed":
        check(actual == CGRect(origin: restoreHome.origin, size: phoneFrame.size) && sizes == 0 && moves == 1,
              "a fixed window goes home without a size write")
    case "gone", "invalidated":
        check(actual == nil && sizes == (mode == "gone" ? 0 : 1) && moves == 0,
              "an invalidated or gone window is never repositioned")
    case "constrained":
        check(actual?.size == phoneFrame.size && sizes == 1 && moves == 1 && samples <= 64,
              "a constrained restore waits only boundedly")
    default:
        check(actual == restoreHome && sizes == 0 && moves == 0, "an exact restore makes no additional writes")
    }
}

// MARK: Several windows at once: the Virtual Desktop as it goes, and Quit

// The Virtual Desktop beside the Lenovo, three windows sent off it to the main display; each is listed where it went once its
// app commits the move (`commit` ms, nil: never). The display's removal before that has macOS put the window elsewhere.
let left3: [(id: CGWindowID, to: CGRect)] = [(11, CGRect(x: 40, y: 60, width: 1000, height: 700)), (12, CGRect(x: 300, y: 200, width: 900, height: 600)),
                                             (13, CGRect(x: 1700, y: 700, width: 800, height: 600))]
func listing(_ commits: [CGWindowID: Int?], at t: Double) -> (CGWindowID) -> CGRect? {
    { id in
        guard let to = left3.first(where: { $0.id == id })?.to else { return nil }
        if let c = commits[id] ?? nil, t * 1000 >= Double(c) - 0.001 { return to }
        return CGRect(x: stage.minX + 100, y: 80, width: to.width, height: to.height)      // where it was on the display
    }
}
var clock = 0.0
func tick() {
    clock += StageRelease.pollInterval
    if clock > 60 { print("FAIL a wait for windows that never ends"); exit(1) }
}
check(StageRelease.stillOn(left3, display: stage, listed: listing([11: 0, 12: 0, 13: 0], at: 0)) == 0, "all three committed: none still on it")
check(StageRelease.stillOn(left3, display: stage, listed: listing([11: 0, 12: 40, 13: nil], at: 0.01)) == 2, "two not yet: two still on it")
check(StageRelease.stillOn(left3, display: stage, listed: { _ in nil }) == 0, "closed meanwhile: not on it")
var lostBefore = 0, lostNow = 0, waitedLongest = 0.0
for a in stride(from: 0, through: 960, by: 60) {
    for b in stride(from: 0, through: 960, by: 80) {
        let commits: [CGWindowID: Int?] = [11: a, 12: b, 13: 30]
        // Before 2026-12-30: the display went in the same turn as the writes.
        if StageRelease.stillOn(left3, display: stage, listed: listing(commits, at: 0)) > 0 { lostBefore += 1 }
        clock = 0
        let l = await StageRelease.leave(left3, display: stage, listed: { listing(commits, at: clock)($0) }, now: { clock }, pause: { tick() })
        lostNow += StageRelease.stillOn(left3, display: stage, listed: listing(commits, at: clock))
        waitedLongest = max(waitedLongest, clock - Double(max(a, b, 30)) / 1000)
        check(l.still == 0 && abs(l.seconds - clock) < 0.0001, "commits at \(a), \(b) and 30 ms: none on it as the display goes (\(l))")
    }
}
check(lostBefore == 17 * 13 && lostNow == 0, "the display gone at once loses a window each time (\(lostBefore)), after the wait none (\(lostNow))")
check(waitedLongest < 2 * StageRelease.pollInterval, "it goes as soon as the last one has left (\(waitedLongest) s after)")
clock = 0
let hung = await StageRelease.leave(left3, display: stage, listed: { listing([11: 0, 12: nil, 13: 20], at: clock)($0) }, now: { clock }, pause: { tick() })
check(hung.still == 1 && hung.seconds >= StageRelease.commitDeadline && hung.seconds < StageRelease.commitDeadline + 0.02, "one that never commits holds it a second, no more (\(hung))")
clock = 0
let quitLeft = StageRelease.leaveForQuit(left3, display: stage, listed: { listing([11: 0, 12: 80, 13: 40], at: clock)($0) }, now: { clock }, pause: { tick() })
check(quitLeft.still == 0 && quitLeft.seconds < 0.1, "Quit goes on as soon as they have left (\(quitLeft))")
clock = 0
let quitHung = StageRelease.leaveForQuit(left3, display: stage, listed: { listing([11: 0, 12: nil, 13: nil], at: clock)($0) }, now: { clock }, pause: { tick() })
check(quitHung.still == 2 && quitHung.seconds >= 0.29 && quitHung.seconds < 0.33, "Quit waits 0.3 s at most (\(quitHung))")
check(StageRelease.quitDeadline * 2 < 1, "twice in one Quit (the picked window's display, the Virtual Desktop) well inside HostShutdown's 3 s")
check(StageRelease.leftLine(windows: 0, still: 0, seconds: 0) == nil, "no window, no line")
check(StageRelease.leftLine(windows: 1, still: 0, seconds: 0.0341) == "Virtual Desktop: its window had left it after 34 ms.", "one window's line")
check(StageRelease.leftLine(windows: 3, still: 0, seconds: 0.12) == "Virtual Desktop: its 3 windows had left it after 120 ms.", "three windows' line")
check(StageRelease.leftLine(windows: 3, still: 1, seconds: 1.004)
      == "Virtual Desktop: 1 of its 3 windows had not left it after 1004 ms; macOS puts that one somewhere as it goes.", "one that stayed")
check(StageRelease.leftLine(windows: 3, still: 2, seconds: 1)?.hasSuffix("macOS puts those somewhere as it goes.") == true, "two that stayed")
// The wiring: the Virtual Desktop's removal and Quit wait between the moves and the display's going; Quit for the picked window too.
if let away = coordinator.range(of: "    private func takeVirtualDesktopAway(movesWindows: Bool") {
    let rest = coordinator[away.upperBound...]
    let body = String(rest[..<(rest.range(of: "\n    }\n")?.lowerBound ?? rest.endIndex)])
    let moves = body.range(of: "moveVirtualDesktopWindowsOut(waitsForFullScreen: true)\n"), waits = body.range(of: "await StageRelease.leave(out.sent, display: out.display,")
    let still = body.range(of: "            guard displays.exists(.desktop), !shuttingDown, headlessDisplay?.displayID == made else { return false }\n        }\n        displays.remove(.desktop)\n")
    check(moves != nil && waits != nil && still != nil && moves!.upperBound <= waits!.lowerBound && waits!.upperBound <= still!.lowerBound,
          "the Virtual Desktop goes once its windows have left it, if it is there still")
} else { check(false, "takeVirtualDesktopAway not found") }
if let quit = coordinator.range(of: "package func shutdownForExit() {") {
    let rest = coordinator[quit.upperBound...]
    let body = rest[..<(rest.range(of: "\n    }\n")?.lowerBound ?? rest.endIndex)]
    let moves = body.range(of: "moveVirtualDesktopWindowsOut(waitsForFullScreen: false)"), all = body.range(of: "displays.removeAll()")
    let waits = body.range(of: "if let out = leavingVirtualDesktop() { StageRelease.leaveForQuit(out.sent, display: out.display,")
    check(moves != nil && waits != nil && all != nil && moves!.upperBound <= waits!.lowerBound && waits!.upperBound <= all!.lowerBound,
          "Quit holds the Virtual Desktop until its windows have left it")
}
check(coordinator.contains("desktopBook.items.map { (id: $0.key, to: $0.value.entry.put) }, CGDisplayBounds(d.displayID))"), "each window's place is where the app took it")
if let release = stageSource.range(of: "    func release() {\n") {
    let rest = stageSource[release.upperBound...]
    let body = rest[..<(rest.range(of: "\n    }\n")?.lowerBound ?? rest.endIndex)]
    let home = body.range(of: "releaseWindow()"), waits = body.range(of: "StageRelease.leaveForQuit([(id: w.placement.windowID, to: w.placement.originalFrame)]")
    let forgets = body.range(of: "homeward = nil"), goes = body.range(of: "destroyDisplay()")
    check(home != nil && waits != nil && forgets != nil && goes != nil && home!.upperBound <= waits!.lowerBound
          && waits!.upperBound <= forgets!.lowerBound && waits!.upperBound <= goes!.lowerBound, "Quit holds the picked window's display until it has left")
} else { check(false, "VirtualStage.release not found") }

// #426: where a window sent off the stage goes. On a Mac with no monitor Sill's display is the only one (macOS's stand-in
// goes as it comes), so a window "moved off" it was centred on it again and moved again at each tap: nowhere, nothing moved.
check(StageRelease.homeDisplay(stage: 9, main: 1, online: [1, 9]) == 1, "a monitor beside the stage: the main display")
check(StageRelease.homeDisplay(stage: 9, main: 9, online: [9]) == nil, "#426: Sill's display the Mac's only one: nowhere, nothing moved")
check(StageRelease.homeDisplay(stage: 9, main: 9, online: [9, 4]) == 4, "the stage the main display, another there (Sill's Desktop display): that one")
check(StageRelease.homeDisplay(stage: 9, main: 5, online: [9, 4, 5]) == 5, "two others: the main one")
check(StageRelease.nowhereToEvictLine == "Sill's display is this Mac's only display, so the windows on it stay where they are; the picked one is raised over them.",
      "the line once a display: \(StageRelease.nowhereToEvictLine)")
check(stageSource.contains("guard let target = StageRelease.homeDisplay(stage: d.displayID, main: CGMainDisplayID(),"),
      "the eviction asks StageRelease.homeDisplay first")
check(stageSource.contains("if saidNowhereToEvict != d.displayID { print(StageRelease.nowhereToEvictLine); saidNowhereToEvict = d.displayID }\n            return\n        }"),
      "with nowhere to go it moves nothing and says so once a display")
check(stageSource.contains("WindowSizer.homeFrame(size: (known?.frame ?? rect).size, on: target)"), "a stranger goes to that display")
check(stageSource.contains("if case .onto = p.home {\n            let home = p.originalFrame\n") && stageSource.contains("p = p.homed(at: home)\n        }"),
      "a picked window's home on the stage moves only when StageRelease.home says so (else its frame stays, for the stand-in)")
// The home follows its screen (StageRelease.home): every read of it goes through the displays as they are.
check(sizer.contains("            switch home {\n            case .at(let frame): return frame\n            case .onto(let display): return WindowSizer.homeFrame(size: readFrame.size, on: display)\n"),
      "a placement's original frame is where its home is now")
check(sizer.contains("return StageRelease.home(readFrame, then: displays, now: WindowSizer.displaysNow(), main: CGMainDisplayID())"), "by StageRelease.home, from the displays now")
check(sizer.contains("title: window.title ?? \"\",\n                         displays: Self.displaysNow())"), "the displays are read with the window's frame")
check(sizer.contains("displays: displays.isEmpty ? [] : StageRelease.others(WindowSizer.displaysNow(), than: gone ?? kCGNullDirectDisplay))"), "another home is noted with the displays it is read among")
check(stageSource.contains("if off { settled = listed.map { w.placement.homed(at: $0, off: d.displayID) } }"), "where it came to rest follows its screen too, never Sill's display")
check(stageSource.contains("guard StageRelease.atRest(last: last, now: now, gone: gone) else { continue }\n            let listed = WindowSizer.liveBounds(of: p.windowID"),
      "the look after the removal judges nothing while macOS moves the displays")
if let read = stageSource.range(of: "        let displays = WindowSizer.displaysNow(), gone = d.displayID\n"), let going = stageSource.range(of: "destroyDisplay(note: left") {
    check(read.upperBound <= going.lowerBound, "the displays are read just before Sill's goes")
} else { check(false, "the displays are not read as Sill's goes") }
check(coordinator.contains("                if covered, WindowSizer.raise(element) { Stats.shared.bump(\"win.raised\") }\n            } else if"),
      "a cover on the stage is lifted over, as on a real screen")

print(failed == 0 ? "stage-release: \(passed) checks passed (the model: \(cases) commit times each way; the old order lost \(oldOrderLost); \(desks) desks, bare points lost \(bareLost) of \(bareMain))"
                  : "stage-release: \(failed) of \(passed + failed) checks FAILED")
exit(failed == 0 ? 0 : 1)
