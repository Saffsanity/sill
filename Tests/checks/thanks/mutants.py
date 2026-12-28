"""Mutants of Thanks.swift (Sources/SillMenuBar) and of the site's contribute page: each changes one of them in one
place and must make the check (main.swift) fail. usage: mutants.py"""
import os, subprocess, sys
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "thanks")
os.makedirs(OUT, exist_ok=True)
SWIFT = os.path.join(ROOT, "Sources/SillMenuBar/Thanks.swift")
PAGE = os.path.join(ROOT, "site/contribute.html")
S, P = "swift", "page"
MUTANTS = [
    # The list drifting from the page, or the page from the list.
    ("L1 a sponsor's name changed here", S, 'Person(name: "Aditya Dhumal", login: "addhumal"),\n        Person(name: "Adrian"',
     'Person(name: "Aditya D.", login: "addhumal"),\n        Person(name: "Adrian"'),
    ("L2 a sponsor's account changed here", S, 'Person(name: "Ben Diep", login: "bendiep")', 'Person(name: "Ben Diep", login: "bendiep2")'),
    ("L3 a sponsor left out here", S, '        Person(name: "Phil Simon", login: "philsimon"),\n', ""),
    ("L4 two sponsors the other way round here", S, '        Person(name: "Simon Ulmer", login: "simxn-u"),\n        Person(name: "Slop_Pusher", login: "Dirtpusher"),\n',
     '        Person(name: "Slop_Pusher", login: "Dirtpusher"),\n        Person(name: "Simon Ulmer", login: "simxn-u"),\n'),
    ("L5 the private count one off", S, "static let privateSponsors = 16", "static let privateSponsors = 15"),
    ("L6 the month left behind", S, 'static let asOf = "December 2026"', 'static let asOf = "November 2026"'),
    ("L7 a contribution's pull request changed", S, 'Work("Reverse Scrolling", pull: 159)', 'Work("Reverse Scrolling", pull: 158)'),
    ("L8 a contribution's words changed", S, 'Work("pinch to zoom", pull: 196)', 'Work("pinch-to-zoom", pull: 196)'),
    ("L9 a contribution left out", S, '            Work("fixes from an audit", pull: 93),\n', ""),
    ("L10 a contributor's account changed", S, 'Person(name: "Kyle Parisi", login: "kyleparisi")', 'Person(name: "Kyle Parisi", login: "kparisi")'),
    ("P1 a sponsor added to the page alone", P, '<a href="https://github.com/waonme">わおん</a>',
     '<a href="https://github.com/waonme">わおん</a>, <a href="https://github.com/someone">Someone</a>'),
    ("P2 the page's private count changed alone", P, "and sixteen more who sponsor privately", "and seventeen more who sponsor privately"),
    ("P3 the page's month changed alone", P, "As of December 2026:", "As of January 2027:"),
    ("P4 a contributor added to the page alone", P, '<li><a href="https://github.com/kyleparisi">',
     '<li><a href="https://github.com/newperson">New Person</a>: <a href="https://github.com/Saffsanity/sill/pull/999">a thing</a>.</li>\n    <li><a href="https://github.com/kyleparisi">'),
    ("P5 a contribution's link changed on the page alone", P, 'pull/430">the Windowsill icon</a>', 'pull/431">the Windowsill icon</a>'),
    # The rules.
    ("R1 any account opens a page", S, "              login.unicodeScalars.allSatisfy", "              true || login.unicodeScalars.allSatisfy"),
    ("R2 a hyphen at an end allowed", S, "!parts.contains(where: \\.isEmpty)", "true"),
    ("R3 40 characters allowed", S, "(1...39).contains(login.count)", "(1...40).contains(login.count)"),
    ("R4 the sponsor page, not the person's", S, 'URL(string: "https://github.com/" + login)', 'URL(string: "https://github.com/sponsors/" + login)'),
    ("R5 teens wrong", S, '"seventeen", "eighteen"', '"seventeen", "eightteen"'),
    ("R6 tens without a hyphen", S, '(n % 10 == 0 ? "" : "-" + ones[n % 10])', '(n % 10 == 0 ? "" : " " + ones[n % 10])'),
    ("R7 twenty as zero-and-something", S, 'return tens[n / 10] + (n % 10 == 0 ? "" : "-" + ones[n % 10])', 'return tens[n / 10] + "-" + ones[n % 10]'),
    ("R8 words past ninety-nine", S, "guard n >= 0, n < 100 else", "guard n >= 0, n < 1000 else"),
    ("R9 an Oxford comma", S, 'items.dropLast().joined(separator: ", ") + " and " + last', 'items.dropLast().joined(separator: ", ") + ", and " + last'),
    ("R10 two joined with a comma", S, "guard items.count > 1 else { return last }", "guard items.count > 0 else { return last }"),
    ("R11 no capital", S, "return first.uppercased() + line.dropFirst()", "return line"),
    ("R12 macOS made MacOS", S, "!word.dropFirst().contains(where: \\.isUppercase)", "true"),
    ("R13 one private sponsor said as many", S, 'case 1: return String(localized: "And one more who sponsors privately.")\n', ""),
    ("R14 none who sponsor privately still said", S, "case ..<1: return nil", "case ..<0: return nil"),
    ("R15 an English word in every language", S, "english ? words(n) : String(n)", "words(n)"),
    ("R16 digits in English too", S, "english ? words(n) : String(n)", "String(n)"),
    ("W1 the row's words", S, 'static let rowTitle = String(localized: "Sponsors and Contributors")', 'static let rowTitle = "Supporters"'),
    ("W2 the sponsors' footnote without the month", S, '"As of \\(asOf). Sponsors who', '"Sponsors who'),
    ("W3 the maker's line as a list of work", S, 'static let makerLine = String(localized: "Creator and maintainer of Sill")', 'static let makerLine = "Settings menus and everything else"'),
    ("W4 the maker's page another's", S, 'static let maker = Person(name: "Noah Saffer", login: "Saffsanity")', 'static let maker = Person(name: "Noah Saffer", login: "noahsaffer")'),
    ("W5 the contributors' footnote without the maker", S, '"Sill’s maker first, then code that came from other people.', '"Code in Sill that came from other people.'),
]
caught = 0
originals = {S: open(SWIFT, encoding="utf-8").read(), P: open(PAGE, encoding="utf-8").read()}
for name, which, old, new in MUTANTS:
    text = originals[which]
    if text.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)"); continue
    src = os.path.join(OUT, "Thanks.swift"); page = os.path.join(OUT, "contribute.html")
    open(src, "w", encoding="utf-8").write(text.replace(old, new, 1) if which == S else originals[S])
    open(page, "w", encoding="utf-8").write(text.replace(old, new, 1) if which == P else originals[P])
    exe = os.path.join(OUT, "mutant")
    if os.path.exists(exe): os.remove(exe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    r = subprocess.run([exe, page], capture_output=True, text=True, timeout=600)
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
