"""Mutants of the app icon choice: one-line changes of AppIconChoice.swift (iOSClient), each compiled with the
check (main.swift), and changes of the wiring the check reads (the project's icon settings, the documents, the
previews, Sill for Mac's icon) made in a copy of those files, which the unchanged check is pointed at. Every one
must make the check fail. usage: mutants.py"""
import os, shutil, subprocess, sys, tempfile
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "app-icon")
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(ROOT, "iOSClient/AppIconChoice.swift")
orig = open(SRC).read()

NIL_AUTHORS = ("        case .original, .ipadDesktop, .laptopFold, .glassPhone, .retroBlue, .retroSunshine, .houseplant,\n"
               "             .pointAndTouch: return nil")
SOURCE = [
    # The choices.
    ("C1 a new install shows the community's", "static let standard = AppIconChoice.original", "static let standard = AppIconChoice.community"),
    ("C2 the community's first in Settings", "    case original\n    case community\n", "    case community\n    case original\n"),
    ("C3 the original's document under another name", 'case .original: return "AppIcon"', 'case .original: return "AppIconOriginal"'),
    ("C4 the community's name misspelt (setAlternateIconName would fail)", 'case .community: return "AppIconCommunity"', 'case .community: return "AppIconcommunity"'),
    ("C5 the original asked for by name, not as the primary", "var alternateIconName: String? { self == Self.standard ? nil : iconName }",
     "var alternateIconName: String? { iconName }"),
    ("C6 the alternates asked for as the primary", "var alternateIconName: String? { self == Self.standard ? nil : iconName }",
     "var alternateIconName: String? { self != Self.standard ? nil : iconName }"),
    ("C7 the previews under another name", 'var previewImageName: String { iconName + "Preview" }', 'var previewImageName: String { "Preview" + iconName }'),
    ("C8 one id for every choice", "    var id: String { rawValue }\n\n    /// What a new install shows", '    var id: String { "icon" }\n\n    /// What a new install shows'),
    ("C9 the windowsill's name misspelt (setAlternateIconName would fail)", 'case .windowsill: return "AppIconWindowsill"',
     'case .windowsill: return "AppIconWindowSill"'),
    ("C10 the windowsill before grub-basket's second in Settings", "    case community2\n    case windowsill\n", "    case windowsill\n    case community2\n"),
    ("C11 grub-basket's second under the first's name", 'case .community2: return "AppIconCommunity2"', 'case .community2: return "AppIconCommunity"'),
    ("C12 Sill Blue's name misspelt", 'case .retroBlue: return "AppIconRetroBlue"', 'case .retroBlue: return "AppIconRetroblue"'),
    ("C13 Houseplant among the Retro icons in the project's order", "    case retroSunshine\n    case houseplant\n", "    case houseplant\n    case retroSunshine\n"),
    ("C14 Houseplant's name iPad Desktop's but for its case (one folder on a Mac's disk)", 'case .houseplant: return "AppIconHouseplant"',
     'case .houseplant: return "AppIconipaddesktop"'),
    # The categories.
    ("K1 Devices before Community", "        case community\n        case devices\n", "        case devices\n        case community\n"),
    ("K2 the original filed under Community", "case .original: return .sill", "case .original: return .community"),
    ("K3 the windowsill filed under Playful", "case .community, .community2, .windowsill: return .community",
     "case .community, .community2: return .community\n        case .windowsill: return .playful"),
    ("K4 Retro called Classic", 'case .retro: return String(localized: "Retro")', 'case .retro: return String(localized: "Classic")'),
    ("K5 a category's icons the wrong way round", "var choices: [AppIconChoice] { AppIconChoice.allCases.filter { $0.category == self } }",
     "var choices: [AppIconChoice] { AppIconChoice.allCases.filter { $0.category == self }.reversed() }"),
    ("K6 every icon in every category", "var choices: [AppIconChoice] { AppIconChoice.allCases.filter { $0.category == self } }",
     "var choices: [AppIconChoice] { AppIconChoice.allCases }"),
    ("K7 Playful's icons filed under Devices (Playful empty)", "case .houseplant, .pointAndTouch: return .playful",
     "case .houseplant, .pointAndTouch: return .devices"),
    ("K8 one id for every category", "        var id: String { rawValue }", '        var id: String { "category" }'),
    ("K9 Community called Contributors", 'case .community: return String(localized: "Community")', 'case .community: return String(localized: "Contributors")'),
    # The words.
    ("W1 grub-basket's designs without their author", 'case .community, .community2: return "grub-basket"', "case .community, .community2: return nil"),
    ("W2 the author's login misspelt", 'case .community, .community2: return "grub-basket"', 'case .community, .community2: return "grubbasket"'),
    ("W3 the credit with an at sign", 'var credit: String? { author.map { String(localized: "by \\($0)") } }', 'var credit: String? { author.map { String(localized: "by @\\($0)") } }'),
    ("W4 the original called Default", 'case .original: return String(localized: "Original")', 'case .original: return String(localized: "Default")'),
    ("W5 the first community icon called Community, its category's word", 'case .community: return String(localized: "Lifted")', 'case .community: return String(localized: "Community")'),
    ("W6 VoiceOver without the credit", '        author.map { String(localized: "\\(title) icon, by \\($0)") } ?? String(localized: "\\(title) icon")\n', '        String(localized: "\\(title) icon")\n'),
    ("W7 VoiceOver without \"icon\"", '        author.map { String(localized: "\\(title) icon, by \\($0)") } ?? String(localized: "\\(title) icon")\n', '        author.map { String(localized: "\\(title), by \\($0)") } ?? title\n'),
    ("W8 the group called App Icons", 'static let title = String(localized: "App Icon")', 'static let title = String(localized: "App Icons")'),
    ("W9 the footnote without the device's word", "this \\(device)’s Home Screen", "this device’s Home Screen"),
    ("W10 the footnote without the way back",
     " You can switch back to \\(AppIconChoice.standard.title) here whenever you’re connected to a Mac.", ""),
    ("W11 the hints the wrong way round", 'selected ? String(localized: "Sill’s icon now.") : String(localized: "Changes Sill’s icon on the Home Screen to this one.")', 'selected ? String(localized: "Changes Sill’s icon on the Home Screen to this one.") : String(localized: "Sill’s icon now.")'),
    ("W12 the refusal silent", 'static let failed = String(localized: "Sill’s icon didn’t change. Try again in a moment.")', 'static let failed = ""'),
    ("W13 a straight apostrophe in the footnote", "this \\(device)’s Home Screen", "this \\(device)'s Home Screen"),
    ("W14 the footnote promising the way back always (Settings is only a session's)",
     " You can switch back to \\(AppIconChoice.standard.title) here whenever you’re connected to a Mac.",
     " \\(AppIconChoice.standard.title) is always here to switch back to."),
    ("W15 the footnote's way back without its Mac", "here whenever you’re connected to a Mac.", "here."),
    ("W16 the windowsill's author left out", 'case .windowsill: return "joannou"', "case .windowsill: return nil"),
    ("W17 the windowsill called Cat", 'case .windowsill: return String(localized: "Windowsill")', 'case .windowsill: return String(localized: "Cat")'),
    ("W18 one of Sill's own credited to someone", NIL_AUTHORS,
     NIL_AUTHORS.replace(" .houseplant,", "") + '\n        case .houseplant: return "noah"'),
    ("W19 Sunshine called Retro, its category's word", 'case .retroSunshine: return String(localized: "Sunshine")', 'case .retroSunshine: return String(localized: "Retro")'),
    ("W20 Mac in Hand called Lifted too", 'case .community2: return String(localized: "Mac in Hand")', 'case .community2: return String(localized: "Lifted")'),
    # Which icon shows.
    ("S1 no name reads as the community's", "guard let name else { return standard }", "guard let name else { return .community }"),
    ("S2 an unknown name reads as the community's", "return allCases.first { $0.alternateIconName == name } ?? standard",
     "return allCases.first { $0.alternateIconName == name } ?? .community"),
    ("S3 a name matched without its case", "return allCases.first { $0.alternateIconName == name } ?? standard",
     "return allCases.first { $0.alternateIconName?.lowercased() == name.lowercased() } ?? standard"),
    ("S4 a name matched by its start (AppIconCommunity2 read as AppIconCommunity)", "return allCases.first { $0.alternateIconName == name } ?? standard",
     "return allCases.first { $0.alternateIconName.map { name.hasPrefix($0) } ?? false } ?? standard"),
    ("S5 a name matched with its white space trimmed", "return allCases.first { $0.alternateIconName == name } ?? standard",
     "return allCases.first { $0.alternateIconName == name.trimmingCharacters(in: .whitespacesAndNewlines) } ?? standard"),
    # What a tap asks.
    ("R1 judged against the choice it reads as (Original never clears an unknown name)",
     "choice.alternateIconName == name ? .none : .set(choice.alternateIconName)",
     "choice == current(alternateIconName: name) ? .none : .set(choice.alternateIconName)"),
    ("R2 always asks (an alert for the icon already set)", "choice.alternateIconName == name ? .none : .set(choice.alternateIconName)",
     ".set(choice.alternateIconName)"),
    ("R3 asks for the name already set", "choice.alternateIconName == name ? .none : .set(choice.alternateIconName)",
     "choice.alternateIconName == name ? .none : .set(name)"),
    ("R4 never asks", "choice.alternateIconName == name ? .none : .set(choice.alternateIconName)", ".none"),
    # Whether the group shows.
    ("O1 shown where iOS cannot change the icon", "supportsAlternateIcons && allCases.count > 1", "allCases.count > 1"),
    ("O2 never shown", "supportsAlternateIcons && allCases.count > 1", "supportsAlternateIcons && allCases.count > allCases.count"),
]

PBX = "iOSClient/Sill.xcodeproj/project.pbxproj"
ALTS = ('ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = "AppIconCommunity AppIconCommunity2 AppIconWindowsill AppIconIPadDesktop '
        'AppIconLaptopFold AppIconGlassPhone AppIconRetroBlue AppIconRetroSunshine AppIconHouseplant AppIconPointAndTouch";')
XC = "iOSClient/Assets.xcassets"
# Changes of the wiring: (name, file, old, new, found) for a text change, `old` found that many times in the file and
# the first replaced (every one when found is negative: -n for n found); (name, path, None, None, 0) removes the
# file or folder; (name, path, "", text, None) writes a new file; (name, path, offset, value, "byte") sets one byte.
WIRING = [
    ("P1 the first configuration without the alternates", PBX, "\t\t\t\t" + ALTS + "\n", "", 2),
    ("P2 neither configuration with the alternates", PBX, "\t\t\t\t" + ALTS + "\n", "", -2),
    ("P3 an alternate the choices do not have", PBX, ALTS, ALTS.replace('Touch";', 'Touch AppIconPride";'), 2),
    ("P4 every icon set included instead", PBX, "\t\t\t\t" + ALTS + "\n", "\t\t\t\tASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS = YES;\n", -2),
    ("P5 another primary icon", PBX, "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;", "ASSETCATALOG_COMPILER_APPICON_NAME = AppIconCommunity;", 2),
    ("P6 the community's document not a resource", PBX, "\t\t\t\tA1000001000000000000A1C1 /* AppIconCommunity.icon in Resources */,\n", "", 1),
    ("P7 the original's document a plain folder", PBX, "lastKnownFileType = folder.iconcomposer.icon; name = AppIcon.icon;",
     "lastKnownFileType = folder; name = AppIcon.icon;", 1),
    ("P8 the community's document at another path", PBX, "path = ../Packaging/AppIconCommunity.icon;", "path = ../design/AppIconCommunity.icon;", 1),
    ("P9 the windowsill left out of the alternates", PBX, ALTS, ALTS.replace(" AppIconWindowsill", ""), -2),
    ("P10 the windowsill's document not a resource", PBX, "\t\t\t\tA1000001000000000000A1C4 /* AppIconWindowsill.icon in Resources */,\n", "", 1),
    ("P11 grub-basket's second design not a resource", PBX, "\t\t\t\tA1000001000000000000A1C5 /* AppIconCommunity2.icon in Resources */,\n", "", 1),
    ("P12 the Retro icons before the Devices in the project", PBX, ALTS,
     ALTS.replace("AppIconIPadDesktop AppIconLaptopFold AppIconGlassPhone AppIconRetroBlue AppIconRetroSunshine",
                  "AppIconRetroBlue AppIconRetroSunshine AppIconIPadDesktop AppIconLaptopFold AppIconGlassPhone"), -2),
    ("P13 Houseplant's document not in the project", PBX,
     "\t\tA1000001000000000000F1CB /* AppIconHouseplant.icon */ = {isa = PBXFileReference; lastKnownFileType = folder.iconcomposer.icon; "
     "name = AppIconHouseplant.icon; path = ../Packaging/AppIconHouseplant.icon; sourceTree = SOURCE_ROOT; };\n", "", 1),
    ("D1 a layer of the original missing", "Packaging/AppIcon.icon/Assets/ipad.svg", None, None, 0),
    ("D2 a layer of the community's missing", "Packaging/AppIconCommunity.icon/Assets/island.svg", None, None, 0),
    ("D3 the community's document without its icon.json", "Packaging/AppIconCommunity.icon/icon.json", None, None, 0),
    ("D4 the original's icon.json not JSON", "Packaging/AppIcon.icon/icon.json", '"groups" : [', '"groups" : [[', 1),
    ("D5 a layer naming no picture", "Packaging/AppIcon.icon/icon.json", '"image-name" : "window.svg",\n', "", 1),
    ("D6 a layer of the windowsill's missing", "Packaging/AppIconWindowsill.icon/Assets/sill.svg", None, None, 0),
    ("D7 a layer of Sunshine's missing", "Packaging/AppIconRetroSunshine.icon/Assets/cabinet.svg", None, None, 0),
    ("D8 a document no choice names, left in Packaging", "Packaging/AppIconRetroHomage.icon/icon.json", "", '{"groups":[]}', None),
    ("D9 grub-basket's second design's document missing", "Packaging/AppIconCommunity2.icon", None, None, 0),
    ("A1 the old icon set back beside the document", XC + "/AppIcon.appiconset/Contents.json", "", '{"images":[]}', None),
    ("A2 the community's preview missing", XC + "/AppIconCommunityPreview.imageset", None, None, 0),
    ("A3 the original's preview naming a picture that is not there", XC + "/AppIconPreview.imageset/Contents.json",
     '"filename" : "AppIconPreview.png"', '"filename" : "AppIconPreview@3x.png"', 1),
    ("A4 the windowsill's preview missing", XC + "/AppIconWindowsillPreview.imageset", None, None, 0),
    ("A5 Glass Phone's preview missing", XC + "/AppIconGlassPhonePreview.imageset", None, None, 0),
    ("A6 a preview at 16 bits a channel (twice the bytes)", XC + "/AppIconPreview.imageset/AppIconPreview.png", 24, 16, "byte"),
    ("A7 a preview 1056 pixels wide", XC + "/AppIconHouseplantPreview.imageset/AppIconHouseplantPreview.png", 18, 4, "byte"),
    ("A8 a preview of an icon no choice names", XC + "/AppIconRetroHomagePreview.imageset/Contents.json", "", '{"images":[]}', None),
    ("M1 Sill for Mac's icon another", "Packaging/Info.plist", "<key>CFBundleIconName</key>\n\t<string>AppIcon</string>",
     "<key>CFBundleIconName</key>\n\t<string>AppIconCommunity</string>", 1),
    ("M2 make-app.sh compiling the community's for Sill for Mac", "Scripts/make-app.sh", 'doc="$PWD/Packaging/AppIcon.icon"',
     'doc="$PWD/Packaging/AppIconCommunity.icon"', 1),
]
# What the check reads, copied for the wiring's mutants: the project, every document in Packaging, the asset
# catalog, Sill for Mac's Info.plist and make-app.sh.
READS = ([PBX] + sorted("Packaging/" + d for d in os.listdir(os.path.join(ROOT, "Packaging")) if d.endswith(".icon"))
         + [XC, "Packaging/Info.plist", "Scripts/make-app.sh"])

caught = 0
total = len(SOURCE) + len(WIRING)
exe = os.path.join(OUT, "check")
c = subprocess.run(["swiftc", "-O", SRC, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)
if c.returncode != 0:
    print(f"the check does not compile: {c.stderr.strip()[:300]}"); sys.exit(1)
base = subprocess.run([exe, ROOT], capture_output=True, text=True, timeout=120)
if base.returncode != 0:
    print("the check fails without a mutant: " + next((l for l in base.stdout.splitlines() if l.startswith("FAIL")), "?")); sys.exit(1)

def judge(name, r):
    global caught
    failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    if r.returncode != 0:
        caught += 1
        print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
    else:
        print(f"{name}: SURVIVED")

for name, old, new in SOURCE:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    src = os.path.join(OUT, "AppIconChoice.swift")
    open(src, "w").write(orig.replace(old, new, 1))
    mexe = os.path.join(OUT, "mutant")
    if os.path.exists(mexe): os.remove(mexe)
    c = subprocess.run(["swiftc", "-O", src, os.path.join(SP, "main.swift"), "-o", mexe], capture_output=True, text=True)
    if c.returncode != 0:
        print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0] if c.stderr.strip() else ''}"); continue
    judge(name, subprocess.run([mexe, ROOT], capture_output=True, text=True, timeout=120))

for name, rel, old, new, count in WIRING:
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        for item in READS:
            src, dst = os.path.join(ROOT, item), os.path.join(tmp, item)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            (shutil.copytree if os.path.isdir(src) else shutil.copy2)(src, dst)
        target = os.path.join(tmp, rel)
        if count == "byte":        # one byte of a binary file
            if not os.path.exists(target):
                print(f"{name}: NOT APPLIED ({rel} is not there)"); continue
            data = bytearray(open(target, "rb").read())
            data[old] = new
            open(target, "wb").write(bytes(data))
        elif old is None:
            if not os.path.exists(target):
                print(f"{name}: NOT APPLIED ({rel} is not there)"); continue
            (shutil.rmtree if os.path.isdir(target) else os.remove)(target)
        elif count is None:        # a new file
            os.makedirs(os.path.dirname(target), exist_ok=True)
            open(target, "w").write(new)
        else:
            text = open(target).read()
            if text.count(old) != abs(count):
                print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times in {rel}, wanted {abs(count)})"); continue
            open(target, "w").write(text.replace(old, new) if count < 0 else text.replace(old, new, 1))
        judge(name, subprocess.run([exe, tmp], capture_output=True, text=True, timeout=120))

print(f"{caught} of {total} mutants caught")
sys.exit(0 if caught == total else 1)
