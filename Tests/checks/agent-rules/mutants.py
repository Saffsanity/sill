"""Mutants of the AI agents' rules, tools and protocol (issue #479): each changes one of the sources in one place, is
compiled with the check by build.sh and must make it fail. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
P, T, M, W = "AgentPolicy", "AgentTools", "MCPFront", "AgentWire"
MUTANTS = [
    (P, "another user is let in", "guard sameUser, isSill else", "guard isSill else"),
    (P, "another program is let in", "guard sameUser, isSill else", "guard sameUser else"),
    (P, "the switch ignored at the door", "guard conditions.switchOn else { return .off }\n        guard !busy", "guard !busy"),
    (P, "two agents at once", "guard !busy else { return .busy }", ""),
    (P, "the switch ignored at a step", "guard conditions.switchOn else { return .off }\n        guard !stopped", "guard !stopped"),
    (P, "Stop ignored", "guard !stopped else { return .stopped }", ""),
    (P, "a locked Mac acts", "guard conditions.unlocked else { return .locked }", ""),
    (P, "a dark Mac acts", "guard !conditions.dark else { return .dark }", ""),
    (P, "a no is forgotten", "case .declined: return .declined", "case .declined: return nil"),
    (P, "look only clicks", "case .lookOnly where !AgentTools.onlyLooks(tool): return .lookOnly", ""),
    (P, "acts before the answer", "guard consent != .notAsked else { return .declined }", ""),
    (P, "an unknown place is fine", "guard let target else { return .unknownPlace }", "guard let target else { return nil }"),
    (P, "an app without a name is fine", "guard let app = target.app?.lowercased(), !app.isEmpty else { return .unknownPlace }", "guard let app = target.app?.lowercased(), !app.isEmpty else { return nil }"),
    (P, "this process is not Sill", "if target.isSill { return .sill }", ""),
    (P, "Sill by its name is let through", "if isSill(app) { return .sill }", ""),
    (P, "Passwords is let through", "if isPasswords(app) { return .passwords }", ""),
    (P, "Keychain Access is let through", "[\"com.apple.passwords\", \"com.apple.keychainaccess\"]", "[\"com.apple.passwords\"]"),
    (P, "macOS's questions can be answered", "if asksSecurity(app) { return .securityQuestion }", ""),
    (P, "the login window can be used", "\"com.apple.accessibility.universalaccessauthwarn\", \"com.apple.loginwindow\",", "\"com.apple.accessibility.universalaccessauthwarn\","),
    (P, "typing into a password field", "target.secureInput || target.passwordField", "target.secureInput"),
    (P, "typing while secure input is on", "target.secureInput || target.passwordField", "target.passwordField"),
    (P, "pressing keys into a password field", "if tool == .type || tool == .press,", "if tool == .type,"),
    (P, "a longer name counts as Sill", "app == id || app.hasPrefix(id + \".\")", "app.hasPrefix(id)"),
    (P, "what belongs to an app is not it", "app == id || app.hasPrefix(id + \".\")", "app == id"),
    (P, "what was seen is told after a lock", "        before(tool, consent: consent, stopped: stopped, conditions: conditions)\n    }\n\n    // MARK: Apps", "        nil\n    }\n\n    // MARK: Apps"),
    (P, "no answer is a yes", "case nil: (.notAsked, .noAnswer)", "case nil: (.allowed, nil)"),
    (P, "look only is everything", "case .lookOnly?: (.lookOnly, nil)", "case .lookOnly?: (.allowed, nil)"),
    (P, "asked again at once", "now - $0 >= quietAfterNo", "now - $0 >= 0"),
    (P, "no pace", "guard steps.count < AgentPolicy.mostSteps,", "guard"),
    (P, "pictures without a pace", "guard steps.count < AgentPolicy.mostSteps, tool != .look || pictures.count < AgentPolicy.mostPictures else", "guard steps.count < AgentPolicy.mostSteps else"),
    (P, "a name brings a line of its own", "let kept = s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || \" ._-\".unicodeScalars.contains($0) }", "let kept = s.unicodeScalars.filter { _ in true }"),
    (P, "the program's name is the flag", "arguments.dropFirst().contains(flag)", "arguments.contains(flag)"),
    (T, "a click only looks", "case .listWindows, .look, .read, .wait: true\n        case .click,", "case .listWindows, .look, .read, .wait, .click: true\n        case"),
    (T, "what is not known is taken", "guard given.keys.allSatisfy(known.contains) else {", "guard given.keys.allSatisfy(known.contains) || true else {"),
    (T, "what is needed is not asked for", "if a.required { return", "if false { return"),
    (T, "text of any length", "!s.isEmpty, s.count <= most else", "!s.isEmpty else"),
    (T, "true is a number", "!isBool(n), n.doubleValue.isFinite", "n.doubleValue.isFinite"),
    (T, "half a window", "n == n.rounded(), r.contains(whole(n))", "r.contains(Int(n.rounded(.up).clamped))"),
    (T, "any number", "guard let n = number(value), r.contains(n) else", "guard number(value) != nil else"),
    (T, "a click at an element and a place", "if !place.isEmpty { return", "if false { return"),
    (T, "a click at half a place", "} else if place.count != 3 {", "} else if place.isEmpty {"),
    (T, "control characters are typed", "$0.properties.generalCategory != .control", "true"),
    (T, "any modifier", "parts.allSatisfy(AgentTools.modifiers.contains), ", ""),
    (T, "any word is a key", "guard one || Self.named.contains(last) else { return nil }", ""),
    (T, "the schema takes anything else", "\"additionalProperties\": false", "\"additionalProperties\": true"),
    (M, "no capabilities needed", "guard meta[Self.key + \"clientCapabilities\"] is [String: Any] else {", "guard true else {"),
    (M, "any version", "guard asked as? String == Self.modern else", "guard asked is String else"),
    (M, "tools without a version", "guard let client else {\n", "let client = client ?? Client(name: \"\", version: \"\")\n            guard true else {\n"),
    (M, "true is an id", "let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), let whole", "let n = v as? NSNumber, let whole"),
    (M, "3 and \"3\" are one id", "return (s, \"s\" + s)", "return (s, \"n\" + s)"),
    (M, "one id twice at once", "guard !waiting.values.contains(where: { $0.key == id.key }) else {", "guard true else {"),
    (M, "answers what was given up", "            waiting[number] = nil\n            return .giveUp(number)", "            return .giveUp(number)"),
    (M, "answers twice", "guard let w = waiting.removeValue(forKey: number) else", "guard let w = waiting[number] else"),
    (M, "no end to what waits", "guard waiting.count < Self.mostWaiting else", "guard true else"),
    (M, "the model's mistake goes through", "if let problem = AgentTools.problem(tool, arguments) {", "if false, let problem = AgentTools.problem(tool, arguments) {"),
    (M, "no resultType now", "body[\"resultType\"] = \"complete\"", ""),
    (M, "discover for the older era", "case \"server/discover\" where modern:", "case \"server/discover\":"),
    (M, "an older version not known is agreed to", "Self.legacy.contains(asked) ? asked : Self.legacy[0]", "asked"),
    (W, "arguments not checked again", "AgentTools.problem(tool, arguments) == nil else", "true else"),
    (W, "a hello not understood is a yes", "return m[\"ready\"] as? Bool == true ? nil : .notRunning", "return nil"),
    (W, "a reason not understood is a yes", "AgentPolicy.Refusal(rawValue: r) ?? .notRunning", "AgentPolicy.Refusal(rawValue: r)"),
    (W, "an answer loses that it is an error", "MCPFront.Answer(content: content, isError: isError)", "MCPFront.Answer(content: content)"),
]
# "half a window" needs a clamp that Double does not have.
HELP = "\nextension Double { var clamped: Double { Swift.min(Swift.max(self, -1), 1e9) } }\n"
caught = 0
for name_of, name, old, new in MUTANTS:
    src = open(os.path.join(WT, f"Sources/SillMenuBar/{name_of}.swift")).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        changed = src.replace(old, new, 1) + (HELP if ".clamped" in new else "")
        open(os.path.join(t, name_of + ".swift"), "w").write(changed)
        exe = os.path.join(t, "c")
        b = subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, t], capture_output=True, text=True)
        if not os.path.exists(exe):
            print(f"{name}: DID NOT COMPILE, so it proves nothing ({b.stdout.strip()[:200]})"); continue
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=120)
            code, out = r.returncode, r.stdout
        except subprocess.TimeoutExpired:
            code, out = -1, "FAIL: timed out"
        if code != 0:
            caught += 1
            failed = [l for l in out.splitlines() if l.startswith("FAIL")]
            print(f"{name}: caught ({failed[0][:90] if failed else f'exit {code}'})")
        else:
            print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
