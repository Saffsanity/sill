import CoreGraphics

/// What iOS draws over Sill on the iPhone Duo while the microphone or a camera runs, with the status bar hidden, and what makes
/// way for it (Noah's sixteen screenshots of 2026-12-23, docs/steps/2026-12-23-row-toggles.md). No simulator draws any of it.
///
/// - On the inner display, a small dot in the top right corner, for the microphone and for the back camera: nothing moves.
/// - On the inner display, while its own front camera runs, a black pill over that camera (`innerCamera`) with the green dot in
///   it. Held sideways the pill lies over the bar, and the bar parts around it (`partsBar`, `BarParting`; Noah: "this should only
///   happen when the camera is on the inside screen in landscape (and it is happening when the rear camera is in use, bad)"). The
///   picture never moves for it, in no way of holding it and not in Full Screen (Noah: "you should not avoid the camera pill on the inner
///   screen").
/// - On the cover, for the microphone and for either camera, a black disc that hangs down from the cover's camera, over the
///   picture's edge: the picture is made smaller meanwhile (`disc`, CameraCorner.disc; Noah: "The outer screen you should avoid
///   it when it is shown. Make the picture smaller so that it doesn't overlap in portrait and landscape").
///
/// iOS tells an app none of this, so it follows from what Sill itself runs. "Front" is Apple's virtual front camera, which is
/// the inner display's while the Duo is open and the cover's while it is closed: open, "the front camera runs" is the inner
/// display's own; closed, the cover's, which has the disc like any other use, and no bar parts.
///
/// Pure (CoreGraphics only): checked by Tests/checks/system-dots.
enum SystemDots {
    /// iOS shows a dot: the microphone or a camera, whichever, runs.
    static func dot(microphoneRuns: Bool, cameraRuns: Bool) -> Bool { microphoneRuns || cameraRuns }

    /// iOS shows its pill, while the Duo is open: the camera that runs is the front one.
    static func pill(cameraRuns: Bool, front: Bool) -> Bool { cameraRuns && front }

    /// The bar parts around the pill: it shows (`pill`), the inner display is held sideways (open flat or the book pose), where it
    /// lies over the bar, and the bar shows.
    static func partsBar(pill: Bool, pose: DuoPosture.Pose, barShows: Bool) -> Bool {
        pill && barShows && (pose == .flatLandscape || pose == .book)
    }

    /// iOS shows its disc at the cover's camera: a dot (`dot`), the Duo closed.
    static func disc(dot: Bool, hinge: DuoPosture.Hinge) -> Bool { dot && hinge == .closed }

    /// How long way is still made after the microphone or the camera stopped: the camera itself runs on for half a second
    /// (StreamClient.cameraStopDelay) and iOS takes its dot away a moment after that. An app on the Mac that stops listening
    /// and starts again within it moves nothing.
    static let lingers: Double = 2

    /// The inner display's camera among what iOS reports as occluded on a screen of `size`, in use or not: the smallest of what
    /// stands clear of the screen's edges (the status bar's box is at them); nil where there is none.
    static func innerCamera(_ regions: [CGRect], size: CGSize) -> CGRect? {
        regions.filter { $0.minX > 0 && $0.minY > 0 && $0.maxX < size.width && $0.maxY < size.height }
            .min { $0.width * $0.height < $1.width * $1.height }
    }

    /// The DEBUG console's line: "dots: iOS's dot, the front camera's (flat-landscape): the bar parts".
    static func line(dot: Bool, pill: Bool, pose: DuoPosture.Pose, barShows: Bool) -> String {
        let hinge: DuoPosture.Hinge = pose == .closedUpright || pose == .closedSide ? .closed : .unknown
        let way = partsBar(pill: pill, pose: pose, barShows: barShows) ? "the bar parts"
            : disc(dot: dot, hinge: hinge) ? "the picture keeps clear of the cover's disc" : "nothing makes way"
        return "dots: \(dot ? "iOS's dot" : "none")\(pill ? ", the front camera's" : "") (\(pose.rawValue)\(barShows ? "" : ", Full Screen")): \(way)"
    }
}

/// The landscape bar parted around the inner display's camera, while iOS draws its pill over it (Noah, 2026-12-23: "Spotlight and
/// all the stuff to the left of it shift left (making the app switcher space less wide) and the desktop button and settings move
/// to the right. Try to nail the spacing here."; and of those two left at the bar's end, 64 pt after the pill: "too far to the
/// right (too much white space)"). The pill stands in the row as one more button would, the bar's own `gap` on each side of it,
/// and everything keeps its size, its distance from the next and its order:
///
/// - Before the pill, from it leftwards: Spotlight (where the bar has it), Keyboard, Aa, Menus, one `gap` apart, never on the
///   book pose's fold: the first that would lie on it, and all before it, stand before the fold. The thumbnails end a gap before
///   the first of them, and take what is left.
/// - After it: the Desktop button, then Settings. What is left of the bar is at its end, after Settings (`endGap`).
///
/// The camera's place is iOS's own (SystemDots.innerCamera), never written down here. Where it is not known, or is not beside
/// the bar (the display the other way round, upright), or the room does not hold this, there is no parting.
struct BarParting: Equatable {
    /// Between Desktop's leading edge and the button before it, over the bar's own gap.
    var pillGap: CGFloat
    /// The first button past the fold, counted from the pill (1: the one beside it); nil with none before the fold, or no fold.
    var pastFold: Int?
    /// Between that button and the one before the fold, over the bar's own gap.
    var foldGap: CGFloat
    /// The room left after Settings, over the bar's own padding.
    var endGap: CGFloat

    /// The least there is between the pill and the button on each side of it, where a wider pill leaves the two after it less
    /// than the bar's gap.
    static let leastClear: CGFloat = 4

    /// `width`, `height`: the bar's, from the screen's top leading corner. `before`: the buttons between the thumbnails and the
    /// pill; `after`: Desktop and Settings. `fold`: the book pose's band, where it is in the way.
    static func place(width: CGFloat, height: CGFloat, camera: CGRect?, padding: CGFloat, gap: CGFloat, buttonWidth: CGFloat,
                      thumbWidth: CGFloat, before: Int, after: Int = 2, fold: CGRect?) -> BarParting? {
        guard let camera, camera.minY < height, camera.minX > 0, camera.maxX < width, before > 0, after > 0 else { return nil }
        // After the pill, never past the bar's end.
        let group = CGFloat(after) * buttonWidth + CGFloat(after - 1) * gap
        let last = width - padding - group
        let clear = min(gap, last - camera.maxX)      // a wider pill: the same on both sides, closer
        guard clear >= leastClear else { return nil }
        let start = camera.maxX + clear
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
        return BarParting(pillGap: start - (camera.minX - clear) - gap, pastFold: past, foldGap: foldGap, endGap: last - start)
    }
}
