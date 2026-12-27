import Foundation
import StreamProtocol

// What a new person picked in the first-time setup and is the Mac's setting, on its way to this session's Mac (SetupCarry has the
// rules, docs/first-run-setup-plan.md): looked at with every kind 16, sent once a connection, settled for good on the Mac's saved
// record. Someone who never saw the setup has no answer kept, and nothing here does anything for them. Main thread.
extension StreamClient {
    /// The answer kept on this device; nil without one.
    static var setupDesktop: Bool? { UserDefaults.standard.object(forKey: SetupPolicy.desktopKey) as? Bool }

    /// This session's Mac answered it before; true for a Mac this device has no record of, which is asked nothing.
    private var setupSettled: Bool { provenMacID.flatMap(savedMac).map { $0.setupSettled == true } ?? true }

    /// A state came: what the answer does now.
    func carrySetup(_ state: HostSettingsState) {
        let own = Self.setupDesktop
        let step = SetupCarry.step(own: own, settled: setupSettled, sent: setupSent, state: state)
        let notice = step == .notice
        if setupKept != notice { setupKept = notice }
        switch step {
        case .send:
            guard let own else { return }
            setupSent = true
            #if DEBUG
            print("setup: the desktop picked goes to the Mac: \(own ? "a Virtual Desktop" : "its own screens")")
            #endif
            send(.changeSettings, payload: Wire.encode(SetupCarry.change(own: own, token: takeSettingsToken())))
        case .settle: settleSetup()
        case .wait, .notice: break
        }
        // The Desktop held for it goes on: a Mac that was just sent a Virtual Desktop shows it by itself, asked again if it does not;
        // every other is asked now.
        if setupSent, own == true, step != .notice {
            if step == .send { releaseDesktop(in: SetupCarry.showsWithin) }
        } else {
            releaseDesktop(in: 0)
        }
    }

    /// This Mac is asked no more: it took the answer, or the notice that it kept its own was closed.
    func settleSetup() {
        if setupKept { setupKept = false }
        guard let id = provenMacID, let i = savedMacs.firstIndex(where: { $0.macID == id }), savedMacs[i].setupSettled != true else { return }
        savedMacs[i].setupSettled = true
        persistSavedMacs()
        #if DEBUG
        print("setup: \(displayName(id)) has a desktop chosen; it is not asked again")
        #endif
    }

    // MARK: A setup that was put off, and one from Settings

    /// Something of this window's is under way that the setup may not cover: a session, one being made or got back, a pairing, or a
    /// link or a file that waits for the person (SetupPolicy.opens).
    var busyForSetup: Bool {
        if connected || session != nil || reconnect != nil || reconnectAtReturn != nil || remoteDial != nil || pairingDial != nil { return true }
        return pairing != .idle || homeAsk != nil || pendingLink != nil || filesShared != nil
    }

    /// The Macs this device is paired with, the last used first, by the names the connect screen has for them; not one that removed
    /// this device or was set up again, which has to be paired again.
    var macsForSetup: [String] {
        savedMacs.filter { $0.revoked != true && $0.newKey != true }
            .sorted { ($0.lastConnectedAt ?? $0.pairedAt) > ($1.lastConnectedAt ?? $1.pairedAt) }
            .map { displayName($0.macID) }
    }

    /// This session's Mac can be asked for its Virtual Desktop now (SetupPolicy.desktopNow).
    var takesDesktopNow: Bool {
        let host = settings.host
        return SetupPolicy.desktopNow(on: settings.displayed?.virtualDesktop, paired: host?.takesVirtualDesktop == true,
                                      available: host?.virtualDesktopState?.available)
    }

    // MARK: The first picture

    /// This device's own first ask for the Desktop, held until the answer has gone out (SetupCarry.holds). True: held.
    func holdsDesktopForSetup() -> Bool {
        guard !setupSent, SetupCarry.holds(own: Self.setupDesktop, settled: setupSettled) else { return false }
        setupHoldsDesktop = true
        releaseDesktop(in: SetupCarry.holdsFor)
        return true
    }

    /// The held ask goes out in `wait` seconds, in place of any later one, if nothing streams by then and nobody chose meanwhile.
    private func releaseDesktop(in wait: Double) {
        guard setupHoldsDesktop else { return }
        setupRelease?.cancel()
        let choices = choicesMade
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.setupHoldsDesktop else { return }
            self.setupHoldsDesktop = false
            guard self.connected, self.active == .none, self.choicesMade == choices else { return }
            self.requestDesktopHeld()
        }
        setupRelease = work
        if wait > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work) } else { work.perform() }
    }

    /// The connection ended or changed: another is asked afresh.
    func resetSetupCarry() {
        setupSent = false
        setupHoldsDesktop = false
        setupRelease?.cancel()
        setupRelease = nil
        if setupKept { setupKept = false }
    }
}
