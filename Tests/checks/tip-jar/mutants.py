"""Mutants of the Tip Jar (docs/tip-jar-plan.md): each changes one file in one place, in a copy of the sources the check reads,
and must make the check (main.swift) fail. A mutant that runs past 60 s or 2 GB is stopped, and counts as caught.
usage: mutants.py [NAME...] (the first word of a mutant, "C2"; none: all)"""
import os, shutil, subprocess, sys, time
SP = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SP, "..", "..", ".."))   # the repository
OUT = os.path.join(ROOT, ".build", "checks", "tip-jar")
COPY = os.path.join(OUT, "copy")
J, S, P = "iOSClient/TipJar.swift", "iOSClient/TipStore.swift", "iOSClient/TipJarPage.swift"
H, M, K = "iOSClient/HostSettingsPanel.swift", "iOSClient/ThanksPage.swift", "iOSClient/TipJar.storekit"
X = "iOSClient/Sill.xcodeproj/project.pbxproj"
A, R = "docs/app-store-metadata.md", "docs/release-checklist.md"
OTHERS = [A, R, X, K]
MUTANTS = [
    # The products and the row.
    ("A1 a switch in the code again", S, "return TipJar.offered(in: country, offers: offers)", "return TipJar.isOn && TipJar.offered(in: country, offers: offers)"),
    ("A2 the row with nothing to sell", J, "{ sells(in: country) && !offers.isEmpty }", "{ sells(in: country) }"),
    ("A3 the row in the EU", J, "{ sells(in: country) && !offers.isEmpty }", "{ !offers.isEmpty }"),
    ("A4 a button's amount changed", J, "[3, 5, 10, 20, 50, 100] :", "[3, 5, 10, 25, 50, 100] :"),
    ("A5 a monthly button dropped", J, ": [1, 3, 5, 10, 20, 50] }", ": [3, 5, 10, 20, 50] }"),
    ("A6 ids without zeros", J, "max(0, 3 - digits.count)", "0"),
    ("A7 any id is a tip's", J, "&& self.id($0, dollars) == id }", "}"),
    ("A8 a free product", J, "price > 0, !shown.isEmpty", "price >= 0, !shown.isEmpty"),
    ("A9 the largest one-time tip 100 again", J, "1...250", "1...100"),
    ("A10 the largest monthly tip 50 again", J, ": 1...100 }", ": 1...50 }"),
    ("A11 one id for every dollar", J, "(dollars <= 50 || dollars % 5 == 0)", "dollars > 0"),
    ("A12 one product fewer in the first set", J, "75, 100, 150, 200, 250]", "75, 100, 200, 250]"),
    # Where.
    ("N1 one country of the EU forgotten", J, '"HRV", ', ""),
    ("N2 a country outside it added", J, '"SWE",', '"SWE", "NOR",'),
    ("N3 Spain by another code", J, '"ESP"', '"SPA"'),
    ("N4 tips where the country is unknown", J, "guard let country, country.count == 3 else { return false }", "guard let country, country.count == 3 else { return true }"),
    ("N5 two letters taken for a country", J, "guard let country, country.count == 3 else", "guard let country, !country.isEmpty else"),
    ("N6 the App Store asked before the country is read", S, "        guard TipJar.sells(in: here) else { country = here; offers = []; products = [:]; return }\n", ""),
    ("N7 no look at the country before the purchase", S, "        guard TipJar.sells(in: await Storefront.current?.countryCode) else { offers = []; return .failed }\n", ""),
    ("N8 an answer that never ends", J, "(0..<answerLasts).contains(age)", "age >= 0"),
    ("N9 an answer kept for another country", J, "&& then == now && now != nil", "&& now != nil"),
    ("N10 an empty answer kept", J, "!offers.isEmpty && (0..<answerLasts)", "(0..<answerLasts)"),
    ("N11 tips left up once they are off sale", S, "            offers = []\n            return .failed\n        } catch {", "            return .failed\n        } catch {"),
    ("N12 an open page with nothing to say", P, "if !store.offered { Section { Text(TipJar.Copy.noneNow).foregroundStyle(Palette.text) } } else { tips }", "tips"),
    ("N13 Debug asks Apple by itself", S, 'mock == nil && UserDefaults.standard.bool(forKey: "SillTipsStore")', "mock == nil"),
    ("N14 a country missing on the checklist", R, "Italy, Latvia, ", "Italy, "),
    ("N15 the EU unsaid to App Review", A, "Tips are not offered in the 27 EU countries: please", "Please"),
    # What is offered.
    ("B1 the monthly tip someone has offered again", J, "$0.id != active?.id && kind.presets", "kind.presets"),
    ("B2 the same under Other Amount", J, "$0.kind == kind && $0.id != active?.id })", "$0.kind == kind })"),
    ("B3 Other Amount with nothing more to find", J, "$0.kind == kind && !kind.presets.contains($0.dollars) }", "$0.kind == kind }"),
    ("B4 one price twice", J, ".filter { seen.insert($0.price).inserted }", ""),
    ("B5 prices in no order", J, "offers.sorted { ($0.price, $0.dollars) < ($1.price, $1.dollars) }", "offers.sorted { $0.shown < $1.shown }"),
    # A typed amount.
    ("C1 rounded up without asking", J, "return .between(sorted[above - 1], sorted[above])", "return .exact(sorted[above])"),
    ("C2 rounded down without asking", J, "return .between(sorted[above - 1], sorted[above])", "return .exact(sorted[above - 1])"),
    ("C3 too much taken as the largest", J, "else { return .above(last) }", "else { return .exact(last) }"),
    ("C4 too little taken as the smallest", J, "if price < first.price { return .below(first) }", "if price < first.price { return .exact(first) }"),
    ("C5 not the closest above", J, "sorted.firstIndex(where: { $0.price > price })", "sorted.lastIndex(where: { $0.price > price })"),
    ("C6 zero taken", J, "return n > 0 ? n : nil", "return n"),
    ("C7 other numerals taken", J, "c.unicodeScalars.first?.properties.numericType == .decimal", "c.isNumber"),
    ("C8 ASCII digits alone", J, "c.unicodeScalars.first?.properties.numericType == .decimal", "c.isASCII"),
    ("C9 plus stays where it is", J, "sorted.first { $0.price > price } : sorted.last", "sorted.first { $0.price >= price } : sorted.last"),
    ("C10 plus forgets where it was", J, "picked?.price ?? whole(typed)", "whole(typed)"),
    ("C11 the field rounded down", J, "NSDecimalRound(&up, &price, 0, .up)", "NSDecimalRound(&up, &price, 0, .down)"),
    # Are You Sure?
    ("D1 an amount goes straight to Apple's sheet", J, "        step = .sure(offer)\n", "        step = .buying(offer)\n"),
    ("D2 a double tap says yes", J, "static let yesWaits = 0.7", "static let yesWaits = 0.0"),
    ("D3 the wait not looked at", J, ", seconds >= Self.yesWaits else", " else"),
    ("D4 yes twice", J, "        step = .buying(offer)\n        return ConfirmedTip(offer)", "        return ConfirmedTip(offer)"),
    ("D5 back out from under Apple's sheet", J, "        if case .buying = step { return }\n", ""),
    ("D6 thanks for a canceled tip", J, "case .cancelled: step = .amounts(cancelled: true)", "case .cancelled: step = .thanks(offer)"),
    ("D7 thanks for one still waiting", J, "case .waiting: step = .waiting(offer)", "case .waiting: step = .thanks(offer)"),
    ("D8 a failure in silence", J, "case .failed: step = .failed", "case .failed: step = .amounts(cancelled: false)"),
    ("D9 a cancel in silence", J, "case .cancelled: step = .amounts(cancelled: true)", "case .cancelled: step = .amounts(cancelled: false)"),
    ("D10 any tip's approval thanked", J, "offer.id == id else { return }", "!id.isEmpty else { return }"),
    ("D11 anyone can confirm a tip", J, "    fileprivate init(_ offer: TipOffer) { self.offer = offer }", "    init(_ offer: TipOffer) { self.offer = offer }"),
    # One layout, and the wait.
    ("P1 one time without Go Back beside Yes", P, "                goBack\n                yesButton(offer)\n", "                if offer.kind == .monthly { goBack }\n                yesButton(offer)\n"),
    ("P2 Yes over Go Back", P, "                goBack\n                yesButton(offer)\n", "                yesButton(offer)\n                goBack\n"),
    ("P3 Go Back away from Yes", P, "VStack(spacing: 10) {\n                goBack", "VStack(spacing: 200) {\n                goBack"),
    ("P4 Go Back scrolls with the words", P, "                sureWords(offer)\n                    .padding", "                sureWords(offer)\n                goBack\n                    .padding"),
    ("P5 the wait from the tap alone", P, "        .onAppear { sureSince = .now }\n", ""),
    ("P6 a wait shorter than two taps", J, "static let yesWaits = 0.7", "static let yesWaits = 0.4"),
    ("P7 the keyboard moves Yes", P, "        .ignoresSafeArea(.keyboard)\n", ""),
    ("P8 Go Back waits too", P, "            .disabled(isBuying)\n            .opacity", "            .disabled(isBuying || sureSince.duration(to: .now) < .seconds(0.7))\n            .opacity"),
    ("P9 a yes that is meant ignored", J, "static let yesWaits = 0.7", "static let yesWaits = 3.0"),
    # The words.
    ("E1 a monthly tip that does not say it renews", J, "then \\(offer.shown) each month until you cancel.", "then nothing."),
    ("E2 the one-time page without its amount", J, "Tip \\(offer.shown) once?", "Tip once?"),
    ("E3 the yes without the amount", J, 'String(localized: "Yes, Tip \\(offer.shown)") :', '"Yes" :'),
    ("E4 the monthly yes as if once", J, '"Yes, Tip \\(offer.shown) a Month"', '"Yes, Tip \\(offer.shown)"'),
    ("E5 where to cancel, unsaid", J, "under your name › Subscriptions.", "somewhere."),
    ("E6 a cancel that does not say nothing was charged", J, "You didn’t tip, and you weren’t charged.", "You didn’t tip."),
    ("E7 another tip page named", J, 'static let refund = String(localized: "Ask Apple for a Refund")', 'static let refund = "Tip on Ko-fi"'),
    ("E8 a price in the words", J, 'static let rowFootnote = String(localized: "Totally optional.', 'static let rowFootnote = String(localized: "From $1.00.'),
    ("E9 the one-time page as it was", J, "Nothing gets unlocked. Sill is free either way.", "It doesn’t unlock anything."),
    ("E10 the subscription without its name", J, '"Monthly Tip, every month"', '"every month"'),
    # A tip unlocks nothing.
    ("F1 another page asks whether someone tips", M, "    var body: some View {\n        NavigationStack {", "    var tipper: Bool { TipStore.shared.active != nil }\n    var body: some View {\n        NavigationStack {"),
    ("F2 Settings shows a row to tippers", H, "        h.tips = tipStore.offered\n", "        h.tips = tipStore.offered\n        h.appIcon = tipStore.active != nil\n"),
    ("F3 another file asks the App Store itself", M, "import SwiftUI\n", "import StoreKit\nimport SwiftUI\n"),
    ("F4 a tip kept where another could read it", S, "                await transaction.finish()\n                await refreshActive()", "                await transaction.finish()\n                UserDefaults.standard.set(true, forKey: \"tipped\")\n                await refreshActive()"),
    ("F5 set from outside", S, "@Published private(set) var active: ActiveTip?", "@Published var active: ActiveTip?"),
    # One way to a purchase.
    ("G1 the page buys by itself", P, "        flow.choose(offer)\n", "        flow.choose(offer)\n        Task { _ = try? await purchase(store.product(offer)) }\n"),
    ("G2 buy takes any offer", S, "func buy(_ confirmed: ConfirmedTip,", "func buy(_ confirmed: TipOffer,"),
    ("G3 a new price bought unseen", S, "guard let product = products[confirmed.offer.id], Self.offer(product) == confirmed.offer else", "guard let product = products[confirmed.offer.id] else"),
    ("G4 two at a time", S, "guard real, !buying else { return .cancelled }", "guard real else { return .cancelled }"),
    ("G5 thanks for an unverified one", S, "case .success(.unverified): return .failed", "case .success(.unverified): return .tipped"),
    ("G6 a waiting one said to have failed", S, "case .pending: return .waiting", "case .pending: return .failed"),
    ("G7 never finished", S, "                await transaction.finish()\n                await refreshActive()\n                return .tipped", "                await refreshActive()\n                return .tipped"),
    ("G8 Return says yes", P, "        .disabled(busy)\n", "        .disabled(busy)\n        .keyboardShortcut(.defaultAction)\n"),
    ("G14 Done beside Are You Sure?", P, "if !isAsking {", "if !isBuying {"),
    ("G9 swiped away during a purchase", P, "        .interactiveDismissDisabled(isBuying)\n", ""),
    ("G10 no way to cancel but Apple's Settings", P, "        .manageSubscriptionsSheet(isPresented: $managing)\n", ""),
    ("G11 the terms not linked", P, "        Link(TipJar.Copy.terms, destination: SillLinks.terms)\n", ""),
    ("G12 a listener with the switch off", S, "guard real, listener == nil else", "guard listener == nil else"),
    ("G13 a request with the switch off", S, "guard real, loading == nil else", "guard loading == nil else"),
    # The project and the StoreKit file.
    ("H1 a file not built", X, "\t\t\t\tA10000010000000071B071A2 /* TipStore.swift in Sources */,\n", ""),
    ("H2 a price in the file that is not its id's", K, '"displayPrice": "25.00"', '"displayPrice": "2.50"'),
    ("H3 a monthly tip at another level", K, '"groupNumber": 1', '"groupNumber": 2'),
    ("H4 shared with the family", K, '"familyShareable": false', '"familyShareable": true'),
]
only = sys.argv[1:]
shutil.rmtree(COPY, ignore_errors=True)
for folder in ("iOSClient", "Sources"):
    for at, _, files in os.walk(os.path.join(ROOT, folder)):
        for f in files:
            if f.endswith(".swift"):
                to = os.path.join(COPY, os.path.relpath(at, ROOT)); os.makedirs(to, exist_ok=True)
                shutil.copy(os.path.join(at, f), to)
for f in OTHERS:
    os.makedirs(os.path.dirname(os.path.join(COPY, f)), exist_ok=True); shutil.copy(os.path.join(ROOT, f), os.path.join(COPY, f))

def build(source, exe):
    return subprocess.run(["swiftc", "-O", source, os.path.join(SP, "main.swift"), "-o", exe], capture_output=True, text=True)

def run(exe):
    """The check's exit status and FAIL lines; "stopped" past 60 s or 2 GB."""
    log = open(os.path.join(OUT, "mutant.out"), "w+")
    p, start = subprocess.Popen([exe, COPY], stdout=log, stderr=subprocess.STDOUT), time.time()
    while p.poll() is None:
        time.sleep(0.1)
        rss = subprocess.run(["ps", "-o", "rss=", "-p", str(p.pid)], capture_output=True, text=True).stdout.strip()
        if time.time() - start > 60 or (rss.isdigit() and int(rss) > 2_000_000):
            p.kill(); p.wait(); return "stopped", []
    log.seek(0)
    return p.returncode, [l for l in log.read().splitlines() if l.startswith("FAIL")]

plain = os.path.join(OUT, "plain")
built = build(os.path.join(ROOT, J), plain)
if built.returncode != 0 or run(plain)[0] != 0:
    print("the check fails without a mutant"); sys.exit(1)
caught, tried = 0, [m for m in MUTANTS if not only or m[0].split()[0] in only]
for name, which, old, new in tried:
    path = os.path.join(COPY, which); original = open(path, encoding="utf-8").read()
    first_of_many = which == K
    n = original.count(old)
    if n < 1 or (n != 1 and not first_of_many):
        print(f"{name}: NOT APPLIED (pattern found {n} times)"); continue
    open(path, "w", encoding="utf-8").write(original.replace(old, new, 1))
    exe = plain
    if which == J:
        exe = os.path.join(OUT, "mutant")
        c = build(path, exe)
        if c.returncode != 0:
            print(f"{name}: did not compile: {c.stderr.strip().splitlines()[0]}"); open(path, "w", encoding="utf-8").write(original); continue
    status, failed = run(exe)
    open(path, "w", encoding="utf-8").write(original)
    if status == 0:
        print(f"{name}: SURVIVED")
    else:
        caught += 1
        print(f"{name}: caught ({'stopped at its limit' if status == 'stopped' else failed[0][:140] if failed else 'exit ' + str(status)})")
shutil.rmtree(COPY, ignore_errors=True)
print(f"{caught} of {len(tried)} mutants caught")
sys.exit(0 if caught == len(tried) else 1)
