import CoreGraphics
import Foundation

// Use When Open Flat (iOSClient/LaptopFlat.swift; Noah, 2026-12-27): the iPhone Duo's laptop layout with the Duo open flat and
// held upright; and Laptop Keyboard on a screen without a fold that is as large (LaptopScreen; Noah, 2026-12-28). The stream screen's posture is rebuilt here as the screen builds it (`Screen`), in every state there is, beside
// a table written down by hand; then what follows from it is compared with the Duo half folded, number by number; then the
// wiring, as text (SILL_CHECK_SOURCES: another folder of sources, for the mutants).

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; if failures <= 60 { print("FAIL (line \(line)): \(what())") } }
}
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }

// What iOS 27.1 reports (docs/iphone-duo-plan.md): the fold's frame is the same half folded and open flat; the cover has none.
let upright = CGSize(width: 669, height: 951), sideways = CGSize(width: 951, height: 669)
let coverUp = CGSize(width: 466, height: 678), coverSide = CGSize(width: 678, height: 466)
let across = rect(0, 455.5, 669, 40), down = rect(455.5, 0, 40, 669)

/// The stream screen, as StreamScreen's body makes its postures.
struct Screen {
    var read: DuoPosture
    var size: CGSize
    var laptopKeyboard = true, whenFlat = true, hidden = false
    var hardware = false, controller = false, tour = false, system = false, away = false

    var posed: DuoPosture { read.asLaptop(LaptopFlat.on(laptopKeyboard: laptopKeyboard, whenFlat: whenFlat), in: size) }
    var posture: DuoPosture { posed.forLayout(controlsHidden: hidden) }
    var split: DuoPosture.PortraitSplit { DuoPosture.portraitSplit(size, posture.info(in: size), aspect: 16.0 / 9.0, controls: 180) }
    var keyboard: LaptopKeyboard.Situation {
        LaptopKeyboard.Situation(switchOn: laptopKeyboard, folded: !hidden && LaptopScreen.place(size, fold: posture.info(in: size)) != nil, controlsHidden: hidden,
                                 systemKeyboard: system, hardwareKeyboard: hardware, controller: controller, tour: tour, away: away)
    }
    /// LaptopKeyboardPlace's.
    var place: LaptopKeyboard.Situation {
        LaptopKeyboard.Situation(switchOn: laptopKeyboard, folded: size.height > size.width && LaptopScreen.place(size, fold: posed.info(in: size)) != nil, controlsHidden: hidden,
                                 systemKeyboard: system, hardwareKeyboard: hardware, controller: controller, tour: tour, away: away)
    }
}

// MARK: The switch

check(LaptopFlat.switchKey == "Sill.laptopKeyboardFlat" && LaptopFlat.switchKey != LaptopKeyboard.switchKey && !LaptopFlat.defaultOn,
      "this device's own, off unless turned on")
check(!LaptopFlat.on(laptopKeyboard: false, whenFlat: false) && !LaptopFlat.on(laptopKeyboard: false, whenFlat: true)
      && !LaptopFlat.on(laptopKeyboard: true, whenFlat: false) && LaptopFlat.on(laptopKeyboard: true, whenFlat: true),
      "never on without Laptop Keyboard")

// MARK: Every state

enum Layout { case other, cover, coverSide, book, flatSide, laptop, flatUp }
func layout(_ s: Screen) -> Layout {
    let info = s.posture.info(in: s.size)
    switch s.posture.pose(s.size) {
    case .unknown: return .other
    case .closedUpright: return .cover
    case .closedSide: return .coverSide
    case .book: return info.verticalBand != nil ? .book : .other
    case .laptop: return info.horizontalBand != nil ? .laptop : .other
    case .flatLandscape: return info == .known(nil) ? .flatSide : .other
    case .flatPortrait: return info == .known(nil) ? .flatUp : .other
    }
}
// The table: hinge, screen, fold; the layout with the controls, in Full Screen, and with the controls and both switches on.
let table: [(DuoPosture.Hinge, CGSize, CGRect?, shown: Layout, full: Layout, both: Layout)] = [
    (.closed, coverUp, nil, .cover, .cover, .cover),
    (.closed, coverSide, nil, .coverSide, .coverSide, .coverSide),
    (.partiallyOpen, upright, across, .laptop, .flatUp, .laptop),
    (.partiallyOpen, sideways, down, .book, .flatSide, .book),
    (.fullyOpen, upright, across, .flatUp, .flatUp, .laptop),
    (.fullyOpen, sideways, down, .flatSide, .flatSide, .flatSide),
    (.unknown, upright, nil, .other, .other, .other),
    (.unknown, sideways, nil, .other, .other, .other),
]
for (hinge, size, fold, shown, full, both) in table {
    for bits in 0..<8 {
        let s = Screen(read: DuoPosture(hinge: hinge, fold: fold), size: size, laptopKeyboard: bits & 1 != 0, whenFlat: bits & 2 != 0, hidden: bits & 4 != 0)
        let on = s.laptopKeyboard && s.whenFlat
        let want = s.hidden ? full : on ? both : shown
        let name = "\(hinge) \(Int(size.width))×\(Int(size.height)), Laptop Keyboard \(s.laptopKeyboard), when flat \(s.whenFlat), Full Screen \(s.hidden)"
        check(layout(s) == want, "\(name): \(layout(s)), want \(want)")
        // Only one state of the Duo ever changes: open flat, upright, both switches on.
        let changes = on && hinge == .fullyOpen && size == upright
        check((s.posed == s.read) == !changes, "\(name): the posture as read, but there")
        check(s.posed.openFlat == changes, "\(name): marked as open flat, there alone")
        if !changes { check(s.posture == s.read.forLayout(controlsHidden: s.hidden), "\(name): as without this switch") }
        // Sill's keyboard: with its switch, where the layout is the laptop's.
        // (A screen of the Duo's size of which no hinge is said has it by its size alone: LaptopScreen, below.)
        if hinge == .unknown { continue }
        check(s.keyboard.shows == (s.laptopKeyboard && want == .laptop), "\(name): Laptop Keyboard shows \(s.keyboard.shows)")
        // The place says so in Full Screen too, as for the real pose, so nothing of iOS's comes back as it ends.
        check(s.place.takesPlace == (s.laptopKeyboard && both == .laptop && (hinge == .partiallyOpen || on)), "\(name): the keyboard of the place \(s.place.takesPlace)")
        // Full Screen on the inner display is the Duo open flat, whole: no mark of the laptop layout is left on it, and the console
        // says "flat" there, not a fold "taken as in the way", which nothing in Full Screen does.
        if s.hidden && fold != nil {
            check(s.posture == DuoPosture(hinge: .fullyOpen, fold: fold), "\(name): open flat, unmarked (\(s.posture))")
            check(s.posture.describe(size).contains(" flat, ") && !s.posture.describe(size).contains("taken"), "\(name): the console \(s.posture.describe(size))")
        }
        // The display by itself: no fold in the way open flat, whatever the layout.
        let inTheWay: FoldInfo = hinge == .unknown ? .inferred : .known(hinge == .partiallyOpen && !s.hidden ? fold : nil)
        check(s.posture.bentInfo(in: size) == inTheWay, "\(name): the fold by the display \(s.posture.bentInfo(in: size)), want \(inTheWay)")
    }
}
// Nothing to stand on: iOS has not said where the fold is, or says the one of the other way up for a moment as the Duo turns.
check(Screen(read: DuoPosture(hinge: .fullyOpen), size: upright).posed == DuoPosture(hinge: .fullyOpen), "no fold said: as read")
check(Screen(read: DuoPosture(hinge: .fullyOpen, fold: down), size: upright).posed == DuoPosture(hinge: .fullyOpen, fold: down), "the fold of the other way up: as read")
check(Screen(read: DuoPosture(hinge: .fullyOpen, fold: across), size: sideways).posed == DuoPosture(hinge: .fullyOpen, fold: across), "sideways: as read")
check(Screen(read: DuoPosture(hinge: .fullyOpen, fold: across), size: CGSize(width: 700, height: 700)).posed.openFlat == false, "a square is not upright")

// MARK: Open flat is half folded, to the point

// The stream screen without the status bar's strip, and with it for the frame before iOS takes it away.
for (size, fold) in [(upright, across), (CGSize(width: 669, height: 869), rect(0, 373.5, 669, 40))] {
    for hidden in [false, true] {
        let flat = Screen(read: DuoPosture(hinge: .fullyOpen, fold: fold), size: size, hidden: hidden)
        let bent = Screen(read: DuoPosture(hinge: .partiallyOpen, fold: fold), size: size, hidden: hidden)
        let at = "\(Int(size.height)) tall, Full Screen \(hidden)"
        check(flat.posture.info(in: size) == bent.posture.info(in: size), "\(at): the same fold")
        check(flat.posture.pose(size) == bent.posture.pose(size) && flat.posture.hinge == bent.posture.hinge, "\(at): the same pose")
        check(flat.posture.foldBand(in: size) == bent.posture.foldBand(in: size), "\(at): the fold in the same place")
        check(flat.posture.onInnerDisplay && DuoPosture.hidesStatusBar(flat.posture.pose(size)), "\(at): the inner display, no status bar")
        for aspect in [0.5, 1, 1.6, 16.0 / 9, 3] as [CGFloat] {
            let a = DuoPosture.portraitSplit(size, flat.posture.info(in: size), aspect: aspect, controls: 180)
            let b = DuoPosture.portraitSplit(size, bent.posture.info(in: size), aspect: aspect, controls: 180)
            check(a == b, "\(at), a picture \(aspect): the same halves, so the same space for a Virtual Desktop")
            if !hidden { check(a.picture <= fold.minY && a.controls >= fold.maxY, "\(at): the picture over the fold, the controls under it") }
        }
        check(DuoPosture.crease(size, flat.posture.info(in: size))?.top == DuoPosture.crease(size, bent.posture.info(in: size))?.top, "\(at): the tour's cards the same")
        check(flat.keyboard == bent.keyboard && flat.place == bent.place, "\(at): the same keyboard")
    }
}
check(Screen(read: DuoPosture(hinge: .fullyOpen, fold: across), size: upright).split == .init(picture: 455, controls: 496), "the picture 455 points, the controls from 496")
check(Screen(read: DuoPosture(hinge: .fullyOpen, fold: across), size: upright, whenFlat: false).split.controls < 455, "without the switch the picture's own shape")
check(Screen(read: DuoPosture(hinge: .fullyOpen, fold: across), size: upright).posture.describe(upright).contains("open flat")
      && !Screen(read: DuoPosture(hinge: .partiallyOpen, fold: across), size: upright).posture.describe(upright).contains("open flat"), "the console tells them apart")

// The put-away keyboard stays put away as the Duo bends: `folded` does not change (PortraitStreamScreen brings it back as that begins).
do {
    let bends: [DuoPosture.Hinge] = [.fullyOpen, .partiallyOpen, .fullyOpen]
    let folded = bends.map { Screen(read: DuoPosture(hinge: $0, fold: across), size: upright).keyboard.folded }
    check(folded == [true, true, true], "bent and opened: no fold begins")
    let off = bends.map { Screen(read: DuoPosture(hinge: $0, fold: across), size: upright, whenFlat: false).keyboard.folded }
    check(off == [false, true, false], "without the switch one does")
}

// MARK: A screen without a fold (LaptopScreen; Noah, 2026-12-28: "any device that's duo-sized or larger")

// Every device upright, its stream screen under the status bar (on its side the two change places), and whether it has the layout.
let devices: [(String, CGFloat, CGFloat, Bool)] = [
    ("iPhone 17 Pro Max", 440, 956 - 62, false), ("iPhone 17", 402, 874 - 62, false), ("an iPhone SE's Display Zoom", 320, 568 - 20, false),
    ("iPad mini", 744, 1133 - 24, true), ("iPad 10.2", 810, 1080 - 20, true), ("iPad 11-inch", 820, 1180 - 24, true), ("iPad Pro 11-inch", 834, 1194 - 24, true),
    ("iPad Pro 11-inch, M4", 834, 1210 - 24, true), ("iPad 13-inch", 1024, 1366 - 24, true), ("iPad Pro 13-inch, M4", 1032, 1376 - 24, true),
    ("Slide Over", 375, 1000, false), ("a half of an iPad on its side", 507, 1000, false), ("half of a 13-inch one", 683, 1032 - 24, true),
    ("the Duo's inner screen itself", 669, 951, true), ("a point narrower", 668, 951, false), ("a point shorter", 669, 950, false),
    ("a square window", 1000, 1000, false),
]
check(LaptopScreen.least == upright && LaptopScreen.crease == across.height, "the least is the Duo's inner screen, the crease as much room as its fold")
for (name, width, height, has) in devices {
    let up = CGSize(width: width, height: height), side = CGSize(width: height, height: width)
    for bits in 0..<128 {
        func bit(_ n: Int) -> Bool { bits & (1 << n) != 0 }
        var s = Screen(read: .unknown, size: up, laptopKeyboard: bit(0), whenFlat: bit(1), hidden: bit(2))
        s.hardware = bit(3); s.controller = bit(4); s.tour = bit(5); s.system = bit(6)
        let at = "\(name), switches \(s.laptopKeyboard) \(s.whenFlat), Full Screen \(s.hidden), hardware \(s.hardware), controller \(s.controller), tour \(s.tour), iOS's keyboard \(s.system)"
        check(s.keyboard.shows == (has && s.laptopKeyboard && !s.hidden && !s.hardware && !s.controller && !s.tour && !s.system), "\(at): shows \(s.keyboard.shows)")
        check(s.place.takesPlace == (has && s.laptopKeyboard && !s.hardware && !s.controller), "\(at): the keyboard of the place \(s.place.takesPlace)")
        s.away = true
        check(!s.keyboard.shows, "\(at): put away")
        // Nothing else of the screen hears of it: no fold, no hinge, whatever is switched on, so Full Screen, the tour, iOS's
        // keyboard, the status bar and the picture's half are the iPad's own.
        check(s.posed == .unknown && s.posture == .unknown && s.posture.info(in: up) == .inferred && s.posture.bentInfo(in: up) == .inferred, "\(at): the posture unknown")
        check(!DuoPosture.hidesStatusBar(s.posture.pose(up)) && s.posture.foldBand(in: up) == nil, "\(at): the status bar stays")
        s.away = false; s.size = side
        check(!s.keyboard.shows && !s.place.takesPlace, "\(at): on its side nothing")
    }
    check(LaptopScreen.holds(up) == has && !LaptopScreen.holds(side), "\(name): \(LaptopScreen.holds(up))")
    guard let place = LaptopScreen.place(up, fold: .inferred) else { check(!has, "\(name): no place"); continue }
    // The picture's half, so what the Mac is told, is the one it has without this; the keyboard is under it by the crease's room.
    check(place.minY == DuoPosture.portraitSplit(up, .inferred, aspect: 1.6, controls: 180).picture, "\(name): the picture keeps its half")
    check(place == rect(0, (height / 2).rounded(), width, 40), "\(name): the crease at \(place)")
}
// A window as the person resizes it, every width and height an iPad's can have: the rule and nothing else, and always room for
// the Duo's keys over a trackpad of 170 points.
for width in stride(from: CGFloat(320), through: 1400, by: 1) {
    for height in stride(from: CGFloat(500), through: 1376, by: 73) {
        let size = CGSize(width: width, height: height), want = height > width && width >= 669 && height >= 951
        let place = LaptopScreen.place(size, fold: .inferred)
        check((place != nil) == want, "a window \(Int(width))×\(Int(height)): \(place != nil)")
        guard let place else { continue }
        let room = height - place.maxY - 39, key = LaptopKeyboard.keyHeight(width: width - 28, room: room)
        check(key >= LaptopKeyboard.keyHeight && room - LaptopKeyboard.height(keys: key) >= 170, "a window \(Int(width))×\(Int(height)): keys \(key), the trackpad \(room - LaptopKeyboard.height(keys: key))")
    }
}
// Where a device says what its fold does, that alone counts: the Duo open flat without Use When Open Flat has the size and not the layout.
check(LaptopScreen.place(upright, fold: .known(nil)) == nil && LaptopScreen.place(CGSize(width: 1032, height: 1352), fold: .known(nil)) == nil, "open flat, the Duo's own switch decides")
check(LaptopScreen.place(upright, fold: .known(across)) == across && LaptopScreen.place(CGSize(width: 669, height: 869), fold: .known(rect(0, 373.5, 669, 40)))?.minY == 373.5, "half folded, the fold")
check(LaptopScreen.place(sideways, fold: .known(down)) == nil, "the book pose has none")
// Settings has the row on the Duo and on every iPad, not on an iPhone, nor for the iPad app on a Mac.
for bits in 0..<8 {
    let duo = bits & 1 != 0, pad = bits & 2 != 0, mac = bits & 4 != 0
    check(LaptopScreen.offered(foldable: duo, iPad: pad, onAMac: mac) == (duo || (pad && !mac)), "the row: Duo \(duo), iPad \(pad), on a Mac \(mac)")
}

// MARK: The size the Mac is told, through a turn (the photos of 2026-12-27: 653 × 420 told, for a picture of 935 × 567)

do {
    enum Side { case upright, sideways }
    let half = CGSize(width: 653, height: 439), leaving = CGSize(width: 653, height: 420), wide = CGSize(width: 935, height: 567)
    var p = PanelSizes<Side>()
    check(p.now == .zero, "nothing on screen: nothing to tell")
    p.showing = .upright
    check(p.now == .zero, "nothing reported yet: nothing to tell")
    p.report(half, by: .upright)
    check(p.now == half, "upright: the half")
    var filled = p
    filled.report(CGSize(width: 669, height: 951), by: .upright)
    check(filled.now == CGSize(width: 669, height: 951), "Full Screen and back, or another window's shape: the latest of the one on screen")
    // Turned: the new layout's report, the turn itself and the one on its way out, in every order they can come in.
    for order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
        var turned = p
        var said = false
        for step in order {
            if step == 1 { said = true }
            switch step {
            case 0: turned.showing = .sideways
            case 1: turned.report(wide, by: .sideways)
            default: turned.report(leaving, by: .upright)
            }
            check(turned.showing == .sideways ? turned.now == (said ? wide : .zero) : turned.now == half || turned.now == leaving,
                  "\(order): upright until it is turned, then nothing of the upright one's (\(turned.now))")
        }
        check(turned.now == wide, "\(order): sideways the Mac is told \(turned.now)")
        turned.showing = .upright
        turned.report(half, by: .upright)
        check(turned.now == half, "\(order): and upright again the half (\(turned.now))")
        turned.report(CGSize(width: 935, height: 600), by: .sideways)
        check(turned.now == half, "\(order): whatever the sideways one says as it leaves")
    }
}

// MARK: iOS's own keyboard, open flat (the hold on the Keyboard key)

do {
    let flat = Screen(read: DuoPosture(hinge: .fullyOpen, fold: across), size: upright), foot = flat.split.controls
    func keyboard(_ height: CGFloat) -> CGRect { rect(0, 951 - height, 669, height) }
    func glass(_ fold: FoldInfo, _ reported: CGRect, read: CGRect? = nil) -> DuoPosture.KeyboardGlass? {
        DuoPane.glass(reported: reported, read: read, lastFlat: nil, size: upright, fold: fold, band: across, controlsTop: foot)
    }
    let bent = flat.posture.bentInfo(in: upright)
    for height in [311, 327, 366, 398] as [CGFloat] {
        let g = glass(bent, keyboard(height))
        check(g == .init(top: 951 - height), "reported as itself: \(height) tall, the glass \(String(describing: g))")
        let row = DuoPosture.keyboardStandIn(size: upright, fold: flat.posture.info(in: upright), controlsTop: foot, glass: g, standardRows: 148, sides: 14)
        check(row?.toggle == false && row?.row.map { $0.minY >= foot + 4 && $0.maxY <= 951 - height - 4 && $0.height >= 44 } == true,
              "\(height) tall: the key row between the fold and it (\(String(describing: row)))")
    }
    check(glass(flat.posture.info(in: upright), keyboard(327)) == .init(top: nil), "by the laptop pose's own fold it would not be known")
    check(glass(bent, rect(0, 455.5, 669, 495.5)) == .init(top: 624), "and the page iOS reports after a bend back is still no keyboard's place")
}

// MARK: The words

check(LaptopFlat.Copy.title == "Use When Open Flat", "the switch's name")
check(LaptopFlat.Copy.footnote == "Open your iPhone flat, hold it upright, and you get the same layout as when it’s folded like a laptop.", "what is under it")
check(LaptopFlat.Copy.textFields == "When your iPhone is open and upright, Laptop Keyboard takes its place."
      && LaptopFlat.Copy.apps == "With Laptop Keyboard on and your iPhone open and upright, it always waits for that tap.", "what the two other switches say then")

// MARK: The wiring

let folder = ProcessInfo.processInfo.environment["SILL_CHECK_SOURCES"] ?? "iOSClient"
func text(_ file: String) -> String { (try? String(contentsOfFile: folder + "/" + file, encoding: .utf8)) ?? "" }
let screen = text("StreamScreen.swift"), halves = text("PortraitStreamScreen.swift"), panel = text("HostSettingsPanel.swift"), reader = text("DuoPostureReader.swift")
check(screen.contains("""
            let read = DuoPosture.read(geo, duoEnvironment)
            let posed = read.asLaptop(LaptopFlat.on(laptopKeyboard: laptopKeyboardOn, whenFlat: laptopFlatOn), in: geo.size)
            let posture = posed.forLayout(controlsHidden: hidden)
"""), "the stream screen's postures are the ones above")
check(screen.contains("@AppStorage(LaptopKeyboard.switchKey) private var laptopKeyboardOn = LaptopKeyboard.defaultOn")
      && screen.contains("@AppStorage(LaptopFlat.switchKey) private var laptopFlatOn = LaptopFlat.defaultOn"), "by the two switches")
check(screen.contains("touchPadPlace(geo, posture: posed,") && screen.contains("revealPreview(progress, size: geo.size, posture: posed,")
      && screen.contains("posed.forLayout(controlsHidden: true).info(in: geo.size)") && screen.contains("layout == .portrait && LaptopScreen.place(geo.size, fold: posed.info(in: geo.size)) != nil"),
      "the touch controller, the swipe in, the room Full Screen has and Laptop Keyboard's place go by it too")
check(screen.contains(".environment(\\.duoFold, posture.bentInfo(in: geo.size))"), "Settings by the display")
check(screen.contains(".environment(\\.duoBentFold, posture.bentInfo(in: size))"), "and the swipe in's keyboard")
check(screen.contains(".onChange(of: duo, initial: true) { _, now in panels.showing = now }")
      && screen.contains("onPanelSize: { if !preview { panels.report($0, by: duo) } },") && screen.contains("action: { panels.report($0, by: DuoLayout.of(screen)) })")
      && screen.contains(".onChange(of: panels.now) {") && screen.contains("? coverSpace : panels.now\n"), "the Mac is told the size of the layout on screen")
check(reader.contains("bent: posture.bentInfo(in: size)") && reader.contains(".environment(\\.duoBentFold, bent)"), "both folds are handed on")
// In the halves, everything that is asked about iOS's keyboard reads the display's fold; the layout reads the posture's.
for line in halves.components(separatedBy: "\n") where line.contains("duoFoldBand") && line.contains("fold:") {
    check(line.contains("fold: duoBentFold"), "iOS's keyboard by the display: \(line.trimmingCharacters(in: .whitespaces))")
}
check(halves.contains("openFlat: duoBentFold.horizontalBand == nil)") && halves.contains(".onChange(of: duoBentFold) { _, _ in if !preview { KeyboardFrameMonitor.shared.poseChanged() } }")
      && halves.contains("return duoBentFold.horizontalBand != nil\n"), "so do its readings")
check(halves.contains("DuoPosture.portraitSplit(size, duoFold,") && halves.contains("DuoPosture.keyboardStandIn(size: size, fold: duoFold,")
      && halves.contains("folded: !metrics.phone && laptopPlace != nil,"), "the halves, the row over the keyboard and Laptop Keyboard by the layout's")
check(screen.contains("laptopPlace: hidden ? nil : LaptopScreen.place(size, fold: posture.info(in: size)))") && screen.contains("tourReads: tour != nil, laptopPlace: laptopPlace,\n"),
      "the upright half is told where the crease is, by its own size, the swipe in's too")
check(halves.contains("{ duoFold.horizontalBand == nil ? laptopPlace?.height ?? 0 : 0 }") && halves.contains("laptop ? keysTop ?? creaseOver + LaptopKeyboard.top : metrics.padTop\n")
      && halves.contains(".padding(.top, top)\n"), "without a fold the keyboard leaves the crease's room itself, and only while it shows")
check(halves.contains("LaptopKeyboard.keyHeight(width: row, room: height - top - metrics.rowGap - metrics.padBottom)")
      && halves.contains(".frame(height: laptop ? LaptopKeyboard.height(keys: key) : nil, alignment: .top)") && halves.contains("width: width, keyHeight: keyHeight,"), "keys as large as the screen has room for")
// Whatever is drawn in the crease is told where it is, never asks the fold: an iPad has none (Controls in the Crease, #754).
check(!halves.contains("let band = duoFold.horizontalBand"), "what stands in the crease goes by laptopPlace")
check(panel.contains("""
                if laptopKeyboard {
                    if folds {
                        RowDivider()
                        one(.laptopFlat)
                    }
                    RowDivider()
                    one(.creaseStrip)
""") && panel.contains("        Toggle(isOn: $laptopFlat) {\n            RowName(LaptopFlat.Copy.title)")
      && panel.contains("            Footnote(text: folds ? LaptopKeyboard.Copy.footnote : LaptopKeyboard.Copy.footnoteIPad)\n            if laptopKeyboard {\n                if folds { Footnote(text: LaptopFlat.Copy.footnote) }\n"),
      "its row right under Laptop Keyboard, there only while that is on, and only on a Duo")
check(panel.contains("LaptopScreen.offered(foldable: folds, iPad: !DuoLayout.phoneArrangement, onAMac: Self.onAMac)") && panel.contains("        if offersLaptopKeyboard {\n            keysHeading\n            Rows {\n                one(.laptopKeyboard)")
      && panel.contains("private var folds: Bool { duoEnvironment.hinge != .unknown }") && panel.contains("h.laptopKeyboard = offersLaptopKeyboard"), "Laptop Keyboard's own row where it is offered")

print("laptop-flat: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
