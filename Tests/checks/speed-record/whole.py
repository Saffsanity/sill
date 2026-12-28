"""Scripts/speed-record/run.py whole, against standin.py. usage: whole.py ROOT OUT"""
import os, shutil, subprocess, sys

root, folder = sys.argv[1], os.path.join(sys.argv[2], "folder")
stand_in = os.path.join(os.path.dirname(os.path.abspath(__file__)), "standin.py")
shutil.rmtree(folder, ignore_errors=True); os.makedirs(folder)
failures = 0


def check(name, ok, got=""):
    global failures
    print(("ok   " if ok else "FAIL ") + name + ("" if ok else f": {got}"))
    failures += not ok


def speed(*args, how="", to=folder):
    r = subprocess.run([sys.executable, os.path.join(root, "Scripts/speed-record/run.py"), to, *args], capture_output=True, text=True, timeout=120,
                       env={**os.environ, "SPEED_HOST": stand_in, "SPEED_COMMIT": "abc", "STANDIN": how})
    return r.returncode, r.stdout + r.stderr


def table():
    try: return open(os.path.join(folder, "speed.tsv"), encoding="utf-8").read()
    except FileNotFoundError: return ""


code, said = speed("--noise", "--passes=1", "--qualities=Low")
lines = [l.split("\t") for l in table().splitlines()]
check("a measurement ends", code == 0, said)
check("the table has its heading and one line", len(lines) == 2 and lines[0][0] == "run", lines)
row = dict(zip(*lines)) if len(lines) == 2 else {}
check("the line's words", (row.get("kind"), row.get("pass"), row.get("commit"), row.get("quality")) == ("noise", "1", "abc", "Low"), row)
check("the host's encoder times", row.get("encode_ms") == "20.0" and 25 <= float(row.get("age_ms", 0)) < 60, row)
check("the quality the client set is the one measured", row.get("frame_bytes") == "4000.0", row)
check("the first picture, about 0.2 s", 150 <= float(row.get("first_ms", 0)) < 2000, row)
check("the page", "Sill speed record" in open(os.path.join(folder, "speed.html"), encoding="utf-8").read() if code == 0 else False)
with open(os.path.join(folder, "speed.tsv"), "a", encoding="utf-8") as f: f.write("half a line")
kept = table()
for how in ("hardware", "ends"):
    code, said = speed("--passes=1", "--qualities=Low", how=how)
    check(f"{how}: refused, and the table as it was", code == 1 and "FAILED Low" in said and table() == kept, said)
code, said = speed("--passes=1", "--qualities=Pro")
check("a second run below the first, a half line left behind left out", code == 0 and table().startswith(kept + "\n") and "\t40000.0\t" in table().splitlines()[-1], table())
now = table(); code, said = speed("--page")
check("--page measures nothing and says the last run", code == 0 and table() == now and "abc" in said, said)
code, _ = speed("--page", to=os.path.join(root, "Tests"))
check("a folder of the repository is refused", code == 2, code)
print(f"{failures} failures")
sys.exit(1 if failures else 0)
