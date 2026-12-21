import AppKit

/// The status item's image: an app icon of Sill's reduced to a menu bar template, by default design/AppIcon.svg's (the
/// original), else the one MenuBarIcon says (issue #495: the icon chosen on the iPhone or iPad). In each the state
/// shows on the drawing's own screen: empty (idle), a dot (a device is connected), a window (streaming), or a badge at
/// the lower right (Sill needs attention).
///
/// The original: the iMac is an outline with its stand, the iPad sits tilted in its screen as in the icon.
///
/// Drawn in code, the original from the SVG's own coordinates and the others in points on the image's 21 × 18 grid, so
/// there is no asset to keep in sync, and marked as a template so the menu bar tints it for light and dark bars and
/// highlights it when the menu is open. The outlines sit on whole points where the shape lets them, so they stay sharp on
/// a 1x display. `symbolFallback` (SF Symbol macbook.and.ipad) is the stand-in if this drawing is ever dropped; the
/// previews render them all side by side (`-SillRenderPreviews`: glyphs.png, glyphs-1x.png and glyphs-2x.png).
/// Tests/checks/menu-bar-icon draws every icon in every state at 1x and 2x: none empty, none a blob, none cut off, each
/// state and each icon apart from the others.
enum StatusGlyph {
    enum State: Equatable, CaseIterable { case idle, connected, streaming, attention }

    /// 18 pt tall: 16 pt of drawing and a point above and below, like the system's own items.
    static let size = NSSize(width: 21, height: 18)

    static let symbolFallback: NSImage? = {
        let image = NSImage(systemSymbolName: "macbook.and.ipad", accessibilityDescription: "Sill")
        image?.isTemplate = true
        return image
    }()

    static func image(_ state: State, icon: MenuBarIcon = .standard) -> NSImage {
        let image = NSImage(size: size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            // In a layer of its own: what is cut out of the drawing (a phone in front of a Mac, the badge) never cuts
            // into what the image is drawn over.
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(state, icon: icon, in: ctx)
            ctx.endTransparencyLayer()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Sill"
        return image
    }

    private static func draw(_ state: State, icon: MenuBarIcon, in ctx: CGContext) {
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.setStrokeColor(NSColor.black.cgColor)
        let pen = Pen(ctx: ctx)
        switch icon {
        case .original: drawOriginal(state, in: ctx)
        case .community: drawLifted(state, pen)
        case .community2: drawMacInHand(state, pen)
        case .windowsill: drawWindowsill(state, pen)
        case .ipadDesktop: drawIPadDesktop(state, pen)
        case .laptopFold: drawLaptopFold(state, pen)
        case .glassPhone: drawGlassPhone(state, pen)
        case .retroBlue: drawSillBlue(state, pen)
        case .retroSunshine: drawSunshine(state, pen)
        case .houseplant: drawHouseplant(state, pen)
        case .pointAndTouch: drawPointAndTouch(state, pen)
        }

        // Attention: a dot at the lower right, cut out of whatever it overlaps.
        if state == .attention {
            let d = size.height * 0.42
            let dot = CGRect(x: size.width - d, y: size.height - d, width: d, height: d)
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: dot.insetBy(dx: -1.5, dy: -1.5))
            ctx.setBlendMode(.normal)
            ctx.fillEllipse(in: dot)
        }
    }

    // MARK: The original, in AppIcon.svg units (1024 grid; the iMac group's 56-unit shift applied)

    /// Units → points: the drawing spans the iMac's 536-unit height (body top to foot bottom) in
    /// 16 pt, centred in the image.
    private static let scale: CGFloat = 16 / 536
    private static let origin = CGPoint(x: 176 - (size.width / scale - 672) / 2, y: 232 - 1 / scale)

    private static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: (x - origin.x) * scale, y: (y - origin.y) * scale, width: w * scale, height: h * scale)
    }

    private static func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: r, cornerWidth: radius * scale, cornerHeight: radius * scale, transform: nil)
    }

    private static func drawOriginal(_ state: State, in ctx: CGContext) {
        // The iMac: body outline (stroked inside the SVG's 672×456 rectangle), neck and foot.
        let stroke: CGFloat = 50                              // 1.5 pt
        ctx.setLineWidth(stroke * scale)
        ctx.addPath(rounded(rect(176 + stroke / 2, 232 + stroke / 2, 672 - stroke, 456 - stroke), 60 - stroke / 2))
        ctx.strokePath()
        ctx.fill(rect(480, 686, 64, 50))
        ctx.addPath(rounded(rect(372, 728, 280, 40), 20))
        ctx.fillPath()

        // The iPad, tilted -5° like the icon's, centred in the iMac's screen: an outline whose
        // screen shows the state.
        let center = rect(512, 460, 0, 0).origin
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: -5 * .pi / 180)
        let pad = CGRect(x: -180 * scale, y: -125 * scale, width: 360 * scale, height: 250 * scale)
        let border: CGFloat = 40                              // 1.2 pt
        ctx.setLineWidth(border * scale)
        ctx.addPath(CGPath(roundedRect: pad.insetBy(dx: border / 2 * scale, dy: border / 2 * scale),
                           cornerWidth: 24 * scale, cornerHeight: 24 * scale, transform: nil))
        ctx.strokePath()
        switch state {
        case .connected:
            let d: CGFloat = 70 * scale
            ctx.fillEllipse(in: CGRect(x: -d / 2, y: -d / 2, width: d, height: d))
        case .streaming:
            let window = pad.insetBy(dx: (border + 30) * scale, dy: (border + 30) * scale)
            ctx.addPath(CGPath(roundedRect: window, cornerWidth: 12 * scale, cornerHeight: 12 * scale, transform: nil))
            ctx.fillPath()
        case .idle, .attention:
            break
        }
        ctx.restoreGState()
    }

    // MARK: The others, in points (21 × 18, the top left corner at 0,0)

    /// What the ten other drawings are made of: shapes filled, stroked with round joins, and cut out of what is there.
    private struct Pen {
        let ctx: CGContext

        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat = 0) -> CGPath {
            let r = min(radius, w / 2, h / 2)
            return CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
        }

        func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius), transform: nil)
        }

        func shape(_ points: [CGPoint]) -> CGPath {
            let path = CGMutablePath()
            path.addLines(between: points)
            path.closeSubpath()
            return path
        }

        func fill(_ path: CGPath) {
            ctx.addPath(path)
            ctx.fillPath()
        }

        func stroke(_ path: CGPath, _ width: CGFloat) {
            ctx.setLineWidth(width)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            ctx.addPath(path)
            ctx.strokePath()
        }

        /// Cuts `path` out of what is drawn so far, and `margin` points around it.
        func cut(_ path: CGPath, margin: CGFloat = 0) {
            ctx.setBlendMode(.clear)
            fill(path)
            if margin > 0 { stroke(path, 2 * margin) }
            ctx.setBlendMode(.normal)
        }

        /// Draws with the origin at `x`, `y`, turned by `degrees` (the icons' tilt is -5).
        func turned(_ degrees: CGFloat, at x: CGFloat, _ y: CGFloat, _ body: () -> Void) {
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: degrees * .pi / 180)
            body()
            ctx.restoreGState()
        }

        /// The state on a screen centred at `x`, `y`: a dot, or `window`.
        func show(_ state: State, _ x: CGFloat, _ y: CGFloat, dot: CGFloat, window: CGPath) {
            switch state {
            case .connected: fill(disc(x, y, dot / 2))
            case .streaming: fill(window)
            case .idle, .attention: break
            }
        }
    }

    /// Lifted (grub-basket's): a Mac, and an iPhone on its side in front of it.
    private static func drawLifted(_ state: State, _ pen: Pen) {
        pen.stroke(pen.box(1.25, 1.75, 14, 9.5, 1.6), 1.5)
        pen.fill(pen.box(6.75, 12, 3, 3))
        pen.fill(pen.box(3.5, 14.25, 8, 1.5, 0.75))
        let phone = pen.box(9.4, 8.6, 10.7, 7.3, 2.2)
        pen.cut(phone, margin: 1.6)
        pen.stroke(phone, 1.2)
        pen.show(state, 14.75, 12.25, dot: 2.5, window: pen.box(11.35, 10.6, 6.8, 3.3, 0.8))
    }

    /// Mac in Hand (grub-basket's): an open iPhone Duo with a Mac and its keyboard on its screen.
    private static func drawMacInHand(_ state: State, _ pen: Pen) {
        pen.stroke(pen.box(2.75, 1.75, 15.5, 14.5, 3.7), 1.5)
        pen.stroke(pen.box(6.5, 4.5, 8, 5, 0.8), 1)
        pen.fill(pen.box(9.9, 9.9, 1.2, 1.2))
        pen.fill(pen.box(8.5, 11, 4, 1, 0.5))
        pen.fill(pen.box(6, 13, 9, 1.4, 0.5))
        pen.show(state, 10.5, 7, dot: 2.1, window: pen.box(7.75, 5.75, 5.5, 2.5, 0.3))
    }

    /// Windowsill (joannou's): a window with a cat sitting on its sill. Streaming, the window is lit and the cat is what
    /// it leaves dark, as in the icon.
    private static func drawWindowsill(_ state: State, _ pen: Pen) {
        let cat = CGMutablePath()
        cat.move(to: CGPoint(x: 12.2, y: 14.9))
        cat.addCurve(to: CGPoint(x: 13.4, y: 9.6), control1: CGPoint(x: 11.6, y: 12.4), control2: CGPoint(x: 12.4, y: 10.6))
        cat.addCurve(to: CGPoint(x: 12.8, y: 7.2), control1: CGPoint(x: 12.7, y: 8.9), control2: CGPoint(x: 12.6, y: 8))
        cat.addLine(to: CGPoint(x: 12.9, y: 5.4))             // the ears
        cat.addLine(to: CGPoint(x: 14.1, y: 6.6))
        cat.addLine(to: CGPoint(x: 15.1, y: 6.6))
        cat.addLine(to: CGPoint(x: 16.3, y: 5.4))
        cat.addLine(to: CGPoint(x: 16.4, y: 7.2))
        cat.addCurve(to: CGPoint(x: 15.8, y: 9.6), control1: CGPoint(x: 16.6, y: 8), control2: CGPoint(x: 16.5, y: 8.9))
        cat.addCurve(to: CGPoint(x: 17, y: 14.9), control1: CGPoint(x: 16.8, y: 10.6), control2: CGPoint(x: 17.6, y: 12.4))
        cat.closeSubpath()

        pen.stroke(pen.box(2.65, 1.65, 15.7, 12, 1.6), 1.3)
        pen.fill(pen.box(2.65, 1.65, 15.7, 2.9, 1.2))
        pen.fill(pen.box(2.65, 3, 15.7, 1.55))
        if state == .streaming {
            pen.fill(pen.box(3.9, 5.4, 13.2, 7.4, 0.5))
            pen.cut(cat)
            pen.cut(pen.box(0, 14.2, 21, 1))
        } else {
            let tail = CGMutablePath()
            tail.move(to: CGPoint(x: 16.6, y: 14.2))
            tail.addCurve(to: CGPoint(x: 18.6, y: 12.2), control1: CGPoint(x: 18.6, y: 14.6), control2: CGPoint(x: 19.4, y: 13.2))
            pen.cut(cat, margin: 0.7)
            pen.fill(cat)
            pen.stroke(tail, 1.1)
            if state == .connected { pen.fill(pen.disc(7.6, 9.6, 1.35)) }
        }
        pen.fill(pen.box(1, 15, 19, 1.75, 0.8))
    }

    /// iPad Desktop: an iPad whose screen is a Mac's, with its menus and its Dock.
    private static func drawIPadDesktop(_ state: State, _ pen: Pen) {
        pen.stroke(pen.box(1.25, 2.25, 18.5, 13.5, 2.3), 1.5)
        pen.fill(pen.box(4, 4, 5.5, 1, 0.3))
        pen.fill(pen.box(14.5, 4, 2.5, 1, 0.3))
        for x: CGFloat in [6, 8.5, 11, 13.5] { pen.fill(pen.box(x, 12, 1.5, 1.5, 0.4)) }
        pen.show(state, 10.5, 8.5, dot: 2.5, window: pen.box(5, 6.25, 11, 4.5, 0.6))
    }

    /// Laptop Fold: an iPhone Duo half open, its keys under the fold.
    private static func drawLaptopFold(_ state: State, _ pen: Pen) {
        pen.stroke(pen.box(4.65, 1.65, 11.7, 8.2, 1.5), 1.3)
        pen.stroke(pen.shape([CGPoint(x: 4.4, y: 10.4), CGPoint(x: 16.6, y: 10.4), CGPoint(x: 18.7, y: 16.3), CGPoint(x: 2.3, y: 16.3)]), 1.2)
        for x: CGFloat in [6.1, 8.05, 10, 11.95, 13.9] { pen.fill(pen.box(x, 11.8, 1.1, 1.1, 0.2)) }
        pen.fill(pen.box(7.5, 14, 6, 1.1, 0.4))
        pen.show(state, 10.5, 5.75, dot: 2.4, window: pen.box(6.2, 3.2, 8.6, 5.1, 0.6))
    }

    /// Glass Phone: an iPhone, tilted, with a window in it.
    private static func drawGlassPhone(_ state: State, _ pen: Pen) {
        pen.turned(-5, at: 10.5, 9) {
            pen.stroke(pen.box(-4.2, -7.2, 8.4, 14.4, 2.2), 1.6)
            pen.fill(pen.box(-1.3, -5.7, 2.6, 0.9, 0.45))
            pen.show(state, 0, 0.6, dot: 2.6, window: pen.box(-2.8, -2.4, 5.6, 5.6, 0.7))
        }
    }

    /// The pocket player in front of both retro computers, its screen and its wheel cut out of it; left out under the
    /// badge, which would leave a sliver of it.
    private static func drawPlayer(_ state: State, _ pen: Pen) {
        guard state != .attention else { return }
        let x: CGFloat = 14, y: CGFloat = 8.4
        let body = pen.box(x, y, 5.8, 8.4, 1.1)
        pen.cut(body, margin: 1)
        pen.fill(body)
        pen.cut(pen.box(x + 1.1, y + 1.1, 3.6, 2.1, 0.3))
        pen.cut(pen.disc(x + 2.9, y + 5.8, 1.55))
        pen.fill(pen.disc(x + 2.9, y + 5.8, 0.55))
    }

    /// Sill Blue: a round computer of the late 1990s on its foot, the player in front.
    private static func drawSillBlue(_ state: State, _ pen: Pen) {
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 5.4, y: 1.7))
        body.addCurve(to: CGPoint(x: 13.2, y: 1.7), control1: CGPoint(x: 8, y: 1.3), control2: CGPoint(x: 10.6, y: 1.3))
        body.addCurve(to: CGPoint(x: 17.2, y: 8), control1: CGPoint(x: 16, y: 2.2), control2: CGPoint(x: 17.2, y: 5))
        body.addCurve(to: CGPoint(x: 9.3, y: 14.1), control1: CGPoint(x: 17.2, y: 11.4), control2: CGPoint(x: 15.6, y: 14.1))
        body.addCurve(to: CGPoint(x: 1.4, y: 8), control1: CGPoint(x: 3, y: 14.1), control2: CGPoint(x: 1.4, y: 11.4))
        body.addCurve(to: CGPoint(x: 5.4, y: 1.7), control1: CGPoint(x: 1.4, y: 5), control2: CGPoint(x: 2.6, y: 2.2))
        body.closeSubpath()
        pen.stroke(body, 1.4)
        pen.stroke(pen.box(4.5, 4.5, 9.5, 6, 1.9), 1)
        pen.fill(pen.shape([CGPoint(x: 6.4, y: 14.4), CGPoint(x: 12.2, y: 14.4), CGPoint(x: 13.4, y: 16.9), CGPoint(x: 5.2, y: 16.9)]))
        pen.show(state, 9.25, 7.5, dot: 2.3, window: pen.box(5.9, 5.9, 6.7, 3.2, 0.8))
        drawPlayer(state, pen)
    }

    /// Sunshine: a square computer with its button and slot, on a round foot, the player in front.
    private static func drawSunshine(_ state: State, _ pen: Pen) {
        pen.stroke(pen.box(1.7, 1.7, 14.2, 12, 2.6), 1.4)
        pen.stroke(pen.box(4.5, 4.5, 8.5, 5, 1), 1)
        pen.fill(pen.disc(4.75, 11.5, 0.75))
        pen.fill(pen.box(6.75, 11, 4.5, 1, 0.5))
        pen.fill(pen.box(7.3, 14, 3, 1.6))
        pen.fill(pen.box(4.4, 15.3, 8.8, 1.6, 0.8))
        pen.show(state, 8.75, 7, dot: 2.2, window: pen.box(5.8, 5.8, 5.9, 2.4, 0.4))
        drawPlayer(state, pen)
    }

    /// Houseplant: the window on a sill, a potted plant beside it.
    private static func drawHouseplant(_ state: State, _ pen: Pen) {
        pen.stroke(pen.box(1.65, 2.65, 13.7, 11, 1.5), 1.3)
        pen.fill(pen.box(1.65, 2.65, 13.7, 2.8, 1.1))
        pen.fill(pen.box(1.65, 4, 13.7, 1.45))
        if state == .streaming { pen.fill(pen.box(3.2, 6.5, 10.6, 5.9, 0.5)) }
        let pot = pen.shape([CGPoint(x: 13.4, y: 11.2), CGPoint(x: 18.8, y: 11.2), CGPoint(x: 18.1, y: 15), CGPoint(x: 14.1, y: 15)])
        let leaves = [pen.disc(16.1, 4.4, 1.7), pen.disc(13.8, 6.7, 1.45), pen.disc(18.4, 6.4, 1.5),
                      pen.disc(14.6, 9, 1.05), pen.disc(17.7, 8.9, 1.05)]
        for part in [pot] + leaves { pen.cut(part, margin: 0.8) }
        for part in [pot] + leaves { pen.fill(part) }
        let stem = CGMutablePath()
        stem.move(to: CGPoint(x: 16.1, y: 11))
        stem.addLine(to: CGPoint(x: 16.1, y: 5))
        pen.stroke(stem, 0.8)
        if state == .connected { pen.fill(pen.disc(7.2, 9.4, 1.35)) }
        pen.fill(pen.box(1, 15, 19, 1.75, 0.6))
    }

    /// Point and Touch: a tilted window with a pointer on it (left out under the badge); the dot is the touch.
    private static func drawPointAndTouch(_ state: State, _ pen: Pen) {
        pen.turned(-5, at: 9, 7.6) {
            pen.stroke(pen.box(-7.2, -5.4, 14.4, 10.8, 1.5), 1.3)
            pen.fill(pen.box(-7.2, -5.4, 14.4, 2.8, 1.1))
            pen.fill(pen.box(-7.2, -4, 14.4, 1.4))
            pen.show(state, -2.6, 1.3, dot: 2.7, window: pen.box(-5.7, -1.6, 11.4, 5.8, 0.5))
        }
        guard state != .attention else { return }
        let pointer = pen.shape([CGPoint(x: 11.2, y: 6.6), CGPoint(x: 11.2, y: 16.2), CGPoint(x: 13.5, y: 14.1), CGPoint(x: 15, y: 17.2),
                                 CGPoint(x: 16.9, y: 16.3), CGPoint(x: 15.4, y: 13.3), CGPoint(x: 18.4, y: 13)])
        pen.cut(pointer, margin: 1.1)
        pen.fill(pointer)
    }
}
