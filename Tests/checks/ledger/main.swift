// H2: the device ledger (iOSClient/HostSettingsLedger.swift) and the wire types
// (Sources/StreamProtocol/HostSettings.swift), compiled together as one module:
//
//   swiftc -O Sources/StreamProtocol/HostSettings.swift iOSClient/HostSettingsLedger.swift \
//       Tests/checks/ledger/main.swift -o .build/checks/ledger/check && .build/checks/ledger/check [runs]
//
// Ported from the design workflow's d0-protocol-check.swift: deterministic scenarios first, then a
// random model of the host (main actor + one serial network queue, per-connection FIFO TCP) and up
// to three devices with random interleavings — device picks, Mac-menu edits, capability changes,
// disconnects with partially delivered in-flight messages, reconnects, slow hosts that trip the
// device timeout, and a buggy client sending invalid values. Every message crosses a real JSON
// encode/decode. After each run the system is drained and the invariants are checked.
import Foundation

func fail(_ what: String) -> Never { print("FAIL: \(what)"); exit(1) }
func check(_ ok: Bool, _ what: String) { print((ok ? "ok   " : "FAIL ") + what); if !ok { exit(1) } }

let encoder = JSONEncoder()
let decoder = JSONDecoder()
func enc<T: Encodable>(_ v: T) -> Data { try! encoder.encode(v) }
func dec<T: Decodable>(_ t: T.Type, _ d: Data) -> T? { try? decoder.decode(t, from: d) }

/// The host's acceptance rule, as Sources/SillHost/DeviceSettings.swift has it (that file needs
/// SillHostCore, so the model carries a copy; Tests/checks/away-quality checks the real one): Send
/// Audio taken from a device as any switch is (Noah, 2026-10-27; the beta's hosts refused it:
/// `Host.betaSound`), and Direct Wireless only from a paired session, on or off (2026-10-29, the
/// security scan's finding 8; the hosts before took it from any session at home: `Host.anySession`).
/// The Virtual Desktop (phase 2b): only from a session the Mac says is paired (`vdPaired`; never "any session": a Mac with it
/// always says), home or away; on only while it can make it (`virtualDesktopAvailable`), off always. Open Apps on the
/// Virtual Desktop (2026-11-29): only from such a session too, on or off, wherever the Virtual Desktop stands.
func accepted(_ c: HostSettingsChange, virtualDisplayAvailable: Bool, paired: Bool = true, vdPaired: Bool = true,
              virtualDesktopAvailable: Bool = true) -> HostSettingsChange {
    var ok = HostSettingsChange(prioritizeSpeed: c.prioritizeSpeed, directWireless: paired ? c.directWireless : nil, sendAudio: c.sendAudio)
    if let v = c.virtualDesktop, vdPaired, !v || virtualDesktopAvailable { ok.virtualDesktop = v }
    if let v = c.virtualDesktopApps, vdPaired { ok.virtualDesktopApps = v }
    if let v = c.maxFPS, SettingsChoices.maxFPS.contains(v) { ok.maxFPS = v }
    if let v = c.bitrate, SettingsChoices.bitrate.contains(v) { ok.bitrate = v }
    if let v = c.captureScale, SettingsChoices.captureScale.contains(v) { ok.captureScale = v }
    if let v = c.virtualDisplay, !v || virtualDisplayAvailable { ok.virtualDisplay = v }
    return ok
}

// MARK: - Scenarios (deterministic)

let base = StreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false, directWireless: false,
                          sendAudio: nil, virtualDesktop: nil, virtualDesktopApps: nil)
func st(_ s: StreamSettings, answering: Int? = nil, vd: Bool = true, note: String? = nil) -> HostSettingsState {
    HostSettingsState(settings: s, persistent: true, virtualDisplayAvailable: vd, virtualDisplayNote: note, softwareEncoder: false,
                      stream: RunningStream(width: 3024, height: 1898, fps: 60, mbps: 15, onVirtualDisplay: false), answering: answering)
}

do {   // no state yet (an older Mac, or not arrived): nothing is sent
    var l = SettingsLedger()
    check(l.pick(HostSettingsChange(maxFPS: 60), token: 1, now: 0) == nil && l.pending.isEmpty && l.displayed == nil,
          "no state on this connection: a pick sends nothing and shows nothing")
}
do {   // a pick moves at once and is cleared by its answer
    var l = SettingsLedger(); _ = l.receive(st(base))
    let out = l.pick(HostSettingsChange(bitrate: 25_000_000), token: 1, now: 10)
    check(out == HostSettingsChange(token: 1, bitrate: 25_000_000), "a pick sends exactly its field with its token")
    check(l.displayed?.bitrate == 25_000_000 && l.pendingSince(.bitrate) == 10, "the pick shows at once, pending since it was sent")
    var h = base; h.bitrate = 25_000_000
    check(l.receive(st(h)).isEmpty && l.pending[.bitrate] != nil, "the broadcast of the new target keeps the pick pending")
    check(l.receive(st(h, answering: 1)).isEmpty && l.pending.isEmpty && l.displayed?.bitrate == 25_000_000,
          "its answer clears it and the value stays")
}
do {   // picking what is shown sends nothing
    var l = SettingsLedger(); _ = l.receive(st(base))
    check(l.pick(HostSettingsChange(maxFPS: 120), token: 1, now: 0) == nil && l.pending.isEmpty, "picking the shown value sends nothing")
    let mixed = l.pick(HostSettingsChange(maxFPS: 120, bitrate: 8_000_000), token: 2, now: 0)
    check(mixed == HostSettingsChange(token: 2, bitrate: 8_000_000), "a two-field pick sends only the field that differs")
}
do {   // double tap 60 → 120 → 60 before any answer: never shows 120
    var l = SettingsLedger(); _ = l.receive(st(base))
    _ = l.pick(HostSettingsChange(maxFPS: 60), token: 1, now: 0)
    _ = l.pick(HostSettingsChange(maxFPS: 120), token: 2, now: 0.1)
    _ = l.pick(HostSettingsChange(maxFPS: 60), token: 3, now: 0.2)
    var h = base; h.maxFPS = 60; _ = l.receive(st(h)); _ = l.receive(st(h, answering: 1))
    check(l.displayed?.maxFPS == 60, "60 → 120 → 60: the answer to 1 keeps the latest pick")
    h.maxFPS = 120; _ = l.receive(st(h)); let r2 = l.receive(st(h, answering: 2))
    check(l.displayed?.maxFPS == 60 && r2.isEmpty, "60 → 120 → 60: the answer to 2 (120) does not show 120, and is no refusal")
    h.maxFPS = 60; _ = l.receive(st(h)); _ = l.receive(st(h, answering: 3))
    check(l.pending.isEmpty && l.displayed?.maxFPS == 60, "60 → 120 → 60: the answer to 3 settles on 60")
}
do {   // tapping back to the host's value while a pick is pending sends
    var l = SettingsLedger(); _ = l.receive(st(base))
    _ = l.pick(HostSettingsChange(maxFPS: 60), token: 1, now: 0)
    let back = l.pick(HostSettingsChange(maxFPS: 120), token: 2, now: 0.1)
    check(back == HostSettingsChange(token: 2, maxFPS: 120), "back to the host's value while 60 is pending is sent")
    check(l.pick(HostSettingsChange(maxFPS: 120), token: 3, now: 0.2) == nil, "the same value again sends nothing")
}
do {   // a refused toggle snaps back, is reported, and the note says why
    var l = SettingsLedger(); _ = l.receive(st(base, vd: false, note: "Start SillHost with --virtual-display to use it."))
    _ = l.pick(HostSettingsChange(virtualDisplay: true), token: 1, now: 0)
    check(l.displayed?.virtualDisplay == true, "the toggle moves at once")
    let refused = l.receive(st(base, answering: 1, vd: false, note: "Start SillHost with --virtual-display to use it."))
    check(refused == [.virtualDisplay] && l.displayed?.virtualDisplay == false && l.host?.virtualDisplayNote != nil,
          "the refused toggle returns, is reported, and the host's reason is there")
}
do {   // one refused field of two: only it goes back
    var l = SettingsLedger(); _ = l.receive(st(base))
    _ = l.pick(HostSettingsChange(bitrate: 8_000_000, virtualDisplay: true), token: 1, now: 0)
    var h = base; h.bitrate = 8_000_000
    let refused = l.receive(st(h, answering: 1))
    check(refused == [.virtualDisplay] && l.displayed?.bitrate == 8_000_000 && l.displayed?.virtualDisplay == false,
          "a partial refusal: the accepted field stays, the refused one goes back")
}
do {   // a broadcast from elsewhere keeps a pending pick, a later answer settles
    var l = SettingsLedger(); _ = l.receive(st(base))
    _ = l.pick(HostSettingsChange(captureScale: 1), token: 1, now: 0)
    var other = base; other.bitrate = 40_000_000          // the Mac's menu changed another field
    _ = l.receive(st(other))
    check(l.displayed?.captureScale == 1 && l.displayed?.bitrate == 40_000_000, "a broadcast keeps a pending pick and shows the other change")
}
do {   // expiry at the timeout, and a late answer still applies
    var l = SettingsLedger(); _ = l.receive(st(base))
    _ = l.pick(HostSettingsChange(bitrate: 25_000_000), token: 1, now: 100)
    check(!l.expire(now: 104, timeout: 4) && l.pending[.bitrate] != nil, "not expired at exactly the timeout")
    check(l.expire(now: 104.01, timeout: 4) && l.pending.isEmpty && l.displayed?.bitrate == 15_000_000, "expired just past it: back to the Mac's value")
    var h = base; h.bitrate = 25_000_000
    check(l.receive(st(h, answering: 1)).isEmpty && l.displayed?.bitrate == 25_000_000, "a late answer still applies, and is no refusal")
}
do {   // reset forgets everything
    var l = SettingsLedger(); _ = l.receive(st(base)); _ = l.pick(HostSettingsChange(maxFPS: 60), token: 1, now: 0)
    l.reset()
    check(l == SettingsLedger(), "reset forgets the state and the picks")
}
// Direct Wireless Connection, the sixth field (optional: an older host does not report it).
do {   // a state without the key decodes as nil, and rule 9: nothing about it is ever sent to that host
    let old = #"{"settings":{"maxFPS":120,"bitrate":15000000,"captureScale":2,"prioritizeSpeed":false,"virtualDisplay":false},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false}"#
    guard let s = dec(HostSettingsState.self, Data(old.utf8)) else { fail("an older host's state did not decode") }
    check(s.settings.directWireless == nil, "an older host's state (no directWireless key) decodes with the field nil")
    var l = SettingsLedger(); _ = l.receive(s)
    check(l.pick(HostSettingsChange(directWireless: true), token: 1, now: 0) == nil && l.pending.isEmpty && l.displayed?.directWireless == nil,
          "rule 9: pick(directWireless: true) against an older host sends nothing and shows nothing")
    check(l.pick(HostSettingsChange(directWireless: false), token: 2, now: 0) == nil, "rule 9: nor does false")
    let mixed = l.pick(HostSettingsChange(bitrate: 25_000_000, directWireless: true), token: 3, now: 0)
    check(mixed == HostSettingsChange(token: 3, bitrate: 25_000_000) && l.pending[.directWireless] == nil,
          "rule 9: a two-field pick to an older host sends only the field it reported")
}
do {   // on at once, cleared by its answer; the wire carries only the field
    var l = SettingsLedger(); _ = l.receive(st(base))
    let out = l.pick(HostSettingsChange(directWireless: true), token: 1, now: 0)
    check(out == HostSettingsChange(token: 1, directWireless: true), "a Direct Wireless pick sends exactly its field")
    // One encoding, compared with both orders: JSONEncoder without .sortedKeys orders keys by a hash
    // seeded per dictionary, so two encodings of the same value can disagree (run 36222379571).
    let wire = String(data: enc(out!), encoding: .utf8)
    check(wire == #"{"directWireless":true,"token":1}"# || wire == #"{"token":1,"directWireless":true}"#,
          "on the wire: {token, directWireless}")
    var h = base; h.directWireless = true
    check(l.receive(st(h, answering: 1)).isEmpty && l.pending.isEmpty && l.displayed?.directWireless == true, "its answer settles it on")
}
do {   // on → off → on before any answer: never shows off after the first answer
    var l = SettingsLedger(); _ = l.receive(st(base))
    _ = l.pick(HostSettingsChange(directWireless: true), token: 1, now: 0)
    _ = l.pick(HostSettingsChange(directWireless: false), token: 2, now: 0.1)
    _ = l.pick(HostSettingsChange(directWireless: true), token: 3, now: 0.2)
    var h = base; h.directWireless = true; _ = l.receive(st(h)); _ = l.receive(st(h, answering: 1))
    check(l.displayed?.directWireless == true, "on → off → on: after the answer to 1 it shows on")
    h.directWireless = false; _ = l.receive(st(h))
    check(l.displayed?.directWireless == true, "on → off → on: the broadcast of off does not show off")
    let r2 = l.receive(st(h, answering: 2))
    check(l.displayed?.directWireless == true && r2.isEmpty, "on → off → on: the answer to 2 (off) does not show off, and is no refusal")
    h.directWireless = true; _ = l.receive(st(h)); _ = l.receive(st(h, answering: 3))
    check(l.pending.isEmpty && l.displayed?.directWireless == true, "on → off → on: the answer to 3 settles on")
}
do {   // refused: the switch goes back and the caller is told
    var l = SettingsLedger(); _ = l.receive(st(base))
    _ = l.pick(HostSettingsChange(directWireless: true), token: 1, now: 0)
    let refused = l.receive(st(base, answering: 1))
    check(refused == [.directWireless] && l.displayed?.directWireless == false, "a refused Direct Wireless pick goes back and is reported")
}
do {   // unanswered: back at the timeout; a late answer still applies
    var l = SettingsLedger(); _ = l.receive(st(base))
    _ = l.pick(HostSettingsChange(directWireless: true), token: 1, now: 100)
    check(!l.expire(now: 104, timeout: 4) && l.displayed?.directWireless == true, "Direct Wireless: not expired at exactly the timeout")
    check(l.expire(now: 104.01, timeout: 4) && l.displayed?.directWireless == false, "Direct Wireless: expired just past it, back to off")
    var h = base; h.directWireless = true
    check(l.receive(st(h, answering: 1)).isEmpty && l.displayed?.directWireless == true, "Direct Wireless: a late answer still applies")
}
// Direct Wireless only from a paired session (2026-10-29, the security scan's finding 8): the Mac's
// state says whether this session is paired (`sessionPaired`), and the ledger's rule 10 never sends
// Direct Wireless where it says not; the panel disables the switch there (`takesDirectWireless`).
do {   // rule 10: a session the Mac says is not paired never sends it, on or off; the rest of a pick still goes
    var unpaired = st(base); unpaired.sessionPaired = false
    let wire = String(data: enc(unpaired), encoding: .utf8)!
    var l = SettingsLedger(); _ = l.receive(dec(HostSettingsState.self, Data(wire.utf8))!)
    check(wire.contains(#""sessionPaired":false"#) && l.host?.sessionPaired == false && l.host?.takesDirectWireless == false,
          "sessionPaired false crosses the wire, and this Mac takes no Direct Wireless pick on this session")
    check(l.pick(HostSettingsChange(directWireless: true), token: 1, now: 0) == nil && l.pending.isEmpty && l.displayed?.directWireless == false,
          "rule 10: pick(directWireless: true) on an unpaired session sends nothing and shows nothing")
    let mixed = l.pick(HostSettingsChange(bitrate: 25_000_000, directWireless: true), token: 2, now: 0)
    check(mixed == HostSettingsChange(token: 2, bitrate: 25_000_000) && l.pending[.directWireless] == nil && l.pending[.bitrate] != nil,
          "rule 10: a two-field pick on it sends the other field alone")
    var on = unpaired; on.settings.directWireless = true
    var o = SettingsLedger(); _ = o.receive(on)
    check(o.pick(HostSettingsChange(directWireless: false), token: 1, now: 0) == nil && o.displayed?.directWireless == true,
          "rule 10: nor off: the Mac refuses it both ways from an unpaired session")
}
do {   // a paired session, and a Mac that does not say: sent, as before
    var paired = st(base); paired.sessionPaired = true
    var l = SettingsLedger(); _ = l.receive(dec(HostSettingsState.self, enc(paired))!)
    check(l.host?.sessionPaired == true && l.host?.takesDirectWireless == true
          && l.pick(HostSettingsChange(directWireless: true), token: 1, now: 0) == HostSettingsChange(token: 1, directWireless: true),
          "a paired session sends Direct Wireless")
    var n = SettingsLedger(); _ = n.receive(st(base))
    check(n.host?.sessionPaired == nil && n.host?.takesDirectWireless == true
          && n.pick(HostSettingsChange(directWireless: true), token: 1, now: 0) == HostSettingsChange(token: 1, directWireless: true),
          "a Mac from before 2026-10-29 (no sessionPaired) is sent it, as before: it takes it from any session at home")
    check(!String(data: enc(st(base)), encoding: .utf8)!.contains("sessionPaired"), "a state without it leaves the key out")
    let old = #"{"settings":{"maxFPS":120,"bitrate":15000000,"captureScale":2,"prioritizeSpeed":false,"virtualDisplay":false,"directWireless":false},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false}"#
    check(dec(HostSettingsState.self, Data(old.utf8))?.sessionPaired == nil, "an older Mac's state decodes with sessionPaired nil")
}
do {   // paired during the session (Pair This iPad… at an open door): the Mac's next state says so, and the pick goes
    var s = st(base); s.sessionPaired = false
    var l = SettingsLedger(); _ = l.receive(s)
    check(l.pick(HostSettingsChange(directWireless: true), token: 1, now: 0) == nil, "unpaired: nothing sent")
    s.sessionPaired = true; _ = l.receive(s)
    check(l.pick(HostSettingsChange(directWireless: true), token: 2, now: 0) == HostSettingsChange(token: 2, directWireless: true),
          "paired during the session: the Mac's next state says so, and the pick goes")
}
do {   // the host's rule, and a device without rule 10 (older, or a test client) answered with the Mac's value
    for v in [true, false] {
        let c = HostSettingsChange(maxFPS: 60, directWireless: v)
        check(accepted(c, virtualDisplayAvailable: true, paired: false) == HostSettingsChange(maxFPS: 60),
              "the model host: Direct Wireless \(v ? "on" : "off") refused from an unpaired session, the rest of the change taken")
        check(accepted(c, virtualDisplayAvailable: true, paired: true) == HostSettingsChange(maxFPS: 60, directWireless: v),
              "…and taken from a paired one")
    }
    var l = SettingsLedger(); _ = l.receive(st(base))     // as an older device reads the state: no sessionPaired
    _ = l.pick(HostSettingsChange(directWireless: true), token: 1, now: 0)
    var answer = st(base, answering: 1); answer.sessionPaired = false
    check(l.receive(answer) == [.directWireless] && l.displayed?.directWireless == false,
          "an older device's pick from an unpaired session: refused, reported, and the switch goes back")
}
// The Virtual Desktop, the eighth field (phase 2b): optional (a host before 2b does not report it; `base` is one), and only
// from a session the Mac says is paired (rule 11), home or away.
do {   // rule 9: a host without it is never sent it
    var l = SettingsLedger(); var paired = st(base); paired.sessionPaired = true; _ = l.receive(paired)
    check(l.pick(HostSettingsChange(virtualDesktop: true), token: 1, now: 0) == nil && l.pending.isEmpty && l.displayed?.virtualDesktop == nil,
          "rule 9: pick(virtualDesktop: true) against a host without it sends nothing and shows nothing")
    let mixed = l.pick(HostSettingsChange(bitrate: 25_000_000, virtualDesktop: true), token: 2, now: 0)
    check(mixed == HostSettingsChange(token: 2, bitrate: 25_000_000) && l.pending[.virtualDesktop] == nil, "rule 9: a two-field pick sends the other alone")
    let old = #"{"settings":{"maxFPS":120,"bitrate":15000000,"captureScale":2,"prioritizeSpeed":false,"virtualDisplay":false,"directWireless":false,"sendAudio":false},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false,"sessionPaired":true}"#
    let o = dec(HostSettingsState.self, Data(old.utf8))
    check(o?.settings.virtualDesktop == nil && o?.virtualDesktopState == nil, "a state from before 2b decodes with both nil")
}
do {   // rule 11: only on a session the Mac says is paired; on at once and settled by its answer; refused, back
    var vdBase = base; vdBase.virtualDesktop = false
    var unpaired = st(vdBase); unpaired.sessionPaired = false
    unpaired.virtualDesktopState = VirtualDesktopState(available: true, shown: false)
    var u = SettingsLedger(); _ = u.receive(dec(HostSettingsState.self, enc(unpaired))!)
    check(u.host?.takesVirtualDesktop == false && u.pick(HostSettingsChange(virtualDesktop: true), token: 1, now: 0) == nil && u.pending.isEmpty,
          "rule 11: an unpaired session sends no Virtual Desktop pick")
    var on = unpaired; on.settings.virtualDesktop = true
    var uo = SettingsLedger(); _ = uo.receive(on)
    check(uo.pick(HostSettingsChange(virtualDesktop: false), token: 1, now: 0) == nil && uo.displayed?.virtualDesktop == true,
          "rule 11: nor off: the Mac refuses it both ways from an unpaired session")
    var none = st(vdBase)
    var n = SettingsLedger(); _ = n.receive(none)
    check(n.host?.sessionPaired == nil && n.host?.takesVirtualDesktop == false && n.pick(HostSettingsChange(virtualDesktop: true), token: 1, now: 0) == nil,
          "rule 11: a Mac that does not say a session is paired is sent none either (a Mac with the switch always says)")
    none.sessionPaired = true
    var l = SettingsLedger(); _ = l.receive(dec(HostSettingsState.self, enc(none))!)
    let out = l.pick(HostSettingsChange(virtualDesktop: true), token: 3, now: 0)
    check(out == HostSettingsChange(token: 3, virtualDesktop: true) && l.displayed?.virtualDesktop == true && l.pendingSince(.virtualDesktop) == 0,
          "a paired session sends exactly its field, and it shows at once")
    let wire = String(data: enc(out!), encoding: .utf8)
    check(wire == #"{"token":3,"virtualDesktop":true}"# || wire == #"{"virtualDesktop":true,"token":3}"#, "on the wire: {token, virtualDesktop}")
    var h = none; h.settings.virtualDesktop = true; h.answering = 3
    check(l.receive(h).isEmpty && l.pending.isEmpty && l.displayed?.virtualDesktop == true, "its answer settles it on")
    var r = SettingsLedger(); _ = r.receive(none)
    _ = r.pick(HostSettingsChange(virtualDesktop: true), token: 1, now: 0)
    var refusedState = none; refusedState.answering = 1
    check(r.receive(refusedState) == [.virtualDesktop] && r.displayed?.virtualDesktop == false,
          "refused (the Mac cannot make it now): back to off, and reported")
    var x = SettingsLedger(); _ = x.receive(none)
    _ = x.pick(HostSettingsChange(virtualDesktop: true), token: 1, now: 100)
    check(!x.expire(now: 104, timeout: 4) && x.expire(now: 104.01, timeout: 4) && x.displayed?.virtualDesktop == false,
          "unanswered: back to off just past the timeout")
    check(accepted(HostSettingsChange(virtualDesktop: true), virtualDisplayAvailable: true, vdPaired: false) == HostSettingsChange()
          && accepted(HostSettingsChange(virtualDesktop: true), virtualDisplayAvailable: true, virtualDesktopAvailable: false) == HostSettingsChange()
          && accepted(HostSettingsChange(virtualDesktop: false), virtualDisplayAvailable: true, virtualDesktopAvailable: false) == HostSettingsChange(virtualDesktop: false),
          "the model host: refused unpaired, on refused where it cannot be made, off always taken")
}
// Open Apps on the Virtual Desktop, the ninth field (2026-11-29): optional (a host before it, 2b's among them, does not report
// it), set as the Virtual Desktop's own switch (rules 9 and 11), and with the stream showing the Virtual Desktop it says the
// Apps list opens apps there (`opensAppsOnVirtualDesktop`).
do {   // rule 9: a host without it (a 2b host: the switch, not this) is never sent it
    var vdOnly = base; vdOnly.virtualDesktop = true
    var paired = st(vdOnly); paired.sessionPaired = true
    paired.virtualDesktopState = VirtualDesktopState(available: true, shown: true)
    var l = SettingsLedger(); _ = l.receive(dec(HostSettingsState.self, enc(paired))!)
    check(l.pick(HostSettingsChange(virtualDesktopApps: false), token: 1, now: 0) == nil && l.pending.isEmpty && l.displayed?.virtualDesktopApps == nil,
          "rule 9: pick(virtualDesktopApps: false) against a host of the Virtual Desktop before it sends nothing and shows nothing")
    let mixed = l.pick(HostSettingsChange(maxFPS: 60, virtualDesktopApps: false), token: 2, now: 0)
    check(mixed == HostSettingsChange(token: 2, maxFPS: 60) && l.pending[.virtualDesktopApps] == nil, "rule 9: a two-field pick sends the other alone")
    check(l.host?.opensAppsOnVirtualDesktop == false, "a host before it never opens apps on its Virtual Desktop, shown or not: the Apps list picks as before")
    let old = #"{"settings":{"maxFPS":120,"bitrate":15000000,"captureScale":2,"prioritizeSpeed":false,"virtualDisplay":false,"directWireless":false,"sendAudio":false,"virtualDesktop":true},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false,"sessionPaired":true,"virtualDesktopState":{"available":true,"shown":true}}"#
    let o = dec(HostSettingsState.self, Data(old.utf8))
    check(o?.settings.virtualDesktopApps == nil && o?.settings.virtualDesktop == true && o?.opensAppsOnVirtualDesktop == false,
          "a 2b host's state decodes with it nil, the switch on, and no apps opened there")
}
do {   // rule 11: only on a session the Mac says is paired; on at once and settled by its answer; refused, back
    var appsBase = base; appsBase.virtualDesktop = true; appsBase.virtualDesktopApps = true
    var unpaired = st(appsBase); unpaired.sessionPaired = false
    unpaired.virtualDesktopState = VirtualDesktopState(available: true, shown: true)
    var u = SettingsLedger(); _ = u.receive(dec(HostSettingsState.self, enc(unpaired))!)
    check(u.pick(HostSettingsChange(virtualDesktopApps: false), token: 1, now: 0) == nil && u.pending.isEmpty && u.displayed?.virtualDesktopApps == true,
          "rule 11: an unpaired session sends no Open Apps on the Virtual Desktop pick")
    check(u.host?.opensAppsOnVirtualDesktop == true, "…yet its Apps list opens apps there all the same (the Mac's switch, any device's launch)")
    var none = st(appsBase); none.virtualDesktopState = VirtualDesktopState(available: true, shown: false)
    var n = SettingsLedger(); _ = n.receive(none)
    check(n.pick(HostSettingsChange(virtualDesktopApps: false), token: 1, now: 0) == nil, "rule 11: nor on a session the Mac does not say is paired")
    none.sessionPaired = true
    var l = SettingsLedger(); _ = l.receive(dec(HostSettingsState.self, enc(none))!)
    let out = l.pick(HostSettingsChange(virtualDesktopApps: false), token: 4, now: 0)
    check(out == HostSettingsChange(token: 4, virtualDesktopApps: false) && l.displayed?.virtualDesktopApps == false
          && l.displayed?.virtualDesktop == true && l.pendingSince(.virtualDesktopApps) == 0,
          "a paired session sends exactly its field, it shows at once, and the Virtual Desktop's switch stays")
    let wire = String(data: enc(out!), encoding: .utf8)
    check(wire == #"{"token":4,"virtualDesktopApps":false}"# || wire == #"{"virtualDesktopApps":false,"token":4}"#, "on the wire: {token, virtualDesktopApps}")
    var h = none; h.settings.virtualDesktopApps = false; h.answering = 4
    check(l.receive(h).isEmpty && l.pending.isEmpty && l.displayed?.virtualDesktopApps == false, "its answer settles it off")
    var r = SettingsLedger(); _ = r.receive(none)
    _ = r.pick(HostSettingsChange(virtualDesktopApps: false), token: 1, now: 0)
    var refusedState = none; refusedState.answering = 1
    check(r.receive(refusedState) == [.virtualDesktopApps] && r.displayed?.virtualDesktopApps == true, "refused: back to on, and reported")
    var both = SettingsLedger(); _ = both.receive(none)
    let two = both.pick(HostSettingsChange(virtualDesktop: false, virtualDesktopApps: false), token: 5, now: 0)
    check(two == HostSettingsChange(token: 5, virtualDesktop: false, virtualDesktopApps: false) && both.pending.count == 2,
          "both switches in one pick: each held apart")
    check(accepted(HostSettingsChange(virtualDesktopApps: true), virtualDisplayAvailable: true, vdPaired: false) == HostSettingsChange()
          && accepted(HostSettingsChange(virtualDesktopApps: true), virtualDisplayAvailable: true, virtualDesktopAvailable: false)
             == HostSettingsChange(virtualDesktopApps: true),
          "the model host: refused unpaired, taken wherever the Virtual Desktop stands")
}
do {   // the Apps list on the Virtual Desktop: the switch on and the stream showing it, both the Mac's word
    var s = base; s.virtualDesktop = true
    for (apps, shown, opens) in [(true, true, true), (false, true, false), (true, false, false), (nil, true, false), (false, false, false)] as [(Bool?, Bool, Bool)] {
        s.virtualDesktopApps = apps
        var state = st(s); state.virtualDesktopState = VirtualDesktopState(available: true, shown: shown)
        check(dec(HostSettingsState.self, enc(state))?.opensAppsOnVirtualDesktop == opens,
              "apps \(apps.map { $0 ? "on" : "off" } ?? "not said"), the Virtual Desktop \(shown ? "shown" : "not shown"): \(opens ? "opened there" : "picked as before")")
    }
    s.virtualDesktopApps = true
    check(st(s).opensAppsOnVirtualDesktop == false, "no Virtual Desktop state at all: picked as before")
}
// Fill the Picture, the tenth field (issue #518): optional (a host before it does not report it), any session's to set.
do {
    var l = SettingsLedger(); _ = l.receive(dec(HostSettingsState.self, enc(st(base)))!)
    check(l.pick(.fillPicture(false), token: 1, now: 0) == nil && l.pending.isEmpty && l.displayed?.fillPicture == nil,
          "rule 9: a pick of Fill the Picture against a host before it sends nothing and shows nothing")
    var fills = base; fills.fillPicture = true
    var unpaired = st(fills); unpaired.sessionPaired = false
    var u = SettingsLedger(); _ = u.receive(dec(HostSettingsState.self, enc(unpaired))!)
    check(u.pick(.fillPicture(true), token: 1, now: 0) == nil, "a pick of what shows sends nothing")
    let out = u.pick(.fillPicture(false), token: 2, now: 0)
    var wants = HostSettingsChange(token: 2); wants.fillPicture = false
    check(out == wants && u.displayed?.fillPicture == false && u.pendingSince(.fillPicture) == 0 && u.pending.count == 1,
          "from any session, an unpaired one too: exactly its field, shown at once")
    var h = unpaired; h.settings.fillPicture = false; h.answering = 2
    check(u.receive(h).isEmpty && u.pending.isEmpty && u.displayed?.fillPicture == false, "its answer settles it off")
    var both = HostSettingsChange(maxFPS: 60); both.fillPicture = true
    let two = u.pick(both, token: 3, now: 1)
    check(two?.fillPicture == true && two?.maxFPS == 60 && u.pending.count == 2, "with another setting in one pick: both sent, each held apart")
    var refused = h; refused.answering = 3
    check(u.receive(refused) == [.fillPicture, .maxFPS] && u.displayed?.fillPicture == false, "refused: back, and reported")
    check(HostSettingsChange(virtualDisplay: true).fields == [.virtualDisplay] && HostSettingsChange.fillPicture(true).fields == [.fillPicture]
          && SettingsField.allCases.count == 11, "eleven settings, each its own field")
    check(HostSettingsChange.fillPicture(true).adding(.fillPicture(false)).fillPicture == false
          && HostSettingsChange.fillPicture(false).adding(HostSettingsChange(maxFPS: 60)).fillPicture == false, "adding: the newer pick's, and kept beside another's")
}
// HDR, the eleventh field: optional (a Mac that can't stream it does not report it), a paired session's alone.
do {
    // On a paired session, so that rule 9 alone holds it back and not rule 11.
    var without = st(base); without.sessionPaired = true
    var l = SettingsLedger(); _ = l.receive(dec(HostSettingsState.self, enc(without))!)
    check(l.pick(.hdr("pq"), token: 1, now: 0) == nil && l.pending.isEmpty, "rule 9: HDR against a Mac that does not report it sends nothing")
    var can = base; can.hdr = "off"
    for paired in [nil, false] as [Bool?] {
        var s = st(can); s.sessionPaired = paired
        var u = SettingsLedger(); _ = u.receive(dec(HostSettingsState.self, enc(s))!)
        check(u.pick(.hdr("pq"), token: 1, now: 0) == nil && u.displayed?.hdr == "off", "rule 11: HDR on a session not said to be paired sends nothing")
    }
    var s = st(can); s.sessionPaired = true
    var u = SettingsLedger(); _ = u.receive(dec(HostSettingsState.self, enc(s))!)
    check(u.pick(.hdr("off"), token: 1, now: 0) == nil, "a pick of what shows sends nothing")
    var wants = HostSettingsChange(token: 2); wants.hdr = "pq"
    check(u.pick(.hdr("pq"), token: 2, now: 0) == wants && u.displayed?.hdr == "pq" && u.pendingSince(.hdr) == 0, "exactly its field, shown at once")
    s.answering = 2
    check(u.receive(s) == [.hdr] && u.displayed?.hdr == "off", "refused: back, and reported")
    check(HostSettingsChange.hdr("pq").fields == [.hdr] && HostSettingsChange.hdr("pq").adding(.hdr("off")).hdr == "off"
          && HostSettingsChange.hdr("pq").adding(HostSettingsChange(maxFPS: 60)).hdr == "pq", "its own field; adding: the newer pick's, and kept beside another's")
}
// Send Audio, the seventh field (optional: a host without sound does not report it; `base` is one).
do {   // rule 9: a host without sound is never sent it
    var l = SettingsLedger(); _ = l.receive(st(base))
    check(l.pick(HostSettingsChange(sendAudio: true), token: 1, now: 0) == nil && l.pending.isEmpty && l.displayed?.sendAudio == nil,
          "rule 9: pick(sendAudio: true) against a host without sound sends nothing and shows nothing")
    let mixed = l.pick(HostSettingsChange(bitrate: 25_000_000, sendAudio: true), token: 2, now: 0)
    check(mixed == HostSettingsChange(token: 2, bitrate: 25_000_000) && l.pending[.sendAudio] == nil,
          "rule 9: a two-field pick to it sends only the field it reported")
    let old = #"{"settings":{"maxFPS":120,"bitrate":15000000,"captureScale":2,"prioritizeSpeed":false,"virtualDisplay":false,"directWireless":false},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false}"#
    check(dec(HostSettingsState.self, Data(old.utf8))?.settings.sendAudio == nil, "a state without the key (Sill for Mac 0.3.1) decodes with it nil")
}
do {   // on at once, cleared by its answer; refused, back; on → off → on; unanswered, back at the timeout
    var withSound = base; withSound.sendAudio = false
    var l = SettingsLedger(); _ = l.receive(st(withSound))
    let out = l.pick(HostSettingsChange(sendAudio: true), token: 1, now: 0)
    check(out == HostSettingsChange(token: 1, sendAudio: true) && l.displayed?.sendAudio == true, "a Send Audio pick sends exactly its field and shows at once")
    let wire = String(data: enc(out!), encoding: .utf8)
    check(wire == #"{"sendAudio":true,"token":1}"# || wire == #"{"token":1,"sendAudio":true}"#, "on the wire: {token, sendAudio}")
    var h = withSound; h.sendAudio = true
    check(l.receive(st(h, answering: 1)).isEmpty && l.pending.isEmpty && l.displayed?.sendAudio == true, "its answer settles it on")
    var r = SettingsLedger(); _ = r.receive(st(withSound))
    _ = r.pick(HostSettingsChange(sendAudio: true), token: 1, now: 0)
    check(r.receive(st(withSound, answering: 1)) == [.sendAudio] && r.displayed?.sendAudio == false,
          "a refused Send Audio pick (a host from the beta, 2026-10-20 to 27, refuses every device's) goes back and is reported")
    var t = SettingsLedger(); _ = t.receive(st(withSound))
    _ = t.pick(HostSettingsChange(sendAudio: true), token: 1, now: 0)
    _ = t.pick(HostSettingsChange(sendAudio: false), token: 2, now: 0.1)
    _ = t.pick(HostSettingsChange(sendAudio: true), token: 3, now: 0.2)
    _ = t.receive(st(h, answering: 1)); var off = h; off.sendAudio = false; _ = t.receive(st(off, answering: 2))
    check(t.displayed?.sendAudio == true, "on → off → on: the answer to 2 (off) does not show off")
    var x = SettingsLedger(); _ = x.receive(st(withSound))
    _ = x.pick(HostSettingsChange(sendAudio: true), token: 1, now: 100)
    check(!x.expire(now: 104, timeout: 4) && x.expire(now: 104.01, timeout: 4) && x.displayed?.sendAudio == false,
          "Send Audio unanswered: back to off just past the timeout")
}
do {   // wire shapes and tolerance
    let change = HostSettingsChange(token: 7, bitrate: 25_000_000)
    print("     change: " + String(data: enc(change), encoding: .utf8)!)
    encoder.outputFormatting = [.sortedKeys]
    print("     state:  " + String(data: enc(st(base)), encoding: .utf8)!)
    encoder.outputFormatting = []
    check(String(data: enc(HostSettingsChange(bitrate: 1)), encoding: .utf8) == #"{"bitrate":1}"#, "nil fields are left out of the JSON")
    let newer = #"{"settings":{"maxFPS":60,"bitrate":8000000,"captureScale":1,"prioritizeSpeed":true,"virtualDisplay":false,"later":true},"persistent":false,"virtualDisplayAvailable":false,"softwareEncoder":false,"editable":false,"stream":{"width":1,"height":2,"fps":60,"mbps":8,"onVirtualDisplay":false,"codec":"x"},"answering":3}"#
    check(dec(HostSettingsState.self, Data(newer.utf8))?.answering == 3, "a newer host's extra keys are ignored")
    check(dec(HostSettingsChange.self, Data(#"{"bitrate":8000000}"#.utf8))?.token == nil, "a change without a token decodes (test clients)")
    check(dec(HostSettingsChange.self, Data(#"{"token":2,"bitrate":8000000,"sharpen":3}"#.utf8))?.bitrate == 8_000_000, "a newer device's extra keys are ignored")
    check(dec(HostSettingsChange.self, Data(#"{"captureScale":1}"#.utf8))?.captureScale == 1.0, "an integer capture scale decodes as 1.0")
    check(dec(HostSettingsChange.self, Data("{".utf8)) == nil, "a malformed change is dropped")
    check(dec(HostSettingsState.self, Data(#"{"settings":{"maxFPS":60}}"#.utf8)) == nil, "a state missing a required key fails to decode")
    check(QualityPreset.title(forBitrate: 12_000_000) == "Custom — 12 Mbps" && QualityPreset.title(forBitrate: 8_500_000) == "Custom — 8.5 Mbps"
          && QualityPreset.balanced.title == "Balanced — 15 Mbps", "preset titles as the Mac shows them")
}

do {   // the presets (2026-09-24): Maximum is Pro, Ultra and Extreme are new; the raw values are the bitrates.
       // The merge with remote access (2026-09-25) adds Low (4 Mbps) first: seven presets.
       // Very Low (2026-12-28) before it, whose title is what it takes at its 30 fps: eight.
    let presets: [(QualityPreset, Int, String)] = [
        (.veryLow, 1_500_000, "Very Low — 0.75 Mbps"), (.low, 4_000_000, "Low — 4 Mbps"),
        (.efficient, 8_000_000, "Efficient — 8 Mbps"), (.balanced, 15_000_000, "Balanced — 15 Mbps"),
        (.high, 25_000_000, "High — 25 Mbps"), (.pro, 40_000_000, "Pro — 40 Mbps"),
        (.ultra, 80_000_000, "Ultra — 80 Mbps"), (.extreme, 150_000_000, "Extreme — 150 Mbps")]
    check(QualityPreset.allCases == presets.map(\.0), "eight presets, in ascending order: " + QualityPreset.allCases.map(\.title).joined(separator: ", "))
    check(SettingsChoices.bitrate == presets.map(\.1), "a device may pick exactly the eight bitrates: \(SettingsChoices.bitrate)")
    for (preset, raw, title) in presets {
        check(preset.rawValue == raw && QualityPreset(rawValue: raw) == preset && preset.title == title
              && QualityPreset.title(forBitrate: raw) == title, "\(title): raw value \(raw) and title")
        // The ledger round trip of this raw value, every message through JSON, from a Mac on
        // Balanced (on Efficient for Balanced itself, so the pick changes something).
        var from = base
        if raw == base.bitrate { from.bitrate = 8_000_000 }
        var l = SettingsLedger()
        _ = l.receive(dec(HostSettingsState.self, enc(st(from)))!)
        guard let out = l.pick(HostSettingsChange(bitrate: raw), token: 1, now: 0) else { fail("\(title): the pick sent nothing") }
        let json = String(data: enc(out), encoding: .utf8)!
        let wire = dec(HostSettingsChange.self, Data(json.utf8))
        check(out == HostSettingsChange(token: 1, bitrate: raw) && wire == out && l.displayed?.bitrate == raw,
              "\(title): the pick sends \(json) and shows at once")
        check(accepted(wire!, virtualDisplayAvailable: true) == HostSettingsChange(bitrate: raw), "\(title): the host accepts it")
        var h = from; h.bitrate = raw
        let answer = dec(HostSettingsState.self, enc(st(h, answering: 1)))!
        check(answer.settings.bitrate == raw && l.receive(answer).isEmpty && l.pending.isEmpty && l.displayed == h,
              "\(title): the answer carries \(raw), clears the pick, no refusal")
    }
    check(QualityPreset(rawValue: 40_000_000)?.name == "Pro", "40 Mbps is Pro (a stored 40 Mbps needs no migration)")
    check(QualityPreset.title(forBitrate: 100_000_000) == "Custom — 100 Mbps" && QualityPreset.title(forBitrate: 200_000_000) == "Custom — 200 Mbps",
          "the old cap and the new one are Custom values, set only on the Mac")
    for bad in [12_000_000, 100_000_000, 200_000_000, 250_000_000] {
        check(accepted(HostSettingsChange(bitrate: bad), virtualDisplayAvailable: true).bitrate == nil, "a device's \(bad) is refused: not a preset")
    }
    for raw in [1_500_000, 80_000_000, 150_000_000] {   // a host from before this change knows 8, 15, 25 and 40 only
        var l = SettingsLedger(); _ = l.receive(st(base))
        _ = l.pick(HostSettingsChange(bitrate: raw), token: 1, now: 0)
        check(l.receive(st(base, answering: 1)) == [.bitrate] && l.displayed?.bitrate == 15_000_000,
              "an older host refuses \(raw): reported as a refusal, the row goes back to 15 Mbps")
    }
    var fast = base; fast.bitrate = 150_000_000
    var s = st(fast); s.stream = RunningStream(width: 3024, height: 1898, fps: 120, mbps: 300, onVirtualDisplay: false)
    check(dec(HostSettingsState.self, enc(s)) == s, "a state with Extreme at 120 fps (300 Mbps) round-trips")
    check(QualityPreset.fastLinkNote == "Ultra and Extreme need the USB cable or very fast Wi\u{2011}Fi; if the picture lags, step down.",
          "the footer sentence: " + QualityPreset.fastLinkNote)
}

// Remote access's step 7: the Low preset (4 Mbps), first of the presets on both sides.
do {
    check(QualityPreset.allCases.dropFirst().first == .low && QualityPreset.low.title == "Low — 4 Mbps", "Low comes after Very Low, titled as the Mac's menu shows it")
    check(SettingsChoices.bitrate == [1_500_000, 4_000_000, 8_000_000, 15_000_000, 25_000_000, 40_000_000, 80_000_000, 150_000_000], "a device may pick Low")
    var l = SettingsLedger(); _ = l.receive(st(base))
    check(l.pick(HostSettingsChange(bitrate: 4_000_000), token: 1, now: 0) == HostSettingsChange(token: 1, bitrate: 4_000_000), "a Low pick sends its field")
    var h = base; h.bitrate = 4_000_000
    check(l.receive(st(h, answering: 1)).isEmpty && l.displayed?.bitrate == 4_000_000, "a host with Low applies it")
    var o = SettingsLedger(); _ = o.receive(st(base))
    _ = o.pick(HostSettingsChange(bitrate: 4_000_000), token: 1, now: 0)
    let refused = o.receive(st(base, answering: 1))    // an older host: 4 Mbps is not one of its choices
    check(refused == [.bitrate] && o.displayed?.bitrate == 15_000_000, "an older host refuses Low: the panel goes back and says so")
}

// MARK: - The random model

struct RNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}

enum MainEvent { case handle(conn: Int, payload: Data, touched: [SettingsField]), sendCatalog(conn: Int) }
enum NetEvent { case send(conn: Int, Data), ready(conn: Int), fromClient(conn: Int, Data, [SettingsField]), closed(conn: Int) }

final class Host {
    var target: StreamSettings
    let virtualDisplayAvailable: Bool
    let persistent: Bool
    /// A host from before Direct Wireless: its state has no such key and it ignores the field.
    let old: Bool
    /// A host without sound (every Sill for Mac before the sound, 0.3.1 the public one): no sendAudio.
    let noSound: Bool
    /// A host from the sound's beta (2026-10-20 to 27): it reports Send Audio and refuses a device's
    /// change of it, on or off, as `DeviceSettings.accepted` then did; its own menu still sets it.
    let betaSound: Bool
    /// A host from before 2026-10-29: it takes Direct Wireless from any session at home and says
    /// nothing of pairing (no `sessionPaired`). Any other with Direct Wireless takes it only from a
    /// paired session and says which each one is.
    let anySession: Bool
    /// A host with the Virtual Desktop (phase 2b): it reports the switch and its state, and takes it only from a paired
    /// session, on only while it can make it (`vdAvailable`, which its status may change).
    let vdHost: Bool
    /// A host with Open Apps on the Virtual Desktop too (2026-11-29; only one with the Virtual Desktop): it reports it and takes
    /// it only from a paired session, on or off.
    let appsHost: Bool
    var vdAvailable = true
    var softwareEncoder = false
    var note: String?
    /// The devices (by name) whose keys are on the Mac's trust list: a door that lets any device in
    /// (Require pairing off) serves the others too, unpaired. Pairing and Remove change it mid-run.
    var trusted: Set<Int> = []
    /// Which device each connection is.
    var owner: [Int: Int] = [:]
    /// What each connection was last sent by a publish or its first state, as the coordinator's
    /// `lastPublished`: each connection's state is its own (`sessionPaired`), so each is published
    /// on its own, once its first state went out (`catalogSent`), and never twice the same.
    var lastPublished: [Int: HostSettingsState] = [:]
    var catalogSent: Set<Int> = []
    var ready: Set<Int> = []
    var open: Set<Int> = []
    var mainQ: [MainEvent] = []
    var netQ: [NetEvent] = []
    var intended: [SettingsField: HostSettingsChange] = [:]
    var changesHandled = 0
    var answersQueued = 0
    var broadcasts = 0

    init(target: StreamSettings, app: Bool, old: Bool, noSound: Bool, betaSound: Bool = false, anySession: Bool = false, vdHost: Bool = false,
         appsHost: Bool = false) {
        self.target = target
        self.old = old
        self.noSound = noSound || old
        self.betaSound = betaSound && !(noSound || old)
        self.anySession = anySession || old
        self.vdHost = vdHost && !(anySession || old)
        self.appsHost = appsHost && self.vdHost
        if old { self.target.directWireless = nil }
        if self.noSound { self.target.sendAudio = nil }
        if !self.vdHost { self.target.virtualDesktop = nil }
        if !self.appsHost { self.target.virtualDesktopApps = nil }
        persistent = app
        virtualDisplayAvailable = app   // the CLI in this model runs without --virtual-display
        if !app { self.target.virtualDisplay = false; note = "Start SillHost with --virtual-display to use it." }
    }

    /// Connection `conn`'s key is on the trust list now (`DeviceSettings.paired`).
    func sessionPaired(_ conn: Int) -> Bool { owner[conn].map { trusted.contains($0) } ?? false }

    func state(for conn: Int, answering: Int? = nil) -> HostSettingsState {
        var s = HostSettingsState(settings: target, persistent: persistent, virtualDisplayAvailable: virtualDisplayAvailable,
                                  virtualDisplayNote: note, softwareEncoder: softwareEncoder, answering: answering,
                                  sessionPaired: anySession ? nil : sessionPaired(conn))
        if vdHost { s.virtualDesktopState = VirtualDesktopState(available: vdAvailable, note: vdAvailable ? nil : "Needs Screen Recording.", shown: false) }
        return s
    }

    /// The one publish point: after every change of the target, of the status snapshot or of the
    /// trust list, to each connection whose state changed.
    func publish() {
        for conn in catalogSent.sorted() where open.contains(conn) {
            let s = state(for: conn)
            guard s != lastPublished[conn] else { continue }
            lastPublished[conn] = s
            broadcasts += 1
            netQ.append(.send(conn: conn, enc(s)))
        }
    }

    /// A connection's first state, right after its window list (the coordinator's `sendCatalog`).
    func sendCatalog(_ conn: Int) {
        guard open.contains(conn) else { return }
        let s = state(for: conn)
        lastPublished[conn] = s
        catalogSent.insert(conn)
        netQ.append(.send(conn: conn, enc(s)))
    }

    func setTarget(_ requested: StreamSettings) {
        var n = requested
        if !virtualDisplayAvailable { n.virtualDisplay = false }
        guard n != target else { return }
        target = n
        publish()
    }

    /// `.changeSettings`: synchronous from decode to answer, like the coordinator's handler.
    func handle(conn: Int, payload: Data, touched: [SettingsField]) {
        guard let change = dec(HostSettingsChange.self, payload) else { return }   // undecodable: dropped, no answer
        changesHandled += 1
        let paired = anySession || sessionPaired(conn)
        var ok = accepted(change, virtualDisplayAvailable: virtualDisplayAvailable, paired: paired, vdPaired: sessionPaired(conn),
                          virtualDesktopAvailable: vdAvailable)
        if !vdHost { ok.virtualDesktop = nil }   // a host before 2b: JSONDecoder dropped the unknown key
        if vdHost, let v = change.virtualDesktop {
            if !sessionPaired(conn) { vdRefusedUnpaired += 1 } else if ok.virtualDesktop == v { vdTaken += 1 } else { vdRefusedUnavailable += 1 }
        }
        if !appsHost { ok.virtualDesktopApps = nil }   // a host before it: the unknown key dropped
        if appsHost, change.virtualDesktopApps != nil {
            if sessionPaired(conn) { appsTaken += 1 } else { appsRefusedUnpaired += 1 }
        }
        if old { ok.directWireless = nil }   // JSONDecoder dropped the unknown key
        if change.directWireless != nil, !old {
            if paired { if anySession { dwFromAnySession += 1 } else { dwFromPaired += 1 } } else { dwRefusedUnpaired += 1 }
        }
        if noSound { ok.sendAudio = nil }
        if betaSound, ok.sendAudio != nil { ok.sendAudio = nil; betaRefused += 1 }   // the beta's refusal: the device's switch goes back
        // An older host (before Direct Wireless) knows 8, 15, 25 and 40 Mbps only: Low, Ultra and
        // Extreme are not among its choices (the union of the two branches' rules).
        if old, let b = ok.bitrate, [QualityPreset.veryLow, .low, .ultra, .extreme].map(\.rawValue).contains(b) {
            ok.bitrate = nil
            newRefusedByOld += 1
        }
        if let b = ok.bitrate, [QualityPreset.veryLow, .low, .ultra, .extreme].map(\.rawValue).contains(b) { newAccepted += 1 }
        for f in touched where ok.fields.contains(f) { intended[f] = ok.only(f) }
        let before = target
        if !ok.isEmpty { setTarget(ok.applied(to: target)) }
        let named = Set(ok.fields)
        let t = HostSettingsChange(maxFPS: target.maxFPS, bitrate: target.bitrate, captureScale: target.captureScale,
                                   prioritizeSpeed: target.prioritizeSpeed, virtualDisplay: target.virtualDisplay,
                                   directWireless: target.directWireless, sendAudio: target.sendAudio, virtualDesktop: target.virtualDesktop,
                                   virtualDesktopApps: target.virtualDesktopApps)
        for f in SettingsField.allCases where !named.contains(f) && t.only(f).applied(to: before) != before {
            fail("field \(f) changed by a change that does not name it")
        }
        answersQueued += 1
        netQ.append(.send(conn: conn, enc(state(for: conn, answering: change.token))))
    }

    /// The Mac's user pairs device `name` (Pair iPhone or iPad…, or its own Pair This iPad…): its
    /// sessions are paired from then on, and their states say so.
    func pair(_ name: Int) {
        trusted.insert(name)
        publish()
    }

    func macMenu(_ change: HostSettingsChange) {   // Sill.app: HostSettings.config → setTarget, synchronously
        var change = change
        if old { change.directWireless = nil }   // an older Mac has no such control
        if noSound { change.sendAudio = nil }
        if !vdHost { change.virtualDesktop = nil }   // nor this switch
        if !appsHost { change.virtualDesktopApps = nil }   // nor this one
        if old, let b = change.bitrate, [QualityPreset.veryLow, .low, .ultra, .extreme].map(\.rawValue).contains(b) { change.bitrate = nil }   // nor these items
        guard !change.isEmpty else { return }
        for f in change.fields { intended[f] = change.only(f) }
        setTarget(change.applied(to: target))
    }

    func statusChanged(rng: inout RNG) {          // HostStatus.update → onChange → publish
        switch Int.random(in: 0..<4, using: &rng) {
        case 3: vdAvailable.toggle()                // Screen Recording, the console, the guard for #380
        case 0: softwareEncoder = true
        case 1: if virtualDisplayAvailable { note = ["Off for this session: the system removed the virtual display 3 times. Turn it off and on to try again.",
                                                     "The last window streamed where it is: needs Accessibility", nil].randomElement(using: &rng)! }
        default: break                              // a device's once-a-second stats: nothing devices see
        }
        publish()
    }
}

final class Device {
    let name: Int
    var conn: Int?
    var inbox: [Data] = []
    var outbox: [(Data, [SettingsField])] = []
    var picks: [SettingsField: (value: HostSettingsChange, token: Int, sentAt: Double)] = [:]   // the spec, kept apart from the ledger
    var ledger = SettingsLedger()
    var nextToken = 1
    var lastAnswer = 0
    var sent: [Int] = []
    var answered: [Int] = []
    init(name: Int) { self.name = name }
}

func randomChange(_ rng: inout RNG, validOnly: Bool) -> HostSettingsChange {
    var c = HostSettingsChange()
    switch Int.random(in: 0..<9, using: &rng) {
    case 8: c.virtualDesktopApps = Bool.random(using: &rng)
    case 7: c.virtualDesktop = Bool.random(using: &rng)
    case 6: c.sendAudio = Bool.random(using: &rng)
    case 5: c.directWireless = Bool.random(using: &rng)
    case 0: c.maxFPS = validOnly ? SettingsChoices.maxFPS.randomElement(using: &rng)! : [30, 60, 90, 120, 240].randomElement(using: &rng)!
    case 1: c.bitrate = validOnly ? SettingsChoices.bitrate.randomElement(using: &rng)! : [8_000_000, 12_000_000, 100_000_000, 200_000_000, 250_000_000, 500_000_000].randomElement(using: &rng)!
    case 2: c.captureScale = validOnly ? SettingsChoices.captureScale.randomElement(using: &rng)! : [1, 1.5, 2, 3].randomElement(using: &rng)!
    case 3: c.prioritizeSpeed = Bool.random(using: &rng)
    default: c.virtualDisplay = Bool.random(using: &rng)
    }
    if Int.random(in: 0..<6, using: &rng) == 0 { c = c.adding(randomChange(&rng, validOnly: validOnly)) }
    return c
}

func run(seed: UInt64) -> (steps: Int, answers: Int, broadcasts: Int, expiries: Int, refusals: Int) {
    var rng = RNG(state: seed)
    let app = Bool.random(using: &rng)
    let old = Int.random(in: 0..<4, using: &rng) == 0
    let noSound = old || Int.random(in: 0..<3, using: &rng) == 0
    let betaSound = !noSound && Int.random(in: 0..<4, using: &rng) == 0
    let anySession = !old && Int.random(in: 0..<4, using: &rng) == 0
    let vdHost = !old && !anySession && Int.random(in: 0..<3, using: &rng) > 0
    let appsHost = vdHost && Int.random(in: 0..<3, using: &rng) > 0
    let start = StreamSettings(maxFPS: 120, bitrate: [15_000_000, 12_000_000].randomElement(using: &rng)!,   // 12 = a Mac-side custom value
                               captureScale: 2, prioritizeSpeed: false, virtualDisplay: false,
                               directWireless: Bool.random(using: &rng), sendAudio: Bool.random(using: &rng),
                               virtualDesktop: Bool.random(using: &rng), virtualDesktopApps: Bool.random(using: &rng))
    let host = Host(target: start, app: app, old: old, noSound: noSound, betaSound: betaSound, anySession: anySession, vdHost: vdHost,
                    appsHost: appsHost)
    var intentBase = start
    if !app { intentBase.virtualDisplay = false }
    if old { intentBase.directWireless = nil }
    if noSound { intentBase.sendAudio = nil }
    if !host.vdHost { intentBase.virtualDesktop = nil }
    if !host.appsHost { intentBase.virtualDesktopApps = nil }
    let devices = (0..<Int.random(in: 1...3, using: &rng)).map { Device(name: $0) }
    // Each device paired or not at the start (a door that lets any device in serves both).
    for d in devices where Int.random(in: 0..<3, using: &rng) > 0 { host.trusted.insert(d.name) }
    var nextConn = 1
    var now = 0.0
    let timeout = 4.0
    var expiries = 0
    var refusals = 0

    func connect(_ d: Device) {
        let c = nextConn; nextConn += 1
        d.conn = c; d.inbox = []; d.outbox = []; d.ledger.reset(); d.lastAnswer = 0; d.sent = []; d.answered = []; d.picks = [:]
        host.open.insert(c)
        host.owner[c] = d.name
        host.netQ.append(.ready(conn: c))
    }
    func disconnect(_ d: Device, rng: inout RNG) {
        guard let c = d.conn else { return }
        let delivered = Int.random(in: 0...d.outbox.count, using: &rng)   // TCP: some of what was written arrives before the close
        for m in d.outbox.prefix(delivered) { host.netQ.append(.fromClient(conn: c, m.0, m.1)) }
        host.netQ.append(.closed(conn: c))
        d.conn = nil; d.inbox = []; d.outbox = []; d.ledger.reset(); d.picks = [:]
    }
    for d in devices { connect(d) }

    func stepMain() {
        guard !host.mainQ.isEmpty else { return }
        switch host.mainQ.removeFirst() {
        case .handle(let conn, let payload, let touched): host.handle(conn: conn, payload: payload, touched: touched)
        case .sendCatalog(let conn): host.sendCatalog(conn)
        }
    }
    func stepNet() {
        guard !host.netQ.isEmpty else { return }
        switch host.netQ.removeFirst() {
        case .send(let conn, let data):
            if host.open.contains(conn), let d = devices.first(where: { $0.conn == conn }) { d.inbox.append(data) }
        case .ready(let conn):
            guard host.open.contains(conn) else { return }
            host.ready.insert(conn)
            host.mainQ.append(.sendCatalog(conn: conn))
        case .fromClient(let conn, let data, let touched):
            host.mainQ.append(.handle(conn: conn, payload: data, touched: touched))   // a Task per message, FIFO on the main actor
        case .closed(let conn):
            host.ready.remove(conn); host.open.remove(conn)
            host.catalogSent.remove(conn); host.lastPublished[conn] = nil
        }
    }
    func deliver(_ d: Device) {
        guard !d.inbox.isEmpty else { return }
        let data = d.inbox.removeFirst()
        guard let s = dec(HostSettingsState.self, data) else { fail("state did not decode") }
        if let t = s.answering {
            guard t > d.lastAnswer else { fail("answers out of order: \(t) after \(d.lastAnswer)") }
            d.lastAnswer = t
            d.answered.append(t)
        }
        refusals += d.ledger.receive(s).count
        if let t = s.answering { d.picks = d.picks.filter { $0.value.token != t } }
        d.picks = d.picks.filter { now - $0.value.sentAt <= timeout }
        if let shown = d.ledger.displayed {
            for (f, p) in d.picks where p.value.applied(to: shown) != shown {
                fail("device \(d.name) shows the host's \(f) while its pick \(p.token) is unanswered (flash; seed \(seed))")
            }
        }
    }
    func devicePick(_ d: Device, rng: inout RNG) {
        guard d.conn != nil else { return }
        let buggy = Int.random(in: 0..<10, using: &rng) == 0
        let want = randomChange(&rng, validOnly: !buggy)
        if buggy {   // a test client: sends whatever it likes, with a token, even without a state
            var c = want; c.token = d.nextToken; d.nextToken += 1
            d.sent.append(c.token!)
            d.outbox.append((enc(c), c.fields))
            return
        }
        // The panel disables the switch only when it is off and unavailable; turning it off is always offered.
        if want.virtualDisplay == true, d.ledger.host?.virtualDisplayAvailable != true { return }
        // The Virtual Desktop's switch: off and disabled while the Mac says it cannot make it; turning it off always offered.
        // Rule 11 (only a paired session) is the ledger's own, so the rule is what keeps the pick back.
        if want.virtualDesktop == true, d.ledger.host?.virtualDesktopState?.available != true { return }
        if want.virtualDesktop != nil, d.ledger.host?.settings.virtualDesktop != nil, d.ledger.host?.sessionPaired != true,
           d.ledger.displayed.map({ want.only(.virtualDesktop).applied(to: $0) != $0 }) == true { rule11Held += 1 }
        // Open Apps on the Virtual Desktop: its row disabled while the Virtual Desktop's switch shows off (rule 11 again the
        // ledger's own).
        if want.virtualDesktopApps != nil, d.ledger.displayed?.virtualDesktop != true { return }
        if want.virtualDesktopApps != nil, d.ledger.host?.settings.virtualDesktopApps != nil, d.ledger.host?.sessionPaired != true,
           d.ledger.displayed.map({ want.only(.virtualDesktopApps).applied(to: $0) != $0 }) == true { rule11AppsHeld += 1 }
        // Its Direct Wireless switch is disabled on a session the Mac says is not paired too, but the
        // model leaves that to the ledger's rule 10, so the rule itself is what keeps the pick back.
        let blocked = want.directWireless != nil && d.ledger.host?.sessionPaired == false
            && d.ledger.displayed.map { want.only(.directWireless).applied(to: $0) != $0 } == true
        if blocked { rule10Held += 1 }
        guard let out = d.ledger.pick(want, token: d.nextToken, now: now) else { return }
        if out.directWireless != nil, d.ledger.host?.settings.directWireless == nil {
            fail("rule 9: device \(d.name) sent directWireless to a host that never reported it (seed \(seed))")
        }
        if out.sendAudio != nil, d.ledger.host?.settings.sendAudio == nil {
            fail("rule 9: device \(d.name) sent sendAudio to a host without sound (seed \(seed))")
        }
        if out.directWireless != nil, d.ledger.host?.sessionPaired == false {
            fail("rule 10: device \(d.name) sent directWireless on a session the Mac says is not paired (seed \(seed))")
        }
        if out.virtualDesktop != nil, d.ledger.host?.settings.virtualDesktop == nil {
            fail("rule 9: device \(d.name) sent virtualDesktop to a host without it (seed \(seed))")
        }
        if out.virtualDesktop != nil, d.ledger.host?.sessionPaired != true {
            fail("rule 11: device \(d.name) sent virtualDesktop on a session the Mac does not say is paired (seed \(seed))")
        }
        if out.virtualDesktopApps != nil, d.ledger.host?.settings.virtualDesktopApps == nil {
            fail("rule 9: device \(d.name) sent virtualDesktopApps to a host without it (seed \(seed))")
        }
        if out.virtualDesktopApps != nil, d.ledger.host?.sessionPaired != true {
            fail("rule 11: device \(d.name) sent virtualDesktopApps on a session the Mac does not say is paired (seed \(seed))")
        }
        let touched = out.fields
        for f in touched { d.picks[f] = (out.only(f), out.token!, now) }
        d.nextToken += 1
        d.sent.append(out.token!)
        d.outbox.append((enc(out), touched))
    }
    func deviceWrite(_ d: Device) {
        guard let c = d.conn, !d.outbox.isEmpty else { return }
        let m = d.outbox.removeFirst()
        host.netQ.append(.fromClient(conn: c, m.0, m.1))
    }

    var steps = 0
    let active = Int.random(in: 20...400, using: &rng)
    for _ in 0..<active {
        steps += 1
        now += Double.random(in: 0...0.3, using: &rng)
        for d in devices where d.ledger.expire(now: now, timeout: timeout) { expiries += 1 }
        switch Int.random(in: 0..<101, using: &rng) {
        case 0..<22: stepMain()
        case 22..<44: stepNet()
        case 44..<66: if let d = devices.randomElement(using: &rng) { deliver(d) }
        case 66..<78: if let d = devices.randomElement(using: &rng) { devicePick(d, rng: &rng) }
        case 78..<90: if let d = devices.randomElement(using: &rng) { deviceWrite(d) }
        case 90..<94: if app { host.macMenu(randomChange(&rng, validOnly: true)) }
        case 94..<97: host.statusChanged(rng: &rng)
        case 97: if let d = devices.randomElement(using: &rng) { disconnect(d, rng: &rng) }
        case 100:
            // The trust list changes: an unpaired device is paired (its session too, from then on),
            // or a paired one removed, which closes its session (RemoteAccess.remove), as below.
            guard let d = devices.randomElement(using: &rng) else { break }
            if host.trusted.contains(d.name) {
                host.trusted.remove(d.name)
                host.publish()
                disconnect(d, rng: &rng)
            } else {
                if let c = d.conn, host.catalogSent.contains(c), !host.anySession { pairedDuringSession += 1 }
                host.pair(d.name)
            }
        default: if let d = devices.first(where: { $0.conn == nil }) { connect(d) }
        }
    }
    // Quiesce: everyone who was away comes back, then drain every queue in random order.
    for d in devices where d.conn == nil { connect(d) }
    var guardSteps = 0
    while !host.mainQ.isEmpty || !host.netQ.isEmpty || devices.contains(where: { !$0.inbox.isEmpty || !$0.outbox.isEmpty }) {
        guardSteps += 1; if guardSteps > 1_000_000 { fail("did not drain") }
        now += 0.01
        switch Int.random(in: 0..<4, using: &rng) {
        case 0: stepMain()
        case 1: stepNet()
        case 2: if let d = devices.randomElement(using: &rng) { deliver(d) }
        default: if let d = devices.randomElement(using: &rng) { deviceWrite(d) }
        }
    }
    for d in devices {
        guard let c = d.conn else { fail("device \(d.name) not connected after the drain (seed \(seed))") }
        let truth = host.state(for: c)
        guard let seen = d.ledger.host else { fail("device \(d.name) never received a state (seed \(seed))") }
        if seen != truth { fail("device \(d.name) state \(seen) != host \(truth) (seed \(seed))") }
        if !d.ledger.pending.isEmpty { fail("device \(d.name) still has pending \(d.ledger.pending) (seed \(seed))") }
        if d.ledger.displayed != host.target { fail("device \(d.name) displays \(String(describing: d.ledger.displayed)) != \(host.target) (seed \(seed))") }
        if d.answered != d.sent { fail("device \(d.name) sent \(d.sent) but got answers \(d.answered) (seed \(seed))") }
    }
    if !app, host.target.virtualDisplay { fail("CLI without the AppKit loop ended with the virtual display on") }
    if !SettingsChoices.maxFPS.contains(host.target.maxFPS) { fail("maxFPS \(host.target.maxFPS) left the menu's choices") }
    if ![1_500_000, 4_000_000, 8_000_000, 12_000_000, 15_000_000, 25_000_000, 40_000_000, 80_000_000, 150_000_000].contains(host.target.bitrate) { fail("bitrate \(host.target.bitrate) accepted") }
    if old, [4_000_000, 80_000_000, 150_000_000].contains(host.target.bitrate) { fail("an older host ended at \(host.target.bitrate) (seed \(seed))") }
    for f in SettingsField.allCases {
        let want = host.intended[f]?.applied(to: intentBase) ?? intentBase
        if HostSettingsChange(maxFPS: want.maxFPS, bitrate: want.bitrate, captureScale: want.captureScale, prioritizeSpeed: want.prioritizeSpeed,
                              virtualDisplay: want.virtualDisplay, directWireless: want.directWireless, sendAudio: want.sendAudio,
                              virtualDesktop: want.virtualDesktop, virtualDesktopApps: want.virtualDesktopApps).only(f).applied(to: host.target) != host.target {
            fail("lost update: \(f) is not the last value anyone chose for it (seed \(seed))")
        }
    }
    if host.answersQueued != host.changesHandled { fail("answers \(host.answersQueued) != changes \(host.changesHandled)") }
    if old, host.target.directWireless != nil { fail("an older host ended up reporting directWireless (seed \(seed))") }
    if noSound, host.target.sendAudio != nil { fail("a host without sound ended up reporting sendAudio (seed \(seed))") }
    if !host.vdHost, host.target.virtualDesktop != nil { fail("a host before 2b ended up reporting virtualDesktop (seed \(seed))") }
    if !host.appsHost, host.target.virtualDesktopApps != nil { fail("a host before it ended up reporting virtualDesktopApps (seed \(seed))") }
    if host.vdHost { vdHostRuns += 1 }
    if host.appsHost { appsHostRuns += 1 }
    if old { oldHostRuns += 1 }
    if anySession { anySessionRuns += 1 }
    if noSound { noSoundRuns += 1 }
    if betaSound { betaSoundRuns += 1 }
    return (steps, host.answersQueued, host.broadcasts, expiries, refusals)
}

var oldHostRuns = 0
var noSoundRuns = 0
var betaSoundRuns = 0
var betaRefused = 0
var anySessionRuns = 0
var dwFromPaired = 0
var dwFromAnySession = 0
var dwRefusedUnpaired = 0
var rule10Held = 0
var pairedDuringSession = 0
var newAccepted = 0
var newRefusedByOld = 0
var vdHostRuns = 0
var vdTaken = 0
var vdRefusedUnpaired = 0
var vdRefusedUnavailable = 0
var rule11Held = 0
var appsHostRuns = 0
var appsTaken = 0
var appsRefusedUnpaired = 0
var rule11AppsHeld = 0
let runs = CommandLine.arguments.count > 1 ? Int(CommandLine.arguments[1]) ?? 5_000 : 5_000
var totals = (steps: 0, answers: 0, broadcasts: 0, expiries: 0, refusals: 0)
for seed in 1...runs {
    let r = run(seed: UInt64(seed))
    totals.steps += r.steps; totals.answers += r.answers; totals.broadcasts += r.broadcasts
    totals.expiries += r.expiries; totals.refusals += r.refusals
}
print("ok   \(runs) random two-device + Mac-menu runs converged: \(totals.steps) steps, \(totals.answers) answers (one per change, in order), "
      + "\(totals.broadcasts) broadcasts (none duplicate), \(totals.expiries) device timeouts, \(totals.refusals) refusals reported; "
      + "\(oldHostRuns) runs against an older host (no directWireless) and \(noSoundRuns) against one without sound (no sendAudio), where rule 9 held")
print("ok   \(betaSoundRuns) runs against a host from the sound's beta, which refused a device's Send Audio \(betaRefused) times: each went back to the Mac's value, and every run converged")
if betaSoundRuns == 0 || betaRefused == 0 { fail("no run against a beta host refused a device's Send Audio: the model lost that case") }
print("ok   Low, Ultra or Extreme picked and applied \(newAccepted) times; refused by an older host \(newRefusedByOld) times (never applied there)")
print("ok   Direct Wireless (2026-10-29): taken from a paired session \(dwFromPaired) times and refused from an unpaired one \(dwRefusedUnpaired) times "
      + "(a test client's, or one in flight as its device was removed: rule 10 kept the ledger's \(rule10Held) picks from going); \(pairedDuringSession) devices paired during a session; "
      + "\(anySessionRuns) runs against a host from before, which took it from any session \(dwFromAnySession) times; every run converged")
if dwFromPaired == 0 || dwRefusedUnpaired == 0 || rule10Held == 0 || pairedDuringSession == 0 || dwFromAnySession == 0 {
    fail("the model lost a Direct Wireless case: paired \(dwFromPaired), refused \(dwRefusedUnpaired), rule 10 \(rule10Held), "
         + "paired during a session \(pairedDuringSession), from any session \(dwFromAnySession)")
}
print("ok   the Virtual Desktop (phase 2b): \(vdHostRuns) runs against a host with it; taken from a paired session \(vdTaken) times, refused from an "
      + "unpaired one \(vdRefusedUnpaired) times (a test client's: rule 11 kept the ledger's \(rule11Held) picks from going) and refused where it "
      + "could not be made \(vdRefusedUnavailable) times; every run converged")
if vdHostRuns == 0 || vdTaken == 0 || vdRefusedUnpaired == 0 || rule11Held == 0 || vdRefusedUnavailable == 0 {
    fail("the model lost a Virtual Desktop case: runs \(vdHostRuns), taken \(vdTaken), refused unpaired \(vdRefusedUnpaired), rule 11 \(rule11Held), "
         + "refused unavailable \(vdRefusedUnavailable)")
}
print("ok   Open Apps on the Virtual Desktop (2026-11-29): \(appsHostRuns) runs against a host with it, \(vdHostRuns - appsHostRuns) against one of the "
      + "Virtual Desktop before it (rule 9); taken from a paired session \(appsTaken) times, refused from an unpaired one \(appsRefusedUnpaired) times "
      + "(a test client's: rule 11 kept the ledger's \(rule11AppsHeld) picks from going); every run converged")
if appsHostRuns == 0 || vdHostRuns == appsHostRuns || appsTaken == 0 || appsRefusedUnpaired == 0 || rule11AppsHeld == 0 {
    fail("the model lost an Open Apps on the Virtual Desktop case: runs \(appsHostRuns) of \(vdHostRuns), taken \(appsTaken), refused unpaired "
         + "\(appsRefusedUnpaired), rule 11 \(rule11AppsHeld)")
}
