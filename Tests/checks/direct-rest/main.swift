// DirectRest and DirectUse (Sources/SillHost/DirectRest.swift) on their own, and their wiring read as text (Noah,
// 2026-12-23: Direct Wireless Connection made his Wi-Fi stutter though he almost never used it).
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if ok { print("ok   \(what)") } else { print("FAIL \(what)"); failures += 1 }
}
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what): \(a)" + (a == b ? "" : " (wanted \(b))")) }
typealias D = DirectRest.Devices

// Which devices let it rest.
check(!DirectRest.rests(D()), "no device: offered")
check(DirectRest.rests(D(other: 1)), "a device connected another way: rests")
check(!DirectRest.rests(D(direct: 1)), "the only device connected directly: stays offered")
check(!DirectRest.rests(D(direct: 1, other: 2)), "one directly beside two another way: stays offered")

// The setting.
var r = DirectRest()
check(!r.offered && !r.resting, "at first: off")
same(r.changed(D(other: 1)), .stay, "off: a device changes nothing")
same(r.changed(D(direct: 1)), .stay, "off: nor does a direct one")
check(!r.waited(D(other: 1)) && !r.resting, "off: never rests, also at a wait's end")
r.set(on: true, devices: D())
check(r.offered && !r.resting, "turned on with no device: offered")
r.set(on: true, devices: D(other: 1))
check(!r.offered && r.resting && r.on, "turned on beside a device on the network: rests at once, and the setting reads on")
same(r.unchangedLine, "Direct wireless resting: a device is connected another way; offered again when none is.", "its line")
r.set(on: false, devices: D(other: 1))
check(!r.offered && !r.resting && !r.on, "turned off while it rests: off, not resting")
same(r.unchangedLine, "Direct wireless off.", "its line")
r.set(on: true, devices: D(direct: 1))
check(r.offered, "turned on beside a direct device: offered")

// A device comes and goes.
r = DirectRest(); r.set(on: true, devices: D())
same(r.changed(D()), .stay, "on, no device: nothing to do")
same(r.changed(D(other: 1)), .wait(2), "a device another way: rests after 2 s")
check(!r.waited(D()) && r.offered, "gone again by then: stays offered")
check(r.waited(D(other: 1)) && !r.offered && r.resting, "still there: rests")
same(r.word, "resting", "the log's word")
check(!r.waited(D(other: 2)), "a second one changes nothing")
same(r.changed(D(other: 2)), .stay, "nor waits")
same(r.changed(D()), .wait(10), "the last one gone: offered again after 10 s")
check(!r.waited(D(other: 1)) && r.resting, "back by then: goes on resting")
check(r.waited(D()) && r.offered && !r.resting, "nobody back: offered again")
same(r.word, "on", "the log's word")
same(r.changed(D(direct: 1)), .stay, "a direct device: stays offered")
same(r.changed(D(direct: 1, other: 1)), .stay, "a second one over the network: stays offered under the direct one")
same(r.changed(D(other: 1)), .wait(2), "the direct one gone (it moved to the network, say): rests after 2 s")
check(DirectRest.offerAfter > DirectRest.restAfter, "offering again waits longer than resting")

// 20,000 random steps against the rule itself, carried out as StreamServer does (one timer).
var seed: UInt64 = 7
func roll(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
var s = DirectRest(), d = D(), now = 0.0, due: Double?, since = 0.0
var wrong = 0, rested = 0, offeredUnderNone = 0
for _ in 0..<20_000 {
    let step = Double(roll(60)) / 10
    let end = now + step
    if let t = due, t <= end { now = t; due = nil; if s.waited(d) { rested += s.resting ? 1 : 0; offeredUnderNone += s.resting ? 0 : 1 } }
    now = end
    let before = d
    switch roll(6) {
    case 0: s.set(on: !s.on, devices: d); due = nil; since = now
    case 1: d.direct = roll(2)
    default: d.other = roll(3)
    }
    if DirectRest.rests(before) != DirectRest.rests(d) { since = now }
    switch s.changed(d) {
    case .stay: due = nil
    case .wait(let w): if due == nil { due = now + w }
    }
    if !s.on && (s.offered || s.resting) { wrong += 1 }
    if s.on && s.offered == s.resting { wrong += 1 }
    // Settled for longer than the longest wait: it is what the devices say.
    if s.on, now - since > DirectRest.offerAfter + 0.01, s.resting != DirectRest.rests(d) { wrong += 1 }
    if due == nil, s.on, s.resting != DirectRest.rests(d) { wrong += 1 }
}
check(wrong == 0 && rested > 50 && offeredUnderNone > 50, "20,000 random steps: never offered while off, always settles (\(rested) rests, \(offeredUnderNone) offers, \(wrong) wrong)")

// The hint that it isn't used.
let t0 = Date(timeIntervalSince1970: 1_800_000_000), day = 86_400.0
same(DirectUse.days, 14, "two weeks")
var u = DirectUse()
check(!u.hintDue(now: t0 + 1000 * day), "nothing noted: no hint")
u.setting(on: false, now: t0)
check(u.unusedSince == nil && !u.answered, "off: nothing noted, nothing answered")
u.setting(on: true, now: t0)
same(u.unusedSince, t0, "on: the days start")
check(!u.hintDue(now: t0 + 13.9 * day) && u.hintDue(now: t0 + 14 * day), "the hint at two weeks, not before")
u.setting(on: true, now: t0 + 5 * day)
same(u.unusedSince, t0, "a launch with it on keeps the days")
u.used(now: t0 + 6 * day)
check(!u.answered && !u.hintDue(now: t0 + 19 * day) && u.hintDue(now: t0 + 20 * day), "a direct connection starts them again")
var kept = u; kept.answered = true
check(!kept.hintDue(now: t0 + 400 * day), "kept on: never again")
var used = u; used.used(now: t0 + 21 * day)
check(used.answered && !used.hintDue(now: t0 + 400 * day), "a direct connection while it shows answers it")
var off = u; off.setting(on: false, now: t0 + 21 * day)
check(off.answered && off.unusedSince == nil, "the switch turned off while it shows answers it")
off.setting(on: true, now: t0 + 22 * day)
check(!off.hintDue(now: t0 + 400 * day), "turned on again later: a choice, never asked again")
var early = DirectUse(); early.setting(on: true, now: t0); early.setting(on: false, now: t0 + 3 * day)
check(!early.answered && early.unusedSince == nil, "turned off before it was due: not an answer")
early.setting(on: true, now: t0 + 30 * day)
check(!early.hintDue(now: t0 + 43 * day) && early.hintDue(now: t0 + 44 * day), "and on again: the days start then")
var back = DirectUse(unusedSince: t0 + 100 * day); back.setting(on: true, now: t0)
same(back.unusedSince, t0, "a clock set back: from now")
var never = DirectUse(); never.used(now: t0)
check(never.unusedSince == nil, "a direct connection while it is off (its last moment): nothing noted")

// The words.
let foot = DirectWirelessWords.footnote
check(foot.contains("rests while a device is connected another way") && foot.contains("no other device can connect directly until that one leaves"),
      "the footnote says it rests, and what that keeps a second device from")
check(foot.contains("While no device is connected, this Mac’s Wi\u{2011}Fi pauses for a moment about twice a second."), "and what it costs")
check(foot.contains("only devices you paired can connect, unless Require pairing is off"), "and who can connect")
check(DirectWirelessWords.menuSubtitle(resting: true) != DirectWirelessWords.menuSubtitle(resting: false), "the menu says when it rests")
check([true, false].allSatisfy { DirectWirelessWords.menuSubtitle(resting: $0).count <= 52 } && DirectWirelessWords.hintSubtitle.count <= 52, "one menu line each")
check(DirectWirelessWords.hint.contains("last two weeks") && DirectWirelessWords.hintSubtitle.contains("last two weeks"), "the hint's two weeks are the rule's")

// The wiring, read as text.
func squeeze(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
func source(_ path: String) -> String { squeeze((try? String(contentsOfFile: path, encoding: .utf8)) ?? "") }
let server = source("Sources/SillHost/StreamServer.swift"), coordinator = source("Sources/SillHost/StreamCoordinator.swift")
let model = source("Sources/SillMenuBar/AppModel.swift"), settings = source("Sources/SillMenuBar/HostSettings.swift")
let menu = source("Sources/SillMenuBar/StatusItemController.swift"), status = source("Sources/SillMenuBar/StatusText.swift")
let panes = source("Sources/SillMenuBar/SettingsPanes.swift")
func has(_ text: String, _ piece: String, _ what: String, times: Int = 1) {
    check(text.components(separatedBy: squeeze(piece)).count - 1 == times, what)
}
has(server, "directItem?.cancel(); directItem = nil direct.set(on: on, devices: directDevices) wantedPeerToPeer = direct.offered",
    "the setting: judged with the devices connected, a wait under way ended")
has(server, "guard swap == .idle else { return } print(direct.unchangedLine) if !direct.on { disconnectPeerToPeerClients() }",
    "turned off while it rested: direct devices still go")
has(server, "clients.values.filter { !$0.route.isRemote && runsPeerToPeer($0.connection) }.count", "a direct device: the witness that disconnects it")
has(server, "guard directItem == nil else { return }", "one wait at a time")
has(server, "directItem = nil guard direct.waited(directDevices) else { return } wantedPeerToPeer = direct.offered onDirectResting?(direct.resting) beginSwap()",
    "the wait's end: judged again, then the listener replaced")
has(server, "onClientCountChanged?(clients.count, Set(clients.filter { $0.value.takes.isTrackpadOnly }.keys)) directDevicesChanged()", "a device that comes or leaves", times: 2)
has(server, "self.onClientRouteChanged?(connection, link) self.directDevicesChanged()", "a device whose way changes, at either home door", times: 2)
has(server, "if !direct.on { disconnectPeerToPeerClients() }", "only the setting turned off disconnects, never a rest", times: 2)
has(server, "swap == .idle, !direct.on, runsPeerToPeer(c)", "a direct device the gate held as it began to rest is let in")
has(coordinator, "if link == .direct { self.onDirectSession?() }", "a direct connection is noted")
has(coordinator, "if route == .direct { self?.onDirectSession?() }", "and one that turns direct")
has(coordinator, "self?.status.update { $0.directResting = resting }", "the status hears that it rests")
has(model, "c.onDirectSession = { [settings] in settings.directUsed() }", "Sill.app keeps the note")
has(model, "settings.noteDirectUse() } settings.noteDirectUse()", "the days follow the setting, at launch and at each change")
has(settings, "var directHintDue: Bool { config.directWireless && directUse.hintDue(now: Date()) }", "the hint only with the setting on")
has(settings, "directUse.answered = true if turnOff { config.directWireless = false }", "either button answers it; only Turn Off changes the setting")
has(menu, "if directHint {", "the menu's hint")
has(menu, "directHint: model.settings.directHintDue", "from the live settings")
has(status, "directWirelessNote: DirectWirelessWords.menuSubtitle(resting: s.directResting)", "the menu's subtitle follows the rest")
has(panes, "DirectWirelessSection(on: $settings.config.directWireless, hint: settings.directHintDue,", "Settings has the switch with the hint")

print(failures == 0 ? "direct-rest: all passed" : "direct-rest: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
