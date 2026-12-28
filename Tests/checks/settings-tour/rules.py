"""The Settings Tour as the app's text has it (run.sh says what for): what no pure rule can say. Reads iOSClient/, builds nothing.
usage: rules.py iOSClient"""
import json
import os
import re
import sys

folder = sys.argv[1]
passed = failed = 0


def rule(ok, what, where):
    global passed, failed
    if ok:
        passed += 1
        print(f"ok   {what}")
    else:
        failed += 1
        print(f"FAIL {what} ({where})")


def read(name):
    with open(os.path.join(folder, name), encoding="utf-8") as f:
        return f.read()


def part(text, start, end="\n    }\n"):
    at = text.find(start)
    return "" if at < 0 else text[at:text.find(end, at) + len(end)]


panel, stream, overlay, policy = read("HostSettingsPanel.swift"), read("StreamScreen.swift"), read("SettingsTourOverlay.swift"), read("SettingsTourPolicy.swift")
setup, tour, portrait = read("SetupScreen.swift"), read("TourOverlay.swift"), read("PortraitStreamScreen.swift")

# The offer: decided as Settings opens, written as it shows, at the top of the list under the search field.
opens = part(stream, "    private func openSettings(at row: SettingsMenus.Row? = nil) {")
rule("        settingsOffer = SettingsTourStore.offers(client, firstScreen: row == nil)\n        if settingsOffer { SettingsPlaceKeeper.first(of: client).startOver() }\n" in opens
     and opens.find("settingsOffer = ") < opens.find("settingsOpen = true") and stream.count("SettingsTourStore.offers(") == 2 and stream.count("        _settingsOffer = State(") == 1 and stream.count(" settingsOffer = ") == 2,
     "decided once, as Settings opens, its list at the top", "StreamScreen.openSettings")
rule("offersTour: settingsOffer)" in stream and "            if offersTour { SettingsTourStore.keep(.shown) }\n" in part(panel, "        .onAppear {\n            #if DEBUG\n            Moves.step(\"rows made\")", "\n        }\n"),
     "written as it shows, whatever is done with it", "HostSettingsPanel.body")
one = part(panel, "        case .oneColumn:\n            VStack(spacing: 0) {", "            .frame(width: macPage.width")
rule(-1 < one.find("header(page, deep, words: nil)") < one.find("if foot { searchField") < one.find("if foot { tourOffer(l) }\n                        rows(content.mac)") and panel.count("tourOffer(l)") == 2,
     "at the top, right under the search field, before every row", "HostSettingsPanel.arranged")
two = part(panel, "    private func leafPage(")
rule("                    if leaf == .first { tourOffer(l) }\n                    rows(list)\n" in two, "on two pages at the top of the first, level with the search field on the other", "HostSettingsPanel.leafPage")
offer = part(panel, "    @ViewBuilder private func tourOffer(")
rule("SettingsTourOffer(oneLine: SettingsTourPolicy.oneLine(height: l.size.height)" in offer and "offerGone = true" in offer and "showMe: { startSettingsTour() }" in offer
     and ".overlay" not in offer and "if offerShows {" in offer, "in the list's own room, one line on a low screen", "HostSettingsPanel.tourOffer")
rule("            .animation(favoritesMotion, value: offerShows)\n" in panel and "HugsRows(on: addingFavorites || offersTour, room: rowsRoom)" in panel
     and "if offersTour || screen.place.start(screen.scrolling(scroll)).scrolls {" in panel and "withAnimation(offersTour && offerGone ? favoritesMotion : nil) { rowsRoom.height" in panel,
     "it goes and the rows glide up, the same view as before, Disconnect with them", "HostSettingsPanel.withDisconnect")

# Nothing before Settings opens, no clock, nothing told to the Mac.
rule(not re.search(r"\bTimer\b|TimelineView|repeatForever|CADisplayLink|Task\.sleep|asyncAfter|sendInput|changeSettings", overlay + policy), "no clock, nothing that moves for ever, nothing sent", "SettingsTourOverlay.swift, SettingsTourPolicy.swift")
rule("var settingsTourLights: [SettingsTourTarget]" in overlay and "            if lights.contains(target) {\n                GeometryReader" in overlay and ".environment(\\.settingsTourLights, tourRun.map {" in panel,
     "no row measures itself but the lit ones, while a card shows", "SettingsTourMark")
rule("guard let run = tourRun else { return AnyView(EmptyView()) }\n        let facts = tourFacts" in panel, "its facts are asked for only while it runs", "HostSettingsPanel.settingsTour")
rule(sum(read(f).count("SettingsTourPolicy.key") for f in sorted(os.listdir(folder)) if f.endswith(".swift")) == overlay.count("SettingsTourPolicy.key"),
     "what is stored is read and written in one place", "SettingsTourStore")

# The run: over the pane, nothing under it touched or heard, and started from both places alike.
rule("                .allowsHitTesting(tourRun == nil)\n                .accessibilityHidden(tourRun != nil ||" in panel and "guard page != nil, tourRun == nil else { return }" in panel, "nothing under it takes a touch or goes back", "HostSettingsPanel.body, goBack")
rule("tourButton(TourPolicy.settingsTourTitle, hint: SettingsTourPolicy.Copy.hint(device: device), action: { startSettingsTour() })" in panel
     and "            one(.tour)\n            RowDivider()\n            one(.settingsTour)\n            RowDivider()\n            one(.whatsNew)\n" in panel, "its row under Take the Tour, on every device", "HostSettingsPanel.tour")
start = part(panel, "    private func startSettingsTour(")
rule(all(s in start for s in ["SettingsTourStore.keep(.started)", "leaveFavorites()", "sought = \"\"", "showsConnection = false", "offerGone = true"]), "it starts with nothing else open over the rows", "HostSettingsPanel.startSettingsTour")
rule("setUp: { endSettingsTour(); setUpAgain() }" in panel and "if run.at == .skipped { return TourCardAside(title: SettingsTourPolicy.Copy.setUp" in overlay, "Set Up Sill on the last card opens the setup again", "SettingsTourOverlay.aside")
rule("                TourCard(copy: copy, place: TourCardPlace(step: run.at.rawValue" in overlay and "TourDim(" in overlay, "the stream screen's tour's own card and dim", "SettingsTourOverlay")

# The setup tells it which questions were passed over, and in the harness nothing.
rule("        if !SetupHarness.mock { SettingsTourStore.keep(skipped: run.skipped) }\n" in part(setup, "    private func follow(") and "skipped: SettingsTourStore.skipped))" in setup, "the questions passed over are kept at each button", "SetupScreen.follow")

# Take the Tour: Back on every card, and the keys' card with the keyboard that is there.
rule(".accessibilityLabel(TourPolicy.backTitle)" in tour and "back: tourBack, skip: tourSkip" in stream, "Back beside Next", "TourOverlay.footer")
rule("tour: TourPolicy.clearsLaptopKeyboard(tour), tourReads: tour != nil" in stream and "TourKeyRow(laptop: laptopKeyboard(tour: false).shows)" in portrait
     and ".tourTarget(laptopKeyboard.shows ? nil : .keys)" in portrait and "                        .frame(height: LaptopKeyboard.height(keys: key))\n                        .tourTarget(.keys)\n" in portrait,
     "Laptop Keyboard is there for its own card, and lit", "PortraitStreamScreen.controls")

# The tables: every sentence of the two tours in every language, its marks in pairs, and the names in it those Settings has.
table = json.loads(read("Localizable.xcstrings"))["strings"]
LANGUAGES = ["de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"]
said = {re.sub(r"\\\([^()]*(?:\([^()]*\)[^()]*)*\)", "%@", m) for m in re.findall(r'String\(localized: "((?:[^"\\]|\\.)*)"', policy + read("TourPolicy.swift"))}
marked = {k for k in said if "**" in k}
own = {re.sub(r"\\\([^()]*(?:\([^()]*\)[^()]*)*\)", "%@", m) for m in re.findall(r'String\(localized: "((?:[^"\\]|\\.)*)"', policy)}


def words(key, language):
    return table.get(key, {}).get("localizations", {}).get(language, {}).get("stringUnit", {}).get("value", "")


lacks = [f"{l}: {k}" for k in sorted(own | marked | {"What’s New in Sill", "Settings Tour", "Shows what’s new in Sill."}) for l in LANGUAGES if not words(k, l)]
rule(len(marked) > 50 and not lacks, f"{len(own | marked)} sentences, each in the eight languages beside English", "; ".join(lacks[:4]) or "the sentences are not read")
bad = [f"{l}: {k}" for k in marked for l in LANGUAGES if words(k, l) and (words(k, l).count("**") != k.count("**") or re.search(r"\*\*\s|\*{3}", re.sub(r"\*\*(.+?)\*\*", "", words(k, l))))]
rule(not bad, "the names marked in pairs, as many as in the English", "; ".join(bad[:4]))
# A name between the marks is a control's: in each language as its own row has it, where the table has that row's.
NAMES = ["Key Row", "Share Camera", "Share Microphone", "Laptop Keyboard", "Game Controller", "Touch Controller", "Add a Favorite", "Search settings", "Controls in the Crease",
         "Use When Open Flat", "Swipe to Type", "Share Clipboard", "Sync the Sill Folder", "Away from home", "Touch Mode", "Keyboard for Text Fields", "Mute", "Virtual Desktop",
         "App Icon", "Around the Camera", "Mic", "Camera", "Hide the keyboard"]
wrong, looked = [], 0
for key in marked:
    for name in NAMES:
        if f"**{name}**" in key:
            for l in LANGUAGES:
                if words(name, l) and words(key, l):
                    looked += 1
                    if f"**{words(name, l)}**" not in words(key, l):
                        wrong.append(f"{l}: {name} in {key[:40]}…")
rule(looked > 200 and not wrong, f"each control by its own name in each language ({looked} looked at)", "; ".join(wrong[:6]) or "none looked at")
print(f"settings tour rules: {passed} of {passed + failed} hold")
sys.exit(1 if failed else 0)
