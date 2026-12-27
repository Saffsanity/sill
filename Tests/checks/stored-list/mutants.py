"""Mutants of StoredList.swift, and of the app's use of it (the files main.swift reads as text): each changes one thing and
must make stored-list's check fail. usage: mutants.py ROOT"""
import os, shutil, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
ROOT = sys.argv[1]
L = "iOSClient/StoredList.swift"
RULES = [
    ("main's way: the other windows are not told", L, "            other.take(latest)\n", "            _ = latest\n"),
    ("nothing stored", L, "        write(value)\n", ""),
    ("told before it is stored", L, ["        write(value)\n", "            other.take(latest)\n        }\n"], ["", "            other.take(latest)\n        }\n        write(value)\n"]),
    ("the window that stores is told too", L, "guard let owner = other.owner, owner !== window, let latest", "guard other.owner != nil, let latest"),
    ("the older list given again after a newer one", L, "            other.take(latest)\n", "            _ = latest; other.take(value)\n"),
    ("a window that joins again told twice", L, "$0.owner == nil || $0.owner === window }", "$0.owner == nil }"),
    ("a window that joins puts the others out", L, "windows.removeAll { $0.owner == nil || $0.owner === window }", "windows.removeAll()"),
    ("only the window opened last told", L, "for other in windows {", "for other in windows.suffix(1) {"),
    ("a window that is gone told", L, "            guard let owner = other.owner, owner !== window, let latest else { continue }\n",
     "            guard other.owner !== window, let latest else { continue }\n"),
    ("a window opened reads what was last stored through it, not the store", L, "        return read()\n", "        return latest ?? read()\n"),
]
R, C, T, A = "StreamClient+Remote.swift", "StreamClient.swift", "TourOverlay.swift", "AppsSortButton.swift"
USE = [
    ("app: the saved Macs written past the list", R, "if !savedMacsSeeded { SavedLists.macs.store(savedMacs, from: self) }",
     "if !savedMacsSeeded { UserDefaults.standard.set(SavedMacs.encode(savedMacs), forKey: SavedMacs.defaultsKey) }"),
    ("app: the groups written past the list", R, "SavedLists.groups.store(next, from: self)", "UserDefaults.standard.set(ConnectionList.encodeGroups(next), forKey: ConnectionList.groupsKey)"),
    ("app: the favorites written past the list", A, "SavedLists.favorites.store(next, from: self)", "UserDefaults.standard.set(next, forKey: FavoriteApps.key)"),
    ("app: Direct Wireless written past the list", C, "SavedLists.directWireless.store(next, from: self)", "UserDefaults.standard.set(next, forKey: Self.directWirelessMacsKey)"),
    ("app: a seeded run stores", R, "if !savedMacsSeeded { SavedLists.macs.store", "do { SavedLists.macs.store"),
    ("app: a seeded run takes", R, "        if !savedMacsSeeded { savedMacs = SavedLists.macs.join", "        do { savedMacs = SavedLists.macs.join"),
    ("app: the names never joined", R, "macNicknames = SavedLists.nicknames.join(self) {", "macNicknames = StoredList<[String: String]>(read: { [:] }, write: { _ in }).join(self) {"),
    ("app: a window does not join", C, "        #endif\n        joinSavedLists()\n", "        #endif\n"),
    ("app: the names under another key", R, "forKey: MacTitles.nicknamesKey) })", "forKey: \"Sill.names\") })"),
    ("app: what is taken is stored again", R, "        savedMacs = list\n        for macID", "        savedMacs = list\n        storeSavedMacs()\n        for macID"),
    ("app: what is taken is not this window's copy", R, "        savedMacs = list\n        for macID", "        for macID"),
    ("app: a Mac forgotten elsewhere still reconnected to", R, "!kept.contains(id) {\n            reconnect = nil\n", "!kept.contains(id) {\n"),
    ("app: the rows not read again", R, "            guard let self, self.browsing else { return }\n            self.recomputeMacs()\n", "            guard let self, self.browsing else { return }\n"),
    ("app: a window order kept to its window", C, "            other.windowOrder = windowOrder\n", ""),
    ("app: a window order given to every Mac's window", C, "other.listedMacName) == key &&", "other.listedMacName) != \"\" &&"),
    ("app: the tour's memory over what is stored", T, "memory = m.joining(TourMemory(", "_ = m.joining(TourMemory("),
]
ok = module.mutate("stored-list", RULES, ROOT)
caught = 0
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "check")
    built, log = module.build("stored-list", ROOT, exe)
    if not built: sys.exit(f"stored-list did not compile: {log[:400]}")
    for name, file, old, new in USE:
        src = open(os.path.join(ROOT, "iOSClient", file), encoding="utf-8").read()
        if src.count(old) != 1:
            print(f"NOT APPLIED {name}: pattern found {src.count(old)} times", flush=True); continue
        folder = os.path.join(t, "sources")
        shutil.rmtree(folder, ignore_errors=True)
        shutil.copytree(os.path.join(ROOT, "iOSClient"), folder, ignore=lambda d, names: [n for n in names if not n.endswith(".swift")])
        open(os.path.join(folder, file), "w", encoding="utf-8").write(src.replace(old, new))
        r = subprocess.run([exe], capture_output=True, text=True, timeout=300, cwd=ROOT, env={**os.environ, "STORED_LIST_SOURCES": folder})
        failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
        caught += bool(failed)
        print(f"{'caught' if failed else 'MISSED'} {name}: {len(failed)} failing{', e.g. ' + failed[0][:110] if failed else ''}", flush=True)
print(f"{caught + (len(RULES) if ok else 0)} of {len(RULES) + len(USE)} mutants caught")   # one of the rules missed: none of them counted
sys.exit(0 if ok and caught == len(USE) else 1)
