import Foundation
import CoreGraphics
import StreamProtocol

/// The touch controller (docs/game-controller-plan.md §10): sticks, a D-pad, the face buttons, the shoulders and
/// triggers, View and Menu, the sticks' clicks (L3, R3), for playing on the Mac without a controller. Pure: where each control goes in an area
/// (`controls`), when the trackpad and a phone's key row show while it is on (`Placement`), which control a touch
/// lands on and what each touch makes of the controller's state (`Tracker`); where the area is, and whether the picture
/// takes touches beside it, TouchPadRoom says.
/// TouchPadView draws it and hands each change to GamepadLink, the path a real controller's reports take. Checked with
/// Tests/checks/gamepad.
///
/// One arrangement, A (Noah, 2026-12-20: "arrangement A"): the D-pad at the outer left edge and the face buttons at the
/// outer right edge, the two sticks below them and inward (nearer the middle than the D-pad and the face buttons, left and
/// right mirrored), the triggers and shoulders over the D-pad and the face buttons, View and Menu. In one of two `Style`s:
///
/// Upright, in the trackpad's place, over all of its height (Noah, 2026-12-22: "portrait on inner screen looks good!"): the
/// D-pad and the face buttons at mid height, the triggers and shoulders in the top corners, View and Menu at the top either
/// side of the middle. On its side, over the picture, close together at the foot of it ("Ideally, the landscape mode could
/// get more compact towards the bottom of the screen"): the triggers and shoulders right over the D-pad and the face
/// buttons wherever those are, so the thumbs rest by the bottom corners and the picture keeps its top and its middle.
///
/// L3 and R3 are small buttons of their own beside their sticks (Noah, 2026-12-23: "Also add L3 and R3 buttons"): at the
/// stick's foot toward the outer edge, under the D-pad and the face buttons, else wherever round the stick there is room,
/// the same place at both. A finger that slides from one onto its stick steers with the stick clicked in, as a thumb does
/// on a controller; a quick tap on a stick still clicks it.
///
/// The controls are as large as the area lets them be: the largest scale at
/// which nothing overlaps (`fits`), from the sizes a sideways phone's pane gives down to the least that keeps every
/// control 44 points to the touch; the shoulders and triggers side by side where the area is too short to stack them,
/// and where it is too narrow for View and Menu beside them at the top, View and Menu between the shoulders or, with no
/// room there either, between the D-pad and the face buttons. Where all of them stand is found first (`arranged`); then
/// View and Menu alone may leave the middle for the trackpad there (`cleared`, TouchPadTrackpad).
enum TouchPadLayout {
    enum Kind: Equatable {
        case stick(right: Bool)
        case dpad
        case button(PadButtons)
        case trigger(right: Bool)
    }

    /// One control: where it is drawn (`frame`; round ones a circle in it) and where a touch takes it (`hit`, never under
    /// 44 points a side).
    struct Control: Equatable {
        var kind: Kind
        var frame: CGRect
        var hit: CGRect
        var label: String
        var round = true
        var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
        var radius: CGFloat { min(frame.width, frame.height) / 2 }
    }

    /// The safe area inside the overlay's area (the camera's pill and column, the home indicator, the swipe in's band).
    struct Insets: Equatable {
        var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0
    }

    static let margin: CGFloat = 16
    /// The least room between two controls' frames.
    static let gap: CGFloat = 10
    /// The margin and the room between controls where the area is too small for every control at its least size with
    /// `margin` and `gap` (an iPhone upright, the Duo's cover upright).
    static let tightMargin: CGFloat = 8
    static let tightGap: CGFloat = 8
    /// A margin and the least room between two controls an arrangement is tried with (`controls`).
    struct Margin: Equatable {
        var edge: CGFloat, gap: CGFloat
    }
    /// The margins tried everywhere but on the Duo's cover (TouchPadRoom), the roomier first.
    static let usualMargins = [Margin(edge: margin, gap: gap), Margin(edge: tightMargin, gap: tightGap)]
    static let minHit: CGFloat = 44
    /// A stick reads nothing within this share of its radius, and the D-pad within `dpadDead` of its; a direction once held
    /// is let go only within `dpadRelease`, and changes only `dpadStay` degrees past the line between two, so a thumb that
    /// rests on a line or rolls over the middle holds one.
    static let stickDead: CGFloat = 0.06
    static let dpadDead: CGFloat = 0.25
    static let dpadRelease: CGFloat = 0.15
    static let dpadStay: CGFloat = 5
    /// A thumb that lands on a stick's cap (this share of its radius, what TouchPadView draws) moves it from where it
    /// landed: a small push is a small push wherever the thumb rests. Past the cap it is where the thumb is, at once.
    static let capShare: CGFloat = 0.45
    /// A touch on a stick's cap let go within this time, having moved no more than this share of the stick's radius, is a
    /// click of the stick (L3, R3).
    static let clickTime = 0.2
    static let clickTravel: CGFloat = 0.12

    /// The controls' sizes at full scale (a sideways phone's pane and larger) and at their least (each still 44 points to
    /// the touch: a face button 42 across with a circle of 52 points nearer it than any other, a tab 30 tall and its touch
    /// area grown to 44, the sticks 68 across): radii, the face buttons' spread from their centre, a tab's width.
    struct Sizes: Equatable {
        var stick: CGFloat, pad: CGFloat, face: CGFloat, spread: CGFloat, small: CGFloat, tabWidth: CGFloat
        /// The face buttons' reach from their centre.
        var faceReach: CGFloat { spread + face }
        var tab: CGSize { CGSize(width: tabWidth, height: (face * 1.45).rounded()) }
        static let full = Sizes(stick: 62, pad: 66, face: 29, spread: 59, small: 18, tabWidth: 84)
        static let least = Sizes(stick: 34, pad: 40, face: 21, spread: 37, small: 15, tabWidth: 52)
        /// Full scale times `k` (1 down to 0), never under the least.
        static func at(_ k: CGFloat) -> Sizes {
            func f(_ a: CGFloat, _ b: CGFloat) -> CGFloat { max(b, (a * k).rounded()) }
            return Sizes(stick: f(full.stick, least.stick), pad: f(full.pad, least.pad), face: f(full.face, least.face),
                         spread: f(full.spread, least.spread), small: f(full.small, least.small),
                         tabWidth: f(full.tabWidth, least.tabWidth))
        }
    }

    /// The controller upright, or on its side (see the type's comment).
    enum Style: Equatable {
        case upright
        case side(Side)
        /// The rows tried at each scale, in this order.
        var rows: [Rows] {
            switch self {
            case .upright: return Rows.tried
            case .side(.stacked): return [Rows(stacked: true, viewBetween: false), Rows(stacked: false, viewBetween: false)]
            case .side: return [Rows(stacked: false, viewBetween: false)]
            }
        }
    }

    /// How low it goes on its side: `row` is Sill's; the other two were drawn beside it for Noah to choose from and stay
    /// behind the DEBUG argument `-SillTouchPadSide` until he has. In all three the sticks are inward of the D-pad and the
    /// face buttons and lower.
    enum Side: String, CaseIterable {
        /// The parts as near one another as they are upright: trigger and shoulder side by side over the D-pad and the face
        /// buttons, View and Menu at that row's inner ends.
        case row
        /// The trigger above the shoulder, as it was on its side, moved down; View and Menu between the sticks. Where that
        /// does not fit (a phone's pane, the Duo's cover, a narrow window), as `row`.
        case stacked
        /// The lowest there is: the D-pad and the face buttons down beside the sticks, the row over them as in `row`.
        case lowest
    }

    /// On its side, how far over a stick's centre the D-pad's and the face buttons' is where there is room, in stick radii:
    /// as upright on the Duo's inner screen (72 points for sticks of 54).
    static let sideDrop: CGFloat = 4 / 3

    /// How the top row goes: the trigger above the shoulder in each top corner (`stacked`) or beside it (the trigger at
    /// the edge); View and Menu at the top either side of the middle, or (`viewBetween`, an area too narrow for them
    /// beside the tabs) level with the D-pad between it and the face buttons, from where `cleared` takes them up.
    struct Rows: Equatable {
        var stacked: Bool
        var viewBetween: Bool
        /// Upright, in the order tried at each scale: the arrangement as drawn first.
        static let tried = [Rows(stacked: true, viewBetween: false), Rows(stacked: false, viewBetween: false),
                            Rows(stacked: true, viewBetween: true), Rows(stacked: false, viewBetween: true)]
    }

    /// Every control in an area of `size` in `style`, clear of `insets` and of `fold` (the Duo's fold down the middle in the
    /// book pose, in the area's space): the largest arrangement that fits (`arrange`): the largest scale first, at each the
    /// rows as `Style.rows`, `margins` in their order (TouchPadRoom says which). Everything fits from 375 by 220 points
    /// (350 by 260, 290 by 280), and every real area but a very small iPad window's is larger: TouchPadRoom.halves sees to
    /// that in an iPad's window. In a smaller one the whole arrangement is drawn smaller (`shrunk`): never one control on
    /// another, never one outside the area. `trackpad`: with one in its middle.
    static func controls(size: CGSize, insets: Insets = Insets(), fold: CGRect? = nil, margins: [Margin] = usualMargins,
                         style: Style = .upright, trackpad: Bool = true) -> [Control] {
        let cs = arranged(size: size, insets: insets, fold: fold, margins: margins, style: style)
        return trackpad && style == .upright ? cleared(cs) : cs
    }

    /// The arrangement before View and Menu leave the middle (`cleared`), and without the trackpad.
    static func arranged(size: CGSize, insets: Insets = Insets(), fold: CGRect? = nil, margins: [Margin] = usualMargins,
                         style: Style = .upright) -> [Control] {
        // First with the sticks no more than a third of the way in (two thumbs' room between them, as the sketch's), then
        // wherever they fit.
        controls(size: size, insets: insets, fold: fold, margins: margins, style: style, roomyOnly: true)
            ?? controls(size: size, insets: insets, fold: fold, margins: margins, style: style, roomyOnly: false)
            ?? shrunk(size: size, insets: insets, fold: fold, margins: margins, style: style)
    }

    /// The arrangement for an area too small for the least sizes: that of the nearest larger area of the same shape that
    /// holds them, drawn down to this one. Each touch still takes 44 points where no neighbour is nearer (`control(at:in:)`).
    /// Nothing in an area no thumb could use (under a quarter of the least).
    static func shrunk(size: CGSize, insets: Insets, fold: CGRect?, margins: [Margin], style: Style) -> [Control] {
        for step in 1...60 {
            let k = 1 + CGFloat(step) * 0.05
            let larger = Insets(top: insets.top * k, left: insets.left * k, bottom: insets.bottom * k, right: insets.right * k)
            let band = fold.map { CGRect(x: $0.minX * k, y: $0.minY * k, width: $0.width * k, height: $0.height * k) }
            guard let cs = controls(size: CGSize(width: size.width * k, height: size.height * k), insets: larger, fold: band,
                                    margins: margins, style: style, roomyOnly: false) else { continue }
            return cs.map { c in
                let frame = CGRect(x: c.frame.minX / k, y: c.frame.minY / k, width: c.frame.width / k, height: c.frame.height / k)
                return Control(kind: c.kind, frame: frame, hit: grown(frame, to: minHit, by: 4), label: c.label, round: c.round)
            }
        }
        return []
    }

    /// Upright, `cs` with View and Menu out of the middle where that leaves it to the trackpad; nothing else moves (Noah,
    /// 2026-12-25, on the mockup: "view and menu as in the top row is drawn is good", "move view menu and menu beside LB and
    /// RB for the taller trackpad"):
    /// - level with the D-pad, between it and the face buttons (`Rows.viewBetween`: an iPhone SE), they go up into the
    ///   shoulders' row, the three spaces there the same. Without `tightGap` for each space they stay.
    /// - at the top with little height under them, down to the sticks (`lowUnder`), View goes beside LB and Menu beside RB,
    ///   as on its side, where that leaves `clearLeast` between them: the Duo's laptop pose. The Duo's cover is too narrow
    ///   for it, and the Duo open flat and an iPad have the height.
    static func cleared(_ cs: [Control]) -> [Control] {
        func at(_ k: Kind) -> Int? { cs.firstIndex { $0.kind == k } }
        guard let v = at(.button(.view)), let m = at(.button(.menu)), let d = at(.dpad), let s = at(.stick(right: false)),
              let l = at(.button(.leftShoulder)), let r = at(.button(.rightShoulder)) else { return cs }
        let lb = cs[l].frame, rb = cs[r].frame, radius = cs[v].radius
        let space: CGFloat
        if abs(cs[v].center.y - cs[d].center.y) < 0.5 {
            space = (rb.minX - lb.maxX - 4 * radius) / 3
            guard space >= tightGap else { return cs }
        } else {
            space = gap
            let under = cs[s].frame.minY - TouchPadTrackpad.stickMargin - cs[v].frame.maxY - TouchPadTrackpad.margin
            guard under < lowUnder, rb.minX - lb.maxX - 2 * (gap + 2 * radius) >= clearLeast else { return cs }
        }
        var out = cs
        for (i, x) in [(v, lb.maxX + space + radius), (m, rb.minX - space - radius)] {
            let dx = x - cs[i].center.x, dy = lb.midY - cs[i].center.y
            (out[i].frame, out[i].hit) = (cs[i].frame.offsetBy(dx: dx, dy: dy), cs[i].hit.offsetBy(dx: dx, dy: dy))
            for j in cs.indices where j != i && j != v && j != m && apart(out[i], cs[j]) < tightGap - 0.5 { return cs }
        }
        return out
    }
    /// Little height for a trackpad under View and Menu: under half the tallest there is.
    static let lowUnder = TouchPadTrackpad.highest / 2
    /// The least room between View and Menu beside the shoulders: the least trackpad and its margins (TouchPadTrackpad).
    static let clearLeast = TouchPadTrackpad.least.width + 2 * TouchPadTrackpad.margin

    /// The largest arrangement that fits with the sticks no more than a third of the way in (`roomyOnly`), or anywhere they
    /// fit; nil where none does.
    static func controls(size: CGSize, insets: Insets = Insets(), fold: CGRect? = nil, margins: [Margin] = usualMargins,
                         style: Style = .upright, roomyOnly: Bool) -> [Control]? {
        for margin in margins {
            for step in 0...25 {
                let sizes = Sizes.at(1 - CGFloat(step) * 0.025)
                for rows in style.rows {
                    if let cs = arrange(sizes, rows: rows, style: style, margin: margin.edge, gap: margin.gap, size: size,
                                        insets: insets, fold: fold, roomy: roomyOnly) { return cs }
                }
                if sizes == .least { break }
            }
        }
        return nil
    }

    /// Arrangement A at `z` and `rows` in `style` (see the type's comment), or nil where it does not fit: any two controls
    /// closer than `g`, a control outside the area, a stick not inward of the D-pad and the face buttons or past the middle
    /// or onto the fold.
    static func arrange(_ z: Sizes, rows: Rows, style: Style = .upright, margin m: CGFloat, gap g: CGFloat, size: CGSize,
                        insets: Insets, fold: CGRect?, roomy: Bool = false) -> [Control]? {
        // View and Menu leave the top only where nothing else fits, never for the sticks' room.
        if roomy && rows.viewBetween { return nil }
        let left = insets.left + m, right = size.width - insets.right - m
        let top = insets.top + m, bottom = size.height - insets.bottom - m
        guard right - left > 0, bottom - top > 0 else { return nil }
        let h = bottom - top
        // The middle the two sides keep clear of: the fold's band, or the area's middle.
        let mid = fold?.midX ?? (left + right) / 2
        let clearLeft = fold?.minX ?? mid, clearRight = fold?.maxX ?? mid
        var out: [Control] = []
        func circle(_ kind: Kind, _ c: CGPoint, _ r: CGFloat, _ label: String) -> Control {
            let frame = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
            return Control(kind: kind, frame: frame, hit: grown(frame, to: minHit, by: 4), label: label)
        }
        // Shoulders and triggers: over the D-pad and the face buttons, the trigger above the shoulder or at the edge
        // beside it.
        let tab = z.tab
        let tabsHeight = rows.stacked ? 2 * tab.height + g : tab.height
        // The D-pad and the face buttons: the outer edges, below the tabs; the sticks at the bottom.
        let stickY = bottom - z.stick - 4
        let dpadX = left + z.pad + 4
        let faceX = right - z.faceReach - 4
        let highest = top + tabsHeight + g + z.faceReach
        // The sticks inward of them, mirrored: far enough in to keep `g` from the D-pad and the face buttons (the face
        // buttons taken as one circle) and past their centres by more than half a stick.
        func least(_ outerY: CGFloat) -> CGFloat {
            let dy = stickY - outerY
            func across(_ reach: CGFloat) -> CGFloat { (max(0, reach * reach - dy * dy)).squareRoot() }
            return max((dpadX - left) + across(z.stick + z.pad + g), (right - faceX) + across(z.stick + z.faceReach + g),
                       max(dpadX - left, right - faceX) + z.stick * 0.6)
        }
        // Never past the middle (or onto the fold): the most room in from the edge a stick may sit at; `roomy`, no more
        // than a third of the way in.
        let most = min(clearLeft - g / 2 - z.stick - left, right - (clearRight + g / 2 + z.stick))
        let limit = roomy ? min(most, (right - left) / 3) : most
        // Upright at mid height, on its side near the sticks or down beside them, where the sticks fit so; else as high as
        // it takes (never above the room the tabs need).
        let level: CGFloat
        switch style {
        case .upright: level = top + h * 0.48
        case .side(.lowest): level = bottom - z.faceReach - 4
        case .side: level = stickY - z.stick * sideDrop
        }
        var outerY = max(highest, level)
        while least(outerY) > limit && outerY - 4 >= highest { outerY -= 4 }
        guard stickY >= outerY && least(outerY) <= limit else { return nil }
        // About a quarter of the area in where there is room, as a controller's are; on its side never more than two gaps
        // past the least, so a large iPad's stay by its corners.
        let quarter = (right - left) * 0.27
        let inset = max(0, min(max(least(outerY), style == .upright ? quarter : min(quarter, least(outerY) + 2 * g)), most))
        // Upright the tabs keep the top corners; on its side they come down with the D-pad and the face buttons.
        let tabsTop = style == .upright ? top : outerY - z.faceReach - g - tabsHeight
        out.append(circle(.stick(right: false), CGPoint(x: left + inset, y: stickY), z.stick, "L"))
        out.append(circle(.dpad, CGPoint(x: dpadX, y: outerY), z.pad, "D-pad"))
        out.append(circle(.stick(right: true), CGPoint(x: right - inset, y: stickY), z.stick, "R"))
        let faces: [(PadButtons, CGFloat, CGFloat, String)] = [(.south, 0, 1, "A"), (.east, 1, 0, "B"), (.west, -1, 0, "X"), (.north, 0, -1, "Y")]
        for (b, dx, dy, label) in faces {
            out.append(circle(.button(b), CGPoint(x: faceX + dx * z.spread, y: outerY + dy * z.spread), z.face, label))
        }
        for rightSide in [false, true] {
            for (i, kind) in [Kind.trigger(right: rightSide), .button(rightSide ? .rightShoulder : .leftShoulder)].enumerated() {
                let along = rows.stacked ? 0 : CGFloat(i) * (tab.width + g)
                let x = rightSide ? right - tab.width - along : left + along
                let y = tabsTop + (rows.stacked ? CGFloat(i) * (tab.height + g) : 0)
                let frame = CGRect(x: x, y: y, width: tab.width, height: tab.height)
                let label = i == 0 ? (rightSide ? "RT" : "LT") : (rightSide ? "RB" : "LB")
                out.append(Control(kind: kind, frame: frame, hit: grown(frame, to: minHit, by: 4), label: label, round: false))
            }
        }
        // View and Menu: small. Upright either side of the middle or of the fold, at the top or level with the D-pad; on its
        // side at the inner ends of the row of tabs, or with the tabs stacked either side of the middle between the sticks.
        let apartFromMiddle = rows.viewBetween ? z.small + g / 2 : z.small + 24
        var viewX = fold.map { $0.minX - z.small - g } ?? mid - apartFromMiddle
        var menuX = fold.map { $0.maxX + z.small + g } ?? mid + apartFromMiddle
        var smallY = rows.viewBetween ? outerY : top + z.small + 4
        switch style {
        case .upright: break
        case .side where rows.stacked: smallY = stickY
        case .side:
            let along = 2 * (tab.width + g) + z.small
            (viewX, menuX, smallY) = (left + along, right - along, tabsTop + tab.height / 2)
        }
        out.append(circle(.button(.view), CGPoint(x: viewX, y: smallY), z.small, "View"))
        out.append(circle(.button(.menu), CGPoint(x: menuX, y: smallY), z.small, "Menu"))
        let area = CGRect(x: left, y: top, width: right - left, height: h)
        guard fits(out, area: area, gap: g) else { return nil }
        // L3 and R3, last: the first place round the sticks that has room for both.
        func clicks(_ angle: CGFloat) -> [Control] {
            let away = z.stick + g + z.small, dx = away * cos(angle * .pi / 180), dy = away * sin(angle * .pi / 180)
            return [circle(.button(.leftStick), CGPoint(x: left + inset + dx, y: stickY - dy), z.small, "L3"),
                    circle(.button(.rightStick), CGPoint(x: right - inset - dx, y: stickY - dy), z.small, "R3")]
        }
        for angle in clickAngles {
            let two = clicks(angle)
            guard two[0].frame.maxX <= clearLeft - g / 2, two[1].frame.minX >= clearRight + g / 2 else { continue }
            if fits(out + two, area: area, gap: g) { return out + two }
        }
        return nil
    }

    /// Where L3 may sit round the left stick, in the order tried, in degrees from the way to the middle, up: at the stick's
    /// foot toward the outer edge, beside it there, then over it toward the middle, beside it there, right over it, and over
    /// it toward the edge. R3 mirrors it.
    static let clickAngles: [CGFloat] = [212, 205, 198, 190, 180, 45, 35, 55, 25, 65, 15, 75, 5, -5, -15, -25, 90, 105, 120, 135, 150, 165]

    /// Whether `cs` fit: each inside `area`, every two at least `gap` apart (two round ones by their circles, others by
    /// their frames). Off the fold by construction: the sticks kept clear of it (`arrange`'s `most`), View and Menu
    /// either side of it or at the tabs, everything else at the edges.
    static func fits(_ cs: [Control], area: CGRect, gap: CGFloat) -> Bool {
        for c in cs {
            guard area.insetBy(dx: -0.5, dy: -0.5).contains(c.frame) else { return false }
        }
        for i in cs.indices { for j in cs.indices where j > i {
            if apart(cs[i], cs[j]) < gap - 0.5 { return false }
        }}
        return true
    }

    /// The room between two controls' edges: circles by their centres, anything else by its frame.
    static func apart(_ a: Control, _ b: Control) -> CGFloat {
        if a.round && b.round { return distance(a.center, b.center) - a.radius - b.radius }
        let dx = max(0, max(a.frame.minX, b.frame.minX) - min(a.frame.maxX, b.frame.maxX))
        let dy = max(0, max(a.frame.minY, b.frame.minY) - min(a.frame.maxY, b.frame.maxY))
        return hypot(dx, dy)
    }

    /// What gives way to the touch controller and what else takes touches while it is on (Noah, 2026-12-20: "this should
    /// completely replace it", the typical touch controls off "until they went to settings and toggled the regular
    /// touchscreen back").
    enum Placement {
        /// The trackpad (upright) is drawn and takes touches only while the touch controller is off: it takes the
        /// trackpad's place, with a small trackpad of its own in its middle (TouchPadTrackpad).
        static func trackpadShown(controllerOn: Bool) -> Bool { !controllerOn }
        /// A phone upright (an iPhone, the Duo's cover): the key row's place joins the trackpad's while the controller is
        /// on and the keyboard is down (row 1 keeps the Keyboard button; with the keyboard up the rows lift above it as
        /// they do without the controller). The halves (an iPad, the Duo open) keep their key row: it holds their
        /// Keyboard key.
        static func phoneKeyRowShown(controllerOn: Bool, keyboardUp: Bool) -> Bool { !controllerOn || keyboardUp }
        /// The controller's area upright on a phone: the trackpad's, and the key row's above it while that is not shown.
        static func phoneArea(trackpad: CGRect, keys: CGRect, keyRowShown: Bool) -> CGRect {
            keyRowShown ? trackpad : CGRect(x: trackpad.minX, y: keys.minY, width: trackpad.width, height: trackpad.maxY - keys.minY)
        }
    }

    /// `r` grown to at least `side` a side, and by `by` all round.
    static func grown(_ r: CGRect, to side: CGFloat, by: CGFloat) -> CGRect {
        let dx = max(0, (side - r.width) / 2) + by, dy = max(0, (side - r.height) / 2) + by
        return r.insetBy(dx: -dx, dy: -dy)
    }

    /// The control a touch at `p` lands on: of those whose `hit` holds it, the one whose edge is nearest; else none
    /// (the touch is nobody's: a picture under the controller takes none, TouchPadRoom.pictureTakesTouches).
    static func control(at p: CGPoint, in controls: [Control]) -> Int? {
        let under = controls.indices.filter { controls[$0].hit.contains(p) }
        return under.min(by: { beyond(controls[$0], p) < beyond(controls[$1], p) })
    }

    /// Who a touch that begins at `p` belongs to, until it lifts.
    enum Taker: Equatable {
        case trackpad, control(Int), nobody
    }
    /// The trackpad in the middle (`pad`, TouchPadTrackpad) takes what lands on it as drawn, though a control's touch area may
    /// reach a little into it; everything else is a control's or nobody's.
    static func taker(at p: CGPoint, in controls: [Control], pad: TouchPadTrackpad.Shape?) -> Taker {
        if let pad, pad.contains(p) { return .trackpad }
        return control(at: p, in: controls).map(Taker.control) ?? .nobody
    }

    /// How far `p` is past the edge of what is drawn of `c`; less than nothing inside it.
    static func beyond(_ c: Control, _ p: CGPoint) -> CGFloat {
        if c.round { return distance(c.center, p) - c.radius }
        let dx = max(c.frame.minX - p.x, p.x - c.frame.maxX), dy = max(c.frame.minY - p.y, p.y - c.frame.maxY)
        return dx <= 0 && dy <= 0 ? max(dx, dy) : hypot(max(0, dx), max(0, dy))
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    /// A stick's axes for a thumb `offset` from its centre, `radius` its reach: nothing within `stickDead`, full past the
    /// rim, y up.
    static func stick(offset: CGVector, radius: CGFloat) -> (x: Int16, y: Int16) {
        guard radius > 0 else { return (0, 0) }
        let len = hypot(offset.dx, offset.dy) / radius
        guard len > stickDead else { return (0, 0) }
        let scale = min(1, (len - stickDead) / (1 - stickDead)) / len
        return (PadState.axis(Double(offset.dx / radius * scale)), PadState.axis(Double(-offset.dy / radius * scale)))
    }

    /// The D-pad's eight ways, counter-clockwise from the right, 45° each.
    static let dpadWays: [PadButtons] = [.right, [.right, .up], .up, [.up, .left], .left, [.left, .down], .down, [.down, .right]]

    /// The D-pad's cross, in shares of its radius: half an arm's width, how far an arm reaches, the rounding of its corners.
    static let dpadHalf: CGFloat = 0.28
    static let dpadReach: CGFloat = 0.9
    static let dpadRound: CGFloat = 0.1

    /// What lights for `held`, round (0, 0), y down: one shape, no part of it lit twice. Each arm lights from its end to just
    /// before the middle of the cross. Until 2026-12-25 it lit to the middle, so the two of a diagonal lay on one another there and
    /// that part was brighter (Noah, 2026-12-24: "when you click one of the diagonals on the D pad, the rectangles overlap, so make
    /// them smaller when selected"). Drawn beside it and not taken: the arms pointed in the middle, the two of a diagonal
    /// meeting along a line, which made one odd shape of them.
    static func dpadLight(_ held: PadButtons, radius r: CGFloat) -> CGPath {
        let half = r * dpadHalf, reach = r * dpadReach, round = r * dpadRound, gap = r * 0.03
        let arm = CGMutablePath()
        arm.addRoundedRect(in: CGRect(x: -half, y: -reach, width: 2 * half, height: reach - half - gap), cornerWidth: round, cornerHeight: round)
        let light = CGMutablePath()
        for (quarters, way) in [PadButtons.up, .right, .down, .left].enumerated() where held.contains(way) {
            light.addPath(arm, transform: CGAffineTransform(rotationAngle: CGFloat(quarters) * .pi / 2))
        }
        return light
    }

    /// The D-pad's directions for a thumb `offset` from its centre: eight ways of 45° each, none within `dpadDead`. `was`:
    /// what the thumb holds already, kept until it is `dpadStay` past the line to the next or within `dpadRelease`.
    static func dpad(offset: CGVector, radius: CGFloat, was: PadButtons = []) -> PadButtons {
        guard radius > 0, hypot(offset.dx, offset.dy) > radius * (was.isEmpty ? dpadDead : dpadRelease) else { return [] }
        let angle = atan2(-offset.dy, offset.dx) * 180 / .pi          // 0 right, counter-clockwise, y up
        if let i = dpadWays.firstIndex(of: was) {
            let off = abs((angle - CGFloat(i) * 45).remainder(dividingBy: 360))
            if off <= 22.5 + dpadStay { return was }
        }
        return dpadWays[Int(((angle / 45).rounded() + 8).truncatingRemainder(dividingBy: 8))]
    }

    /// The fingers on the touch controller and what they hold. Each touch keeps the control it landed on until it lifts;
    /// a finger on a face button may slide to another (the one under it is held), one on L3 or R3 keeps it down wherever it
    /// goes and steers the stick once it has reached it, the others hold while they stay within reach (their hit grown by 24
    /// points).
    struct Tracker: Equatable {
        struct Touch: Equatable {
            var control: Int
            /// Where a stick or the D-pad reads from: its centre; a stick's, where the thumb landed on its cap.
            var origin: CGPoint
            var point: CGPoint
            var began: Double
            /// Where it landed.
            var landed: CGPoint
            /// What it holds of the D-pad.
            var ways: PadButtons = []
            /// The stick a finger that landed on L3 or R3 has slid onto.
            var steers: Int?
        }
        private(set) var touches: [Int: Touch] = [:]

        init() {}

        /// A finger landed at `p`: true when a control took it.
        mutating func began(_ id: Int, at p: CGPoint, time: Double, controls: [Control]) -> Bool {
            guard let i = TouchPadLayout.control(at: p, in: controls) else { return false }
            let c = controls[i]
            var origin = c.center
            if case .stick = c.kind, TouchPadLayout.distance(p, c.center) <= c.radius * TouchPadLayout.capShare { origin = p }
            touches[id] = Touch(control: i, origin: origin, point: p, began: time, landed: p)
            moved(id, to: p, controls: controls)
            return true
        }

        mutating func moved(_ id: Int, to p: CGPoint, controls: [Control]) {
            guard var t = touches[id], controls.indices.contains(t.control) else { return }
            t.point = p
            let c = controls[t.control]
            switch c.kind {
            case .dpad:
                t.ways = TouchPadLayout.dpad(offset: CGVector(dx: p.x - t.origin.x, dy: p.y - t.origin.y), radius: c.radius, was: t.ways)
            case .button(let b) where t.steers == nil && PadButtons.clicks.contains(b):
                if let i = controls.firstIndex(where: { $0.kind == .stick(right: b == .rightStick) }),
                   TouchPadLayout.distance(p, controls[i].center) <= controls[i].radius {
                    t.steers = i
                    t.origin = controls[i].center
                }
            default: break
            }
            touches[id] = t
        }

        /// A finger lifted (or was cancelled): what it clicked as it went (a quick tap on a stick: L3 or R3), to be
        /// read as a press and a release.
        mutating func ended(_ id: Int, time: Double, controls: [Control]) -> PadButtons {
            guard let t = touches.removeValue(forKey: id), controls.indices.contains(t.control) else { return [] }
            let c = controls[t.control]
            guard case .stick(let right) = c.kind, time - t.began <= TouchPadLayout.clickTime,
                  TouchPadLayout.distance(t.landed, c.center) <= c.radius * TouchPadLayout.capShare,
                  TouchPadLayout.distance(t.point, t.landed) <= c.radius * TouchPadLayout.clickTravel
            else { return [] }
            return right ? .rightStick : .leftStick
        }

        mutating func cancelAll() { touches = [:] }

        /// Where each stick's knob is drawn now, by control: its centre plus the thumb's offset, held to its rim.
        func knobs(_ controls: [Control]) -> [Int: CGPoint] {
            var out: [Int: CGPoint] = [:]
            for t in touches.values {
                let i = t.steers ?? t.control
                guard controls.indices.contains(i), case .stick = controls[i].kind else { continue }
                let c = controls[i]
                var dx = t.point.x - t.origin.x, dy = t.point.y - t.origin.y
                let len = hypot(dx, dy)
                if len > c.radius { dx *= c.radius / len; dy *= c.radius / len }
                out[i] = CGPoint(x: c.center.x + dx, y: c.center.y + dy)
            }
            return out
        }

        /// The controls held now, by index (to light them).
        func held(_ controls: [Control]) -> Set<Int> {
            var out: Set<Int> = []
            for t in touches.values {
                if let i = holding(t, controls) { out.insert(i) }
                if let i = t.steers { out.insert(i) }
            }
            return out
        }

        /// The controller's state the fingers make, as `slot`.
        func state(slot: UInt8, controls: [Control]) -> PadState {
            var s = PadState(slot: slot)
            for t in touches.values {
                guard let i = holding(t, controls) else { continue }
                let c = controls[i]
                if let at = [i, t.steers].compactMap({ $0 }).last, controls.indices.contains(at), case .stick(let right) = controls[at].kind {
                    let v = TouchPadLayout.stick(offset: CGVector(dx: t.point.x - t.origin.x, dy: t.point.y - t.origin.y), radius: controls[at].radius)
                    if right { s.rx = v.x; s.ry = v.y } else { s.lx = v.x; s.ly = v.y }
                }
                switch c.kind {
                case .stick: break
                case .dpad:
                    s.held.formUnion(t.ways)
                case .button(let b):
                    s.held.insert(b)
                case .trigger(let right):
                    if right { s.rt = UInt16.max } else { s.lt = UInt16.max }
                }
            }
            return s
        }

        /// The control a touch holds now: a stick or the D-pad always; a face button the face button under the finger
        /// (none between them); anything else itself while the finger stays within reach.
        private func holding(_ t: Touch, _ controls: [Control]) -> Int? {
            guard controls.indices.contains(t.control) else { return nil }
            let c = controls[t.control]
            switch c.kind {
            case .stick, .dpad: return t.control
            case .button(let b) where PadButtons.clicks.contains(b): return t.control
            case .button(let b) where PadButtons.face.contains(b):
                return controls.indices.first { i in
                    if case .button(let o) = controls[i].kind, PadButtons.face.contains(o) { return controls[i].hit.contains(t.point) }
                    return false
                }
            default:
                return c.hit.insetBy(dx: -24, dy: -24).contains(t.point) ? t.control : nil
            }
        }
    }
}

extension PadButtons {
    /// The four face buttons, which a finger may slide between on the touch controller.
    static let face: PadButtons = [.south, .east, .west, .north]
    /// The sticks' clicks, L3 and R3.
    static let clicks: PadButtons = [.leftStick, .rightStick]
}
