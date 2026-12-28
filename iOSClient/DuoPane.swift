import Foundation
import CoreGraphics

// The iPhone Duo open flat and held upright (docs/iphone-duo-plan.md, (b2)): whose shape the picture's pane takes, how far
// a stroke on the trackpad under it goes, and where the software keyboard's glass is while UIKit still reports the laptop
// pose's. The layout itself is DuoPosture's (portraitSplit, keyboardStandIn); these are the three things it was told
// wrong on Noah's iPhone Duo on 2026-12-22 (docs/steps/2026-12-22-duo-layout-state.md).
//
// Pure: Foundation and CoreGraphics, with DuoPosture; Tests/checks/duo-pane.

/// Rules of the open flat upright layout that need more than the screen and the fold.
enum DuoPane {
    // MARK: Whose shape the pane takes

    /// What streams, as far as who gives the picture its shape.
    enum Streaming: Equatable {
        case nothing
        /// A window by itself: with Aa set (`scaled`) or on Sill's own display (`onVirtualDisplay`) the Mac fits it to
        /// the space the picture has here.
        case window(scaled: Bool, onVirtualDisplay: Bool)
        /// One of the Mac's desktops: `virtual`, its Virtual Desktop, which the Mac keeps at the size of the space the
        /// picture has here unless the person chose a size on the Mac (`matchesDevice`, VirtualDesktopState.matchesDevice;
        /// nil from a Mac before 0.7.1, which does not say: taken as the default, This Device).
        case desktop(virtual: Bool, matchesDevice: Bool?)
    }

    /// Whether the Mac gives the picture the shape of the space it has here. The pane then takes 16:10
    /// (DuoPosture.paneAspect) and never the picture's own shape, which is only what the pane gave the Mac before: open
    /// flat upright the two would keep whatever shape came last. Full Screen upright made the Virtual Desktop 669×951;
    /// the controls came back, the pane took that shape as far as it goes, 571 pt, the trackpad got its least, 200, the
    /// Mac fitted the desktop to that, and it stayed so until the next session (Noah, 2026-12-22: "you get a sort of small
    /// trackpad mode").
    static func macFitsPicture(_ streaming: Streaming) -> Bool {
        switch streaming {
        case .nothing: return false
        case .window(let scaled, let onVirtualDisplay): return scaled || onVirtualDisplay
        case .desktop(let virtual, let matchesDevice): return virtual && matchesDevice != false
        }
    }

    // MARK: The trackpad's travel

    /// A pad more than this many times as wide as tall is flat: the 200 pt one under the tallest pane (641×200, 3.2), not
    /// the ones under a 16:10 picture (641×347, 1.85) or below the fold (641×275, 2.33).
    static let flatPad: CGFloat = 2.5

    /// How far a finger goes down a `pad` for the picture's height (TrackpadSurface.verticalSpan; nil: the pad's own
    /// height, as ever): on a flat pad the picture's own shape, so a stroke moves the pointer as far down as across, as on
    /// a picture taller than wide (PhonePortraitLayout.tallPictureSpan). By its own height the 200 pt pad crossed the
    /// picture 2.7 times as fast down as across (Noah, 2026-12-22, of that view: "it seemed wrong"). On the Duo's inner
    /// display alone (`fold` known): an iPad's halves keep their pads as they are.
    static func padSpan(pad: CGSize, video: CGSize, fold: FoldInfo) -> CGFloat? {
        guard fold != .inferred, pad.width > 0, pad.height > 0, video.width > 0, video.height > 0,
              pad.width > pad.height * flatPad else { return nil }
        return pad.width * video.height / video.width
    }

    // MARK: The software keyboard's glass

    /// The top of the keyboard UIKit reports (`frame`, its end frame in this screen's space) where it is this screen's: as
    /// wide as the screen and down to its foot, within a point; nil for none, and for one left from before a turn: the
    /// keyboard of the other way up (951 pt wide, its top at 428) put the Keyboard toggle on the picture for a few frames
    /// as Noah's Duo was turned upright with it up (2026-12-22, his console).
    static func reportedTop(_ frame: CGRect?, size: CGSize) -> CGFloat? {
        guard let frame, frame.height > 0, abs(frame.width - size.width) <= 1, abs(frame.maxY - size.height) <= 1 else { return nil }
        return frame.minY
    }

    /// Whether UIKit reports the laptop pose's page (from the fold's top edge to the foot, whatever keyboard is drawn in
    /// it; DuoPosture.keyboardGlass) while the layouts take the display as open flat (`fold`; `band`, where the fold lies,
    /// in the way or not: DuoPosture.foldBand). On Noah's Duo (iOS 27.3) the first keyboard after a bend back to 180° is
    /// reported so, before it is reported as itself, or for as long as iOS says nothing more; it also is while the hinge
    /// has just bent and the layouts have not read it yet.
    static func reportsLaptopPage(_ reportedTop: CGFloat?, fold: FoldInfo, band: CGRect?) -> Bool {
        guard case .known(nil) = fold, let band, band.width > band.height, let reportedTop else { return false }
        return abs(reportedTop - band.minY) <= 1
    }

    /// The height of a keyboard UIKit reports as itself open flat, nil for the page and for none: what `glass` assumes at
    /// the next page.
    static func flatHeight(_ frame: CGRect?, size: CGSize, fold: FoldInfo, band: CGRect?) -> CGFloat? {
        guard case .known(nil) = fold, size.height > size.width, let top = reportedTop(frame, size: size), top < size.height,
              !reportsLaptopPage(top, fold: fold, band: band) else { return nil }
        return size.height - top
    }

    /// What `glass` assumes before UIKit has reported any keyboard open flat: Noah's Duo's English one on iOS 27.3 (its
    /// glass at 624 of 951).
    static let flatKeyboard: CGFloat = 327
    /// How much taller a keyboard is taken to be with iOS's suggestions over it, until UIKit has reported one: as an input
    /// method's candidates, which stand there too.
    static let suggestionsBar: CGFloat = 44

    /// The height `glass` assumes (`lastFlat`), of the last keyboards UIKit reported open flat, by
    /// SystemSuggestions.Traits.height ("" Sill's own): one with the suggestions over it is never taken for one without.
    static func assumedFlat(_ last: [String: CGFloat], height: String) -> CGFloat? {
        if let known = last[height] { return known }
        return height == "+bar" ? (last[""] ?? flatKeyboard) + suggestionsBar : nil
    }

    /// Where the software keyboard's glass begins on the inner display held upright, in this screen's space; nil while none
    /// is up here. As DuoPosture.keyboardGlass says, but for the laptop pose's page reported open flat, which is no
    /// keyboard's place there: the glass is then as Sill has read it since (`read`, KeyboardFrameMonitor), or, with
    /// nothing read, as tall as the last keyboard UIKit reported open flat (`lastFlat`, `flatHeight`). Always known, so
    /// open flat the controls never go for a keyboard Sill cannot place. Until 2026-12-22 the page counted as the laptop
    /// pose itself (#569's keyboardFold): with nothing read the window bar and the key row went and the Keyboard toggle
    /// came to the picture's corner, over 200 pt of black (Noah: "there is plenty of space?").
    static func glass(reported: CGRect?, read: CGRect?, lastFlat: CGFloat?, size: CGSize, fold: FoldInfo, band: CGRect?,
                      controlsTop: CGFloat) -> DuoPosture.KeyboardGlass? {
        let top = reportedTop(reported, size: size)
        guard reportsLaptopPage(top, fold: fold, band: band) else {
            return DuoPosture.keyboardGlass(reported: top, read: read, size: size, controlsTop: controlsTop,
                                            laptop: fold.horizontalBand != nil)
        }
        // A reading of the page itself (its views and its reports are the page for a while) says nothing.
        if let now = DuoPosture.plausibleGlass(read, size: size, controlsTop: 0), !reportsLaptopPage(now, fold: fold, band: band) {
            return DuoPosture.KeyboardGlass(top: now)
        }
        return DuoPosture.KeyboardGlass(top: size.height - (lastFlat ?? flatKeyboard))
    }

    // MARK: A keyboard iOS gives no place

    /// The frame the person's keyboard is taken for when iOS reports it with no place of its own, else nil (the report counts
    /// as it is). Once Picture in Picture has shown Sill's picture, iOS can go on reporting every keyboard in that window's
    /// space, as a line at its foot (0,408 653×0 and 0,567 935×0 on Noah's iPhone Duo, whatever the pose, while he typed on
    /// it: his consoles of 2026-12-24; 0,951 669×0 is how it says none). Sill read that as no keyboard, so nothing moved for
    /// it, and in the laptop pose, whose controls are all under it, no button was left to put it away (Noah, 2026-12-25).
    /// - `end`: the report's end frame, on a `screen` of this size; `hiding`: it is a hide's.
    /// - `personsUp`: Sill's input view holds the person's keyboard, and no hardware one is attached.
    /// - `standIn`: what to take it for (`unplacedFrame`), which must be this screen's own.
    static func unplaced(_ end: CGRect?, hiding: Bool, personsUp: Bool, screen: CGSize, standIn: CGRect?) -> CGRect? {
        guard !hiding, personsUp, let end, end.height == 0, end.width > 0,
              abs(end.width - screen.width) > 1 || abs(end.maxY - screen.height) > 1,
              reportedTop(standIn, size: screen) != nil else { return nil }
        return standIn
    }

    /// What such a keyboard is taken for on the inner display held upright, in this screen's space: in the laptop pose the page
    /// iOS reports there for every keyboard (the glass is then as Sill last read it, or not known: the Keyboard toggle on the
    /// picture); open flat the last keyboard reported there (`lastFlat`), else `flatKeyboard`. Nil everywhere else (a phone's rows: `unplacedPhoneFrame`).
    static func unplacedFrame(size: CGSize, fold: FoldInfo, band: CGRect?, lastFlat: CGFloat?) -> CGRect? {
        guard case .known = fold, size.height > size.width, let band, band.width > band.height else { return nil }
        let height = fold.horizontalBand != nil ? size.height - band.minY : lastFlat ?? flatKeyboard
        return CGRect(x: 0, y: size.height - height, width: size.width, height: height)
    }

    /// The same with a phone's rows, on the Duo's cover and on an iPhone held upright: the last keyboard reported there as itself
    /// (`last`, `phoneHeight`), before any on the cover its English one; an iPhone's height is not known until then: nil.
    static func unplacedPhoneFrame(size: CGSize, fold: FoldInfo, last: CGFloat?) -> CGRect? {
        guard size.height > size.width else { return nil }
        var height = last
        if height == nil, case .known = fold { height = coverKeyboard }
        guard let height, height < size.height else { return nil }
        return CGRect(x: 0, y: size.height - height, width: size.width, height: height)
    }

    /// The height of a keyboard reported as itself under a phone's rows, nil for none and for the other way up's.
    static func phoneHeight(_ frame: CGRect?, size: CGSize) -> CGFloat? {
        guard size.height > size.width, let top = reportedTop(frame, size: size) else { return nil }
        return size.height - top
    }

    /// The cover's English keyboard on iOS 27.1 (its glass at 420 of 678).
    static let coverKeyboard: CGFloat = 258

    /// The foot the Keyboard toggle keeps its 8 pt above (DuoPosture.keyboardToggle): the picture's pane's, or the glass
    /// where that is higher, so a tall keyboard under a tall pane never covers the one button that puts it away.
    static func toggleFoot(paneBottom: CGFloat, glass: CGFloat?) -> CGFloat { min(paneBottom, glass ?? paneBottom) }
}
