#!/usr/bin/env python3
"""The pacing harness's queue line, put into each side's copy of StreamServer.swift by build.sh (never
into the repository, and the same on every side, so main, a pull request and the working tree are
measured alike; docs/steps/2026-11-29-home-pacing.md). A filter: StreamServer.swift on stdin, the
instrumented copy on stdout.
- Every `client.pendingBytes += data.count` (a message handed to a connection: `send` and the sound's
  `sendAudio`) notes the largest queue that client reached (PacingQueue.note).
- The sweep, once a second, prints one line per client: "HXQ <endpoint> peak <largest queue since the
  last sweep, bytes> now <queue> msgs <inflight> frames <inflightFrames> audio <sound messages not
  taken>" (summarize.py's queue column).
With --helper it prints PacingQueue.swift instead, which the instrumented copy calls.
A StreamServer without one of these lines (an old base) is left without that part, said on stderr."""
import re, sys

HELPER = '''import Foundation
/// The pacing harness's queue line (Scripts/pacing/instrument.py), only in the harness's copies of
/// StreamServer.swift: the largest `pendingBytes` each client reached between two sweeps. On the
/// network queue, as everything it is called from.
enum PacingQueue {
    static var peak: [ObjectIdentifier: Int] = [:]
    static func note(_ c: AnyObject, _ bytes: Int) {
        let k = ObjectIdentifier(c)
        if bytes > (peak[k] ?? 0) { peak[k] = bytes }
    }
    static func take(_ c: AnyObject, _ now: Int) -> Int {
        let k = ObjectIdentifier(c)
        let v = max(peak[k] ?? 0, now)
        peak[k] = now
        return v
    }
}
'''

if "--helper" in sys.argv:
    sys.stdout.write(HELPER)
    sys.exit(0)

s = sys.stdin.read()
n = s.count("client.pendingBytes += data.count\n")
s = s.replace("client.pendingBytes += data.count\n",
              "client.pendingBytes += data.count; PacingQueue.note(client, client.pendingBytes)\n")
audio = "audioUnsent" in s
line = ('        for c in clients.values { print("HXQ \\(c.connection.endpoint) peak \\(PacingQueue.take(c, c.pendingBytes)) '
        'now \\(c.pendingBytes) msgs \\(c.inflight) frames \\(c.inflightFrames) audio \\('
        + ("c.audioUnsent" if audio else "0") + ')") }\n')
sweep = re.search(r"\n    private func sweep\(\) \{\n(?:.*\n)*?        lastSweepAt = now\n", s)
if sweep:
    s = s[:sweep.end()] + line + s[sweep.end():]
print(f"instrument.py: the queue noted at {n} sends; the sweep's line {'added' if sweep else 'NOT added (no sweep found)'}",
      file=sys.stderr)
sys.stdout.write(s)
