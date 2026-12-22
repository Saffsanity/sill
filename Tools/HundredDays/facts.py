#!/usr/bin/env python3
"""facts.py — every number the "100 days" film shows, sounds or draws, read from where it lives.

    python3 facts.py --repo <a clone of Saffsanity/sill> --out <folder>
        [--as-of 2026-12-30]      the day the film is made on (today in New York, unless given)
        [--no-network]            git only: no pull requests, no stars, no profile line (for a dry run)

Writes <folder>/facts.json (read by film.js and score.js) and <folder>/FACTS.md (every number, where it came from,
when it was read, how it was counted). Nothing is typed by hand here but the first day, the length of the wall and
the owner's login. Read with git and `gh api`, both signed in already: no key, no token, no secret file is opened.

How a day is counted: one clock for everything, New York's, the project's home. A commit counts on the New York date
it was written, a merged pull request on the New York date it was merged, a release on the New York date of its tag.
(The dates commits carry are on their writers' clocks, and GitHub stamps a merge with the merger's browser zone, so
taking dates as written puts one evening's work on two different days.) A pull request counts only if its merge
commit is part of `origin/main`, so work merged into some other branch waits until that branch lands.

A number that cannot be read is left out of facts.json, and the film then leaves it out of the picture. It is never
guessed and never carried over from an older run.
"""
import argparse
import base64
import datetime as dt
import json
import os
import re
import subprocess
import sys
import time

REPO = "Saffsanity/sill"
PROFILE = "Saffsanity/Saffsanity"
OWN = {"Saffsanity"}                       # the project's own login; everybody else is "someone else"
OWN_NAMES = {"Noah Saffer", "Noah"}        # as git spells it in commits
FIRST = dt.date(2026, 9, 22)               # checked below against the first commit
DAYS = 100
CLOCK = "America/New_York"
os.environ["TZ"] = CLOCK                   # git's format-local and Python's local time both read it
time.tzset()


def run(*args, check=True):
    r = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True)
    if check and r.returncode != 0:
        raise RuntimeError("%s: %s" % (" ".join(args[:6]), r.stderr.strip()[:300]))
    return r.stdout


def day_of(date):
    return (date - FIRST).days + 1


def pretty(date):
    return "%s %d" % (date.strftime("%B"), date.day)


class Notes:
    """The rows of FACTS.md."""

    def __init__(self):
        self.rows = []
        self.left_out = []

    def add(self, what, value, where, how):
        self.rows.append((what, value, where, how))

    def missing(self, what, why):
        self.left_out.append((what, why))
        print("facts: left out: %s (%s)" % (what, why), file=sys.stderr)


def read_commits(repo, notes, last_day):
    """Commits on origin/main, per day and per writer; merges included, as GitHub's own count has them."""
    out = run("git", "-C", repo, "log", "origin/main", "--date=format-local:%Y-%m-%d", "--format=%H%x09%ad%x09%P%x09%an")
    shas, ours, theirs, merges, total, first = set(), {}, {}, 0, 0, None
    for line in out.splitlines():
        sha, date, parents, name = line.split("\t", 3)
        shas.add(sha)
        d = dt.date(*map(int, date.split("-")))
        first = d if first is None or d < first else first
        n = day_of(d)
        if n > last_day:
            continue                       # after the last day of the film
        total += 1
        if len(parents.split()) > 1:
            merges += 1
        box = ours if name in OWN_NAMES else theirs
        box[n] = box.get(n, 0) + 1
    if first != FIRST:
        raise RuntimeError("the first commit is dated %s, not %s: FIRST in facts.py is wrong" % (first, FIRST))
    head = run("git", "-C", repo, "rev-parse", "--short=8", "origin/main").strip()
    notes.add("Commits on main", "{:,}".format(total), "git, origin/main at %s" % head,
              "every commit reachable from main and written by day %d, merges included (%d of them merges)" % (last_day, merges))
    lit = sorted(n for n in set(ours) | set(theirs) if n <= last_day)
    notes.add("Days with work on main", "%d of %d so far" % (len(lit), min(last_day, DAYS)), "the same commits",
              "a day is lit when at least one commit on main was written on it (New York)")
    return shas, ours, theirs, total, head


def read_releases(repo, notes, last_day):
    out = run("git", "-C", repo, "for-each-ref", "refs/tags", "--format=%(refname:short)%09%(objecttype)%09%(taggerdate:format-local:%Y-%m-%d)")
    rel = []
    for line in out.splitlines():
        tag, kind, date = (line.split("\t") + ["", ""])[:3]
        m = re.match(r"^v(\d+)\.(\d+)\.(\d+)$", tag)
        if not m or kind != "tag" or not date:
            continue
        d = dt.date(*map(int, date.split("-")))
        major, minor, patch = map(int, m.groups())
        name = "%d.%d" % (major, minor) + (".%d" % patch if patch else "")
        rel.append({"tag": tag, "name": name, "day": day_of(d), "date": d.isoformat(), "key": (major, minor, patch)})
    rel.sort(key=lambda r: r["key"])
    for r in rel:
        r.pop("key")
    rel = [r for r in rel if r["day"] <= last_day]
    notes.add("Releases", str(len(rel)), "git, the tags v*",
              "annotated version tags, each on the New York date it was tagged: " + ", ".join("%s (day %d)" % (r["name"], r["day"]) for r in rel))
    return rel


def read_public_day(repo, notes):
    """The day the repository went public, from the project's own brief."""
    text = run("git", "-C", repo, "show", "origin/main:docs/BRIEF.md")
    m = re.search(r"went\s+public\s+on\s+(\d{4})-(\d\d)-(\d\d)", text)
    if not m:
        notes.missing("The day it went public", "docs/BRIEF.md no longer says it")
        return None
    d = dt.date(*map(int, m.groups()))
    notes.add("Open source since", "day %d (%s)" % (day_of(d), pretty(d)), "docs/BRIEF.md on main",
              "the sentence that says when the repository went public")
    return day_of(d)


def read_pulls(repo, shas, notes, last_day):
    out = run("gh", "api", "--paginate", "repos/%s/pulls?state=closed&per_page=100" % REPO, "--jq",
              '.[] | select(.merged_at != null) | [.number, .user.login, .user.type, .merged_at, .base.ref, .merge_commit_sha] | @tsv')
    pulls, waiting = [], []
    for line in out.splitlines():
        number, login, kind, merged, base, sha = line.split("\t")
        if sha not in shas:
            waiting.append((int(number), base))
            continue
        at = dt.datetime.strptime(merged, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=dt.timezone.utc)
        d = at.astimezone().date()                   # New York
        pulls.append({"number": int(number), "login": login, "bot": kind == "Bot", "day": day_of(d), "merged": merged})
    pulls = [p for p in pulls if p["day"] <= last_day]
    pulls.sort(key=lambda p: p["merged"])
    notes.add("Changes merged", str(len(pulls)), "gh api repos/%s/pulls" % REPO,
              "pull requests that were merged and whose merge commit is part of main"
              + ("; not counted, merged into a branch that has not landed: "
                 + ", ".join("#%d (%s)" % w for w in sorted(waiting)) if waiting else ""))
    theirs = [p for p in pulls if p["login"] not in OWN and not p["bot"]]
    people = []
    for p in theirs:
        if p["login"] not in people:
            people.append(p["login"])
    notes.add("From other people", "%d changes, %d people" % (len(theirs), len(people)), "the same list",
              "the ones whose author is not %s; one person counts once" % ", ".join(sorted(OWN)))
    return pulls, theirs, people


def read_site(repo, notes, people):
    """The people the site thanks for code, by handle; those among them with no merged pull request of their own."""
    page = run("git", "-C", repo, "show", "origin/main:site/contribute.html")
    m = re.search(r'id="contributors".*?<ul>(.*?)</ul>', page, re.S)
    listed = []
    for item in re.findall(r"<li>(.*?)</li>", m.group(1), re.S) if m else []:
        who = re.search(r'href="https://github\.com/([A-Za-z0-9-]+)"', item)
        if who:
            listed.append(who.group(1))
    more = [h for h in listed if h.lower() not in [p.lower() for p in people] and h not in OWN]
    if listed:
        notes.add("Thanked for code on the site", "%d people" % len(listed), "site/contribute.html on main",
                  "for comparison only" + ("; without a merged pull request of their own, so not in the film's thanks unless asked "
                                           "(finish.sh --credits site): " + ", ".join(more) if more else ""))
    return sorted(more, key=str.lower)


def read_github(notes):
    raw = json.loads(run("gh", "api", "repos/%s" % REPO))
    out = {}
    when = now_text()
    for key, field, what in (("stars", "stargazers_count", "GitHub stars"), ("forks", "forks_count", "Forks")):
        if isinstance(raw.get(field), int):
            out[key] = raw[field]
            notes.add(what, "{:,}".format(raw[field]), "gh api repos/%s, %s" % (REPO, when), "GitHub's `%s`" % field)
        else:
            notes.missing(what, "GitHub's answer has no `%s`" % field)
    return out


def read_stars(notes, github, last_day):
    """The stars by the day each was given: GitHub's list of stars with its dates. Only the dates are read."""
    out = run("gh", "api", "--paginate", "-H", "Accept: application/vnd.github.star+json",
              "repos/%s/stargazers?per_page=100" % REPO, "--jq", ".[].starred_at")
    given = {}
    for line in out.split():
        at = dt.datetime.strptime(line, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=dt.timezone.utc)
        n = max(1, day_of(at.astimezone().date()))
        given[n] = given.get(n, 0) + 1
    total, by_day = 0, []
    for n in range(1, last_day + 1):
        total += given.get(n, 0)
        by_day.append(total)
    if not total or abs(total - github.get("stars", total)) > max(20, total // 100):
        notes.missing("The stars day by day", "the dated list has %d stars and GitHub's count is %s" % (total, github.get("stars")))
        return None
    github["stars"] = total
    start = next(n for n, v in enumerate(by_day, 1) if v)
    notes.add("The stars, day by day", "day %d: %s; day %d: %s" % (start, "{:,}".format(by_day[start - 1]), last_day, "{:,}".format(total)),
              "gh api repos/%s/stargazers, the dates alone" % REPO,
              "today's stars by the New York day each was given; a star since taken back is on no day; its last total is the film's star count")
    return by_day


def read_profile(notes):
    """The line under "Sill" on the owner's public GitHub profile, which a daily job keeps current."""
    raw = json.loads(run("gh", "api", "repos/%s/readme" % PROFILE))
    text = base64.b64decode(raw["content"]).decode("utf-8")
    line = next((l for l in text.splitlines() if "App Store" in l and "channel views" in l), None)
    when = now_text()
    if not line:
        notes.missing("App Store rating, channel views, users and downloads", "the profile page has no such line today")
        return {}, None
    line = line.strip().lstrip("-").strip()
    out = {}
    number = r"(\d[\d.,]*[KM]?\+?)"
    for key, pattern, what in (
        ("rating", number + r" stars on the App Store", "App Store rating"),
        ("reviews", r"\(" + number + r" reviews\)", "App Store reviews"),
        ("views", number + r" channel views", "YouTube channel views"),
        ("likes", r"\(" + number + r" likes\)", "YouTube likes"),
        ("users", number + r" iOS users", "People on iPhone and iPad"),
        ("downloads", number + r" Mac downloads", "Mac downloads"),
    ):
        m = re.search(pattern, line)
        if m:
            out[key] = m.group(1)
            notes.add(what, m.group(1), "github.com/%s, %s" % (PROFILE.split("/")[0], when),
                      "read from the public profile page's line, as written there")
        else:
            notes.missing(what, "not in the profile page's line today")
    return out, line


def now_text():
    return dt.datetime.now().astimezone().strftime("%B %-d, %Y, %H:%M %Z")


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--repo", required=True)
    a.add_argument("--out", required=True)
    a.add_argument("--as-of")
    a.add_argument("--no-network", action="store_true")
    a.add_argument("--no-fetch", action="store_true", help="use origin/main and the tags as the clone has them")
    o = a.parse_args()
    today = dt.date(*map(int, o.as_of.split("-"))) if o.as_of else dt.date.today()
    last = min(day_of(today), DAYS)            # the last day that has happened
    if not o.no_network and not o.no_fetch:
        # The version tags by name: the `nightly` tag moves, and git refuses to fetch a moved tag with --tags.
        run("git", "-C", o.repo, "fetch", "--quiet", "--no-tags", "origin", "+refs/heads/main:refs/remotes/origin/main",
            "refs/tags/v*:refs/tags/v*")
    notes = Notes()
    shas, ours, theirs, total, head = read_commits(o.repo, notes, last)
    releases = read_releases(o.repo, notes, last)
    public_day = read_public_day(o.repo, notes)
    pulls, outside, people, github, profile, line, stars_by_day, site = [], [], [], {}, {}, None, None, []
    if not o.no_network:
        pulls, outside, people = read_pulls(o.repo, shas, notes, last)
        site = read_site(o.repo, notes, people)
        try:
            github = read_github(notes)
        except (RuntimeError, ValueError) as e:
            notes.missing("GitHub stars and forks", str(e))
        try:
            stars_by_day = read_stars(notes, github, last)
        except (RuntimeError, ValueError, StopIteration) as e:
            notes.missing("The stars day by day", str(e))
        try:
            profile, line = read_profile(notes)
        except (RuntimeError, ValueError, KeyError) as e:
            notes.missing("App Store rating, channel views, users and downloads", str(e))
    days = []
    for n in range(1, DAYS + 1):
        d = FIRST + dt.timedelta(days=n - 1)
        merged = [p for p in pulls if p["day"] == n]
        who = []
        for p in merged:
            if p["login"] not in OWN and not p["bot"] and p["login"] not in who:
                who.append(p["login"])
        days.append({
            "day": n, "date": d.isoformat(), "label": pretty(d), "happened": n <= last,
            "commits": (ours.get(n, 0) + theirs.get(n, 0)) if n <= last else 0,
            "ours": ours.get(n, 0) if n <= last else 0, "theirs": theirs.get(n, 0) if n <= last else 0,
            "merged": len(merged), "outside": [{"number": p["number"], "login": p["login"]} for p in merged if p["login"] not in OWN and not p["bot"]],
            "people": sorted(who, key=str.lower), "releases": [r["name"] for r in releases if r["day"] == n],
        })
    first_outside = outside[0] if outside else None
    if first_outside:
        notes.add("The first change from someone else", "#%d by %s, day %d" % (first_outside["number"], first_outside["login"], first_outside["day"]),
                  "the same list", "the earliest merge among them")
    dark = longest_dark(days)
    if dark:
        notes.add("The longest quiet spell", "%d days, day %d to day %d" % (dark[1] - dark[0] + 1, dark[0], dark[1]), "the same commits",
                  "days in a row, before the last lit one, with nothing on main")
    facts = {
        "made": now_text(), "asOf": today.isoformat(), "lastDay": last, "complete": last >= DAYS, "head": head,
        "days": days, "commits": total, "releases": releases, "publicDay": public_day,
        "merged": len(pulls), "outside": len(outside), "people": sorted(people, key=str.lower), "peopleInOrder": people, "alsoOnSite": site,
        "firstOutside": first_outside, "longestDark": dark, "github": github, "starsByDay": stars_by_day, "profile": profile, "profileLine": line,
    }
    os.makedirs(o.out, exist_ok=True)
    with open(os.path.join(o.out, "facts.json"), "w") as f:
        json.dump(facts, f, indent=1, sort_keys=True, ensure_ascii=False)
        f.write("\n")
    write_notes(os.path.join(o.out, "FACTS.md"), facts, notes)
    print("facts: day %d of %d; %s commits, %d merged, %d of them from %d other people, %d releases; stars %s; profile %s"
          % (last, DAYS, "{:,}".format(total), len(pulls), len(outside), len(people), len(releases), github.get("stars", "left out"),
             ", ".join("%s %s" % kv for kv in profile.items()) or "left out"))


def longest_dark(days):
    best, start = None, None
    lit = [d["day"] for d in days if d["commits"]]
    for d in days:
        if not lit or d["day"] > lit[-1]:
            break
        if d["commits"] == 0:
            start = start or d["day"]
            if best is None or d["day"] - start > best[1] - best[0]:
                best = [start, d["day"]]
        else:
            start = None
    return best


def write_notes(path, facts, notes):
    with open(path, "w") as f:
        f.write("# 100 days: the facts\n\nRead on %s. The film was made on day %d of 100%s.\n"
                "Written by `facts.py`; run it again and everything here is read again.\n\n"
                % (facts["made"], facts["lastDay"], "" if facts["complete"] else ", so the days after it are drawn dashed"))
        f.write("| What | Number | Where | How it was counted |\n|---|---|---|---|\n")
        for row in notes.rows:
            f.write("| %s |\n" % " | ".join(c.replace("|", "/") for c in row))
        if notes.left_out:
            f.write("\n## Left out of the film\n\n")
            for what, why in notes.left_out:
                f.write("- %s: %s\n" % (what, why))
        f.write("\n## Handles that can be on screen\n\nAuthors of merged pull requests, spelled as GitHub spells them, in the order their first one landed:\n\n")
        for login in facts["peopleInOrder"]:
            mine = [o for d in facts["days"] for o in d["outside"] if o["login"] == login]
            days = sorted({d["day"] for d in facts["days"] for o in d["outside"] if o["login"] == login})
            f.write("- %s: %s (day %s)\n" % (login, ", ".join("#%d" % o["number"] for o in mine), ", ".join(map(str, days))))
        f.write("\n## Every day\n\n| Day | Date | Commits | Ours | Others' | Merged | From | Release |\n|---|---|---|---|---|---|---|---|\n")
        for d in facts["days"]:
            if d["happened"]:
                f.write("| %d | %s | %d | %d | %d | %d | %s | %s |\n" % (d["day"], d["label"], d["commits"], d["ours"], d["theirs"], d["merged"],
                                                                   ", ".join(d["people"]), ", ".join(d["releases"])))


if __name__ == "__main__":
    main()
