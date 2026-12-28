import Foundation

/// What a new person picks on their iPhone or iPad before any Mac, and is a setting of the Mac's: how it reaches the Mac (Noah,
/// 2026-12-26: "Anything we set up on the phone should be applied to the Mac"; docs/first-run-setup-plan.md, "The desktop"). One
/// setting so far, the Virtual Desktop.
///
/// - **It waits on the device** until a Mac that takes it connects, and stays there afterwards: every Mac of theirs is asked once
///   ("A second Mac you pair later should get the same choices if nobody chose there").
/// - **Only where nobody chose.** A Mac says which of its settings nobody has chosen (kind 16's `unchosen`): not in Sill for Mac's own
///   Settings or menu, nor from any device. A choice made there stays, and a device whose person asked for another says so once.
/// - **An older Mac** says no `unchosen`: it is sent nothing, and nothing is said; the answer waits for it to be updated. A device
///   sends its answer marked (`HostSettingsChange.firstSetup`), only to a Mac that said `unchosen` on this connection, since one that does
///   not know the mark would take it over a person's choice.
/// - **The Mac decides again as it arrives** (`taken`: two devices at once), and then as every change from a device
///   (DeviceSettings.accepted: a paired session alone, on only where it can be made). Nothing about pairing or security can come this
///   way: what is not in `carried` is dropped.
///
/// Pure (Foundation and the wire's types), checked by Tests/checks/setup-carry.
public enum SetupCarry {
    /// The settings that travel so, by the names `unchosen` says them with.
    public static let virtualDesktop = "virtualDesktop"
    public static let carried = [virtualDesktop]
    /// As the Mac's log names it (HostConfig.changes).
    public static func logName(_ name: String) -> String { name == virtualDesktop ? "virtual desktop" : name }

    // MARK: On the device

    public enum Step: Equatable {
        /// Nothing now: no answer to carry, this Mac answered already, a Mac too old to say, not paired yet, or one that cannot make the
        /// desktop now (Screen Recording not allowed yet, another user in front). Asked again at every kind 16.
        case wait
        /// Send the answer (`change`).
        case send
        /// This Mac has a choice, the person's own or one that agrees: never asked again.
        case settle
        /// This Mac kept a choice of its own, which is not the person's: said once, and settled as it is closed.
        case notice
    }

    /// `own`: what the setup kept on this device (true, A Virtual Desktop; false, the Mac's screens alone; nil, nothing picked). `settled`:
    /// this Mac answered before. `sent`: the answer went out on this connection already.
    public static func step(own: Bool?, settled: Bool, sent: Bool, state: HostSettingsState) -> Step {
        guard let own, !settled, state.sessionPaired == true, let unchosen = state.unchosen, let on = state.settings.virtualDesktop else { return .wait }
        guard unchosen.contains(virtualDesktop) else { return own && !on ? .notice : .settle }
        if sent || own && state.virtualDesktopState?.available != true { return .wait }
        return .send
    }

    /// The answer, as kind 17.
    public static func change(own: Bool, token: Int) -> HostSettingsChange {
        var c = HostSettingsChange(token: token, virtualDesktop: own)
        c.firstSetup = true
        return c
    }

    /// The first picture is the desktop the person picked, not a glimpse of the Mac's main screen: a device that would ask for the
    /// Desktop by itself lets the answer go first, `holdsFor` seconds at the most (until the Mac's first kind 16), and once it is
    /// sent leaves the Mac to show it, `showsWithin` seconds before it asks all the same.
    public static func holds(own: Bool?, settled: Bool) -> Bool { own == true && !settled }
    public static let holdsFor = 1.0, showsWithin = 3.0

    // MARK: On the Mac

    /// A device's change with what may come this way: as it is unless it is a first setup's; else its fields nobody has chosen here
    /// (`unchosen`; nil on a host that says none, which then takes nothing) and none that does not travel so. `kept`: the settings asked
    /// for that keep the choice made here.
    public static func taken(_ c: HostSettingsChange, unchosen: [String]?) -> (change: HostSettingsChange, kept: [String]) {
        guard c.firstSetup == true else { return (c, []) }
        var ok = HostSettingsChange(token: c.token)
        ok.firstSetup = true
        guard let v = c.virtualDesktop else { return (ok, []) }
        guard unchosen?.contains(virtualDesktop) == true else { return (ok, [virtualDesktop]) }
        ok.virtualDesktop = v
        return (ok, [])
    }

    /// The Mac shows the desktop at once to the device that turned it on, as it does for a switch in that device's Settings; but never
    /// over the stream of another device connected meanwhile.
    public static func shows(firstSetup: Bool, others: Int) -> Bool { !firstSetup || others == 0 }

    /// Which settings nobody has chosen on this Mac, from the names its app has saved (never its registered defaults).
    public static func unchosen(saved: Set<String>) -> [String] { carried.filter { !saved.contains($0) } }
}
