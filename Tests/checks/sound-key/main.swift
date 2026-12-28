import Foundation

// SoundKey (iOSClient/SoundKey.swift), the key row's Sound, and what its taps do to the settings ledger.
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias K = SoundKey

// The switch.
check(K.switchKey == "Sill.soundKey" && K.defaultOn, "Sound Key is this device's own, on unless turned off")

// The state, in every combination, from the words of the rule.
let note = "Couldn’t get the sound: macOS didn’t answer. It’s off until a device connects again."
for send in [nil, false, true] as [Bool?] { for muted in [false, true] { for why in [nil, note] as [String?] {
    let want: K.State? = send == nil ? nil : send == false ? .off : muted ? .muted : why != nil ? .failed : .on
    check(K.state(sendAudio: send, muted: muted, note: why) == want, "Send Audio \(String(describing: send)), muted \(muted), note \(why != nil)")
} } }

// Each state: what a tap does, how it looks, what it says.
let table: [(K.State, K.Tap, K.Look, String, String, String)] = [
    (.on, .mute, .lit, "speaker.wave.2.fill", "Sound", "On"),
    (.muted, .unmute, .plain, "speaker.slash", "Muted", "Muted on this iPhone"),
    (.off, .turnOn, .plain, "speaker.slash", "Sound", "Off for every device"),
    (.failed, .openSettings, .warning, "speaker.badge.exclamationmark", "Sound", "No sound. " + note),
]
check(table.map(\.0) == K.State.allCases, "every state is here")
for (state, tap, look, symbol, word, spoken) in table {
    check(K.tap(state) == tap, "\(state): a tap")
    check(K.look(state) == look, "\(state): its look")
    check(K.symbol(state) == symbol, "\(state): its symbol")
    check(K.Copy.word(state) == word, "\(state): its word")
    check(K.Copy.spoken(state, note: note, device: "iPhone") == spoken, "\(state): VoiceOver")
}

// The words.
check(K.Copy.title == "Sound Key", "the switch's name")
check(K.Copy.footnote(device: "iPad") == "Tap Sound to mute just this iPad. Hold it to turn Send Audio on or off for every device.", "the line under it")
check(K.Copy.mute(device: "iPhone") == "Mute This iPhone" && K.Copy.send == "Send Audio" && K.Copy.sendUnder == "On every connected device", "the menu")
check([K.muteSymbol, K.sendSymbol] == ["speaker.slash", "speaker.wave.2"], "the menu's symbols")
check(K.Copy.offForAll == "Sound is off for every device", "the line on the other devices")
check(K.Copy.label(mac: "Mac mini") == "Sound from Mac mini", "VoiceOver's name for the key")
check(K.Copy.sendAction(on: true) == "Turn off Send Audio for every device" && K.Copy.sendAction(on: false) == "Turn on Send Audio for every device", "and its action")

// A tap, followed to the Mac and back.
func settings(_ send: Bool?) -> StreamSettings {
    StreamSettings(maxFPS: 60, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false, directWireless: false,
                   sendAudio: send, virtualDesktop: nil, virtualDesktopApps: nil)
}
func state(_ send: Bool?, answering: Int? = nil) -> HostSettingsState {
    HostSettingsState(settings: settings(send), persistent: true, virtualDisplayAvailable: true, softwareEncoder: false, answering: answering, sessionPaired: false)
}
func key(_ l: SettingsLedger, muted: Bool = false) -> K.State? { K.state(sendAudio: l.displayed?.sendAudio, muted: muted, note: l.host?.audioNote) }
/// What StreamClient.soundSettingsCame asks, before the ledger takes the state.
func tells(_ l: SettingsLedger, _ s: HostSettingsState) -> Bool {
    K.tellsOff(before: l.host?.settings.sendAudio, after: s.settings.sendAudio, asked: l.pending[.sendAudio]?.change.sendAudio == false)
}

var mine = SettingsLedger()
check(key(mine) == nil, "no key before the Mac's first word")
check(!tells(mine, state(false)), "connecting to a Mac with Send Audio off says nothing")
_ = mine.receive(state(false))
check(key(mine) == .off, "Send Audio off")
let sent = mine.pick(HostSettingsChange(sendAudio: true), token: 1, now: 0)
check(sent?.sendAudio == true && sent?.fields == [.sendAudio], "the tap sends Send Audio on, and nothing else, from an unpaired session too")
check(key(mine) == .on, "and the key is lit at once")
check(!tells(mine, state(false)), "a word from the Mac while the pick waits says nothing: it was off already")
var refused = mine
check(refused.receive(state(false, answering: 1)) == [.sendAudio] && key(refused) == .off, "a Mac that refuses it: the key goes back by itself")
check(mine.receive(state(true, answering: 1)).isEmpty && key(mine) == .on, "a Mac that takes it: on")
check(!tells(mine, state(true)), "on, and on again: nothing")

// Off for every device, from here: this device says nothing, the broadcast before its answer or the answer itself; the other does.
var other = SettingsLedger()
_ = other.receive(state(true))
_ = mine.pick(HostSettingsChange(sendAudio: false), token: 2, now: 1)
check(key(mine) == .off, "grey at once")
check(!tells(mine, state(false)) && !tells(mine, state(false, answering: 2)), "the device that asked is not told")
check(tells(other, state(false)), "the other device is")
_ = other.receive(state(false))
check(!tells(other, state(false)), "and once: the next word says it is still off")
check(!tells(other, state(true)), "on again: no line")
_ = other.receive(state(true))
_ = other.pick(HostSettingsChange(maxFPS: 120), token: 3, now: 2)
check(tells(other, state(false)), "a pick of something else of this device's changes nothing")
_ = other.pick(HostSettingsChange(sendAudio: true), token: 4, now: 2)
check(tells(other, state(false)), "nor does having asked for it on")

// A Mac without sound: no key, and nothing is ever asked of it.
var old = SettingsLedger()
_ = old.receive(state(nil))
check(key(old) == nil && key(old, muted: true) == nil, "a Mac without sound: no key")
check(old.pick(HostSettingsChange(sendAudio: true), token: 1, now: 0) == nil, "and nothing sent to it")
check(!tells(old, state(nil)), "nor said")
// Its first words, as such a Mac sends them: no `sendAudio` in the JSON at all.
let json = #"{"settings":{"maxFPS":60,"bitrate":15000000,"captureScale":2,"prioritizeSpeed":false,"virtualDisplay":false},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false}"#
let first = try? JSONDecoder().decode(HostSettingsState.self, from: Data(json.utf8))
check(first != nil && K.state(sendAudio: first?.settings.sendAudio, muted: false, note: first?.audioNote) == nil, "the first public builds' own words: no key")
check(K.noticeSeconds == 4, "the line shows for four seconds, as a recording's note")

print("sound-key: \(checks - failures) of \(checks) checks pass")
exit(failures == 0 ? 0 : 1)
