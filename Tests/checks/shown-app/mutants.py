"""Mutants of the app a window is listed under (ShownApp): each changes one place and must make the check fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

R = "Sources/SillHost/ShownApp.swift"
M = [
    ("I1 an app of its own inside another's", R, "guard !owner.regular, let path = owner.bundlePath else { return own }", "guard let path = owner.bundlePath else { return own }"),
    ("I2 only what has a place in the Dock", R, "guard !owner.regular, let path", "guard owner.regular, let path"),
    ("I3 a framework is an app", R, "guard let b = bundle(outer), b.isApp, ", "guard let b = bundle(outer), "),
    ("I4 an app with no identifier", R, "b.isApp, !b.bundleID.isEmpty, !b.name.isEmpty", "b.isApp, !b.name.isEmpty"),
    ("I5 an app with no name", R, "b.isApp, !b.bundleID.isEmpty, !b.name.isEmpty", "b.isApp, !b.bundleID.isEmpty"),
    ("I6 only the nearest bundle asked", R, "!b.name.isEmpty else { continue }", "!b.name.isEmpty else { return own }"),
    ("I7 macOS's own interface is an app", R, "            if CatalogWindows.systemInterface.contains(b.bundleID.lowercased()) { return own }\n", ""),
    ("I8 macOS's own by letter case", R, "contains(b.bundleID.lowercased())", "contains(b.bundleID)"),
    ("I9 the helper's own name", R, "return Identity(name: b.name, bundleID: b.bundleID, enclosing: outer)", "return Identity(name: owner.name, bundleID: b.bundleID, enclosing: outer)"),
    ("I10 the helper's own identifier", R, "return Identity(name: b.name, bundleID: b.bundleID, enclosing: outer)", "return Identity(name: b.name, bundleID: owner.bundleID, enclosing: outer)"),
    ("I11 the enclosing app not said", R, "bundleID: b.bundleID, enclosing: outer)", "bundleID: b.bundleID)"),
    ("E1 the outermost first", R, ".reversed().filter { parts", ".filter { parts"),
    ("E2 any directory", R, '.filter { parts[$0] == "Contents" }', ""),
    ("E3 \"Contents\" as the bundle itself", R, "(1..<(parts.count - 1))", "(1..<parts.count)"),
    ("E4 \"Contents\" itself, not the bundle it is in", R, 'parts[..<$0].joined(separator: "/")', 'parts[...$0].joined(separator: "/")'),
    ("E5 at the root", R, "(1..<(parts.count - 1))", "(0..<(parts.count - 1))"),
    ("N1 the bundle's name first", R, "for name in [display, bundle]", "for name in [bundle, display]"),
    ("N2 an empty name", R, "if let name, !name.isEmpty { return name }", "if let name { return name }"),
    ("N3 \".app\" in the name", R, 'last.hasSuffix(".app") ? String(last.dropLast(4)) : last', "last"),
    ("L1 the first process, a helper or not", R, "regular.firstIndex(of: true) ?? (regular.isEmpty ? nil : 0)", "regular.isEmpty ? nil : 0"),
    ("L2 only one with a place in the Dock", R, "regular.firstIndex(of: true) ?? (regular.isEmpty ? nil : 0)", "regular.firstIndex(of: true)"),
    ("P1 the helpers first", R, "[own].compactMap({ $0 }) + owners", "owners + [own].compactMap({ $0 })"),
    ("P2 the app's own alone", R, "[own].compactMap({ $0 }) + owners", "[own].compactMap({ $0 })"),
    ("P3 the helpers alone", R, "[own].compactMap({ $0 }) + owners", "owners"),
    ("P4 one twice", R, " where !out.contains(pid) { out.append(pid) }", " { out.append(pid) }"),
    ("O1 the directory it runs from", R, "([running] + known).compactMap { $0 }.first { $0.hasSuffix(\".app\") || $0.hasSuffix(\".app/\") } ?? running", "running"),
    ("O2 another copy first", R, "([running] + known)", "(known + [running])"),
    ("O3 any copy known", R, '.first { $0.hasSuffix(".app") || $0.hasSuffix(".app/") } ?? running', ".last"),
    ("O4 none when none is an .app", R, '$0.hasSuffix(".app/") } ?? running', '$0.hasSuffix(".app/") }'),
    ("O5 a slash at the end", R, ' || $0.hasSuffix(".app/")', ""),
    ("U1 every agent in use as itself", R, "return (owner.regular || its.enclosing != nil) && !its", "return !its"),
    ("U2 only what has a place in the Dock in use", R, "return (owner.regular || its.enclosing != nil) && !its", "return owner.regular && !its"),
    ("U3 an app with no identifier in use", R, "its.enclosing != nil) && !its.bundleID.isEmpty ? its.bundleID : nil", "its.enclosing != nil) ? its.bundleID : nil"),
    ("U4 the helper itself in use", R, "&& !its.bundleID.isEmpty ? its.bundleID : nil", "&& !its.bundleID.isEmpty ? owner.bundleID : nil"),
    ("S1 the helper's identifier in the log", R, "(\\(shown.bundleID))", "(\\(owner.bundleID))"),
]
ok = module.mutate("shown-app", M, sys.argv[1])
if ok:
    print(f"{len(M)} of {len(M)} mutants caught")
sys.exit(0 if ok else 1)
