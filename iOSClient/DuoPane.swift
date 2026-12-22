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
}
