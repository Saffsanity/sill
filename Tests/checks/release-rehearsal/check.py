"""The release rehearsal's rules, each on a small tree with one thing wrong, and its script with stand-ins for what builds.
usage: check.py ROOT [--rules FILE] [--script FILE]   (a mutant's copy in place of the repository's)"""
import datetime
import importlib.util
import json
import os
import plistlib
import re
import shutil
import struct
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
ROOT = os.path.abspath(sys.argv[1])
given = dict(zip(sys.argv[2::2], sys.argv[3::2]))
RULES = given.get("--rules", os.path.join(ROOT, "Scripts/release-rehearsal/rehearse.py"))
SCRIPT = given.get("--script", os.path.join(ROOT, "Scripts/release-rehearsal.sh"))
spec = importlib.util.spec_from_file_location("rehearse", RULES)
r = importlib.util.module_from_spec(spec)
spec.loader.exec_module(r)
B, W, OK = "BLOCKER", "WARNING", "ok"
failed = passed = 0


def check(ok, what, detail=""):
    global failed, passed
    passed, failed = passed + bool(ok), failed + (not ok)
    print("%s %s%s" % ("ok  " if ok else "FAIL", what, "" if ok else ": " + str(detail)[:400]))


# --- a tree with nothing wrong

def target(name, ident, ref, files):
    made = "\t\t%sT /* %s */ = {\n\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildPhases = (\n\t\t\t\t%sS /* Sources */,\n\t\t\t);\n\t\t};\n" % (ref, name, ref)
    made += "\t\t%sS /* Sources */ = {\n\t\t\tisa = PBXSourcesBuildPhase;\n\t\t\tfiles = (\n%s\t\t\t);\n\t\t};\n" % (ref, "".join("\t\t\t\tF /* %s in Sources */,\n" % f for f in files))
    for kind in ("Debug", "Release"):
        made += ("\t\t%s%s /* %s */ = {\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = %s.entitlements;\n\t\t\t\tCURRENT_PROJECT_VERSION = 4;\n"
                 "\t\t\t\tMARKETING_VERSION = 0.9.0;\n\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = %s;\n\t\t\t};\n\t\t\tname = %s;\n\t\t};\n") % (ref, kind, kind, name, ident, kind)
    return made


GROUPS = {"com.apple.security.application-groups": ["group.me.saffer.sill"]}
MANIFEST = {"NSPrivacyTracking": False, "NSPrivacyCollectedDataTypes": [], "NSPrivacyAccessedAPITypes": [
    {"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults", "NSPrivacyAccessedAPITypeReasons": ["CA92.1"]}]}
LANGUAGES = ["de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"]


def table(**sentences):
    return json.dumps({"sourceLanguage": "en", "strings": {k: {"localizations": dict(
        {l: {"stringUnit": {"state": "translated", "value": l + " " + v}} for l in LANGUAGES}, en={"stringUnit": {"state": "translated", "value": v}})} for k, v in sentences.items()}})


TEXTS = """# Texts
## 2. App Information
### Subtitle (30 characters at most)
```text
Remote display for your Mac
```
## 5. The version page
### Promotional text (170)
```text
Free.
```
### Description
```text
Sill shows your Mac on iOS 26 with TLS 1.3. Open source (Apache 2.0).
```
Local-only build:
```text
Less.
```
### Keywords (100 bytes)
```text
desktop,screen
```
### What's New
0.9.0's, for the App Store:
```text
New things.
```
0.8.0's, as it was:
```text
Old things.
```
## 7. Review
### Notes (4,000 bytes)
```text
Get Sill for Mac 0.9.0. macOS 14.0 or later.
```
A piece for later, with 0.1.0:
```text
Another.
```
"""
CAMERA, NETWORK = "Share Camera sends the camera.", "Finds your Mac."


def tree():
    return {
        "Packaging/Info.plist": {"CFBundleShortVersionString": "0.9.0", "CFBundleIdentifier": "me.saffer.sill.mac", "NSLocalNetworkUsageDescription": NETWORK},
        "Packaging/InfoPlist.xcstrings": table(NSLocalNetworkUsageDescription=NETWORK, NSCameraUsageDescription="Passes it on."),
        "Packaging/Localizable.xcstrings": table(**{"Some words": "Some words"}),
        "Packaging/CameraExtension-Info.plist": {"CFBundleIdentifier": "me.saffer.sill.mac.camera", "CMIOExtension": {"CMIOExtensionMachServiceName": "T.cam"}},
        "Packaging/SillCameraExtension.entitlements": {"com.apple.security.app-sandbox": True, "com.apple.security.application-groups": ["T.cam"]},
        "Packaging/SillRelease.entitlements": {}, "Packaging/SillDebug.entitlements": {"com.apple.security.get-task-allow": True},
        "Packaging/ExportOptions-appstore.plist": {"destination": "export"},
        "Scripts/make-app.sh": 'PlistBuddy -c "Add :NSCameraUsageDescription string Passes it on." "$stage"\n',
        "Sources/SillHost/A.swift": "let a = AVCaptureDevice.default\nlet l = NWListener()\n",
        "Sources/StreamProtocol/P.swift": "#if os(macOS)\nvar st = stat()\nlstat(path, &st)\n#else\nlet n = NWBrowser()\n#endif\n",
        "iOSClient/Sill.xcodeproj/project.pbxproj": target("Sill", "me.saffer.sill", "A", ["App.swift"]) + target("SillWidgets", "me.saffer.sill.widgets", "B", ["W.swift", "Shared.swift"]),
        "iOSClient/Info.plist": {"NSCameraUsageDescription": CAMERA, "NSLocalNetworkUsageDescription": NETWORK},
        "iOSClient/InfoPlist.xcstrings": table(NSCameraUsageDescription=CAMERA, NSLocalNetworkUsageDescription=NETWORK),
        "iOSClient/Localizable.xcstrings": table(**{"Some words": "Some words", "%lld %@": "%lld %@"}),
        "iOSClient/PrivacyInfo.xcprivacy": MANIFEST, "iOSClient/Sill.entitlements": GROUPS,
        "iOSClient/TourPolicy.swift": 'static let whatsNewRelease = "0.9"\n',
        "iOSClient/App.swift": "// CLLocationManager in a comment\n/* EKEventStore */\nUserDefaults.standard\nAVCaptureDevice.default\n#if DEBUG\nmach_absolute_time()\n#endif\n",
        "iOSClient/Shared.swift": "let shared = 1\n",
        "iOSClient/SillWidgets/Info.plist": {"NSExtension": {"NSExtensionPointIdentifier": "com.apple.widgetkit-extension"}},
        "iOSClient/SillWidgets/SillWidgets.entitlements": GROUPS, "iOSClient/SillWidgets/W.swift": "import WidgetKit\n",
        "iOSClient/SillWidgets/PrivacyInfo.xcprivacy": dict(MANIFEST, NSPrivacyAccessedAPITypes=[]),
        "site/privacy.html": "<p>The <b>camera</b>, for Share Camera.</p>",
        "docs/app-store-metadata.md": TEXTS,
    }


def lay(folder, files):
    for path, held in files.items():
        if held is None:
            continue
        os.makedirs(os.path.dirname(os.path.join(folder, path)), exist_ok=True)
        with open(os.path.join(folder, path), "wb") as f:
            f.write(held.encode() if isinstance(held, str) else plistlib.dumps(held))


def judged(change, version="0.9.0"):
    files = tree()
    change(files)
    with tempfile.TemporaryDirectory() as t:
        lay(t, files)
        return [f for rule in (lambda t: r.versions(t, version), r.bundles, r.entitlements, r.usage, r.words_left, r.privacy, lambda t: r.store(t, version)) for f in rule(t)]


ALONE = (W, "the app speaks 9 languages and its App Store texts are English alone")       # true of every tree with languages


def wrong(found):
    return sorted(f for f in found if f[0] != OK and f != ALONE)


check(wrong(judged(lambda f: None)) == [], "a tree in order: nothing in the way", wrong(judged(lambda f: None)))


check(ALONE in judged(lambda f: None), "the App Store's page in one language is told")


def case(what, level, words, change, version="0.9.0", alone=True):
    got = [f for f in wrong(judged(change, version))]
    hit = [f for f in got if f[0] == level and re.search(words, f[1])]
    check(hit and (len(got) == 1 or not alone), what, got)


def put(path, held):
    return lambda f: f.__setitem__(path, held)


def swap(path, old, new, times=None):
    def change(f):
        if isinstance(f[path], dict):
            raise SystemExit("swap is for texts: " + path)
        assert old in f[path], (path, old)
        f[path] = f[path].replace(old, new) if times is None else f[path].replace(old, new, times)
    return change


def key(path, name, value):
    def change(f):
        f[path] = dict(f[path], **{name: value})
        if value is None:
            del f[path][name]
    return change


PROJECT, TEXT = "iOSClient/Sill.xcodeproj/project.pbxproj", "docs/app-store-metadata.md"
# Versions and builds.
case("the version asked for is not the apps'", B, r"still say 0\.9\.0, not 0\.9\.1", lambda f: None, "0.9.1", alone=False)
case("one configuration at another version", B, "versions differ", swap(PROJECT, "MARKETING_VERSION = 0.9.0", "MARKETING_VERSION = 0.8.9", 1))
case("the Mac at another version", B, "versions differ", key("Packaging/Info.plist", "CFBundleShortVersionString", "0.8.0"))
case("one configuration at another build", B, "different build numbers", swap(PROJECT, "CURRENT_PROJECT_VERSION = 4", "CURRENT_PROJECT_VERSION = 5", 1))
case("the app's What's New is the last version's", B, "What's New is still 0.8's", put("iOSClient/TourPolicy.swift", 'whatsNewRelease = "0.8"'))
# Bundle IDs and entitlements.
case("an extension not under the app", B, "not named under the app's", swap(PROJECT, "me.saffer.sill.widgets", "me.saffer.widgets"))
case("a bundle ID in one configuration alone", B, "not the bundle ID of both", swap(PROJECT, "me.saffer.sill.widgets", "me.saffer.sill.gadgets", 1), alone=False)
case("an extension without its kind", B, "NSExtensionPointIdentifier", put("iOSClient/SillWidgets/Info.plist", {}))
case("Sill Camera not under Sill for Mac", B, "macOS won't install it", key("Packaging/CameraExtension-Info.plist", "CFBundleIdentifier", "me.saffer.camera"))
case("Sill Camera's service outside its group", B, "macOS won't start it", key("Packaging/SillCameraExtension.entitlements", "com.apple.security.application-groups", ["T.other"]))
case("Sill Camera not sandboxed", B, "not sandboxed", key("Packaging/SillCameraExtension.entitlements", "com.apple.security.app-sandbox", False))
case("the widgets without the App Group", B, "SillWidgets.entitlements lacks the App Group", put("iOSClient/SillWidgets/SillWidgets.entitlements", {}))
case("the app without the App Group", B, "Sill.entitlements lacks the App Group", put("iOSClient/Sill.entitlements", {}))
case("a configuration without entitlements", B, "names no CODE_SIGN_ENTITLEMENTS", swap(PROJECT, "CODE_SIGN_ENTITLEMENTS = SillWidgets.entitlements;", "", 1))
case("a release that lets a debugger in", B, "SillRelease.entitlements has get-task-allow", put("Packaging/SillRelease.entitlements", {"com.apple.security.get-task-allow": True}))
case("an export that uploads", B, "uploads by itself", put("Packaging/ExportOptions-appstore.plist", {"destination": "upload"}))
# Why the apps ask.
case("the camera with no sentence", B, "uses the camera .*NSCameraUsageDescription", key("iOSClient/Info.plist", "NSCameraUsageDescription", None))
case("an empty sentence is none", B, "uses the camera", key("iOSClient/Info.plist", "NSCameraUsageDescription", " "), alone=False)
case("a new use of Bluetooth", B, "uses Bluetooth", put("iOSClient/B.swift", "let c = CBCentralManager()\n"))
case("Sill for Mac's own new use", B, "Sill for Mac uses the location", put("Sources/SillMenuBar/L.swift", "let c = CLLocationManager()\n"))
case("the Mac's camera sentence, written as the app is made", B, "Sill for Mac uses the camera", put("Scripts/make-app.sh", "\n"))
case("a sentence nothing uses", W, "no code here does", swap("iOSClient/App.swift", "AVCaptureDevice.default", ""))
case("a sentence in no table", W, r"no translation in any language \(not in", swap("Packaging/InfoPlist.xcstrings", "NSCameraUsageDescription", "Gone"))
case("a sentence one language lacks", W, r"no translation in ja \(iOSClient", swap("iOSClient/InfoPlist.xcstrings", '"ja ' + NETWORK, '"'))
case("a translation of an older sentence", W, "from another English sentence", key("iOSClient/Info.plist", "NSLocalNetworkUsageDescription", "Finds Macs."))
case("Sill Camera's sentence", W, "Sill Camera's NSSystemExtensionUsageDescription has no translation", key("Packaging/CameraExtension-Info.plist", "NSSystemExtensionUsageDescription", "Lets apps."))


def unspoken(f):
    for path in list(f):
        if path.endswith("Localizable.xcstrings"):
            del f[path]


case("no languages at all", W, "any language but English", unspoken)
case("a sentence left in English", W, r"iOSClient/Localizable.xcstrings: up to 1 of 1 sentences show the English \(ko 1\)", swap("iOSClient/Localizable.xcstrings", '"value": "ko Some words"', '"state": "new"'))
case("a draft nobody has read", W, "drafts nobody has read: fr 1", swap("Packaging/Localizable.xcstrings", '"state": "translated", "value": "fr', '"state": "needs_review", "value": "fr'))
# Privacy.
case("a required-reason API not declared", B, r"uses SystemBootTime \(systemUptime in iOSClient/T.swift\)", put("iOSClient/T.swift", "ProcessInfo.processInfo.systemUptime"))
case("a file's date", B, "uses FileTimestamp", put("iOSClient/T.swift", "a[.modificationDate]; values.contentModificationDate"))
case("the stat family on the device", B, "uses FileTimestamp", put("iOSClient/T.swift", "guard fstat(fd, &st) == 0"))
case("the disk's room", B, "uses DiskSpace", put("iOSClient/T.swift", "[.volumeAvailableCapacityForImportantUsageKey]"))
case("the keyboards", B, "uses ActiveKeyboards", put("iOSClient/T.swift", "UITextInputMode.activeInputModes"))
case("a widget's own use", B, "SillWidgets uses UserDefaults", put("iOSClient/SillWidgets/W.swift", "UserDefaults.standard"))
case("a use in a file the widgets share", B, "SillWidgets uses UserDefaults", put("iOSClient/Shared.swift", "UserDefaults.standard"))
case("a declaration nothing uses", W, "declares UserDefaults, and no code", swap("iOSClient/App.swift", "UserDefaults.standard", ""))
case("no reason given", B, "gives no reason for UserDefaults", put("iOSClient/PrivacyInfo.xcprivacy", dict(MANIFEST, NSPrivacyAccessedAPITypes=[{"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults"}])))
case("no manifest", B, "SillWidgets has no privacy manifest", put("iOSClient/SillWidgets/PrivacyInfo.xcprivacy", None))
case("a manifest that collects", B, "says it tracks or collects", key("iOSClient/PrivacyInfo.xcprivacy", "NSPrivacyCollectedDataTypes", [{}]))
case("the page without the camera", B, "says nothing of the camera", put("site/privacy.html", "<p>Nothing.</p><!-- camera -->"))
case("the page behind Share Camera", B, "only to scan the pairing code", put("site/privacy.html", "Camera, only to scan the pairing code"))
# The App Store's texts.
case("a text over its limit", B, "Subtitle is 31 characters, 1 over", swap(TEXT, "Remote display for your Mac", "R" * 31))
case("the keywords count bytes", B, "Keywords is 101 bytes", swap(TEXT, "desktop,screen", "desktop," + "é" * 46 + "a"))
case("a text missing", B, "no text for Promotional text", swap(TEXT, "### Promotional text (170)\n```text\nFree.\n```\n", ""))
case("no What's New for the version", B, r"no What's New for 0\.9\.0", swap(TEXT, "0.9.0's, for", "0.7.0's, for"))
case("the next version's What's New is taken", W, "What's New still has to be filled in: {VERSION}", swap(TEXT, "0.9.0's, for the App Store:\n```text\nNew things.", "The next version's:\n```text\nNew {VERSION}."))
case("a version number in the description", W, r"Description says a version number \(0\.9\.0\)", swap(TEXT, "Sill shows", "Sill 0.9.0 shows"))
case("the review notes name an older version", B, r"review notes are an earlier version's: they name 0\.8\.0", swap(TEXT, "for Mac 0.9.0", "for Mac 0.8.0"))
case("a movie", W, 'says "movie"', swap(TEXT, "New things.", "Record a movie."))
case("a keyword under three letters", W, "wastes room", swap(TEXT, "desktop,screen", "desktop,tv"))
case("review notes not ASCII", W, "not plain ASCII", swap(TEXT, "or later.", "or later…"))

# --- what a Release build compiles
for what, text, there in [("a DEBUG branch", "#if DEBUG\nX\n#endif", False), ("the other side of DEBUG", "#if DEBUG\n#else\nX\n#endif", True), ("not DEBUG", "#if !DEBUG\nX\n#endif", True),
                          ("the Mac's branch", "#if os(macOS)\nX\n#endif", False), ("after the device's own", "#if os(iOS)\n#elseif FLAG\nX\n#endif", False), ("a flag it doesn't know", "#if FLAG\nX\n#else\n#endif", True),
                          ("and its other side", "#if FLAG\n#else\nX\n#endif", True), ("inside a left-out branch", "#if DEBUG\n#if FLAG\nX\n#endif\n#endif", False), ("a comment", "a // X", False), ("an address is no comment", '"https://X"', True)]:
    check(("X" in r.live(text, True)) == there, "on the device, %s is %s" % (what, "compiled" if there else "left out"), r.live(text, True))
check("X" in r.live("#if os(macOS)\nX\n#endif", False), "on the Mac, the Mac's branch is compiled")

# --- the screenshots
def jpeg(w, h):
    return b"\xff\xd8\xff\xe0" + struct.pack(">H", 4) + b"\0\0" + b"\xff\xc0" + struct.pack(">HBHH", 11, 8, h, w) + b"\0" * 20


def png(w, h, kind):
    return b"\x89PNG\r\n\x1a\n" + struct.pack(">I4sIIBB", 13, b"IHDR", w, h, 8, kind) + b"\0" * 20


def shots(files, day=datetime.date(2026, 12, 28)):
    with tempfile.TemporaryDirectory() as t:
        for name, held in files.items():
            with open(os.path.join(t, name), "wb") as f:
                f.write(held)
        return r.screenshots(t, day)


full = {"a.jpg": jpeg(1320, 2868), "b.jpg": jpeg(2752, 2064), "c.jpg": jpeg(1398, 2034), "d.png": png(2007, 2853, 2)}
check(wrong(shots(full)) == [] and len(shots(full)) == 4, "a screenshot for each set, upright or sideways", shots(full))
check([f for f in wrong(shots(dict(full, **{"d.png": png(2007, 2853, 6)}))) if "alpha" in f[1]], "an alpha channel is told")
check([f for f in wrong(shots(dict(full, **{"e.jpg": jpeg(1032, 1376)}))) if "e.jpg (1032 x 1376)" in f[1]], "a size the App Store refuses is told")
check([f for f in wrong(shots(dict(full, **{"m%d.jpg" % n: jpeg(1320, 2868) for n in range(10)}))) if "11 screenshots" in f[1]], "eleven are too many")
none = {k: v for k, v in full.items() if k in "a.jpg b.jpg"}
check([f[0] for f in wrong(shots(none))] == [W, W], "no iPhone Duo screenshots before April 2027: a warning", shots(none))
check([f[0] for f in wrong(shots(none, datetime.date(2027, 4, 1)))] == [B, B], "from April 2027 on: in the way", shots(none, datetime.date(2027, 4, 1)))
check(len([f for f in wrong(shots({})) if "no screenshot of a size" in f[1]]) == 2, "no screenshots at all: the two sets named", shots({}))

# --- the report
text = r.report([("Languages", W, "w"), ("Versions", B, "b"), ("Privacy", B, "c"), ("Bundle IDs", OK, "o")], "T")
check(text.index("BLOCKERS: 2") < text.index("WARNINGS: 1") < text.index("IN ORDER: 1") and "1. Versions: b" in text and "2. Privacy: c" in text, "the report: blockers first", text)

# --- the script, with stand-ins for what builds, signs and judges
script = open(SCRIPT).read()
code = "\n".join(re.sub(r"(^|\s)#.*", "", l) for l in script.split("\n"))
for never in ["--upload", "--publish", "notarytool", "stapler", r"\bgh\b", r"git (-C \S+ )?(tag|push|commit)", "sign-update", "asc", "--install", r"\bopen\b", "--api-key", "--bump", "--nightly", r"\.p8", "find-generic-password"]:
    check(not re.search(never, code), "the script never says " + never)
STAND = '#!/bin/bash\necho "%s $* camera=${SILL_CAMERA_EXTENSION:-} notary=${SILL_NOTARY_PROFILE:-} gh=${GH_TOKEN:-} repo=${SILL_RELEASE_REPO:-}" >>"$CALLS"\n%s\n'


def ran(*args, sign=True, fail="", source="Unnotarized Developer ID", dirty=False):
    """The script in a git repository of its own: (exit status, its words, what it called, what it left)."""
    with tempfile.TemporaryDirectory() as t:
        repo, calls, bin_ = os.path.join(t, "repo"), os.path.join(t, "calls"), os.path.join(t, "bin")
        lay(repo, tree())
        os.makedirs(repo + "/Scripts/release-rehearsal")
        shutil.copy(SCRIPT, repo + "/Scripts/release-rehearsal.sh")
        shutil.copy(RULES, repo + "/Scripts/release-rehearsal/rehearse.py")
        os.makedirs(bin_)
        for path, body in [(repo + "/Scripts/release-ios.sh", "mkdir -p .build/ios"), (repo + "/Scripts/release.sh", 'if [ "${BASH_SOURCE[0]}" != "$0" ]; then parts_preflight_problems() { :; }; return 0; fi; mkdir -p .build/Sill.app; echo "warning: no tag"'),
                           (repo + "/Tests/checks/compatibility/run.sh", "true"), (repo + "/Tests/checks/protocol/run.sh", "echo 'FAIL kind 9'; exit 1"),
                           (bin_ + "/codesign", "true"), (bin_ + "/spctl", 'echo "x: rejected"; echo "source=%s"; exit 3' % source), (bin_ + "/security", "true")]:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as f:
                f.write(STAND % (os.path.basename(path) if path.startswith(bin_) else os.path.relpath(path, repo), "echo 'error: broken'; exit 1" if fail and path.endswith(fail) else body))
            os.chmod(path, 0o755)
        env = dict(os.environ, CALLS=calls, PATH=bin_ + ":" + os.environ["PATH"], TMPDIR=t, SILL_NOTARY_PROFILE="secret", GH_TOKEN="secret", SILL_RELEASE_REPO="secret",
                   GIT_CONFIG_GLOBAL="/dev/null", GIT_AUTHOR_NAME="a", GIT_AUTHOR_EMAIL="a@b.test", GIT_COMMITTER_NAME="a", GIT_COMMITTER_EMAIL="a@b.test")
        for name in ("SILL_SIGN_IDENTITY", "SILL_PROVISION_PROFILE", "SILL_CAMERA_EXTENSION"):
            env.pop(name, None)
        if sign:
            env["SILL_SIGN_IDENTITY"] = "Somebody"
        for command in (["init", "-q"], ["add", "-A"], ["commit", "-qm", "x"]):
            subprocess.run(["git", "-C", repo] + command, env=env, check=True, stdout=subprocess.DEVNULL)
        os.makedirs(t + "/shots")
        with open(t + "/shots/a.jpg", "wb") as f:
            f.write(jpeg(9, 9))
        if dirty:
            open(repo + "/new.txt", "w").close()
        done = subprocess.run(["bash", repo + "/Scripts/release-rehearsal.sh"] + list(args), env=env, capture_output=True, text=True, cwd=t)
        trees = subprocess.run(["git", "-C", repo, "worktree", "list"], env=env, capture_output=True, text=True).stdout.count("\n")
        left = [p for p in (".build/Sill.app", ".build/ios") if os.path.exists(os.path.join(repo, p))] + [p for p in os.listdir(t) if p.startswith("sill-rehearsal")] + ["a worktree"] * (trees - 1)
        # release.sh sourced for its functions alone is no run of it.
        return done.returncode, done.stdout + done.stderr, [l for l in (open(calls).read() if os.path.exists(calls) else "").splitlines() if not l.startswith("security") and "release.sh  camera=1" not in l and not l.startswith("Scripts/release.sh rehearsal")], left


code_, said, calls, left = ran("--no-checks", "--version", "0.9.0")
check("BLOCKERS: 1" in said and "no Developer ID certificate" in said and code_ == 1, "a light run: this Mac without a certificate is in the way, exit 1", (code_, said))
check(not [c for c in calls if "release" in c and "Scripts/release.sh" not in c] and left == [], "a light run builds nothing and leaves nothing", (calls, left))
code_, said, calls, left = ran("--ref", "HEAD", "--version", "0.9.0")
check("Checks: compatibility passes" in said and "protocol fails: FAIL kind 9" in said and 'no check "wire-floor"' in said, "the checks by name: one that passes, one that fails, one not there", said)
check(left == [] and "of HEAD (" in said, "a ref is read in a worktree of its own, gone at the end", (left, said[:200]))
code_, said, calls, left = ran("--no-checks", "--heavy")
builds = [c for c in calls if c.startswith("Scripts/release-ios.sh") or "--dry-run" in c]
check(builds == ["Scripts/release-ios.sh --unsigned --build-number 1 camera= notary= gh= repo=", "Scripts/release.sh --dry-run camera=1 notary= gh= repo="], "the heavy part: an unsigned archive and a dry run, with nothing that could send them", builds)
check("only because Apple hasn't notarized it yet" in said and "no tag" in said and left == [], "its results judged, its warnings told, its builds removed", (said, left))
check(ran("--no-checks", "--heavy", "--keep")[3] == [".build/Sill.app", ".build/ios"], "--keep leaves the builds")
check([c for c in ran("--no-checks", "--heavy", "--export")[2] if c.startswith("Scripts/release-ios.sh --build-number 1 ")], "--export: the signed export, not uploaded")
check("Sill for Mac was not built" in ran("--no-checks", "--heavy", sign=False)[1], "no identity: the Mac's build is left out, and said")
check("Gatekeeper says of Sill.app: x: rejected source=no usable signature" in ran("--no-checks", "--heavy", source="no usable signature")[1], "another reason of Gatekeeper's is in the way")
code_, said, calls, left = ran("--no-checks", "--heavy", fail="release-ios.sh")
check("archive (1), not signed failed: error: broken" in said and [c for c in calls if "--dry-run" in c] and "logs:" in said, "a build that fails is in the way, its log kept, the other still tried", said)
check([p for p in left if p.startswith("sill-rehearsal")], "and the log is there to read", left)
check("a.jpg (9 x 9)" in ran("--no-checks", "--heavy", "--shots", "shots")[1], "a folder given by a short path is found after the builds too")
check(ran("--heavy", dirty=True)[0] == 2, "--heavy refuses a checkout with changes")
check(ran("--heavy", "--ref", "HEAD")[0] == 2 and ran("--export")[0] == 2 and ran("--version", "8")[0] == 2 and ran("--what")[0] == 2, "options that don't go together are refused")
print("%d of %d hold" % (passed, passed + failed))
sys.exit(1 if failed else 0)
