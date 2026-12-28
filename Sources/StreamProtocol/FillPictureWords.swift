import Foundation

/// Fill the Picture's words (issue #518; the Mac's rule is StageFill), the Mac's Settings and a device's beside each other,
/// so both say the same: an app that cannot make its window as small as the picture fills it instead of coming with black
/// bars, and its text is no smaller for it. Pure: Tests/checks/stage-fill.
public enum FillPictureWords {
    /// The switch in a device's Settings, under Virtual Display.
    public static let row = String(localized: "Fill the Picture")
    /// The switch in Sill for Mac's Settings › Displays, under Stream from a virtual display.
    public static let macSwitch = String(localized: "Fill the picture")

    /// Under a device's switch.
    public static func footnote(on: Bool) -> String {
        on ? String(localized: "When an app can’t make its window as small as the picture, the window gets wider or taller to fill it. The text stays the same size.")
           : String(localized: "An app that can’t make its window as small as the picture shows black bars around it.")
    }

    /// Under the Mac's switch.
    public static let macNote = String(localized: "When an app can’t make its window as small as your device’s picture, Sill makes it wider or taller to fill the picture, instead of showing black bars around it. The text stays the same size.")
}
