import Foundation

/// The closed iPhone Duo sideways: only with the hinge down (Noah, 2026-12-22: "Is there a way to make it so landscape on
/// the outer screen can only be used in the orientation where the hinge is facing down? Like how the outer screen of the
/// phone cant be used upside down in portrait?"; docs/steps/2026-12-22-cover-landscape.md).
///
/// Closed, the cover's camera is at its top right corner and the hinge runs down its left edge, the camera's far side
/// (Apple's own model of the iPhone Duo in Xcode 27.1: the cover's lens 7.2 cm from the hinge, at the end the rear cameras
/// are). So of the two ways it lies on its side, the one with the camera at the top left has the hinge at the bottom
/// (`landscapeRight`: the phone turned a quarter to the left), and the one with the camera at the bottom right has it at the
/// top (`landscapeLeft`). The second goes, as an iPhone's upside down is never offered: Sill stays as it was.
///
/// CoverTurningKeeper asks UIKit by it (the app delegate's supportedInterfaceOrientationsFor). Pure, checked with
/// DuoPosture.swift by Tests/checks/cover-turning.
enum CoverTurning {
    /// Which ways up the interface may be: UIInterfaceOrientationMask's own bits, so the keeper hands them over as they are.
    struct Ways: OptionSet, Equatable {
        let rawValue: UInt
        /// The camera at the top right, the hinge at the left.
        static let upright = Ways(rawValue: 1 << 1)
        static let upsideDown = Ways(rawValue: 1 << 2)
        /// UIKit's `landscapeRight`: on the closed Duo the camera at the top left, the hinge at the bottom.
        static let hingeDown = Ways(rawValue: 1 << 3)
        /// UIKit's `landscapeLeft`: the camera at the bottom right, the hinge at the top.
        static let hingeUp = Ways(rawValue: 1 << 4)
    }

    /// Settings › Look: on unless turned off (off: both ways, as before).
    static let key = "Sill.coverHingeDownOnly"
    static let defaultOn = true

    /// The ways up Sill takes now, of those its Info.plist gives (`standard`): on the cover, closed, with the switch on, all
    /// but the hinge up; the hinge open (the inner screen, folded or flat), a device without a hinge, one whose hinge has not
    /// been read, or the switch off, `standard` as it is. `innerLit`: the window shows the fold, so it is on the inner
    /// screen whatever the hinge last said (opening moves the window before the hinge is reported). Never none at all.
    static func allowed(_ standard: Ways, hinge: DuoPosture.Hinge, innerLit: Bool, hingeDownOnly: Bool) -> Ways {
        guard hingeDownOnly, hinge == .closed, !innerLit else { return standard }
        let kept = standard.subtracting(.hingeUp)
        return kept.isEmpty ? standard : kept
    }

    enum Copy {
        /// Settings › Look, on the iPhone Duo, under Around the Camera.
        static let rowTitle = "Hinge Down When Sideways"
        static let footnote = "On the cover, Sill turns sideways only with the hinge at the bottom. Turn this off to turn it either way."
    }
}
