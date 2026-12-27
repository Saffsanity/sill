// The Tip Jar (iOSClient/TipJar.swift; Noah, 2026-12-27; docs/tip-jar-plan.md) on its own, then the sources around it as
// text: see README.md. The first argument is the repository, or a copy with one file changed (mutants.py).
//   swiftc -O iOSClient/TipJar.swift Tests/checks/tip-jar/main.swift -o .build/checks/tip-jar/check && .build/checks/tip-jar/check .
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if !ok { fails += 1; print("FAIL", name) } else { passes += 1; print("ok  ", name) } }
typealias Kind = TipJar.Kind
typealias Copy = TipJar.Copy

// MARK: - The products

check("ids: three digits", TipJar.id(.once, 5) == "me.saffer.sill.tip.once.005" && TipJar.id(.monthly, 50) == "me.saffer.sill.tip.monthly.050"
      && TipJar.id(.once, 100) == "me.saffer.sill.tip.once.100")
check("150 ids, none twice", TipJar.allIDs.count == 150 && Set(TipJar.allIDs).count == 150)
check("every id read back", TipJar.allIDs.allSatisfy { id in TipJar.parse(id).map { TipJar.id($0.kind, $0.dollars) == id } ?? false })
for bad in ["", "me.saffer.sill.tip.once", "me.saffer.sill.tip.once.5", "me.saffer.sill.tip.once.000", "me.saffer.sill.tip.once.101",
            "me.saffer.sill.tip.monthly.051", "me.saffer.sill.tip.yearly.005", "me.saffer.sill.other.005", "x.me.saffer.sill.tip.once.005"] {
    check("no tip: \"\(bad)\"", TipJar.parse(bad) == nil)
}
check("the buttons, one time", Kind.once.presets == [3, 5, 10, 20, 50, 100])
check("the buttons, monthly", Kind.monthly.presets == [1, 3, 5, 10, 20, 50])
check("the first products: 26 and 16", Kind.once.firstSet.count == 26 && Kind.monthly.firstSet.count == 16)
for k in Kind.allCases {
    check("\(k): the buttons are among the first products, and those in its range",
          Set(k.presets).isSubset(of: k.firstSet) && k.firstSet.allSatisfy(k.range.contains) && k.firstSet == k.firstSet.sorted())
}

// MARK: - A shop of each kind

func offer(_ k: Kind, _ n: Int, _ price: Decimal, _ shown: String, _ currency: String = "USD") -> TipOffer {
    TipOffer(id: TipJar.id(k, n), price: price, shown: shown, currency: currency)!
}
func dollars(_ k: Kind) -> [TipOffer] { k.firstSet.map { offer(k, $0, Decimal($0), "$\($0).00") } }
let usd = (dollars(.once) + dollars(.monthly)).shuffled()
let eur = Kind.once.firstSet.map { offer(.once, $0, Decimal($0) + Decimal(string: "0.99")!, "\($0),99 €", "EUR") }.shuffled()
let yen = Kind.once.firstSet.map { offer(.once, $0, Decimal($0 * 150), "¥\($0 * 150)", "JPY") }.shuffled()
let won = Kind.once.firstSet.map { offer(.once, $0, Decimal($0 * 1500), "₩\($0 * 1500)", "KRW") }.shuffled()

check("an offer needs a tip's id, a price and its words", TipOffer(id: "x", price: 1, shown: "$1", currency: "USD") == nil
      && TipOffer(id: TipJar.id(.once, 1), price: 0, shown: "$0", currency: "USD") == nil
      && TipOffer(id: TipJar.id(.once, 1), price: 1, shown: "", currency: "USD") == nil)

// MARK: - The row

check("no row: the switch off, whatever there is", !TipJar.offered(isOn: false, offers: usd) && !TipJar.offered(isOn: false, offers: []))
check("no row: nothing returned by the App Store", !TipJar.offered(isOn: true, offers: []))
check("the row: the switch on and one tip", TipJar.offered(isOn: true, offers: [usd[0]]))
check("the kinds there are", TipJar.kinds(usd) == [.once, .monthly] && TipJar.kinds(eur) == [.once] && TipJar.kinds([]) == []
      && TipJar.kinds(dollars(.monthly)) == [.monthly])

// MARK: - Buttons

check("the buttons by price", TipJar.buttons(.once, usd).map(\.shown) == ["$3.00", "$5.00", "$10.00", "$20.00", "$50.00", "$100.00"]
      && TipJar.buttons(.monthly, usd).map(\.dollars) == [1, 3, 5, 10, 20, 50])
check("one the App Store left out is not drawn", TipJar.buttons(.once, usd.filter { $0.dollars != 10 }).map(\.dollars) == [3, 5, 20, 50, 100])
let five = offer(.monthly, 5, 5, "$5.00")
let runs = ActiveTip(id: five.id, shown: "$5.00", ends: nil)
check("the monthly tip someone has is not offered again", TipJar.buttons(.monthly, usd, active: runs).map(\.dollars) == [1, 3, 10, 20, 50]
      && !TipJar.choices(.monthly, usd, active: runs).contains(five) && TipJar.choices(.monthly, usd).contains(five))
check("and one-time tips are, all of them", TipJar.choices(.once, usd, active: runs).count == 26)
check("Other Amount only where there is more than the buttons", TipJar.hasOther(.once, usd) && TipJar.hasOther(.monthly, usd)
      && !TipJar.hasOther(.once, usd.filter { Kind.once.presets.contains($0.dollars) }) && !TipJar.hasOther(.monthly, eur))
let twins = [offer(.once, 1, 100, "¥100"), offer(.once, 2, 100, "¥100"), offer(.once, 3, 100, "¥100"), offer(.once, 5, 300, "¥300")]
check("two at one price: one button, one choice", TipJar.choices(.once, twins).map(\.dollars) == [1, 5]
      && TipJar.buttons(.once, twins).map(\.dollars) == [3, 5])

// MARK: - Other Amount

let once = TipJar.choices(.once, usd)
func dollar(_ n: Int) -> TipOffer { once.first { $0.dollars == n }! }
check("exact", TipJar.match("25", once) == .exact(dollar(25)) && TipJar.match("1", once) == .exact(dollar(1)) && TipJar.match("100", once) == .exact(dollar(100)))
check("between: both, never one", TipJar.match("27", once) == .between(dollar(25), dollar(30)) && TipJar.match("99", once) == .between(dollar(75), dollar(100)))
check("above the largest", TipJar.match("101", once) == .above(dollar(100)) && TipJar.match("999999999", once) == .above(dollar(100)))
check("below the smallest", TipJar.match("2", once.filter { $0.dollars >= 5 }) == .below(dollar(5)))
check("nothing there: nothing", TipJar.match("5", []) == .notAnAmount)
for bad in ["", " ", "0", "000", "-5", "+5", "5.5", "5,00", "5.", "five", "$5", "½", "五", "²", "1e3", "1234567890", "5 5", "5\u{0301}"] {
    check("refused: \"\(bad)\"", TipJar.match(bad, once) == .notAnAmount)
}
for good in ["25", " 25 ", "025", "٢٥", "۲۵", "२५", "２５", "๒๕"] {
    check("twenty-five: \"\(good)\"", TipJar.match(good, once) == .exact(dollar(25)))
}
let euros = TipJar.choices(.once, eur), yens = TipJar.choices(.once, yen), wons = TipJar.choices(.once, won)
check("euros: 6 is between 5,99 € and 6,99 €", { if case .between(let a, let b) = TipJar.match("6", euros) { return a.shown == "5,99 €" && b.shown == "6,99 €" }; return false }())
check("euros: 1 is below 1,99 €", TipJar.match("1", euros) == .below(euros[0]))
check("yen: 750 exact, 800 between", { if case .exact(let o) = TipJar.match("750", yens), case .between(let a, let b) = TipJar.match("800", yens) {
    return o.shown == "¥750" && a.shown == "¥750" && b.shown == "¥900" }; return false }())
check("won: 7500 exact", { if case .exact(let o) = TipJar.match("7500", wons) { return o.shown == "₩7500" }; return false }())
var rounded = 0, wrong = 0
for shop in [once, euros, yens, wons] {
    for n in 1...20_000 {
        let m = TipJar.match(String(n), shop), typed = Decimal(n)
        switch m {
        case .exact(let o): if o.price != typed { rounded += 1 }
        case .between(let a, let b):
            if !(a.price < typed && typed < b.price) || shop.contains(where: { a.price < $0.price && $0.price < b.price }) { wrong += 1 }
        case .below(let o): if !(typed < o.price) || o != shop.first { wrong += 1 }
        case .above(let o): if !(typed > o.price) || o != shop.last { wrong += 1 }
        case .notAnAmount: wrong += 1
        }
    }
}
check("80,000 typed amounts: never a rounded one (\(rounded)), always the closest (\(wrong))", rounded == 0 && wrong == 0)
check("the offers to tap", TipJar.match("27", once).offers.map(\.dollars) == [25, 30] && TipJar.match("25", once).offers.count == 1 && TipJar.match("x", once).offers.isEmpty)
for shop in [once, euros, yens, wons] {
    var up: [TipOffer] = [], picked: TipOffer?, typed = ""
    while let next = TipJar.step(typed, picked: picked, up: true, shop), up.count < 100 { up.append(next); picked = next; typed = TipJar.typed(for: next) }
    var down: [TipOffer] = []
    while let next = TipJar.step(typed, picked: picked, up: false, shop), down.count < 100 { down.append(next); picked = next; typed = TipJar.typed(for: next) }
    check("plus goes through every price in \(shop[0].currency), minus back", up == shop && down == shop.dropLast().reversed())
}
check("minus and plus from a typed 27", TipJar.step("27", picked: nil, up: true, once) == dollar(30) && TipJar.step("27", picked: nil, up: false, once) == dollar(25)
      && TipJar.step("", picked: nil, up: false, once) == nil)
check("the field for a price: the whole number at or over it", TipJar.typed(for: dollar(25)) == "25" && TipJar.typed(for: euros[0]) == "2")

// MARK: - "Are You Sure?" before any purchase

let ten = dollar(10)
var flow = TipFlow()
check("the page opens at the amounts", flow.step == .amounts(cancelled: false))
check("no yes there", flow.yes(after: 60) == nil)
flow.choose(ten)
check("an amount leads to Are You Sure?, for a button and a typed one alike", flow.step == .sure(ten))
check("a double tap can't say yes", flow.yes(after: 0) == nil && flow.yes(after: 0.3) == nil && flow.step == .sure(ten) && TipFlow.yesWaits >= 0.5)
let sure = flow.yes(after: TipFlow.yesWaits)
check("yes: that amount, and Apple's sheet", sure?.offer == ten && flow.step == .buying(ten))
check("a second yes does nothing", flow.yes(after: 60) == nil && flow.step == .buying(ten))
flow.goBack(); flow.choose(five)
check("no way off Apple's sheet but its own", flow.step == .buying(ten))
func after(_ o: TipOutcome) -> TipFlow { var f = TipFlow(); f.choose(ten); _ = f.yes(after: 1); f.ended(o); return f }
check("each outcome has its own step", after(.tipped).step == .thanks(ten) && after(.cancelled).step == .amounts(cancelled: true)
      && after(.waiting).step == .waiting(ten) && after(.failed).step == .failed && after(.changed).step == .changed)
for o in TipOutcome.allCases {
    var f = after(o)
    check("after \(o): no yes, so no second charge", f.yes(after: 60) == nil)
    f.goBack(); f.choose(five)
    check("after \(o): another amount asks again", f.step == .sure(five))
}
var waits = after(.waiting); waits.arrived(five.id)
check("another tip's approval changes nothing", waits.step == .waiting(ten))
waits.arrived(ten.id)
check("its own: thank you", waits.step == .thanks(ten))
var idle = TipFlow(); idle.arrived(ten.id); idle.ended(.tipped)
check("no thanks for what this page did not ask", idle.step == .amounts(cancelled: false))
// Every order of eight taps and answers: a purchase only right after its own Are You Sure?, one for each.
enum Tap: CaseIterable { case ten, five, back, fast, yes, tipped, cancelled, failed }
var walks = 0, unasked = 0, twice = 0
func walk(_ f: TipFlow, _ depth: Int, asked: TipOffer?) {
    guard depth > 0 else { walks += 1; return }
    for tap in Tap.allCases {
        var next = f, asks = asked
        switch tap {
        case .ten: next.choose(ten)
        case .five: next.choose(five)
        case .back: next.goBack()
        case .fast, .yes:
            if let c = next.yes(after: tap == .yes ? 5 : 0.1) {
                if f.step != .sure(c.offer) || asks != c.offer || tap == .fast { unasked += 1 }
                asks = nil
                if next.yes(after: 5) != nil { twice += 1 }
            }
        case .tipped: next.ended(.tipped)
        case .cancelled: next.ended(.cancelled)
        case .failed: next.ended(.failed)
        }
        if case .sure(let o) = next.step { asks = o } else if case .buying = next.step {} else { asks = nil }
        walk(next, depth - 1, asked: asks)
    }
}
walk(TipFlow(), 7, asked: nil)
check("\(walks) orders of taps: no purchase without Are You Sure? (\(unasked)), none twice (\(twice))", walks == 2_097_152 && unasked == 0 && twice == 0)

// MARK: - The words

func count(_ s: String, _ part: String) -> Int { s.components(separatedBy: part).count - 1 }
check("the row", Copy.rowTitle == "Tip Jar" && Copy.rowFootnote == "Totally optional. A tip doesn’t unlock anything.")
check("Are You Sure?, one time: the amount, and that it is once", Copy.sureTitle == "Are You Sure?" && count(Copy.sure(ten), "$10.00") == 1
      && Copy.sure(ten).contains("one time") && Copy.sureLength(.once) == "one time" && !Copy.sure(ten).contains("month"))
check("monthly: every amount it takes, that it renews, until canceled", count(Copy.sure(five), "$5.00") == 3 && Copy.sure(five).contains("every month")
      && Copy.sure(five).contains("each month until you cancel") && Copy.sureLength(.monthly) == "every month")
check("where to cancel", Copy.whereToCancel(device: "iPad") == "You can cancel any time, right here in the Tip Jar or in your iPad’s Settings app, under your name › Subscriptions.")
check("the buttons say what they do", Copy.yes(ten) == "Yes, Tip $10.00" && Copy.yes(five) == "Yes, Tip $5.00 a Month" && Copy.goBack == "Go Back")
check("it replaces the one there is", Copy.replaces(runs) == "This replaces your $5.00 a month."
      && Copy.replaces(ActiveTip(id: five.id, shown: nil, ends: nil)) == "This replaces the monthly tip you have now.")
check("the monthly tip that runs", Copy.active(runs) == "You tip $5.00 every month. Thank you so much!"
      && Copy.active(ActiveTip(id: five.id, shown: nil, ends: nil)) == "You tip every month. Thank you so much!"
      && Copy.ends(on: "January 27, 2027") == "You canceled it, so it ends on January 27, 2027." && Copy.manage == "Change or Cancel")
check("canceled, waiting, failed, changed: what was charged, plainly", Copy.cancelled.contains("you weren’t charged") && Copy.waiting.contains("Nothing has been charged yet")
      && Copy.failed.contains("receipts from Apple") && Copy.changed.contains("before anything was charged"))
check("a price not there: the closest, never a promise of the typed one", Copy.found(TipJar.match("27", once)) == "I don’t have that exact amount. These are the closest:"
      && Copy.found(TipJar.match("500", once))?.contains("$100.00") == true && Copy.found(TipJar.match("1", euros))?.contains("1,99 €") == true
      && Copy.found(.exact(ten)) == nil && Copy.found(.notAnAmount) == nil)
check("the monthly footnote", Copy.amountsFootnote(.monthly)?.contains("until you cancel") == true && Copy.amountsFootnote(.once) == nil)
let words = [Copy.rowTitle, Copy.rowFootnote, Copy.intro, Copy.test, Copy.cancelled, Copy.sure(ten), Copy.sure(five), Copy.whereToCancel(device: "iPhone"),
             Copy.thanks, Copy.thanksDetail(ten), Copy.thanksDetail(five), Copy.waiting, Copy.failed, Copy.changed, Copy.active(runs), Copy.restore, Copy.refund]
check("no other tip page in the words, and no em dash", !words.contains { w in
    ["github", "sponsor", "ko-fi", "coffee", "http", "—"].contains { w.lowercased().contains($0) } })

// MARK: - The sources

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
func read(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
/// A source's lines without its comments and blank lines, each with its indentation gone.
func code(_ path: String) -> [String] {
    read(path).components(separatedBy: "\n").map { line in
        let t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("//") { return "" }
        return (t.range(of: " // ").map { String(t[..<$0.lowerBound]) } ?? t).trimmingCharacters(in: .whitespaces)
    }.filter { !$0.isEmpty }
}
var sources: [String] = []
for folder in ["iOSClient", "Sources"] {
    let all = FileManager.default.enumerator(atPath: root.appendingPathComponent(folder).path)
    while let f = all?.nextObject() as? String { if f.hasSuffix(".swift") { sources.append(folder + "/" + f) } }
}
let its = ["iOSClient/TipJar.swift", "iOSClient/TipStore.swift", "iOSClient/TipJarPage.swift"]
check("the sources read (\(sources.count))", sources.count > 200 && its.allSatisfy(sources.contains))

// A tip unlocks nothing: outside the Tip Jar's three files, no line but these names anything of it. None says who tipped.
let allowed: [String: Set<String>] = [
    "iOSClient/SillApp.swift": ["TipStore.shared.listen()"],
    "iOSClient/HostSettingsPanel.swift": [
        "@ObservedObject private var tipStore = TipStore.shared",
        "@State private var tipsShown = HostSettingsPanel.tipsAtStart",
        "TipStore.shared.mock?.opensPage == true",
        ".sheet(isPresented: $tipsShown) { TipJarPage(device: device) }",
        "tipStore.settingsOpened()",
        "h.tips = tipStore.offered",
        "Text(TipJar.Copy.rowTitle).foregroundStyle(Palette.accent)",
        "Footnote(text: TipJar.Copy.rowFootnote)",
    ],
]
let names = try! NSRegularExpression(pattern: #"\b(Tip(Store|Jar|JarPage|Flow|Offer|Outcome|Mock)|ActiveTip|ConfirmedTip|tipStore|StoreKit|SKPayment\w*|currentEntitlements|AppTransaction)\b"#)
var strangers: [String] = []
for s in sources where !its.contains(s) {
    for line in code(s) where names.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
        if !(allowed[s]?.contains(line) ?? false) { strangers.append("\(s): \(line)") }
    }
}
check("a tip unlocks nothing: nobody outside the Tip Jar asks about it \(strangers.prefix(3))", strangers.isEmpty)
for (s, lines) in allowed { let there = Set(code(s)); check("\(s): each of its lines there", lines.isSubset(of: there)) }
let store = code(its[1]), page = code(its[2]), jar = code(its[0])
let release = Array(store.prefix { $0 != "struct TipMock {" })
let keeps = ["AppStorage", "SceneStorage", ".set(", "Keychain", "SecItem", "FileManager", "NotificationCenter", "URLSession", "URLRequest", "StreamClient"]
check("and nothing of it is kept or sent where another could read it", !(jar + release + page).contains { l in keeps.contains { l.contains($0) } })
check("whether someone tips can't be set from outside", release.contains("@Published private(set) var active: ActiveTip?"))

// One way to a purchase.
let buys = (jar + store + page).filter { $0.contains("purchase(") }
check("one purchase in the app, in TipStore.buy \(buys)", buys == ["switch try await purchase(product) {"] && store.contains(buys.first ?? "-"))
check("buy takes a confirmed tip alone", release.filter { $0.contains("func buy(") } == ["func buy(_ confirmed: ConfirmedTip, with purchase: PurchaseAction) async -> TipOutcome {"])
check("only the yes makes one", (jar + store + page).filter { $0.contains("ConfirmedTip(") } == ["return ConfirmedTip(offer)"] && jar.contains("fileprivate init(_ offer: TipOffer) { self.offer = offer }"))
check("at the price Are You Sure? showed, or not at all", release.contains("guard let product = products[confirmed.offer.id], Self.offer(product) == confirmed.offer else { return .changed }"))
check("one at a time", release.contains("guard real, !buying else { return .cancelled }") && release.contains("buying = true") && release.contains("defer { buying = false }"))
let ends = ["case .success(.unverified): return .failed", "case .userCancelled: return .cancelled", "case .pending: return .waiting"]
check("Apple's answers", ends.allSatisfy(release.contains) && release.filter { $0 == "await transaction.finish()" }.count == 2
      && release.filter { $0 == "return .tipped" }.count == 1)
check("the page buys only with the flow's yes", page.contains("guard let confirmed = flow.yes(after: waited) else { return }")
      && page.contains("Task { flow.ended(await store.buy(confirmed, with: purchase)) }") && page.filter { $0.contains("store.buy(") }.count == 1)
check("every price button goes to Are You Sure?", page.contains("flow.choose(offer)") && page.contains("TipButton(title: title(offer)) { choose(offer) }"))
check("no Done beside Are You Sure?, where it could read as a yes", page.contains("if !isAsking {"))
check("no key says yes", !page.contains { $0.contains("keyboardShortcut") || $0.contains("defaultAction") })
check("the sheet can't be swiped away during a purchase", page.contains(".interactiveDismissDisabled(isBuying)"))
check("a monthly tip's page: where to cancel, the privacy policy and the terms", page.contains("Text(TipJar.Copy.whereToCancel(device: device)).foregroundStyle(Palette.muted)")
      && page.contains("Link(TipJar.Copy.privacy, destination: SillLinks.privacy)") && page.contains("Link(TipJar.Copy.terms, destination: SillLinks.terms)"))
check("Apple's own sheet to change or cancel; Restore only on a tap", page.contains(".manageSubscriptionsSheet(isPresented: $managing)")
      && release.filter { $0.contains("AppStore.sync()") }.count == 1 && page.filter { $0.contains("store.restore()") }.count == 1)

// Nothing runs while the switch is off.
check("off: no listener, no request", release.contains("guard real, listener == nil else { return }") && release.contains("guard real, loading == nil else { return }")
      && release.contains("return TipJar.isOn") && release.contains("return TipJar.offered(isOn: TipJar.isOn, offers: offers)"))
check("the prices are the App Store's", release.contains("guard let offer = TipOffer(id: product.id, price: product.price, shown: product.displayPrice,"))
let price = try! NSRegularExpression(pattern: #""[^"\\]*([$€£¥₩]\s?\d|\d[.,]\d\d)"#)
check("no price written in the code", !(jar + release + page).contains { price.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil })
check("made-up products in Debug alone", read(its[1]).contains("#if DEBUG\n/// `-SillTips <state>`") && read(its[1]).hasSuffix("#endif\n"))

// The switch and the texts that would be wrong with it on (docs/release-checklist.md, "Tip Jar").
if TipJar.isOn {
    check("on: the terms no longer say nothing can be bought", !read("site/terms.html").contains("no in-app purchase") && !read("site/terms.html").contains("Neither app sells anything"))
    check("on: the privacy policy names the App Store's part", read("site/privacy.html").contains("Tip Jar"))
    check("on: App Review's notes name the Tip Jar", !read("docs/app-store-metadata.md").contains("no in-app purchase, no ads. No demo account"))
}

// The project, and the local StoreKit file.
let project = read("iOSClient/Sill.xcodeproj/project.pbxproj")
check("four entries for each file", its.allSatisfy { count(project, "/* \(($0 as NSString).lastPathComponent)") == 5 })
check("the StoreKit file is in no target", !project.contains("TipJar.storekit"))
let kit = (try? JSONSerialization.jsonObject(with: Data(read("iOSClient/TipJar.storekit").utf8))) as? [String: Any] ?? [:]
let tips = kit["products"] as? [[String: Any]] ?? [], groups = kit["subscriptionGroups"] as? [[String: Any]] ?? []
let subs = groups.first?["subscriptions"] as? [[String: Any]] ?? []
func listed(_ list: [[String: Any]], _ k: Kind) -> Bool {
    list.map { $0["productID"] as? String } == k.firstSet.map { TipJar.id(k, $0) } && list.map { $0["displayPrice"] as? String } == k.firstSet.map { "\($0).00" }
        && list.allSatisfy { $0["familyShareable"] as? Bool == false }
}
check("the StoreKit file: the 26 one-time tips, consumable", listed(tips, .once) && tips.allSatisfy { $0["type"] as? String == "Consumable" })
check("and the 16 monthly, one group, one level, one month", groups.count == 1 && listed(subs, .monthly)
      && subs.allSatisfy { $0["groupNumber"] as? Int == 1 && $0["recurringSubscriptionPeriod"] as? String == "P1M" })
let texts = (tips + subs).flatMap { $0["localizations"] as? [[String: String]] ?? [] }
check("names and descriptions as short as App Store Connect takes them (30, 45)", texts.count == 42
      && texts.allSatisfy { ($0["displayName"] ?? "").count <= 30 && ($0["description"] ?? "").count <= 45 && !($0["displayName"] ?? "").isEmpty })

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
