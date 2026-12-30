#!/usr/bin/env python3
"""Automatic Frame Rate's rule as a model, written before the Swift and apart from it (docs/auto-frame-rate-plan.md): the check's
specification. `model.py DIR` writes DIR/links.txt: connections made up second by second, what the Mac would have seen, and the rate the
rule gives after each. The Swift has to give the same one at every second.

A line of links.txt: a case "= NAME;steps;" or a second "sent,withheld,age,reading,bitrate,event,rate" (age and reading empty where there
is none; event: r restarted, a list of steps 60/30 followed, or empty)."""
import os, random, sys

class Auto:
    def __init__(s, steps):
        s.L = steps; s.i = 0; s.h = []; s.wait = 30; s.up = None; s.since = 0; s.clean = 0; s.trial = False; s.rose = False
        s.sp = []; s.ages = []; s.moved = 0; s.failed = 0.0; s.skip = 0; s.q = None; s.moves = []; s.t = 0
    @property
    def rate(s): return s.L[s.i]
    def go(s, i, why): s.i = i; s.h = []; s.since = s.clean = s.moved = 0; s.trial = s.rose = False; s.moves.append((s.t, s.rate, why))
    def fast(s): return sorted(s.sp)[-2] if len(s.sp) >= 2 else 0
    def second(s, sent, withheld, age, reading, bitrate, kf=0):
        s.t += 1
        if s.q is not None and s.q != bitrate: s.h = []; s.clean = 0; s.trial = s.rose = False; s.wait = 30; s.failed = 0.0; s.up = None
        s.q = bitrate
        if s.skip: s.skip -= 1; return
        s.since += 1
        if s.up is not None: s.up += 1
        if reading: s.sp = (s.sp + [reading])[-5:]
        if s.since <= 2 and not s.trial: return                 # the first keyframe of the new rate crosses
        offered = sent + withheld
        if age is not None: s.ages = (s.ages + [age])[-60:]
        bad = (offered > s.L[-1] or s.i == len(s.L) - 1) and ((withheld >= 3 and 10 * withheld >= offered) or (age is not None and age > 200 + min(150, min(s.ages))))
        s.h = (s.h + [bad])[-20:]; s.clean = 0 if bad else s.clean + 1; s.moved += offered >= s.rate / 2
        if s.trial:
            if sum(s.h[-3:]) >= 2: s.failed = s.fast(); s.wait = min(240, s.wait * 2); s.go(s.i + 1, "back"); return
            if s.moved >= 10 or s.since >= 60: s.trial = False
        if s.rose and s.since >= 240: s.wait = 30; s.failed = 0.0
        if (sum(s.h[-8:]) >= 6 or sum(s.h) >= 9) and s.i < len(s.L) - 1:
            if s.up is not None and s.up < 60: s.wait = min(240, s.wait * 2)
            s.go(next((k for k in range(s.i + 1, len(s.L)) if s.L[k] <= s.rate / 2), len(s.L) - 1), "down"); return
        if s.i and not s.trial and s.clean >= 15 and (not s.rose or s.moved >= 10):
            need = (bitrate * s.L[s.i - 1] / 60 + kf * 2) / 1e6; f = s.fast()
            if (.8 * f >= need and f > 1.25 * s.failed) or s.clean >= s.wait: s.go(s.i - 1, "up"); s.trial = s.rose = True; s.up = 0
    def follow(s, L):
        if L == s.L: return
        was = s.rate; s.L = L
        if s.i: s.i = next((k for k, r in enumerate(L) if r <= was), len(L) - 1)
        if s.i == 0: s.trial = s.rose = False

STEPS = [[120, 60, 40, 30], [80, 40], [60, 30], [60, 40, 30], [40, 30], [30]]
KF = 250_000

def made_up(n):
    """One made-up connection: its speed walks and drops, some seconds are still, late or paused, and the person changes things."""
    r = random.Random(n); a = Auto(r.choice(STEPS)); q = r.choice([3_000_000, 8_000_000, 15_000_000]); cap = r.choice([3, 8, 12, 20, 60])
    out = ["= %d;%s;" % (n, "/".join(map(str, a.L)))]; still = 0
    for t in range(500):
        event = ""
        if r.random() < .02: cap = r.choice([1, 3, 6, 10, 14, 20, 35, 100])
        if r.random() < .01: still = r.randrange(5, 80)
        if r.random() < .006: event = "r"; a.skip = 2
        if r.random() < .004: L = r.choice(STEPS); event = "/".join(map(str, L)); a.follow(L)
        if r.random() < .002: q = r.choice([3_000_000, 8_000_000, 15_000_000])
        need = (q * a.rate / 60 + KF * 2) / 1e6
        offered = r.randrange(0, 12) if still else r.choice([a.rate, a.rate, a.rate - 2, a.rate // 2 + r.randrange(-3, 4)]); still = max(0, still - 1)
        short = (need > cap and offered > a.rate / 2) or r.random() < .03
        withheld = min(offered, r.randrange(2, 40)) if short else r.choice([0, 0, 0, 1, 2])
        withheld = min(offered, withheld); age = None if offered == withheld else r.choice([20, 30, 45, 160, 210, 400]) if r.random() < .15 else 30 + int(need / cap * 20)
        reading = round(cap * r.uniform(.5, 1.1), 3) if t % 4 == 0 and not still and cap > 1 else None
        a.second(offered - withheld, withheld, age, reading, q, KF)
        out.append(",".join(["%d" % (offered - withheld), "%d" % withheld, "" if age is None else str(age), "" if reading is None else "%.3f" % reading, str(q), event, str(a.rate)]))
    return out, a

if __name__ == "__main__":
    d = sys.argv[1]; n = 0
    with open(os.path.join(d, "links.txt"), "w") as f:
        for k in range(400):
            out, a = made_up(k); n += len(a.moves); f.write("\n".join(out) + "\n")
    print("model: 400 made-up connections of 500 seconds, %d steps" % n)
