"""Mutants of the Settings Tour. RULES change one file of iOSClient/ as text, and rules.py must refuse it; CODE changes a rule, a word
or a place, is compiled with the check as one module (../module.py) and must make it fail.
usage: mutants.py [rules]   with `rules`, the text ones alone (seconds, nothing compiled)"""
import contextlib, io, os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import module
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
APP = os.path.join(ROOT, "iOSClient")
H, W, O, S, P, L = "HostSettingsPanel.swift", "StreamScreen.swift", "SettingsTourOverlay.swift", "SetupScreen.swift", "PortraitStreamScreen.swift", "Localizable.xcstrings"
RULES = [
    ("the offer decided while Settings is open", H, "offersTour { SettingsTourStore.keep(.shown) }", "SettingsTourStore.offers(client, firstScreen: true) { offerGone = false }"),
    ("the offer over rows left scrolled", W, "        if settingsOffer { SettingsPlaceKeeper.first(of: client).startOver() }\n", ""),
    ("offered where Settings opens at a row", W, "firstScreen: row == nil)", "firstScreen: true)"),
    ("offered at every opening", H, "            if offersTour { SettingsTourStore.keep(.shown) }\n", ""),
    ("above Disconnect, under the rows", H, "                        if foot { tourOffer(l) }\n                        rows(content.mac)\n                        rows(content.device)\n",
     "                        rows(content.mac)\n                        rows(content.device)\n                        if foot { tourOffer(l) }\n"),
    ("over the search field", H, "                if foot { searchField", "                if foot { tourOffer(l) }\n                if foot { searchField"),
    ("none on two pages", H, "                    if leaf == .first { tourOffer(l) }\n", ""),
    ("the whole offer on a low screen", H, "oneLine: SettingsTourPolicy.oneLine(height: l.size.height)", "oneLine: false"),
    ("the rows jump as it goes", H, "            .animation(favoritesMotion, value: offerShows)\n", ""),
    ("the list made anew as it goes", H, "if offersTour || screen.place.start(", "if screen.place.start("),
    ("Disconnect jumps as it goes", H, "withAnimation(offersTour && offerGone ? favoritesMotion : nil) { rowsRoom.height", "withAnimation(nil) { rowsRoom.height"),
    ("a clock", O, "        // What is lit is a row's cards, not the air", "        Task { try? await Task.sleep(for: .seconds(1)) }\n        // What is lit is a row's cards, not the air"),
    ("every row measures itself at rest", O, "            if lights.contains(target) {\n", "            if true {\n"),
    ("its facts asked for at every look of Settings", H, "guard let run = tourRun else { return AnyView(EmptyView()) }\n        let facts = tourFacts", "let facts = tourFacts\n        guard let run = tourRun else { return AnyView(EmptyView()) }"),
    ("a second place that writes what is stored", H, "        SettingsTourStore.keep(.started)\n", "        SettingsTourStore.keep(.started)\n        UserDefaults.standard.set(2, forKey: SettingsTourPolicy.key)\n"),
    ("the rows under a card still touched", H, "                .allowsHitTesting(tourRun == nil)\n", ""),
    ("back goes back under a card", H, "guard page != nil, tourRun == nil else", "guard page != nil else"),
    ("no row in About and Help", H, "            one(.settingsTour)\n            RowDivider()\n", ""),
    ("it starts over what a search found", H, "        sought = \"\"\n        landing = nil\n", "        landing = nil\n"),
    ("taken, and offered again", H, "        SettingsTourStore.keep(.started)\n", ""),
    ("Set Up Sill that only closes", H, "setUp: { endSettingsTour(); setUpAgain() }", "setUp: endSettingsTour"),
    ("the questions passed over kept nowhere", S, "        if !SetupHarness.mock { SettingsTourStore.keep(skipped: run.skipped) }\n", ""),
    ("a second first run forgets them", S, "skipped: SettingsTourStore.skipped))", "skipped: []))"),
    ("Back without a name", "TourOverlay.swift", "        .accessibilityLabel(TourPolicy.backTitle)\n", ""),
    ("Laptop Keyboard gone from its own card", W, "tour: TourPolicy.clearsLaptopKeyboard(tour)", "tour: tour != nil"),
    ("two rows lit where one is out of sight", P, ".tourTarget(laptopKeyboard.shows ? nil : .keys)", ".tourTarget(.keys)"),
    ("Laptop Keyboard not lit", P, "                        .frame(height: LaptopKeyboard.height(keys: key))\n                        .tourTarget(.keys)\n", ""),
    ("a sentence without its Japanese", L, "\"Sillの新機能\"", "\"\""),
    ("a mark lost in a translation", L, "\"**ウィジェット**なら、", "\"ウィジェットなら、"),
    ("a control by another name than its row's", L, "\"**Stumm**: Der Ton", "\"**Lautlos**: Der Ton"),
]
T, U = "iOSClient/SettingsTourPolicy.swift", "iOSClient/SetupPolicy.swift"
CODE = [
    ("offered again and again", T, "(stored ?? 0) < offered &&", "true &&"),
    ("offered again after it was taken from About and Help", T, "(stored ?? 0) < offered &&", "stored != offered &&"),
    ("only new people", T, "(stored ?? 0) < offered && setup != SetupPolicy.later", "(stored ?? 0) < offered && setup == nil"),
    ("while the setup waits", T, " && setup != SetupPolicy.later", ""),
    ("over rows that are still coming", T, " && settled && firstScreen", " && firstScreen"),
    ("at a row on a page", T, " && settled && firstScreen", " && settled"),
    ("an older Mac's person never offered it", T, "macSettings || (connectedFor ?? 0) >= macAnswers", "macSettings"),
    ("taken forgotten at the next opening", T, "max(stored ?? 0, event == .shown ? offered : taken)", "event == .shown ? offered : taken"),
    ("one line everywhere", T, "height < low }", "height < 2000 }"),
    ("never one line", T, "height < low }", "height < 0 }"),
    ("calls with a Mac that takes neither", T, "return f.mac.camera || f.mac.microphone", "return true"),
    ("calls only with both", T, "return f.mac.camera || f.mac.microphone", "return f.mac.camera && f.mac.microphone"),
    ("Laptop Keyboard on every iPhone", T, "case .laptop: return f.here.duo", "case .laptop: return true"),
    ("the clipboard on a Duo too", T, "return !f.here.duo && f.here.clipboard", "return f.here.clipboard"),
    ("the clipboard without its row", T, "return !f.here.duo && f.here.clipboard", "return !f.here.duo"),
    ("games with an older Mac", T, "case .games: return f.mac.games", "case .games: return true"),
    ("files without their row", T, "return f.mac.getFiles && f.here.getFiles", "return f.mac.getFiles"),
    ("Unlock without Face ID", T, "let unlocks = f.here.unlock && f.unlockName != nil", "let unlocks = f.here.unlock"),
    ("Away from home beside Unlock", T, "return !unlocks && f.here.macSettings && f.here.awayFromHome", "return f.here.macSettings && f.here.awayFromHome"),
    ("Away from home without its row", T, "return !unlocks && f.here.macSettings && f.here.awayFromHome", "return !unlocks"),
    ("the extra card for everybody", T, "return f.here.setup && !questions(f).isEmpty", "return f.here.setup"),
    ("the extra card for nobody", T, "return f.here.setup && !questions(f).isEmpty", "return false"),
    ("a question that was answered", T, "guard f.skipped.contains(page) else { return false }", "guard !f.skipped.isEmpty else { return false }"),
    ("Around the Camera on an iPad", T, "case .camera: return f.here.aroundCamera", "case .camera: return true"),
    ("the Virtual Desktop on a Mac without it", T, "case .desktop: return f.here.macSettings && f.here.virtualDesktop", "case .desktop: return true"),
    ("Welcome's Not Now passes nothing over", U, "now.formUnion(page == .welcome ? pages : [page])", "now.formUnion([page])"),
    ("Continue leaves it", U, "if continued { now.remove(page) }", "if continued { }"),
    ("Not Now in Settings counts too", U, "} else if !again { now.formUnion", "} else { now.formUnion"),
    ("a run forgets the earlier ones", U, "        self.skipped = skipped\n", "        self.skipped = []\n"),
    ("the run hears no Not Now", U, "        skipped = SetupSkips.after(skipped, page, continued: false, pages: pages, again: again)\n", ""),
    ("the run hears no Continue", U, "        skipped = SetupSkips.after(skipped, page, continued: true, pages: pages, again: again)\n", ""),
    ("lights a row of another page", T, "case .keyRow: return .bar", "case .keyRow: return .keyboard"),
    ("lights the microphone where the Mac takes none", T, "(f.mac.microphone ? [.row(.microphone)] : [])", "[.row(.microphone)]"),
    ("lights a Sill Folder that is not there", T, "(f.here.syncFolder ? [.row(.syncFolder)] : [])", "[.row(.syncFolder)]"),
    ("past the last card", T, "guard steps.indices.contains(index + by) else { return nil }", "guard index + by >= 0 else { return nil }"),
    ("Back goes on", T, "var back: SettingsTourRun? { moved(-1) }", "var back: SettingsTourRun? { moved(1) }"),
    ("into the home indicator", T, "page.maxY - max(TourPolicy.margin, bottomInset)", "page.maxY - TourPolicy.margin"),
    ("across both pages", T, "x = page.minX + TourPolicy.margin", "x = TourPolicy.margin"),
    ("all of it lit though the card has no room", T, "if all.minY - TourPolicy.gap - room.top >= least { return all }", "if true { return all }"),
    ("the first row alone always", T, "guard lit.union(next).maxY <= lowest else { break }", "break"),
    ("a lit part thinner than a row", T, "max(min(row, lit.height), lowest - lit.minY)", "lowest - lit.minY"),
    ("the card on its rows", T, "y: lit.maxY + TourPolicy.gap, width: w", "y: lit.maxY - 40, width: w"),
    ("always under them", T, "if h <= below || below >= above {", "if true {"),
    ("always over them", T, "if h <= below || below >= above {", "if h < 0 {"),
    ("taller than there is room", T, "height: min(h, below)), tail: TourTail(edge: .up", "height: h), tail: TourTail(edge: .up"),
    ("across the fold", T, "if let bend = room.bend,", "if false, let bend = room.bend,"),
    ("its tail at the corner", T, "min(max(middle, x + TourPolicy.tailCorner), x + w - TourPolicy.tailCorner)", "middle - 400"),
    ("no room under a page's last rows", T, "min(400, max(0, height) * 0.55)", "min(40, max(0, height) * 0.55)"),
    ("told to turn on what is on", T, "f.laptopOn\n", "false\n"),
    ("Unlock's on worded as off", T, "f.unlockOn\n", "false\n"),
    ("the Mac's shortcuts on an older one", T, "(f.mac.runsKeys ? [row(", "(true ? [row("),
    ("a tap under VoiceOver", T, "row(\"hand.tap\", voiceOver\n", "row(\"hand.tap\", false\n"),
    ("the finger's symbol for a face", T, "name == \"Touch ID\" ? \"touchid\" : \"faceid\"", "\"touchid\""),
    ("a Mac's name that marks", T, "        let mac = TourPolicy.named(mac)\n", ""),
    ("a word changed", T, "Want a quick tour of Settings?", "Do you want a quick tour of Settings?"),
]


def rules():
    caught = 0
    with tempfile.TemporaryDirectory() as t:
        for file in os.listdir(APP):
            os.symlink(os.path.join(APP, file), os.path.join(t, file))
        for name, file, old, new in RULES:
            path = os.path.join(t, file)
            with open(os.path.join(APP, file), encoding="utf-8") as f:
                text = f.read()
            if text.count(old) != 1:
                print(f"NOT APPLIED {name} (found {text.count(old)} times)", flush=True)
                continue
            os.remove(path)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text.replace(old, new, 1))
            r = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True, text=True)
            os.remove(path)
            os.symlink(os.path.join(APP, file), path)
            failed = [l[5:] for l in r.stdout.splitlines() if l.startswith("FAIL")]
            hit = r.returncode == 1 and bool(failed)
            caught += hit
            print(f"{'caught' if hit else 'MISSED'} {name}{': ' + failed[0][:140] if failed else ''}", flush=True)
    print(f"text: {caught} of {len(RULES)}")
    return caught


def code():
    """module.mutate, its count added to the text ones' (one last line for run_mutants)."""
    class Tee(io.StringIO):
        def write(self, s):
            if "mutants caught" not in s: sys.__stdout__.write(s); sys.__stdout__.flush()
            return super().write(s)
    out = Tee()
    with contextlib.redirect_stdout(out):
        module.mutate("settings-tour", CODE, ROOT)
    return int(re.search(r"(\d+) of \d+ mutants caught", out.getvalue()).group(1))


if __name__ == "__main__":
    text_only = sys.argv[1:] == ["rules"]
    caught, all_of_them = rules(), len(RULES)
    if not text_only:
        caught, all_of_them = caught + code(), all_of_them + len(CODE)
    print(f"\n{caught} of {all_of_them} mutants caught")
    sys.exit(0 if caught == all_of_them else 1)
