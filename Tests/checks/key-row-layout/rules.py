"""The places the app hangs on a key row of one's own, read from the source. usage: rules.py ROOT (exit 1: one fails)"""
import os, re, sys

FILES = ["KeyRowLayout", "KeyRowKeys", "KeyRowMac", "KeyRowStore", "KeyRowCopy", "KeyRowOwn", "KeyRowEditor", "KeyRowCopyText"]


def failures(read):
    out = []
    def rule(name, ok):
        if not ok: out.append(name)
    row, own, editor = read("iOSClient/PortraitStreamScreen.swift"), read("iOSClient/KeyRowOwn.swift"), read("iOSClient/KeyRowEditor.swift")
    panel, store, project = read("iOSClient/HostSettingsPanel.swift"), read("iOSClient/KeyRowStore.swift"), read("iOSClient/Sill.xcodeproj/project.pbxproj")
    rule("without a layout the row is Sill's own code, asked first and alone",
         "            if let own {\n" in row and "                ownRow(own)\n            } else if keys == .phone && PhoneKeyRow.scrolls(" in row and row.count("ownRow(own)") == 1)
    rule("the row reads this screen's layout", "return kept.layouts[slot]" in row and "keys == .phone ? .phone : .halves" in row)
    rule("whatever is held comes up as the row changes, goes or is covered",
         row.count("releaseCaps(); stopHolds(); stopFunctions(); stopOwn() }") == 5
         and "onChange(of: mac.offered) { _, _ in if own != nil { releaseCaps()" in row
         and "func releaseCaps() {\n        cancelArrowScrub()\n        heldCap.releaseAll().forEach(send)" in row)
    rule("both rows of keys can bring Finder forward and save the picture", row.count("launch: { client.launch(bundleID: $0) }, savePicture: { client.savePicture($0) },\n               pictureNow: { client.pictureNow($0) }") == 2)
    rule("Sill's Own keeps nothing", "guard preset.id != KeyRowPreset.own else { return change(to: nil) }" in editor)
    rule("Reset keeps nothing", "store.set(nil, for: slot)" in editor)
    rule("the row and the editor hide the same keys", "hidden: here.hides" in own and "hidden: here.hides" in editor)
    rule("everything a drag does is VoiceOver's too", "ForEach(choices.filter { $0.refused == nil && !$0.on }) { one in Button(one.title, action: one.act) }" in editor)
    rule("the switches of the Keys group turn the rows people made",
         all(f"Toggle(isOn: rowSwitch(${s}, KeyRowKeys.{k}{e}))" in panel
             for s, k, e in [("arrowKeys", "arrowKeys", ", slots: [.phone]"), ("functionKeys", "functionKeys", ""), ("soundKey", "soundKey", "")]))
    rule("Settings opens the editor", "MenuRow(title: KeyRowCopy.title, lines: [KeyRowCopy.rowNote])" in panel and "KeyRowEditor(client: client" in panel)
    rule("the editor over Bar and Keys, in Settings' own pager: its swipe back, and nothing under it goes back meanwhile",
         "if page == .bar {" in panel and "covered: !deep.isEmpty || keyRowShown || tourRun != nil)" in panel and "if keyRowShown {\n            withAnimation(pageMotion) { keyRowShown = false }\n            return" in panel)
    rule("the row and the editor go by what this Mac says it does now", own.count("macDoes: KeyRowMac.does(mac.offered))") == 1 and editor.count("macDoes: KeyRowMac.does(mac.offered))") == 1
         and "macDoes: " not in row and row.count("mac: client.macKeys, tell: { client.tell($0) },") == 2 and "mac: client.macKeys, fold: duoFold" in panel)
    rule("Sleep is held: a finger's tap only says so", "guard sleepHold.activated([], at: ProcessInfo.processInfo.systemUptime) else { return }\n        guard UIAccessibility.isVoiceOverRunning" in own
         and "action: { if key == .sleep { sleepActivated(entry.id) } else { pressMac(key, entry) } }" in own)
    rule("a key asks once until its answer", "guard !macAsked.contains(entry.id) else { return }" in own and "if let id { macAsked.remove(id) }" in own)
    rule("an app is opened as the Apps list does it, a place by the Mac", "if key == .open, let app = entry.own?.app {\n            launch?(app)" in own)
    rule("the toggles are asked as they come, never by a clock", ".onChange(of: KeyRowMac.toggles(layout.all, here: here), initial: true)" in own and "Timer.scheduled" not in own and "Timer.publish" not in own)
    rule("nothing here is sent: the layouts are the device's own", all(w not in store for w in ("client", "Wire", "send(")))
    rule("a tap on a key ends the hint for good, by a finger or VoiceOver", "chosen = id\n        tapped = true" in editor and editor.count("choose(entry.id)") == 2)
    rule("iOS's own blur at a scroll view's edges stays off the keys", ".modifier(SystemEdgeEffect(hidden: .all))" in editor)
    rule("the hint runs with the editor alone, and VoiceOver hears it", ".task(id: tapped) { await showHint() }" in editor and "Announcement(KeyRowCopy.hint)" in editor)
    rule("Reset does not bring the hint back", editor.count(" tapped = true") == 1 and "tappedKey" not in store)
    rule("a tapped key's menu is headed by its name and what it does",
         'KeyChoices(title: title(entry), does: KeyRowKeys.byID[entry.key]?.does ?? "", choices: choices)' in editor
         and "Text(title).font(.subheadline.weight(.semibold))" in editor and "if !does.isEmpty { Text(does)" in editor)
    rule("the menu's name and line stand under the rows' words: the same unseen check mark in front",
         editor.count('Image(systemName: "checkmark").font(.footnote.weight(.semibold)).opacity(0).accessibilityHidden(true)') == 1
         and editor.count('Image(systemName: "checkmark").font(.footnote.weight(.semibold)).opacity(one.on ? 1 : 0).accessibilityHidden(true)') == 1)
    rule("Pinned draws an empty spot for each key that can still be pinned, with no cap",
         "        let slots = Int(room.rounded(.down))\n" in editor and "ForEach(0..<max(0, slots), id: \\.self) { _ in EmptySlot() }" in editor)
    ids = {f: re.findall(r"(\w{24}) /\* " + f + r"\.swift(?: in Sources)? \*/ = ", project) for f in FILES}
    rule("each file's two entries in the project are its own", all(len(i) == 2 for i in ids.values()) and len({x for i in ids.values() for x in i}) == 2 * len(FILES))
    rule("the project builds every file", all(project.count(f"{f}.swift") == 6 for f in FILES))
    return out


if __name__ == "__main__":
    root = sys.argv[1]
    bad = failures(lambda p: open(os.path.join(root, p)).read())
    for b in bad: print("FAIL (source):", b)
    print(f"key-row-layout: the source's 26 rules: {'all hold' if not bad else str(len(bad)) + ' fail'}")
    sys.exit(1 if bad else 0)
