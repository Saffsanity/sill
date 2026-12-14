import Foundation
// In the app StreamProtocol is its own module; the ledger check (H2) compiles this file together
// with Sources/StreamProtocol/HostSettings.swift as one module, where there is nothing to import.
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// One of the ten settings a device can change on the Mac.
enum SettingsField: CaseIterable, Hashable {
    case maxFPS, bitrate, captureScale, prioritizeSpeed, virtualDisplay, directWireless, sendAudio, virtualDesktop, virtualDesktopApps
    case lockAfterSession
}

extension HostSettingsState {
    /// Whether this Mac takes a Direct Wireless pick on this session: not when it says the session is
    /// not paired (`sessionPaired` false), since it takes the setting only from a paired device
    /// (2026-10-29); a Mac that does not say (nil: an older one) takes it from any session at home.
    /// The ledger's rule 10, and the panel's switch. Away from home the Mac refuses it too, which the
    /// panel knows from the session's route (`StreamClient.remoteRoute`), not from here.
    var takesDirectWireless: Bool { sessionPaired != false }

    /// Whether this Mac takes a Virtual Desktop pick on this session (phase 2b): only from a session it says is paired
    /// (`sessionPaired` true; a Mac with the switch always says), home or away. The ledger's rule 11, and the panel's
    /// switch, which is also off and disabled while the Mac says it cannot make it (`virtualDesktopState.available`).
    var takesVirtualDesktop: Bool { sessionPaired == true }

    /// Whether this Mac opens an app picked from the Apps list on its Virtual Desktop now (2026-11-29): Open Apps on the
    /// Virtual Desktop on, and the stream showing the Virtual Desktop (`virtualDesktopState.shown`, the Mac's own word).
    /// A device that streams the Desktop then closes its Apps list at once (it stays there: the Mac picks nothing), and sends
    /// an app open already as a launch too, not a pick of its window, so the Mac moves that window over. A Mac before it
    /// says neither: never, and the list picks as before.
    /// Whether this Mac takes Lock this Mac when the last device leaves turned off on this session: only from a session it
    /// says is paired (`sessionPaired` true; a Mac with the switch always says). On it takes from any session. The ledger's
    /// rule 12, and the panel's switch. Away from home the Mac refuses off too, which the panel knows from the session's
    /// route (`StreamClient.remoteRoute`), not from here.
    var takesLockOff: Bool { sessionPaired == true }

    var opensAppsOnVirtualDesktop: Bool { settings.virtualDesktopApps == true && virtualDesktopState?.shown == true }
}

extension HostSettingsChange {
    /// The setting fields this change names.
    var fields: [SettingsField] {
        var f: [SettingsField] = []
        if maxFPS != nil { f.append(.maxFPS) }
        if bitrate != nil { f.append(.bitrate) }
        if captureScale != nil { f.append(.captureScale) }
        if prioritizeSpeed != nil { f.append(.prioritizeSpeed) }
        if virtualDisplay != nil { f.append(.virtualDisplay) }
        if directWireless != nil { f.append(.directWireless) }
        if sendAudio != nil { f.append(.sendAudio) }
        if virtualDesktop != nil { f.append(.virtualDesktop) }
        if virtualDesktopApps != nil { f.append(.virtualDesktopApps) }
        if lockAfterSession != nil { f.append(.lockAfterSession) }
        return f
    }

    /// This change's value for `field` alone, without the token.
    func only(_ field: SettingsField) -> HostSettingsChange {
        switch field {
        case .maxFPS: HostSettingsChange(maxFPS: maxFPS)
        case .bitrate: HostSettingsChange(bitrate: bitrate)
        case .captureScale: HostSettingsChange(captureScale: captureScale)
        case .prioritizeSpeed: HostSettingsChange(prioritizeSpeed: prioritizeSpeed)
        case .virtualDisplay: HostSettingsChange(virtualDisplay: virtualDisplay)
        case .directWireless: HostSettingsChange(directWireless: directWireless)
        case .sendAudio: HostSettingsChange(sendAudio: sendAudio)
        case .virtualDesktop: HostSettingsChange(virtualDesktop: virtualDesktop)
        case .virtualDesktopApps: HostSettingsChange(virtualDesktopApps: virtualDesktopApps)
        case .lockAfterSession: HostSettingsChange(lockAfterSession: lockAfterSession)
        }
    }

    /// This change with `other`'s fields added (the token stays this one's).
    func adding(_ other: HostSettingsChange) -> HostSettingsChange {
        HostSettingsChange(token: token, maxFPS: other.maxFPS ?? maxFPS, bitrate: other.bitrate ?? bitrate,
                           captureScale: other.captureScale ?? captureScale,
                           prioritizeSpeed: other.prioritizeSpeed ?? prioritizeSpeed,
                           virtualDisplay: other.virtualDisplay ?? virtualDisplay,
                           directWireless: other.directWireless ?? directWireless,
                           sendAudio: other.sendAudio ?? sendAudio,
                           virtualDesktop: other.virtualDesktop ?? virtualDesktop,
                           virtualDesktopApps: other.virtualDesktopApps ?? virtualDesktopApps,
                           lockAfterSession: other.lockAfterSession ?? lockAfterSession)
    }
}

/// What the Settings panel shows: the Mac's last word on this connection with this device's
/// unanswered picks laid over it, field by field. Pure logic (no UIKit), so it is checked on its
/// own (H2 in docs/ipad-host-settings-plan.md).
///
/// The rules, each of which a model check exercised over thousands of random runs with two
/// devices, the Mac's menu, disconnects and slow hosts:
/// 1. No state on this connection (an older Mac, or not yet): `pick` sends nothing.
/// 2. A pick sends only the fields whose value differs from what is shown, so picking what is
///    shown sends nothing, and tapping back to the Mac's value while another pick for that field
///    is pending does send.
/// 3. Each sent field is held under the pick's token, replacing an older pick for that field.
/// 4. Broadcasts never clear a pick; an answer clears exactly the picks whose token it carries.
///    So a double tap 60 → 120 → 60 never shows 120: the answer to the first finds the field
///    held by the third.
/// 5. A cleared pick whose value differs from the answer's settings was refused: the control
///    goes back to the Mac's value and the caller tells the user.
/// 6. A pick unanswered for the timeout goes back to the Mac's value; a late answer or broadcast
///    still applies normally.
/// 7. Reset on every tear-down, and never persisted: a Mac's settings are only ever the ones it
///    sent on this connection.
/// 8. Nothing is sent on its own: only `pick`, called from a control's action, produces a change.
/// 9. A field this Mac did not report (nil in its state: an older host; Direct Wireless, Send
///    Audio, the Virtual Desktop, Open Apps on the Virtual Desktop and Lock this Mac when the last device leaves) is never sent, so an older host
///    is never asked for what it cannot show. A property of the model, not of the view.
/// 10. Direct Wireless is never sent on a session the Mac says is not paired (`sessionPaired` false:
///    an unpaired key at a door that lets any device in, or a plain door): the Mac takes it only
///    from a paired device, and the panel disables the switch there (`takesDirectWireless`).
/// 11. The Virtual Desktop, and Open Apps on the Virtual Desktop, are sent only on a session the Mac
///    says is paired (`sessionPaired` true, `takesVirtualDesktop`): the Mac takes them from a paired
///    device alone, home or away (phase 2b; 2026-11-29).
/// 12. Lock this Mac when the last device leaves turned off is sent only on a session the Mac says is paired
///    (`takesLockOff`); turned on, on any session. The Mac takes off from a paired device at home alone: away from
///    home the panel holds it back (its switch disabled by the session's route, `StreamClient.remoteRoute`, which
///    the ledger doesn't see), so only a scripted pick (DEBUG's `-SillSettingsScript`) can send it there, and the
///    Mac's refusal puts the switch back, as for Direct Wireless away.
struct SettingsLedger: Equatable {
    /// One field's unanswered pick. `change` names that field only.
    struct Entry: Equatable {
        var change: HostSettingsChange
        var token: Int
        var sentAt: Double
    }

    /// The last state on this connection, `answering` stripped; nil until the Mac has sent one.
    private(set) var host: HostSettingsState?
    /// The latest unanswered pick per field.
    private(set) var pending: [SettingsField: Entry] = [:]

    /// `host.settings` with every pending pick applied; nil while there is no state.
    var displayed: StreamSettings? {
        guard let h = host else { return nil }
        return pending.values.reduce(h.settings) { $1.change.applied(to: $0) }
    }

    /// When the pick for `field` was sent, while it waits for its answer (for the row's spinner).
    func pendingSince(_ field: SettingsField) -> Double? { pending[field]?.sentAt }

    /// A control changed `change`'s fields. Returns the message to send (carrying `token`), or nil
    /// when nothing should go out: no state yet, or every field already shows that value.
    mutating func pick(_ change: HostSettingsChange, token: Int, now: Double) -> HostSettingsChange? {
        guard let shown = displayed else { return nil }
        var out = HostSettingsChange(token: token)
        for field in change.fields {
            // Rule 9: applied(to:) would set the field anyway, and a nil differs from any value.
            if field == .directWireless, shown.directWireless == nil { continue }
            if field == .sendAudio, shown.sendAudio == nil { continue }
            if field == .virtualDesktop, shown.virtualDesktop == nil { continue }
            if field == .virtualDesktopApps, shown.virtualDesktopApps == nil { continue }
            if field == .lockAfterSession, shown.lockAfterSession == nil { continue }
            // Rules 10, 11 and 12: the Mac would refuse it.
            if field == .directWireless, host?.takesDirectWireless == false { continue }
            if field == .virtualDesktop, host?.takesVirtualDesktop != true { continue }
            if field == .virtualDesktopApps, host?.takesVirtualDesktop != true { continue }
            // Rule 12: off only where the Mac takes it.
            if field == .lockAfterSession, change.lockAfterSession == false, host?.takesLockOff != true { continue }
            let single = change.only(field)
            guard single.applied(to: shown) != shown else { continue }
            pending[field] = Entry(change: single, token: token, sentAt: now)
            out = out.adding(single)
        }
        return out.isEmpty ? nil : out
    }

    /// A state arrived from the Mac. Returns the fields this answer refused (empty for a broadcast).
    mutating func receive(_ state: HostSettingsState) -> Set<SettingsField> {
        var s = state
        s.answering = nil
        host = s
        guard let token = state.answering else { return [] }
        var refused: Set<SettingsField> = []
        for (field, entry) in pending where entry.token == token {
            pending[field] = nil
            if entry.change.applied(to: s.settings) != s.settings { refused.insert(field) }
        }
        return refused
    }

    /// Drops the picks older than `timeout` seconds; true if any was dropped.
    mutating func expire(now: Double, timeout: Double) -> Bool {
        let before = pending.count
        pending = pending.filter { now - $0.value.sentAt <= timeout }
        return pending.count != before
    }

    /// The connection ended: nothing of it is kept.
    mutating func reset() {
        host = nil
        pending = [:]
    }
}
