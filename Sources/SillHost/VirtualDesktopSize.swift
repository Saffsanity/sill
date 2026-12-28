import CoreGraphics

/// The size and refresh rate of Sill's own Desktop display, by default the device's (Noah, 2026-11-18: "should default
/// to resolution and refresh of client device, not what we originally proposed"; docs/virtual-desktop-plan.md §4 as
/// revised that day). Phase 2a, PR #200 finished: the display a Mac with no working screen gets (#61, #298), made at
/// the size of the device whose Desktop asked for it, so the lock screen and the desktop fill that device; phase 2b's
/// Virtual Desktop takes the same default ("This device").
///
/// This device: the space the device's picture has now (`device(space:)`, rule A below), in its points, at Retina (2x),
/// so an iPad gets one Mac pixel for each of its own:
/// 1. each side rounded to whole points;
/// 2. no side under `minSide` (800 points): both sides grow by one factor until the shorter is 800, keeping the shape
///    (VirtualDisplaySize.minSide: macOS ran Sill's displays smaller than that at 1x, and most Mac windows do not fit
///    a shorter screen); an iPad mini's 1133 × 744 becomes 1218 × 800;
/// 3. no side over `maxSide` (4096 points, 8192 pixels at 2x: VirtualDisplay's ceiling): both shrink by one factor;
/// 4. a shape longer than 4096 : 800 (5.12 : 1, no device's) gives way: each side held to 800…4096.
///
/// With no viewport from any device when the display is made (a test client that sends none; a device sends one as its
/// stream screen appears, and the display waits at least a second for the displays to settle): `fallback`, #200's
/// 1920 × 1080. The rate: the fastest connected device's screen's own (`rate`: 120 on ProMotion, 60 otherwise), whatever it
/// asks and the Mac's Frame Rate limit is; 120 for a device that does not say, and with no viewport.
///
/// Rule A (Noah, 2026-11-24, after his first try on a real display: "size the window to be as large as the available
/// space, the same way Virtual Display works", at the start, "when the device is rotated" and "when full screen is enabled
/// or disabled"): the space is the viewport's panel (`width` × `height`), the very rectangle the stage fits a window to
/// (VirtualStage.windowSize: the panel ÷ Aa; Aa never resizes the Desktop), so the two agree. In each layout (the device's
/// StreamScreen, PortraitStreamScreen; its DEBUG console's "viewport:" lines):
/// - an iPad held sideways, an iPhone on its side, the iPhone Duo's displays sideways: the pane under the bar (an iPad
///   mini's 1117 × 618, an iPhone 15 Pro's 718 × 299);
/// - an iPad upright and the Duo's inner display upright (the halves): the upper half's pane (an iPad mini's 728 × 535;
///   the Duo half-folded above the fold, open flat at the picture's own shape);
/// - an iPhone upright: its 16:10 pane over the controls (377 × 235 on an iPhone 15 Pro), or with Larger Picture,
///   which acts only while a window streams, its taller room;
/// - with Full Screen, in every layout: Full Screen's room, the viewport's `room` (1133 × 744, 393 × 793).
/// The device keeps the panel as it is while the software keyboard comes up, the key row lifts above a tall one (#418),
/// Settings, the drawer, Aa's ruler or a thumbnail's lights open, and a pinch zooms the picture (none of them ever resized
/// a Mac window either); it changes when the device turns, its window is resized or folded, Full Screen goes on or off,
/// the controls come back by themselves, or what streams changes the phone's arrangement. Every device build sends the
/// panel, 0.6.2 among them; phase 2b's `room` (Full Screen's room, whether the controls show or not) only tells a turn
/// from a tap (`Cause`). Before 2026-11-24 the room sized it: the whole screen's shape, so the controls left black bars.
///
/// Following the device (phase 2b, plan §5; `Follow`, `followStep`, `InPlace`): the matched device's space, while it
/// shows the Virtual Desktop, is taken in place on the live display as Noah's probes of 2026-11-23 showed it can be
/// (`followWay`; P2b and P2c, Scripts/display-modes-probe): at once after a tap (its controls), after 1 s steady after a
/// turn of the hand, and never sooner than 1 s after the last follow; inside the backing it was made with (`backing`),
/// which holds every iPhone's and iPad's space both ways; else at its next make.
///
/// Pure (CoreGraphics); checked by Tests/checks/virtual-desktop.
package enum VirtualDesktopSize {
    /// A display's size in points and its scale (pixels a point).
    package struct Size: Equatable {
        package var widthPt: Int
        package var heightPt: Int
        package var scale: Int

        package init(widthPt: Int, heightPt: Int, scale: Int) { self.widthPt = widthPt; self.heightPt = heightPt; self.scale = scale }

        /// The same size a quarter turned: the device held the other way.
        package var turned: Size { Size(widthPt: heightPt, heightPt: widthPt, scale: scale) }
    }

    static let minSide = 800
    static let maxSide = 4096
    static let scale = 2
    /// No viewport from any device: #200's size, at Retina.
    static let fallback = Size(widthPt: 1920, heightPt: 1080, scale: 2)

    /// The display for a device whose picture has `space` now (rule A: its viewport's panel; nil: no viewport), in device
    /// points; nil when it has no two sides that are positive numbers.
    static func device(space: CGSize?) -> Size? {
        guard let source = space, usable(source) else { return nil }
        var w = Double(source.width).rounded(), h = Double(source.height).rounded()
        w = max(w, 1); h = max(h, 1)
        let short = min(w, h)
        if short < Double(minSide) {
            let grow = Double(minSide) / short
            w = (w * grow).rounded(); h = (h * grow).rounded()
        }
        let long = max(w, h)
        if long > Double(maxSide) {
            let shrink = Double(maxSide) / long
            w = (w * shrink).rounded(); h = (h * shrink).rounded()
        }
        let side = { (v: Double) in Int(min(max(v, Double(minSide)), Double(maxSide))) }
        return Size(widthPt: side(w), heightPt: side(h), scale: scale)
    }

    /// Two sides that are positive, finite numbers (a host takes only viewports within ViewportBounds anyway).
    static func usable(_ s: CGSize) -> Bool {
        s.width.isFinite && s.height.isFinite && s.width > 0 && s.height > 0
    }

    // MARK: An iPhone: pixel for pixel (Noah, 2026-11-24)
    //
    // Shown three choices for an iPhone (the 800-point floor, about half size; its own points, life size, where macOS
    // barely fits; in between, one Mac pixel on one iPhone pixel, about two thirds size and the sharpest), Noah's
    // decision, whole: "middle one for iPhones, and leaving iPads as they are." So an iPhone's Virtual Desktop is its
    // picture's space (rule A) counted in the iPhone's own pixels and made as a 2x desktop of that many pixels: an iPhone
    // 15 Pro upright with Full Screen, 393 × 793 points at 3x, 1179 × 2379 pixels, is 589 × 1189 points at 2x, 1178 × 2378
    // pixels, drawn one for one with the spare pixel of each odd side a hairline at the picture's right and bottom edge
    // (the device's PictureFit). An iPad keeps `device(space:)`, as it was. The device says which it is and its pixels in
    // its viewport (`Viewport.screen`); one that says nothing (every build before 2026-11-25) keeps `device(space:)` too.
    //
    // One bend, where a layout gives a desktop macOS does not keep at 2x (default 47 for Noah to confirm, its line set from
    // his probes P3 and P4 of 2026-11-26): no side of it is under `phoneShort` (540 points) and one side is at least
    // `phoneLong` (800), both sides grown evenly from the space's shape, the picture then scaled to fit. An iPhone 15 Pro
    // with its controls showing is bent both ways: on its side (718 × 299 points, 1077 × 448 at 2x) it becomes 1297 × 540,
    // the picture at 0.83; upright (its 16:10 pane, 377 × 235 points, 565 × 352 at 2x) 866 × 540, at 0.65. With Full
    // Screen it is pixel for pixel both ways (589 × 1189 upright, 1101 × 589 on its side).

    /// The screen a device's picture is on, as a host takes it from its viewport (`Viewport.screen`, within
    /// ViewportBounds.screen): its pixels held upright, the pixels a point its picture is drawn at, and whether it is an
    /// iPhone's (the iPhone Duo's both screens).
    package struct Screen: Equatable {
        package var pixelWidth: Int
        package var pixelHeight: Int
        package var scale: Double
        package var phone: Bool

        package init(pixelWidth: Int, pixelHeight: Int, scale: Double, phone: Bool) {
            self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight; self.scale = scale; self.phone = phone
        }
    }

    /// The least shorter side of an iPhone's Virtual Desktop, in points: the least macOS keeps at 2x, as Noah's probes P3
    /// and P4 measured it (macOS 27.2.1, Mac14,9, 2026-11-26; every size asked at 2x in a 4096-pixel backing). Kept at 2x,
    /// made or followed in place: 589 × 1189, 1101 × 589, 1383 × 576, 1345 × 560, 1297 × 540, 945 × 589, 924 × 576, 898 ×
    /// 560, 866 × 540, 800 × 540 and 800 × 800. Run at 1x: 1229 × 512, 1153 × 480, 821 × 512, 1077 × 448, 800 × 499, 499 ×
    /// 1189, 448 × 1077, 1600 × 448 and 754 × 784 (in place at twice the points; made, 1077 × 448 at 2154 × 896 and 800 ×
    /// 499 at 800 × 499), and 565 × 352 came up at no mode at all; 1077 × 448 and 800 × 499 the same at 60 Hz. So neither
    /// the rate nor the pixels decide (1600 × 448 has more than 1101 × 589), nor the height alone (499 × 1189 is tall):
    /// one rule fits every one, a shorter side of at least 540 points and a longer of at least 800 (the lines lie in
    /// 512…540 and 784…800). Every current iPhone with Full Screen but the SE (375 × 667 points at 2x) is past it, pixel
    /// for pixel; every one with its controls showing is under it, so grown to 540 tall (an iPhone 15 Pro's are P4's
    /// smallest kept of the two shapes, 1297 × 540 and 866 × 540).
    static let phoneShort = 540
    /// The least longer side: P4's 800 × 540 and 800 × 800 kept at 2x, its 754 × 784 not (the stage's history alike: 754 ×
    /// 784 came up at 800 × 832 at 1x, five times; VirtualDisplaySize). Where macOS draws the line elsewhere (another Mac,
    /// another macOS), the fall back stays as it was (`afterMake`, the coordinator's `phoneSizeNotKept`).
    static let phoneLong = 800

    /// The space `space` (points) counted in the pixels of a screen that draws `scale` pixels a point, each side whole (a
    /// side within a thousandth of a pixel of a whole number is that number: 377.333… points at 3x is 1132).
    static func pixels(space: CGSize, scale: Double) -> (width: Int, height: Int)? {
        guard usable(space), scale.isFinite, scale > 0 else { return nil }
        let w = (Double(space.width) * scale + 0.001).rounded(.down), h = (Double(space.height) * scale + 0.001).rounded(.down)
        guard w >= 2, h >= 2, w <= 1e6, h <= 1e6 else { return nil }
        return (Int(w), Int(h))
    }

    /// An iPhone's Virtual Desktop for its picture's space `space` on a screen of `scale` pixels a point: that many
    /// pixels at 2x, half as many points each way (an odd side's spare pixel left over); grown evenly from the space's
    /// own shape where a side would be under `phoneShort` or both under `phoneLong`; no side over `maxSide`. Nil for a
    /// space with no two positive sides.
    static func phone(space: CGSize, scale: Double) -> Size? {
        guard let px = pixels(space: space, scale: scale) else { return nil }
        let exact = (w: Double(px.width) / 2, h: Double(px.height) / 2)
        var w = exact.w.rounded(.down), h = exact.h.rounded(.down)
        if min(w, h) < Double(phoneShort) || max(w, h) < Double(phoneLong) {
            let grow = max(Double(phoneShort) / min(exact.w, exact.h), Double(phoneLong) / max(exact.w, exact.h))
            w = (exact.w * grow).rounded(); h = (exact.h * grow).rounded()
        }
        if max(w, h) > Double(maxSide) {
            let fit = Double(maxSide) / max(w, h)
            w = (w * fit).rounded(); h = (h * fit).rounded()
        }
        return Size(widthPt: Int(max(w, 1)), heightPt: Int(max(h, 1)), scale: Self.scale)
    }

    /// Whether `size` is the space's own pixels at 2x (what `phone` gives unbent): one Mac pixel on one device pixel.
    static func pixelForPixel(_ size: Size, space: CGSize, scale: Double) -> Bool {
        guard size.scale == Self.scale, let px = pixels(space: space, scale: scale) else { return false }
        return size.widthPt == px.width / 2 && size.heightPt == px.height / 2
    }

    /// The Virtual Desktop for a device whose picture has `space` (rule A) on `screen`: an iPhone's pixel for pixel
    /// (`phone`), unless macOS did not keep that size this run (`refused`, its ids: the size that works then, as for an
    /// iPad); an iPad's, and a device's that says nothing of its screen, `device(space:)` as before.
    static func device(space: CGSize?, screen: Screen?, refused: Set<String> = []) -> Size? {
        if let space, let screen, screen.phone, let s = phone(space: space, scale: screen.scale), !refused.contains(id(s)) {
            return s
        }
        return device(space: space)
    }

    /// The words a made or followed iPhone desktop's line adds about its pixels: "1179×2379 px; pixel for pixel", or
    /// "1131×705 px; scaled to fit: an iPhone's desktop is at least 540 pt a side and 800 pt on its longer"; nil for an
    /// iPad's and an older device's.
    static func pixelWords(_ size: Size, space: CGSize?, screen: Screen?) -> String? {
        guard let space, let screen, screen.phone, let px = pixels(space: space, scale: screen.scale) else { return nil }
        let p = "\(px.width)×\(px.height) px"
        if pixelForPixel(size, space: space, scale: screen.scale) { return p + "; pixel for pixel" }
        if size == device(space: space) { return p + "; at least 800 pt a side: macOS did not keep it pixel for pixel" }
        return p + "; scaled to fit: an iPhone's desktop is at least \(phoneShort) pt a side and \(phoneLong) pt on its longer"
    }

    /// What a make does once the display came up at `came` for the size asked, `asked`, whose size that works is `works`
    /// (`device(space:)`, the 800-point floor macOS has always kept at 2x): kept when it came up as asked, or when the size
    /// asked was that one already (an iPad's, as before: its line says what came); else made again at `works` (an iPhone's
    /// size macOS did not keep: at 1x, or another size), one line, and that size not asked again this run. The safety net
    /// for a Mac where macOS draws its line elsewhere than P4 found (`phoneShort`): on Noah's, no iPhone's size needs it.
    enum AfterMake: Equatable { case kept, again(Size) }

    static func afterMake(asked: Size, came: Size, works: Size?) -> AfterMake {
        guard came != asked, let works, works != asked else { return .kept }
        return .again(works)
    }

    /// The line when macOS did not keep an iPhone's size, the one line of that fall back: "Virtual Desktop: macOS did not
    /// keep 800×499 pt @2× (it came up at 800×499 pt @1×); made it at 1283×800 pt @2×, the size that works, the picture
    /// scaled." (run 6's bend on Noah's Mac, 2026-11-26). At a make that threw or never came up "(it would not make it)"; in
    /// place "… in place (it went to … instead); following at …", or with no reading "macOS did not keep 1077×448 pt @2× in
    /// place; following at 1921×800 pt @2×, …" (its 2x mode never listed usable).
    static func refusedLine(asked: Size, came: Size?, works: Size, inPlace: Bool) -> String {
        let a = "\(asked.widthPt)×\(asked.heightPt) pt @\(asked.scale)×"
        let mode = came.map { "\($0.widthPt)×\($0.heightPt) pt @\($0.scale)×" }
        let what = inPlace ? " in place" + (mode.map { " (it went to \($0) instead)" } ?? "")
                           : (mode.map { " (it came up at \($0))" } ?? " (it would not make it)")
        let then = inPlace ? "following at" : "made it at"
        return "Virtual Desktop: macOS did not keep \(a)\(what); \(then) \(works.widthPt)×\(works.heightPt) pt @\(works.scale)×, "
            + "the size that works, the picture scaled."
    }

    /// Whether a follow in place that did not land (`outcome`) says that macOS does not keep `size`, so that it is not asked again
    /// this run (`refused`): the display went back to the size it had, and none of Sill's has been at `size` in this run (`had`, the
    /// ids). A display that took neither the new size nor its own back is itself at fault (`InPlace`'s `remove`): it goes, and the next
    /// one is made at `size`, where the make judges it (`afterMake`). On Noah's Mac, 2026-12-26 02:36:44, one that macOS read no
    /// mode of any more took neither 1402×850 nor 979×612; 1402×850, kept all evening, was then never asked again, and his
    /// iPhone Duo's desktop was made at 1319×800 and scaled for as long as Sill stayed open.
    static func saysNotKept(_ size: Size, outcome: InPlace.Action, had: Set<String>) -> Bool {
        guard case .fellBack = outcome else { return false }
        return saysNotKept(size, had: had)
    }

    /// The same of a make that did not come up at `size` (`afterMake`). A size of Sill's own display in this run is no lesson the first
    /// time (a busy Mac that was slow, a display at fault): this display is made at the size that works, and `size` is asked again. The
    /// coordinator takes it out of `had` then, so one that does not land twice running is learnt all the same, and no turn of the
    /// device waits for it for ever.
    static func saysNotKept(_ size: Size, had: Set<String>) -> Bool { !had.contains(id(size)) }

    /// The most Sill's own Desktop display refreshes at: the most any iPhone or iPad shows on its own screen.
    static let fullRate = 120

    /// The fastest a screen among the connected devices' refreshes: `screens`, each device's own (`ViewportScreen.hz`), nil
    /// for one that does not say it. Noah, 2026-12-23, of a device whose own screen is 60 Hz: "I'd rather it drop to 60 for
    /// such a device". Held to 24…`fullRate`. A device that does not say (every build before it) counts as `fullRate`, as
    /// every device did until then: its viewport's rate cannot tell a 60 Hz screen from a 120 Hz one in Low Power Mode, and a
    /// display too fast costs a little power, one too slow has to be made again. `fullRate` too with no device yet.
    static func fastest(_ screens: [Int?]) -> Int {
        guard !screens.isEmpty else { return fullRate }
        return screens.map { min(fullRate, max(24, $0 ?? fullRate)) }.max() ?? fullRate
    }

    /// The display's refresh rate for connected devices whose screens are `screens` (`fastest`), the fastest of whose
    /// viewports asks `asked` (nil before one was sent: 60), on a Mac whose Frame Rate limit is `limit` (HostConfig.maxFPS):
    /// the fastest screen's own rate, 120 Hz for a ProMotion one and 60 for the others, whatever they ask and the limit is.
    ///
    /// Noah, 2026-12-22 (docs/steps, 2026-12-23-vd-full-rate): a display made at 30 Hz and raised to 120 in place is at 120
    /// for macOS, but an app on it goes on drawing at about 30, the rate the display was made with, and nothing Sill can ask
    /// macOS for cures it. So the limit, Low Power Mode and a connection away from home change what Sill SENDS (`EvenCap`:
    /// every second refresh, every fourth), never the display.
    ///
    /// The one exception keeps the frames even: a stream rate that does not divide the screens' (30 and 60 divide both 60 and
    /// 120; a limit of 80 does not divide 120, nor 60 an iPad's external display at 100 or 75 Hz) gets the highest rate under
    /// it that it does (`evenRate`).
    ///
    /// So an 80 fps device alone has the display at 80 as well and every frame it draws is sent. Noah, 2026-12-27, of 90 then (80 since that
    /// morning: no iPhone's screen has a 90), offered 120 with three of every four frames sent: "I would prefer that we lower the virtual desktop to 90 Hertz and send all the frames that will send
    /// out, because 3 of every 4 frames is inconsistent." Held by a limit of 80 it never goes over it either.
    ///
    /// With several devices the display runs at the highest rate any of them asks (`asked`), and each is sent its own from that (`DevicePace`).
    /// Noah, 2026-12-27: "With both connected, the display stays at 120 and the 90 device is set at 90. With only a 90 device, the display is 90.
    /// … Basically, you can get 90 frames out of 120, but you can't get 120 out of 90. So render at 120 and only set 90 to 90 and send the full 120
    /// to 120."
    ///
    /// `has`: the rate the display that exists was last asked for. One that shows the highest rate asked is not raised for a slower one: at 80 and
    /// asked 60 (Low Power Mode) it goes to 60, not to 120 with every second frame sent; at 60 for an iPad mini it stays there beside an iPhone that
    /// asks 60 too. At 120 and asked 60 or 30 it stays at 120, evenly, as since 2026-12-23.
    static func rate(screens: [Int?], asked: Int?, limit: Int, has: Int? = nil) -> Int {
        // A limit under 60 holds what is sent alone: 30 for an iPad mini under a limit of 40 is every second refresh of its 60, never a display at 40.
        let limit = max(24, limit), sent = min(limit, max(24, asked ?? limit)), most = evenRate(limit < 60 ? sent : limit, upTo: fastest(screens))
        guard let has, has < most, has >= sent else { return evenRate(sent, upTo: most) }
        return evenRate(sent, upTo: has)
    }

    /// The rate a Mac with no screen has its one display made at: as `rate`, but never held under the screens' by a slower device that came first,
    /// since that display is only ever raised (`raisesHeadlessRate`) and its apps may keep the rate it was made at.
    static func headlessRate(screens: [Int?], asked: Int?, limit: Int) -> Int {
        evenRate(min(max(24, limit), max(24, asked ?? 60)), upTo: fastest(screens))
    }

    /// The highest refresh rate, `most` at most, that a stream of `stream` frames a second divides, so that its frames are a
    /// whole number of refreshes apart: 120 for 24, 30, 40, 60 and 120, so a device at 40 alone has every third refresh of 120; 80 for 80; 100 for 50 and 100; 75 for 75; `most` for a faster one.
    static func evenRate(_ stream: Int, upTo most: Int) -> Int {
        stream >= most ? most : most / max(1, stream) * max(1, stream)
    }

    /// Whether a Mac with no screen's display (Sill's, `refreshHz` now) goes up to the rate the stream wants (#561, by
    /// mrkinglollipop). It is made once, at the rate of the device that asked first (a 60 Hz iPhone, a ProMotion iPad away
    /// from home or in Low Power Mode, a Mac whose Frame Rate was 30), and kept between connections. Since 2026-12-23 it is
    /// made at the fastest screen's own rate (`rate`), so this is left for a 120 Hz device that comes to one made for a 60 Hz one,
    /// one macOS brought up slower, or one that was the Virtual Desktop at a rate the person chose; an app already on it may
    /// keep drawing at the old rate, but it is the Mac's only display and cannot be made again. Up alone: a change stops the
    /// picture for a moment, and one lowered would have to be raised for the next 120 Hz device, its apps left slow. Never while its rate is not
    /// known, nor to the rate it would not take (`refused`).
    static func raisesHeadlessRate(_ refreshHz: Double?, wantedFPS: Int, refused: Int? = nil) -> Bool {
        guard let refreshHz, refreshHz > 0 else { return false }
        return wantedFPS > Int(refreshHz.rounded()) && wantedFPS != refused
    }

    /// Its line once done, `now` the rate it is at: "Headless display: 120 Hz now (was 60 Hz), in place in 318 ms:
    /// 1218×800 pt @2×.", or "Headless display: did not take 120 Hz in place (applySettings: answered NO, after 2 ms); it
    /// stays at 60 Hz until a device connects again.". Nil for anything else.
    static func headlessRateLine(_ machine: RateInPlace, outcome: RateInPlace.Action, now: Int) -> String? {
        switch outcome {
        case .done(let ms):
            return "Headless display: \(machine.to) Hz now (was \(machine.from) Hz), in place in \(ms) ms: "
                + "\(machine.size.widthPt)×\(machine.size.heightPt) pt @\(machine.size.scale)×."
        case .remake(let f, let ms):
            return "Headless display: did not take \(machine.to) Hz in place (\(InPlace.failureWords(f)), after \(ms) ms); "
                + "it stays at \(now) Hz until a device connects again."
        case .apply, .wait:
            return nil
        }
    }

    /// Whose viewport sizes the display: the device that asked for the Desktop (`asker`) when it has sent one, else the
    /// device whose viewport came last (`newest`) when it has, else none (`fallback`).
    static func matched<ID: Hashable>(asker: ID?, newest: ID?, sent: Set<ID>) -> ID? {
        if let asker, sent.contains(asker) { return asker }
        if let newest, sent.contains(newest) { return newest }
        return nil
    }

    /// The refresh rate the Desktop's stream rate is held to (DesktopDisplays.rate): the shown stop's when it reports
    /// one, else, while the Desktop is on Sill's own display (`onSills`; no stop: a Mac with no working screen), that
    /// display's (`sills`), so a 120 Hz device beside the 60 Hz one it was made for streams at 60, at the 60 fps bitrate,
    /// since its capture gives no more (the assessment of 2026-11-18, defect 4); else none.
    static func refreshHeld(stop: Double?, sills: Double?, onSills: Bool) -> Double? {
        stop ?? (onSills ? sills : nil)
    }

    /// The line a made display prints: the mode it came up at (`came`: its points and scale as CoreGraphics reads them,
    /// and its rate), never only the one asked for (`asked`, said too when it differs: a display macOS kept at 1x read
    /// "@2×" in #200's line, defect 6), its ID (nil: a test host's display, said and never made), and whose screen it is
    /// (`device`: nil for none known, `fallback`).
    static func createdLine(came: Size, asked: Size, hz: Int, id: UInt32?, device: String?) -> String {
        let mode = "\(came.widthPt)×\(came.heightPt) pt @\(came.scale)× at \(hz) Hz"
        let askedWords = came == asked ? "" : " (asked \(asked.widthPt)×\(asked.heightPt) @\(asked.scale)×)"
        let what = id.map { "id \($0)" } ?? "TEST ONLY: none made, SILL_TEST_HEADLESS"
        let whose = device.map { "for \($0), its screen" } ?? "at \(fallback.widthPt)×\(fallback.heightPt): no device's screen known yet"
        return "Headless display: created \(mode)\(askedWords) (\(what)) \(whose)."
    }

    // MARK: The person's choice (Noah, 2026-11-18: "allow the user to select resolution"; the plan's §4 choices)

    /// The Virtual Desktop's size as the person chooses it (HostConfig.virtualDesktopSize: Sill for Mac's Settings ›
    /// Displays, the CLI's --virtual-desktop=…; a device's pickers are phase 3's): This device (`deviceChoice`, the
    /// default: `device(space:)`, and it follows the device), the main display's mode (`mainChoice`: `main`), or one
    /// of `offered` by its id ("1920x1080@2"). None but This device follows a device.
    package enum Choice: Equatable {
        case device
        case main
        case fixed(Size)
    }

    package static let deviceChoice = "device"
    package static let mainChoice = "main"

    /// The sizes offered after This device and Same as main display, from the plan's list (§4, the 11-12 plan's §3) held
    /// to Sill's own bounds: at Retina, 1440 × 900 to 2560 × 1440 ("5K"), no side under 800 points; at 1x, 1920 × 1080,
    /// 2560 × 1440 and 3440 × 1440. The 6K and 8K entries and 1280 × 720 wait for phase 3's self test of each size.
    package static let offered: [Size] = [
        Size(widthPt: 1440, heightPt: 900, scale: 2), Size(widthPt: 1512, heightPt: 982, scale: 2),
        Size(widthPt: 1728, heightPt: 1117, scale: 2), Size(widthPt: 1920, heightPt: 1080, scale: 2),
        Size(widthPt: 1920, heightPt: 1200, scale: 2), Size(widthPt: 2560, heightPt: 1440, scale: 2),
        Size(widthPt: 1920, heightPt: 1080, scale: 1), Size(widthPt: 2560, heightPt: 1440, scale: 1),
        Size(widthPt: 3440, heightPt: 1440, scale: 1),
    ]

    /// A size's id: "1920x1080@2" (VirtualDesktopState.size's form).
    package static func id(_ s: Size) -> String { "\(s.widthPt)x\(s.heightPt)@\(s.scale)" }

    /// Every id the person may choose, in the pickers' order.
    package static var choiceIDs: [String] { [deviceChoice, mainChoice] + offered.map(id) }

    /// The choice an id names: This device, the main display, one of `offered`, or a size the person typed (`custom`, part
    /// B of 2026-11-25); nil for anything else (HostConfig.validated takes This device then, as a Sill for Mac before custom
    /// sizes does with one: its `choice` knew only the offered ids).
    package static func choice(_ id: String) -> Choice? {
        if id == deviceChoice { return .device }
        if id == mainChoice { return .main }
        if let o = offered.first(where: { Self.id($0) == id }) { return .fixed(o) }
        return custom(id).map { .fixed($0) }
    }

    /// A size typed in pixels, as its id ("2752x2064@2": points and scale, the offered sizes' form) when it can be a
    /// display: each side `customSides` pixels, and at 2x (Retina) at least `customRetinaLong` pixels one way and
    /// `customRetinaShort` the other; the id written as `id` writes it (no sign, no leading zero); nil otherwise. Whether a
    /// device takes it is the budget's question (VirtualDesktopBudget), never the saved value's: a size over a device's
    /// budget is streamed to it scaled.
    package static func custom(_ id: String) -> Size? {
        let at = id.split(separator: "@", omittingEmptySubsequences: false)
        guard at.count == 2, let scale = Int(at[1]), scale == 1 || scale == 2, String(scale) == at[1] else { return nil }
        let wh = at[0].split(separator: "x", omittingEmptySubsequences: false)
        guard wh.count == 2, let w = Int(wh[0]), let h = Int(wh[1]), String(w) == wh[0], String(h) == wh[1] else { return nil }
        guard customSides.contains(w * scale), customSides.contains(h * scale) else { return nil }
        if scale == 2, max(w, h) * 2 < customRetinaLong || min(w, h) * 2 < customRetinaShort { return nil }
        return Size(widthPt: w, heightPt: h, scale: scale)
    }

    /// A typed size's pixels a side: 640 (a 1x desktop of 640 points, a Retina one of 320; VirtualDisplay takes 320 × 240
    /// points at least) to 8192 (VirtualDisplay's ceiling: a 2x desktop at most 4096 points).
    package static let customSides: ClosedRange<Int> = 640...8192
    /// A Retina desktop's sides at least, in pixels: twice the least macOS keeps at 2x (`phoneLong` and `phoneShort`, the
    /// line Noah's probes P3 and P4 found on 2026-11-26), 1600 one way and 1080 the other, so a size typed that macOS would
    /// show at standard resolution (P4's 1600 × 448 points among them) is refused with its sentence, never made at 1x.
    /// Before P4: one side of 1600 pixels, from the stage's history alone (754 × 784 came up at 800 × 832 at 1x).
    package static var customRetinaLong: Int { 2 * phoneLong }
    package static var customRetinaShort: Int { 2 * phoneShort }

    /// The refresh rates the picker offers: 0, Automatic (the default: the devices' fastest screen's, `rate`), then 30, 60, 80 and 120 Hz; Custom… takes any of
    /// `customRates`.
    package static let rateChoices = [0, 30, 60, 80, 120]
    /// A rate the person may type: a whole number of 24 (the least Sill streams at, `rate`) to 120 Hz (the most any iPhone
    /// or iPad shows).
    package static let customRates: ClosedRange<Int> = 24...120
    /// Whether `hz` is a rate the person may have chosen: 0 (Automatic) or one of `customRates`.
    package static func rateAllowed(_ hz: Int) -> Bool { hz == 0 || customRates.contains(hz) }

    /// The display's rate for the person's choice `choice` (0, Automatic, and a choice not allowed: `rate(screens:asked:limit:has:)`):
    /// the rate chosen, whatever the Mac's Frame Rate limit (`limit`) and the devices' own rates, which hold what is sent. Where what is sent does not
    /// divide it (80 Hz with a limit of 60, 120 Hz for a device at 80), the highest rate under it that it does, so the frames sent stay even.
    static func rate(choice: Int, screens: [Int?], asked: Int?, limit: Int, has: Int? = nil) -> Int {
        guard choice != 0, customRates.contains(choice) else { return rate(screens: screens, asked: asked, limit: limit, has: has) }
        let limit = max(24, limit)
        return evenRate(min(limit, max(24, asked ?? limit)), upTo: evenRate(limit, upTo: choice))
    }

    /// The rate the Virtual Desktop is MADE at: as `rate`, but at a limit that does not divide the screens' the most it allows, and at a rate the
    /// person chose that one, though the devices may ask for less now (Low Power Mode at 80): the look at the make's end lowers it in place, and as that
    /// is over it goes up in place too, never over the rate it was made at (`rateStep`). `keeps`: a change in place did not work out here, so it is
    /// made at the one wanted now.
    static func makeRate(choice: Int, screens: [Int?], asked: Int?, limit: Int, keeps: Bool) -> Int {
        let now = rate(choice: choice, screens: screens, asked: asked, limit: limit)
        if keeps { return now }
        if choice != 0, customRates.contains(choice) { return evenRate(max(24, limit), upTo: choice) }
        let most = fastest(screens), under = evenRate(max(24, limit), upTo: most)
        return under == most || limit < 60 ? now : under
    }

    /// "Same as main display": the main display's mode as the person set it (`points`, its "looks like" size; `scale`, its
    /// pixels a point, 1 or 2), the 11-12 plan's §2: its scale kept, its pixels held inside 3840 × 2160 turned to its
    /// shape (its points shrinking evenly at its scale, whole points), then, at 2x, as Sill's displays are held (no side
    /// under 800 points, none over 4096). Nil with no size. Its rate is the person's rate choice, as for any size.
    package static func main(points: CGSize, scale: Int) -> Size? {
        guard usable(points) else { return nil }
        let s = scale >= 2 ? 2 : 1
        var w = Double(points.width).rounded(), h = Double(points.height).rounded()
        let box = w >= h ? (wide: 3840.0, high: 2160.0) : (wide: 2160.0, high: 3840.0)
        let fit = min(1, box.wide / (w * Double(s)), box.high / (h * Double(s)))
        if fit < 1 { w = (w * fit + 1e-9).rounded(.down); h = (h * fit + 1e-9).rounded(.down) }   // the box's own edge kept whole
        if s == 2 { return device(space: CGSize(width: w, height: h)) }
        return Size(widthPt: max(1, Int(w)), heightPt: max(1, Int(h)), scale: 1)
    }

    /// The CLI's `--virtual-desktop=VALUE`: a size choice (`device`, `main`, one of `offered` or a size typed, as "WxH@S"),
    /// and a rate after a colon (`:24` to `:120`; none: the device's). Nil for anything else; whether a typed size is
    /// within the budget is the CLI's question (VirtualDesktopBudget.flagRefusal).
    package static func flag(_ value: String) -> (size: String, hz: Int)? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard (1...2).contains(parts.count), choice(parts[0]) != nil else { return nil }
        guard parts.count == 2 else { return (parts[0], 0) }
        guard let hz = Int(parts[1]), String(hz) == parts[1], customRates.contains(hz) else { return nil }
        return (parts[0], hz)
    }

    /// The person's choice in words, for Sill for Mac's pickers and the log: "Match the device", "Same as main display",
    /// "1920 × 1080 (Retina)", "3440 × 1440", and a size typed in its pixels, "Custom: 5504 × 4128 pixels, Retina"; an id
    /// that is none of them reads as This device.
    package static func words(_ id: String) -> String {
        switch choice(id) ?? .device {
        case .device: return "Match the device"
        case .main: return "Same as main display"
        case .fixed(let s) where offered.contains(s): return "\(s.widthPt) × \(s.heightPt)" + (s.scale == 2 ? " (Retina)" : "")
        case .fixed(let s): return "Custom: \(s.widthPt * s.scale) × \(s.heightPt * s.scale) pixels" + (s.scale == 2 ? ", Retina" : "")
        }
    }

    /// A rate choice in words: "Automatic", "30 Hz", "60 Hz", "120 Hz", "80 Hz"; one not allowed reads as Automatic. Until
    /// 2026-12-23 Automatic was "Match the device", which the display no longer does (`rate`): the stream does.
    package static func rateWords(_ hz: Int) -> String { hz == 0 || !customRates.contains(hz) ? "Automatic" : "\(hz) Hz" }

    // MARK: Following the device (phase 2b, docs/virtual-desktop-plan.md §5 as revised 2026-11-18; probes P2, P2b, P2c)

    /// How the Virtual Desktop follows its matched device's room (a turn, the Duo's fold, a Stage Manager window resized,
    /// Full Screen's Room choice changed), or another device's once that one is the matched device (plan §5: the one that
    /// stepped onto it or switched it on). Decided by Noah's probes of 2026-11-23 on his Mac (macOS 27.2.1;
    /// Scripts/display-modes-probe, docs/steps/2026-11-18-virtual-desktop-2b.md's fourth part):
    /// - a mode listed beside another, when the display is made or later, is not usable for the desktop, and a CoreGraphics
    ///   switch to it fails (complete 1001; P2 step 1, P2b steps 0 and f): there is no way by the modes listed at creation;
    /// - `applySettings:` with the new size ALONE on the live display takes a size of the display's own orientation at 2x
    ///   in about 300 ms, the same display ID (P2b step e: 1496×800 to 1218×800 and back), and a turn in two steps: the
    ///   turned pixels at 1x, then, once macOS lists the turn at 2x usable (at once), a CoreGraphics switch to it: 650 to
    ///   706 ms in all, the same ID; back to the room by `applySettings:` with it alone, at 2x, in about 320 ms (P2c steps
    ///   1 and 4, the latter on a display made with the room alone);
    /// - on a display made upright (P3 and P4, 2026-11-26: 589×1189 in a 4096-pixel backing), a size lying down lands at 2x
    ///   in one step too (1101×589 in 324 ms), but one whose pixels fit 1920×1080 lands at 1x first and takes the switch
    ///   (866×540, 664 ms), and a size under the line macOS keeps at 2x (`phoneShort`) lands at 1x and its 2x mode is never
    ///   listed usable (1077×448): back to the size it had, at 2x;
    /// - a size beyond the backing the display was made with is never taken (P2 step 3, P2b step e).
    enum FollowWay: Equatable, CaseIterable {
        /// Not at all: the size waits for the next time the display is made (the plan's "else, in 2b"; this branch's
        /// way until the probes).
        case nextMake
        /// In place: `applySettings:` with the new size alone, and a CoreGraphics switch to its 2x mode when macOS lands it
        /// at 1x (`InPlace`), inside the backing it was made with (`backing`); a step refused or late falls back to the size
        /// it had, at 2x, and the next make.
        case newModes
        /// Removed and made again at the new size, its windows kept by DesktopWindowLedger (phase 3's way); never the
        /// headless display, the Mac's only screen (plan §2: no display to fall back to).
        case remake
    }

    /// The probes' verdict (P2b and P2c, 2026-11-23): in place.
    static let followWay: FollowWay = .newModes

    /// The display's backing in pixels each way: the descriptor's maximum (VirtualDisplay's `backing`), fixed when it is
    /// made. A size whose pixels do not fit it is never taken in place (P2's step 3 and P2b's step e: listed, never taken).
    package struct Backing: Equatable {
        package var wide: Int
        package var high: Int
        package init(wide: Int, high: Int) { self.wide = wide; self.high = high }
    }

    /// The backing of a display that follows a device, in pixels a side: 4096, the widest picture every Mac's encoder
    /// takes (#295), so no size it is followed to is wider than the encoder takes. It holds every space any iPhone or iPad
    /// gives in a layout of its own, either way round, at 2x under the 800-point floor (`device(space:)`): the widest, an
    /// iPhone's on its side with its controls showing, 734 × 296 points on an iPhone 12 to 14 and 16e, is 1984 × 800, 3968
    /// pixels (an iPhone 15 Pro's 718 × 299 is 1921 × 800; held upright with Full Screen, 393 × 793 is 800 × 1614, 3228
    /// pixels; an iPad Pro 13-inch's 1376 × 1032 is 2752). Only a window much wider (or taller) than any screen, a shape
    /// past 2.56 : 1 (2048 × 800 points), as Stage Manager or Split View can make on an iPad, does not fit: it waits for
    /// the next make. A square of it is 64 MiB at 4 bytes a pixel if macOS keeps it whole (not measured); the stage's own
    /// display is made larger than that for every window an iPad mini streams (its envelope, 2234 points square at 2x for
    /// a 1117-point panel, is its mode, not only its backing). Run 4's backing, a square of the longest size among the
    /// devices connected when it was made, at least 3072, left an iPhone held upright beyond an iPad's display (3228 px):
    /// Noah's first try, 2026-11-24.
    static let backingCap = 4096

    /// The backing a display made at `made` gets: its own pixels; and, when it follows a device (This device: `follows`),
    /// a square of `backingCap` pixels, never less than its own pixels each way, so the device it is made for, and any
    /// device that takes it over later, connected when it was made or not, is followed in place either way round. A
    /// person's chosen size or the main display's never follows, so it is made as every display Sill made: its own pixels.
    static func backing(made: Size, follows: Bool) -> Backing {
        let own = Backing(wide: made.widthPt * made.scale, high: made.heightPt * made.scale)
        guard follows else { return own }
        return Backing(wide: max(own.wide, backingCap), high: max(own.high, backingCap))
    }

    /// Whether `size`'s pixels fit `backing` (a turn landing at 1x first takes the same pixels: P2c).
    static func fits(_ size: Size, _ backing: Backing) -> Bool {
        size.widthPt * size.scale <= backing.wide && size.heightPt * size.scale <= backing.high
    }

    /// What one follow does.
    enum FollowStep: Equatable {
        /// The display is that size already.
        case nothing
        /// The Mac is locked: nothing changes the displays at a locked screen (plan §2 and §10); asked again at the unlock.
        case later
        /// The live display takes it (`InPlace`).
        case inPlace
        /// Its pixels do not fit the backing it was made with: the next one made has it.
        case beyondBacking
        /// Removed and made again at the new size, its windows kept (DesktopWindowLedger; phase 3).
        case remake
        /// Left as it is: the next one made has the new size.
        case nextMake
    }

    /// How the display at `display`, whose backing is `backing`, follows the size `to` in the way `way`: nothing locked;
    /// in place inside the backing, for every device (its panel is its space, rule A: a device before phase 2b, 0.6.2
    /// among them, sends it too); the headless display (the Mac's only screen) never removed and made again.
    static func followStep(to: Size, display: Size, backing: Backing, way: FollowWay, headless: Bool, locked: Bool) -> FollowStep {
        if to == display { return .nothing }
        if locked { return .later }
        switch way {
        case .nextMake: return .nextMake
        case .newModes:
            return fits(to, backing) ? .inPlace : .beyondBacking
        case .remake: return headless ? .nextMake : .remake
        }
    }

    /// What changed the space of the device it is for (rule A's timing), read from that device's viewport before and this
    /// one (`cause`), or from who shows it: a tap is taken at once, a turn of the hand once it has kept still (`settle`).
    enum Cause: Equatable {
        /// Its room the same, its panel not: its controls went (Full Screen on: the panel is the room now; `hidden` true)
        /// or came back (false), or neither (nil: the Duo's pane open flat, at its picture's shape, changed with it). A
        /// tap: the device has let it settle already (it sends a viewport 0.25 s after its panel's last change).
        case controls(hidden: Bool?)
        /// Its room changed: it turned (`turned`: from upright to sideways or back, its shorter side the same), its window
        /// was resized or folded.
        case room(turned: Bool)
        /// A device that sends no room (a build before 0.7, which sends its panel alone): a tap or a turn, not known.
        case unknown
        /// Another device is the one it is for now: it stepped onto it, or the one it was for left and its Desktop came
        /// back to it (plan §5's matched device).
        case device
        /// The one it is for shows it again (back from a window or another stop): the space it has now, which may still
        /// change as what streams changed its arrangement (an iPhone's Larger Picture).
        case shown

        /// How long the space must keep a new size before it is taken: none for a tap or another device, `Follow.settle`
        /// for a turn of the hand, a device that cannot tell, or the Desktop shown again.
        var settle: Double {
            switch self {
            case .controls, .device: return 0
            case .room, .unknown, .shown: return Follow.settle
            }
        }
    }

    /// The cause of a change of a device's space: its room before (`roomBefore`; nil: none) and now (`room`), its panel
    /// before (nil: none) and now; each side compared within a point (a device's sides can be fractions).
    static func cause(roomBefore: CGSize?, room: CGSize?, panelBefore: CGSize?, panel: CGSize) -> Cause {
        guard let room, let roomBefore else { return .unknown }
        guard same(room, roomBefore) else {
            // A turn: wide became tall or tall wide, its shorter side the same (an iPhone's Dynamic Island moves from the
            // top to the side, so its longer side changes); a fold or a resized window changes a side of its own.
            let flipped = (room.width > room.height) != (roomBefore.width > roomBefore.height)
            return .room(turned: flipped && abs(min(room.width, room.height) - min(roomBefore.width, roomBefore.height)) <= 1)
        }
        let hidden = same(panel, room)
        guard let panelBefore, same(panelBefore, room) != hidden else { return .controls(hidden: nil) }
        return .controls(hidden: hidden)
    }

    /// Two sizes the same within a point a side.
    static func same(_ a: CGSize, _ b: CGSize) -> Bool { abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1 }

    /// The space of the device it is for over time, and when the display takes it (plan §5, rule A's timing): once the
    /// space has kept a new size for its cause's settle (none for a tap, `settle` for a turn of the hand), never while a
    /// follow is under way (`started`), and never sooner than `spacing` after the display's make or its last follow's end;
    /// a space back at the size the display has or is going to changes nothing, and the newest size wins, with its own
    /// cause. A size here is `device(space:)`'s, so a change too small to change the display is none. The coordinator
    /// feeds it only while the Virtual Desktop shows (the phone's arrangement and the Duo's pane follow a window's shape
    /// meanwhile). Times are seconds on one clock.
    struct Follow: Equatable {
        /// A turn of the hand: the plan's settle.
        static let settle: Double = 1
        /// From the make or a follow's end to the next follow: each is one or two calls of about 0.3 s that hold the main
        /// actor, and a restart of the Desktop's stream; so a run of taps follows about once a second, the newest last.
        static let spacing: Double = 1

        /// The size the display was made at, or last took (or left for its next make).
        private(set) var taken: Size
        /// A follow under way, to this size (`started`), until it is done or fell back (`took`).
        private(set) var going: Size?
        /// A size the space has had since `since`, not yet taken, and its cause.
        private(set) var pending: Size?
        private(set) var cause: Cause = .unknown
        private(set) var since: Double = 0
        /// The display's make or its last follow's end.
        private(set) var lastChange: Double

        init(made size: Size, at now: Double) {
            taken = size
            lastChange = now
        }

        /// The space of the device it is for at `now`, as a display size, and what changed it.
        mutating func saw(_ size: Size, cause c: Cause, at now: Double) {
            if size == (going ?? taken) { pending = nil; return }
            if size != pending { pending = size; cause = c; since = now }
        }

        enum Due: Equatable { case nothing, wait(until: Double), follow(Size, Cause) }

        /// Whether a follow is due at `now`: the size to follow to and why, or when to look again.
        func due(now: Double) -> Due {
            guard going == nil, let pending else { return .nothing }
            let ready = max(since + cause.settle, lastChange + Self.spacing)
            return now >= ready ? .follow(pending, cause) : .wait(until: ready)
        }

        /// A follow in place to `size` begins: a space that comes back to the size the display has meanwhile is pending.
        mutating func started(_ size: Size) {
            going = size
            if pending == size { pending = nil }
        }

        /// The follow to `size` ended at `now`, done or fallen back (or left for the next make: `FollowStep.nextMake`); a
        /// newer size the space has meanwhile stays pending.
        mutating func took(_ size: Size, at now: Double) {
            taken = size
            going = nil
            if pending == size { pending = nil }
            lastChange = now
        }
    }

    /// One follow in place, step by step: P2b's and P2c's way as a machine the coordinator drives (a Mac's display through
    /// VirtualDisplay; a test host's said one through `TestDisplay`). Each call takes what the display reads now (its
    /// points and scale, as CoreGraphics has them; nil while it reads none) and says what to do next:
    /// 1. `applySettings:` with the size alone (`apply`);
    /// 2. the display changes: at the size at 2x, done (a size of its own orientation); at the size's pixels at 1x (a
    ///    turn), wait until macOS lists the size at 2x usable for the desktop, then switch to it with CoreGraphics
    ///    (`switchTo`), and wait until it reads the size at 2x;
    /// 3. a step refused (applySettings: NO, the switch's complete not 0, the 2x mode never listed), late (`landWait`,
    ///    `listWait`, `switchWait`) or landing elsewhere: the same two steps back to `from`, unless it reads `from` at 2x
    ///    already (`fellBack`: the size waits for the next make, the letterbox as before);
    /// 4. the way back refused or late too: `remove` (the display goes, and the next step makes it again): a display is
    ///    never left at 1x, nor at a size Sill did not ask for.
    /// Times are seconds on one clock; `ms` counts from `started`.
    struct InPlace: Equatable {
        /// How long each step may take (on macOS 27.2.1: 0.31 to 0.37 s from applySettings:'s call to the display's change,
        /// the 2x mode listed as it lands, 0.33 s from the switch to 2x; P2b and P2c), about five times that.
        static let landWait = 2.0       // after applySettings: answered, for the display to change
        static let listWait = 1.0       // after a 1x landing, for macOS to list the 2x mode usable
        static let switchWait = 1.5     // after the switch answered, for the display at 2x

        let from: Size
        let to: Size
        let started: Double
        /// The size asked for now: `to`, then `from` on the way back.
        private(set) var goal: Size
        private(set) var phase: Phase = .apply
        private(set) var deadline: Double = .infinity
        /// What the display read when the step's `applySettings:` was sent.
        private(set) var before: Size?
        /// Why it fell back, once it does.
        private(set) var failure: Failure?
        /// What it did, in words, for the log's detail line (`traceLine`).
        private(set) var trace: [String] = []

        enum Phase: Equatable { case apply, land, listing, switchAsked, switching, ended }

        enum Failure: Equatable {
            /// applySettings: answered NO (or the call threw).
            case refused
            /// The display never changed.
            case late
            /// It changed to a size other than the one asked for, or its pixels at 1x (nil: CoreGraphics read none).
            case elsewhere(Size?)
            /// Its 2x mode was never listed usable for the desktop.
            case notListed
            /// CoreGraphics refused the switch (P2b's steps 0 and f: complete 1001).
            case switchRefused(Int32)
            /// The switch answered, and the display never reached 2x.
            case switchLate
            /// A rate alone (`RateInPlace`): the display took it, and the apps open on it go on at another, this one (nil: not read).
            case appsKeep(Int?)
        }

        enum Action: Equatable {
            /// applySettings: with this size alone.
            case apply(Size)
            /// A CoreGraphics switch to this size at 2x, as macOS lists it usable for the desktop.
            case switchTo(Size)
            /// Look again a moment later.
            case wait
            /// At `to`, at 2x.
            case done(ms: Int)
            /// Back at `from`, at 2x: the size waits for the next make.
            case fellBack(Failure, ms: Int)
            /// Neither: the display goes.
            case remove(Failure)
        }

        init(from: Size, to: Size, at now: Double) {
            self.from = from
            self.to = to
            started = now
            goal = to
            before = from
        }

        /// The first action: `to` alone.
        var first: Action { .apply(to) }

        /// The goal's pixels at 1x, where macOS lands a turn first (P2c: 800×1218 lands at 1600×2436 @1×).
        var goalAtOneX: Size { Size(widthPt: goal.widthPt * goal.scale, heightPt: goal.heightPt * goal.scale, scale: 1) }

        /// applySettings: answered (`answered`: YES; false for NO or a throw); the display reads `reading` now. Only after
        /// an `apply`: anything else waits (nothing more after the end).
        mutating func applied(_ answered: Bool, reading: Size?, at now: Double) -> Action {
            guard phase == .apply else { return .wait }
            trace.append("applySettings: with \(Self.words(goal)) alone answered \(answered ? "YES" : "NO") at +\(ms(now)) ms")
            guard answered else { return fail(.refused, reading: reading, at: now) }
            phase = .land
            deadline = now + Self.landWait
            return saw(reading, listed: false, at: now)
        }

        /// The display reads `reading` now; `listed`: macOS lists the goal at 2x usable for the desktop (asked only while
        /// it reads the goal's pixels at 1x).
        mutating func saw(_ reading: Size?, listed: Bool, at now: Double) -> Action {
            switch phase {
            case .apply, .switchAsked, .ended:
                return .wait
            case .land:
                if reading == goal { return reached(at: now) }
                if reading == goalAtOneX {
                    trace.append("at \(Self.words(goalAtOneX)) at +\(ms(now)) ms")
                    phase = .listing
                    deadline = now + Self.listWait
                    return listed ? switchNow(at: now) : .wait
                }
                if reading == nil || reading == before { return now >= deadline ? fail(.late, reading: reading, at: now) : .wait }
                return fail(.elsewhere(reading), reading: reading, at: now)
            case .listing:
                if reading == goal { return reached(at: now) }
                if reading != goalAtOneX, reading != nil { return fail(.elsewhere(reading), reading: reading, at: now) }
                if listed { return switchNow(at: now) }
                return now >= deadline ? fail(.notListed, reading: reading, at: now) : .wait
            case .switching:
                if reading == goal { return reached(at: now) }
                return now >= deadline ? fail(.switchLate, reading: reading, at: now) : .wait
            }
        }

        /// The switch answered: CoreGraphics' complete code (0: success), or nil when the 2x mode was not found listed and
        /// nothing was asked; the display reads `reading` now.
        mutating func switched(_ complete: Int32?, reading: Size?, at now: Double) -> Action {
            guard phase == .switchAsked else { return .wait }
            guard let complete else { return fail(.notListed, reading: reading, at: now) }
            trace.append("switch to \(Self.words(goal)) @2×: complete \(complete) at +\(ms(now)) ms")
            guard complete == 0 else { return fail(.switchRefused(complete), reading: reading, at: now) }
            phase = .switching
            deadline = now + Self.switchWait
            return saw(reading, listed: true, at: now)
        }

        private mutating func switchNow(at now: Double) -> Action {
            trace.append("\(Self.words(goal)) @2× listed usable at +\(ms(now)) ms")
            phase = .switchAsked
            return .switchTo(goal)
        }

        private mutating func reached(at now: Double) -> Action {
            phase = .ended
            trace.append("at \(Self.words(goal)) @2× at +\(ms(now)) ms")
            if goal == to { return .done(ms: ms(now)) }
            return .fellBack(failure ?? .late, ms: ms(now))
        }

        /// A step refused, late or elsewhere: on the way to `to`, back to `from` (nothing to do when it reads `from` at 2x
        /// already); on the way back, the display goes.
        private mutating func fail(_ why: Failure, reading: Size?, at now: Double) -> Action {
            trace.append("\(Self.failureWords(why)) at +\(ms(now)) ms" + (why == .late ? ", at " + (reading.map(Self.words) ?? "no mode macOS reads") : ""))
            guard goal == to else {
                phase = .ended
                return .remove(failure ?? why)
            }
            failure = why
            if reading == from {
                phase = .ended
                return .fellBack(why, ms: ms(now))
            }
            goal = from
            phase = .apply
            before = reading
            deadline = .infinity
            return .apply(from)
        }

        func ms(_ now: Double) -> Int { Int(((now - started) * 1000).rounded()) }

        static func words(_ s: Size) -> String { "\(s.widthPt)×\(s.heightPt)" + (s.scale == 1 ? " @1×" : "") }

        /// A failure in words: "macOS refused the switch to it (complete 1001)".
        static func failureWords(_ f: Failure) -> String {
            switch f {
            case .refused: return "applySettings: answered NO"
            case .late: return "the display did not change in time"
            case .elsewhere(let s): return "the display went to " + (s.map(words) ?? "no mode") + " instead"
            case .notListed: return "macOS did not list its 2x mode as usable"
            case .switchRefused(let code): return "macOS refused the switch to its 2x mode (complete \(code))"
            case .switchLate: return "the switch did not land in time"
            case .appsKeep(let hz): return hz.map { "the apps open on it would go on drawing at \($0) Hz" } ?? "what the apps open on it draw at could not be read"
            }
        }

        /// The detail line a follow in place prints before its outcome: "Virtual Desktop: in place: applySettings: with
        /// 800×1218 alone answered YES at +285 ms; at 1600×2436 @1× at +318 ms; …". `said`: a test host's, nothing made.
        func traceLine(said: Bool) -> String {
            "Virtual Desktop: in place" + (said ? " (TEST ONLY: said, the display as the probes measured it)" : "") + ": "
                + trace.joined(separator: "; ") + "."
        }
    }

    /// The follow's line once it is decided or done: in place ("Virtual Desktop: iPad mini turned; followed in place in 650
    /// ms: 800×1218 pt @2× at 60 Hz."), fallen back ("…; not followed in place: macOS refused the switch to its 2x mode
    /// (complete 1001); back at 1218×800 pt @2× in 980 ms; the next one is made at 800×1218 pt."), removed (the way back
    /// failed too: made again at the size by the Desktop that still shows its stop), beyond the backing, at the next make
    /// (no way in place), made again (phase 3); nil when nothing is done. `display` names whose (the headless display's:
    /// "Headless display"); `device` the device it is for now; `why` its words: "turned", "hid its controls", "showed its
    /// controls", "'s picture changed size" (a fold, a resized window, a device that cannot tell), "shows it now",
    /// "shows it again"; an iPhone's desktop followed to its own pixels ends ", pixel for pixel." (`pixelForPixel`).
    static func followLine(_ display: String = "Virtual Desktop", device: String, why: Cause, from: Size, to: Size,
                           step: FollowStep, outcome: InPlace.Action? = nil, hz: Int? = nil, backing: Backing? = nil,
                           pixelForPixel: Bool = false) -> String? {
        let what: String
        switch why {
        case .room(turned: true): what = "\(device) turned"
        case .controls(hidden: true?): what = "\(device) hid its controls"
        case .controls(hidden: false?): what = "\(device) showed its controls"
        case .room(turned: false), .controls(hidden: nil), .unknown: what = "\(device)'s picture changed size"
        case .device: what = "\(device) shows it now"
        case .shown: what = "\(device) shows it again"
        }
        let size = "\(to.widthPt)×\(to.heightPt) pt"
        let next = "the next one is made at \(size)."
        switch step {
        case .nothing, .later: return nil
        case .inPlace:
            switch outcome {
            case .done(let ms)?:
                return "\(display): \(what); followed in place in \(ms) ms: \(size) @\(to.scale)×" + (hz.map { " at \($0) Hz" } ?? "")
                    + (pixelForPixel ? ", pixel for pixel." : ".")
            case .fellBack(let f, let ms)?:
                return "\(display): \(what); not followed in place: \(InPlace.failureWords(f)); back at \(from.widthPt)×\(from.heightPt) pt "
                    + "@\(from.scale)× in \(ms) ms; \(next)"
            case .remove(let f)?:
                return "\(display): \(what); not followed in place: \(InPlace.failureWords(f)), and it did not come back to "
                    + "\(from.widthPt)×\(from.heightPt) pt @\(from.scale)×; removed it: \(next)"
            default:
                return nil
            }
        case .beyondBacking:
            let b = backing.map { " (\($0.wide)×\($0.high) px)" } ?? ""
            return "\(display): \(what); \(size) @\(to.scale)× is beyond the backing it was made with\(b); \(next)"
        case .remake: return "\(display): \(what); made again at \(size)."
        case .nextMake: return "\(display): \(what); \(next)"
        }
    }

    // MARK: Following the rate (Noah, 2026-12-20)

    // Noah, 2026-12-20, on his iPhone Duo: the Virtual Desktop made at 30 fps stayed at 30 once he chose 120, until it was
    // removed and made again. Its refresh rate was fixed at its make, and the Desktop's capture is held to it
    // (`refreshHeld`). Now the rate it should have is looked at whenever what decides it changes (the Frame Rate limit from
    // the Mac or a device, the person's rate choice, the device it is for or that device's own rate), shown or not.
    //
    // Since 2026-12-23 that rate is the fastest screen's among the connected devices, whatever they ask and the limit is
    // (`rate`), so what changes it is a device with a faster screen that comes (made again), that one gone (lowered, once it
    // has been away as long as the display itself waits: `ScreensLeft`), and the person's own choice of a Refresh Rate. A lower one the live display
    // takes in place: `applySettings:` with the size it has alone at the new rate, as a size is followed in place, the same
    // display and its windows where they are. One higher than the display was MADE at never: apps on it go on drawing at the rate it was
    // made with (Noah's report of 2026-12-22, reproduced: made at 30, raised to 120, a page went on at 30), so it is removed and made again
    // at the rate, its windows out and back (DesktopWindowLedger), as is one that will not take a rate.
    //
    // Since 2026-12-27 a rate up to the one it was made at is taken in place too (80 to 60 as Low Power Mode comes on, back to 80 as it goes). Whether
    // the apps open on it follow is not known from any measurement, up or down, so each change asks: a display link of Sill's own on that display,
    // running since before the change, stands for an open app's (`appsRate`; #712 asks the same way what apps are told of Color). Told right, or a
    // rate the new one divides (`evenOn`: 120 on 60 Hz draws every second time for nothing, evenly): done. Told anything else: made again, and from then
    // on (`keeps`) every change to a rate the one it was made at is no multiple of goes that way at once.

    /// How many ticks of a display link say its rate, and how old the last may be, in seconds.
    static let rateTicks = 7, rateFresh = 0.25
    /// How long an open app may take to be told the display's new rate, from its landing: the ticks for it at 24 Hz and as much again.
    static let tellWait = 0.6

    /// The rate a display link runs at, by its last ticks' own times (`times`, seconds, oldest first): one over the middle of the gaps between them, so
    /// that a tick missed while the main thread was busy changes nothing. Nil for fewer than `rateTicks`, or none since `rateFresh`.
    static func appsRate(_ times: [Double], now: Double) -> Double? {
        let last = times.suffix(rateTicks)
        guard last.count == rateTicks, let newest = last.last, now - newest <= rateFresh else { return nil }
        let gap = zip(last.dropFirst(), last).map { $0 - $1 }.sorted()[(rateTicks - 1) / 2]
        return gap > 0 ? 1 / gap : nil
    }

    /// Whether an app that draws `told` times a second draws evenly, and often enough, on a display at `hz`: once a refresh, or twice, or more.
    static func evenOn(_ told: Double, hz: Int) -> Bool {
        let times = told / Double(max(1, hz)), whole = times.rounded()
        return whole >= 1 && abs(times - whole) <= 0.04 * whole
    }

    /// The devices that left a moment ago, or that nobody looks at since then (`DeviceTakes`). They still count against lowering the display that
    /// exists, and the stream on it, so an iPhone put away for a few seconds beside an iPad mini does not have it lowered as it goes and made again
    /// as it is back (about 3 s of the main display). `hold`: as long as the display itself waits for a device (Settings › Displays' Keep it
    /// after no device shows it, 5 or 30 s: VirtualDesktopLife.graceSeconds).
    struct ScreensLeft: Equatable {
        struct Left: Equatable { let hz: Int?; let asks: Int; let at: Double }
        private(set) var left: [Left] = []

        /// A device whose screen is `hz` (nil: not said), which asked for `asks` frames a second, left at `now`; those past `hold` are forgotten.
        mutating func left(_ hz: Int?, asks: Int, at now: Double, hold: Double) {
            left.removeAll { now - $0.at >= hold }
            left.append(Left(hz: hz, asks: asks, at: now))
        }

        /// Those that still count at `now`.
        func counting(at now: Double, hold: Double) -> [Left] { left.filter { now - $0.at < hold } }

        /// When the next of them stops counting, nil for none: the look that may lower the display.
        func next(after now: Double, hold: Double) -> Double? { left.map { $0.at + hold }.filter { $0 > now }.min() }
    }

    /// The rate it should have now: the highest any connected device asks for, kept even (`rate(choice:screens:asked:limit:has:)`), but never lower
    /// than it `has` (the rate it was last asked for) for a device that left a moment ago (`left`, `ScreensLeft`); one gone never raises it. Nil
    /// while no device is connected (`screens` empty) and no rate is chosen: it keeps the rate it has (the last device leaving changes
    /// nothing, and the next one's is taken when it comes).
    static func rateWanted(choice: Int, screens: [Int?], left: [ScreensLeft.Left], asked: Int?, limit: Int, has: Int) -> Int? {
        guard !screens.isEmpty || (choice != 0 && customRates.contains(choice)) else { return nil }
        let now = rate(choice: choice, screens: screens, asked: asked, limit: limit, has: has)
        guard now < has, !left.isEmpty else { return now }
        let held = ([asked ?? 0] + left.map(\.asks)).max()
        return min(has, max(now, rate(choice: choice, screens: screens + left.map(\.hz), asked: held, limit: limit, has: has)))
    }

    /// What a look at the rate does.
    enum RateStep: Equatable {
        /// The display was last asked for that rate (made at it, or followed to it).
        case nothing
        /// The Mac is locked, or a make, a removal or a follow is under way: looked at again at its end (the unlock's look,
        /// each change's own look).
        case later
        /// A rate up to the one it was made at: the live display takes it (`RateInPlace`).
        case inPlace
        /// A higher one, or one its apps are known not to follow: removed and made again at it, so that they draw at it too.
        case remake
    }

    /// The step for the rate `wanted` (`rateWanted`; nil: none known) on a display last asked for `asked` (not the rate it
    /// came up at: a display macOS keeps at another rate is not asked again and again): nothing for none or the same; later
    /// while locked or `busy` (a make, a removal, a follow or a switch under way, or a size follow due while it shows, which
    /// goes first); else in place up to the rate it was `made` at (nil: not known, the one last asked for) and made again for a higher one,
    /// whether a device shows it or not (a display no device shows keeps its windows, and is the one shown again within its wait).
    /// `keeps`: a change in place did not work out this run (macOS refused it, or the apps stayed at the rate the display was made at), so one to a rate
    /// that one is no multiple of is made again at once. `waits`: no device shows it and it stays all the same (Noah, 2026-12-24): a
    /// higher rate, and any its apps would not draw evenly at if they are not told, then waits until one does, since a removal would
    /// move its windows to the Mac's screen, and nothing would make it again.
    static func rateStep(wanted: Int?, asked: Int, made: Int? = nil, keeps: Bool = false, locked: Bool, busy: Bool, waits: Bool = false) -> RateStep {
        guard let wanted, wanted != asked else { return .nothing }
        if locked || busy { return .later }
        let made = made ?? asked, even = evenOn(Double(made), hz: wanted)
        if waits, wanted > asked || !even { return .later }
        return wanted <= max(made, asked) && !(keeps && !even) ? .inPlace : .remake
    }

    /// The rate a size followed in place asks for with it: the rate wanted when it is lower than the one last asked for and divides it, so
    /// that the apps on it draw evenly whether they are told or not; else that one, and the look at the follow's end takes the rate by itself (`rateStep`).
    static func rateWithSize(wanted: Int?, asked: Int) -> Int {
        guard let wanted, wanted < asked, asked % max(1, wanted) == 0 else { return asked }
        return wanted
    }

    /// The line for a display made again for another rate, before the windows moved are added: "Virtual Desktop: 120 Hz from
    /// now on (it was made at 60 Hz, which its apps would keep drawing at); removed it: the next one is made at 120 Hz." `next`: what it is made
    /// at then (`makeRate`), where that is another (60 wanted of a display made at 80, and 120 for a new one).
    static func remadeRateLine(made: Int, to: Int, next: Int? = nil) -> String {
        "Virtual Desktop: \(to) Hz from now on (it was made at \(made) Hz, which its apps would keep drawing at); "
            + "removed it: the next one is made at \(next ?? to) Hz."
    }

    /// One rate change in place, step by step, as `InPlace` changes a size: `applySettings:` with the size the display has
    /// alone, at the new rate (`apply`); done once it reads that size at that rate; refused (applySettings: NO), late (not
    /// at the rate within `InPlace.landWait`) or elsewhere (another size, or no mode): `remake`, the display removed, its
    /// windows first to the main display, and made again at the rate by the Desktop that still shows its stop (or at its
    /// next make), so it is never left at a rate it was not asked for. Times are seconds on one clock; `ms` from `started`.
    ///
    /// `asksApps` (the Virtual Desktop; a Mac with no screen has no other display to go to): at the rate, it waits up to `tellWait` for what an app open
    /// on it is told (`apps`, `appsRate`) to be even on it; told otherwise it is `remake` too. Nothing read at all: a lower rate stands, as before there was
    /// anything to ask, and a higher one does not (an app left at half the rate is what 2026-12-22's report was).
    struct RateInPlace: Equatable {
        let size: Size
        let from: Int
        let to: Int
        let started: Double
        let asksApps: Bool
        /// When it was at the rate, and what the apps on it were told last.
        private(set) var landed: Double?
        private(set) var told: Int?
        private(set) var landing = false
        private(set) var ended = false
        private(set) var deadline: Double = .infinity

        enum Action: Equatable {
            /// applySettings: with this size alone at this rate.
            case apply(Size, hz: Int)
            /// Look again a moment later.
            case wait
            /// At `to`, at its size.
            case done(ms: Int)
            /// Removed and made again at `to`.
            case remake(InPlace.Failure, ms: Int)
        }

        init(size: Size, from: Int, to: Int, asksApps: Bool = false, at now: Double) {
            self.size = size
            self.from = from
            self.to = to
            self.asksApps = asksApps
            started = now
        }

        var first: Action { .apply(size, hz: to) }

        /// applySettings: answered (`answered`: YES; false for NO or a throw); the display reads `reading` at `hz` now.
        mutating func applied(_ answered: Bool, reading: Size?, hz: Int?, apps: Double? = nil, at now: Double) -> Action {
            guard !landing, !ended else { return .wait }
            guard answered else { return end(.refused, at: now) }
            landing = true
            deadline = now + InPlace.landWait
            return saw(reading, hz: hz, apps: apps, at: now)
        }

        /// The display reads `reading` at `hz` now (nil: no mode, or no rate read), and an app open on it draws at `apps` (nil: not read).
        mutating func saw(_ reading: Size?, hz: Int?, apps: Double? = nil, at now: Double) -> Action {
            guard landing, !ended else { return .wait }
            if let reading, reading != size { return end(.elsewhere(reading), at: now) }
            if reading == size, hz == to {
                let since = now - (landed ?? now)
                landed = landed ?? now
                told = apps.map { Int($0.rounded()) }
                if asksApps, !(apps.map { VirtualDesktopSize.evenOn($0, hz: to) } ?? false) {
                    guard since >= VirtualDesktopSize.tellWait else { return .wait }
                    if apps != nil || to > from { return end(.appsKeep(told), at: now) }
                }
                ended = true
                return .done(ms: ms(now))
            }
            return now >= deadline ? end(reading == nil ? .elsewhere(nil) : .late, at: now) : .wait
        }

        private mutating func end(_ why: InPlace.Failure, at now: Double) -> Action {
            ended = true
            return .remake(why, ms: ms(now))
        }

        func ms(_ now: Double) -> Int { Int((1000 * (now - started)).rounded()) }
    }

    /// The rate's line once it is done: "Virtual Desktop: 90 Hz now (was 60 Hz), in place in 398 ms: 1402×850 pt @2×; the apps on it are told 90 Hz."; or
    /// "Virtual Desktop: did not take 120 Hz in place (applySettings: answered NO, after 2 ms); removed it: the next one is
    /// made at 120 Hz." (the windows moved, and a test host's mark, added by the removal). Nil for anything else.
    static func rateLine(_ machine: RateInPlace, outcome: RateInPlace.Action, next: Int? = nil) -> String? {
        switch outcome {
        case .done(let ms):
            let apps = !machine.asksApps ? "" : machine.told.map { "; the apps on it are told \($0) Hz" } ?? "; what the apps on it are told could not be read"
            return "Virtual Desktop: \(machine.to) Hz now (was \(machine.from) Hz), in place in \(ms) ms: "
                + "\(machine.size.widthPt)×\(machine.size.heightPt) pt @\(machine.size.scale)×\(apps)."
        case .remake(let f, let ms):
            return "Virtual Desktop: did not take \(machine.to) Hz in place (\(InPlace.failureWords(f)), after \(ms) ms); "
                + "removed it: the next one is made at \(next ?? machine.to) Hz."
        case .apply, .wait:
            return nil
        }
    }

    // MARK: TEST ONLY: a display as the probes measured one (a test host's said Virtual Desktop, and the check)

    /// TEST ONLY: what SILL_TEST_VD_STEPS makes a test host's display do instead of what the probes measured:
    /// `switchRefused`, every CoreGraphics switch answers complete 1001 and changes nothing (as P2b's steps 0 and f);
    /// `stuck`, once a switch was refused no `applySettings:` lands any more (the way back late: the display goes);
    /// `late`, no `applySettings:` lands at all (the display never changes: it falls back where it is); `shortOneX`, macOS
    /// keeping no size at 2x whose shorter side is under `TestDisplay.shortOneXLeast` (744) points, in place of P4's 540:
    /// a Mac where the line runs elsewhere, which the fall back is for (every iPhone's size is under it; a size not kept
    /// then does what P3 and P4 saw one do, made or followed in place); `rateRefused`, `applySettings:` with the size it
    /// has at another rate answers NO (a Mac that will not change a live display's rate: it is made again at the rate);
    /// `main`, macOS brings it up as the main display, as it had saved these screens (#576, #535), and takes the main place
    /// back when Sill gives it (MainDisplay.TestMac); `mainKept`, the same but macOS takes none back; `mainFollow`, macOS
    /// had saved them at the size a follow in place gives it, and makes it the main display then.
    /// `makeRefused`, no size comes up at all (a Mac that cannot make it: the Desktop stays on the main display);
    /// `madeHz`, a Mac with no screen's display comes up at that rate, not the one asked for (for `raisesHeadlessRate`);
    /// `appsKeep`, the apps open on it go on at the rate it was made at whatever it changes to (else they are told each).
    struct TestKnobs: Equatable {
        var switchRefused = false
        var stuck = false
        var late = false
        var shortOneX = false
        var rateRefused = false
        var main = false
        var mainKept = false
        var mainFollow = false
        var makeRefused = false
        var madeHz: Int?
        /// Another Color in place (VirtualDesktopColor.TestTold): `applySettings:` answers NO; the apps that are open are never
        /// told; or they are told of the plain change.
        var colorRefused = false
        var colorUntold = false
        var colorTold = false
        var appsKeep = false
        init(switchRefused: Bool = false, stuck: Bool = false, late: Bool = false, shortOneX: Bool = false, rateRefused: Bool = false,
             main: Bool = false, mainKept: Bool = false, mainFollow: Bool = false,
             makeRefused: Bool = false, madeHz: Int? = nil, appsKeep: Bool = false) {
            self.switchRefused = switchRefused; self.stuck = stuck; self.late = late; self.shortOneX = shortOneX
            self.rateRefused = rateRefused; self.main = main; self.mainKept = mainKept; self.mainFollow = mainFollow
            self.makeRefused = makeRefused; self.madeHz = madeHz; self.appsKeep = appsKeep
        }
    }

    static let testStepsVariable = "SILL_TEST_VD_STEPS"

    /// TEST ONLY: SILL_TEST_VD_STEPS (`switch-refused`, `stuck`, `late`, `short-1x`, `rate-refused`, `main`, `main-kept`,
    /// `main-follow`, `make-refused`, `color-refused`, `color-untold`, `color-told`, `apps-keep`, `made-30` (any rate of `customRates`), separated by commas) on a test host whose Virtual Desktop is only said (`on`: SILL_TEST_VIRTUAL_DESKTOP
    /// took): its knobs and the line it prints at start; a word it does not know, or the variable without the hook, is a
    /// line and no knob.
    static func testSteps(environment: [String: String], on: Bool) -> (knobs: TestKnobs, line: String?) {
        guard let raw = environment[testStepsVariable], !raw.isEmpty else { return (TestKnobs(), nil) }
        // The hook's variable written out: this file compiles without VirtualDesktopLife.swift too (Tests/checks/away-quality).
        guard on else { return (TestKnobs(), "\(testStepsVariable) ignored: it needs a test host's Virtual Desktop (SILL_TEST_VIRTUAL_DESKTOP=1) or headless display (SILL_TEST_HEADLESS).") }
        var k = TestKnobs()
        var unknown: [String] = []
        for word in raw.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) {
            switch word {
            case "switch-refused": k.switchRefused = true
            case "stuck": k.stuck = true
            case "late": k.late = true
            case "short-1x": k.shortOneX = true
            case "rate-refused": k.rateRefused = true
            case "main": k.main = true
            case "main-kept": k.main = true; k.mainKept = true
            case "main-follow": k.main = true; k.mainFollow = true
            case "make-refused": k.makeRefused = true
            case "color-refused": k.colorRefused = true
            case "color-untold": k.colorUntold = true
            case "color-told": k.colorTold = true
            case "apps-keep": k.appsKeep = true
            case let w where w.hasPrefix("made-") && Int(w.dropFirst(5)).map(customRates.contains) == true: k.madeHz = Int(w.dropFirst(5))
            default: unknown.append(word)
            }
        }
        guard unknown.isEmpty else {
            return (TestKnobs(), "\(testStepsVariable)=\(raw) ignored: it takes switch-refused, stuck, late, short-1x, rate-refused, main, main-kept, main-follow, make-refused, color-refused, color-untold, color-told, apps-keep and made-30 (24 to 120), separated by commas.")
        }
        return (k, "Test Virtual Desktop: its said display's steps: \(raw) (\(testStepsVariable)), not as the probes measured them.")
    }

    /// TEST ONLY: a display of Sill's as Noah's probes measured one (macOS 27.2.1; P2, P2b, P2c of 2026-11-23, P3 and P4 of
    /// 2026-11-26), for a test host's said Virtual Desktop and this policy's check. macOS keeps a size at 2x when its
    /// shorter side is at least `keptShort` (540) points and its longer at least `keptLong` (800) (`keeps`). Made, a size
    /// kept comes up as asked; one not kept as P3 and P4 saw (`madeAt`). `applySettings:` with one size answers YES and,
    /// `lands` (0.32 s) later: a size not kept at its pixels at 1x, its 2x mode never listed usable (P3, P4); a size kept
    /// at 2x, or at its pixels at 1x first with the 2x mode then listed usable (`oneXFirst`: a turn upright on a display
    /// made lying down, P2c; a size whose pixels fit 1920 × 1080, P4); a size beyond the backing never. A CoreGraphics
    /// switch to the listed 2x mode lands `lands` later. A change asked while one is on its way replaces it. Its rate is the
    /// one it was made at until `applySettings:` with the size it has at another (`applyRate`) lands, `lands` later. `knobs`
    /// make a step fail, or move the line (`shortOneX`).
    struct TestDisplay: Equatable {
        static let lands = 0.32

        let made: Size
        let backing: Backing
        /// The steps made to fail (a test may set them once the display is where its test starts).
        var knobs: TestKnobs
        /// What it reads now (once `read` has let what was on its way land); nil: no mode at all (a make P3 saw so).
        private(set) var now: Size?
        /// The 2x mode macOS lists usable after a 1x landing.
        private(set) var listed: Size?
        private var pending: (size: Size, at: Double, lists: Size?)?
        private var refused = false
        /// Its rate now, the one it was made at, and one on its way.
        private(set) var hz: Int
        let madeHz: Int
        private var pendingHz: (hz: Int, at: Double)?

        init(made: Size, backing: Backing, hz: Int = 60, knobs: TestKnobs = TestKnobs()) {
            self.made = made
            self.backing = backing
            self.knobs = knobs
            self.hz = hz
            madeHz = hz
            now = Self.madeAt(made, knobs: knobs)
        }

        /// The line P3 and P4 found (2026-11-26): the least shorter and longer side macOS keeps a display of Sill's at 2x,
        /// in points (VirtualDesktopSize.phoneShort and phoneLong are Sill's, set from it; these are the display's own).
        static let keptShort = 540
        static let keptLong = 800
        /// Under `shortOneX`, the least shorter side kept: P1's least (an iPad mini's 1133 × 744), over every iPhone's.
        static let shortOneXLeast = 744

        /// Whether macOS keeps `size` at 2x: a 1x size always; at 2x, a shorter side of `keptShort` points or more (under
        /// `shortOneX`, `shortOneXLeast`) and a longer of `keptLong` or more. P3 and P4: kept 589 × 1189, 1101 × 589, 1297 ×
        /// 540, 866 × 540, 800 × 540, 800 × 800 and the others of their ladders; not 1229 × 512, 821 × 512, 1077 × 448,
        /// 800 × 499, 499 × 1189, 448 × 1077, 1600 × 448, 754 × 784 nor 565 × 352.
        static func keeps(_ size: Size, knobs: TestKnobs) -> Bool {
            guard size.scale == 2 else { return true }
            return min(size.widthPt, size.heightPt) >= (knobs.shortOneX ? shortOneXLeast : keptShort)
                && max(size.widthPt, size.heightPt) >= keptLong
        }

        /// What a make at `size` comes up at: itself when kept; else as P3 and P4 saw a size made: at its pixels at 1x when
        /// its longer side is over `keptLong` (1077 × 448 at 2154 × 896 @1×, at 120 and 60 Hz), at its points at 1x when it
        /// is `keptLong` (800 × 499 at 800 × 499 @1×, at 120 and 60 Hz), and at no mode at all (nil) under it (565 × 352).
        static func madeAt(_ size: Size, knobs: TestKnobs) -> Size? {
            if knobs.makeRefused { return nil }
            if keeps(size, knobs: knobs) { return size }
            let long = max(size.widthPt, size.heightPt)
            if long < keptLong { return nil }
            return long == keptLong ? Size(widthPt: size.widthPt, heightPt: size.heightPt, scale: 1) : atOneX(size)
        }

        /// A size's pixels at 1x (P2c: 800×1218 lands at 1600×2436 @1×; P3: 1077×448 at 2154×896 @1×).
        static func atOneX(_ size: Size) -> Size { Size(widthPt: size.widthPt * size.scale, heightPt: size.heightPt * size.scale, scale: 1) }

        /// Whether a size macOS keeps lands at its pixels at 1x first, its 2x mode then listed usable for the switch: a
        /// size upright on a display made lying down (P2c: 800 × 1218 and 800 × 1496 on displays made 1218 × 800 and 1496 ×
        /// 800), and one whose pixels fit 1920 × 1080 either way round (P4: 866 × 540 and 800 × 540 landed at 1732 × 1080
        /// and 1600 × 1080 @1× and took the switch, 664 and 639 ms in all). Any other at 2x at once: a size of the made
        /// display's shape (P2b), and one lying down on a display made upright (P3, P4: 589 × 1189 made, then 1101 × 589,
        /// 1383 × 576, 1297 × 540, 898 × 560 and 800 × 800 in about 320 ms each).
        static func oneXFirst(_ size: Size, made: Size) -> Bool {
            let turned = size.heightPt > size.widthPt && made.widthPt >= made.heightPt
            let px = atOneX(size)
            return turned || (max(px.widthPt, px.heightPt) <= 1920 && min(px.widthPt, px.heightPt) <= 1080)
        }

        static func == (a: TestDisplay, b: TestDisplay) -> Bool {
            a.made == b.made && a.backing == b.backing && a.knobs == b.knobs && a.now == b.now && a.listed == b.listed
                && a.pending?.size == b.pending?.size && a.pending?.at == b.pending?.at && a.refused == b.refused
                && a.hz == b.hz && a.pendingHz?.hz == b.pendingHz?.hz && a.pendingHz?.at == b.pendingHz?.at
        }

        /// What it reads at `t` (nil: no mode).
        mutating func read(at t: Double) -> Size? {
            if let p = pending, t >= p.at {
                now = p.size
                listed = p.lists
                pending = nil
            }
            return now
        }

        /// Whether macOS lists `size` at 2x usable for the desktop at `t`.
        mutating func lists(_ size: Size, at t: Double) -> Bool {
            _ = read(at: t)
            return listed == size
        }

        /// applySettings: with `size` alone at `t` (at the rate `rate`, which lands with it; nil: the rate it has): YES, and
        /// what it lands at on its way.
        mutating func apply(_ size: Size, hz rate: Int? = nil, at t: Double) -> Bool {
            _ = read(at: t)
            guard !knobs.late, !(knobs.stuck && refused), VirtualDesktopSize.fits(size, backing) else { return true }
            if let rate { pendingHz = (rate, t + Self.lands) }
            if !Self.keeps(size, knobs: knobs) {
                pending = (Self.atOneX(size), t + Self.lands, nil)
            } else if Self.oneXFirst(size, made: made) {
                pending = (Self.atOneX(size), t + Self.lands, size)
            } else {
                pending = (size, t + Self.lands, nil)
            }
            return true
        }

        /// The rate it reads at `t`.
        mutating func readHz(at t: Double) -> Int {
            if let p = pendingHz, t >= p.at {
                hz = p.hz
                pendingHz = nil
            }
            return hz
        }

        /// What an app open on it is told at `t`: the rate it reads, or under `appsKeep` the one it was made at.
        mutating func appsHz(at t: Double) -> Double { Double(knobs.appsKeep ? madeHz : readHz(at: t)) }

        /// applySettings: with `size` alone at `rate` at `t`, a rate's change: NO under `rateRefused`; else YES, and the
        /// rate lands `lands` later when `size` is the size it reads (never under `late`, nor under `stuck` once a switch
        /// was refused).
        mutating func applyRate(_ size: Size, hz rate: Int, at t: Double) -> Bool {
            _ = read(at: t)
            _ = readHz(at: t)
            if knobs.rateRefused { return false }
            guard !knobs.late, !(knobs.stuck && refused), size == now else { return true }
            pendingHz = (rate, t + Self.lands)
            return true
        }

        /// A CoreGraphics switch to `size` at 2x at `t`: the complete code (0 when it is listed and `switchRefused` is
        /// off), or nil when it is not listed (nothing asked).
        mutating func switchTo(_ size: Size, at t: Double) -> Int32? {
            _ = read(at: t)
            guard listed == size else { return nil }
            if knobs.switchRefused { refused = true; return 1001 }
            pending = (size, t + Self.lands, listed)
            return 0
        }
    }
}
