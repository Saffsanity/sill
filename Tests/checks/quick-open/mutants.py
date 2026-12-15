"""Mutants of the widgets' rules: each changes one checked file in one place, in a copy of the files the check reads,
and must make the check fail: the Swift check (main.swift) for QuickOpenPolicy.swift, QuickOpen.swift and
ConnectionLink.swift, rules.py for the entitlements, the project, the extension's sources and the manifests.
usage: mutants.py"""
import os, shutil, subprocess, sys, tempfile
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))
OUT = os.path.join(ROOT, ".build", "checks", "quick-open")
os.makedirs(OUT, exist_ok=True)

POL, QO, CL = "iOSClient/QuickOpenPolicy.swift", "iOSClient/QuickOpen.swift", "iOSClient/ConnectionLink.swift"
WENT, AENT = "iOSClient/SillWidgets/SillWidgets.entitlements", "iOSClient/Sill.entitlements"
PBX, DI = "iOSClient/Sill.xcodeproj/project.pbxproj", "iOSClient/DeviceIdentity.swift"
ME, WP, AP = "iOSClient/SillWidgets/MacEntity.swift", "iOSClient/SillWidgets/PrivacyInfo.xcprivacy", "iOSClient/PrivacyInfo.xcprivacy"
ID = "A1000001000000000000"
SWIFT = [
    ("Q1 Desktop asked for over nothing streaming", POL, "        if case .window = active { return .select(.desktop) }\n        return .none\n",
     "        return .select(.desktop)\n"),
    ("Q2 Desktop never asked for", POL, "        if case .window = active { return .select(.desktop) }\n", ""),
    ("Q3 a window picked by title alone", POL, "        let app = windows.filter { $0.bundleID == last.bundleID }\n", "        let app = windows\n"),
    ("Q4 no first window of the app", POL, "        return (app.first { $0.title == last.title } ?? app.first)?.id\n",
     "        return (app.first { $0.title == last.title })?.id\n"),
    ("Q5 the last window asked for again while it streams", POL, "            return (list.active == .window(id) ? .none : .select(.window(id)), nil)\n",
     "            return (.select(.window(id)), nil)\n"),
    ("Q6 no wait for the step to land", POL, "            if let from = p.stepFrom, from == shown { return (.none, p) }   // the last step has not landed yet\n", ""),
    ("Q7 steps without end", POL, "            guard p.stepsSent < count else { return (.none, nil) }\n", ""),
    ("Q8 one step too many", POL, "            guard p.stepsSent < count else { return (.none, nil) }\n", "            guard p.stepsSent <= count else { return (.none, nil) }\n"),
    ("Q9 stepping past the Virtual Desktop", POL, "            if shown == virtual { return (.none, nil) }\n", ""),
    ("Q10 no give-up", POL, "            guard now - (p.firstListAt ?? now) <= giveUpAfter else { return (.none, nil) }\n", ""),
    ("Q11 a stale link carried out", POL, "            guard now - p.since <= staleAfter else { return (.none, nil) }\n", ""),
    ("Q12 the step's stop not kept", POL, "            p.stepFrom = shown\n", ""),
    ("Q13 a window streaming left alone on the way to the Virtual Desktop", POL, "            case .window: return (.select(.desktop), p)\n", "            case .window: return (.none, p)\n"),
    ("Q14 a virtual stop out of range trusted", POL, "(1...count).contains(virtual)", "virtual > 0"),
    ("Q15 a Mac not saved kept", POL, "        guard saved.contains(macID), !window.bundleID.isEmpty else { return next }\n",
     "        guard !window.bundleID.isEmpty else { return next }\n"),
    ("Q16 forgotten Macs kept", POL, "        var next = map.filter { saved.contains($0.key) }\n", "        var next = map\n"),
    ("Q17 giving up at 10 s", POL, "    static let giveUpAfter: Double = 15\n", "    static let giveUpAfter: Double = 10\n"),
    ("L1 the Desktop's link with open", QO, '        return URL(string: open == .desktop ? base : base + "&open=\\(open.rawValue)")\n',
     '        return URL(string: base + "&open=\\(open.rawValue)")\n'),
    ("L2 a link for any ID", QO, "        guard isMacID(macID) else { return nil }\n", ""),
    ("L3 lower case taken as a Mac ID", QO, "    private static let macIDAlphabet = Set(\"0123456789ABCDEFGHJKMNPQRSTVWXYZ\")\n",
     "    private static let macIDAlphabet = Set(\"0123456789ABCDEFGHJKMNPQRSTVWXYZabcdefghjkmnpqrstvwxyz\")\n"),
    ("L4 an unknown open refused nowhere: taken as the last window", QO, "            value.flatMap { Choice(rawValue: $0.lowercased()) } ?? .desktop\n",
     "            value.flatMap { Choice(rawValue: $0.lowercased()) } ?? .lastWindow\n"),
    ("L5 case kept", QO, "Choice(rawValue: $0.lowercased())", "Choice(rawValue: $0)"),
    ("L6 no cap", QO, "!seen.contains(mac.id) && out.count < cap", "!seen.contains(mac.id)"),
    ("L7 twice the same Mac", QO, "isMacID(mac.id) && !seen.contains(mac.id)", "isMacID(mac.id)"),
    ("L8 names never cut", QO, "        let cut = flat.count > nameLimit ? String(flat.prefix(nameLimit)) : flat\n", "        let cut = flat\n"),
    ("L9 the read list trusted", QO, "        return shelf(list.map { (id: $0.id, name: $0.name) })\n", "        return list\n"),
    ("L10 an empty name", QO, '        return cut.isEmpty ? "Mac" : cut\n', "        return cut\n"),
    ("C1 two opens taken", CL, "        guard opens.count <= 1, items.count == 1", "        guard items.count == 1"),
    ("C2 open dropped", CL, "        let open = QuickOpen.Choice.from(opens.first?.value)\n", "        let open = QuickOpen.Choice.desktop\n"),
    ("C3 open counted as the Mac", CL, "        let items = all.filter { $0.name != \"open\" }\n", "        let items = all\n"),
]
RULES = [
    ("R1 the extension given a Keychain group", WENT, "\t<key>com.apple.security.application-groups</key>",
     "\t<key>keychain-access-groups</key>\n\t<array>\n\t\t<string>$(AppIdentifierPrefix)me.saffer.sill</string>\n\t</array>\n\t<key>com.apple.security.application-groups</key>"),
    ("R2 the extension in another group", WENT, "<string>group.me.saffer.sill</string>", "<string>group.me.saffer.sill.other</string>"),
    ("R3 the app given a Keychain group", AENT, "\t<key>com.apple.security.application-groups</key>",
     "\t<key>keychain-access-groups</key>\n\t<array>\n\t\t<string>$(AppIdentifierPrefix)group.me.saffer.sill</string>\n\t</array>\n\t<key>com.apple.security.application-groups</key>"),
    ("R4 the app outside the group", AENT, "<string>group.me.saffer.sill</string>", "<string>group.other</string>"),
    ("R5 the pairing key put in a shared group", DI, "            kSecValueRef as String: key,\n        ]\n",
     "            kSecValueRef as String: key,\n            kSecAttrAccessGroup as String: \"group.me.saffer.sill\",\n        ]\n"),
    ("R6 the extension compiles DeviceIdentity.swift", PBX, f"\t\t\t\t{ID}5724 /* QuickOpen.swift in Sources */,\n",
     f"\t\t\t\t{ID}5724 /* QuickOpen.swift in Sources */,\n\t\t\t\tA1000001000000000000A01D /* DeviceIdentity.swift in Sources */,\n"),
    ("R7 the extension misses one of its files", PBX, f"\t\t\t\t{ID}5728 /* OpenMacControl.swift in Sources */,\n", ""),
    ("R8 the extension's Debug signed with the app's entitlements", PBX,
     f"{ID}5771 /* Debug */ = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = SillWidgets/SillWidgets.entitlements;",
     f"{ID}5771 /* Debug */ = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Sill.entitlements;"),
    ("R9 the extension reads the Keychain", ME, "    static func read() -> [QuickOpen.Mac] {\n",
     "    static func read() -> [QuickOpen.Mac] {\n        _ = SecItemCopyMatching([:] as CFDictionary, nil)\n"),
    ("R10 the extension reads the app's defaults", ME, "UserDefaults(suiteName: QuickOpen.appGroup)", "UserDefaults.standard"),
    ("R11 the extension's manifest without the App Group's reason", WP, "<string>1C8F.1</string>", "<string>CA92.1</string>"),
    ("R12 the app's manifest without the App Group's reason", AP, "\t\t\t\t<string>1C8F.1</string>\n", ""),
    ("R13 the app not embedding the extension", PBX, f"\t\t\t\t{ID}572A /* SillWidgets.appex in Embed Foundation Extensions */,\n", ""),
]

def mirror():
    t = tempfile.mkdtemp(dir=OUT)
    shutil.copytree(os.path.join(ROOT, "Sources/StreamProtocol"), os.path.join(t, "Sources/StreamProtocol"))
    shutil.copytree(os.path.join(ROOT, "iOSClient/SillWidgets"), os.path.join(t, "iOSClient/SillWidgets"))
    os.makedirs(os.path.join(t, "iOSClient/Sill.xcodeproj"))
    for f in ["QuickOpen.swift", "QuickOpenPolicy.swift", "ConnectionLink.swift", "SavedMacs.swift", "DiscoveryPolicy.swift",
              "RemoteDialPolicy.swift", "DeviceIdentity.swift", "Sill.entitlements", "PrivacyInfo.xcprivacy", "Sill.xcodeproj/project.pbxproj"]:
        shutil.copy(os.path.join(ROOT, "iOSClient", f), os.path.join(t, "iOSClient", f))
    return t

caught = total = 0
for kind, mutants in (("swift", SWIFT), ("rules", RULES)):
    for name, rel, old, new in mutants:
        total += 1
        orig = open(os.path.join(ROOT, rel)).read()
        if orig.count(old) != 1:
            print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
        t = mirror()
        try:
            open(os.path.join(t, rel), "w").write(orig.replace(old, new, 1))
            if kind == "swift":
                exe = os.path.join(t, "check")
                subprocess.run([os.path.join(SP, "build.sh"), t, exe], capture_output=True, text=True)
                if not os.path.exists(exe):
                    print(f"{name}: did not compile"); continue
                r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
            else:
                r = subprocess.run([sys.executable, os.path.join(SP, "rules.py"), t], capture_output=True, text=True, timeout=60)
            failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
            if r.returncode != 0:
                caught += 1
                print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else 'exit ' + str(r.returncode)})")
            else:
                print(f"{name}: SURVIVED")
        finally:
            shutil.rmtree(t, ignore_errors=True)
print(f"{caught} of {total} mutants caught")
sys.exit(0 if caught == total else 1)
