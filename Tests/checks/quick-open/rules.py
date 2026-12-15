"""The widgets' extension can read no Keychain item of the app's, and knows the saved Macs by ID and name alone.
usage: rules.py <repository root>

- iOSClient/SillWidgets/SillWidgets.entitlements: only the App Group (QuickOpen.appGroup), no keychain-access-groups.
  On iOS an extension's Keychain groups are its own app ID, its keychain-access-groups and its App Groups: the app's
  pairing key is in the app's own app ID's group (DeviceIdentity sets no kSecAttrAccessGroup), out of its reach.
- iOSClient/Sill.entitlements: the same App Group and no keychain-access-groups, so the app's default Keychain group
  stays its app ID and the pairing key never lands in a group the extension shares.
- iOSClient/DeviceIdentity.swift names no kSecAttrAccessGroup.
- The project: the SillWidgets target compiles QuickOpen.swift and the files in iOSClient/SillWidgets, nothing
  else of the app's, and every Swift file there; each target signs with its own entitlements file.
- The extension's sources (QuickOpen.swift and SillWidgets/*.swift, comments aside) name no Keychain call, no
  pairing record, no pin or address, no network and not StreamProtocol.
- The privacy manifests: the extension's declares UserDefaults for an App Group (1C8F.1), and so does the app's."""
import glob, os, plistlib, re, sys

root = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
ios = os.path.join(root, "iOSClient")
passes = fails = 0

def check(name, ok, detail=""):
    global passes, fails
    if ok:
        passes += 1; print(f"ok   {name}")
    else:
        fails += 1; print(f"FAIL {name}{': ' + detail if detail else ''}")

def plist(path):
    try:
        with open(path, "rb") as f: return plistlib.load(f)
    except Exception as e:
        return {"__error__": str(e)}

def code(path):
    """A Swift file without its comments (// to the line's end, /* */) and string contents kept."""
    text = open(path).read()
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return "\n".join(re.sub(r"//.*$", "", line) for line in text.splitlines())

quick = open(os.path.join(ios, "QuickOpen.swift")).read()
m = re.search(r'static let appGroup = "([^"]+)"', quick)
group = m.group(1) if m else None
check("QuickOpen names its App Group", group == "group.me.saffer.sill", str(group))

GROUPS, KEYCHAIN = "com.apple.security.application-groups", "keychain-access-groups"
widget = plist(os.path.join(ios, "SillWidgets", "SillWidgets.entitlements"))
check("the extension's entitlements: the App Group alone", set(widget.keys()) == {GROUPS} and widget.get(GROUPS) == [group], str(widget))
check("the extension has no Keychain group", KEYCHAIN not in widget)
app = plist(os.path.join(ios, "Sill.entitlements"))
check("the app's entitlements: the same App Group", app.get(GROUPS) == [group], str(app))
check("the app has no keychain-access-groups (its default Keychain group stays its app ID)", KEYCHAIN not in app)
check("the app's entitlements give nothing else", set(app.keys()) == {GROUPS}, str(sorted(app.keys())))

identity = code(os.path.join(ios, "DeviceIdentity.swift"))
check("the pairing key is kept in the app's default Keychain group", "kSecAttrAccessGroup" not in identity and "SecItem" in identity)

pbx = open(os.path.join(ios, "Sill.xcodeproj", "project.pbxproj")).read()
def obj(ident):
    """An object's body: a block over lines, or a one-line one (PBXBuildFile, PBXFileReference)."""
    m = re.search(r"\n\t\t" + ident + r" /\*[^*]*\*/ = \{\n(.*?)\n\t\t\};", pbx, flags=re.S)
    if m: return m.group(1)
    m = re.search(r"\n\t\t" + ident + r" /\*[^*]*\*/ = \{(isa = [^\n]*)\};", pbx)
    return m.group(1) if m else ""
t = re.search(r"\n\t\t(\w+) /\* SillWidgets \*/ = \{\n\t\t\tisa = PBXNativeTarget;", pbx)
target = obj(t.group(1)) if t else ""
check("the project has the SillWidgets target, an app extension", 'productType = "com.apple.product-type.app-extension";' in target)
phases = re.findall(r"(\w+) /\* Sources \*/", target)
sources = set()
for ph in phases:
    for bf in re.findall(r"\t(\w+) /\* [^*]+ in Sources \*/", obj(ph)):
        fr = re.search(r"fileRef = (\w+)", obj(bf))
        path = re.search(r"path = \"?([^\";]+)\"?;", obj(fr.group(1))) if fr else None
        sources.add(path.group(1) if path else "?")
wanted = {"QuickOpen.swift"} | {os.path.basename(p) for p in glob.glob(os.path.join(ios, "SillWidgets", "*.swift"))}
check("the extension compiles QuickOpen.swift and SillWidgets' own files, nothing else of the app's", sources == wanted,
      f"compiles {sorted(sources)}, wants {sorted(wanted)}")
cfg_list = re.search(r"buildConfigurationList = (\w+)", target)
widget_cfgs = re.findall(r"(\w+) /\* (?:Debug|Release) \*/", obj(cfg_list.group(1))) if cfg_list else []
check("the extension signs with its own entitlements in Debug and Release", len(widget_cfgs) == 2 and all(
    "CODE_SIGN_ENTITLEMENTS = SillWidgets/SillWidgets.entitlements;" in obj(c) for c in widget_cfgs))
check("the extension takes no package (StreamProtocol)", "packageProductDependencies" not in target)
check("the extension's bundle ID is under the app's", all("PRODUCT_BUNDLE_IDENTIFIER = me.saffer.sill.widgets;" in obj(c) for c in widget_cfgs) and widget_cfgs)
check("the app signs with Sill.entitlements in Debug and Release", pbx.count("CODE_SIGN_ENTITLEMENTS = Sill.entitlements;") == 2)
check("the app embeds the extension", "SillWidgets.appex in Embed Foundation Extensions */," in pbx and "dstSubfolderSpec = 13;" in pbx)

FORBIDDEN = ["SecItem", "kSec", "Keychain", "LAContext", "DeviceIdentity", "SavedMac", "fingerprint", "recognitionKey",
             "addresses", "UserDefaults.standard", "import Network", "URLSession", "NWConnection", "NWListener",
             "import StreamProtocol", "CryptoKit"]
files = [os.path.join(ios, "QuickOpen.swift")] + sorted(glob.glob(os.path.join(ios, "SillWidgets", "*.swift")))
for path in files:
    text = code(path)
    found = [w for w in FORBIDDEN if w in text]
    check(f"{os.path.relpath(path, root)} reads no key, no pairing record and no network", not found, ", ".join(found))

def reasons(path, category):
    out = []
    for item in plist(path).get("NSPrivacyAccessedAPITypes", []):
        if item.get("NSPrivacyAccessedAPIType") == category: out += item.get("NSPrivacyAccessedAPITypeReasons", [])
    return out
UD = "NSPrivacyAccessedAPICategoryUserDefaults"
check("the extension's privacy manifest: UserDefaults for its App Group (1C8F.1)",
      reasons(os.path.join(ios, "SillWidgets", "PrivacyInfo.xcprivacy"), UD) == ["1C8F.1"])
check("the app's privacy manifest: UserDefaults for the app (CA92.1) and its App Group (1C8F.1)",
      set(reasons(os.path.join(ios, "PrivacyInfo.xcprivacy"), UD)) == {"CA92.1", "1C8F.1"})

print(f"rules: {passes} passed, {fails} failed")
sys.exit(0 if fails == 0 else 1)
