import UIKit

// One window, one session (issue #359): each Sill window has its own client, and this follows that window's scene, so a
// session never outlives the window it was made in, and one nobody can see keeps to the rules the app has for the
// background. WindowSessionPolicy decides; this carries it out. Main thread.
extension StreamClient {
    /// From init: this window's scene going out of sight, coming back, and going for good. By the scene's own
    /// notifications, each counted only for this window's scene, which its screen names once it is in one (`shown(in:)`).
    func observeWindow() {
        let center = NotificationCenter.default
        let ours: (Notification) -> Bool = { [weak self] note in
            guard let scene = note.object as? UIScene, let own = self?.windowScene else { return false }
            return scene === own
        }
        center.addObserver(forName: UIScene.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, ours(note) else { return }
            self.windowHid()
        }
        for name in [UIScene.willEnterForegroundNotification, UIScene.didActivateNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self, ours(note) else { return }
                self.windowCarriesOut(self.windowLife.seen())
            }
        }
        // The person closed it, or iOS let its scene go to free memory: the window that comes back for it is a new one, with a
        // client of its own, so nobody would ever see this one's session, nor its reconnect's.
        center.addObserver(forName: UIScene.didDisconnectNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, ours(note) else { return }
            self.windowCarriesOut(self.windowLife.went())
        }
        // A Mac tapped in the menu of Sill's icon, for this window.
        center.addObserver(forName: IconMenuDoor.knocked, object: nil, queue: .main) { [weak self] note in
            guard let self, ours(note) else { return }
            self.takeIconMenu()
        }
        // The scene's own word, should one of the above never have come: a window on screen is never taken for a hidden one.
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.windowOnScreen else { return }
            self.windowCarriesOut(self.windowLife.seen())
        }
    }

    /// This session's screen is in `window` now (WindowSessionObserver): the scene to follow. Out of every window says
    /// nothing: SwiftUI takes a view out and puts it back, and the scene's own end is what counts.
    func shown(in window: UIWindow?) {
        guard let scene = window?.windowScene else { return }
        guard scene !== windowScene || windowLife.place == .gone else { return }
        windowScene = scene
        windowCarriesOut(windowLife.seen())
        takeIconMenu()              // one tapped before this window had its client
        // One that iOS brings up out of sight says so by its state alone, once it has settled.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.windowScene?.activationState == .background else { return }
            self.windowHid()
        }
    }

    /// Where this window is. Hidden only while its scene says so too: its notifications come a moment before its state
    /// changes, and a window on screen must never count as out of sight.
    var windowPlace: WindowSessionPolicy.Place {
        windowLife.place == .hidden && windowOnScreen ? .shown : windowLife.place
    }

    private var windowOnScreen: Bool {
        guard let state = windowScene?.activationState else { return false }
        return state == .foregroundActive || state == .foregroundInactive
    }

    /// What runs in this window changed, or what keeps it (a session came up, Picture in Picture came or went): a hidden one is
    /// looked at now.
    func windowChanged() {
        guard windowLife.place == .hidden else { return }
        windowCarriesOut(windowLife.look(windowSession, now: ProcessInfo.processInfo.systemUptime))
    }

    private func windowHid() {
        guard windowLife.place == .shown else { return }
        let session = windowSession
        windowCarriesOut(windowLife.hid(session, now: ProcessInfo.processInfo.systemUptime))
        #if DEBUG
        guard !session.idle else { return }
        print("window: out of sight; " + (session.pictureInPicture ? "Picture in Picture keeps its session"
            : session.staysConnected ? "Stay Connected in the Background keeps its session"
            : session.transferring ? "its session goes on while its files do"
            : "its session goes on for \(Int(WindowSessionPolicy.hiddenGrace)) s"))
        #endif
    }

    /// What of this window's runs, and what keeps it out of sight.
    private var windowSession: WindowSessionPolicy.Session {
        WindowSessionPolicy.Session(connected: connected,
                                    busy: connection != nil || remoteDial != nil || pairingDial != nil || searchesNearby,
                                    pictureInPicture: pictureInPictureState.active, staysConnected: Self.keepInBackgroundOn,
                                    transferring: DeviceFilesCopy.movesWait(out: fileOut, incoming: fileIn),
                                    microphone: LiveActivityKeeper.shared.goesOn(self))
    }

    /// The look that is due: by the scene's own state first.
    private func lookAtWindow() {
        if windowOnScreen {
            windowCarriesOut(windowLife.seen())
        } else if windowScene == nil {
            windowCarriesOut(windowLife.went())         // its scene is gone without a word
        } else {
            windowChanged()
        }
    }

    private func windowCarriesOut(_ effects: WindowSessionPolicy.Life.Effects) {
        if let at = effects.lookAt {
            windowLook?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.lookAtWindow() }
            windowLook = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - ProcessInfo.processInfo.systemUptime), execute: work)
        } else if windowLife.due == nil {
            windowLook?.cancel()
            windowLook = nil
        }
        if effects.retire { windowGone() }
        if effects.end { endUnseen() }
        if effects.resume { windowSeen(after: effects.hiddenSince) }
    }

    /// Nobody has seen this window for a while, and nothing keeps it: its session ends from this side, its reconnect
    /// waiting for the window, and so does its search nearby.
    private func endUnseen() {
        #if DEBUG
        if connected { print("window: out of sight for \(Int(WindowSessionPolicy.hiddenGrace)) s: its session ends until it is seen again") }
        #endif
        endSessionInBackground()
        endNearbySearch()
    }

    /// Seen again: the reconnect that waited starts, and one under way when the window went looks at once, the time out
    /// of sight not counted against it. A session still up needs nothing. `hiddenSince` nil: a window that had gone and is
    /// there after all, whose search starts afresh.
    private func windowSeen(after hiddenSince: Double?) {
        if hiddenSince == nil { startBrowsing() }
        guard !connected else { return }
        resumeHeldReconnect()
        if var r = reconnect {
            r.lostAt = WindowSessionPolicy.lostAt(r.lostAt, hiddenSince: hiddenSince, now: ProcessInfo.processInfo.systemUptime)
            r.rowDials = 0
            r.lastRowDialAt = nil
            reconnect = r
        }
        updateDiscovery()
        reconnectIfListed()
    }

    /// The window is gone, and its session with it: as the person's own Disconnect, with nothing that dials, asks, pairs or
    /// searches after it.
    private func windowGone() {
        #if DEBUG
        print("window: gone: " + (connected ? "its session ends" : "no session") + (reconnect != nil || reconnectAtReturn != nil ? ", its reconnect too" : ""))
        #endif
        cancelPairing()
        reconnectAtReturn = nil
        watchedAtLoss = nil
        disconnect()
        stopBrowsing()
    }
}
