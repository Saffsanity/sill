"""What the reconnect of a session that ended out of sight must keep to (README.md). usage: rules.py [ROOT]"""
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

client, remote = read("StreamClient.swift"), read("StreamClient+Remote.swift")
back, away = body(client, "func resumeHeldReconnect()"), body(remote, "func endSessionInBackground()")
rule("reconnectAtReturn = lostReconnect(" in away and "pathAtLoss: pathSignature" in body(remote, "private func lostReconnect("), "the network is noted as the session ends")
rule("guard var r = reconnectAtReturn" in back and "reconnect = r" in back and "pathAtLoss" not in back and "pathSignature" not in back, "and kept at the return")
rule("r.lostAt = ProcessInfo.processInfo.systemUptime" in back, "its times count from the return")
rule("guard !connected, reconnect == nil else { return }" in back and "reconnectAtReturn = nil" in back, "once, and never beside a session or another reconnect")
rule("pathChangedSinceLoss: pathSignature != r.pathAtLoss" in remote, "the dial asks whether the network is another one since")

print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
