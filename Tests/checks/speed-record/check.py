"""Scripts/speed-record/record.py on outputs and tables made here. usage: check.py FOLDER (record.py's, or a mutant's copy)"""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.abspath(sys.argv[1]))
import record  # noqa: E402

failures = 0


def check(name, ok, got=""):
    global failures
    print(("ok   " if ok else "FAIL ") + name + ("" if ok else f": {got}"))
    failures += not ok


def refusal(call):
    try: call()
    except ValueError as e: return str(e)
    return None


# A measurement's output, as sillclient.py --dump and the host print it.
messages = "# t0 1.0\n0.010\t16\t0\t900\n0.250\t0\t0\t80\n0.300\t1\t1\t90000\tkey-1.bin\n1.000\t1\t0\t70000\n" + "".join(
    f"{2 + i / 10:.3f}\t1\t{1 if i == 5 else 0}\t{50000 if i == 5 else 1000 + 10 * (i % 2)}\n" for i in range(11))
link = "LINK rtt p50 0.1 p95 0.2 max 0.3 ms over 9 pongs; keyframes at [0.3]; frames per 5 s [9]; frame age p50 0.50 p95 3.00 ms\n"
host = ("[1s] cap.complete 9  enc.age 900.0/900.0  enc.ms 800.0/900.0  enc.out 9  net.sent 9 · 1 client\n" * 2
        + "[1s] cap.complete 60  enc.age 30.0/50.0  enc.mailboxDrop 40  enc.ms 20.0/40.0  enc.out 10  net.sent 10 · 1 client\n"
        + "Something else enc.out 5\n[1s] nothing captured · 1 client\n"
        + "[1s] cap.complete 60  enc.age 60.0/70.0  enc.ms 50.0/60.0  enc.out 20  net.sent 20 · 1 client\n"
        + "[1s] cap.complete 60  enc.age 9.0/9.0  enc.ms 9.0/9.0  enc.out 60 · 0 clients\n")
f = record.figures(messages, link, host)
near = lambda a, b: abs(a - b) < 1e-6
check("the first picture is the first frame, not the first message", near(f["first_ms"], 300), f)
check("the encoder's time weighed by its frames, the first two seconds and a second without a device left out", near(f["encode_ms"], 40), f)
check("a frame's age is the host's part and the way here", near(f["age_ms"], 50.5), f)
below = record.figures(messages, link, "[1s] enc.age -2.0/1.0  enc.ms 3.0/4.0  enc.out 30 · 1 client\n" * 5)
check("an age below 0 is read as it is", near(below["age_ms"], -1.5) and near(below["encode_ms"], 3), below)
check("a frame's bytes without keyframes and the first seconds", near(f["frame_bytes"], 1004), f)
check("the rate of the seconds after the first", near(f["fps"], 10), f)
check("no picture", refusal(lambda: record.figures("0.1\t16\t0\t9\n", link, host)) == "no picture came")
check("a picture and no more", refusal(lambda: record.figures("0.3\t1\t1\t9\n", link, host)) == "no frames after the first seconds")
check("no LINK line", refusal(lambda: record.figures(messages, "", host)) == "sillclient.py gave no LINK line")
check("no encoder times", refusal(lambda: record.figures(messages, link, "[1s] nothing captured · 1 client\n" * 9)) == "the host printed no encoder times")

heard = lambda rate, soft: (f"  settings at 0.010s answering=None maxFPS=120 bitrate=1 scale=1 speed=1 vd=0 paired=0 sw=0 stream=none\n"
                            f"  settings at 0.200s answering=None maxFPS=120 bitrate={rate} scale=1 speed=1 vd=0 paired=0 sw={soft} stream=x link=slow,bitrate=7\n")
check("the software encoder at the quality asked for", record.refused(heard(4000000, 1), "", 4000000) is None)
check("the hardware encoder refused", "not on the software" in str(record.refused(heard(4000000, 0), "", 4000000)))
check("the hardware encoder's line refused", "hardware" in str(record.refused(heard(4000000, 1), "Encoder: hardware HEVC 1x1", 4000000)))
check("another quality refused", record.refused(heard(8000000, 1), "", 4000000) == "the quality was 8000000, not 4000000")
check("no settings refused", record.refused("", "", 4000000) == "the host sent no settings")
said = "x\nSynthetic capture: 1512×948 @60 fps, a square of noise (SILL_TEST_PATTERN)\n"
check("the conditions", record.conditions("26A1", "Mac14,9", said) == "macOS 26A1, Mac14,9, 1512x948 at 60")
check("no conditions", refusal(lambda: record.conditions("26A1", "Mac14,9", "")) is not None)
check("a Mac at rest", record.state(2.0, 12, False, False) == "ok")
check("a busy Mac", record.state(2.1, 12, False, False) == "busy")
check("held up", record.state(0, 12, True, False) == "held")
check("on battery", record.state(0, 12, False, True) == "on battery")

# The table.
HERE = "macOS 26A1, Mac14,9, 1512x948 at 60"
BASE = {"first_ms": 400.0, "age_ms": 50.0, "encode_ms": 30.0, "frame_bytes": 30000.0, "fps": 14.0}


def run(stamp, kind="night", passes=None, where=HERE, state="ok", quality="Low", **change):
    """A run's rows: `change` moves a metric in every pass; `passes` the encode time of each."""
    passes = passes or ([0] * (5 if kind == "noise" else 3))
    return [{**BASE, "run": stamp, "kind": kind, "pass": n + 1, "commit": "abc", "conditions": where, "quality": quality, "others": 0.5,
             "state": state, **{k: BASE[k] + v for k, v in change.items()}, "encode_ms": BASE["encode_ms"] + change.get("encode_ms", 0) + p}
            for n, p in enumerate(passes)]


rows = run("2026-12-28 05:00", "noise", [0, 1, 2, 3, 4])
text = "\t".join(record.COLUMNS) + "\n" + "".join(record.line(r) for r in rows)
check("written and read back", record.read(text) == (rows, 0), record.read(text))
check("a tab in a word is refused", refusal(lambda: record.line({**rows[0], "commit": "a\tb"})) is not None)
later = text.splitlines()[-1]
bad = [later[:40], later.rsplit("\t", 1)[0], later + "\tmore", later.replace("noise", "other"), later.replace("400.0", "nan"), later.replace("400.0", "-1"), later.replace("400.0", "x")]
check("lines that are none are left out and counted", record.read(text + "\n" + "\n".join(bad)) == (rows, len(bad)), record.read("\n".join(bad)))
check("the middle", (record.middle([3, 1, 2]), record.middle([4, 1, 2, 3])) == (2, 2.5))


def verdict(*more, quality="Low", key="encode_ms"):
    """The last run's verdict on one number, after the noise run (its passes 30 to 34: the middle 32, the noise 1.25 times 4)."""
    everything = record.runs([r for part in (rows, *more) for r in part])
    j = record.judge(everything, len(everything) - 1).get((quality, key))
    return j and (j["verdict"], j["word"])


night = lambda day, by=0, **more: run(f"2026-12-{day} 05:00", encode_ms=2 + by, **more)
check("the same", verdict(night(29)) == ("same", ""), verdict(night(29)))
check("at the noise: the same", verdict(night(29, 5)) == ("same", ""), verdict(night(29, 5)))
check("past it: slower", verdict(night(29, 5.1)) == ("changed", "slower"), verdict(night(29, 5.1)))
check("past it: quicker", verdict(night(29, -5.1)) == ("changed", "quicker"), verdict(night(29, -5.1)))
three = lambda by: record.runs(run("2026-12-28 05:00", "noise") + [r for q in ("High", "Pro") for r in run("2026-12-28 05:00", "noise", [0, 1, 2, 3, 4], quality=q)] + night(29, by - 2))
wide = lambda by: record.judge(three(by), 1)[("Low", "encode_ms")]["verdict"]
check("five passes that fell together by chance: the qualities' middle spread", (wide(4.6), wide(4.8)) == ("same", "changed"), (wide(4.6), wide(4.8)))
check("one wild pass of three changes nothing", verdict(run("2026-12-29 05:00", passes=[2, 2, 90])) == ("same", ""))
check("the least worth telling, a part of the age", (verdict(run("2026-12-29 05:00", age_ms=2.5), key="age_ms"), verdict(run("2026-12-29 05:00", age_ms=2.6), key="age_ms"))
      == (("same", ""), ("changed", "older")))
check("the least worth telling, a part of the bytes", (verdict(run("2026-12-29 05:00", frame_bytes=600), key="frame_bytes"), verdict(run("2026-12-29 05:00", frame_bytes=601), key="frame_bytes"))
      == (("same", ""), ("changed", "more")))
check("the least worth telling, absolute: frames a second", (verdict(run("2026-12-29 05:00", fps=-0.9), key="fps"), verdict(run("2026-12-29 05:00", fps=-1.1), key="fps"))
      == (("same", ""), ("changed", "fewer")))
check("a change that stays is the usual once most nights have it",
      [verdict(*[night(29 + i, 0 if i < 1 else 6) for i in range(n)]) [0] for n in (2, 3, 4, 5)] == ["changed", "changed", "crept", "crept"],
      [verdict(*[night(29 + i, 0 if i < 1 else 6) for i in range(n)]) for n in (2, 3, 4, 5)])
slowly = [night(10 + i, i) for i in range(1, 8)]
slowly = [[{**r, "run": r["run"].replace("2026-12", "2027-01")} for r in n] for n in slowly]
check("a little each night has crept", verdict(*slowly[:5]) == ("same", "") and verdict(*slowly[:6]) == ("crept", "slower"), [verdict(*slowly[:n]) for n in range(1, 8)])
check("a new noise run accepts it", verdict(night(29, 6), run("2026-12-30 05:00", "noise", [6, 7, 8, 9, 10]), night(31, 6)) == ("same", ""))
check("the nights before a new noise run are forgotten", verdict(night(28), night(29), night(30), run("2026-12-30 06:00", "noise", [6, 7, 8, 9, 10]), night(31, 6)) == ("same", ""))
many = [[{**r, "run": f"2027-02-{i:02d}"} for r in night(29, 0 if i <= 8 else 6)] for i in range(1, 13)]
check("the last five nights are the usual, not all", verdict(*many) == ("crept", "slower") and verdict(*many[:9]) == ("changed", "slower"), verdict(*many))
check("a noise run of four passes does not count", verdict(run("2026-12-29 05:00", "noise", [50, 51, 52, 53]), night(31)) == ("same", ""))
check("another macOS is not compared", verdict(night(29, 60, where="macOS 26B1")) is None)
check("another macOS between leaves the usual alone", verdict(night(29, 60, where="macOS 26B1"), night(30)) == ("same", ""))
check("two passes are enough, one is not", (verdict(run("2026-12-29 05:00", passes=[60, 60])), verdict(run("2026-12-29 05:00", passes=[60]))) == (("changed", "slower"), None))
check("passes on a busy Mac count for nothing", verdict(night(29, 60, state="busy")) is None)
check("a quality with no noise run is not judged", verdict(night(29, 60, quality="Pro"), quality="Pro") is None)
check("a noise run is not judged", record.judge(record.runs(rows + run("2026-12-29 05:00", "noise", [50, 50, 50, 50, 50])), 1) == {})
only = record.runs(night(29))
check("nothing before it", record.judge(only, 0) == {})
check("the runs by their stamp, whatever the table's order", [r["run"][8:10] for r in record.runs(night(30) + rows + night(29))] == ["28", "29", "30"])

# The words and the page.
said = lambda *parts: record.words(record.runs([r for p in parts for r in p]))
check("a quiet night", said(rows, night(29))[-1] == "0 of 5 numbers changed on abc.", said(rows, night(29)))
loud = said(rows, night(29, 10))
check("a loud one, with its numbers", loud == ["CHANGED Low, Encode time: 42.0 ms, 32.0 ms before (slower; the noise is 5.0 ms)", "1 of 5 numbers changed on abc."], loud)
check("crept, told from the noise run", said(rows, *slowly[:6])[0] == "CREPT Low, Encode time: 38.0 ms, 32.0 ms before (slower; the noise is 5.0 ms)", said(rows, *slowly[:6]))
check("no noise run says so", said(night(29))[-1] == "NOT JUDGED abc: NO NOISE RUN under these conditions.")
check("another macOS's noise run is none", "NO NOISE RUN" in said(rows, night(29, where="macOS 26B1"))[-1])
check("too few passes say so", said(rows, night(29, state="busy"))[-1] == "NOT JUDGED abc: too few passes on a Mac at rest.")
check("a busy night says what was left out", said(rows, night(29, state="busy"))[0] == "3 measurements left out: busy.", said(rows, night(29, state="busy")))
check("a noise run that lacks passes says measure again", "1 of 7" in said(rows)[-1] and "again" in said(rows)[-1])
check("a whole noise run", "again" not in said([r for q, _ in record.QUALITIES for r in run("2026-12-28 05:00", "noise", quality=q)])[-1])
check("an empty table", said() == ["The table is empty."])
check("a number in its unit", (record.shown("frame_bytes", 30040), record.shown("first_ms", 412.4), record.shown("age_ms", 5.55)) == ("30.0 kB", "412 ms", "5.5 ms"))
page = record.page(rows + night(29) + night(30, 10), 2)
check("the page says it is the software encoder", "The software encoder only" in page and "The software encoder only" in record.page([]))
check("the page flags the changed number alone", page.count('class="flag"') == 1 and "▲ slower" in page)
check("the page shows a chart for each number measured", page.count("<svg") == 5 and page.count('class="hit"') == 15, page.count('class="hit"'))
check("the page says what it could not read", "2 lines of the table could not be read" in page)
check("the page escapes the table's words", "<x>" not in record.page([{**r, "commit": "<x>"} for r in rows]))
check("the page of an empty table", "Nothing is measured yet" in record.page([]))
other = record.page(rows + night(29, where="macOS 26B1"))
check("the page leaves out other conditions", other.count('class="hit"') == 5, other.count('class="hit"'))
print(f"{failures} failures")
sys.exit(1 if failures else 0)
