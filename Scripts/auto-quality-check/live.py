#!/usr/bin/env python3
"""TEST ONLY: Automatic Quality on the Mac (docs/auto-bitrate-plan.md), the real StreamCoordinator on loopback test hosts: Apple's software encoder,
no router, no screen, a pattern of noise that fills its bits, and a made-up slow link of 1.2 Mbit/s (SILL_TEST_LINK) at Low. What a real network, the
hardware encoder or a device's picture does is not here.

- off: the same link without SILL_TEST_AUTO_QUALITY: not one step, and the picture as it is today.
- good: with it, on no such link: no step either.
- slow: with it: a step within seconds, said in the log; the stream never starts again for it and no keyframe is asked for; pictures come again, at a
  fraction of the data. Another Quality picked in between is tried whole: the next step starts from it.

Three hosts, under a minute each. Needs .build/release/SillHost. usage: live.py OUT. Exits 1 when a verdict fails."""
import importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("desktop_live", os.path.join(HERE, "../desktop-check/live.py"))
live = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(live)
Host, client, verdict = live.Host, live.client, live.verdict
ENV = {"SILL_TEST_DISPLAYS": "Built-in Retina Display:640x400@1:60:0,0", "SILL_TEST_PATTERN": "noise"}
LINK = {"SILL_TEST_LINK": "down=1.2,delay=40"}
ON = {"SILL_TEST_AUTO_QUALITY": "1"}
DEVICE = ["desktop", "--fps=60", "--device=iPad", "--ping=0.25", "--set=bitrate=4000000@1"]


def steps(h, after=0, before=1e9):
    return [(round(t, 1), float(m[1]), float(m[2]), m[3]) for t, l in h.all(r"^Quality: ", after, before)
            for m in [re.match(r"Quality: ([\d.]+) → ([\d.]+) Mbps for .*? \((.*)\)\.$", l)] if m]


def starts(h, after=0, before=1e9): return [round(t, 1) for t, l in h.all(r"^Streaming .*, \d+ fps, ", after, before)]


def a_second(h, key, after, before):
    """The usual value of a counter in the log's one-second lines: 0 where a line has none."""
    v = sorted(int(m[1]) if (m := re.search(re.escape(key) + r" (\d+)", l)) else 0 for _, l in h.all(r"^\[1s\]", after, before))
    return v[len(v) // 2] if v else -1


def run(out, name, env, seconds, flags=()):
    h = Host(out, name, {**ENV, **env})
    try:
        c, r = client(h, out, name, seconds, DEVICE + list(flags), 1); c.join()
    finally: h.stop()
    return h, r.get("out", "")


def main():
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    off, _ = run(out, "off", LINK, 30)
    good, _ = run(out, "good", ON, 20)
    slow, _ = run(out, "slow", {**LINK, **ON}, 52, ["--set=bitrate=8000000@34"])
    was = (a_second(off, "net.sent", 12, 28), a_second(off, "net.dropped", 12, 28) + a_second(off, "net.waitKey", 12, 28))
    verdict(not steps(off), f"off: no step; {was[0]} pictures a second sent, {was[1]} kept back")
    verdict(not steps(good), f"good: no step on a connection that carries it: {steps(good)}")
    first = steps(slow, 0, 34)
    verdict(bool(first) and first[0][1] == 4 and first[0][2] < 1.3 and first[0][0] < 12, f"slow: from 4 to what the link carries: {first}")
    at = first[0][0] if first else 0
    verdict(not starts(slow, at - 0.1, 34), f"slow: nothing starts again for a step: {starts(slow)}")
    now = (a_second(slow, "net.sent", 15, 33), a_second(slow, "net.dropped", 15, 33) + a_second(slow, "net.waitKey", 15, 33))
    verdict(now[0] >= 1.5 * max(1, was[0]) and now[1] <= 1, f"slow: {now[0]} pictures a second sent, {now[1]} kept back")
    later = steps(slow, 34.5)
    verdict(bool(later) and later[0][1] == 8, f"slow: another Quality is tried whole, and the next step goes from it: {later}")
    verdict(not slow.all(r"does not take another bit rate"), "slow: the encoder took each")
    bad = [w for ok, w in live.verdicts if not ok]
    print(f"{len(live.verdicts) - len(bad)} of {len(live.verdicts)} ok")
    sys.exit(1 if bad else 0)


if __name__ == "__main__": main()
