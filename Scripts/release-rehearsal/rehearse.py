"""What a release of Sill would trip over, read from the repository alone: Scripts/release-rehearsal.sh runs it and says
what it is for. Builds nothing, sends nothing, reads no key. Every rule is one function that takes the tree (a folder) and
gives findings; Tests/checks/release-rehearsal runs them on small trees made for it.

usage: rehearse.py TREE [--version V] [--texts FILE] [--shots FOLDER] [--mac] [--found FILE]
  --version V     the version the release will have; without it only that both apps agree
  --texts FILE    a docs/app-store-metadata.md to judge in place of the tree's (the next version's draft)
  --shots FOLDER  the App Store's screenshots, as made for uploading (default: design/screenshots)
  --mac           also what this Mac has to sign with: certificates and provisioning profiles, which are public; no key
  --found FILE    more findings, one a line, "LEVEL<tab>AREA<tab>WORDS" (the wrapper's: the checks it ran, the heavy part)
exit status: 1 with a blocker, else 0."""
import argparse
import datetime
import glob
import json
import os
import plistlib
import re
import subprocess
import sys

BLOCKER, WARNING, OK = "BLOCKER", "WARNING", "ok"
LANGUAGES = ["de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"]     # and English, the source
GROUP = "group.me.saffer.sill"

# What an app must say why it uses, by what the code calls: (Info.plist's key, the code, what it is). iOS ends an app that asks
# without the sentence; macOS ends it or shows a prompt with no reason. A key on both sides is asked of each app by itself.
USES = [
    ("NSCameraUsageDescription", r"\bAVCaptureDevice\b|\bDataScannerViewController\b", "the camera"),
    ("NSMicrophoneUsageDescription", r"\brequestRecordPermission\b|\.playAndRecord\b|\bAVCaptureDevice\.requestAccess\(for: \.audio", "the microphone"),
    ("NSFaceIDUsageDescription", r"\bLAContext\b", "Face ID"),
    ("NSPhotoLibraryAddUsageDescription", r"\bPHPhotoLibrary\b|\bUIImageWriteToSavedPhotosAlbum\b", "adding to the photo library"),
    ("NSPhotoLibraryUsageDescription", r"\bPHAsset\.fetch|for: \.readWrite\b", "reading the photo library"),
    ("NSLocalNetworkUsageDescription", r"\bNWBrowser\b|\bNWListener\b", "the local network"),
    ("NSBluetoothAlwaysUsageDescription", r"\bCB(Central|Peripheral)Manager\b", "Bluetooth"),
    ("NSLocationWhenInUseUsageDescription", r"\bCLLocationManager\b", "the location"),
    ("NSSpeechRecognitionUsageDescription", r"\bSFSpeechRecognizer\b", "speech recognition"),
    ("NSMotionUsageDescription", r"\bCM(MotionActivityManager|Pedometer|Altimeter)\b", "motion"),
    ("NSContactsUsageDescription", r"\bCNContactStore\b", "the contacts"),
    ("NSCalendarsFullAccessUsageDescription", r"\bEKEventStore\b", "the calendars"),
    ("NSUserTrackingUsageDescription", r"\bATTrackingManager\b", "tracking"),
    ("NSAppleEventsUsageDescription", r"\bNSAppleScript\b|\bAEDeterminePermissionToAutomateTarget\b", "controlling other apps"),
    ("NSAudioCaptureUsageDescription", r"\bAudioHardwareCreateProcessTap\b", "the sound of other apps"),
]
IOS_ONLY = {"NSFaceIDUsageDescription", "NSPhotoLibraryAddUsageDescription", "NSMotionUsageDescription", "NSUserTrackingUsageDescription"}

# Apple's required-reason APIs as Swift source names them (Scripts/release-ios.sh has them as a binary does, and judges the
# archive: the heavy part). Category, the code.
REASONS = [
    ("UserDefaults", r"\bUserDefaults\b|@AppStorage\b"),
    ("SystemBootTime", r"\bsystemUptime\b|\bmach_absolute_time\b"),
    ("DiskSpace", r"\bvolume(Available|Total)Capacity\w*|\bsystem(Free)?Size\b|\bf?statv?fs\("),
    ("ActiveKeyboards", r"\bactiveInputModes\b"),
    ("FileTimestamp", r"\b(contentModification|creation)Date(Key)?\b|\.modificationDate\b|(?<![\w.])[fl]?stat(at)?\("),
]

# The App Store's fields: (name, the metadata file's heading, the limit, in characters or bytes). Apple's page
# "Platform version information", read 2026-12-28.
FIELDS = [
    ("Subtitle", "### Subtitle", 30, "characters"),
    ("Promotional text", "### Promotional text", 170, "characters"),
    ("Description", "### Description", 4000, "characters"),
    ("Keywords", "### Keywords", 100, "bytes"),
    ("What's New", "### What's New", 4000, "characters"),
    ("Review notes", "### Notes", 4000, "bytes"),
]
# Apple's page "Screenshot specifications", read 2026-12-28; upright, either way round is taken. The two sets Sill gives,
# and iPhone Duo's two, asked of apps built with the iOS 27.1 SDK or later from April 2027.
SHOTS = {
    'iPhone 6.9"': ({(1320, 2868), (1290, 2796), (1260, 2736)}, None),
    'iPad 13"': ({(2064, 2752), (2048, 2732)}, None),
    "iPhone Duo, closed": ({(1398, 2034)}, datetime.date(2027, 4, 1)),
    "iPhone Duo, open": ({(2007, 2853)}, datetime.date(2027, 4, 1)),
}


def read(tree, path):
    try:
        with open(os.path.join(tree, path), encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return None


def plist(tree, path):
    """A property list as Apple's tools read it, which take a comment with "--" inside where Python's reader doesn't."""
    try:
        with open(os.path.join(tree, path), "rb") as f:
            return plistlib.loads(re.sub(rb"<!--.*?-->", b"", f.read(), flags=re.S))
    except FileNotFoundError:
        return None


def files(tree, *patterns):
    return sorted({os.path.relpath(p, tree) for pattern in patterns for p in glob.glob(os.path.join(tree, pattern), recursive=True)})


def live(text, device):
    """Swift as a Release build compiles it for one side: comments out, and the #if branches it surely leaves out (DEBUG, the
    other system, the simulator). A condition this doesn't know keeps both of its branches."""
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    known = {"DEBUG": False, "os(macOS)": not device, "os(iOS)": device, "targetEnvironment(simulator)": False}

    def judge(condition):
        condition = condition.split("//")[0].strip()
        no = condition.startswith("!")
        value = known.get(condition.lstrip("!").strip())
        return None if value is None else value != no
    out, stack = [], []       # each #if: [this branch's judgement, a branch before it surely compiled]
    for line in text.split("\n"):
        word = line.strip()
        if m := re.match(r"#if\s+(.*)", word):
            stack.append([judge(m.group(1)), False])
        elif stack and (m := re.match(r"#elseif\s+(.*)", word)):
            taken = stack[-1][1] or stack[-1][0] is True
            stack[-1] = [False if taken else judge(m.group(1)), taken]
        elif stack and word.startswith("#else"):
            before, taken = stack[-1]
            taken = taken or before is True
            stack[-1] = [False if taken else (True if before is False else None), taken]
        elif stack and word.startswith("#endif"):
            stack.pop()
        elif all(s[0] is not False for s in stack):
            out.append(re.sub(r"(?<![:\"])//.*", "", line))
    return "\n".join(out)


def configurations(tree):
    """The Xcode project's settings of each target's configurations that have a bundle ID: [{key: value}]."""
    project = read(tree, "iOSClient/Sill.xcodeproj/project.pbxproj") or ""
    made = []
    for block in re.findall(r"isa = XCBuildConfiguration;.*?buildSettings = \{(.*?)\n\t\t\t\};\s*name = (\w+);", project, re.S):
        settings = {k: v.strip('"') for k, v in re.findall(r"^\s*(\w+) = (.*?);$", block[0], re.M)}
        if "PRODUCT_BUNDLE_IDENTIFIER" in settings:
            made.append(dict(settings, name=block[1]))
    return made


def compiled_into(tree, target):
    """The app's own files the project compiles into another target too, by the target's Sources phase."""
    project = read(tree, "iOSClient/Sill.xcodeproj/project.pbxproj") or ""
    phases = re.search(r"/\* " + re.escape(target) + r" \*/ = \{\s*isa = PBXNativeTarget;.*?buildPhases = \((.*?)\);", project, re.S)
    phase = phases and re.search(r"(\w+) /\* Sources \*/", phases.group(1))
    if not phase or phase.group(1) + " /* Sources */ = {" not in project:
        return set()
    return set(re.findall(r"/\* (\S+\.swift) in Sources \*/", project[project.index(phase.group(1) + " /* Sources */ = {"):].split("};", 1)[0]))


def extensions(tree):
    return sorted(os.path.dirname(p) for p in files(tree, "iOSClient/*/Info.plist"))


# --- the rules

def versions(tree, wanted=None):
    found = []
    mac = (plist(tree, "Packaging/Info.plist") or {}).get("CFBundleShortVersionString")
    settings = configurations(tree)
    device = sorted({s.get("MARKETING_VERSION", "none") for s in settings})
    builds = sorted({s.get("CURRENT_PROJECT_VERSION", "none") for s in settings})
    if [mac] != device:
        found.append((BLOCKER, "the two apps' versions differ: Sill for Mac %s (Packaging/Info.plist), the iPhone and iPad app and its extensions %s (the Xcode project)" % (mac, " and ".join(device) or "none")))
    elif wanted and mac != wanted:
        found.append((BLOCKER, "both apps still say %s, not %s: change Packaging/Info.plist and all %d of the Xcode project's MARKETING_VERSION together; release.yml refuses the tag v%s until then" % (mac, wanted, len(settings), wanted)))
    else:
        found.append((OK, "both apps and every extension say %s" % mac))
    if len(builds) != 1:
        found.append((BLOCKER, "the Xcode project gives different build numbers (%s): App Store Connect refuses an extension whose build is not its app's" % ", ".join(builds)))
    card = re.search(r'whatsNewRelease = "([^"]*)"', read(tree, "iOSClient/TourPolicy.swift") or "")
    now = wanted or mac or ""
    if card and card.group(1) != ".".join(now.split(".")[:2]):
        found.append((BLOCKER, "the app's own What's New is still %s's: people would read \"What's New in Sill %s\" in %s (iOSClient/TourPolicy.swift, whatsNewRelease, whatsNewRows and version)" % (card.group(1), card.group(1), now)))
    return found


def bundles(tree):
    found, settings = [], configurations(tree)
    ids = sorted({s["PRODUCT_BUNDLE_IDENTIFIER"] for s in settings}, key=len)
    app = ids[0] if ids else ""
    for one in ids[1:]:
        if not one.startswith(app + "."):
            found.append((BLOCKER, "the extension %s is not named under the app's %s: App Store Connect refuses it" % (one, app)))
    for one in ids:
        if {s["name"] for s in settings if s["PRODUCT_BUNDLE_IDENTIFIER"] == one} != {"Debug", "Release"}:
            found.append((BLOCKER, "%s is not the bundle ID of both Debug and Release" % one))
    folders = extensions(tree)
    if len(folders) != len(ids) - 1:
        found.append((BLOCKER, "%d extension folders in iOSClient but %d extension bundle IDs in the project" % (len(folders), len(ids) - 1)))
    for folder in folders:
        if not ((plist(tree, folder + "/Info.plist") or {}).get("NSExtension") or {}).get("NSExtensionPointIdentifier"):
            found.append((BLOCKER, folder + "/Info.plist names no NSExtensionPointIdentifier"))
    mac = (plist(tree, "Packaging/Info.plist") or {}).get("CFBundleIdentifier", "")
    camera = plist(tree, "Packaging/CameraExtension-Info.plist")
    if camera:
        one = camera.get("CFBundleIdentifier", "")
        if not one.startswith(mac + "."):
            found.append((BLOCKER, "Sill Camera's %s is not named under Sill for Mac's %s: macOS won't install it" % (one, mac)))
        groups = (plist(tree, "Packaging/SillCameraExtension.entitlements") or {}).get("com.apple.security.application-groups", [])
        service = (camera.get("CMIOExtension") or {}).get("CMIOExtensionMachServiceName", "")
        if not any(service.startswith(g) for g in groups):
            found.append((BLOCKER, "Sill Camera's service %s doesn't start with its App Group: macOS won't start it" % service))
        ids.append(one)
    return found or [(OK, "as Apple needs them: " + ", ".join(ids + [mac]))]


def entitlements(tree):
    found, count = [], 0
    paths = ["iOSClient/Sill.entitlements"]
    for folder in extensions(tree):
        name = os.path.basename(folder)
        if name == "ShareExtension":
            name = "SillShareExtension"
        paths.append("%s/%s.entitlements" % (folder, name))
    for path in paths:
        held = plist(tree, path)
        count += 1
        if extensions(tree) and GROUP not in ((held or {}).get("com.apple.security.application-groups") or []):
            found.append((BLOCKER, "%s lacks the App Group %s" % (path, GROUP)))
    if extensions(tree):
        for s in configurations(tree):
            if not s.get("CODE_SIGN_ENTITLEMENTS"):
                found.append((BLOCKER, "%s, %s: the project names no CODE_SIGN_ENTITLEMENTS" % (s["PRODUCT_BUNDLE_IDENTIFIER"], s["name"])))
    for path in files(tree, "Packaging/*.entitlements") + ["iOSClient/Sill.entitlements"]:
        held = plist(tree, path) or {}
        if "Debug" not in path and (held.get("get-task-allow") or held.get("com.apple.security.get-task-allow")):
            found.append((BLOCKER, path + " has get-task-allow: Apple refuses it"))
    camera = plist(tree, "Packaging/SillCameraExtension.entitlements")
    if camera is not None and camera.get("com.apple.security.app-sandbox") is not True:
        found.append((BLOCKER, "Sill Camera is not sandboxed: macOS doesn't load it"))
    options = plist(tree, "Packaging/ExportOptions-appstore.plist") or {}
    if options.get("destination", "export") != "export":
        found.append((BLOCKER, "Packaging/ExportOptions-appstore.plist uploads by itself: its destination must be export"))
    return found or [(OK, "%d of the devices' apps with the App Group, none lets a debugger in, Sill Camera sandboxed" % count)]


def usage(tree):
    """Each app's reasons for what it asks iOS and macOS for: there, needed, and in every language."""
    found, sentences = [], []
    make_app = read(tree, "Scripts/make-app.sh") or ""
    later = dict(re.findall(r'-c "Add :(NS\w+UsageDescription) string ([^"]*)"', make_app))      # written as the app is made
    sides = [
        ("the iPhone and iPad app", "iOSClient/Info.plist", {}, "iOSClient/InfoPlist.xcstrings", True,
         files(tree, "iOSClient/*.swift", "Sources/StreamProtocol/**/*.swift", "Sources/SillAudio/**/*.swift")),
        ("Sill for Mac", "Packaging/Info.plist", later, "Packaging/InfoPlist.xcstrings", False,
         files(tree, "Sources/SillHost/**/*.swift", "Sources/SillMenuBar/**/*.swift", "Sources/StreamProtocol/**/*.swift")),
        ("Sill Camera", "Packaging/CameraExtension-Info.plist", {}, "Packaging/CameraExtension-InfoPlist.xcstrings", False, []),
    ]
    spoken = bool(files(tree, "*/Localizable.xcstrings"))
    for app, path, more, table, device, sources in sides:
        said = plist(tree, path)
        if said is None:
            continue
        said = {k: v for k, v in dict(said, **more).items() if k.endswith("UsageDescription")}
        code = "\n".join(live(read(tree, p), device) for p in sources)
        for key, pattern, what in USES:
            if key in IOS_ONLY and not device:
                continue
            used = re.search(pattern, code)
            if used and not (said.get(key) or "").strip():
                found.append((BLOCKER, "%s uses %s (%s) and %s has no %s: the system ends an app that asks without it" % (app, what, used.group(0), path, key)))
            elif sources and key in said and not used:
                found.append((WARNING, "%s says why it uses %s (%s), and no code here does" % (app, what, key)))
        words = json.loads(read(tree, table) or '{"strings": {}}')["strings"]
        if not spoken:
            continue
        for key, english in sorted(said.items()):
            sentences.append(key)
            have = words.get(key, {}).get("localizations", {})
            lacks = [l for l in LANGUAGES if not have.get(l, {}).get("stringUnit", {}).get("value", "").strip()]
            source = have.get("en", {}).get("stringUnit", {}).get("value", english)
            if lacks:
                found.append((WARNING, "%s's %s has no translation in %s (%s)" % (app, key, "any language" if lacks == LANGUAGES else ", ".join(lacks), table if key in words else "not in " + table)))
            elif source != english:
                found.append((WARNING, "%s's %s was translated from another English sentence than the app's" % (app, key)))
    if not spoken:
        found.append((WARNING, "neither app has any language but English in this tree (no Localizable.xcstrings)"))
    if not any(f[0] == BLOCKER for f in found):
        found.append((OK, "every permission the code asks for has its sentence" + (" (%d sentences looked at in %d languages)" % (len(sentences), len(LANGUAGES) + 1) if spoken else "")))
    return found


def words_left(tree):
    """The apps' own sentences a language still lacks, as Tests/checks/localization counts them (it names them: --missing de)."""
    found = []
    for path in sorted(files(tree, "Packaging/Localizable.xcstrings") + files(tree, "iOSClient/**/Localizable.xcstrings")):
        strings = json.loads(read(tree, path))["strings"]
        strings = {k: v for k, v in strings.items() if v.get("shouldTranslate") is not False and k != "SentenceGap" and re.search(r"[A-Za-z]{2}", re.sub(r"%(\d+\$)?(@|l*[du])", "", k))}
        lacks, drafts = {l: 0 for l in LANGUAGES}, {l: 0 for l in LANGUAGES}
        for entry in strings.values():
            for l in LANGUAGES:
                have = json.dumps(entry.get("localizations", {}).get(l, {}))
                lacks[l] += '"value"' not in have
                drafts[l] += '"needs_review"' in have
        if max(lacks.values()):
            found.append((WARNING, "%s: up to %d of %d sentences show the English (%s)" % (path, max(lacks.values()), len(strings), ", ".join("%s %d" % (l, n) for l, n in lacks.items() if n))))
        else:
            found.append((OK, "%s: all %d sentences in %d languages" % (path, len(strings), len(LANGUAGES) + 1)))
        if max(drafts.values()):
            found.append((WARNING, "%s: drafts nobody has read: %s" % (path, ", ".join("%s %d" % (l, n) for l, n in drafts.items() if n))))
    return found


def privacy(tree):
    """The privacy manifests against the code, and the privacy page against what the apps ask for."""
    found = []
    own = [("the iPhone and iPad app", "iOSClient/PrivacyInfo.xcprivacy",
            files(tree, "iOSClient/*.swift", "Sources/StreamProtocol/**/*.swift", "Sources/SillAudio/**/*.swift"))]
    for folder in extensions(tree):
        name = os.path.basename(folder)
        shared = ["iOSClient/" + n for n in compiled_into(tree, name) if os.path.exists(os.path.join(tree, "iOSClient", n))]
        own.append((name, folder + "/PrivacyInfo.xcprivacy", files(tree, folder + "/**/*.swift") + shared))
    for app, path, sources in own:
        manifest = plist(tree, path)
        if manifest is None:
            found.append((BLOCKER, "%s has no privacy manifest (%s): Apple refuses the upload" % (app, path)))
            continue
        declared = {t["NSPrivacyAccessedAPIType"].replace("NSPrivacyAccessedAPICategory", ""): t.get("NSPrivacyAccessedAPITypeReasons") for t in manifest.get("NSPrivacyAccessedAPITypes", [])}
        used = {}
        for p in sources:
            code = live(read(tree, p), True)
            for category, pattern in REASONS:
                if m := re.search(pattern, code):
                    used.setdefault(category, "%s in %s" % (m.group(0).strip("("), p))
        for category in sorted(set(used) - set(declared)):
            found.append((BLOCKER, "%s uses %s (%s), which its privacy manifest doesn't declare: Apple refuses the upload (ITMS-91053)" % (app, category, used[category])))
        for category in sorted(set(declared) - set(used)):
            found.append((WARNING, "%s's privacy manifest declares %s, and no code here uses it" % (app, category)))
        for category in sorted(c for c, reasons in declared.items() if not reasons):
            found.append((BLOCKER, "%s's privacy manifest gives no reason for %s" % (app, category)))
        if manifest.get("NSPrivacyTracking") is not False or manifest.get("NSPrivacyCollectedDataTypes"):
            found.append((BLOCKER, "%s's privacy manifest says it tracks or collects: the App Store's answers say Data Not Collected" % app))
        if not found:
            found.append((OK, "the privacy manifests declare what the code uses: " + (", ".join(sorted(used)) or "nothing")))
    # The page App Review opens. A sentence of the app's that the page contradicts or leaves out is the reviewer's first question.
    page = re.sub(r"<!--.*?-->|<[^>]+>", " ", read(tree, "site/privacy.html") or "", flags=re.S)
    said = plist(tree, "iOSClient/Info.plist") or {}
    for key, word, what in [("NSMicrophoneUsageDescription", r"microphone", "the microphone"), ("NSFaceIDUsageDescription", r"Face ID", "Face ID"),
                            ("NSCameraUsageDescription", r"camera", "the camera"), ("NSPhotoLibraryAddUsageDescription", r"photo", "photos")]:
        if key in said and not re.search(word, page, re.I):
            found.append((BLOCKER, "the privacy page (site/privacy.html) says nothing of %s, which the app asks for: App Review opens that page" % what))
    if re.search(r"Share Camera", said.get("NSCameraUsageDescription", "")) and re.search(r"only to scan", page):
        found.append((BLOCKER, "the privacy page (site/privacy.html) says the camera is \"only to scan the pairing code\", and Share Camera sends its picture to the Mac"))
    return found


def blocks(text, heading):
    """The fenced blocks under a heading of the metadata file, each with the words before it: [(words, block)]."""
    lines, inside, fence, made, words, block = text.split("\n"), False, False, [], [], []
    level = len(heading.split()[0])
    for line in lines:
        if inside and fence:
            if line.startswith("```"):
                made.append(("\n".join(words), "\n".join(block)))
                fence, words, block = False, [], []
            else:
                block.append(line)
        elif line.startswith(heading):
            inside = True
        elif inside and re.match(r"#{1,%d} " % level, line):
            break
        elif inside and line.startswith("```"):
            fence = True
        elif inside:
            words.append(line)
    return made


def pasted(name, made, version):
    """The block this release pastes under a heading, and whether its words say it is this version's. A heading's first block
    is the one, and pieces of it may follow; What's New keeps a block a version, the newest last, each after a paragraph that
    begins "The next version's" or "0.7.0's". A block for a build without Remote Access ("Local-only build") is never it."""
    kept = [(w, b) for w, b in made if not re.search(r"Local-only build[^.]*:\s*$", w.strip())]
    if not kept:
        return None, False
    if name != "What's New":
        return kept[0][1], True
    for w, b in kept:
        if re.search(r"^The next version[’']s", w, re.M) or (version and re.search(r"^%s[’']s" % re.escape(version), w, re.M)):
            return b, True
    return kept[-1][1], False


def store(tree, version=None, texts=None):
    text = read("", texts) if texts else read(tree, "docs/app-store-metadata.md")
    where = texts or "docs/app-store-metadata.md"
    if text is None:
        return [(BLOCKER, "no App Store texts: %s is missing" % where)]
    found, sizes = [], []
    for name, heading, limit, unit in FIELDS:
        block, own = pasted(name, blocks(text, heading), version)
        if block is None:
            found.append((BLOCKER, "%s has no text for %s" % (where, name)))
            continue
        size = len(block) if unit == "characters" else len(block.encode())
        sizes.append("%s %d of %d" % (name, size, limit))
        if size > limit:
            found.append((BLOCKER, "%s is %d %s, %d over the App Store's %d" % (name, size, unit, size - limit, limit)))
        if version and not own:
            found.append((BLOCKER, "no What's New for %s: the newest in %s is an earlier version's, and the App Store asks for one" % (version, where)))
        # Versions of Sill, not iOS 26, macOS 14 or TLS 1.3.
        numbers = [m.group(2) for m in re.finditer(r"(\w+ )?(?<![\d.])(\d+\.\d+(?:\.\d+)?)(?![\d.]*\d)", block) if (m.group(1) or "").strip() not in ("iOS", "iPadOS", "macOS", "TLS", "License", "Apache", "USB")]
        if numbers and name == "Review notes":
            old = sorted({n for n in numbers if version and not (version + ".").startswith(n + ".")})
            if old:
                found.append((BLOCKER, "the review notes are an earlier version's: they name %s" % ", ".join(old)))
        elif numbers:
            found.append((WARNING, "%s says a version number (%s), which goes out of date and which nothing a person reads should have" % (name, ", ".join(sorted(set(numbers))))))
        if holes := sorted(set(re.findall(r"\{\{?[^}\n]{1,60}\}?\}|\w*PLACEHOLDER\w*|‹[^›\n]*›(?=[^\w]*$)", block))):
            found.append((WARNING, "%s still has to be filled in: %s" % (name, ", ".join(holes))))
        if re.search(r"\bmovies?\b", block, re.I):
            found.append((WARNING, "%s says \"movie\": a recording is a video" % name))
        if name == "Keywords" and (" " in block or any(len(w) < 3 for w in block.split(",")) or len(set(block.split(","))) != len(block.split(","))):
            found.append((WARNING, "Keywords: a space, a repeat or a word under three letters wastes room"))
        if name == "Review notes" and not block.isascii():
            found.append((WARNING, "the review notes are not plain ASCII: a character can count as three"))
    found.append((OK, "lengths: " + "; ".join(sizes)))
    if files(tree, "iOSClient/Localizable.xcstrings"):
        found.append((WARNING, "the app speaks %d languages and its App Store texts are English alone" % (len(LANGUAGES) + 1)))
    return found


def picture(path):
    """A JPEG's or PNG's (width, height, has alpha), read from its own header."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return int.from_bytes(data[16:20], "big"), int.from_bytes(data[20:24], "big"), data[25] in (4, 6) or b"tRNS" in data[:4096]
    at = 2
    while data[:2] == b"\xff\xd8" and at + 9 < len(data) and data[at] == 0xFF:
        if data[at + 1] in range(0xC0, 0xD0) and data[at + 1] not in (0xC4, 0xC8, 0xCC):
            return int.from_bytes(data[at + 7:at + 9], "big"), int.from_bytes(data[at + 5:at + 7], "big"), False
        at += 2 + int.from_bytes(data[at + 2:at + 4], "big")
    return 0, 0, False


def screenshots(folder, today=None):
    where = "design/screenshots" if folder.endswith("design/screenshots") else folder
    today = today or datetime.date.today()
    paths = sorted(p for p in glob.glob(os.path.join(folder, "**/*"), recursive=True) if p.lower().endswith((".jpg", ".jpeg", ".png")))
    sizes, found = {p: picture(p) for p in paths}, []
    other = set(paths)
    for name, (accepted, needed) in SHOTS.items():
        mine = [p for p, (w, h, _) in sizes.items() if (min(w, h), max(w, h)) in accepted]
        other -= set(mine)
        clear = [os.path.basename(p) for p in mine if sizes[p][2]]
        if clear:
            found.append((WARNING, "%s: %d of %d screenshots have an alpha channel, which the App Store refuses (%s): save them as JPEG" % (name, len(clear), len(mine), clear[0])))
        if len(mine) > 10:
            found.append((WARNING, "%s: %d screenshots, and the App Store takes 10" % (name, len(mine))))
        if mine:
            found.append((OK, "%s: %d screenshots of a size the App Store takes" % (name, len(mine))))
        elif needed and today < needed:
            found.append((WARNING, "%s: no screenshot of its size. Not asked for until %s" % (name, needed.strftime("%B %Y"))))
        else:
            found.append((BLOCKER if needed else WARNING, "%s: no screenshot of a size the App Store takes in %s%s" % (name, where, "" if needed else " (App Store Connect copies the last version's into a new one, so this stops only new ones)")))
    if other:
        found.append((WARNING, "%d pictures there have a size the App Store refuses for these sets, such as %s (%d x %d)" % ((len(other), os.path.basename(sorted(other)[0])) + sizes[sorted(other)[0]][:2])))
    return found


def run(*command, **more):
    return subprocess.run(command, capture_output=True, **more)


def this_mac(tree, today=None):
    """What there is here to sign a release with. Certificates and profiles only, which are public: no key is read."""
    today, found = today or datetime.date.today(), []
    ends = []
    pem = run("security", "find-certificate", "-a", "-c", "Developer ID Application", "-p", text=True).stdout
    for one in re.findall(r"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", pem, re.S):
        line = run("openssl", "x509", "-noout", "-enddate", input=one, text=True).stdout.strip()
        ends.append(datetime.datetime.strptime(line.split("=", 1)[1], "%b %d %H:%M:%S %Y %Z").date())
    if not ends or max(ends) <= today:
        found.append((BLOCKER, "no Developer ID certificate that is still good on this Mac: no Sill for Mac can be signed here"))
    else:
        days = (max(ends) - today).days
        found.append((WARNING if days < 60 else OK, "the Developer ID certificate ends %s, in %d days%s" % (max(ends), days, ": after it no release, nightly or fix can be signed until it is renewed" if days < 60 else "")))
    # Sourced, release.sh only defines its functions, as long as $0 is not itself: it is "rehearsal" here.
    asks = run("bash", "-c", 'source "$1" && cd "$2" && SILL_CAMERA_EXTENSION=1 parts_preflight_problems', "rehearsal", os.path.join(os.path.abspath(tree), "Scripts/release.sh"), os.path.abspath(tree), text=True)
    for line in filter(None, asks.stdout.split("\n")):
        found.append((WARNING, "a release made on this Mac (GitHub has a profile of its own): " + line))
    if asks.returncode:
        found.append((WARNING, "Scripts/release.sh couldn't be asked about its provisioning profile: " + asks.stderr.strip()[-200:]))
    elif not asks.stdout.strip():
        found.append((OK, "the Developer ID profile here grants Sill Camera and the game controllers"))
    groups = {}
    for path in glob.glob(os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles/*.mobileprovision")):
        try:
            held = plistlib.loads(run("security", "cms", "-D", "-i", path).stdout)
        except Exception:
            continue
        one = held.get("Entitlements", {})
        if held["ExpirationDate"].date() > today:
            groups.setdefault(one.get("application-identifier", "").split(".", 1)[-1], []).append(GROUP in (one.get("com.apple.security.application-groups") or []))
    for one in sorted({s["PRODUCT_BUNDLE_IDENTIFIER"] for s in configurations(tree)}) if extensions(tree) else []:
        if any(groups.get(one, [])):
            found.append((OK, "Apple knows %s with the App Group: a profile here says so" % one))
        else:
            found.append((WARNING, "no profile here shows that Apple knows %s with the App Group %s (docs/release-checklist.md, The widgets' App Group)" % (one, GROUP)))
    return found


AREAS = ["Versions", "Bundle IDs", "Entitlements", "Permission sentences", "Languages", "Privacy", "App Store texts", "Screenshots", "This Mac", "Checks", "Builds"]


def report(findings, title):
    out = [title]
    for level, heading in [(BLOCKER, "BLOCKERS"), (WARNING, "WARNINGS"), (OK, "IN ORDER")]:
        mine = [(a, w) for a, l, w in findings if l == level]
        out.append("\n%s: %d" % (heading, len(mine)))
        out += ["  %d. %s: %s" % (n, a, w) for n, (a, w) in enumerate(sorted(mine, key=lambda f: AREAS.index(f[0]) if f[0] in AREAS else 99), 1)]
    out.append("\nNot looked at: App Store Connect itself (agreements, age rating, trader status), whether the published site is site/, GitHub's secrets,\nand how anything looks or works on a device.")
    return "\n".join(out)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("tree")
    for name in ("version", "texts", "shots", "found", "title"):
        p.add_argument("--" + name)
    p.add_argument("--mac", action="store_true")
    a = p.parse_args()
    if not os.path.exists(os.path.join(a.tree, "iOSClient/Sill.xcodeproj/project.pbxproj")):
        sys.exit("error: %s is no Sill repository" % a.tree)
    rules = [("Versions", versions(a.tree, a.version)), ("Bundle IDs", bundles(a.tree)), ("Entitlements", entitlements(a.tree)),
             ("Permission sentences", usage(a.tree)), ("Languages", words_left(a.tree)), ("Privacy", privacy(a.tree)),
             ("App Store texts", store(a.tree, a.version, a.texts)), ("Screenshots", screenshots(a.shots or os.path.join(a.tree, "design/screenshots")))]
    if a.mac:
        rules.append(("This Mac", this_mac(a.tree)))
    findings = [(area, level, words) for area, found in rules for level, words in found]
    for line in filter(None, (read("", a.found) or "").split("\n")) if a.found else []:
        level, area, words = line.split("\t", 2)
        findings.append((area, level, words))
    print(report(findings, a.title or "Release rehearsal of " + a.tree))
    sys.exit(1 if any(f[1] == BLOCKER for f in findings) else 0)


if __name__ == "__main__":
    main()
