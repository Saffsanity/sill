"""What the watch of a new pairing's session must keep to (README.md). usage: rules.py [ROOT]"""
import os, re, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
def read(p):   # without its comments
    text = open(os.path.join(root, "iOSClient", p), encoding="utf-8").read()
    return "\n".join(re.sub(r"(^|\s)//.*", "", l) for l in text.split("\n"))
def body(t, head):   # a method's, from its first line to its closing brace
    i = t.find(head)
    return "" if i < 0 else t[i:t.index("\n    }\n", i)]
rules = []
def rule(ok, name): rules.append(bool(ok)); print(("ok   " if ok else "FAIL ") + name)

client, remote, home = (read(f"StreamClient{n}.swift") for n in ("", "+Remote", "+Home"))
END = "        endAfterPairingWatch()\n"
def before(text, head, act):   # the watch ends in that method, at its top level, before `act`
    b = body(text, head)
    return 0 <= b.find("\n" + END) < b.find(act)
rule(before(client, "func connect(to mac: FoundMac", "if let ask = homeAsk") and before(client, "func connect(to mac: FoundMac", "dialSaved("), "a tap on a Mac ends it, whichever way the Mac is dialed")
rule(before(remote, "func connectRemotely(", "dialSaved("), "so does Connect Remotely")
rule(before(remote, "private func startPairing(", "RemoteConnector("), "so does a pairing from away")
rule(before(home, "private func homeProof(", "HomeDialer("), "so does one at home")
end = body(remote, "func endAfterPairingWatch()")
rule("watch.cancel()" in end and "afterPairingWatch = nil" in end, "ended for good")
rule("if case .paired = pairing { pairing = .idle }" in end and end.count("pairing = ") == 1, "the checkmark goes with it, and no other card")
rule(not re.search(r"connection|cancelRemoteDial|status|tearDown|reconnect", end), "and nothing else is let go or said")
failed = body(remote, "func remoteDialFailed(")
rule("case .afterPairing:\n            endAfterPairingWatch()" in failed and "if s?.why == .afterPairing { endAfterPairingWatch() }" in body(remote, "private func endWithNotice(")
     and "pairing = " not in failed, "the pairing's dial that fails takes no other pairing's card either")
for text, head, dial in ((remote, "private func paired(", "dialSaved(macID, why: .afterPairing)"), (home, "private func sessionAfterHomePairing(", "dialRow(")):
    b = body(text, head)
    rule(0 <= b.find(dial) < b.find("afterPairingWatch = watch") and "endAfterPairingWatch" not in b and ".now() + 10, execute: watch" in b, f"it starts after the pairing's own dial: {head[13:-1]}")

print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
