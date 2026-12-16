"""Mutants of the Sill Folder's rules and disk (docs/files-sync-plan.md): each changes SyncPlanner.swift, SyncDisk.swift,
Files.swift, Compatibility.swift, Switcher.swift or FileStore.swift in one place, compiles it with the check
(module.txt) and must make folder-sync/main.swift fail. usage: mutants.py ROOT

Left out as equivalent (found missed on 2026-12-15, and why no check can catch them): the planner's reservation of a
conflict's name (two conflicts' names never coincide: each keeps its own name's base, which differs within the 196 bytes
a cut keeps), a rename's and a place's single guards (RENAME_EXCL and state() each guard the same again: their mutants
take both away), SyncNames.valid's length and emptiness guards (FileNames.clean's fixed point already says both)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
S = "Sources/StreamProtocol/SyncPlanner.swift"
D = "Sources/StreamProtocol/SyncDisk.swift"
W = "Sources/StreamProtocol/Files.swift"
FS = "Sources/SillHost/FileStore.swift"
M = [
    # The wire.
    ("the listing's op misnamed", W, "    case syncList\n", "    case syncList = \"synclist\"\n"),
    ("an offer's sync never kept", W, "        t.sync = true\n        return t", "        return t"),
    ("a listing's held names never sent", W, "        t.held = held.isEmpty ? nil : held\n", "        t.held = nil\n"),
    ("the Mac's unreadable count never sent", W, "        t.unreadable = unreadable > 0 ? unreadable : nil\n", "        t.unreadable = nil\n"),
    ("the hello's sync never decoded", "Sources/StreamProtocol/Compatibility.swift", "    public var sync: Int?\n", "    public var sync: Int? { get { nil } set {} }\n"),
    ("the list's sync never decoded", "Sources/StreamProtocol/Switcher.swift", "    public var sync: Int?\n", "    public var sync: Int? { get { nil } set {} }\n"),
    ("the list's sync without an identity", S, "        guard identity else { return nil }\n        return on", "        return on"),
    # Names.
    ("a name not cleaned as it is", S, "        return FileNames.clean(n) == n          //", "        return !n.contains(\"/\")          //"),
    ("case twins two keys", S, "public static func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping.lowercased() }",
     "public static func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping }"),
    ("NFD and NFC two keys", S, "public static func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping.lowercased() }",
     "public static func key(_ name: String) -> String { name.lowercased() }"),
    ("any hash taken", S, "        s.utf8.count == 43 && s.utf8.allSatisfy", "        !s.isEmpty || s.utf8.allSatisfy"),
    ("a conflict's name on a taken one", S, "            if valid(candidate), !taken(key(candidate)) { return candidate }", "            if valid(candidate) { return candidate }"),
    ("a conflict's device name not cleaned", S, "var who = FileNames.clean(SafeText.label(device))", "var who = SafeText.label(device)"),
    # The index.
    ("a new device folder keeps what was agreed", S, "if mac == nil || device == nil || mac != macFolder || device != deviceFolder { base = [:] }",
     "if mac == nil || device == nil || mac != macFolder { base = [:] }"),
    ("a new Mac folder keeps what was agreed", S, "if mac == nil || device == nil || mac != macFolder || device != deviceFolder { base = [:] }",
     "if mac == nil || device == nil || device != deviceFolder { base = [:] }"),
    # The listing as the planner reads it.
    ("an invalid name planned", S, "guard SyncNames.valid(e.name), SyncNames.validHash(e.sha256), e.size", "guard SyncNames.validHash(e.sha256), e.size"),
    ("a malformed hash planned", S, "guard SyncNames.valid(e.name), SyncNames.validHash(e.sha256), e.size", "guard SyncNames.valid(e.name), e.size"),
    ("a file over 2 GB planned", S, "e.size <= SyncPolicy.maxFileBytes,\n                  byKey.count", "true,\n                  byKey.count"),
    ("1,001 entries", S, "byKey.count < SyncPolicy.maxEntries else { skipped += 1; continue }", "byKey.count <= SyncPolicy.maxEntries else { skipped += 1; continue }"),
    ("case twins both planned", S, "            if byKey[k] != nil { skipped += 1; continue }\n", ""),
    # The plan.
    ("removed though changed since", S, "if let b, b == m.sha256 { p.mac.append(SyncStep(.remove, m.name, sha256: m.sha256)) }",
     "if b != nil { p.mac.append(SyncStep(.remove, m.name, sha256: m.sha256)) }"),
    ("the device removes though changed since", S, "if let b, b == d.sha256 { p.device.append(SyncStep(.remove, d.name, sha256: d.sha256)) }",
     "if b != nil { p.device.append(SyncStep(.remove, d.name, sha256: d.sha256)) }"),
    ("a deletion never follows", S, "if let b, b == m.sha256 { p.mac.append(SyncStep(.remove, m.name, sha256: m.sha256)) }",
     "if false, let b, b == m.sha256 { p.mac.append(SyncStep(.remove, m.name, sha256: m.sha256)) }"),
    ("the device's edit lost to the Mac's old copy", S, "if let b, b == m.sha256 { pull(d, name: d.name, target: m.name, base: m.sha256); continue }",
     "if let b, b == m.sha256 { push(m, target: d.name, base: d.sha256); continue }"),
    ("the Mac's edit lost to the device's old copy", S, "if let b, b == d.sha256 { push(m, target: d.name, base: d.sha256); continue }",
     "if let b, b == d.sha256 { pull(d, name: d.name, target: m.name, base: m.sha256); continue }"),
    ("a pull's base dropped", S, "pull(d, name: d.name, target: m.name, base: m.sha256); continue", "pull(d, name: d.name, target: m.name, base: nil); continue"),
    ("a push onto the Mac's name, not the device's", S, "push(m, target: d.name, base: d.sha256); continue", "push(m, target: m.name, base: d.sha256); continue"),
    ("a conflict: the Mac's copy wins alone", S, "                p.device.append(SyncStep(.rename, d.name, to: c, sha256: d.sha256))\n                pull(d, name: c, target: c, base: nil)\n", ""),
    ("a conflict: the device's copy not renamed", S, "                p.device.append(SyncStep(.rename, d.name, to: c, sha256: d.sha256))\n", ""),
    ("agreed not recorded", S, "if m.sha256 == d.sha256 { newBase[k] = m.sha256; continue }", "if m.sha256 == d.sha256 { continue }"),
    ("both gone not forgotten", S, "            case (nil, nil):\n                newBase[k] = nil", "            case (nil, nil):\n                break"),
    ("a rename on the device not followed", S, "                from: mac, to: dev, into: &p.mac)", "                from: mac, to: dev, into: &p.device)"),
    ("a rename matched twice", S, "guard var list = newByHash[h], let b = list.first(where: { !handled.contains($0) }) else { continue }\n                list.removeAll { $0 == b }\n                newByHash[h] = list\n",
     "guard let list = newByHash[h], let b = list.first else { continue }\n"),
    ("a rename though the other copy changed", S, "renames(gone: { k in base[k] != nil && dev[k] == nil && mac[k]?.sha256 == base[k] },",
     "renames(gone: { k in base[k] != nil && dev[k] == nil && mac[k] != nil },"),
    ("a held file planned", S, "        var handled = held\n", "        var handled = Set<String>()\n"),
    ("a held name free for a conflict's copy", S, "let keys = Set(mac.keys).union(dev.keys).union(base.keys).union(held).sorted()",
     "let keys = Set(mac.keys).union(dev.keys).union(base.keys).sorted()"),
    ("the device's held files ignored", S, "let held = heldKeys(macHeld).union(heldKeys(deviceHeld))", "let held = heldKeys(macHeld)"),
    ("the Mac's held files ignored", S, "let held = heldKeys(macHeld).union(heldKeys(deviceHeld))", "let held = heldKeys(deviceHeld)"),
    ("a hostile held name held", S, "for n in names where SyncNames.valid(n) && out.count < SyncPolicy.maxEntries", "for n in names where out.count < SyncPolicy.maxEntries"),
    ("held names past 1,000", S, "for n in names where SyncNames.valid(n) && out.count < SyncPolicy.maxEntries", "for n in names where SyncNames.valid(n)"),
    ("sends before the removals", S, "        p.device += sends\n", "        p.device = sends + p.device\n"),
    ("501 files in one round", S, "guard p.push.count < FilePolicy.maxFiles,", "guard p.push.count <= FilePolicy.maxFiles,"),
    # Who, when.
    ("the Mac's switch never asked", S, "        guard on else { return .off }\n        guard (helloSync", "        guard (helloSync"),
    ("an unpaired device's listing taken", S, "        guard paired else { return .notPaired }\n        guard !locked else { return .locked }\n        guard !roundRunning",
     "        guard !locked else { return .locked }\n        guard !roundRunning"),
    ("a locked Mac syncs", S, "        guard !locked else { return .locked }\n        guard !roundRunning", "        guard !roundRunning"),
    ("two rounds at once", S, "        guard !roundRunning else { return .busy }\n", ""),
    ("the device lists before kind 16 says paired", S, "!locked && sessionPaired == true", "!locked && sessionPaired != false"),
    ("a device's file the plan never asked for taken", S, "guard let m = byName[f.name], f.size == m.size, f.sha256 == m.sha256, used.insert(m.name).inserted else { return nil }",
     "guard let m = byName[f.name] ?? pull.first, used.insert(f.name).inserted else { return nil }"),
    ("a device's file of other bytes taken", S, "guard let m = byName[f.name], f.size == m.size, f.sha256 == m.sha256,", "guard let m = byName[f.name], f.size == m.size,"),
    ("the Mac's offer taken with the switch off", S, "        guard on, listed else { return nil }\n        var out", "        guard listed else { return nil }\n        var out"),
    ("the Mac's path taken by the device", S, "guard SyncNames.valid(f.name), keys.insert", "guard keys.insert"),
    ("a bad base taken by the device", S, "            if let base, !SyncNames.validHash(base) { return nil }\n", ""),
    ("the same plan loops", S, "recent.count >= sameRounds - 1 && recent.suffix", "recent.count >= sameRounds && recent.suffix"),
    # The words.
    ("a name in the log", S, "        n(p.push.count, \"file to the device\", \"files to the device\")",
     "        n(p.push.count, \"file to the device\", \"files to the device\"); parts += p.push.map(\\.name)"),
    ("the unreadable files never said", S, "            if unread > 0 {\n", "            if unread > 99 {\n"),
    ("the unread count dropped by the state", S, "        if let skipped { return .inSync(skipped: skipped, unread: unread) }", "        if let skipped { return .inSync(skipped: skipped) }"),
    ("the Mac's switch before an older Mac", S, "        guard let hostSync else { return hostVersion == nil ? nil : .older }",
     "        guard let hostSync else { return hostVersion == nil ? nil : .macOff }"),
    # The disk.
    ("a link followed by the Mac's looks", D, "            guard lstat(path, &st) == 0 else { missing = errno == ENOENT; return nil }",
     "            guard stat(path, &st) == 0 else { missing = errno == ENOENT; return nil }"),
    ("a link read as a file by the device's looks", D, "        case .typeSymbolicLink?: kind = .link", "        case .typeSymbolicLink?: kind = .file"),
    ("a link resolved by the device's looks", D, "do { a = try FileManager.default.attributesOfItem(atPath: path) }",
     "do { a = try FileManager.default.attributesOfItem(atPath: (path as NSString).resolvingSymlinksInPath) }"),
    ("a hidden file listed", D, "        for name in names where !name.hasPrefix(\".\") {\n            guard SyncNames.valid(name), let m = meta(path(name)), m.kind == .file",
     "        for name in names {\n            guard SyncNames.valid(name), let m = meta(path(name)), m.kind == .file"),
    ("a stale hash from the cache", D, "        if let key, let c = cache[name], c.stamp == key { return c.sha }", "        if let key, let c = cache[name] { _ = key; return c.sha }"),
    ("an unreadable file left out as if gone", D, "            guard let sha = hash(name, m) else { l.unreadable += 1; l.held.append(name); continue }",
     "            guard let sha = hash(name, m) else { l.unreadable += 1; continue }"),
    ("an unreadable file stops the round", D, "        public var complete: Bool { !overflow }", "        public var complete: Bool { unreadable == 0 && !overflow }"),
    ("more than 1,000 files complete", D, "        public var complete: Bool { !overflow }", "        public var complete: Bool { true }"),
    ("a file over 2 GB left out as if gone", D, "            guard m.size <= SyncPolicy.maxFileBytes else { l.skipped += 1; l.held.append(name); continue }",
     "            guard m.size <= SyncPolicy.maxFileBytes else { l.skipped += 1; continue }"),
    ("a file over 2 GB read", D, "            guard m.size <= SyncPolicy.maxFileBytes else { l.skipped += 1; l.held.append(name); continue }\n", ""),
    ("a held file past 1,000", D, "            guard l.entries.count + l.held.count < SyncPolicy.maxEntries else", "            guard l.entries.count < SyncPolicy.maxEntries else"),
    ("a second removed file over the first", D, "        guard let name = FileNames.unique(url.lastPathComponent, taken: { n in\n            (try? fm.attributesOfItem(atPath: folder.appendingPathComponent(n).path)) != nil\n        })",
     "        guard let name = Optional(url.lastPathComponent), FileNames.unique(name, taken: { _ in false }) != nil"),
    ("a rename's target unchecked", D, "        guard SyncNames.valid(to), SyncNames.key(name) != SyncNames.key(to), state(name) == .file(sha256), state(to) == .none else { return false }",
     "        guard state(name) == .file(sha256) else { return false }"),
    ("a place's checks skipped", D, "        guard SyncNames.valid(name) else { return false }\n        let now = state(name)", "        let now = State.none"),
    ("a rename of a changed file", D, "SyncNames.key(name) != SyncNames.key(to), state(name) == .file(sha256), state(to) == .none",
     "SyncNames.key(name) != SyncNames.key(to), state(to) == .none"),
    ("a removal of a changed file", D, "        guard state(name) == .file(sha256) else { return false }\n        do {", "        do {"),
    ("placed over what the plan did not see", D, "            guard now == .file(base) else { return false }\n", ""),
    ("the token new at each read", D, "            if n > 0, let s = String(bytes: buf[0..<n], encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),",
     "            if n < 0, let s = String(bytes: buf[0..<n], encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),"),
    # The Mac's finish.
    ("finishSync keeps other bytes", FS, "        try seal(s, size: size, sha256: sha256, device: device)\n        return disk.place",
     "        close(s.fd); s.fd = -1\n        return disk.place"),
    ("finishSync ignores the base", FS, "        return disk.place(s.url, as: name, base: base)", "        return disk.place(s.url, as: name, base: nil) || disk.place(s.url, as: name, base: base) || true"),
]
sys.exit(0 if module.mutate("folder-sync", M, sys.argv[1]) else 1)
