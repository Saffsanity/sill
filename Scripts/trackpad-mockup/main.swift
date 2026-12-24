import Foundation
import CoreGraphics

// The mockup of the touch controller's trackpad, as one HTML page (build.sh). Everything drawn is computed: the controls by
// TouchPadRoom.standing and TouchPadLayout, a phone's rows by PhonePortraitLayout, the pad by TouchPadTrackpad.

typealias L = TouchPadLayout
typealias R = TouchPadRoom
typealias T = TouchPadTrackpad

// MARK: The devices, held each way

struct Held {
    var name: String, window: CGSize, safe: L.Insets, layout: R.Layout
    var hinge = DuoPosture.Hinge.unknown, fold: CGRect?, camera: CGRect?
    var sideways: Bool { if case .side = layout { return true } else { return false } }
    /// The controller there, its place in the window.
    var stands: R.Standing {
        let x = -safe.left, y = -safe.top
        var s = R.standing(R.Screen(size: CGSize(width: window.width - safe.left - safe.right, height: window.height - safe.top), hidden: false, safe: safe,
                                    posture: DuoPosture(hinge: hinge, fold: fold?.offsetBy(dx: x, dy: y)), camera: camera.map { [$0.offsetBy(dx: x, dy: y)] }), layout)
        s.rect = s.rect.offsetBy(dx: safe.left, dy: safe.top)
        return s
    }
    func pad(_ form: T.Form = .fitted) -> T.Shape? { let s = stands; return T.shape(controls: s.controls, fold: s.fold, form: form) }
}
func insets(_ t: CGFloat, _ l: CGFloat, _ b: CGFloat, _ r: CGFloat) -> L.Insets { L.Insets(top: t, left: l, bottom: b, right: r) }
func size(_ w: CGFloat, _ h: CGFloat) -> CGSize { CGSize(width: w, height: h) }
/// Every iPhone iOS 27 runs on, those with one screen size and safe area together: the screen upright, its top's safe area
/// upright and its sides' on its side.
let phones: [(name: String, screen: CGSize, top: CGFloat, side: CGFloat)] = [
    ("iPhone SE (2nd and 3rd generation)", size(375, 667), 20, 0),
    ("iPhone 12 mini, 13 mini", size(375, 812), 50, 50),
    ("iPhone 11 Pro", size(375, 812), 44, 44),
    ("iPhone 12, 12 Pro, 13, 13 Pro, 14, 16e, 17e", size(390, 844), 47, 47),
    ("iPhone 14 Pro, 15, 15 Pro, 16", size(393, 852), 59, 59),
    ("iPhone 16 Pro, 17, 17 Pro, 18 Pro", size(402, 874), 62, 62),
    ("iPhone 11", size(414, 896), 48, 48),
    ("iPhone 11 Pro Max", size(414, 896), 44, 44),
    ("iPhone Air", size(420, 912), 68, 68),
    ("iPhone 12 Pro Max, 13 Pro Max, 14 Plus", size(428, 926), 47, 47),
    ("iPhone 14 Pro Max, 15 Plus, 15 Pro Max, 16 Plus", size(430, 932), 59, 59),
    ("iPhone 16 Pro Max, 17 Pro Max, 18 Pro Max", size(440, 956), 62, 62)]
let halves = R.Layout.halves(controls: 180, side: 14, foot: 22, aspect: 1.6)
func upright(_ p: (name: String, screen: CGSize, top: CGFloat, side: CGFloat)) -> Held {
    Held(name: p.name, window: p.screen, safe: insets(p.top, 0, p.side > 0 ? 34 : 0, 0), layout: .phone(keyboard: nil, keyRowShown: false))
}
func sideways(_ p: (name: String, screen: CGSize, top: CGFloat, side: CGFloat)) -> Held {
    Held(name: p.name, window: size(p.screen.height, p.screen.width), safe: insets(0, p.side, p.side > 0 ? 21 : 0, p.side), layout: .side(bar: 78))
}
// The Duo as Tests/checks/gamepad has it: the fold's 40 points, and what is kept of the cover's camera.
let duoSide = size(951, 669), duoUp = size(669, 951)
let flatFold = CGRect(x: 455.5, y: 0, width: 40, height: 669), acrossFold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
let coverSide = Held(name: "iPhone Duo, the cover on its side", window: size(678, 466), safe: insets(0, 84, 34, 0), layout: .side(bar: 78), hinge: .closed,
                     camera: CGRect(x: 21.3, y: 21.3, width: 53, height: 53))
let coverOther = Held(name: "iPhone Duo, the cover turned the other way", window: size(678, 466), safe: insets(0, 0, 34, 84), layout: .side(bar: 78), hinge: .closed,
                      camera: CGRect(x: 603.7, y: 391.7, width: 53, height: 53))
let coverUp = Held(name: "iPhone Duo, the cover upright", window: size(466, 678), safe: insets(0, 0, 34, 84), layout: .phone(keyboard: nil, keyRowShown: false), hinge: .closed,
                   camera: CGRect(x: 384, y: 0, width: 82, height: 170.4))
let innerSide = Held(name: "iPhone Duo, open flat on its side", window: duoSide, safe: insets(0, 0, 34, 0), layout: .side(bar: 86), hinge: .fullyOpen, fold: flatFold)
let book = Held(name: "iPhone Duo, half open like a book", window: duoSide, safe: insets(0, 0, 34, 0), layout: .side(bar: 86), hinge: .partiallyOpen, fold: flatFold)
let innerUp = Held(name: "iPhone Duo, open flat upright", window: duoUp, safe: insets(0, 0, 34, 0), layout: halves, hinge: .fullyOpen, fold: acrossFold)
let laptop = Held(name: "iPhone Duo, half open like a laptop", window: duoUp, safe: insets(0, 0, 34, 0), layout: halves, hinge: .partiallyOpen, fold: acrossFold)
func pad(_ name: String, _ w: CGFloat, _ h: CGFloat) -> (Held, Held) {
    (Held(name: name + " on its side", window: size(h, w), safe: insets(32, 0, 20, 0), layout: .side(bar: 86)),
     Held(name: name + " upright", window: size(w, h), safe: insets(32, 0, 20, 0), layout: halves))
}
let pads = [pad("iPad mini", 744, 1133), pad("iPad, 11-inch", 834, 1210), pad("iPad, 13-inch", 1032, 1376)]

// MARK: Drawing

func n(_ v: CGFloat) -> String { let s = String(format: "%.1f", v); return s.hasSuffix(".0") ? String(s.dropLast(2)) : s }
func whole(_ v: CGFloat) -> String { NumberFormatter.localizedString(from: NSNumber(value: Double(v.rounded())), number: .decimal) }
func rect(_ r: CGRect, _ radius: CGFloat, _ style: String) -> String {
    "<rect x=\"\(n(r.minX))\" y=\"\(n(r.minY))\" width=\"\(n(r.width))\" height=\"\(n(r.height))\" rx=\"\(n(radius))\" \(style)/>"
}
func path(_ s: T.Shape) -> String {
    func at(_ c: CGPoint, _ r: CGFloat, _ a: CGFloat) -> String { "\(n(c.x + r * cos(a))) \(n(c.y + r * sin(a)))" }
    var d = ""
    for (i, piece) in s.pieces.enumerated() {
        switch piece {
        case .line(let a, let b):
            if i == 0 { d += "M\(n(a.x)) \(n(a.y))" }
            d += "L\(n(b.x)) \(n(b.y))"
        case .arc(let c, let r, let from, let to, let outward):
            if i == 0 { d += "M" + at(c, r, from) }
            d += "A\(n(r)) \(n(r)) 0 \(abs(to - from) > .pi ? 1 : 0) \(outward ? 1 : 0) " + at(c, r, to)
        }
    }
    return d + "Z"
}
/// A control as TouchPadView draws it, at rest.
func draw(_ c: L.Control) -> String {
    let base = "class=\"k\"", f = c.frame, x = c.center.x, y = c.center.y, r = c.radius
    func circle(_ r: CGFloat, _ style: String) -> String { "<circle cx=\"\(n(x))\" cy=\"\(n(y))\" r=\"\(n(r))\" \(style)/>" }
    func label(_ size: CGFloat) -> String { "<text x=\"\(n(x))\" y=\"\(n(y + size * 0.36))\" font-size=\"\(n(size))\">\(c.label)</text>" }
    switch c.kind {
    case .stick: return circle(r, base) + circle(r * L.capShare, "class=\"cap\"")
    case .dpad:
        let half = r * 0.28, reach = r * 0.9, tip = r * 0.13
        let arms = [CGRect(x: x - reach, y: y - half, width: 2 * reach, height: 2 * half), CGRect(x: x - half, y: y - reach, width: 2 * half, height: 2 * reach)]
        let cross = CGPath(roundedRect: arms[0], cornerWidth: r * 0.1, cornerHeight: r * 0.1, transform: nil).union(CGPath(roundedRect: arms[1], cornerWidth: r * 0.1, cornerHeight: r * 0.1, transform: nil))
        let points = [0, 90, 180, 270].map { "<path class=\"tip\" transform=\"translate(\(n(x)) \(n(y))) rotate(\($0))\" d=\"M0 \(n(-r * 0.76))L\(n(tip)) \(n(-r * 0.76 + tip * 1.3))L\(n(-tip)) \(n(-r * 0.76 + tip * 1.3))Z\"/>" }.joined()
        return circle(r, base) + "<path class=\"cross\" d=\"\(plain(cross))\"/>" + points
    case .button(.view):
        let s = r * 0.42
        return circle(r, base) + rect(CGRect(x: x - s * 1.25, y: y - s, width: s * 1.75, height: s * 1.3), 2, "class=\"mark\"") + rect(CGRect(x: x - s * 0.5, y: y - s * 0.35, width: s * 1.75, height: s * 1.3), 2, "class=\"mark\"")
    case .button(.menu):
        let s = r * 0.42
        return circle(r, base) + [-0.8, 0, 0.8].map { "<path class=\"mark\" d=\"M\(n(x - s)) \(n(y + s * $0))h\(n(2 * s))\"/>" }.joined()
    default: return c.round ? circle(r, base) + label(r * 0.85) : rect(f, f.height / 2, base) + label(f.height * 0.42)
    }
}
/// A path of lines and curves as SVG has it.
func plain(_ p: CGPath) -> String {
    var d = ""
    p.applyWithBlock { e in
        let a = e.pointee.points
        func q(_ i: Int) -> String { "\(n(a[i].x)) \(n(a[i].y))" }
        switch e.pointee.type {
        case .moveToPoint: d += "M" + q(0)
        case .addLineToPoint: d += "L" + q(0)
        case .addQuadCurveToPoint: d += "Q" + q(0) + " " + q(1)
        case .addCurveToPoint: d += "C" + q(0) + " " + q(1) + " " + q(2)
        default: d += "Z"
        }
    }
    return d
}
/// The screen of `h`: a stand-in picture where the picture is, Sill's rows as grey bars, every control where the code puts it
/// and, with `form`, the pad.
func screen(_ h: Held, _ form: T.Form?, says: String) -> String {
    let s = h.stands, at = s.rect, all = CGRect(origin: .zero, size: h.window)
    var out = "<svg viewBox=\"-3 -3 \(n(all.width + 6)) \(n(all.height + 6))\" role=\"img\" aria-label=\"\(says)\">"
    out += rect(all, h.name.contains("SE") ? 4 : 30, "class=\"glass\"")
    func picture(_ r: CGRect) { out += "<svg x=\"\(n(r.minX))\" y=\"\(n(r.minY))\" width=\"\(n(r.width))\" height=\"\(n(r.height))\" viewBox=\"0 0 1600 1000\" preserveAspectRatio=\"xMidYMax slice\"><use href=\"#picture\"/></svg>" }
    func bar(_ r: CGRect) { out += rect(r, min(12, r.height / 2), "class=\"row\"") }
    switch h.layout {
    case .side(let tall):
        picture(at)
        let from = max(h.safe.left, 14), to = h.window.width - max(h.safe.right, 14)
        for i in 0..<5 { bar(CGRect(x: from + (to - from) * CGFloat(i) / 5 + 4, y: h.safe.top + 12, width: (to - from) / 5 - 8, height: tall - 22)) }
    case .phone:
        let column = h.camera != nil ? h.safe.right : 0
        let rows = PhonePortraitLayout(size: size(h.window.width, h.window.height - h.safe.top),
                                       column: h.camera.map { PhonePortraitLayout.Column(width: column, takenTo: $0.maxY) })
        func down(_ r: CGRect) -> CGRect { r.offsetBy(dx: 0, dy: h.safe.top) }
        picture(down(rows.picture))
        for b in rows.buttons { bar(down(b)) }
        bar(down(rows.strip))
    case .halves(let controls, let side, let foot, _):
        let from = at.minY - controls + foot
        picture(CGRect(x: 8, y: h.safe.top + 8, width: h.window.width - 16, height: from - h.safe.top - 16))
        let first = h.hinge == .partiallyOpen ? h.fold!.maxY + 8 : from + 8
        for i in 0..<2 { bar(CGRect(x: side, y: first + CGFloat(i) * 72, width: h.window.width - 2 * side, height: 58)) }
    }
    if let camera = h.camera { out += rect(h.sideways ? camera : CGRect(x: h.window.width - 74.3, y: 21.3, width: 53, height: 53), 26.5, "class=\"lens\"") }
    if h.hinge == .partiallyOpen, let fold = h.fold { out += rect(fold, 0, "class=\"fold\"") }
    out += "<g transform=\"translate(\(n(at.minX)) \(n(at.minY)))\">" + s.controls.map(draw).joined()
    if let form, let pad = h.pad(form) { out += "<path class=\"pad\" d=\"\(path(pad))\"/>" }
    return out + "</g></svg>"
}
func measure(_ s: T.Shape?) -> String { s.map { "\(whole($0.bounds.width)) by \(whole($0.bounds.height)) points" } ?? "Left out" }
func pair(_ h: Held, _ words: String) -> String {
    let pad = h.pad()
    return """
    <div class="pair"><figure>\(screen(h, nil, says: "\(h.name), the controller today"))<figcaption>Today</figcaption></figure>
    <figure>\(screen(h, .fitted, says: "\(h.name), the controller with the trackpad"))<figcaption>\(pad == nil ? "No room for the trackpad" : "With the trackpad, \(measure(pad))")</figcaption></figure></div>
    <p>\(words)</p>
    """
}
func small(_ h: Held) -> String {
    "<figure>\(screen(h, .fitted, says: "\(h.name), the controller with the trackpad"))<figcaption>\(h.name)<br>\(measure(h.pad()))</figcaption></figure>"
}
func share(_ h: Held) -> Int { let a = h.pad()!.area, b = h.pad(.plain)!.area; return Int((100 * (a - b) / a).rounded()) }

// MARK: The page

let phoneSides = phones.map(sideways), phoneUps = phones.map(upright)
let fifteen = phoneSides[4], fifteenUp = phoneUps[4]
let everything: [(String, [Held])] = [("iPhones on their side", phoneSides), ("iPhones upright", phoneUps),
    ("iPhone Duo", [coverSide, coverOther, coverUp, innerSide, book, innerUp, laptop]), ("iPads", pads.flatMap { [$0.0, $0.1] })]
let missing = everything.flatMap(\.1).filter { $0.pad() == nil }
precondition(missing.map(\.name) == [phones[0].name], "the page says that only an iPhone SE upright has none: \(missing.map(\.name))")
let shares = phoneSides.map(share)
/// A device's name in the table: a pose of the Duo's under its own heading, without the Duo's name.
func row(_ name: String) -> String {
    let duo = "iPhone Duo, "
    guard name.hasPrefix(duo) else { return name }
    let pose = name.dropFirst(duo.count)
    return pose.prefix(1).uppercased() + pose.dropFirst()
}
/// Whether the pad stands evenly about the middle of View and Menu.
func even(_ h: Held) -> Bool {
    let cs = h.stands.controls, two = cs.filter { $0.kind == .button(.view) || $0.kind == .button(.menu) }
    return h.pad().map { abs($0.bounds.midX - (two[0].center.x + two[1].center.x) / 2) < 0.5 } ?? true
}
let uneven = everything.flatMap { title, all in all.filter { !even($0) }.map { title + ": " + $0.name } }
precondition(uneven == phoneUps.dropFirst().map { "iPhones upright: " + $0.name } + ["iPhone Duo: " + book.name], "the page says that the sides differ on iPhones upright and in the book pose alone: \(uneven)")
let rows = everything.map { title, all in
    "<tr><th colspan=\"3\" scope=\"colgroup\">\(title)</th></tr>" + all.map { h in
        let p = h.pad()
        return "<tr><td>\(row(h.name))</td><td>\(p.map { "\(whole($0.bounds.width)) × \(whole($0.bounds.height))" } ?? "Left out")</td><td>\(p.map { whole($0.area) } ?? "")</td></tr>"
    }.joined()
}.joined()
let html = """
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Touch Controller trackpad mockup</title>
<meta name="claude:search" content="Mockup of a see-through trackpad in the middle of Sill's Touch Controller, drawn from the app's own layout. It shows every iPhone, the iPhone Duo in every pose and iPads, each with the controller as it is today and with the trackpad. A table gives the trackpad's size on each, and the questions left for Noah are at the end.">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
:root { color-scheme: dark; --ground: #0d1014; --panel: #161b21; --line: #2a323b; --text: #e9edf1; --soft: #9da9b5; --pad: #ffffff; }
* { box-sizing: border-box; }
body { margin: 0; background: var(--ground); color: var(--text); font: 17px/1.5 -apple-system, "SF Pro Text", system-ui, sans-serif; }
main { max-width: 860px; margin: 0 auto; padding: 32px 16px 64px; }
h1 { font-size: 30px; line-height: 1.15; margin: 0 0 12px; text-wrap: balance; }
h2 { font-size: 22px; line-height: 1.25; margin: 56px 0 8px; text-wrap: balance; }
h3 { font-size: 17px; margin: 32px 0 8px; }
p { margin: 8px 0 16px; max-width: 64ch; }
.soft, figcaption { color: var(--soft); }
figure { margin: 0; min-width: 0; }
figcaption { font-size: 14px; line-height: 1.35; margin-top: 6px; }
svg { display: block; width: 100%; height: auto; }
.pair { display: grid; gap: 20px; margin: 16px 0 12px; }
.up .pair, .grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
.grid { display: grid; gap: 24px 16px; margin: 16px 0; }
.glass { fill: #000; stroke: #3a444f; stroke-width: 3; }
.row { fill: #20262d; }
.lens { fill: #05070a; stroke: #39424c; stroke-width: 2; }
.fold { fill: #000; opacity: .45; }
.k { fill: #000; fill-opacity: .38; stroke: #fff; stroke-opacity: .45; stroke-width: 1.5; }
.cap { fill: #fff; fill-opacity: .36; stroke: #fff; stroke-opacity: .5; }
.cross { fill: #fff; fill-opacity: .3; stroke: #fff; stroke-opacity: .55; }
.tip { fill: #fff; fill-opacity: .85; }
.mark { fill: none; stroke: #fff; stroke-opacity: .9; stroke-width: 1.8; stroke-linecap: round; }
.pad { fill: var(--pad); fill-opacity: .05; stroke: var(--pad); stroke-opacity: .85; stroke-width: 1.5; vector-effect: non-scaling-stroke; }
svg text { fill: #fff; fill-opacity: .92; font-weight: 600; text-anchor: middle; }
.table { overflow-x: auto; }
table { border-collapse: collapse; width: 100%; font-size: 15px; font-variant-numeric: tabular-nums; }
td, th { text-align: left; padding: 8px 12px 8px 0; border-bottom: 1px solid var(--line); vertical-align: top; }
td:not(:first-child), thead th:not(:first-child) { text-align: right; white-space: nowrap; padding-right: 0; padding-left: 12px; }
tbody th { padding-top: 24px; }
thead th { color: var(--soft); font-weight: 500; }
ol { padding-left: 22px; } li { margin: 0 0 14px; max-width: 62ch; }
</style>
</head>
<body>
<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2b4a7d"/><stop offset=".55" stop-color="#d98a6a"/><stop offset="1" stop-color="#f1c48b"/></linearGradient>
<symbol id="picture" viewBox="0 0 1600 1000"><rect width="1600" height="1000" fill="url(#sky)"/><circle cx="1010" cy="430" r="90" fill="#ffe3b0"/>
<path d="M0 560L220 380 400 520 640 300 900 560 1120 420 1330 540 1600 360V1000H0Z" fill="#4d4a72"/>
<path d="M0 690Q300 560 640 660T1240 640 1600 700V1000H0Z" fill="#2f5a56"/><path d="M0 830Q420 700 860 790T1600 780V1000H0Z" fill="#1f423c"/>
<path d="M700 1000Q800 860 770 790L810 790Q880 870 980 1000Z" fill="#c9a876"/>
<g fill="#16302c"><path d="M250 760l60-170 60 170zM330 790l45-130 45 130zM1230 760l60-180 60 180zM1390 800l50-140 50 140z"/></g></symbol></defs></svg>
<main>
<h1>A trackpad in the middle of the Touch Controller</h1>
<p>The controller is the current one. Every button, both sticks, the D-pad, View and Menu are exactly where they are today. The trackpad is the thin white outline in the room they leave, and the picture shows through it.</p>
<p class="soft">A mockup drawn from the app’s own layout numbers. Nothing in the app has changed. The scenery stands in for your Mac’s picture and the grey bars for Sill’s own buttons.</p>

<h2>iPhones on their side</h2>
\(pair(fifteen, "Flat across the top between View and Menu, tucked in under them, then curved round the sticks and down between them. Shown on an iPhone 15 Pro."))
<h3>Every iPhone size</h3>
<div class="grid">\(phoneSides.enumerated().filter { $0.offset != 4 }.map { small($0.element) }.joined())</div>

<h2>iPhones upright</h2>
<div class="up">\(pair(fifteenUp, "Under View and Menu, narrowing between the D-pad and the X button, and ending just above the sticks. The right side comes further in than the left because the X button does."))</div>
<h3>Every iPhone size</h3>
<div class="grid">\(phoneUps.enumerated().filter { $0.offset != 4 }.map { small($0.element) }.joined())</div>
<p>An iPhone SE held upright has no trackpad. Its View and Menu sit in the middle, and no space left over is large enough to use.</p>

<h2>iPhone Duo, the cover</h2>
<h3>On its side</h3>
\(pair(coverSide, "The same shape as on an iPhone, clear of the camera."))
<h3>On its side, turned the other way</h3>
\(pair(coverOther, "The camera is beside the controller here, so the controls stand closer together and the trackpad is narrower."))
<h3>Upright</h3>
<div class="up">\(pair(coverUp, "Wide and low: under View and Menu, above the sticks."))</div>

<h2>iPhone Duo, open</h2>
<h3>Flat, on its side</h3>
\(pair(innerSide, "The largest of all the phones."))
<h3>Half open, like a book</h3>
\(pair(book, "Nothing stands on the fold, so the trackpad is in the right half only."))
<h3>Flat, upright</h3>
<div class="up">\(pair(innerUp, "Under View and Menu, and down between the sticks."))</div>
<h3>Half open, like a laptop</h3>
<div class="up">\(pair(laptop, "The same, a little lower."))</div>

<h2>iPads</h2>
<div class="grid">\(pads.map { small($0.0) + small($0.1) }.joined())</div>
<p>An iPad has more room than two thumbs can reach across, so the trackpad stops at 520 points wide.</p>

<h2>How the shape is made</h2>
<p>It is the largest trapezoid with curved sides that fits between the controls. It stays 12 points away from every one of them, and hollows out around the round ones. Both sides match, except on an iPhone held upright, where matching them would waste more than a quarter of the space, and on the iPhone Duo half open like a book, where it has one half to itself.</p>
<p>It is left out where it would be under 120 points wide, under 88 points tall or under 10,000 square points.</p>

<h2>The other shape to choose from</h2>
<figure>\(screen(fifteen, .plain, says: "iPhone 15 Pro on its side, the plainer trackpad"))<figcaption>The plainer shape, \(measure(fifteen.pad(.plain)))</figcaption></figure>
<p>Straight down from between View and Menu, without the parts tucked in under them. It is a cleaner outline with \(shares.min()!) to \(shares.max()!) percent less area on iPhones held on their side, and less width for a sideways swipe.</p>

<h2>Every model and pose</h2>
<div class="table"><table><thead><tr><th scope="col">Model</th><th scope="col">Width × height</th><th scope="col">Area</th></tr></thead><tbody>\(rows)</tbody></table></div>
<p class="soft">Sizes in points, area in square points. The width and height are the widest and tallest parts.</p>

<h2>Questions for you</h2>
<ol>
<li><strong>Which shape?</strong> Suggested: the larger one, as drawn on this page.</li>
<li><strong>What does it do?</strong> Suggested: the same as Sill’s own trackpad. One finger moves the Mac’s pointer, a tap clicks, two fingers scroll, and a tap with two fingers is a right click.</li>
<li><strong>On or off to begin with?</strong> Suggested: on whenever the Touch Controller is on, with a Trackpad switch under Touch Controller in Settings to turn it off.</li>
<li><strong>Half open like a book, is the right half the right place?</strong> Suggested: yes. The other choice is to leave it out in that pose.</li>
</ol>
</main>
</body>
</html>
"""
try! (html + "\n").write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8)
print("drawn: \(CommandLine.arguments[1])")
