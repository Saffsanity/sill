"""Mutants of SoundKey.swift, which main.swift must catch, and of the places the app hangs on it, which rules.py must.
usage: mutants.py ROOT"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
import module, rules
F = "iOSClient/SoundKey.swift"
M = [
    ("off by default", F, "static let defaultOn = true", "static let defaultOn = false"),
    ("another key", F, '"Sill.soundKey"', '"Sill.sound"'),
    ("a key for a Mac without sound", F, "guard let sendAudio else { return nil }", "guard let sendAudio else { return .off }"),
    ("Mute before off for every device", F, ["        if !sendAudio { return .off }\n        if muted { return .muted }\n"], ["        if muted { return .muted }\n        if !sendAudio { return .off }\n"]),
    ("the Mac's note before Mute", F, "if muted { return .muted }", "if muted, note == nil { return .muted }"),
    ("the note not heard", F, "return note == nil ? .on : .failed", "return .on"),
    ("a tap that turns everyone's sound off", F, "case .on: return .mute", "case .on: return .turnOn"),
    ("a tap that keeps it muted", F, "case .muted: return .unmute", "case .muted: return .mute"),
    ("a tap that only unmutes with Send Audio off", F, "case .off: return .turnOn", "case .off: return .unmute"),
    ("another try by itself", F, "case .failed: return .openSettings", "case .failed: return .turnOn"),
    ("lit while muted", F, "case .on: return .lit\n        case .muted, .off: return .plain", "case .on, .muted: return .lit\n        case .off: return .plain"),
    ("no orange", F, "case .failed: return .warning", "case .failed: return .plain"),
    ("no slash", F, 'case .muted, .off: return "speaker.slash"', 'case .muted, .off: return "speaker"'),
    ("the word never Muted", F, 'state == .muted ? String(localized: "Muted") : String(localized: "Sound")', 'String(localized: "Sound")'),
    ("the word Muted with Send Audio off", F, 'state == .muted ? String(localized: "Muted") : String(localized: "Sound")', 'state == .muted || state == .off ? String(localized: "Muted") : String(localized: "Sound")'),
    ("the Mac's reason not spoken", F, 'String(localized: "No sound.") + sentenceGap + (note ?? "")', 'String(localized: "No sound.")'),
    ("the action's words the wrong way round", F, 'on ? String(localized: "Turn off Send Audio', '!on ? String(localized: "Turn off Send Audio'),
    ("the device that asked is told", F, "before == true && after == false && !asked", "before == true && after == false"),
    ("told on connecting", F, "before == true && after == false && !asked", "before != false && after == false && !asked"),
    ("told as it comes on", F, "before == true && after == false && !asked", "before != nil && before != after && !asked"),
    ("told at every word", F, "before == true && after == false && !asked", "before != nil && after == false && !asked"),
    ("the footnote without the hold", F, " Hold it to turn Send Audio on or off for every device.", ""),
]
R = [
    ("another try in the orange state", "iOSClient/StreamClient+Trust.swift", "        case .openSettings: openSettingsAt(.sendAudio)\n", "        case .openSettings: sendSound(true); openSettingsAt(.sendAudio)\n"),
    ("on for every device, still muted here", "iOSClient/StreamClient+Trust.swift", "            sendSound(true)\n            mute(false)\n", "            sendSound(true)\n"),
    ("the ledger first", "iOSClient/StreamClient.swift", "        soundSettingsCame(state)     // before the ledger, which then has only the new word\n        let refused = settings.receive(state)\n",
        "        let refused = settings.receive(state)\n        soundSettingsCame(state)\n"),
    ("Sound Key does nothing", "iOSClient/PortraitStreamScreen.swift", "soundKey ? share.shown : share.shown.filter { $0 != .sound }", "share.shown"),
    ("the Mac keeps sending", "iOSClient/HostSettingsPanel.swift", "Everything else keeps playing.", "\\(mac) keeps sending and playing it."),
]
ok, caught = module.mutate("sound-key", M, sys.argv[1]), 0
for name, path, old, new in R:
    def read(p, path=path, old=old, new=new):
        text = open(os.path.join(sys.argv[1], p)).read()
        if p != path: return text
        assert text.count(old) == 1, f"{name}: found {text.count(old)} times"
        return text.replace(old, new)
    bad = rules.failures(read)
    caught += bool(bad)
    print(f"{'caught' if bad else 'MISSED'} {name}: {bad[0] if bad else ''}", flush=True)
print(f"{(len(M) if ok else 0) + caught} of {len(M) + len(R)} mutants caught")
sys.exit(0 if ok and caught == len(R) else 1)
