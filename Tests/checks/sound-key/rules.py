"""The places the app hangs on SoundKey, read from the source. usage: rules.py ROOT (exit 1: one fails)"""
import os, re, sys

def body(text, start):
    """From `start` to the line that closes its brace, by indentation."""
    i = text.index(start)
    line = text.rfind("\n", 0, i) + 1
    indent = re.match(r" *", text[line:]).group(0)
    return text[i:text.index("\n" + indent + "}\n", i)]

def failures(read):
    out = []
    def rule(name, ok):
        if not ok: out.append(name)
    try:
        trust, audio, client = read("iOSClient/StreamClient+Trust.swift"), read("iOSClient/StreamClient+Audio.swift"), read("iOSClient/StreamClient.swift")
        row, panel = read("iOSClient/PortraitStreamScreen.swift"), read("iOSClient/HostSettingsPanel.swift")
        tap = body(trust, "private func tapSound()")
        rule("a tap where the Mac says why no sound comes opens Settings and does nothing else",
             re.search(r"case \.openSettings: openSettingsAt\(\.sendAudio\)\n\s*}", tap))
        rule("a tap with Send Audio off turns it on and unmutes this device", re.search(r"case \.turnOn:\n\s*sendSound\(true\)\n\s*mute\(false\)\n", tap))
        rule("a tap asks for Send Audio in that one state alone", tap.count("sendSound(") == 1)
        came = body(client, "func receiveSettings(_ sent: HostSettingsState)")
        rule("the line is asked for before the ledger has the new word", 0 < came.find("soundSettingsCame(state)") < came.find("settings.receive(state)"))
        rule("nothing in the sound's own code asks for Send Audio", "changeSettings" not in audio)
        rule("Sound Key takes Sound out of the row", 'soundKey ? share.shown : share.shown.filter { $0 != .sound }' in row
             and row.count("share.shown") == 2)
        rule("the switch in Settings", "one(.soundKey)" in panel and "Toggle(isOn: rowSwitch($soundKey, KeyRowKeys.soundKey))" in panel and "SoundKey.Copy.footnote(device: device)" in panel)
        footer = body(panel, "static func sendAudioFooter(")
        rule("Mute's footnote stays true of a Mac that stops sending what nobody hears", "keeps sending" not in footer and "Everything else keeps playing." in footer)
    except ValueError as e:
        out.append(f"a place is gone: {e}")
    return out

if __name__ == "__main__":
    root = sys.argv[1]
    bad = failures(lambda p: open(os.path.join(root, p)).read())
    for b in bad: print("FAIL (source):", b)
    print(f"sound-key: the source's 8 rules: {'all hold' if not bad else str(len(bad)) + ' fail'}")
    sys.exit(1 if bad else 0)
