"""What the limits of a dial at home must keep to (README.md). usage: rules.py [ROOT]"""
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

client, home = read("StreamClient.swift"), read("StreamClient+Home.swift")
dial = body(client, "func connect(to endpoint: NWEndpoint, name: String")
def limit(after):   # the first guard of the timer that starts at `after`
    i = dial.find(after)
    return "" if i < 0 else dial[dial.index("guard ", i):dial.index("else { return }", i)]
waits, redial = limit("asyncAfter(deadline: .now() + 5)"), limit("asyncAfter(deadline: .now() + Self.reconnectDialWait)")
for name, guard in (("waiting for a network", waits), ("the automatic reconnect's", redial)):
    rule("self.connection === c" in guard and "!self.connected" in guard, f"five seconds, {name}: this dial alone, and no session")
    rule("c.state != .ready" in guard, f"five seconds, {name}: never a connection that got through")
rule("self.reconnect != nil" in redial, "the reconnect's own limit is the reconnect's alone")
ready = dial[dial.index("case .ready:"):dial.index("case .waiting(let e):")]
rule("self.awaitFirstList(c)" in ready, "a connection that got through has its first window list to bring")
first = body(home, "func awaitFirstList(")
rule("guard let self, self.connection === c, !self.connected else { return }" in first and "RemoteDialPolicy.firstListDeadline" in first, "…within ten seconds, or it ends")

print(f"rules: {sum(rules)} passed, {len(rules) - sum(rules)} failed")
sys.exit(0 if all(rules) else 1)
