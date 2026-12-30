"""Where the app writes the Mac's copy on this device (iOSClient/StreamClient+Clipboard.swift), which no compiled check sees.
usage: rules.py ROOT"""
import os, re, sys
text = open(os.path.join(sys.argv[1], "iOSClient", "StreamClient+Clipboard.swift"), encoding="utf-8").read()
code = "\n".join(re.sub(r"(^|\s)//.*", "", l) for l in text.split("\n"))
def body(head):
    t = code[code.index(head):]; return t[:t.index("\n    }\n")]
def rule(ok, name):
    rules.append(bool(ok)); print(("ok   " if ok else "FAIL ") + name)
rules = []
write, leave = body("    func receiveClipboard("), body("    private func clipboardLeavesFront(")
asked = write.find("ClipboardPolicy.keepsOwnCopy(left: sceneInFront ? nil : clipboardAtLeaving,")
rule(-1 < asked < write.find("board.setItems("), "asked before the Mac's copy is written: is something of the person's own there, copied since the window left")
rule("wrote: Self.clipboardWroteUntil == nil ? nil : clipboardHandled" in write, "the Mac's own copy is told from it")
taken = write.find("ClipboardPolicy.landed(before: before, after: board.changeCount) else {")
rule(-1 < taken and "            return\n        }\n        Self.keepClipboardHandled(" in write[taken:], "a write iOS did not take is not noted as the Mac's")
rule("guard displayView.window?.windowScene === scene else { return }" in leave and "clipboardAtLeaving = Self.pasteboard.changeCount" in leave, "what the clipboard held as this window left, no other window's leaving")
seen = body("    func observeClipboardActivation()")
rule("UIScene.willDeactivateNotification" in seen and "self?.clipboardLeavesFront(note.object as? UIScene)" in seen and "self.clipboardLeavesFront(nil)" in seen, "remembered as the window leaves the front")
sys.exit(0 if all(rules) else 1)
