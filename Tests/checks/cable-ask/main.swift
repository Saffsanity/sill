// Pairing over the USB cable, asked on the Mac (CableAsk, CableQuestions) and the device's side of it (CableAskPolicy).
import Foundation
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") }; fflush(stdout) }
typealias A = CableAsk
typealias W = CableAsk.Words
typealias D = DoorPolicy
typealias P = CableAskPolicy

// MARK: The rule

func judge(on: Bool = true, itself: Bool = false, paired: Bool = false, can: Bool = true, plugged: Bool = false,
           _ refusal: CableQuestions.Refusal? = nil) -> A.Judgement {
    A.judge(onCable: on, byItself: itself, keyPaired: paired, canAsk: can, plugged: plugged, refusal: refusal)
}
func oracle(_ on: Bool, _ itself: Bool, _ paired: Bool, _ can: Bool, _ plugged: Bool, _ r: CableQuestions.Refusal?) -> A.Judgement {
    if plugged {
        guard on else { return .nothing }
        if paired { return .rule(cable: true) }
        if itself || !can { return .nothing }
    } else if !on || itself || paired || !can {
        return .rule(cable: itself || paired)
    }
    return r == nil ? .question : .declined(pause: r == .pause)
}
var n = 0, good = 0
for bits in 0..<32 { for r in [nil, CableQuestions.Refusal.thisPlugIn, .pause] {
    let b = { (i: Int) in bits & (1 << i) != 0 }
    n += 1
    if judge(on: b(0), itself: b(1), paired: b(2), can: b(3), plugged: b(4), r) == oracle(b(0), b(1), b(2), b(3), b(4), r) { good += 1 }
} }
check("the rule: \(good) of \(n) combinations", n == good)
check("off, a device not paired yet: this Mac asks", judge() == .question)
check("off, its key already paired: the ask rule, which pairs it again at once", judge(paired: true) == .rule(cable: true))
check("off, already paired, even after a Don't Allow of another key's day", judge(paired: true, .thisPlugIn) == .rule(cable: true))
check("off, and nothing here can ask: the ask rule without the cable (the code)", judge(can: false) == .rule(cable: false))
check("off, not on the cable, or another key of that device paired or asked about: the ask rule without the cable", judge(on: false) == .rule(cable: false))
check("no tap: nothing with the switch on, off the cable, or where nothing can ask", judge(itself: true, plugged: true) == .nothing
      && judge(on: false, plugged: true) == .nothing && judge(can: false, plugged: true) == .nothing)
check("no tap, off: this Mac asks, or a paired key is answered", judge(plugged: true) == .question && judge(paired: true, plugged: true) == .rule(cable: true))
check("refused: declined, tapped or not; a pause says so", judge(.thisPlugIn) == .declined(pause: false) && judge(plugged: true, .pause) == .declined(pause: true))
check("the switch turned on after a Don't Allow: the ask rule", judge(itself: true, .pause) == .rule(cable: true))

// With the switch on every tapped ask is the ask rule's, as it was: DoorPolicy.ask with the facts as they are.
var same = 0, all = 0
for bits in 0..<256 { for windows in [0, 3] {
    let b = { (i: Int) in bits & (1 << i) != 0 }
    let before = D.ask(unlocked: b(0), cableSeen: b(1), cableClaimed: b(2), otherKeyOfDevice: b(3), windowOpen: b(4), fromThisMac: b(5), quiet: b(6), recentDeviceWindows: windows)
    all += 1
    guard case .rule(let cable) = judge(on: b(1) && b(2) && !b(3), itself: true, paired: b(7)) else { continue }
    let now = D.ask(unlocked: b(0), cableSeen: b(1) && cable, cableClaimed: b(2), otherKeyOfDevice: b(3), windowOpen: b(4), fromThisMac: b(5), quiet: b(6), recentDeviceWindows: windows)
    if now == before { same += 1 }
} }
check("the switch on: \(same) of \(all) asks answered as before", same == all)
// And off, nothing but a paired key is ever paired by the rule.
var pairs = 0
for bits in 0..<128 {
    let b = { (i: Int) in bits & (1 << i) != 0 }
    if case .rule(let cable) = judge(on: b(1) && b(2) && !b(3), paired: false, can: b(4)),
       D.ask(unlocked: b(0), cableSeen: b(1) && cable, cableClaimed: b(2), otherKeyOfDevice: b(3), windowOpen: b(5), fromThisMac: false, quiet: b(6), recentDeviceWindows: 0) == .pairNow { pairs += 1 }
}
check("off: no ask of a new key is paired without an answer", pairs == 0)

// MARK: The questions

let k1 = Data([1]), k2 = Data([2]), k3 = Data([3])
var q = CableQuestions()
let first = q.ask(device: "pad", session: 7, key: k1)!
check("a question for the device", first.new && q.first?.id == first.id && q.first?.key == k1 && q.waiting.count == 1)
let second = q.ask(device: "pad", session: 7, key: k1)!
check("a second ask while one is up: the same question", !second.new && second.id == first.id && q.waiting.count == 1)
check("another key of that device meanwhile: no question, and it counts as another key", q.ask(device: "pad", session: 7, key: k2) == nil
      && q.otherKey(device: "pad", key: k2) && !q.otherKey(device: "pad", key: k1) && !q.otherKey(device: "phone", key: k2))
let phone = q.ask(device: "phone", session: 8, key: k3)!
check("two devices: one after the other", phone.new && phone.id != first.id && q.first?.id == first.id && q.waiting.count == 2)
check("an answer to no question", q.answer(99, allow: true, now: 0) == nil && q.waiting.count == 2)
check("Allow: that key, and the next question comes up", q.answer(first.id, allow: true, now: 0)?.key == k1 && q.first?.id == phone.id)
check("answered once", q.answer(first.id, allow: true, now: 0) == nil && q.waiting.count == 1)
check("after Allow nothing is refused", q.refusal(device: "pad", session: 7, now: 0) == nil)
for _ in 0..<5000 { _ = q.look { _ in true } }
check("no answer for hours: still a question, nothing else", q.waiting.count == 1 && q.first?.id == phone.id)
check("unplugged: gone at the second look that misses it, not at the first", q.look { _ in false }.isEmpty && q.look { _ in false }.map(\.id) == [phone.id] && q.waiting.isEmpty)
let again = q.ask(device: "phone", session: 9, key: k3)!
check("a look that misses it once, then finds it: it stays", again.new && again.id != phone.id && again.id != first.id && q.look { _ in false }.isEmpty && q.look { _ in true }.isEmpty
      && q.look { _ in false }.isEmpty && q.waiting.count == 1)
check("unplugging refuses nothing", q.refusal(device: "phone", session: 9, now: 0) == nil)
check("its device needs it no longer: gone, by its key alone", q.withdraw(key: k1) == nil && q.withdraw(key: k3)?.id == again.id && q.waiting.isEmpty
      && q.refusal(device: "phone", session: 9, now: 0) == nil)

func deny(_ q: inout CableQuestions, _ session: UInt64?, at now: Double, device: String = "pad") {
    let id = q.ask(device: device, session: session, key: k1)!.id
    _ = q.answer(id, allow: false, now: now)
}
var r = CableQuestions()
deny(&r, 1, at: 0)
check("Don't Allow: nothing up, and not again in this plug-in, an hour later either", r.waiting.isEmpty && r.refusal(device: "pad", session: 1, now: 0) == .thisPlugIn
      && r.refusal(device: "pad", session: 1, now: 3600) == .thisPlugIn)
check("plugged in again: asked again; another device was never refused", r.refusal(device: "pad", session: 2, now: 5) == nil && r.refusal(device: "phone", session: 1, now: 5) == nil)
check("a plug-in without a number counts as the same one", r.refusal(device: "pad", session: nil, now: 5) == .thisPlugIn)
deny(&r, 2, at: 100)
check("twice: the next plug-in still asks", r.refusal(device: "pad", session: 3, now: 101) == nil)
deny(&r, 3, at: 200)
check("three in ten minutes: paused for ten, whatever is plugged in", r.refusal(device: "pad", session: 4, now: 201) == .pause
      && r.refusal(device: "pad", session: 4, now: 799) == .pause && r.refusal(device: "pad", session: 4, now: 800) == nil
      && r.refusal(device: "pad", session: 3, now: 800) == .thisPlugIn)
var s = CableQuestions()
deny(&s, 1, at: 0); deny(&s, 2, at: 300); deny(&s, 3, at: 601)
check("three over more than ten minutes: no pause", s.refusal(device: "pad", session: 4, now: 602) == nil)
let yes = s.ask(device: "pad", session: 4, key: k1)!.id
_ = s.answer(yes, allow: true, now: 610)
deny(&s, 5, at: 620); deny(&s, 6, at: 630)
check("Allow forgets the refusals before it", s.refusal(device: "pad", session: 7, now: 631) == nil && s.refusal(device: "pad", session: 6, now: 631) == .thisPlugIn)
check("a click on its way as the question comes up answers nothing", !A.takesClick(shownFor: 0) && !A.takesClick(shownFor: 0.49) && A.takesClick(shownFor: 0.5))

// MARK: Kind 20, as each device reads it

func wire(_ r: PairResult) -> PairResult { Wire.decode(PairResult.self, from: Wire.encode(r))! }
func reads(_ r: PairResult) -> P.Answer? { let r = wire(r); return P.answer(ok: r.ok, reason: r.reason, waiting: r.waiting, retryAfter: r.retryAfter) }
let mac = "Mac mini"
check("a device that waits: click Allow, or unlock first, and another answer follows", reads(A.waiting(unlocked: true, waits: true, mac: mac)) == .waiting(locked: false)
      && reads(A.waiting(unlocked: false, waits: true, mac: mac)) == .waiting(locked: true))
let old = wire(A.waiting(unlocked: true, waits: false, mac: mac))
check("a device from before: no waiting, a reason it does not know and words to show", old.waiting == nil && !old.ok && !PairResult.knownReasons.contains(old.reason!)
      && old.unknownReasonMessage == "Click Allow on Mac mini, then tap Mac mini again.")
/// Its fields on the wire: their order there is not the same from one encoding to the next.
func fields(_ r: PairResult) -> NSDictionary? { (try? JSONSerialization.jsonObject(with: Wire.encode(r))) as? NSDictionary }
let oldLocked = wire(A.waiting(unlocked: false, waits: false, mac: mac))
check("a device from before, this Mac locked: the answer it always had", oldLocked.reason == "locked" && oldLocked.message == nil && oldLocked.waiting == nil
      && fields(PairResult(ok: false, reason: PairResult.locked)) == fields(A.waiting(unlocked: false, waits: false, mac: mac)))
let no = wire(A.declined(pause: false, mac: mac, kind: "iPad")), paused = wire(A.declined(pause: true, mac: mac, kind: "iPhone"))
check("Don't Allow: declined, with words for a device from before", reads(no) == .declined(later: false) && no.unknownReasonMessage == "Mac mini didn\u{2019}t allow this iPad. To ask again, unplug it and plug it back in."
      && !no.ok && no.waiting == nil)
check("paused: declined for now", reads(paused) == .declined(later: true) && paused.retryAfter == 600
      && paused.unknownReasonMessage == "Mac mini didn\u{2019}t allow this iPhone. It can ask again in a few minutes.")
check("neither reason is one the first build knows", PairResult.knownReasons.isDisjoint(with: [PairResult.asking, PairResult.declined]))
check("every other answer is the ask's own", ["shown", "openOnMac", "locked", "busy", "closed", "asking", nil].allSatisfy { P.answer(ok: false, reason: $0, waiting: nil, retryAfter: 1) == nil }
      && P.answer(ok: true, reason: nil, waiting: nil, retryAfter: nil) == nil && P.answer(ok: true, reason: "declined", waiting: true, retryAfter: nil) == nil)
let plain = String(decoding: Wire.encode(PairRequest(method: PairRequest.ask, proof: "", name: "iPad", model: "iPad14,1", cable: true)), as: UTF8.self)
check("an ask that does not wait is the one a Mac from before gets", !plain.contains("waits") && !plain.contains("plugged"))
let asked = Wire.decode(PairRequest.self, from: Wire.encode(PairRequest(method: PairRequest.ask, proof: "", name: "iPad", model: nil, cable: true, waits: true, plugged: true)))!
check("an ask that waits, with no tap", asked.waits == true && asked.plugged == true && asked.cable == true && asked.v == PairRequest.version)
check("the record: only \"1\" asks", CableTXT.key == "c" && CableTXT.reads(CableTXT.asks) && !CableTXT.reads(nil) && !CableTXT.reads("0") && !CableTXT.reads(""))
check("the record's key is no other's", ![RecognitionTag.txtKey, HomeDoorTXT.key, VersionTXT.key, EthernetTXT.key].contains(CableTXT.key))

// MARK: The switch as stored

let sign: (Data) -> Data? = { Data("signed:".utf8) + $0 }
let verify: (Data, Data) -> Bool = { m, s in s == Data("signed:".utf8) + m }
let on = A.Record.encode(byItself: true, macID: "AAAA", sign: sign)!, off = A.Record.encode(byItself: false, macID: "AAAA", sign: { _ in nil })!
check("on, signed by this Mac: on; off needs no signature", A.Record.decode(on, macID: "AAAA", verify: verify) && !A.Record.decode(off, macID: "AAAA", verify: verify))
check("never saved: off", !A.Record.decode(nil, macID: "AAAA", verify: { _, _ in true }))
check("another Mac's record, a plain 1, an empty signature, bytes of nothing: off", !A.Record.decode(on, macID: "BBBB", verify: verify)
      && ["1", "1.", "0", "", "2.abcd"].allSatisfy { !A.Record.decode(Data($0.utf8), macID: "AAAA", verify: { _, _ in true }) }
      && !A.Record.decode(Data([0xFF, 0xFE]), macID: "AAAA", verify: { _, _ in true }))
check("no signature to be had: nothing to save", A.Record.encode(byItself: true, macID: "AAAA", sign: { _ in nil }) == nil && A.Record.encode(byItself: true, macID: "AAAA", sign: { _ in Data() }) == nil)

// MARK: The test host's answers

func hook(_ v: String?, synthetic: Bool = true) -> A.TestAnswer? { A.testAnswer(synthetic: synthetic, environment: v.map { ["SILL_TEST_CABLE_ANSWER": $0] } ?? [:]) }
check("the test hook: allow, deny, none; anything else, or another host, is no question", hook("allow:1.5") == .answer(allow: true, after: 1.5) && hook("deny:0") == .answer(allow: false, after: 0)
      && hook("none") == .never && hook(nil) == nil && hook("allow") == nil && hook("allow:-1") == nil && hook("maybe:1") == nil && hook("allow:1", synthetic: false) == nil)

// MARK: The device asks by itself as it is plugged in

func row(_ id: String, cable: Bool = true, asks: Bool = true) -> P.PlugIn.Row { P.PlugIn.Row(id: id, cable: cable, asks: asks) }
var plug = P.PlugIn()
check("plugged in while something else is under way: not now, and not used up", plug.look([row("mini")], idle: false) == nil && plug.spent.isEmpty)
check("then once", plug.look([row("mini")], idle: true) == "mini" && plug.look([row("mini")], idle: true) == nil)
check("unplugged and back in: once more", plug.look([row("mini", cable: false, asks: true)], idle: true) == nil && plug.look([row("mini")], idle: true) == "mini")
check("the row gone and back: once more", plug.look([], idle: false) == nil && plug.look([row("mini")], idle: true) == "mini")
check("never a Mac that does not ask, nor one off the cable", plug.look([row("mini"), row("old", asks: false), row("wifi", cable: false)], idle: true) == nil)
check("two cables: each once", plug.look([row("mini"), row("studio")], idle: true) == "studio" && plug.look([row("mini"), row("studio")], idle: true) == nil)
var tapped = P.PlugIn()
tapped.spend(["mini"])
check("a tap asked there, or the Mac removed this device: not by itself until the next plug-in", tapped.look([row("mini")], idle: true) == nil && tapped.look([], idle: true) == nil
      && tapped.look([row("mini")], idle: true) == "mini")
tapped.again("mini")
check("the wait was cut off with the cable in: again", tapped.look([row("mini")], idle: true) == "mini")
check("paired now, still plugged in: its row stays used up while it does not ask", tapped.look([row("mini", asks: false)], idle: true) == nil && tapped.look([row("mini")], idle: true) == nil)
check("words after a tap always; after its own ask once it was seen waiting", P.speaks(plugged: false, waited: false) && P.speaks(plugged: true, waited: true) && !P.speaks(plugged: true, waited: false))

// MARK: The words

check("the question, with the device's name or its kind", W.question(asker: "\u{201C}Noah\u{2019}s iPad\u{201D}", kind: "iPad") == "Allow \u{201C}Noah\u{2019}s iPad\u{201D} to pair with this Mac?"
      && W.question(asker: nil, kind: "iPhone") == "Allow this iPhone to pair with this Mac?")
check("under it", W.about(kind: "iPad") == "This iPad is plugged in with a USB cable. Once paired, it can see and control this Mac, over Wi\u{2011}Fi and nearby from now on too."
      && W.unsure(kind: "iPad") == "Don\u{2019}t know this iPad? Click Don\u{2019}t Allow.")
check("the buttons, the title and the menu's line", W.allow == "Allow" && W.dontAllow == "Don\u{2019}t Allow" && W.title == "Pair over the USB Cable" && W.menuLine == "Click to answer.")
check("the switch and its line, each way", W.toggle == "Pair over the USB cable without asking"
      && W.footnote(byItself: false) == "When an iPhone or iPad with Sill open is plugged in, this Mac asks you before it pairs."
      && W.footnote(byItself: true).contains("pairs by itself once this Mac is tapped") && W.footnote(byItself: true).hasPrefix("While this Mac is unlocked"))
check("under Require pairing: by itself as before, or when you click Allow", W.requirePairing(byItself: true) == "Each iPhone or iPad pairs once: over the USB cable by itself, or on Wi\u{2011}Fi with a code this Mac shows when the device asks. Everything devices send and receive is encrypted."
      && W.requirePairing(byItself: false) == "Each iPhone or iPad pairs once: over the USB cable when you click Allow on this Mac, or on Wi\u{2011}Fi with a code this Mac shows when the device asks. Everything devices send and receive is encrypted.")
check("what the keychain did not keep", W.switchNotSaved(wanted: true, reason: "x") == "This Mac still asks: Sill couldn\u{2019}t update the keychain (x). Try again."
      && W.switchNotSaved(wanted: false, reason: "x") == "This Mac asks until Sill quits: Sill couldn\u{2019}t update the keychain (x). Try again."
      && W.notSaved(kind: "iPad", reason: "x") == "This iPad isn\u{2019}t paired: Sill couldn\u{2019}t update the keychain (x). Try again.")
check("the device while it waits", P.Copy.waiting(mac: mac, device: "iPad", locked: false) == "Click Allow on Mac mini to pair this iPad."
      && P.Copy.waiting(mac: mac, device: "iPad", locked: true) == "Unlock Mac mini to pair this iPad.")
check("the device after the answer: the Mac's own words for a device from before", P.Copy.declined(mac: mac, device: "iPad", later: false) == no.message
      && P.Copy.declined(mac: mac, device: "iPhone", later: true) == paused.message && P.Copy.paired(mac: mac) == "Paired with Mac mini over the cable. Tap it to connect.")
check("the hint, and a Mac nobody can see", P.Copy.hint(mac: mac) == "Pairs when you click Allow on Mac mini, then connects."
      && P.Copy.cantSeeScreen(mac: mac, device: "iPad") == "Can\u{2019}t see Mac mini\u{2019}s screen? Connect this iPad to it with a cable, then click Allow on the Mac through Screen Sharing.")

print(fails == 0 ? "ALL PASS (\(passes))" : "\(fails) FAIL, \(passes) pass")
if fails > 0 { exit(1) }
