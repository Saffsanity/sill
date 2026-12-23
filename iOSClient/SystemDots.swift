import CoreGraphics

/// iOS's own dots, the orange one while this device's microphone runs and the green one while its camera does, in sight on the
/// stream screen however the device is held and in Full Screen (Noah, 2026-12-23: "I dont want a symbol as iOS will already
/// have a symbol. The dots should show sideways"). They are the clear sign App Review asks for while an app records (rule
/// 2.5.14): Sill draws none of its own over the picture, and says the rest in Settings and to VoiceOver.
///
/// iOS draws the dot with its status bar (beside it, or by itself in the corner where an app has it hidden: how the iPhone Duo
/// does that is not known, and no simulator has the dot). Sill asks iOS to hide that bar in two places, on the Duo's inner
/// display in every pose (DuoPosture.hidesStatusBar) and in Full Screen on every device (FullScreenSystem). So:
///
/// - **While the microphone or the camera runs for the Mac, Sill hides the status bar nowhere** (`statusBar`). On the Duo it
///   asks for it outright, since iOS leaves it out by itself on a phone held sideways; on another iPhone or an iPad it leaves
///   that to iOS. The moment neither runs, it is as before.
/// - **The picture keeps its room** (`overPicture`): on the inner display the bar is drawn over the layout, never beside it, so
///   the picture neither shrinks nor moves as an app on the Mac starts or stops listening, and a Virtual Desktop sized to it is
///   not resized. What it costs: iOS's clock and Wi-Fi lie over the picture's top trailing corner meanwhile. Only what a
///   person taps there makes way (`Strip`): the buttons sideways, and Settings.
/// - **The buttons sideways part around the camera** (`BarParting`), whose black pill iOS draws over the bar while it runs.
/// - **One change as it starts and one as it stops** (`held`): iOS takes its dot, its pill and its status bar away a moment after
///   the camera stops, each in its own time. Until the last has gone everything stays as it was with them.
///
/// Pure (CoreGraphics only): checked by Tests/checks/system-dots. StreamScreen asks for what this says (SystemDotsBar).
enum SystemDots {
    /// What Sill asks iOS for: the status bar hidden, shown, or as iOS has it (nothing asked).
    enum StatusBar: String, CaseIterable { case hidden, shown, system }

    /// `live`: the microphone or the camera runs for the Mac. `duo`: a device with a hinge, whichever way it is held.
    /// `poseHides`: this pose hides the bar while neither runs (DuoPosture.hidesStatusBar). `fullScreen`: the controls are hidden.
    static func statusBar(live: Bool, duo: Bool, poseHides: Bool, fullScreen: Bool) -> StatusBar {
        if live { return duo ? .shown : .system }
        return poseHides || fullScreen ? .hidden : .system
    }

    /// Whether the status bar, when there is one, lies over the stream screen, which takes the whole screen either way: on the
    /// Duo's inner display, whether the microphone or the camera runs or not. Never by what runs: as the camera stopped, Sill
    /// gave the bar its strip back at once while iOS still showed it, so the picture went down 82 pt, and up again as the bar
    /// went (Noah, 2026-12-23: "the picture shift down and up suddenly"). Nowhere else: a cover's or an iPhone's room for it
    /// is the camera's too.
    static func overPicture(innerDisplay: Bool) -> Bool { innerDisplay }

    /// Whether the stream screen makes way for what iOS draws while the microphone or the camera runs: from the moment one runs
    /// (`live`), before iOS has drawn anything, until the last of iOS's things has gone: its pill over the camera (`camera`: iOS
    /// says the region is in use) and its status bar (`statusBar`: the window still has its strip). `was`: whether it did
    /// just before. A strip alone never starts it: the connect screen's status bar is still there as the stream screen comes.
    static func held(was: Bool, live: Bool, camera: Bool, statusBar: Bool) -> Bool { live || camera || was && statusBar }

    /// What the status bar takes of the screen's edges where it lies over the picture: sideways a strip at the side (84 pt), upright
    /// one at the top (82 pt); nothing anywhere else.
    struct Strip: Equatable {
        var top: CGFloat = 0
        var leading: CGFloat = 0
        var trailing: CGFloat = 0

        static let none = Strip()
        var sides: CGFloat { leading + trailing }
    }

    /// `top`, `leading` and `trailing`: the window's safe area, which on the inner display is the status bar's alone but for the
    /// home indicator's.
    static func strip(held: Bool, innerDisplay: Bool, top: CGFloat, leading: CGFloat, trailing: CGFloat) -> Strip {
        held && overPicture(innerDisplay: innerDisplay)
            ? Strip(top: max(0, top), leading: max(0, leading), trailing: max(0, trailing)) : .none
    }

    /// The DEBUG console's line: "dots: the microphone runs; asked iOS for the status bar shown, the home indicator fading
    /// (flat-landscape, Full Screen)".
    static func line(microphone: Bool, camera: Bool, asked: StatusBar, homeIndicatorFades: Bool, pose: String, fullScreen: Bool) -> String {
        let runs = microphone && camera ? "the microphone and the camera run" : microphone ? "the microphone runs"
            : camera ? "the camera runs" : "neither the microphone nor the camera runs"
        let bar = asked == .system ? "for nothing about the status bar" : "for the status bar \(asked.rawValue)"
        return "dots: \(runs); asked iOS \(bar), the home indicator \(homeIndicatorFades ? "fading" : "as it is") "
            + "(\(pose)\(fullScreen ? ", Full Screen" : ""))"
    }
}

/// The Duo's inner camera, a region iOS reserves on that display: where it is, and whether something uses it now, when iOS
/// draws it as a black pill with the green dot (the rest of the time the picture and the bar run over it).
struct InnerCamera: Equatable {
    var frame: CGRect
    var inUse: Bool

    /// The camera among what iOS reports as occluded on a screen of `size`, in use or not: the smallest of what stands clear of
    /// the screen's edges (the status bar's box is at them); nil where there is none.
    static func among(_ regions: [InnerCamera], size: CGSize) -> InnerCamera? {
        regions.filter { $0.frame.minX > 0 && $0.frame.minY > 0 && $0.frame.maxX < size.width && $0.frame.maxY < size.height }
            .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }
}

/// The landscape bar parted around the Duo's camera, while iOS draws its pill over it (Noah, 2026-12-23: "Spotlight and all the
/// stuff to the left of it shift left (making the app switcher space less wide) and the desktop button and settings move to the
/// right. Try to nail the spacing here."). The pill stands `clear` from the button on each side of it. Everything keeps its size,
/// its distance from the next and its order:
///
/// - Before the pill, from it leftwards: Spotlight (where the bar has it), Keyboard, Aa, Menus, one `gap` apart, never on the
///   book pose's fold: the first that would lie on it, and all before it, stand before the fold. The thumbnails end a gap before
///   the first of them, and take what is left.
/// - After it: the Desktop button and Settings. With the status bar beside them they start at the pill and end before the clock:
///   the box iOS reserves for the bar is 84 pt wide, but nothing in it is drawn in its first `boxBlank`, which Settings may use.
///   Without a status bar they keep the places they have at rest, where the pill is clear of them there.
///
/// The camera's place is iOS's own (InnerCamera), never written down here. Where it is not known, or is not beside the bar (the
/// display the other way round, upright), or the room does not hold this, there is no parting: the bar ends before the status
/// bar's strip as a whole.
struct BarParting: Equatable {
    /// Between Desktop's leading edge and the button before it, over the bar's own gap.
    var pillGap: CGFloat
    /// From Settings' trailing edge to the screen's.
    var trailing: CGFloat
    /// The first button past the fold, counted from the pill (1: the one beside it); nil with none before the fold, or no fold.
    var pastFold: Int?
    /// Between that button and the one before the fold, over the bar's own gap.
    var foldGap: CGFloat

    /// Between the pill and the button on each side of it, the 8 pt Sill keeps from the cover's camera too (CameraCorner.lensMargin).
    static let clear: CGFloat = 8
    /// The least it may be, where a wider pill leaves the buttons after it no more.
    static let leastClear: CGFloat = 4
    /// What of the status bar's box, from its edge towards the bar, iOS leaves empty: its clock and its ring stand in the middle
    /// 66 of the 84 pt (the ring from 876 of 951 on Noah's screenshot, the box from 867); 6 of those 9 pt.
    static let boxBlank: CGFloat = 6

    /// `width`, `height`: the bar's, from the screen's top leading corner. `statusBar`: iOS shows its status bar, or will in a
    /// moment; `box`: how wide its strip is at the trailing edge, 0 before iOS has said. `before`: the buttons between the
    /// thumbnails and the pill; `after`: Desktop and Settings. `fold`: the book pose's band, where it is in the way.
    static func place(width: CGFloat, height: CGFloat, camera: CGRect?, statusBar: Bool, box: CGFloat, padding: CGFloat, gap: CGFloat,
                      buttonWidth: CGFloat, thumbWidth: CGFloat, before: Int, after: Int = 2, fold: CGRect?) -> BarParting? {
        guard let camera, camera.minY < height, camera.minX > 0, camera.maxX < width, before > 0, after > 0 else { return nil }
        // After the pill.
        let group = CGFloat(after) * buttonWidth + CGFloat(after - 1) * gap
        let most = width - max(padding, box > 0 ? box - boxBlank : 0)
        let clear = min(Self.clear, most - group - camera.maxX)      // a wider pill: the same on both sides, closer
        guard clear >= leastClear else { return nil }
        let start = statusBar ? camera.maxX + clear : max(camera.maxX + clear, width - padding - group)
        if let fold, start < fold.maxX, start + group > fold.minX { return nil }
        // Before it, from the pill leftwards.
        var edge = camera.minX - clear, past: Int?, foldGap: CGFloat = 0
        for i in 1...before {
            if let fold, past == nil, edge - buttonWidth < fold.maxX, edge > fold.minX {
                guard i > 1 else { return nil }
                past = i - 1
                foldGap = edge - (fold.minX - gap)
                edge = fold.minX - gap
            }
            edge -= buttonWidth + gap
        }
        // The thumbnails, after Apps, hold one whole at the least (they are padded 8 pt at each end: DuoPosture.barHolds).
        guard edge - (padding + buttonWidth + gap) >= thumbWidth + 16 else { return nil }
        return BarParting(pillGap: start - (camera.minX - clear) - gap, trailing: width - start - group, pastFold: past, foldGap: foldGap)
    }
}
