"""Mutants of the Sill Folder's rules and disk (docs/files-sync-plan.md, §11 for folders inside it): each changes
SyncPlanner.swift, SyncDisk.swift, Files.swift, Compatibility.swift, Switcher.swift or FileStore.swift in one place,
compiles it with the check (module.txt) and must make folder-sync/main.swift fail. usage: mutants.py ROOT [--jobs=N]

Two workers by default (each its own temporary copy and scratch folder), so the run takes half the time; the last line
counts them all, as run_mutants reads it.

Left out as equivalent (found missed on 2026-12-15 and 2026-12-20, and why no check can catch them): the planner's
reservation of a conflict's name (two conflicts' names never coincide: each keeps its own name's base, which differs
within the 196 bytes a cut keeps); a rename's and a place's single guards (RENAME_EXCL, state() and the kernel's own
refusal to move a folder into itself each guard the same again: their mutants take both away); SyncNames.valid's
length and emptiness guards (FileNames.clean's fixed point already says both); a path's key by parts (no NFC
composition crosses a "/"); a folder rename's two `inside` guards (the side that renamed lacks the folder, so lacks all
in it); translate's last part (a last part is never a folder of the other side's: that would be a clash, left alone);
roundDepth's own cap (depth(peer:) already caps it); a prune of a folder that still holds files (it fails the delete
and goes where a removal goes: the same as a removal); a folder's digest line for an empty SHA-256 (no file has one);
the listing's case twins (this Mac's volume ignores case, so the scratch folder cannot hold two: the planner's twins are
checked case by case)."""
import os, sys
from concurrent.futures import ProcessPoolExecutor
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
    ("the listing's depth never sent", W, "        t.depth = depth > 1 ? depth : nil", "        t.depth = nil"),
    ("the hello's sync never decoded", "Sources/StreamProtocol/Compatibility.swift", "    public var sync: Int?\n", "    public var sync: Int? { get { nil } set {} }\n"),
    ("the list's sync never decoded", "Sources/StreamProtocol/Switcher.swift", "    public var sync: Int?\n", "    public var sync: Int? { get { nil } set {} }\n"),
    ("the list's sync without an identity", S, "        guard identity else { return nil }\n        return on", "        return on"),
    ("the list says generation 1", S, "        return on ? current : 0", "        return on ? generation : 0"),
    ("a folder's entry without its mark", S, "        e.folder = true\n", ""),
    ("a folder's left-out never kept", S, "        e.leftOut = leftOut ? true : nil", "        e.leftOut = nil"),
    ("a step's folder never kept", S, "        self.folder = folder ? true : nil", "        self.folder = nil"),
    # What crossed and changed again before the next listing (2026-12-30).
    ("a file saved twice reads as changed on both", S, "            if crossedOver != crossedBack { base[k] = crossedOver ? d[k] : m[k] }\n", ""),
    ("the device's second save reads as changed on both", S, ", crossedBack = m[k] != nil && m[k] == fromDevice[k]", ", crossedBack = false"),
    ("the Mac's second save reads as changed on both", S, "let crossedOver = d[k] != nil && d[k] == fromMac[k]", "let crossedOver = false"),
    ("a side that still has what it sent read as unchanged on both", S, "d[k] != nil && d[k] == fromMac[k]", "d[k] != nil && (d[k] == fromMac[k] || m[k] == fromMac[k])"),
    ("sent and not there read as deleted there", S, ["let crossedOver = d[k] != nil && d[k] == fromMac[k]", "crossedOver ? d[k] : m[k] }"],
     ["let crossedOver = d[k] == fromMac[k] || d[k] == nil && m[k] == fromMac[k]", "crossedOver ? d[k] ?? m[k] : m[k] }"]),
    ("each has what the other had: one of them replaced", S, "            if crossedOver != crossedBack { base[k]", "            if crossedOver || crossedBack { base[k]"),
    ("what was on its way kept through a new folder", S, "{ base = [:]; macNew = nil; deviceNew = nil }", "{ base = [:] }"),
    ("what was agreed kept as on its way", S, "        var fromMac = onMac.filter { plan.base[$0.key] != $0.value }", "        var fromMac = onMac"),
    # What a side lists no more, and the other has none of now (renamed and renamed back, 2026-12-30).
    ("what the Mac lists no more not noted", S, "            if onMac[k] == nil { fromMac[k] = Self.gone }\n", ""),
    ("what the device lists no more not noted", S, "            if onDevice[k] == nil, fromDevice[k] == nil { fromDevice[k] = Self.gone }\n", ""),
    ("gone on both and still agreed on", S, "m[k] == nil { base[k] = nil; continue }", "m[k] == nil { continue }"),
    ("gone on the Mac, still on the device, and forgotten", S, "if fromMac[k] == Self.gone && d[k] == nil || fromDevice[k]", "if fromMac[k] == Self.gone || fromDevice[k]"),
    ("gone on the device, still on the Mac, and forgotten", S, "|| fromDevice[k] == Self.gone && m[k] == nil { base[k] = nil; continue }", "|| fromDevice[k] == Self.gone { base[k] = nil; continue }"),
    ("a conflict's copy saved again reads as changed on both", S, "        for p in plan.pull { fromDevice[SyncPaths.key(p.target)] = p.sha256 }\n", ""),
    # Names and paths.
    ("a name not cleaned as it is", S, "        return FileNames.clean(n) == n          //", "        return !n.contains(\"/\")          //"),
    ("case twins two keys", S, "public static func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping.lowercased() }",
     "public static func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping }"),
    ("NFD and NFC two keys", S, "public static func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping.lowercased() }",
     "public static func key(_ name: String) -> String { name.lowercased() }"),
    ("any hash taken", S, "        s.utf8.count == 43 && s.utf8.allSatisfy", "        !s.isEmpty || s.utf8.allSatisfy"),
    ("a conflict's name on a taken one", S, "            if valid(candidate), !taken(key(candidate)) { return candidate }", "            if valid(candidate) { return candidate }"),
    ("a conflict's device name not cleaned", S, "var who = FileNames.clean(SafeText.label(device))", "var who = SafeText.label(device)"),
    ("parts cut by characters", S, "path.unicodeScalars.split(separator: \"/\", omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }",
     "path.split(separator: \"/\", omittingEmptySubsequences: false).map(String.init)"),
    ("empty parts dropped", S, "path.unicodeScalars.split(separator: \"/\", omittingEmptySubsequences: false)", "path.unicodeScalars.split(separator: \"/\", omittingEmptySubsequences: true)"),
    ("a path's bytes unbounded", S, "        guard path.utf8.count <= maxBytes else { return false }\n        let ps", "        let ps"),
    ("a path past nine parts", S, "        return ps.count <= min(depth, maxDepth) && ps.allSatisfy", "        return ps.count <= depth && ps.allSatisfy"),
    ("a path's parts not checked", S, "        return ps.count <= min(depth, maxDepth) && ps.allSatisfy(SyncNames.valid)", "        return ps.count <= min(depth, maxDepth)"),
    ("a package taken as a folder", S, "        valid(path, depth: depth - 1) && !package(last(path))", "        valid(path, depth: depth - 1)"),
    ("a folder as deep as a file", S, "        valid(path, depth: depth - 1) && !package(last(path))", "        valid(path, depth: depth) && !package(last(path))"),
    ("inside: its own path inside it", S, "        key.utf8.count > folderKey.utf8.count + 1 && key.utf8.starts", "        key.utf8.starts"),
    ("inside: a longer name inside it", S, "\n            && key.utf8.dropFirst(folderKey.utf8.count).first == UInt8(ascii: \"/\")", ""),
    ("a package without a letter", S, "            if (s >= \"a\" && s <= \"z\") || (s >= \"A\" && s <= \"Z\") { letter = true }", "            if (s >= \"a\" && s <= \"z\") || (s >= \"A\" && s <= \"Z\") { }"),
    ("a package's ending of any characters", S, "            else if !(s >= \"0\" && s <= \"9\") { return false }", "            else if false { return false }"),
    ("every ending a package's", S, "        return letter\n", "        return true\n"),
    ("a digest in the order given", S, "        for i in items.sorted(by: { $0.path.utf8.lexicographicallyPrecedes($1.path.utf8) }) {", "        for i in items {"),
    ("a digest without the bytes", S, "\"f\\u{0}\\(i.path)\\u{0}\\($0)\\n\"", "\"f\\u{0}\\(i.path)\\u{0}\\($0.prefix(0))\\n\""),
    # The index.
    ("a new device folder keeps what was agreed", S, "if mac == nil || device == nil || mac != macFolder || device != deviceFolder { base = [:]; macNew = nil; deviceNew = nil }",
     "if mac == nil || device == nil || mac != macFolder { base = [:] }"),
    ("a new Mac folder keeps what was agreed", S, "if mac == nil || device == nil || mac != macFolder || device != deviceFolder { base = [:]; macNew = nil; deviceNew = nil }",
     "if mac == nil || device == nil || device != deviceFolder { base = [:] }"),
    # The listing as the planner reads it.
    ("an invalid path planned", S, "SyncPaths.valid(e.name, depth: depth) && SyncNames.validHash(e.sha256)", "SyncNames.validHash(e.sha256)"),
    ("a malformed hash planned", S, "SyncPaths.valid(e.name, depth: depth) && SyncNames.validHash(e.sha256) && e.size", "SyncPaths.valid(e.name, depth: depth) && e.size"),
    ("a file over 2 GB planned", S, "&& e.size <= SyncPolicy.maxFileBytes\n", "\n"),
    ("a folder planned as a file's path", S, "? SyncPaths.validFolder(e.name, depth: depth) && e.sha256.isEmpty", "? SyncPaths.valid(e.name, depth: depth) && e.sha256.isEmpty"),
    ("a folder with a hash planned", S, "SyncPaths.validFolder(e.name, depth: depth) && e.sha256.isEmpty && folders.count", "SyncPaths.validFolder(e.name, depth: depth) && folders.count"),
    ("251 folders planned", S, "folders.count < SyncPolicy.maxFolders", "folders.count <= SyncPolicy.maxFolders"),
    ("an item whose folder is not listed planned", S, "            guard ok, SyncPaths.parent(e.name).map({ folders.contains(Array($0.utf8)) }) ?? true,", "            guard ok,"),
    ("a twin's items with the other's folder", S, ["folders.contains(Array($0.utf8))", "folders.insert(Array(e.name.utf8))"],
     ["folders.contains(Array(SyncPaths.key($0).utf8))", "folders.insert(Array(SyncPaths.key(e.name).utf8))"]),
    ("1,001 entries", S, "byKey.count < SyncPolicy.maxEntries else { skipped += 1; continue }", "byKey.count <= SyncPolicy.maxEntries else { skipped += 1; continue }"),
    ("case twins both planned", S, "            if byKey[k] != nil { skipped += 1; continue }\n", ""),
    ("a hostile held name held", S, "for n in names where SyncPaths.valid(n, depth: depth) && out.count < SyncPolicy.maxEntries", "for n in names where out.count < SyncPolicy.maxEntries"),
    ("held names past 1,000", S, "for n in names where SyncPaths.valid(n, depth: depth) && out.count < SyncPolicy.maxEntries", "for n in names where SyncPaths.valid(n, depth: depth)"),
    # The plan.
    ("a held file planned", S, "        for k in held { cover(k) }\n", ""),
    ("a held name free for a conflict's copy", S, "let keys = Set(mac.keys).union(dev.keys).union(base.keys).union(held).sorted", "let keys = Set(mac.keys).union(dev.keys).union(base.keys).sorted"),
    ("the device's held files ignored", S, "let held = heldKeys(macHeld, depth: depth).union(heldKeys(deviceHeld, depth: depth))", "let held = heldKeys(macHeld, depth: depth)"),
    ("the Mac's held files ignored", S, "let held = heldKeys(macHeld, depth: depth).union(heldKeys(deviceHeld, depth: depth))", "let held = heldKeys(deviceHeld, depth: depth)"),
    ("a file and a folder of one name planned", S, "m.isFolder != d.isFolder { cover(k); p.clashes += 1 }", "m.isFolder != d.isFolder { p.clashes += 1 }"),
    ("translate keeps the sender's folder names", S, "if i < ps.count - 1, let f = other[key], f.isFolder { out.append(SyncPaths.last(f.name)) } else { out.append(part) }", "out.append(part)"),
    ("removed though changed since", S, "if let b, b == m.sha256 { macRemoves.append(SyncStep(.remove, m.name, sha256: m.sha256)) }",
     "if b != nil { macRemoves.append(SyncStep(.remove, m.name, sha256: m.sha256)) }"),
    ("the device removes though changed since", S, "if let b, b == d.sha256 { devRemoves.append(SyncStep(.remove, d.name, sha256: d.sha256)) }",
     "if b != nil { devRemoves.append(SyncStep(.remove, d.name, sha256: d.sha256)) }"),
    ("a deletion never follows", S, "if let b, b == m.sha256 { macRemoves.append(SyncStep(.remove, m.name, sha256: m.sha256)) }",
     "if false, let b, b == m.sha256 { macRemoves.append(SyncStep(.remove, m.name, sha256: m.sha256)) }"),
    ("the device's edit lost to the Mac's old copy", S, "if let b, b == m.sha256 { pull(d, name: d.name, target: m.name, base: m.sha256); continue }",
     "if let b, b == m.sha256 { push(m, target: d.name, base: d.sha256); continue }"),
    ("the Mac's edit lost to the device's old copy", S, "if let b, b == d.sha256 { push(m, target: d.name, base: d.sha256); continue }",
     "if let b, b == d.sha256 { pull(d, name: d.name, target: m.name, base: m.sha256); continue }"),
    ("a pull's base dropped", S, "pull(d, name: d.name, target: m.name, base: m.sha256); continue", "pull(d, name: d.name, target: m.name, base: nil); continue"),
    ("a push onto the Mac's name, not the device's", S, "push(m, target: d.name, base: d.sha256); continue", "push(m, target: m.name, base: d.sha256); continue"),
    ("a conflict: the Mac's copy wins alone", S, "                devRenames.append(SyncStep(.rename, d.name, to: c, sha256: d.sha256))\n                pull(d, name: c, target: translate(c, into: mac), base: nil)\n", ""),
    ("a conflict: the device's copy not renamed", S, "                devRenames.append(SyncStep(.rename, d.name, to: c, sha256: d.sha256))\n", ""),
    ("agreed not recorded", S, "if m.sha256 == d.sha256 { newBase[k] = m.sha256; continue }", "if m.sha256 == d.sha256 { continue }"),
    ("both gone not forgotten", S, "            case (nil, nil):\n                newBase[k] = nil", "            case (nil, nil):\n                break"),
    ("folders on both not agreed", S, "                case (_?, _?):\n                    newBase[k] = mark", "                case (_?, _?):\n                    break"),
    ("a folder new on the Mac never made", S, "} else { devWants.append(translate(m.name, into: dev)) }", "} else { }"),
    ("a folder new on the device never made", S, "} else { macWants.append(translate(d.name, into: mac)) }", "} else { }"),
    ("a folder deleted on the device made again", S, "} else { devWants.append(translate(m.name, into: dev)) }", "}; devWants.append(translate(m.name, into: dev))"),
    ("a folder deleted on the device never removed", S, "if let step = removal(k, mac, moved: macMoved) { macFolderRemoves.append(step); cover(k) }", "if false { }"),
    ("what a removed folder holds removed one by one too", S, "if let step = removal(k, mac, moved: macMoved) { macFolderRemoves.append(step); cover(k) }",
     "if let step = removal(k, mac, moved: macMoved) { macFolderRemoves.append(step) }"),
    ("a folder deleted on the Mac never removed", S, "if let step = removal(k, dev, moved: devMoved) { devFolderRemoves.append(step); cover(k) }", "if false { }"),
    ("a folder removed whole though something in it changed", S,
     "guard !handled.contains(j), e.isFolder ? base[j] == mark && e.leftOut != true : base[j] == e.sha256 else { return nil }", "guard !handled.contains(j) else { return nil }"),
    ("a folder removed whole though one in it holds something left out", S,
     "guard !handled.contains(j), e.isFolder ? base[j] == mark && e.leftOut != true : base[j] == e.sha256 else { return nil }",
     "guard !handled.contains(j), e.isFolder ? base[j] == mark : base[j] == e.sha256 else { return nil }"),
    ("a folder removed whole though it holds something left out", S,
     "guard let f = side[k], f.leftOut != true, !held.contains(where: { SyncPaths.inside($0, k) }) else { return nil }\n            var stays",
     "guard let f = side[k], !held.contains(where: { SyncPaths.inside($0, k) }) else { return nil }\n            var stays"),
    ("a folder removed whole though it holds a file held back", S,
     "guard let f = side[k], f.leftOut != true, !held.contains(where: { SyncPaths.inside($0, k) }) else { return nil }\n            var stays",
     "guard let f = side[k], f.leftOut != true else { return nil }\n            var stays"),
    ("what moves out counted as staying", S, "                if moved.contains(j) { anyMoved = true; continue }\n", ""),
    ("an emptied folder never pruned", S, "stays == 0 && anyMoved ? .prune : .remove", ".remove"),
    ("a removal's digest with what moves out", S, "sha256: digest(k, side, less: moved), folder: true)", "sha256: digest(k, side), folder: true)"),
    ("a folder renamed into one that holds other things", S, "guard let a = gone[shape(b, other)]?.first(where:", "guard let a = gone.values.joined().sorted().first(where:"),
    ("folders matched inner first", S, "            for b in new where !handled.contains(b) {\n                guard let a = gone[", "            for b in new.reversed() where !handled.contains(b) {\n                guard let a = gone["),
    ("a folder renamed whole though it holds something left out", S,
     "where base[k] == mark && renamer[k]?.isFolder == true && other[k] == nil && whole(k, renamer) {",
     "where base[k] == mark && renamer[k]?.isFolder == true && other[k] == nil {"),
    ("each new folder against each gone one, worked out anew", S, "guard let a = gone[shape(b, other)]?.first(where: { !handled.contains($0) &&",
     "guard let a = gone.values.joined().sorted().first(where: { shape($0, renamer) == shape(b, other) && !handled.contains($0) &&"),
    ("listings as fast as they come", S, "        return max(0, listSpacing - (now - last))", "        return 0"),
    ("a clock set back holds listings up", S, "        guard let last, now >= last else { return 0 }", "        guard let last else { return 0 }"),
    # The version a file replaces.
    ("the replaced version lost", D, "            let keep = keepsOld(name, base, at: time) ? away : nil\n", "            let keep: ((URL) throws -> Void)? = nil\n"),
    ("every step of an edit kept", D, "        return time - c.at >= Self.oneEdit\n", "        return true\n"),
    ("a version from the other side never kept", D, "        return time - c.at >= Self.oneEdit\n", "        return false\n"),
    ("what was made here lost within the ten minutes", D, "        guard let c = came[SyncPaths.key(name)], c.sha256 == base else { return true }", "        guard let c = came[SyncPaths.key(name)] else { return true }"),
    ("one edit of an hour", D, "    public static let oneEdit: Double = 600", "    public static let oneEdit: Double = 3600"),
    ("a version saved in that moment lost", D, "                done = Self.sha256(of: staged) == base && (keep.map", "                done = (keep.map"),
    ("one saved in the moment of a step of an edit lost", D, "            if move(RENAME_SWAP) {\n                afterSwap?()\n", "            if keep == nil { done = move(0) } else if move(RENAME_SWAP) {\n"),
    ("a step's old version left where the received file was staged", D, " ?? (unlink(staged.path) == 0))", " ?? true)"),
    ("replaced though nowhere to keep it", D, "let back = move(RENAME_SWAP), left", "let back = false, left"),
    ("the newest of two saved in that moment lost", D, "let away, left != sha256 {", "let away, false, left != sha256 {"),
    ("the one before it left in the newest's place", D, "                        if back, left != nil { _ = move(RENAME_SWAP) }\n", ""),
    ("a received file that cannot be read put over what was saved", D, "if back, left != nil {", "if back {"),
    ("the replaced version by its staging name", D, "        let named = folder.appendingPathComponent(name)", "        let named = folder.appendingPathComponent(url.lastPathComponent)"),
    ("its folder left behind", D, "        defer { rmdir(folder.path) }\n", ""),
    ("a renamed folder's items not moved out", S, "moved.insert(a); for j in under(a) { moved.insert(j) }", "moved.insert(a)"),
    ("a renamed file not moved out", S, "handled.insert(a); handled.insert(b); moved.insert(a)", "handled.insert(a); handled.insert(b)"),
    ("folders renamed on the device never followed", S, "        folderRenames(renamer: mac, other: dev, into: &macRenames, moved: &macMoved)\n", ""),
    ("a rename on the device not followed", S, "renames(renamer: mac, other: dev, into: &macRenames, moved: &macMoved)", "renames(renamer: mac, other: dev, into: &devRenames, moved: &devMoved)"),
    ("a rename on the Mac done on the Mac", S, "renames(renamer: dev, other: mac, into: &devRenames, moved: &devMoved)", "renames(renamer: dev, other: mac, into: &macRenames, moved: &macMoved)"),
    ("a rename matched twice", S, "guard var list = newByHash[h], let b = list.first(where: { !handled.contains($0) }) else { continue }\n                list.removeAll { $0 == b }\n                newByHash[h] = list\n",
     "guard let list = newByHash[h], let b = list.first else { continue }\n"),
    ("a rename though the other copy changed", S, "guard let h = base[a], h != mark, other[a] == nil, let f = renamer[a], !f.isFolder, f.sha256 == h else { continue }",
     "guard let h = base[a], h != mark, other[a] == nil, let f = renamer[a], !f.isFolder else { continue }"),
    ("no folder made for a file sent to the device", S, "            if let parent = SyncPaths.parent(target) { devWants.append(parent) }\n", ""),
    ("no folder made for a file from the device", S, "            if let parent = SyncPaths.parent(target) { macWants.append(parent) }\n", ""),
    ("no folder made for the Mac's rename", S, "        for s in macRenames { if let to = s.to, let parent = SyncPaths.parent(to) { macWants.append(parent) } }\n", ""),
    ("no folder made for the device's rename", S, "        for s in devRenames { if let to = s.to, let parent = SyncPaths.parent(to) { devWants.append(parent) } }\n", ""),
    ("a folder made where one is", S, "if side[key] == nil, made[key] == nil { made[key] = prefix }", "if made[key] == nil { made[key] = prefix }"),
    ("folders made children first", S, ".sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }.map { SyncStep(.make", ".sorted { $1.utf8.lexicographicallyPrecedes($0.utf8) }.map { SyncStep(.make"),
    ("the Mac's folders made after its renames", S, "        p.mac = macMakes + macRenames + macRemoves + macFolderRemoves\n", "        p.mac = macRenames + macMakes + macRemoves + macFolderRemoves\n"),
    ("the Mac's folders removed before its renames", S, "        p.mac = macMakes + macRenames + macRemoves + macFolderRemoves\n", "        p.mac = macMakes + macFolderRemoves + macRenames + macRemoves\n"),
    ("the device's folders made after its renames", S, "        var steps = devMakes + devRenames + devRemoves + devFolderRemoves + sends\n", "        var steps = devRenames + devMakes + devRemoves + devFolderRemoves + sends\n"),
    ("sends before the removals", S, "        var steps = devMakes + devRenames + devRemoves + devFolderRemoves + sends\n", "        var steps = sends + devMakes + devRenames + devRemoves + devFolderRemoves\n"),
    ("the device's steps past one message", S, "            if bytes > FileTransfer.maxPayload { break }\n", ""),
    ("a send cut, its pull kept", S, "                if s.knownOp == .send { p.pull.removeAll { $0.name == s.name } }\n", ""),
    ("a step cut, never counted", S, "                p.later += 1\n                if s.knownOp == .send", "                if s.knownOp == .send"),
    ("501 files in one round", S, "guard p.push.count < FilePolicy.maxFiles,", "guard p.push.count <= FilePolicy.maxFiles,"),
    # Who, when.
    ("the Mac's switch never asked", S, "        guard on else { return .off }\n        guard (helloSync", "        guard (helloSync"),
    ("an unpaired device's listing taken", S, "        guard paired else { return .notPaired }\n        guard !locked else { return .locked }\n        guard !roundRunning",
     "        guard !locked else { return .locked }\n        guard !roundRunning"),
    ("a locked Mac syncs", S, "        guard !locked else { return .locked }\n        guard !roundRunning", "        guard !roundRunning"),
    ("two rounds at once", S, "        guard !roundRunning else { return .busy }\n", ""),
    ("the device lists before kind 16 says paired", S, "!locked && sessionPaired == true", "!locked && sessionPaired != false"),
    ("folders with a peer of generation 1", S, "(peer ?? 0) >= folders ? SyncPaths.maxDepth : 1", "(peer ?? 0) >= generation ? SyncPaths.maxDepth : 1"),
    ("the round's depth by the listing alone", S, "        min(depth(peer: hello), max(1, min(listed ?? 1, SyncPaths.maxDepth)))", "        max(1, min(listed ?? 1, SyncPaths.maxDepth))"),
    ("a listing without a depth read as deep", S, "max(1, min(listed ?? 1, SyncPaths.maxDepth))", "max(1, min(listed ?? SyncPaths.maxDepth, SyncPaths.maxDepth))"),
    ("a device's file the plan never asked for taken", S, "guard let m = byName[f.name], f.size == m.size, f.sha256 == m.sha256, used.insert(m.name).inserted else { return nil }",
     "guard let m = byName[f.name] ?? pull.first, used.insert(f.name).inserted else { return nil }"),
    ("a device's file of other bytes taken", S, "guard let m = byName[f.name], f.size == m.size, f.sha256 == m.sha256,", "guard let m = byName[f.name], f.size == m.size,"),
    ("the Mac's offer taken with the switch off", S, "        guard on, listed else { return nil }\n        var out", "        guard listed else { return nil }\n        var out"),
    ("the Mac's path taken by the device", S, "guard SyncPaths.valid(f.name, depth: depth), keys.insert", "guard keys.insert"),
    ("the Mac's path taken at any depth", S, "guard SyncPaths.valid(f.name, depth: depth), keys.insert", "guard SyncPaths.valid(f.name, depth: SyncPaths.maxDepth), keys.insert"),
    ("a bad base taken by the device", S, "            if let base, !SyncNames.validHash(base) { return nil }\n", ""),
    ("the same plan loops", S, "recent.count >= sameRounds - 1 && recent.suffix", "recent.count >= sameRounds && recent.suffix"),
    # The words.
    ("a name in the log", S, "        n(p.push.count, \"file to the device\", \"files to the device\")",
     "        n(p.push.count, \"file to the device\", \"files to the device\"); parts += p.push.map(\\.name)"),
    ("a folder to the Trash not counted", S, "        n(count(p.mac, .remove, folder: true), \"folder to the Trash\", \"folders to the Trash\")\n", ""),
    ("a folder to the Trash counted as a file", S, "        n(count(p.mac, .remove, folder: false), \"file to the Trash\", \"files to the Trash\")\n",
     "        n(p.mac.filter { $0.op == \"remove\" }.count, \"file to the Trash\", \"files to the Trash\")\n"),
    ("a folder removed on the device not counted", S, "        n(count(p.device, .remove, folder: true), \"folder removed on the device\", \"folders removed on the device\")\n", ""),
    ("folders made not counted", S, "        n(count(p.device, .make, folder: false), \"folder made on the device\", \"folders made on the device\")\n", ""),
    ("the unreadable files never said", S, "            if unread > 0 {\n", "            if unread > 99 {\n"),
    ("the unread count dropped by the state", S, "        if let skipped { return .inSync(skipped: skipped, unread: unread, folders: folders) }", "        if let skipped { return .inSync(skipped: skipped, folders: folders) }"),
    ("the folders' line for a Mac that takes them never said", S, "        let folders = SyncPolicy.depth(peer: hostSync) > 1", "        let folders = false"),
    ("the Mac's switch before an older Mac", S, "        guard let hostSync else { return hostVersion == nil ? nil : .older }",
     "        guard let hostSync else { return hostVersion == nil ? nil : .macOff }"),
    # The disk.
    ("a link followed by the Mac's looks", D, "            guard lstat(path, &st) == 0 else { missing = errno == ENOENT; return nil }",
     "            guard stat(path, &st) == 0 else { missing = errno == ENOENT; return nil }"),
    ("a link read as a file by the device's looks", D, "        case .typeSymbolicLink?: kind = .link", "        case .typeSymbolicLink?: kind = .file"),
    ("a link resolved by the device's looks", D, "do { a = try FileManager.default.attributesOfItem(atPath: path) }",
     "do { a = try FileManager.default.attributesOfItem(atPath: (path as NSString).resolvingSymlinksInPath) }"),
    ("a step through a link on the way", D, "            let next = openat(fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)",
     "            let next = openat(fd, part, O_RDONLY | O_DIRECTORY | O_CLOEXEC)"),
    ("a link to a file opened", D, "        return openat(pfd, SyncPaths.last(rel), O_RDONLY | O_NOFOLLOW | O_CLOEXEC)", "        return openat(pfd, SyncPaths.last(rel), O_RDONLY | O_CLOEXEC)"),
    ("a hidden item listed", D, "            for name in names where name.utf8.first != UInt8(ascii: \".\") {\n                if l.overflow { break }",
     "            for name in names {\n                if l.overflow { break }"),
    ("a folder too deep or a package listed", D, "                    guard SyncPaths.validFolder(rel, depth: depth) else { l.skipped += 1; leftOut = true; continue }",
     "                    guard SyncPaths.valid(rel, depth: depth) else { l.skipped += 1; leftOut = true; continue }"),
    ("a folder's left-out never said", D, "                    if inside { l.entries[index].leftOut = true }", "                    _ = inside"),
    ("251 folders listed", D, "l.folders < SyncPolicy.maxFolders else { l.overflow = true; break }", "l.folders <= SyncPolicy.maxFolders else { l.overflow = true; break }"),
    ("an alias listed", D, "                case .alias:\n                    live.insert(rel)\n                    l.skipped += 1; leftOut = true",
     "                case .alias:\n                    live.insert(rel)\n                    l.entries.append(SyncEntry(name: rel, size: m.size, sha256: \"alias\"))"),
    ("no alias ever seen", D, "        return a.count == 12 && a[0..<4]", "        return false && a[0..<4]"),
    ("a stale hash from the cache", D, "        if let key, let c = cache[rel], c.stamp == key { return c.read }", "        if let key, let c = cache[rel] { _ = key; return c.read }"),
    ("an unreadable file left out as if gone", D, "                case .unreadable:\n                    l.unreadable += 1; l.held.append(rel); leftOut = true",
     "                case .unreadable:\n                    l.unreadable += 1; leftOut = true"),
    ("an unreadable file stops the round", D, "        public var complete: Bool { !overflow && !unknown }", "        public var complete: Bool { unreadable == 0 && !overflow && !unknown }"),
    ("more than 1,000 items complete", D, "        public var complete: Bool { !overflow && !unknown }", "        public var complete: Bool { !unknown }"),
    # What cannot be read is not known, never empty (2026-12-25).
    ("the Sill Folder unreadable read as empty", D, "        public var complete: Bool { !overflow && !unknown }", "        public var complete: Bool { !overflow }"),
    ("an unreadable Sill Folder never said", D, "        l.unknown = walk(nil, level: 0) == nil\n", "        _ = walk(nil, level: 0)\n"),
    ("an unreadable folder read as emptied", D, "            guard let names = self.names(in: dir) else { return nil }\n            var keys", "            let names = self.names(in: dir) ?? []\n            var keys"),
    ("an unreadable folder left out as if gone", D, "                        l.entries.remove(at: index)\n                        l.unreadable += 1; l.held.append(rel); leftOut = true",
     "                        l.entries.remove(at: index)\n                        l.unreadable += 1; leftOut = true"),
    ("an unreadable folder listed as empty beside it", D, "                        l.entries.remove(at: index)\n", ""),
    ("the folder an unreadable one is in removed whole", D, "                        l.entries.remove(at: index)\n                        l.unreadable += 1; l.held.append(rel); leftOut = true",
     "                        l.entries.remove(at: index)\n                        l.unreadable += 1; l.held.append(rel)"),
    ("an item that cannot be looked at left out as if gone", D, "                    l.unreadable += 1; l.held.append(rel); leftOut = true\n                    continue\n",
     "                    l.unreadable += 1; leftOut = true\n                    continue\n"),
    ("a read that fails half way taken for its end", D, "        guard errno == 0 else { return nil }\n        return found", "        return found"),
    ("an unreadable folder's digest that of an empty one", D, "            guard let names = self.names(in: dir) else { clean = false; return }", "            let names = self.names(in: dir) ?? []"),
    ("a folder that cannot be read looks unchanged", D, "else { h.combine(false); return }", "else { return }"),
    ("a file over 2 GB left out as if gone", D, "guard m.size <= SyncPolicy.maxFileBytes else { l.skipped += 1; l.held.append(rel); leftOut = true; continue }",
     "guard m.size <= SyncPolicy.maxFileBytes else { l.skipped += 1; leftOut = true; continue }"),
    ("a file over 2 GB read", D, "                guard m.size <= SyncPolicy.maxFileBytes else { l.skipped += 1; l.held.append(rel); leftOut = true; continue }\n", ""),
    ("a held file past 1,000", D, "                guard l.entries.count + l.held.count < SyncPolicy.maxEntries else { l.overflow = true; break }\n                guard m.size",
     "                guard l.entries.count < SyncPolicy.maxEntries else { l.overflow = true; break }\n                guard m.size"),
    ("a folder's digest with an alias in it", D, "                    guard m.size <= SyncPolicy.maxFileBytes, case .sha(let sha) = read(r, m) else { clean = false; return }",
     "                    guard m.size <= SyncPolicy.maxFileBytes, case .sha(let sha) = read(r, m) else { continue }"),
    ("a folder's digest with a link in it", D, "                default:\n                    clean = false; return", "                default:\n                    break"),
    ("a folder's digest with one too deep in it", D, "                    guard SyncPaths.validFolder(r, depth: SyncPaths.maxDepth) else { clean = false; return }\n", ""),
    ("a folder made past 250", D, "guard folders < SyncPolicy.maxFolders, mkdirat", "guard mkdirat"),
    ("a folder already there not there", D, "        if meta(path(rel))?.kind == .folder { return true }\n", ""),
    ("a package made", D, "        guard SyncPaths.validFolder(rel, depth: SyncPaths.maxDepth) else { return false }\n        let pfd", "        guard SyncPaths.valid(rel, depth: SyncPaths.maxDepth) else { return false }\n        let pfd"),
    ("a second removed file over the first", D, "        guard let name = FileNames.unique(url.lastPathComponent, taken: { n in\n            (try? fm.attributesOfItem(atPath: folder.appendingPathComponent(n).path)) != nil\n        })",
     "        guard let name = Optional(url.lastPathComponent), FileNames.unique(name, taken: { _ in false }) != nil"),
    ("a rename's target unchecked", D, ["guard isFolder ? SyncPaths.validFolder(to, depth: SyncPaths.maxDepth) : SyncPaths.valid(to, depth: SyncPaths.maxDepth),\n              ", ", state(to) == .none else"],
     ["guard ", " else"]),
    ("a folder renamed to a package's name", D, "guard isFolder ? SyncPaths.validFolder(to, depth: SyncPaths.maxDepth) : SyncPaths.valid(to, depth: SyncPaths.maxDepth),",
     "guard SyncPaths.valid(to, depth: SyncPaths.maxDepth),"),
    ("a rename of a changed item", D, "              holds(name, sha256, folder: isFolder), state(to) == .none else { return false }", "              state(to) == .none else { return false }"),
    ("a removal of a changed item", D, "        guard holds(name, sha256, folder: isFolder) else { return false }\n        do { try away", "        do { try away"),
    ("a folder's digest never read again", D, "        isFolder ? folderDigest(rel) == sha256 : state(rel) == .file(sha256)", "        isFolder ? true : state(rel) == .file(sha256)"),
    ("a prune of what changed", D, "        guard holds(name, sha256, folder: true) else { return false }\n        let pfd = openParent(name)", "        let pfd = openParent(name)"),
    ("an emptied folder to the bin", D, "        if unlinkat(pfd, SyncPaths.last(name), AT_REMOVEDIR) != 0 {", "        if true {"),
    ("a prune that does not say folder done", D, "        case .prune?: return s.isFolder && prune(", "        case .prune?: return prune("),
    ("placed over what the plan did not see", D, "if let base { guard now == .file(base) else { return false } } else", "if let base { _ = base } else"),
    ("a place's checks skipped", D, "        guard SyncPaths.valid(name, depth: SyncPaths.maxDepth), !Self.isAlias(staged) else { return false }\n        let now = state(name)",
     "        guard !Self.isAlias(staged) else { return false }\n        let now = State.none"),
    ("an alias placed", D, "        guard SyncPaths.valid(name, depth: SyncPaths.maxDepth), !Self.isAlias(staged) else { return false }",
     "        guard SyncPaths.valid(name, depth: SyncPaths.maxDepth) else { return false }"),
    ("the token new at each read", D, "            if n > 0, let s = String(bytes: buf[0..<n], encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),",
     "            if n < 0, let s = String(bytes: buf[0..<n], encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),"),
    # The Mac's finish.
    ("finishSync keeps other bytes", FS, "        try seal(s, size: size, sha256: sha256, device: device)\n        return disk.place",
     "        close(s.fd); s.fd = -1\n        return disk.place"),
    ("finishSync ignores the base", FS, "        return disk.place(s.url, as: name, base: base, sha256: sha256, away: away)", "        return disk.place(s.url, as: name, base: nil) || disk.place(s.url, as: name, base: base) || true"),
    ("finishSync keeps nothing of what it replaces", FS, "        return disk.place(s.url, as: name, base: base, sha256: sha256, away: away)", "        return disk.place(s.url, as: name, base: base, sha256: sha256)"),
]


def part(args):
    """One worker's share, its lines printed as they come; returns how many it caught."""
    import io, re, contextlib
    i, n, root = args
    seen = io.StringIO()

    class Tee:
        def write(self, text):
            sys.__stdout__.write(text); seen.write(text); return len(text)

        def flush(self):
            sys.__stdout__.flush()

    with contextlib.redirect_stdout(Tee()):
        module.mutate("folder-sync", M[i::n], root)
    found = re.findall(r"(\d+) of (\d+) mutants caught", seen.getvalue())
    return int(found[-1][0]) if found else 0


if __name__ == "__main__":
    root = sys.argv[1]
    jobs = next((int(a.split("=", 1)[1]) for a in sys.argv[2:] if a.startswith("--jobs=")), 2)
    if jobs <= 1:
        sys.exit(0 if module.mutate("folder-sync", M, root) else 1)
    with ProcessPoolExecutor(jobs) as ex:
        caught = sum(ex.map(part, [(i, jobs, root) for i in range(jobs)]))
    # Each worker printed its own count above; this line is the run's, the one run_mutants reads.
    print(f"{caught} of {len(M)} mutants caught")
    sys.exit(0 if caught == len(M) else 1)
