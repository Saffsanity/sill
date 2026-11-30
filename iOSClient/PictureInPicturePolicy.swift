import Foundation

/// Picture in Picture (issue #291, docs/picture-in-picture-plan.md): when Sill lets iOS take a window's
/// picture into its Picture in Picture window as the person leaves Sill, what counts as someone watching or
/// hearing while it shows, what Sill keeps doing by itself meanwhile, and what ends it. PictureInPicture.swift
/// carries it out with AVKit; nothing here knows of AVKit, UIKit or the clock.
///
/// - Offered (`qualifies`, `offered`): the switch on, iOS supporting it, the session connected and streaming
///   a source whose picture has come, no cover over it (a locked Mac, another user, Unlocking…), and this the
///   window Sill offers it for (`chosen`). Sill never starts it itself: iOS does, as the person leaves (App
///   Review rejects an app that starts it on its way to the background).
/// - One window (`chosen`): of Sill's windows in front, the one used last that qualifies; while none is in
///   front (Sill on its way out, or away), the last choice stands, so the scene's own activation never takes
///   the offer away while iOS decides.
/// - Watched (`pictureWatched`), heard (`soundHeard`), running (`running`): Picture in Picture counts as the
///   foreground for the picture's keyframe asks and for the Mac's sound while it plays, and for what Sill
///   does by itself in the foreground (the reconnect's dials, a browser made again) while it is active,
///   paused or not.
/// - Paused (`frozen`, `pauseEnds`): the picture frozen and silent, the connection kept; ten minutes paused
///   ends it.
/// - Ends (`stops`): the session's end, the window back in front, the device's lock, ten minutes paused.
/// - Ended with Sill in the background (`endsSession`, #379): the session ends with it, closed from this
///   side, so the Mac stops at once; the automatic reconnect waits for Sill's return.
/// - Only there (`onlyInPictureInPicture`): while the picture shows only in Picture in Picture, the device's
///   own pointer move and its viewports wait for Sill's window, and the Mac's copies are not written to the
///   device's clipboard.
///
/// Pure: Foundation only, checked with swiftc (Tests/checks/picture-in-picture). Times are systemUptime.
enum PictureInPicturePolicy {
    /// The switch's default, Settings › This iPad (This iPhone) › Picture in Picture: off until Noah has
    /// tried it (the plan's open question 1), since it keeps the radio, the decoder and the Mac's stream
    /// running while Sill is in the background. The one place the default is written.
    static let defaultOn = false

    /// Paused this long, Picture in Picture stops: nobody is watching, and a paused window must not keep a
    /// Mac streaming all night (DeviceIdlePolicy.idleLimit's ten minutes, the same thought).
    static let pausedLimit: Double = 600

    /// Picture in Picture as AVKit has said it is, for one window's session.
    struct State: Equatable {
        /// From `willStart` to `didStop`, or to a failed start: the picture is in iOS's window, or on its way.
        var active = false
        /// The person paused it in that window (the playback delegate's `setPlaying(false)`); play ends it,
        /// and so does the end of Picture in Picture.
        var paused = false

        static let off = State()
    }

    // MARK: - Offered

    /// One window's session as it is now: everything but the choice among windows.
    struct Session: Equatable {
        /// Settings › This iPad › Picture in Picture.
        var switchOn: Bool
        /// iOS supports Picture in Picture on this device (AVPictureInPictureController).
        var supported: Bool
        /// The session is connected (StreamClient.connected).
        var connected: Bool
        /// A source streams: a window or the Desktop (StreamClient.active).
        var streaming: Bool
        /// Its picture has come: the stream's format is known (StreamClient.videoSize).
        var pictureCame: Bool
        /// A cover hides the picture in Sill: the Mac locked, another user on it, or Unlocking…
        /// (StreamClient.lockShade).
        var covered: Bool
    }

    /// Whether this session's picture may go into Picture in Picture, its window chosen.
    static func qualifies(_ s: Session) -> Bool {
        s.switchOn && s.supported && s.connected && s.streaming && s.pictureCame && !s.covered
    }

    /// Whether iOS may take this window's picture into Picture in Picture as the person leaves Sill
    /// (`canStartPictureInPictureAutomaticallyFromInline`).
    static func offered(_ s: Session, chosen: Bool) -> Bool { chosen && qualifies(s) }

    /// One of Sill's windows, for the choice.
    struct Window: Equatable {
        /// Which window (the caller's own numbering).
        var id: Int
        /// Its scene is foreground active: the person can see it.
        var foregroundActive: Bool
        /// Its session qualifies (`qualifies`).
        var qualifies: Bool
        /// When the person last used it (DeviceIdlePolicy.lastUse); nil when never.
        var lastUsedAt: Double?
    }

    /// The window whose session Picture in Picture belongs to: of the windows in front whose session
    /// qualifies, the one used last (a window never used counts as used before every other; among windows
    /// used at the same moment, the first listed). While none of Sill's windows is in front, `previous`,
    /// as long as it is still listed: iOS decides as Sill leaves, after its scenes stop being active, and the
    /// choice made while the person was in Sill must stand then. Nil: none.
    static func chosen(_ windows: [Window], previous: Int?) -> Int? {
        guard windows.contains(where: \.foregroundActive) else {
            guard let previous, windows.contains(where: { $0.id == previous }) else { return nil }
            return previous
        }
        var best: Window?
        for w in windows where w.foregroundActive && w.qualifies {
            guard let b = best else { best = w; continue }
            if (w.lastUsedAt ?? -.infinity) > (b.lastUsedAt ?? -.infinity) { best = w }
        }
        return best?.id
    }

    // MARK: - While it shows

    /// The picture is in front of someone: its window's scene is foreground active, or Picture in Picture
    /// shows it playing. KeyframeRecovery asks the Mac for a keyframe for an interrupted picture only then.
    static func pictureWatched(sceneForegroundActive: Bool, pip: State) -> Bool {
        sceneForegroundActive || (pip.active && !pip.paused)
    }

    /// The Mac's sound is heard: the app and this window's scene in the foreground, as before Picture in
    /// Picture, or Picture in Picture playing, or `inCall`: this window's microphone goes on with Sill away, and whoever
    /// is heard there hears too (LiveActivities.hearsMac). (Muted and Send Audio are the sound's own: AudioOutput.)
    static func soundHeard(appForeground: Bool, sceneForeground: Bool, pip: State, inCall: Bool = false) -> Bool {
        (appForeground && sceneForeground) || (pip.active && !pip.paused) || inCall
    }

    /// Sill runs as in the foreground for what it does by itself only there (the automatic reconnect's dials
    /// of a listed row, a failed browser made again): the app is not in the background, or Picture in Picture
    /// keeps it running, paused or not. A stay in the background that this covered throughout is no trip to
    /// the background: iOS never suspended the app, so the browsers need not be made again on the return.
    static func running(appForeground: Bool, pip: State) -> Bool { appForeground || pip.active }

    /// The picture is frozen: Picture in Picture is paused, so no frame goes onto the layer, which keeps its
    /// last picture; the connection keeps reading.
    static func frozen(_ pip: State) -> Bool { pip.active && pip.paused }

    /// Whether a paused Picture in Picture has been paused long enough to stop: `pausedLimit` since
    /// `pausedAt`, still paused. Against the time it is due, not `now - pausedAt >= pausedLimit`:
    /// (p + 600) - p can round below 600, and a look at exactly the time it was told would find nothing due
    /// (KeyframeRecovery's ask has the same rounding). A clock gone back reads as a pause just begun.
    static func pauseEnds(pip: State, pausedAt: Double?, now: Double) -> Bool {
        guard frozen(pip), let pausedAt else { return false }
        return now >= pausedAt + pausedLimit
    }

    /// The picture shows only in Picture in Picture: it is active and its window is not in front, so the
    /// person is in another app. Then nothing of the device's own goes to the Mac (its pointer's move to the
    /// middle of a new frame waits), no viewport goes either (a layout iOS makes for its snapshots must not
    /// resize the Mac's window or restart its stream), and the Mac's copies are not written to this device's
    /// clipboard (they would replace what the person copies in the app in front; before Picture in Picture,
    /// Sill was suspended there and they never came). Each waits for Sill's window, or is dropped.
    static func onlyInPictureInPicture(sceneForegroundActive: Bool, pip: State) -> Bool {
        pip.active && !sceneForegroundActive
    }

    /// What ends Picture in Picture.
    enum Ending: Equatable {
        /// The session ended: a goodbye, the Mac quitting Sill, a loss no move carries, Disconnect.
        case sessionEnded
        /// Its window's scene is foreground active again: the person is back in Sill.
        case backInFront
        /// The device locked (iOS says protected data is about to go, which needs a passcode).
        case deviceLocked
        /// Paused for `pausedLimit` (`pauseEnds`).
        case pausedTooLong
    }

    /// Whether `ending` stops Picture in Picture now. A move to another path is none of these: the session
    /// goes on, and so does Picture in Picture.
    static func stops(_ ending: Ending, pip: State) -> Bool {
        switch ending {
        case .sessionEnded, .backInFront, .deviceLocked: return pip.active
        case .pausedTooLong: return frozen(pip)
        }
    }

    // MARK: - Ended with Sill in the background

    /// Whether this change of Picture in Picture ends its window's session (#379): it was on and is off
    /// (AVKit's didStop, or a start that failed), and the app is in the background, so nothing keeps Sill
    /// running now (`running`) and nobody sees the picture. Whatever ended it: the device's lock, the
    /// window's close button, ten minutes paused, a failed start. Left open, the session ran on until iOS
    /// stopped Sill, Sill reading the stream at a trickle meanwhile (an iPhone 15 Pro locked during it, #379:
    /// about 40 s from the lock, the last 38 at a trickle; when in those 40 s it ended is not known): the
    /// Mac kept capturing for a device nobody looked at, frames up to 35 s late, and read the backlog as a
    /// link too slow for its quality. StreamClient closes the connection itself instead, so the Mac stops
    /// at once and blames nothing, and holds the automatic reconnect until Sill is back, as after a stay in
    /// the background that iOS suspended. Never with Sill in the foreground (its window back in front,
    /// opened while it showed), never at a pause (the connection is kept: `frozen`), never in a stay in the
    /// background without it (iOS suspends Sill as before). StreamClient looks again `endSettle` later
    /// (`endSessionIfAway`, which no check runs), and the session ends only if both looks say so.
    static func endsSession(from old: State, to new: State, appForeground: Bool) -> Bool {
        old.active && !new.active && !appForeground
    }

    /// How long after Picture in Picture ends with Sill in the background the rule is looked at again
    /// (`endsSession`): the window's return button stops it as iOS brings Sill forward, in an order iOS does
    /// not document, and a return that lands within this of the stop keeps its session. Half a second, as
    /// long as the look at a start with the window in front (PictureInPicture's `settle`).
    static let endSettle: Double = 0.5

    // MARK: - One window's Picture in Picture over time

    /// One window's Picture in Picture across AVKit's callbacks and Sill's own endings: its state, when it
    /// was paused, and what each event asks of PictureInPicture.swift, which only carries the answers out
    /// (AVKit's calls, the frozen picture, the sound, the next look). Main thread there.
    struct Lifecycle: Equatable {
        private(set) var state = State.off
        /// When the person paused it (`setPlaying(false)`); nil while it plays or is off.
        private(set) var pausedAt: Double?

        /// What the glue does after an event.
        struct Effects: Equatable {
            /// Stop Picture in Picture (AVPictureInPictureController.stopPictureInPicture); AVKit's didStop follows.
            var stop = false
            /// Tell AVKit the playback state changed (invalidatePlaybackState), after a play or a pause.
            var invalidate = false
            /// Look again at this time (`tick`): a pause's end.
            var lookAt: Double?

            static let none = Effects()
        }

        /// AVKit's willStart (iOS started it as the person left Sill, or DEBUG's stand-in did): it plays, and
        /// AVKit is told so (invalidatePlaybackState after every start, the reference says).
        mutating func willStart() -> Effects {
            guard !state.active else { return .none }
            state = State(active: true, paused: false)
            pausedAt = nil
            return Effects(invalidate: true)
        }

        /// AVKit's didStop, or a failed start: off, whatever it was.
        mutating func ended() -> Effects {
            state = .off
            pausedAt = nil
            return .none
        }

        /// The playback delegate's setPlaying, from the window's play and pause button: a pause freezes the
        /// picture and the sound and is looked at again when it has lasted `pausedLimit`; a play lets the live
        /// picture back. Only while it is active (AVKit asks nothing else); a repeat of what it is already
        /// changes nothing but AVKit's view of it.
        mutating func setPlaying(_ playing: Bool, now: Double) -> Effects {
            guard state.active else { return .none }
            var effects = Effects(invalidate: true)
            if playing {
                state.paused = false
                pausedAt = nil
            } else if !state.paused {
                state.paused = true
                pausedAt = now
            }
            if let pausedAt { effects.lookAt = pausedAt + PictureInPicturePolicy.pausedLimit }
            return effects
        }

        /// One of Sill's endings: stops it when `stops` says so.
        mutating func ending(_ ending: Ending) -> Effects {
            Effects(stop: PictureInPicturePolicy.stops(ending, pip: state))
        }

        /// A look at the clock: a pause that has lasted `pausedLimit` stops it; one that has not is looked
        /// at again then.
        mutating func tick(now: Double) -> Effects {
            if PictureInPicturePolicy.pauseEnds(pip: state, pausedAt: pausedAt, now: now) {
                return ending(.pausedTooLong)
            }
            guard PictureInPicturePolicy.frozen(state), let pausedAt else { return .none }
            return Effects(lookAt: pausedAt + PictureInPicturePolicy.pausedLimit)
        }
    }

    // MARK: - Words

    enum Copy {
        /// The switch's title, in the Settings panel's This iPad (This iPhone) group.
        static var title: String { String(localized: "Picture in Picture") }

        /// Under the switch: what it does, what the window shows, how to come back, and iOS's own switch,
        /// without which iOS never starts it (the plan's open question 2). Named, not where it is: an iPhone
        /// keeps it in Settings › General › Picture in Picture, and iPadOS 26 moved the iPad's (a person's
        /// report puts it under Multitasking & Gestures), so a path could be wrong on one of them. `device`: "iPhone" or
        /// "iPad", whose system is iPadOS.
        static func footnote(mac: String, device: String) -> String {
            let system = device == "iPad" ? "iPadOS" : "iOS"
            return String(localized: "Leave Sill while \(mac)’s picture shows, and it keeps playing in a small window over your other apps, with its sound when Send Audio is on. That window only shows the picture: tap it to come back to Sill. \(system) starts it only while its own Start PiP Automatically setting is on.")
        }
    }
}

// MARK: - Video-call container crop & zoom geometry

extension PictureInPicturePolicy {
    /// Visible normalized sub-rectangle `[0, 1] × [0, 1]` of the streamed video frame and the
    /// pixel-proportional preferred size for `AVPictureInPictureVideoCallViewController`.
    struct ViewportCrop: Equatable {
        var x: Double
        var y: Double
        var width: Double
        var height: Double
        var preferredWidth: Double
        var preferredHeight: Double

        static let fallback = ViewportCrop(x: 0, y: 0, width: 1, height: 1, preferredWidth: 1600, preferredHeight: 1000)

        /// Computes the visible video crop from the streamed `video` pixel size and the foreground
        /// `StreamZoom` (`scale`, `offset` in `pane` points). At 1× (or before a pane was measured),
        /// shows the whole video at its native aspect ratio. When pinched in, locks onto the exact
        /// visible zoomed region so even a keyboard-shrunk top-split PiP pane stays legible.
        static func compute(videoWidth: Double, videoHeight: Double,
                            scale: Double, offsetX: Double, offsetY: Double,
                            paneWidth: Double, paneHeight: Double) -> ViewportCrop {
            guard videoWidth > 0, videoHeight > 0, videoWidth.isFinite, videoHeight.isFinite else {
                return .fallback
            }
            guard scale > 1.001, paneWidth > 0, paneHeight > 0,
                  scale.isFinite, offsetX.isFinite, offsetY.isFinite else {
                return ViewportCrop(x: 0, y: 0, width: 1, height: 1,
                                    preferredWidth: videoWidth, preferredHeight: videoHeight)
            }

            // 1× letterboxed video rect inside `pane`.
            let fit0 = min(paneWidth / videoWidth, paneHeight / videoHeight)
            let vw = videoWidth * fit0
            let vh = videoHeight * fit0
            let vx = (paneWidth - vw) / 2
            let vy = (paneHeight - vh) / 2

            // StreamZoom.visibleRect(in: pane): unzoomedPoint(.zero) with size pane / scale.
            let cx = paneWidth / 2
            let cy = paneHeight / 2
            let rx = cx + (-cx - offsetX) / scale
            let ry = cy + (-cy - offsetY) / scale
            let rw = paneWidth / scale
            let rh = paneHeight / scale

            // Clamp the zoomed viewport box inside the 1× video rect so panning into a letterbox
            // bar slides flush against the video edge instead of collapsing to a narrow sliver.
            let cw = min(vw, rw)
            let ch = min(vh, rh)
            let ix0 = min(max(rx, vx), vx + vw - cw)
            let iy0 = min(max(ry, vy), vy + vh - ch)
            let ix1 = ix0 + cw
            let iy1 = iy0 + ch

            guard vw > 0, vh > 0, ix1 - ix0 > 0.5, iy1 - iy0 > 0.5 else {
                return ViewportCrop(x: 0, y: 0, width: 1, height: 1,
                                    preferredWidth: videoWidth, preferredHeight: videoHeight)
            }

            let nx = min(1, max(0, (ix0 - vx) / vw))
            let ny = min(1, max(0, (iy0 - vy) / vh))
            let nw = min(1 - nx, max(0.01, (ix1 - ix0) / vw))
            let nh = min(1 - ny, max(0.01, (iy1 - iy0) / vh))
            return ViewportCrop(x: nx, y: ny, width: nw, height: nh,
                                preferredWidth: max(1, nw * videoWidth),
                                preferredHeight: max(1, nh * videoHeight))
        }
    }

    /// Concrete frames inside `AVPictureInPictureVideoCallViewController.view.bounds`:
    /// - `clip`: centered aspect-fit clipping container inside `container`
    /// - `display`: `HEVCDisplayView`'s frame inside `clip` (at full uncropped video aspect ratio,
    ///   so `AVSampleBufferDisplayLayer` draws without internal letterboxing and `cursorLayer`
    ///   stays at its native 1× size).
    struct ViewportPlacement: Equatable {
        var clipX: Double
        var clipY: Double
        var clipWidth: Double
        var clipHeight: Double
        var displayX: Double
        var displayY: Double
        var displayWidth: Double
        var displayHeight: Double

        static func place(crop: ViewportCrop, containerWidth: Double, containerHeight: Double) -> ViewportPlacement? {
            guard containerWidth > 0, containerHeight > 0,
                  crop.preferredWidth > 0, crop.preferredHeight > 0,
                  crop.width > 0, crop.height > 0 else { return nil }
            let fit = min(containerWidth / crop.preferredWidth, containerHeight / crop.preferredHeight)
            let cw = crop.preferredWidth * fit
            let ch = crop.preferredHeight * fit
            let cx = (containerWidth - cw) / 2
            let cy = (containerHeight - ch) / 2

            let fullW = cw / crop.width
            let fullH = ch / crop.height
            let dx = -crop.x * fullW
            let dy = -crop.y * fullH
            return ViewportPlacement(clipX: cx, clipY: cy, clipWidth: cw, clipHeight: ch,
                                     displayX: dx, displayY: dy, displayWidth: fullW, displayHeight: fullH)
        }
    }
}
