#!/usr/bin/env python3
"""facts.py — every number the "100 days" film shows, sounds or draws, read from where it lives.

    python3 facts.py --repo <a clone of Saffsanity/sill> --out <folder>
        [--as-of 2026-12-30]      the day the film is made on (today in New York, unless given)
        [--no-network]            git only: no pull requests, no stars, no profile line (for a dry run)
        [--sponsors file.txt]     what cannot be read from here: how many support Sill on Ko-fi and Buy Me a Coffee, and
                                  names to add, one a line (finish.sh makes the file, with the lines to fill in)
        [--against facts.json]    say what changed since these facts, a line each
        [--supporters N]          how many supporters there are in all, when somebody has counted them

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

A sponsor is named only if their sponsorship is public on GitHub, or if their name is in the file given with --sponsors.
They are named by their GitHub handle, as the contributors are, so somebody who is both reads the same in both lists.
Of the private ones only the number is asked for, never who they are.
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
BUGS_AT = 7                                # the release, counted from the first, whose line says how many bugs were fixed
FIRST_VIDEO = ("0.5.1", dt.date(2026, 10, 11))     # the release the first film went with (the owner's word), and the day its link was first written down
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
        rel.append({"tag": tag, "name": name, "version": tag[1:], "day": day_of(d), "date": d.isoformat(), "key": (major, minor, patch)})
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
        pulls.append({"number": int(number), "login": login, "bot": kind == "Bot", "day": day_of(d), "merged": merged, "sha": sha})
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


def read_shipped(repo, releases, theirs, notes):
    """What other people sent in for each release: merged pull requests in its history and not in the one before it."""
    before = set()
    for r in releases:
        now = set(run("git", "-C", repo, "rev-list", r["tag"]).split())
        r["outside"] = [p["number"] for p in theirs if p["sha"] in now and p["sha"] not in before]
        before |= now
    big = [r for r in releases if r["outside"]][:1]
    for r in big:
        i = releases.index(r)
        notes.add("Community contributions in %s" % r["version"], str(len(r["outside"])), "git, %s%s, with the list above" % (releases[i - 1]["tag"] + ".." if i else "", r["tag"]),
                  "pull requests by somebody else whose merge commit is in %s and not in %s: %s"
                  % (r["version"], releases[i - 1]["version"] if i else "an earlier release", ", ".join("#%d" % n for n in r["outside"])))


def read_bugs(repo, releases, notes):
    """Bugs fixed from day 1 to the release BUGS_AT: fixes in its history, and bug reports closed as completed by its day."""
    if len(releases) < BUGS_AT:
        return None
    r = releases[BUGS_AT - 1]
    fixes, named = 0, set()
    for entry in run("git", "-C", repo, "log", r["tag"], "--no-merges", "--format=%s%x1f%b%x1e").split("\x1e"):
        subject, _, body = entry.strip().partition("\x1f")
        if re.match(r"(review )?fix(es|ed)?\b", subject, re.I):
            fixes += 1
            named |= set(map(int, re.findall(r"#(\d+)", subject + " " + body)))
    closed = []
    for line in run("gh", "api", "--paginate", "repos/%s/issues?state=closed&labels=bug&per_page=100" % REPO, "--jq",
                    '.[] | select(.pull_request | not) | select(.state_reason == "completed") | [.number, .closed_at] | @tsv').splitlines():
        number, at = line.split("\t")
        at = dt.datetime.strptime(at, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=dt.timezone.utc).astimezone().date()
        if day_of(at) <= r["day"]:
            closed.append(int(number))
    more = sorted(n for n in closed if n not in named)
    total = fixes + len(more)
    over = (total - 1) // 10 * 10                # a round number it is really over
    if over < 10:
        notes.missing("How many bugs were fixed", "only %d by the rule" % total)
        return None
    notes.add("Bugs fixed by release %d, %s (day %d)" % (BUGS_AT, r["version"], r["day"]), "%d, so \"over %d\"" % (total, over),
              "git log %s, and gh api repos/%s/issues" % (r["tag"], REPO),
              "%d commits in %s whose own first line begins \"Fix\" or \"Review fix\", plus the %d issues labelled bug and closed as completed "
              "by the end of that day that none of those commits names (%s). A low count: one such commit often fixes several things, and many fixes "
              "have other titles. Rounded down to ten" % (fixes, r["version"], len(more), ", ".join("#%d" % n for n in more)))
    return {"release": r["version"], "day": r["day"], "commits": fixes, "issues": len(more), "total": total, "over": over, "nth": BUGS_AT}


def note_the_words(releases, public_day, dark, notes, network):
    """The facts behind the lines that name a release and a day."""
    report = ""
    if network:
        n, at = run("gh", "api", "repos/%s/issues?state=all&sort=created&direction=asc&per_page=100" % REPO, "--jq",
                    '[.[] | select(.pull_request | not) | select(.user.login != "%s")][0] | [.number, .created_at] | @tsv' % sorted(OWN)[0]).split()
        at = dt.datetime.strptime(at, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=dt.timezone.utc).astimezone().date()
        report = ": the first issue somebody else opened in public is #%s, on day %d" % (n, day_of(at))
    out = [r for r in releases if dark and r["day"] < dark[0]]
    first = next((r for r in releases if r["day"] == public_day), None)
    if first:
        notes.add("The release of the open-source day", "%s (tag %s)" % (first["version"], first["tag"]), "git, the tags, and the GitHub release of that name",
                  "the first release tagged on day %d. Its name has no \"-alpha\" and GitHub does not mark it a pre-release, so the film says \"Sill %s\"" % (public_day, first["version"]))
    if out:
        notes.add("Out before the longest quiet spell", ", ".join("%s (day %d)" % (r["version"], r["day"]) for r in out), "git, the tags",
                  "so people could be trying it by then. That those days went into their feedback is the owner's word" + report)
    film = next((r for r in releases if r["version"] == FIRST_VIDEO[0]), None)
    if film:
        notes.add("The first video on the channel", "with %s (day %d); its link is in the project's notes from day %d on" % (film["version"], film["day"], day_of(FIRST_VIDEO[1])),
                  "the owner's word, and his notes", "not read from YouTube")
    return {"publicRelease": first and first["version"], "filmRelease": film and film["version"]}


def read_sponsors(repo, notes, extra, supporters):
    """Who supports Sill: the public sponsors by their GitHub handles, and how many there are in all."""
    who, after = [], ""
    while True:
        answer = json.loads(run("gh", "api", "graphql", "-f", """query={user(login:"%s"){
            all:sponsorshipsAsMaintainer(first:1,includePrivate:true,activeOnly:false){totalCount}
            open:sponsorshipsAsMaintainer(first:100,includePrivate:false,activeOnly:false%s){totalCount pageInfo{hasNextPage endCursor}
              nodes{sponsorEntity{... on User{login} ... on Organization{login}}}}}}""" % (sorted(OWN)[0], after)))["data"]["user"]
        who += [n["sponsorEntity"] for n in answer["open"]["nodes"] if n["sponsorEntity"]]
        if not answer["open"]["pageInfo"]["hasNextPage"]:
            break
        after = ',after:"%s"' % answer["open"]["pageInfo"]["endCursor"]
    github = answer["all"]["totalCount"]
    names, seen = [], set()
    for e in who:
        if e["login"].lower() not in seen:
            seen.add(e["login"].lower())
            names.append({"name": e["login"], "login": e["login"], "from": "GitHub Sponsors"})
    public = len(names)
    added, elsewhere = [], None
    if extra and os.path.exists(extra):
        with open(extra, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                m = re.match(r"ko-fi and buy me a coffee\s*:\s*(\d*)$", line, re.I)
                if m:
                    elsewhere = int(m.group(1)) if m.group(1) else None
                elif line and not line.startswith("#") and line.lower() not in seen:
                    seen.add(line.lower())
                    names.append({"name": line, "login": None, "from": os.path.basename(extra)})
                    added.append(line)
    names.sort(key=lambda n: n["name"].lower())
    others = max(elsewhere or 0, len(added))
    total = supporters or github + others
    page = run("git", "-C", repo, "show", "origin/main:site/contribute.html")
    m = re.search(r'id="sponsors".*?</p>\s*<p>(.*?)</p>', page, re.S)
    site = [h.lower() for h in re.findall(r'href="https://github\.com/([A-Za-z0-9-]+)"', m.group(1))] if m else []
    new = [n["name"] for n in names if n["login"] and n["login"].lower() not in site]
    known = "everyone who has sponsored on GitHub since the beginning, once or monthly: %d public, %d private (only their number is asked for)" % (public, github - public)
    if supporters:
        notes.add("Supporters", str(total), "given with --supporters", "the owner's own count, over GitHub Sponsors, Ko-fi and Buy Me a Coffee together")
    elif elsewhere is not None:
        notes.add("Supporters", "%d: %d on GitHub, %d on Ko-fi and Buy Me a Coffee" % (total, github, others), "gh api graphql, %s, and the owner's number in %s" % (now_text(), os.path.basename(extra)), known + "; the others are the owner's own count")
    else:
        notes.add("Supporters", str(total), "gh api graphql, %s%s" % (now_text(), ", and the names in " + os.path.basename(extra) if added else ""),
                  known + ". Ko-fi and Buy Me a Coffee cannot be read without signing in, so %s" % ("of the people there only the %d named in the file are counted" % len(added) if added else "whoever gave only there is NOT counted yet")
                  + " until the owner fills in how many they are (%s, or finish.sh --supporters N for the total)" % (os.path.basename(extra) if extra else "the sponsors file"))
    notes.add("Sponsors named", "%d people" % len(names), "gh api graphql" + (", and the sponsors file" if added else ""),
              "%d whose sponsorship is public on GitHub, by handle%s. The site thanks %d of them already%s"
              % (public, ", and %d from the file: %s" % (len(added), ", ".join(added)) if added else "", len([n for n in names if n["login"] and n["login"].lower() in site]),
                 "; not on it yet: " + ", ".join(new) if new else ""))
    return {"total": total, "github": github, "public": public, "names": names, "given": bool(supporters) or elsewhere is not None}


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
        ("users", number + r" iOS users", "Users on iPhone and iPad"),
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
    a.add_argument("--sponsors")
    a.add_argument("--supporters", type=int)
    a.add_argument("--against")
    a.add_argument("--to-come", action="store_true",
                   help="for a film made ahead of its last day: a day up to --as-of that has not ended yet and has no commit so far counts as a usual day "
                        "(the commits so far over the days gone by), so its window is lit; every total stays what it is today")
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
    pulls, outside, people, github, profile, line, stars_by_day, site, bugs, supporters = [], [], [], {}, {}, None, None, [], None, None
    if not o.no_network:
        pulls, outside, people = read_pulls(o.repo, shas, notes, last)
        read_shipped(o.repo, releases, outside, notes)
        bugs = read_bugs(o.repo, releases, notes)
        try:
            supporters = read_sponsors(o.repo, notes, o.sponsors, o.supporters)
        except (RuntimeError, ValueError, KeyError, TypeError) as e:
            notes.missing("Supporters and sponsors", str(e))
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
    # A film made ahead of its last day (--to-come): the days still to come get a usual day's commits, and say so.
    really = dt.date.today()
    gone = max(1, min(day_of(really) - 1, DAYS))
    usual = max(1, round(sum(ours.get(n, 0) + theirs.get(n, 0) for n in range(1, gone + 1)) / gone))
    ahead = []
    for n in range(1, DAYS + 1):
        d = FIRST + dt.timedelta(days=n - 1)
        if o.to_come and n <= last and d >= really and not ours.get(n, 0) + theirs.get(n, 0):
            ours[n] = usual; ahead.append(n)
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
    if ahead:
        notes.add("Days counted ahead", "%s: %d commits each" % (", ".join("day %d" % n for n in ahead), usual), "nothing: assumed (--to-come)",
                  "the film was made before these days ended, so each counts as a usual day (the commits so far over the %d days gone by) "
                  "and its window is lit; the totals and the stars are today's" % gone)
    first_outside = outside[0] if outside else None
    if first_outside:
        notes.add("The first change from someone else", "#%d by %s, day %d" % (first_outside["number"], first_outside["login"], first_outside["day"]),
                  "the same list", "the earliest merge among them")
    dark = longest_dark(days)
    if dark:
        notes.add("The longest quiet spell", "%d days, day %d to day %d" % (dark[1] - dark[0] + 1, dark[0], dark[1]), "the same commits",
                  "days in a row, before the last lit one, with nothing on main")
    words = note_the_words(releases, public_day, dark, notes, not o.no_network)
    facts = {
        "made": now_text(), "asOf": today.isoformat(), "lastDay": last, "complete": last >= DAYS, "head": head,
        "days": days, "commits": total, "releases": releases, "publicDay": public_day,
        "merged": len(pulls), "outside": len(outside), "people": sorted(people, key=str.lower), "peopleInOrder": people, "alsoOnSite": site,
        "firstOutside": first_outside and {k: first_outside[k] for k in ("number", "login", "day")}, "longestDark": dark, "github": github, "starsByDay": stars_by_day, "profile": profile, "profileLine": line,
        "bugs": bugs, "supporters": supporters, "leftOut": [list(m) for m in notes.left_out], **words,
    }
    before = None
    if o.against and os.path.exists(o.against):
        with open(o.against, encoding="utf-8") as f:
            before = json.load(f)
    os.makedirs(o.out, exist_ok=True)
    with open(os.path.join(o.out, "facts.json"), "w") as f:
        json.dump(facts, f, indent=1, sort_keys=True, ensure_ascii=False)
        f.write("\n")
    write_notes(os.path.join(o.out, "FACTS.md"), facts, notes)
    print("facts: day %d of %d; %s commits, %d merged, %d of them from %d other people, %d releases; stars %s; profile %s"
          % (last, DAYS, "{:,}".format(total), len(pulls), len(outside), len(people), len(releases), github.get("stars", "left out"),
             ", ".join("%s %s" % kv for kv in profile.items()) or "left out"))
    if before:
        lines = changes(before, facts)
        print("facts: %s since they were read on %s%s" % ("%d changes" % len(lines) if len(lines) != 1 else "1 change", before["made"], ":" if lines else ""))
        for line in lines:
            print("  " + line)


def changes(old, new):
    """What a film made from `new` shows that one made from `old` did not, in words, a line each."""
    out = []
    comma = lambda v: "{:,}".format(v) if isinstance(v, int) else str(v)
    sup = lambda f: f.get("supporters") or {}
    rows = [("day", "lastDay"), ("commits", "commits"), ("changes merged", "merged"), ("of them from other people", "outside")]
    pairs = [(what, old.get(k), new.get(k)) for what, k in rows]
    pairs += [("people whose change is merged", len(old["people"]), len(new["people"])), ("releases", len(old["releases"]), len(new["releases"])),
              ("supporters", sup(old).get("total"), sup(new).get("total")), ("public sponsors", len(sup(old).get("names", [])), len(sup(new).get("names", [])))]
    pairs += [(k, (old.get("github") or {}).get(k), (new.get("github") or {}).get(k)) for k in ("stars", "forks")]
    pairs += [(what, (old.get("profile") or {}).get(k), (new.get("profile") or {}).get(k)) for what, k in
              (("App Store rating", "rating"), ("App Store reviews", "reviews"), ("channel views", "views"), ("users", "users"), ("Mac downloads", "downloads"))]
    for what, a, b in pairs:
        if a != b:
            out.append("%s: %s, was %s" % (what, "LEFT OUT, it could not be read" if b is None else comma(b), "left out" if a is None else comma(a)))
    for what, a, b in (("contributors", old["people"], new["people"]), ("sponsors", [n["name"] for n in sup(old).get("names", [])], [n["name"] for n in sup(new).get("names", [])])):
        came, went = [n for n in b if n not in a], [n for n in a if n not in b]
        if came:
            out.append("new among the %s: %s" % (what, ", ".join(came)))
        if went:
            out.append("no longer among the %s: %s" % (what, ", ".join(went)))
    lit = lambda f, d: f["days"][d - 1]["commits"]
    days = [d for d in range(1, len(new["days"]) + 1) if lit(old, d) != lit(new, d)]
    fresh, brighter = [d for d in days if not lit(old, d)], [d for d in days if lit(old, d)]
    if fresh:
        out.append("windows that are lit now: " + ", ".join("day %d (%d)" % (d, lit(new, d)) for d in fresh))
    if brighter:
        out.append("windows with another number of commits: " + ", ".join("day %d (%d, was %d)" % (d, lit(new, d), lit(old, d)) for d in brighter))
    blue = [d for d in range(1, len(new["days"]) + 1) if new["days"][d - 1]["people"] and not old["days"][d - 1]["people"]]
    if blue:
        out.append("windows that are blue now: " + ", ".join("day %d (%s)" % (d, ", ".join(new["days"][d - 1]["people"])) for d in blue))
    return out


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
        if facts["supporters"]:
            f.write("\n## Sponsors that can be on screen\n\nPublic on GitHub Sponsors, by handle, or from the owner's own file:\n\n")
            for n in facts["supporters"]["names"]:
                f.write("- %s (%s)\n" % (n["name"], n["from"]))
        f.write("\n## Every day\n\n| Day | Date | Commits | Ours | Others' | Merged | From | Release |\n|---|---|---|---|---|---|---|---|\n")
        for d in facts["days"]:
            if d["happened"]:
                f.write("| %d | %s | %d | %d | %d | %d | %s | %s |\n" % (d["day"], d["label"], d["commits"], d["ours"], d["theirs"], d["merged"],
                                                                   ", ".join(d["people"]), ", ".join(d["releases"])))


if __name__ == "__main__":
    main()
