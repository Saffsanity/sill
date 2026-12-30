"""Mutants of Sources/SillHost/TestLink.swift and of where the host uses it: each changes one place and must make the check fail."""
import os
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import module

F = "Sources/SillHost/TestLink.swift"

MUTANTS = [
    ("T1 up not as down", F, 'up = values["up"] ?? down', 'up = values["up"] ?? 1'),
    ("T2 a key twice", F, "values[pair[0]] == nil,\n", "true,\n"),
    ("T3 any host may have it", F, 'guard testHost else { return (nil, "SILL_TEST_LINK ignored: only', 'guard testHost || loopback else { return (nil, "SILL_TEST_LINK ignored: only'),
    ("T4 one that listens everywhere too", F, "guard loopback else {", "guard loopback || testHost else {"),
    ("T5 no headers on the link", F, "static let overhead = 52", "static let overhead = 0"),
    ("T6 no half round trip", F, "lastArrival = max(lastArrival, done + half + late())", "lastArrival = max(lastArrival, done + late())"),
    ("T7 out of order for jitter", F, "lastArrival = max(lastArrival, done + half + late())", "lastArrival = done + half + late() * 3"),
    ("T8 an acknowledgement at once", F, "add(now + half + late(), .acknowledged(delivered, order))", "add(now, .acknowledged(delivered, order))"),
    ("T9 the first window 20", F, "static let firstWindow = 10.0", "static let firstWindow = 20.0"),
    ("T10 the window never grows", F, "window += window < threshold ? 1 : Self.growth / window", "window += 0"),
    ("T11 a loss leaves the window", F, "window = max(2, window * Self.shrink)", "window = max(2, window)"),
    ("T12 the send buffer without end", F, "var taken: Int { min(offered, acknowledged + buffer) }", "var taken: Int { offered }"),
    ("T13 what is past a gap handed on", F, "while let first = ahead.first, first.from <= delivered {", "while let first = ahead.first {"),
    ("T14 a loss not sent again", F, "            if !missing.isEmpty {", "            if missing.count > 1_000_000 {"),
    ("T15 half the loss", F, "self.loss = loss / 100", "self.loss = loss / 200"),
    ("T16 the seed not read", F, "random = seed", "random = 1"),
    ("T17 a loss with nothing after it, at once", F, "add(now + max(Self.leastLate, 2 * (done + 2 * half - now)), .late(order))", "add(now + 0.05, .late(order))"),
    ("T18 a queue without end", F, "let dropped = (start - now) * rate + size > Double(queue)", "let dropped = (start - now) * rate + size > Double(queue) * 1000"),
    ("T19 the link idle still counts", F, "let start = max(free, now)", "let start = free"),
    ("T20 taken once it has arrived", F, "messages[untaken].end <= down.taken {", "messages[untaken].end <= down.delivered {"),
    ("T21 a message's end left behind", F, "let there = min(m.data.count, down.delivered - m.start)", "let there = min(m.data.count - 1, down.delivered - m.start)"),
    ("T22 the device's bytes not delayed", F, "let more = up.delivered - read", "let more = up.offered - read"),
    ("T23 its end before its last bytes", F, "let end = coming.isEmpty ? ended : nil", "let end = ended"),
    ("T24 a cancelled connection's sends forgotten", F, "for case .contentProcessed(let taken) in waiting { taken(.posix(.ECANCELED)) }", "_ = waiting"),
    ("T25 its read forgotten", F, "            w.done(nil, nil, false, .posix(.ECANCELED))", "            _ = w"),
    ("T26 more unacknowledged than the buffer", F, "var unacknowledged: Int { down.taken - down.acknowledged }", "var unacknowledged: Int { down.offered - down.acknowledged }"),
    ("T27 a caller called back inside its call", F, "        messages.append(Message(data: data, start: start, end: down.offered, completion: completion))\n        stepSoon()",
     "        messages.append(Message(data: data, start: start, end: down.offered, completion: completion))\n        step()"),
]
# The host's own lines are read as text by the check: no compiling again, the same binary against a changed copy of the two files.
S = "Sources/SillHost/StreamServer.swift"
C = "Sources/SillHost/StreamCoordinator.swift"
WIRING = [
    ("W1 a part of a file passes it by", S, "        client.send(content: data, completion: .contentProcessed { [weak self, weak client] error in\n            guard let client else { return }\n            client.pendingBytes -= data.count",
     "        client.connection.send(content: data, completion: .contentProcessed { [weak self, weak client] error in\n            guard let client else { return }\n            client.pendingBytes -= data.count"),
    ("W2 a payload passes it by", S, "        client.receive(minimumIncompleteLength: want,", "        c.receive(minimumIncompleteLength: want,"),
    ("W3 the kernel's count of what is acknowledged", S, "        if let link = client.weakLink { return client.handed - client.pendingBytes - link.unacknowledged }\n", ""),
    ("W4 a goodbye overtakes", S, "if let link { link.send(content: data, size: wireBytes(data.count), completion: sent) } else { connection.send(content: data, completion: sent) }",
     "connection.send(content: data, completion: sent)"),
    ("W5 no device gets one", S, "        if let weakLink { client.weakLink = TestLink(weakLink, connection: client.connection, queue: queue) }\n", ""),
    ("W6 a host that listens everywhere", C, "loopback: server.loopbackOnly, environment: env)\n        server.weakLink", "loopback: true, environment: env)\n        server.weakLink"),
]


def wiring(root):
    import tempfile
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "m")
        ok, log = module.build("test-link", root, exe)
        if not ok:
            print(log); return 0
        os.makedirs(os.path.join(t, "Sources/SillHost"))
        for name, rel, old, new in WIRING:
            for f in (S, C):
                text = open(os.path.join(root, f)).read()
                if f == rel:
                    if text.count(old) != 1:
                        print(f"NOT APPLIED {name}: pattern found {text.count(old)} times", flush=True); break
                    text = text.replace(old, new)
                open(os.path.join(t, f), "w").write(text)
            else:
                r = subprocess.run([exe], cwd=t, capture_output=True, text=True, timeout=60)
                caught += r.returncode != 0
                print(("caught   " if r.returncode else "SURVIVED ") + name, flush=True)
    return caught


if __name__ == "__main__":
    good = module.mutate("test-link", MUTANTS, sys.argv[1])
    n = wiring(sys.argv[1])
    print(f"{(len(MUTANTS) if good else 0) + n} of {len(MUTANTS) + len(WIRING)} mutants caught")
    sys.exit(0 if good and n == len(WIRING) else 1)
