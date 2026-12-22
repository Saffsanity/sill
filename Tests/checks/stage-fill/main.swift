// Fill the Picture (issue #518): StageFill against apps on a simulated clock, as VirtualStage.prepare plays it.
import CoreGraphics
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1 } else { fails += 1; print("FAIL \(name)") } }
func s(_ w: CGFloat, _ h: CGFloat) -> CGSize { CGSize(width: w, height: h) }
func w(_ z: CGSize) -> String { "\(Int(z.width.rounded()))×\(Int(z.height.rounded()))" }
let same = StageFill.same

// MARK: - The filled size

let phone = s(377, 340), wide = s(718, 299), pad = s(1117, 610), roomy = s(4096, 4066)
func filled(_ picture: CGSize, _ window: CGSize, _ most: CGSize = roomy) -> String { StageFill.size(picture: picture, holding: window, most: most).map(w) ?? "none" }
check("Notes on an iPhone upright: 709×340 becomes 709×640 (\(filled(phone, s(709, 340))))", filled(phone, s(709, 340)) == "709×640")
check("a terminal's 720×522 becomes 720×650 (\(filled(phone, s(720, 522))))", filled(phone, s(720, 522)) == "720×650")
check("a browser's 500×375 for 377×235 becomes 602×375 (\(filled(s(377, 235), s(500, 375))))", filled(s(377, 235), s(500, 375)) == "602×375")
check("600×400 on its side, 718×299, becomes 961×400 (\(filled(wide, s(600, 400))))", filled(wide, s(600, 400)) == "961×400")
check("#385's own: 480×600 for 404×252 becomes 962×600 (\(filled(s(404, 252), s(480, 600))))", filled(s(404, 252), s(480, 600)) == "962×600")
check("a window of the picture's size: nothing to ask", filled(phone, phone) == "none")
check("within 2 points of it: nothing to ask", filled(phone, s(379, 342)) == "none" && filled(phone, s(379.9, 340)) != "none")
check("smaller on both sides, or on one alone: nothing to ask, it cannot grow", filled(pad, s(740, 400)) == "none" && filled(pad, s(740, 610)) == "none")
check("of the picture's shape already: nothing to ask", filled(phone, s(754, 680)) == "none")
check("no room for it: nothing to ask", filled(phone, s(709, 340), s(709, 639)) == "none" && filled(phone, s(709, 340), s(708, 700)) == "none"
      && filled(phone, s(709, 340), s(709, 640)) == "709×640")
check("a size that is none: nothing to ask", filled(s(0, 340), s(709, 340)) == "none" && filled(phone, s(.nan, 340)) == "none"
      && filled(phone, s(.infinity, 340)) == "none")
check("what fills: larger, in the picture's shape", StageFill.fills(s(709, 640), picture: phone) && !StageFill.fills(s(709, 340), picture: phone)
      && !StageFill.fills(phone, picture: phone) && !StageFill.fills(s(200, 180), picture: phone))
check("a filled size of a flat picture, rounded up a point: it fills, and nothing more is asked", filled(s(743, 207), s(948, 253)) == "948×265"
      && StageFill.fills(s(948, 265), picture: s(743, 207)) && filled(s(743, 207), s(948, 265)) == "none")

// MARK: - Apps, and the stage as VirtualStage.prepare plays it

/// A window's app: what it answers to a size, and when the window list and Accessibility show it.
struct App {
    var home = s(1200, 800)
    var least = s(100, 80), most = s(9000, 9000)
    var grid = s(1, 1)                              // sizes in steps, rounded down
    var lag = 0.03, axLag = 0.0                     // seconds until the window list, and Accessibility, show a size
    var busyUntil = 0.0                             // answers nothing before this
    var keeps = true                                // false: a second after a size it sizes itself `own`
    var own = s(600, 340)
    var sizes: [(at: Double, size: CGSize)] = []    // what it was asked, as it answers

    func answer(_ z: CGSize) -> CGSize {
        s(min(max((z.width / grid.width).rounded(.down) * grid.width, least.width), most.width),
          min(max((z.height / grid.height).rounded(.down) * grid.height, least.height), most.height))
    }
    mutating func write(_ z: CGSize, at t: Double) {
        let took = max(t, busyUntil)
        sizes.append((took, answer(z)))
        if !keeps { sizes.append((took + 1, own)) }
    }
    func size(at t: Double, after lag: Double) -> CGSize {
        var now = home
        for z in sizes.sorted(by: { $0.at < $1.at }) where z.at + lag <= t + 1e-9 { now = z.size }
        return now
    }
}

/// The Mac: one app's window on Sill's display, the clock, and the loop of VirtualStage.prepare's step (6).
@MainActor final class Stage {
    var app: App
    var display: CGSize                             // the room under its menu bar
    var t = 0.0
    var hold = StageFill.Hold()
    var asks: [CGSize] = []
    var remakes = 0
    var placed: (picture: CGSize, size: CGSize)?
    private let start = ContinuousClock.now

    /// `display` nil: made as StreamCoordinator.wantedStage has it made, for an iPhone's or an iPad's picture at 1x.
    init(_ app: App, for picture: CGSize, display: CGSize? = nil, fills: Bool = true) {
        self.app = app
        let env = VirtualDisplaySize.envelope(panel: picture, windowSize: picture)
        let made = s(max(env.width, app.home.width), max(env.height, app.home.height))
        self.display = display ?? (fills ? StageFill.roomier(made, picture: picture, window: app.home) : made)
    }
    var listed: CGSize { app.size(at: t, after: app.lag) }

    private func wait(from: CGSize, to: CGSize, patient: Bool) async {
        func rect(_ z: CGSize) -> CGRect { CGRect(origin: .zero, size: z) }
        _ = await StagePlacementWait.wait(before: rect(from), target: rect(to), axSize: app.size(at: t, after: app.axLag), refitting: patient,
                                          read: { rect(listed) }, now: { start.advanced(by: .milliseconds(Int((t * 1000).rounded()))) }, pause: { t += 0.02 })
    }

    /// One prepare: the window's size as it is captured, the asks it took and its seconds.
    @discardableResult
    func prepare(_ picture: CGSize, fills: Bool = true, pick: Bool = false) async -> CGSize {
        let began = t
        asks = []
        var fill: StageFill?, grew = false, askedAll = false, live = listed
        if pick { hold = StageFill.Hold() }
        for attempt in 0..<8 {
            let before = listed
            let mayGrow = !grew
            if attempt == 0, fills { fill = hold.begin(7, picture: picture, found: before, room: roomy, now: t) }
            let dest = fill?.asked ?? picture, lastWord = fill?.ask == .last
            if mayGrow, fill != nil, dest.width > display.width + 2 || dest.height > display.height + 2 {
                grew = true; remakes += 1
                display = s(max(display.width, dest.width), max(display.height, dest.height))
                t += 0.5                                // a new display; the window went home and comes back
                continue
            }
            let left = attempt == 0 && same(dest, picture) && placed.map { same($0.picture, picture) && same($0.size, before) } == true
            if (same(before, dest) && !lastWord) || left {
                live = before
                if !same(before, dest) { askedAll = true }
            } else {
                let refitting = attempt == 0 && placed.map { !same($0.picture, dest) } == true
                asks.append(dest)
                app.write(dest, at: t)
                await wait(from: before, to: dest, patient: refitting || [.probe, .again, .retry].contains(fill?.ask))
                if refitting, !same(listed, dest) {
                    app.write(dest, at: t)
                    await wait(from: listed, to: dest, patient: true)
                }
                live = listed
                if let f = fill, !refitting, f.looksAgain(had: before, took: live, probe: display) {
                    await wait(from: live, to: dest, patient: true)
                    live = listed
                }
            }
            if !askedAll, var next = fill {
                let size = next.next(had: before, took: live, most: mayGrow ? roomy : display, probe: display)
                fill = next
                if size != nil { continue }
            }
            if (live.width > display.width + 2 || live.height > display.height + 2) && !grew {
                grew = true; remakes += 1
                display = s(max(display.width, live.width), max(display.height, live.height)); t += 0.5
                continue
            }
            break
        }
        placed = (picture, live)
        if !askedAll { hold.placed(7, picture: picture, size: live, ask: fill?.ask, now: t) }
        took = t - began
        return live
    }
    private(set) var took = 0.0

    /// The catalog's look every two seconds: a window at another size than captured restarts the stream. How many did in
    /// `seconds`, and when the last was.
    func watch(_ picture: CGSize, seconds: Double, fills: Bool = true) async -> (restarts: Int, last: Double) {
        let began = t
        var restarts = 0, last = 0.0
        while t - began < seconds {
            t += 2
            if !same(listed, placed!.size) { restarts += 1; last = t - began; await prepare(picture, fills: fills) }
        }
        return (restarts, last)
    }
}

/// How large a Mac point is drawn on the device: the window aspect-fit in the picture.
func scale(_ picture: CGSize, _ size: CGSize) -> CGFloat { min(picture.width / size.width, picture.height / size.height) }
func covers(_ picture: CGSize, _ size: CGSize) -> CGFloat {
    let k = scale(picture, size)
    return size.width * k * size.height * k / (picture.width * picture.height)
}
@MainActor func run(_ app: App, _ picture: CGSize, display: CGSize? = nil, fills: Bool = true) async -> (Stage, CGSize) {
    let stage = Stage(app, for: picture, display: display, fills: fills)
    let size = await stage.prepare(picture, fills: fills)
    return (stage, size)
}

do {
    let (m, z) = await run(App(), phone)
    check("an app that takes the picture's size: asked once, as before", same(z, phone) && m.asks == [phone] && m.took < 0.1)
}
for (name, least, picture, wants) in [("Notes", s(709, 200), phone, s(709, 640)), ("a terminal", s(720, 522), phone, s(720, 650)),
                                      ("a browser", s(500, 375), s(377, 235), s(602, 375)), ("a chat", s(600, 400), wide, s(961, 400)),
                                      ("#385's window", s(480, 600), s(404, 252), s(962, 600))] {
    let (m, z) = await run(App(least: least), picture)
    let bars = App(least: least).answer(picture)
    check("\(name): asked twice, it fills (\(w(z)), \(m.asks.map(w)))", same(z, wants) && m.asks.count == 2 && covers(picture, z) > 0.99 && covers(picture, bars) < 0.95)
    check("\(name): the text is the size it had with the bars", abs(scale(picture, z) - scale(picture, bars)) < 0.005 * scale(picture, bars))
    check("\(name): within a quarter of a second (\(Int(m.took * 1000)) ms)", m.took < 0.25)
    let again = await m.watch(picture, seconds: 20)
    check("\(name): and it stays, no restart after it", again.restarts == 0)
    let restart = await m.prepare(picture)
    check("\(name): a restart finds it there and asks nothing", same(restart, wants) && m.asks.isEmpty)
    let (o, off) = await run(App(least: least), picture, fills: false)
    check("\(name), the switch off: asked once, its bars as before", same(off, bars) && o.asks == [picture])
}
do {
    let settings = App(least: s(740, 470), most: s(740, 9000))
    let (m, z) = await run(settings, pad)
    check("a window that cannot grow wider (740 points on an iPad): asked once, bars as before", same(z, s(740, 610)) && m.asks.count == 1 && m.took < 0.1)
    let (n, y) = await run(settings, phone)
    check("the same on an iPhone upright: its height gives, and it fills (\(w(y)))", same(y, s(740, 668)) && n.asks.count == 2)
    let (o, x) = await run(settings, wide)
    check("the same on its side, where only its width could: tried twice, bars as before (\(Int(o.took * 1000)) ms)",
          same(x, s(740, 470)) && o.asks.count == 3 && o.took < 0.6)
    check("and once: a restart asks nothing", await o.prepare(wide) == x && o.asks.isEmpty)
}
do {
    let (m, z) = await run(App(home: s(320, 480), least: s(320, 480), most: s(320, 480)), s(404, 252))
    check("both sides fixed: three asks, the last the picture's, its size as before (\(Int(m.took * 1000)) ms)",
          same(z, s(320, 480)) && m.asks.count == 3 && same(m.asks[2], s(404, 252)) && m.took < 0.6)
    let tiny = await run(App(home: s(300, 200), least: s(300, 200), most: s(300, 200)), phone)
    check("fixed and smaller than the picture: asked once", tiny.0.asks.count == 1)
}
do {
    let (m, z) = await run(App(home: s(709, 340), least: s(709, 200)), phone)
    check("at its least size already, which looks like no answer: found out, and it fills (\(m.asks.map(w)))",
          same(z, s(709, 640)) && m.asks.count == 4 && m.took < 0.7)
    let small = await run(App(home: s(500, 375), least: s(500, 375)), s(377, 235))
    check("the same in both sides", same(small.1, s(602, 375)))
}
do {
    let (m, z) = await run(App(home: s(700, 700), least: s(300, 300), grid: s(7, 14)), phone)
    check("a grid under the picture's size: asked once", same(z, s(371, 336)) && m.asks.count == 1)
    let (n, y) = await run(App(least: s(560, 300), grid: s(7, 14)), phone)
    check("a grid over it: fills but for a part of a cell (\(w(y)))", covers(phone, y) > 0.96 && n.asks.count <= 3)
    check("and rests", await n.watch(phone, seconds: 20).restarts == 0)
}

// Late answers: the end is where it was before this, and the restarts end.
for (list, ax) in [(0.3, 0.0), (0.45, 0.0), (0.12, 0.12), (0.2, 0.2), (0.3, 0.3), (0.8, 0.8), (1.5, 1.5), (0.8, 0.3)] {
    for least in [s(100, 80), s(709, 200)] {
        for start in [s(1200, 800), s(1728, 1079), s(709, 340), s(500, 900)] {
            let app = App(home: s(max(start.width, least.width), max(start.height, least.height)), least: least, lag: list, axLag: ax)
            // One at its least already, whose answers come later than the longer look: nothing tells it from a window that
            // answers nothing, so its bars stay, as before this.
            let unknown = same(app.home, s(709, 340)) && ax > 0.2
            let wants = least.width > 300 ? (unknown ? s(709, 340) : s(709, 640)) : phone
            let m = Stage(app, for: phone)
            _ = await m.prepare(phone)
            let late = await m.watch(phone, seconds: 40)
            check("answers \(list) s late (Accessibility \(ax)\(unknown ? ", at its least already" : "")), least \(w(least)), from \(w(start)): ends at \(w(wants)) (\(w(m.listed)), \(late.restarts) restarts, the last after \(Int(late.last)) s)",
                  same(m.listed, wants) && same(m.placed!.size, wants) && late.restarts <= 4 && late.last <= 12)
            check("…with no new display", m.remakes == 0)
        }
    }
}
do {
    // Accessibility at once, the list late (1Password, 2026-09-23): waited for, one ask.
    let (m, z) = await run(App(lag: 0.45), phone)
    check("the list 0.45 s late, Accessibility at once: one ask, waited for", same(z, phone) && m.asks.count == 1)
    // Busy for a second (a browser, 2026-11-20): what was asked meanwhile lands in order, the picture's last.
    let busy = Stage(App(busyUntil: 1.07), for: phone)
    await busy.prepare(phone)
    check("busy for a second: the last it was asked is the picture's size", same(busy.asks.last!, phone))
    let after = await busy.watch(phone, seconds: 30)
    check("and there it ends (\(w(busy.listed)), \(after.restarts) restarts)", same(busy.listed, phone) && after.restarts <= 3)
}

// An app that sizes itself again.
do {
    let m = Stage(App(least: s(709, 200), keeps: false, own: s(900, 340)), for: phone)
    let first = await m.prepare(phone)
    let lost = await m.watch(phone, seconds: 120)
    check("an app that does not keep the size: filled at first (\(w(first))), left alone after two losses (\(lost.restarts) restarts in two minutes)",
          same(first, s(709, 640)) && m.asks.count == 1)
    m.app.keeps = true; m.app.sizes = []
    await m.prepare(phone, pick: true)
    check("picked again: filled again", m.asks.count >= 2)
    // The person drags a corner ten seconds later, twice: filled again each time.
    let d = Stage(App(least: s(709, 200)), for: phone)
    await d.prepare(phone)
    for _ in 0..<4 {
        d.t += 10
        d.app.sizes.append((d.t, s(1000, 500))); d.t += 1
        let z = await d.prepare(phone)
        check("a size changed long after it was given: filled again", same(z, s(709, 640)))
    }
}
do {
    // The hold by itself: what a restart starts with. `z`: the filled size it was given and took.
    let z = s(709, 640), own = s(900, 340), room = s(1440, 1440)
    var h = StageFill.Hold()
    check("a new window may be filled, from the picture's size", h.begin(1, picture: phone, found: s(1200, 800), room: room, now: 0) == StageFill(picture: phone) && !h.gaveUp)
    h.placed(1, picture: phone, size: z, ask: .filled, now: 0)
    check("lost once, soon: again", h.begin(1, picture: phone, found: own, room: room, now: 2) == StageFill(picture: phone) && !h.gaveUp)
    h.placed(1, picture: phone, size: z, ask: .filled, now: 2)
    check("lost twice, soon: no more, and the log says so once", h.begin(1, picture: phone, found: own, room: room, now: 4) == nil && h.gaveUp)
    h.placed(1, picture: phone, size: s(709, 340), ask: nil, now: 4)
    check("nor at the next restart, with no second line", h.begin(1, picture: phone, found: own, room: room, now: 6) == nil && !h.gaveUp)
    check("another picture (a turn): yes", h.begin(1, picture: wide, found: own, room: room, now: 8) != nil)
    check("another window: yes", h.begin(2, picture: phone, found: own, room: room, now: 8) != nil)
    h.placed(2, picture: phone, size: z, ask: .filled, now: 10)
    _ = h.begin(2, picture: phone, found: own, room: room, now: 12); h.placed(2, picture: phone, size: z, ask: .filled, now: 12)
    check("a loss after five seconds counts for nothing, and clears the one before", h.begin(2, picture: phone, found: own, room: room, now: 17.5) != nil)
    h.placed(2, picture: phone, size: z, ask: .filled, now: 17.5)
    check("so the next soon is the first again", h.begin(2, picture: phone, found: own, room: room, now: 19) != nil)
    // Restarts that find it where it was do not start its time again.
    var r = StageFill.Hold()
    r.placed(3, picture: phone, size: z, ask: .filled, now: 0)
    for t in [2.0, 4, 6] { _ = r.begin(3, picture: phone, found: z, room: room, now: t); r.placed(3, picture: phone, size: z, ask: .filled, now: t) }
    _ = r.begin(3, picture: phone, found: own, room: room, now: 7); r.placed(3, picture: phone, size: z, ask: .filled, now: 7)
    check("held for seven seconds through restarts: no loss counted", r.begin(3, picture: phone, found: own, room: room, now: 8) != nil)
    // One found at another size soon after each placement, four times running, whatever the reason.
    var m = StageFill.Hold()
    m.placed(4, picture: phone, size: s(1200, 800), ask: .last, now: 0)
    var given = 0
    for i in 1...6 {
        if m.begin(4, picture: phone, found: s(1200 - CGFloat(i) * 20, 800), room: room, now: Double(i) * 2) != nil { given += 1 }
        m.placed(4, picture: phone, size: s(1200, 800), ask: .last, now: Double(i) * 2)
    }
    check("never at rest: left alone after the fourth time (\(given))", given == 3)
    // A late answer: a window that answered nothing, and has since.
    var l = StageFill.Hold()
    l.placed(5, picture: phone, size: s(1200, 800), ask: .last, now: 0)
    let late = l.begin(5, picture: phone, found: s(709, 340), room: room, now: 2)
    check("the picture's size answered late, with its least: the filled size at once", late?.ask == .filled && late.map { same($0.asked, z) } == true)
    let fresh = StageFill(picture: phone), kept = s(1200, 800)
    func after(_ ask: StageFill.Ask?, _ at: CGSize, _ found: CGSize, _ room: CGSize = s(1440, 1440)) -> StageFill {
        StageFill(picture: phone, after: ask, at: at, found: found, room: room)
    }
    check("the same after the picture's size asked again", after(.again, s(709, 700), s(709, 340)).ask == .filled)
    check("…where there is no room for it: from the picture's size", after(.last, kept, s(709, 340), s(709, 600)) == fresh)
    check("the picture's size itself come late: nothing more to ask", after(.last, kept, phone) == fresh)
    check("larger than it was: the probe answered late, no least", after(.last, kept, s(1284, 1158)) == fresh && after(.last, kept, s(1240, 800)) == fresh)
    check("changed after it had answered with the picture's size: a person's", after(.last, phone, s(709, 340)) == fresh && after(.again, phone, s(800, 600)) == fresh)
    let came = after(.retry, s(709, 340), z)
    check("the filled size come late: it is where it should be", came.ask == .filled && same(came.asked, z) && after(.filled, s(709, 340), z).ask == .filled)
    check("a size of its own after it: from the picture's size", after(.retry, z, own) == fresh && after(.filled, z, own) == fresh)
    for ask in [StageFill.Ask.picture, .probe] {
        check("changed by the person or its app after the \(ask) ask: from the picture's size", after(ask, kept, s(709, 340)) == fresh)
    }
    check("nothing asked before: from the picture's size", after(nil, kept, s(709, 340)) == fresh)
}
do {
    // What counts as an answer to the picture's size.
    let had = s(1200, 800), fresh2 = StageFill(picture: phone)
    func after2(_ ask: StageFill.Ask, _ at: CGSize, _ found: CGSize) -> StageFill { StageFill(picture: phone, after: ask, at: at, found: found, room: s(1440, 1440)) }
    check("smaller: an answer", StageFill.answered(picture: phone, had: had, took: s(709, 340)) && StageFill.answered(picture: phone, had: s(500, 900), took: s(709, 340)) == false)
    check("larger on a side than it was and than the picture: another ask's", !StageFill.answered(picture: phone, had: had, took: s(1200, 1083)))
    check("grown to the picture on a side it was smaller on: an answer", StageFill.answered(picture: phone, had: s(300, 900), took: s(377, 500)))
    check("the size it had: none", !StageFill.answered(picture: phone, had: had, took: s(1201, 799)))
    // A probe answered by the picture's size, late: another ask is the last word, since the probe is on its way.
    var f = StageFill(picture: phone)
    check("kept at the first ask: a probe", f.next(had: had, took: had, most: roomy, probe: s(1240, 840)) == s(1200, 840) && f.ask == .probe)
    var g = f
    check("the probe answered with the least: the filled size round it", g.next(had: had, took: s(709, 340), most: roomy, probe: s(1240, 840)).map { same($0, s(709, 640)) } == true && g.ask == .filled)
    g = f
    check("the probe answered with the picture's size: that size once more, the last word", g.next(had: had, took: phone, most: roomy, probe: s(1240, 840)) == phone && g.ask == .last)
    g = f
    check("the probe taken: the picture's size again", g.next(had: had, took: s(1200, 840), most: roomy, probe: s(1240, 840)) == phone && g.ask == .again)
    g = f
    check("the probe kept too: the picture's size, the last word", g.next(had: had, took: had, most: roomy, probe: s(1240, 840)) == phone && g.ask == .last)
    var h = g
    check("the last word answered with the least: the filled size", h.next(had: had, took: s(709, 340), most: roomy, probe: s(1240, 840)).map { same($0, s(709, 640)) } == true)
    var there = after2(.retry, s(709, 340), s(709, 640))
    check("a filled size come late: nothing more to ask", there.next(had: s(709, 640), took: s(709, 640), most: roomy, probe: roomy) == nil)
    check("a kept size gets a longer look at the first ask alone", fresh2.looksAgain(had: had, took: had, probe: s(1240, 840))
          && !fresh2.looksAgain(had: had, took: s(709, 340), probe: s(1240, 840)) && !g.looksAgain(had: had, took: had, probe: s(1240, 840))
          && !fresh2.looksAgain(had: s(300, 200), took: s(300, 200), probe: s(1240, 840)))
    func probe(_ kept: CGSize, _ room: CGSize) -> String { StageFill.probe(picture: phone, kept: kept, room: room).map(w) ?? "none" }
    check("a probe: the filled size where it fits, as much of it as does, none where nothing more does or nothing is to fill",
          probe(s(709, 340), roomy) == "709×640" && probe(s(709, 340), s(1240, 500)) == "709×500" && probe(s(709, 340), s(709, 340)) == "none"
          && probe(phone, roomy) == "none")
    h = g
    check("the last word not answered: nothing more", h.next(had: had, took: had, most: roomy, probe: s(1240, 840)) == nil)
}

// The display: one new one at most, and none for a probe.
do {
    let (m, z) = await run(App(least: s(900, 600)), phone, display: s(800, 800))
    check("a least size past the display: one new display, for the filled size at once (\(w(z)))", same(z, s(900, 812)) && m.remakes == 1 && m.asks.count == 2)
    let (n, y) = await run(App(least: s(900, 600)), phone, display: s(800, 800), fills: false)
    check("the switch off: one, for the least size, as before", same(y, s(900, 600)) && n.remakes == 1)
    // A window that keeps the size of the Mac's own screen, whatever it is asked (#477's 1708×1087).
    let (o, x) = await run(App(home: s(1708, 1087), least: s(1708, 1087), most: s(1708, 1087)), s(786, 1586), display: s(3172, 3172))
    check("a window that keeps its size whatever it is asked: three asks, the probe what the display holds, never a new one for it (\(o.asks.map(w)))",
          same(x, s(1708, 1087)) && o.asks.count == 3 && same(o.asks[1], s(1708, 3172)) && o.remakes == 0)
    let (q, y2) = await run(App(home: s(1032, 797), least: s(1032, 797)), s(485, 269))
    check("at a large least size already, its filled size past the display: found out by a little, then one new display (\(q.asks.map(w)))",
          same(y2, s(1437, 797)) && q.asks.count == 4 && q.remakes == 1)
    let (_, huge) = await run(App(home: s(5000, 4000), least: s(5000, 4000)), phone, display: s(6000, 6000))
    check("a filled size past the largest display: bars as before", same(huge, s(5000, 4000)))
}

// 20,000 random apps and pictures.
struct Random: RandomNumberGenerator { var x: UInt64; mutating func next() -> UInt64 { x = x &* 6364136223846793005 &+ 1442695040888963407; return x ^ (x >> 29) } }
do {
    var r = Random(x: 518), bad: [String] = [], filledCount = 0, taken = 0, most = 0, longest = 0.0
    func pick(_ a: Double, _ b: Double) -> CGFloat { CGFloat(Double.random(in: a...b, using: &r).rounded()) }
    for _ in 0..<20_000 {
        let picture = s(pick(200, 1400), pick(150, 1400))
        let least = s(pick(80, 1100), pick(60, 900))
        let app = App(home: s(max(least.width, pick(200, 1800)), max(least.height, pick(200, 1200))), least: least,
                      lag: Double.random(in: 0...0.4, using: &r))
        let m = Stage(app, for: picture)
        let z = await m.prepare(picture)
        let bars = app.answer(picture), what = "\(w(picture)), least \(w(least)), home \(w(app.home)): \(w(z)) by \(m.asks.map(w))"
        most = max(most, m.asks.count); longest = max(longest, m.took)
        if m.asks.count > 5 || m.remakes > 1 { bad.append("too many: \(what)") }
        if same(bars, picture) { taken += 1; if !same(z, picture) || m.asks.count > 4 { bad.append("it could go as small: \(what)") }; continue }
        let room = StageFill.size(picture: picture, holding: bars, most: roomy) != nil
        if room {
            filledCount += 1
            if covers(picture, z) < 0.985 { bad.append("bars: \(what)") }
            if abs(scale(picture, z) - scale(picture, bars)) > 0.012 * scale(picture, bars) { bad.append("another text size: \(what)") }
        } else if !same(z, bars) { bad.append("not as before: \(what)") }
    }
    for line in bad.prefix(8) { print("     \(line)") }
    check("20,000 random apps and pictures: \(filledCount) that would not go as small fill the picture at the same text size, \(taken) take its size (\(bad.count) not; at most \(most) asks, \(Int(longest * 1000)) ms)",
          bad.isEmpty && filledCount > 5_000 && taken > 1_000)
}

// MARK: - Room for it when the display is made

func room(_ p: CGSize, _ own: CGSize, _ base: CGSize = s(800, 800)) -> String { w(StageFill.roomier(base, picture: p, window: own)) }
check("an iPhone upright and a large window: the window and a little (\(room(phone, s(1200, 800))))", room(phone, s(1200, 800)) == "1240×840")
check("a flat picture and a small window: the filled size round its own (\(room(s(404, 252), s(480, 600))))", room(s(404, 252), s(480, 600)) == "962×800")
check("a flat picture and a tall window: the filled size round 800×600 (\(room(s(404, 252), s(820, 900))))", room(s(404, 252), s(820, 900)) == "962×940")
check("a window no larger than the picture: the room as it is", room(pad, s(740, 400)) == "800×800" && room(phone, phone) == "800×800"
      && room(pad, s(1100, 600), s(1117, 610)) == "1117×610")
check("never less than the room", room(phone, s(500, 375), s(2234, 2234)) == "2234×2234")
do {
    // With that room, no least size up to 800×600 needs the display made again.
    var r = Random(x: 385), again = 0
    for _ in 0..<2_000 {
        let picture = s(CGFloat(Int.random(in: 300...460, using: &r)), CGFloat(Int.random(in: 200...900, using: &r)))
        let least = s(CGFloat(Int.random(in: 100...800, using: &r)), CGFloat(Int.random(in: 100...600, using: &r)))
        let (m, _) = await run(App(least: least), picture)
        again += m.remakes
    }
    check("2,000 phones and least sizes up to 800×600: no display made again (\(again))", again == 0)
}

// MARK: - The words

typealias F = FillPictureWords
check("the switch: Fill the Picture on a device, Fill the picture on the Mac", F.row == "Fill the Picture" && F.macSwitch == "Fill the picture")
check("under a device's switch, on: what happens, and that the text keeps its size",
      F.footnote(on: true) == "When an app can’t make its window as small as the picture, the window gets wider or taller to fill it. The text stays the same size.")
check("off: what shows instead", F.footnote(on: false) == "An app that can’t make its window as small as the picture shows black bars beside it.")
check("the Mac's: the same, of your device's picture",
      F.macNote == "When an app can’t make its window as small as your device’s picture, Sill makes it wider or taller to fill the picture, instead of showing black bars beside it. The text stays the same size.")
check("curly apostrophes, no straight one", [F.row, F.macSwitch, F.footnote(on: true), F.footnote(on: false), F.macNote].allSatisfy { !$0.contains("'") })
check("the log's lines", StageFill.line(app: "Notes", least: "709×340", filled: "709×640", picture: "377×340")
      == "Fill the Picture: Notes is at least 709×340 pt for a picture of 377×340; asking for 709×640."
      && StageFill.lostLine(app: "Notes") == "Fill the Picture: Notes does not keep the size it is given, so its window stays at the one it takes.")

// MARK: - The host asks by it

let root = FileManager.default.currentDirectoryPath
func text(_ p: String) -> String { (try? String(contentsOfFile: root + "/" + p, encoding: .utf8)) ?? "" }
let stage = text("Sources/SillHost/VirtualStage.swift"), host = text("Sources/SillHost/StreamCoordinator.swift")
check("the stage: the rule's next size, a probe held to the display there is, one new display at most, the last word written wherever the window is",
      stage.contains("next.next(had: had, took: live.size, most: most, probe: usable.size)") && stage.contains("let mayGrow = !grew &&")
      && stage.contains("if let before, !lastWord,") && stage.contains("if !p.positionOnly, lastWord ||") && stage.contains("[.probe, .again, .retry].contains(fill?.ask)")
      && stage.contains("f.looksAgain(had: crossed.size, took: live.size, probe: usable.size)"))
check("the stage: the hold asked before, told after", stage.contains("fill = fillHold.begin(p.windowID, picture: pictureDest.size, found: before.size, room: most")
      && stage.contains("fillHold.placed(p.windowID, picture: pictureDest.size, size: live.size, ask: fill?.ask"))
check("the stage is told the switch, and a change of it sizes the window again", host.contains("fills: config.fillPicture)")
      && host.contains("if new.fillPicture != config.fillPicture, case .window = active { return true }") && stage.contains("askedFills == fills"))
check("the display is made with room for it", host.contains("if config.fillPicture { env = StageFill.roomier(env, picture: size, window: own) }"))
check("a window on the Mac's own screen: the same rule, within that screen", host.contains("fill.next(had: had, took: fit.after.size, most: room, probe: room)"))

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
