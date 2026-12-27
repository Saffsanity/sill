import Foundation
import StreamProtocol

/// Hide Aa When It Can’t Be Used (Settings, Look; Noah, 2026-12-23: "instead of greying out the Aa 1x button, if this
/// toggle is on, hide it when not applicable"; on by default since 2026-12-27: "Hiding it should be on default"): whether
/// the bar has the Aa button at all. Off, Aa is always in the bar and dims where it can do nothing (`TextScale.selectable`:
/// on the Desktop, on a window in the Mac's full screen, with nothing streaming, while another account has the Mac's
/// screen). On, the default, it is in the bar only while it works, and the bar's other buttons take its room by each bar's own rule: the thumbnails in a bar along the top or over the
/// keys, the row's equal shares on a phone held upright (`PhonePortraitLayout`'s `textSize`), Spotlight's button on its
/// side (`DuoPosture.spotlightPlace`), never a button's size around the Duo's fold (`BarMetrics.clearing`).
///
/// It comes the moment a window streams, and goes the moment something else does. While nothing streams it waits `hold`
/// first, as a window off the Mac's list for a moment comes back: the bar does not flick. An open ruler folds first.
///
/// Pure (Tests/checks/aa-button); StreamScreen's `AaFollows` keeps `held`.
enum AaButton {
    /// The UserDefaults key; this device's own, never sent. Written only as the switch is touched, so a device whose switch
    /// never was has no value and follows `defaultOn`; one turned on, or on and off again, keeps that.
    /// `-Sill.hideAaUnusable 0` turns it off for one run.
    static let key = "Sill.hideAaUnusable"
    /// On (Noah, 2026-12-27). Off, Aa dims, as it did for everyone from 2026-10-29.
    static let defaultOn = true
    /// How long after a window stopped streaming, with nothing in its place, Aa still stands in the bar, dimmed.
    static let hold: TimeInterval = 1

    /// What Aa can do now, as far as its place in the bar goes.
    enum Use: Equatable {
        /// A window streams that Aa sizes.
        case usable
        /// Nothing streams: connecting, or a window that closed or left the Mac's list for a moment.
        case nothing
        /// Something streams that Aa does not size.
        case unusable

        /// `selectable`: StreamClient's `textScaleSelectable`.
        init(selectable: Bool, streaming: StreamSource) {
            self = selectable ? .usable : streaming == .none ? .nothing : .unusable
        }
    }

    /// Whether the bar has Aa. `held`: it worked until a moment ago (`held(after:was:)`); `rulerOpen`: its ruler is
    /// unfolded, which folds before the button leaves.
    static func inBar(hides: Bool, use: Use, held: Bool, rulerOpen: Bool = false) -> Bool {
        guard hides, !rulerOpen else { return true }
        switch use {
        case .usable: return true
        case .nothing: return held
        case .unusable: return false
        }
    }

    /// Whether Aa is held in the bar should nothing stream next: from a window it sizes on, until something else streams
    /// (or `hold` after nothing does: AaFollows).
    static func held(after use: Use, was: Bool) -> Bool {
        switch use {
        case .usable: return true
        case .nothing: return was
        case .unusable: return false
        }
    }

    enum Copy {
        static let title = String(localized: "Hide Aa When It Can’t Be Used")
        /// Under the switch.
        static let footnote = String(localized: "Aa changes a window’s text size, so it can’t do anything on the Desktop. With this on, it’s hidden there and comes back with your next window. With it off, it just dims.")
        /// In Look's summary.
        static let summary = String(localized: "the Aa button")
    }
}
