"""Mutants of the names rules (docs/names-plan.md): each must compile and make names/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
S = "Sources/StreamProtocol/NameRules.swift"
H = "Sources/SillHost/DeviceNames.swift"
I = "iOSClient/Names.swift"
W = "Sources/StreamProtocol/Compatibility.swift"
V = "Sources/StreamProtocol/Viewport.swift"
P = "Sources/SillHost/HostIdentity.swift"
T = "Sources/StreamProtocol/SafeText.swift"
G = "Sources/StreamProtocol/DeviceSymbol.swift"
M = [
    # Each device's own front
    ("an iPhone SE without its Home button", G, "case (...10, _), (12, 8), (14, 6): return .homeButton", "case (...10, _), (12, 8): return .homeButton"),
    ("an iPhone 16e with an island", G, "case (11...14, _), (17, 5), (18, 5): return .notch", "case (11...14, _), (18, 5): return .notch"),
    ("the Duo any iPhone", G, "        case (19, 4): return .duo\n", ""),
    ("the Duo's closed symbol when open", G, 'open ? "iphone.duo.open.portrait" : "iphone.duo"', '"iphone.duo"'),
    ("an iPad with no Home button", G, "case ...7, 11, 12: return .padHomeButton", "case ...7: return .padHomeButton"),
    ("a chosen name decides", G, "front(model ?? word)", "front(word)"),
    ("a later iPhone drawn as an iPad", G, '? "iphone" : "ipad"', '? "ipad" : "ipad"'),
    # A pairing ask, and the window order's key
    ("an ask's own name bare", H, '        if let n = NameRules.own(own) { return "\\u{201C}\\(n)\\u{201D}" }', '        if let n = NameRules.own(own) { return n }'),
    ("an ask's model word in quotes", H, '        if w != "Device" { return w }', '        if w != "Device" { return "\\u{201C}\\(w)\\u{201D}" }'),
    ("the ask's line: \"the\" before a name", H, 'asker.hasPrefix("\\u{201C}") ? asker : String(localized: "the \\(asker)")', 'String(localized: "the \\(asker)")'),
    ("the order by name though pinned", I, '        if let macID, !macID.isEmpty { return "Sill.windowOrder.id." + macID }\n', ''),
    ("the order before names never read", I, '        return own == byName ? [own] : [own, byName]', '        return [own]'),
    ("the Mac renamed: its order loaded afresh", I, '    static func loads(was: String, now: String) -> Bool { was.isEmpty && !now.isEmpty }',
     '    static func loads(was: String, now: String) -> Bool { !now.isEmpty }'),
    # The row of a Mac renamed while a device streams
    ("row: by its name alone, as before", I, '            if let row = its.first(where: { $0.name == known }) ?? its.first(where: { $0.name == said }) ?? its.first { return (row.name, true) }\n', ''),
    ("row: moved off a name still listed", I, 'its.first(where: { $0.name == known }) ?? its.first', 'its.first'),
    ("row: any new row before the one it calls itself", I, ' ?? its.first(where: { $0.name == said }) ?? its.first {', ' ?? its.first {'),
    ("row: only under the names it is known by", I, ' ?? its.first(where: { $0.name == said }) ?? its.first {', ' ?? its.first(where: { $0.name == said }) {'),
    ("row: another saved Mac's taken", I, '        let open = rows.filter { $0.macID == nil }', '        let open = rows'),
    ("row: a session with no saved key loses its row", I, '        if pinned == nil, rows.contains(where: { $0.name == known }) { return (known, false) }\n', ''),
    ("row: a pinned session on another's row", I, '        if pinned == nil, rows.contains', '        if rows.contains'),
    ("row: the name it gives itself not looked for", I, '        if !said.isEmpty, open.contains(where: { $0.name == said }) { return (said, false) }\n', ''),
    ("row: a list with no name", I, '        if !said.isEmpty, open', '        if open'),
    # An emoji of joined parts
    ("joins: none kept, as before", T, "            inRow += 1\n            return true\n", "            return false\n"),
    ("joins: every joiner kept", T, "guard before >= 0, Self.part(all[before]), i + 1 < all.count, Self.part(all[i + 1]), inRow < Self.most else { return false }", "guard before >= 0 else { return false }"),
    ("joins: before anything", T, "i + 1 < all.count, Self.part(all[i + 1]), inRow", "inRow"),
    ("joins: after anything", T, "guard before >= 0, Self.part(all[before]), i + 1", "guard before >= 0, i + 1"),
    ("joins: no end to them", T, ", inRow < Self.most else", " else"),
    ("joins: two at most", T, "static let most = 3", "static let most = 2"),
    ("joins: counted over the whole name", T, "                else if Self.part(s), i > 0, all[i - 1].value != Self.joiner { inRow = 0 }   // the next emoji begins\n", ""),
    ("joins: not after a skin tone or a picture mark", T, "            while before >= 0, Self.modifies(all[before]) { before -= 1 }\n", ""),
    ("joins: digits and (c) count as emoji", T, "s.value >= 0x203C && s.properties.isEmoji", "s.properties.isEmoji"),
    ("joins: a skin tone counts as an emoji", T, " && !s.properties.isEmojiModifier }", " }"),
    ("joins: Scotland's flag black", T, "                tagsUntil = i + 1 + tags.count\n", ""),
    ("joins: tags without their end", T, " + [0xE007F] }", " }"),
    # NameRules
    ("clean: no NFC", S, "let composed = label.precomposedStringWithCanonicalMapping", "let composed = label"),
    ("macName: no 63-byte cut", S, "        while name.utf8.count > bonjourBytes { name.removeLast() }\n", ""),
    ("macName: 64 bytes", S, "public static let bonjourBytes = 63", "public static let bonjourBytes = 64"),
    ("macName: a space left at the end of a cut", S, "        while name.last == \" \" { name.removeLast() }\n", ""),
    ("own: the device word counts as a name", S,
     "        if deviceWords.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { return nil }\n", ""),
    ("own: the device word only in its own case", S, "$0.caseInsensitiveCompare(name) == .orderedSame", "$0 == name"),
    # The wire
    ("Hello's init drops the name", W, "        self.files = files\n        self.name = name\n", "        self.files = files\n"),
    ("ClientStats' init drops the name", V, "        self.recording = recording\n        self.name = name\n", "        self.recording = recording\n"),
    ("PairedDevice.renamed always written", P, ["    package var renamed: Bool?\n", "        self.renamed = renamed\n"],
     ["    package var renamed: Bool = false\n", "        self.renamed = renamed ?? false\n"]),
    # DeviceNames
    ("isRenamed: a 0.6.x rename forgotten", H, "d.renamed ?? (d.model == nil)", "d.renamed ?? false"),
    ("shown: the Mac's name loses to the device's", H, "        if isRenamed(d), !d.name.isEmpty { return d.name }\n", ""),
    ("heard: from an unpaired key", H, "        guard paired, let raw else { return .silent }", "        guard let raw else { return .silent }"),
    ("heard: no key clears the name", H, "        guard paired, let raw else { return .silent }\n        return .named(NameRules.own(raw))",
     "        guard paired else { return .silent }\n        return .named(NameRules.own(raw))"),
    ("hearing: overwrites the Mac's name", H, "        if n.renamed != true { n.name = n.ownName ?? word(model: n.model) }",
     "        n.name = n.ownName ?? word(model: n.model)"),
    ("hearing: a record from before not judged before its model comes", H, "        if n.renamed == nil { n.renamed = isRenamed(d) }\n", ""),
    ("hearing: replaces a model", H, "        if n.model == nil, let id = modelID", "        if let id = modelID"),
    ("renaming: drops the model (as 0.6.x)", H, "        n.name = clean\n        n.renamed = true\n", "        n.name = clean\n        n.renamed = true\n        n.model = nil\n"),
    ("repaired: the Mac's name for it forgotten", H, "        if let old, isRenamed(old) {", "        if let old, old.renamed == true && old.model == nil {"),
    ("repaired: the cable forgotten", H, "        n.cableDevice = old?.cableDevice ?? new.cableDevice", "        n.cableDevice = new.cableDevice"),
    ("usingOwn: keeps renamed", H, "        n.renamed = false\n        n.name = NameRules.own(d.ownName)", "        n.name = NameRules.own(d.ownName)"),
    ("callsItself: also when it is the same name", H, "let own = NameRules.own(d.ownName), own != d.name else", "let own = NameRules.own(d.ownName) else"),
    ("distinct: no key for two of one model", H, "            if sameAfterModel { t += \" \\u{00B7} \\(item.key)\" }\n", ""),
    ("short: a chosen name cut too", H, "        guard name == model else { return name }\n", ""),
    ("symbol: from the name", H, "(model ?? name).localizedCaseInsensitiveContains", "name.localizedCaseInsensitiveContains"),
    ("every change of a name counts", H, "        last.map { now < $0 || now - $0 >= hearEvery } ?? true", "        true"),
    ("a first change waits", H, "        last.map { now < $0 || now - $0 >= hearEvery } ?? true", "        last.map { now < $0 || now - $0 >= hearEvery } ?? false"),
    ("writeDelay: never waits", H, "        return max(0, writeEvery - (now - lastWrite))", "        return 0"),
    ("short: any name cut at its first parenthesis", H, "        guard inside.hasPrefix(word), inside.dropFirst(word.count).first.map({ $0.isASCII && $0.isNumber }) == true else { return name }\n", "        _ = inside\n"),
    ("short: a chosen name before a model cut", H, "guard inside.hasPrefix(word), inside.dropFirst(word.count).first", "guard inside.dropFirst(word.count).first"),
    ("short: a word before the same word cut", H, ".first.map({ $0.isASCII && $0.isNumber }) == true else { return name }", " != \"\" else { return name }"),
    ("short: a model description whole", H, "        return String(word)\n", "        return name\n"),
    ("renaming: Return on an unchanged name a rename", H, "        if !isRenamed(d), clean == NameRules.clean(shown(d)) { return nil }\n", ""),
    ("renaming: the Mac's own name again refused", H, "        if !isRenamed(d), clean == NameRules.clean(shown(d)) { return nil }\n", "        if clean == NameRules.clean(shown(d)) { return nil }\n"),
    ("clash: said while a rename is on its way", H, "registered != wanted, numbered(registered, of: wanted) else", "registered != wanted else"),
    ("clash: any word in parentheses a number", H, "        guard !number.isEmpty, number.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }\n", "        _ = number\n"),
    ("clash: another name's number", H, "return base == wanted || (wanted.utf8.count > 56 && !base.isEmpty && wanted.hasPrefix(base))", "return !base.isEmpty"),
    ("clash: a short name's beginning", H, "(wanted.utf8.count > 56 && !base.isEmpty", "(!base.isEmpty"),
    ("clash: a long name's number missed", H, "return base == wanted || (wanted.utf8.count > 56 && !base.isEmpty && wanted.hasPrefix(base))", "return base == wanted"),
    ("clash: also when the names agree", H, "guard let registered, registered != wanted, numbered", "guard let registered, numbered"),
    # CustomDeviceName and MacTitles
    ("sent: to an unpinned session too (#199 as it was)", I, "pinned ? (own(stored: stored) ?? \"\") : nil", "own(stored: stored) ?? \"\""),
    ("sent: nothing for none on a pinned session", I, "pinned ? (own(stored: stored) ?? \"\") : nil", "pinned ? own(stored: stored) : nil"),
    ("committed: stored uncleaned", I, "        let clean = NameRules.clean(draft)\n", "        let clean = draft\n"),
    ("row: a proven row ignores the saved title", I, "        if let macID, let t = saved(macID) { return t }\n", ""),
    ("session: any nickname, pinned or not", I, "        if let id = pinnedMacID, let n = nickname(nicknames[id]) { return n }",
     "        if let n = nicknames.values.first.flatMap({ nickname($0) }) { return n }"),
    ("titles: nicknames ignored", I, "            let title = nickname(nicknames[mac.macID]) ?? mac.name", "            let title = mac.name"),
    ("carrying: overwrites the newer record's own", I, "        if next[new] == nil { next[new] = n }", "        next[new] = n"),
    ("pruned: Forget keeps the nickname", I, "        nicknames.filter { saved.contains($0.key) }", "        nicknames"),
]
sys.exit(0 if module.mutate("names", M, sys.argv[1]) else 1)
