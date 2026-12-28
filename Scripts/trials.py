#!/usr/bin/env python3
"""The list of what to try by hand in a test build, and what came of it (Trials, iOSClient/Trials.swift).

  Scripts/trials.py make --tree DIR [SOURCE ...]   write DIR/iOSClient/Trials.json, before the tree is built. The page
                                                   shows it in Settings on a DEBUG build; an empty list shows nothing
  Scripts/trials.py read [FOLDER]                  print the answers that came back from the devices

make: a SOURCE is a hand-back (a .json with `noahSteps`, alone or anywhere inside; `key` or `pr` says whose), a .md file
(numbered steps under "Only you can do these", "Steps for Noah" or a "Trial" heading, or VERIFY.md's Do, See, Wrong), or a
pull request (#770). With none, every open pull request whose head is in the tree gives the steps of its description.
  --since COMMIT    only pull requests that were not in that tree, such as the one installed before
  --only 770,771    only these pull requests
  --mac WORDS       the Sill for Mac that goes with it: "0.7.1 (4580)"
  --again           also those that passed already, on the same head with the same words (left out otherwise)
  --folder DIR      where the answers so far are (see read)
  --out FILE        write there instead ("-": print it)
What failure looks like is taken from the step's own words ("Wrong:", "Failure:", …), never made up: a step without it
is named, and the page says nobody wrote it down.

read: the newest file of each device, for the tree answered last (--tree COMMIT another, --all every one; --json the
files' own words). FOLDER is where Sill for Mac keeps files from devices: its setting, or Downloads/Sill.

Reads GitHub through `gh` and changes nothing there; the only file it ever writes is the list.
"""
import argparse, datetime, glob, hashlib, json, os, re, subprocess, sys

REPO = "Saffsanity/sill"
FORM = 1                       # Trials.form
PREFIX = "Sill Trials"         # Trials.resultsPrefix

HEADING = re.compile(r"only you can|only noah can|steps (?:for|only) noah|for noah to try|^trials?\b|things to try|to try\b", re.I)
WRONG = re.compile(r"(?:(?<=[.!?:;)”\"\s])|^)(?:What )?(?:(?:a )?failure|wrong|it failed if|if it fails)(?: here)?(?: looks like| would be| is)?(?: this)?\s*:?\s+(?=\S)", re.I)
TIME = r"(?:about |under |less than )?(?:an?|one|half an?|half|two|three|four|five|ten|[\d½.]+(?:\s*(?:to|-|–)\s*\d+)?)(?: more| and a half)? (?:minutes?|seconds?|hours?)"


def plain(text):
    """Markdown's marks gone, its words kept."""
    text = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"\1", text, flags=re.S)
    text = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"\1", text, flags=re.S)
    text = re.sub(r"`([^`]*)`", r"\1", text)
    return re.sub(r"[ \t]+", " ", text).strip()


def capital(text):
    """A capital first, but for iPhone, macOS and the like."""
    return text if re.match(r"[a-z]+[A-Z]", text) else text[:1].upper() + text[1:]


def split_wrong(text):
    """(what to do, what failure looks like): cut at the first word that says so and starts a sentence or a line."""
    for m in WRONG.finditer(text):
        before = text[:m.start()].rstrip()
        if (not before or before[-1] in ".!?:;)”\"\n" or text[m.start() - 1] == "\n") and m.group(0)[0].isupper():
            return before, capital(text[m.end():].strip())
    return text.strip(), ""


def step(raw):
    """One written step as a trial's title, time, steps and failure."""
    raw = raw.strip()
    time = title = None
    # *One minute, on the iPad mini.* …, or (One minute.) …
    m = re.match(rf"\*(?!\*)({TIME}[^*]*?)\.?\*\.?\s*|\(({TIME}[^)]*?)\.?\)\s*", raw, re.I)
    if m:
        time, raw = m.group(1) or m.group(2), raw[m.end():]
    m = re.match(r"\*\*(.+?)\*\*[.:,]?\s*", raw, re.S)                       # **A crash (one minute).** …
    if m:
        title, raw = plain(m.group(1)).rstrip(".:"), raw[m.end():]
        n = re.match(rf"\(([^)]*{TIME}[^)]*)\)[.:]?\s*", raw, re.I)          # **The right build** (½ minute)
        if n and not time:
            time, raw = n.group(1), raw[n.end():]
    body = plain(raw)
    if title is None:                                                        # Pair it (one minute): …
        m = re.match(rf"([^.:(]{{3,90}}?)\s*\(({TIME}[^)]*)\)\s*[.:]\s*", body, re.I)
        if m:
            title, time, body = m.group(1), time or m.group(2), body[m.end():]
    if title:
        m = re.search(rf"\s*\(([^)]*{TIME}[^)]*)\)", title, re.I)
        if m:
            time, title = time or m.group(1), (title[:m.start()] + title[m.end():]).strip()
    body, wrong = split_wrong(body)
    if not title:                                                            # its first sentence, if that is a title's length
        m = re.match(r"(.{2,90}?)[.:!](?:\s+|$)", body, re.S)
        if m and "\n" not in m.group(1):
            title, body = m.group(1), body[m.end():]
        elif body:
            title = body.split("\n")[0]                                       # else as many of its words as a title holds
            if len(title) > 60:
                title = title[:60].rsplit(" ", 1)[0].rstrip(",;:") + "…"
            else:
                body = body[len(title):]
    body = re.sub(r"(?<=[.!?:)])\s+(?=(?:Right|You should see|See):? )", "\n", body)
    return {"title": capital(title.strip()) if title else None, "time": capital(time.strip()) if time else None,
            "steps": capital(body.strip()), "wrong": wrong}


def numbered(text):
    """The numbered steps of a piece of Markdown, each with the lines that belong to it."""
    out, last = [], None
    for line in text.split("\n"):
        m = re.match(r"^(\d+)[.)]\s+(.*)", line)
        if m:
            out.append([m.group(2)])
            last = out[-1]
        elif last is not None and (line.startswith((" ", "\t")) and line.strip()):
            s = line.strip()
            last.append(("\n" if re.match(r"[-*] |\d+[.)] ", s) else " ") + re.sub(r"^[-*] ", "", s))
        elif line.strip():
            last = None
    return ["".join(o) for o in out]


def sections(text):
    """(heading, its text) for each heading of a Markdown file (a line in bold that begins a paragraph too, but for the
    checklist's numbered ones), code blocks left out."""
    text = re.sub(r"^```.*?^```\s*$", "", text, flags=re.S | re.M)
    text = re.sub(r"(?:(?<=\n\n)|\A)(?=\*\*(?![A-Z]?\d)[^*\n]{3,80}\*\*:?(?: \([^\n]{0,120}\))?[ \t]*\n(?:[ \t]*\n|\d+\. ))", "#### ", text)
    parts = re.split(r"^(#{1,6} .*)$", text, flags=re.M)
    yield "", parts[0]
    for i in range(1, len(parts), 2):
        yield plain(parts[i].lstrip("# ")), parts[i + 1]


def from_markdown(text, whole=False):
    """The steps of a description or notes: those under a heading that says they are Noah's (`whole`: every heading)."""
    out = []
    for heading, body in sections(text):
        if (whole or HEADING.search(heading)) and "changed" not in heading.lower():
            out += [step(s) for s in numbered(body)]
    return out


def from_checklist(text):
    """VERIFY.md's own form: **Q1. Title** (½ minute), then - Do:, - See:, - Wrong:, - For:. (heading, trial) for each."""
    out = []
    for heading, body in sections(text):
        for block in re.split(r"(?=^\*\*[A-Z]?[\d.]+ )", body, flags=re.M):
            m = re.match(r"\*\*([A-Z]?[\d.]+?)\.? +(.+?)\*\*(?: \(([^)]*)\))?", block)
            said = {k: plain(v) for k, v in re.findall(r"^- (Do|See|Wrong|For): (.*(?:\n(?!- |\n|\*\*).*)*)", block, re.M)}
            if m and "Do" in said:
                out.append((re.sub(r"\s*\([^)]*\)$", "", heading),
                            {"title": f"{m.group(1)} {plain(m.group(2))}", "time": capital(m.group(3)) if m.group(3) else None,
                             "steps": capital(said["Do"]) + (f"\nRight: {said['See']}" if "See" in said else ""),
                             "wrong": capital(said.get("Wrong", ""))}))
    return out


def hand_backs(value):
    """Every hand-back in a JSON value: each dictionary with `noahSteps`."""
    if isinstance(value, dict):
        if isinstance(value.get("noahSteps"), list):
            yield value
        else:
            for v in value.values():
                yield from hand_backs(v)
    elif isinstance(value, list):
        for v in value:
            yield from hand_backs(v)


def run(*args, **kw):
    return subprocess.run(args, capture_output=True, text=True, **kw)


def git(tree, *args):
    r = run("git", "-C", tree, *args)
    if r.returncode:
        sys.exit(f"trials: git {' '.join(args)} in {tree}: {r.stderr.strip()}")
    return r.stdout.strip()


def inside(tree, commit, head):
    return run("git", "-C", tree, "merge-base", "--is-ancestor", commit, head).returncode == 0


def pulls():
    r = run("gh", "pr", "list", "--repo", REPO, "--state", "open", "--limit", "300", "--json", "number,title,headRefOid,body")
    if r.returncode:
        sys.exit(f"trials: gh pr list: {r.stderr.strip()}")
    return json.loads(r.stdout)


def pull(number):
    r = run("gh", "pr", "view", str(number), "--repo", REPO, "--json", "number,title,headRefOid,body")
    if r.returncode:
        sys.exit(f"trials: gh pr view {number}: {r.stderr.strip()}")
    return json.loads(r.stdout)


def finish(steps, draft, about, head=""):
    """A source's steps as the list's trials. The id is the draft, its head and the words: a new head is a new trial."""
    out = []
    for i, s in enumerate(steps, 1):
        words = json.dumps([head, about, s["title"], s["steps"], s["wrong"]], ensure_ascii=False)
        t = {"id": f"{draft or 'x'}-{hashlib.sha256(words.encode()).hexdigest()[:10]}", "about": about,
             "title": s["title"] or f"Trial {i}", "steps": s["steps"], "wrong": s["wrong"]}
        if draft:
            t["draft"] = draft
        if s["time"]:
            t["time"] = s["time"]
        out.append(t)
    return out


def of_pull(p):
    about = re.sub(r"\s*\((?:stacked on|not to merge)[^)]*\)\s*$", "", plain(p["title"]), flags=re.I)
    return finish(from_markdown(p["body"]), p["number"], about, p["headRefOid"])


def of_source(source):
    if re.fullmatch(r"#?\d+", source):
        return of_pull(pull(int(source.lstrip("#"))))
    text = open(source, encoding="utf-8").read()
    folder = os.path.basename(os.path.dirname(os.path.abspath(source)))
    if source.endswith(".json"):
        out = []
        for h in hand_backs(json.loads(text)):
            m = re.search(r"/pull/(\d+)|#(\d+)|^\s*(\d+)\b", str(h.get("pr") or ""))
            draft = int(next(g for g in m.groups() if g)) if m else None
            about = plain(str(h.get("about") or h.get("title") or (pull(draft)["title"] if draft else h.get("key") or folder)))
            out += finish([step(str(s)) for s in h["noahSteps"]], draft, about, str(h.get("head") or ""))
        return out
    listed = from_checklist(text)
    if listed:
        return [t for heading, s in listed for t in finish([s], None, heading or folder)]
    title = re.match(r"# (.+)", text)
    steps = from_markdown(text) or from_markdown(text, whole=os.path.basename(source).upper().startswith("TRIAL"))
    return finish(steps, None, plain(title.group(1)) if title else folder)


def folder_of_answers(given):
    if given:
        return given
    r = run("defaults", "read", "me.saffer.sill.mac", "filesFolder")
    chosen = r.stdout.strip() if r.returncode == 0 else ""
    return chosen or os.path.join(os.path.expanduser("~"), "Downloads", "Sill")


def answers(folder):
    """Every file of answers in the folder, the newest first."""
    out = []
    for path in glob.glob(os.path.join(glob.escape(folder), PREFIX + " *.json")):
        try:
            with open(path, encoding="utf-8") as f:
                r = json.load(f)
        except (OSError, ValueError):
            print(f"trials: {path} can't be read", file=sys.stderr)
            continue
        if isinstance(r, dict) and r.get("form") == FORM and isinstance(r.get("answers"), list):
            out.append(r)
        else:
            print(f"trials: {path} is not a file of answers this script knows", file=sys.stderr)
    return sorted(out, key=lambda r: r["saved"], reverse=True)


def newest(files):
    """A file holds all that its device said of its tree, so of each device and tree only the newest counts."""
    seen, out = set(), []
    for r in files:
        k = (r["tree"]["commit"], r["device"])
        if k not in seen:
            seen.add(k)
            out.append(r)
    return out


def make(a):
    tree = os.path.abspath(a.tree)
    head = git(tree, "rev-parse", "HEAD")
    if a.source:
        trials = [t for s in a.source for t in of_source(s)]
    else:
        found = sorted(pulls(), key=lambda p: -p["number"])
        here = [p for p in found if inside(tree, p["headRefOid"], head)]
        if a.since:
            since = git(tree, "rev-parse", a.since)
            here = [p for p in here if not inside(tree, p["headRefOid"], since)]
        trials = [t for p in here for t in of_pull(p)]
        silent = [p["number"] for p in here if not of_pull(p)]
        print(f"{len(here)} open pull requests are in the tree" + (f" and not in {a.since}" if a.since else "")
              + (f"; with no steps for Noah that could be read: {', '.join('#%d' % n for n in silent)}" if silent else ""), file=sys.stderr)
    if a.only:
        only = {int(n.strip().lstrip("#")) for n in a.only.split(",")}
        trials = [t for t in trials if t.get("draft") in only]
    seen, unique = set(), []
    for t in trials:
        if t["id"] not in seen:
            seen.add(t["id"])
            unique.append(t)
    trials = unique
    if not a.again:
        passed = {x["id"] for r in newest(answers(folder_of_answers(a.folder))) for x in r["answers"] if x.get("verdict") == "pass"}
        done = [t for t in trials if t["id"] in passed]
        trials = [t for t in trials if t["id"] not in passed]
        if done:
            print(f"{len(done)} left out, passed already with the same head and words (--again keeps them)", file=sys.stderr)
    bare = [t for t in trials if not t["wrong"]]
    for t in bare:
        print(f"no word of what failure looks like: {'#%d' % t['draft'] if 'draft' in t else t['about']}, {t['title']}", file=sys.stderr)
    now = datetime.datetime.now()
    name = git(tree, "rev-parse", "--abbrev-ref", "HEAD")
    book = {"form": FORM, "trials": trials,
            "tree": {"name": os.path.basename(tree) if name == "HEAD" else name, "commit": head[:10],
                     "made": now.strftime("%B ") + str(now.day) + now.strftime(", %I:%M %p").replace(", 0", ", ")}}
    if a.mac:
        book["tree"]["mac"] = a.mac
    text = json.dumps(book, indent=2, ensure_ascii=False, sort_keys=True) + "\n"
    if a.out == "-":
        sys.stdout.write(text)
        return 0
    out = a.out or os.path.join(tree, "iOSClient", "Trials.json")
    if not a.out and not os.path.isfile(out):
        sys.exit(f"trials: {out} is not there: the tree has no Trials page")
    with open(out, "w", encoding="utf-8") as f:
        f.write(text)
    print(f"{len(trials)} trials of {len({t.get('draft') or t['about'] for t in trials})} pieces of work, {len(bare)} without a word of failure: {out}")
    return 0


def read(a):
    folder = folder_of_answers(a.folder)
    files = newest(answers(folder))
    if a.tree:
        files = [r for r in files if r["tree"]["commit"].startswith(a.tree[:10]) or a.tree.startswith(r["tree"]["commit"])]
    elif files and not a.all:
        files = [r for r in files if r["tree"]["commit"] == files[0]["tree"]["commit"]]
    if a.json:
        print(json.dumps(files, indent=2, ensure_ascii=False))
        return 0 if files else 1
    if not files:
        print(f"no answers in {folder}")
        return 1
    for r in files:
        done = [x for x in r["answers"] if x.get("verdict")]
        print(f"{r['tree']['name']} {r['tree']['commit']}, {r['device']}, {r['system']}, Sill {r['app']}, sent {r['saved']}: "
              f"{len(done)} of {r['total']} done")
        for verdict, word in [("fail", "FAIL"), (None, "note"), ("skip", "skip"), ("pass", "pass")]:
            for x in r["answers"]:
                if x.get("verdict") == verdict:
                    note = " ".join(x.get("note", "").split())
                    print(f"  {word}  {x['title']}" + (f" (#{x['draft']})" if x.get("draft") else "") + (f": {note}" if note else "")
                          + (f"  [{x['at']}]" if verdict == "fail" else ""))
    return 0


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="what", required=True)
    m = sub.add_parser("make")
    m.add_argument("source", nargs="*")
    m.add_argument("--tree", required=True)
    for o in ("--since", "--only", "--mac", "--folder", "--out"):
        m.add_argument(o)
    m.add_argument("--again", action="store_true")
    r = sub.add_parser("read")
    r.add_argument("folder", nargs="?")
    r.add_argument("--tree")
    r.add_argument("--all", action="store_true")
    r.add_argument("--json", action="store_true")
    a = p.parse_args()
    return make(a) if a.what == "make" else read(a)


if __name__ == "__main__":
    sys.exit(main())
