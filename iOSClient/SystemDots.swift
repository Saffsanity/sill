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
/// - **The picture keeps its room** (`overPicture`): on the inner display the bar is drawn over the layout, not beside it, so
///   the picture neither shrinks nor moves as an app on the Mac starts or stops listening, and a Virtual Desktop sized to it is
///   not resized. What it costs: iOS's clock and Wi-Fi lie over the picture's top trailing corner meanwhile. Only what a
///   person taps there makes way (`Strip`): the buttons sideways, and Settings.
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

    /// Whether the status bar lies over the stream screen, which then takes the whole screen as if the bar were hidden: on the
    /// Duo's inner display while it shows for the dot. Nowhere else: a cover's or an iPhone's room for it is the camera's too.
    static func overPicture(live: Bool, innerDisplay: Bool) -> Bool { live && innerDisplay }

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
    static func strip(live: Bool, innerDisplay: Bool, top: CGFloat, leading: CGFloat, trailing: CGFloat) -> Strip {
        overPicture(live: live, innerDisplay: innerDisplay)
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
