"""Each mutant of AddressNameEdit.swift, or of the pane's side of it, must fail the check (main.swift). The repository is never
changed (../module.py copies; the pane is read from a copy, SILL_CHECK_PANE). usage: mutants.py ROOT"""
import os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
ROOT = sys.argv[1]
F = "Sources/SillMenuBar/AddressNameEdit.swift"
PANE = "Sources/SillMenuBar/RemoteAccessPane.swift"
RULE = [
    ("the same text hides what is wrong", F, "        guard text != shown(saved: saved) else { return }\n", ""),
    ("typing keeps the old words", F, "        typed = text\n        problem = nil\n", "        typed = text\n"),
    ("spaces saved", F, "text.trimmingCharacters(in: .whitespacesAndNewlines)", "text"),
    ("no address saved all the same", F, "        guard problem == nil else { return nil }\n", ""),
    ("saved again at every leaving", F, "        typed = nil\n        return name == saved ? nil : name\n", "        return name == saved ? nil : name\n"),
    ("the saved name saved again", F, "        return name == saved ? nil : name\n", "        return name\n"),
    ("an emptied field never saved", F, "        return name == saved ? nil : name\n", "        return name == saved || name.isEmpty ? nil : name\n"),
    ("Esc keeps what was typed", F, "mutating func cancel() { typed = nil; problem = nil }", "mutating func cancel() { problem = nil }"),
    ("Esc keeps the words", F, "mutating func cancel() { typed = nil; problem = nil }", "mutating func cancel() { typed = nil }"),
    ("no name is no address", F, "        guard !name.isEmpty else { return nil }\n", ""),
    ("a zone's own words lost", F, "        case .failure(.zone): return String(localized: \"Remove the part after %: it only works on this network.\")\n", ""),
    # The row's words (issue #511, its second half).
    ("asked for though the router said", F, "routerSilent && saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty", "saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty"),
    ("asked for though a name is saved", F, "routerSilent && saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty", "routerSilent"),
    ("spaces count as a saved name", F, "routerSilent && saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty", "routerSilent && saved.isEmpty"),
    ("still called optional", F, 'needed ? String(localized: "Address name") : String(localized: "Address name (optional)")', 'String(localized: "Address name (optional)")'),
    ("never called optional", F, 'needed ? String(localized: "Address name") : String(localized: "Address name (optional)")', 'String(localized: "Address name")'),
    ("the two sets of words changed places", F, "        needed\n            ? String(localized: \"Your router didn’t say", "        !needed\n            ? String(localized: \"Your router didn’t say"),
]
WIRING = [
    ("the field without a box", "                .textFieldStyle(.roundedBorder)\n                .frame(width: 220)\n", "                .frame(width: 220)\n"),
    ("Return saves nothing", "                .frame(width: 220)\n                .focused($nameFocused)\n                .onSubmit { saveAddressName() }\n", "                .frame(width: 220)\n                .focused($nameFocused)\n"),
    ("a click elsewhere loses it", "                .onChange(of: nameFocused) { _, now in if !now { saveAddressName() } }\n", ""),
    ("the row's end loses it", "                .onDisappear { saveAddressName() }\n", ""),
    ("another tab or the close loses it", "        .onChange(of: shown) { _, now in if !now { saveAddressName() } }\n", ""),
    ("the pane never told it is off screen", ",\n                         shown: model.visibleSettingsTab == .remoteAccess)", ")"),
    ("Esc saves", "                .onExitCommand { name.cancel(); nameFocused = false }\n", ""),
    ("what is wrong unsaid", "        if let problem = name.problem { Warning(problem) }\n", ""),
    ("the row's title not the rule's", "Text(AddressNameEdit.title(needed: nameNeeded))", "Text(\"Address name (optional)\")"),
    ("the words under it not the rule's", "Text(AddressNameEdit.help(needed: nameNeeded))", "Text(AddressNameEdit.help(needed: false))"),
    ("the router never counted as silent", "routerSilent: status.router == .noAnswer, saved: addressName", "routerSilent: false, saved: addressName"),
    ("the saved name not asked", "routerSilent: status.router == .noAnswer, saved: addressName", "routerSilent: status.router == .noAnswer, saved: \"\""),
]
ok = module.mutate("address-name", RULE, ROOT)
caught = 0
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "check")
    built, log = module.build("address-name", ROOT, exe)
    if not built: sys.exit(log)
    text = open(os.path.join(ROOT, PANE)).read()
    for name, old, new in WIRING:
        if text.count(old) != 1:
            print(f"NOT APPLIED {name}: pattern found {text.count(old)} times"); continue
        copy = os.path.join(t, "pane.swift")
        open(copy, "w").write(text.replace(old, new))
        os.environ["SILL_CHECK_PANE"] = copy
        code, out = module.run(exe)
        failed = [l[5:] for l in out.splitlines() if l.startswith("FAIL")]
        caught += code != 0
        print(f"{'caught' if code != 0 else 'MISSED'} {name}: {len(failed)} failing" + (f", e.g. {failed[0][:110]}" if failed else ""))
total = len(RULE) + len(WIRING)
print(f"{(len(RULE) if ok else 0) + caught} of {total} mutants caught")
sys.exit(0 if ok and caught == len(WIRING) else 1)
