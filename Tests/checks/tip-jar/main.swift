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
      && TipJar.id(.once, 250) == "me.saffer.sill.tip.once.250")
check("one time from 1 to 250 dollars, monthly from 1 to 100", Kind.once.range == 1...250 && Kind.monthly.range == 1...100)
check("150 ids in the one question, none twice: every dollar to 50, then every fifth", TipJar.allIDs.count == 150 && Set(TipJar.allIDs).count == 150
      && Kind.allCases.allSatisfy { k in k.range.filter(k.mayExist) == Array(1...50) + Array(stride(from: 55, through: k.range.upperBound, by: 5)) })
check("every id read back", TipJar.allIDs.allSatisfy { id in TipJar.parse(id).map { TipJar.id($0.kind, $0.dollars) == id } ?? false })
for bad in ["", "me.saffer.sill.tip.once", "me.saffer.sill.tip.once.5", "me.saffer.sill.tip.once.000", "me.saffer.sill.tip.once.051", "me.saffer.sill.tip.once.255",
            "me.saffer.sill.tip.monthly.105", "me.saffer.sill.tip.yearly.005", "me.saffer.sill.other.005", "x.me.saffer.sill.tip.once.005"] {
    check("no tip: \"\(bad)\"", TipJar.parse(bad) == nil)
}
check("the buttons, one time", Kind.once.presets == [3, 5, 10, 20, 50, 100])
check("the buttons, monthly", Kind.monthly.presets == [1, 3, 5, 10, 20, 50])
check("the first products, 21 and 18", Kind.once.firstSet == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 25, 30, 40, 50, 75, 100, 150, 200, 250]
      && Kind.monthly.firstSet == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 25, 30, 40, 50, 75, 100])
for k in Kind.allCases {
    check("\(k): the buttons are among the first products, and those in its range",
          Set(k.presets).isSubset(of: k.firstSet) && k.firstSet.allSatisfy(k.mayExist) && k.firstSet == k.firstSet.sorted()
              && k.firstSet.first == k.range.lowerBound && k.firstSet.last == k.range.upperBound)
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

check("no row: nothing returned by the App Store, which is how tips are off", !TipJar.offered(in: "USA", offers: []))
check("the row: one tip is enough, with nothing to switch on in the code", TipJar.offered(in: "USA", offers: [usd[0]]))
// The 27 as Apple names them on its page of App Store countries, by ISO 3166's two letters; Foundation knows the three.
let union = ["AT", "BE", "BG", "HR", "CY", "CZ", "DK", "EE", "FI", "FR", "DE", "GR", "HU", "IE", "IT", "LV", "LT", "LU", "MT", "NL", "PL", "PT",
             "RO", "SK", "SI", "ES", "SE"]
func three(_ two: String) -> String {
    let all = ["AT": "AUT", "BE": "BEL", "BG": "BGR", "HR": "HRV", "CY": "CYP", "CZ": "CZE", "DK": "DNK", "EE": "EST", "FI": "FIN", "FR": "FRA",
               "DE": "DEU", "GR": "GRC", "HU": "HUN", "IE": "IRL", "IT": "ITA", "LV": "LVA", "LT": "LTU", "LU": "LUX", "MT": "MLT", "NL": "NLD",
               "PL": "POL", "PT": "PRT", "RO": "ROU", "SK": "SVK", "SI": "SVN", "ES": "ESP", "SE": "SWE"]
    return all[two] ?? "?"
}
check("no tips in the EU: the 27 and no other", union.count == 27 && TipJar.noTipsIn == Set(union.map(three)))
check("each of the 27: no row, even if the App Store returned every tip", union.allSatisfy { !TipJar.offered(in: three($0), offers: usd) && !TipJar.sells(in: three($0)) })
check("the row elsewhere, Europe outside the EU too", ["USA", "CAN", "GBR", "CHE", "NOR", "ISL", "JPN", "AUS", "BRA", "IND", "TUR", "UKR"].allSatisfy { TipJar.offered(in: $0, offers: usd) })
check("no row where the App Store doesn't say which country", [nil, "", "DE", "US", "EURO"].allSatisfy { !TipJar.offered(in: $0, offers: usd) } && !TipJar.sells(in: "deu"))
// How long an answer holds.
let hour = TipJar.answerLasts
check("the answer holds for an hour, for its own country", hour == 3600 && TipJar.holds(usd, age: 0, for: "USA", in: "USA") && TipJar.holds(usd, age: hour - 1, for: "USA", in: "USA"))
check("asked again: after the hour, for another country, with none, or not knowing where", !TipJar.holds(usd, age: hour, for: "USA", in: "USA")
      && !TipJar.holds(usd, age: 5, for: "USA", in: "CAN") && !TipJar.holds([], age: 5, for: "USA", in: "USA") && !TipJar.holds(usd, age: 5, for: nil, in: nil)
      && !TipJar.holds(usd, age: -5, for: "USA", in: "USA"))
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
check("and one-time tips are, all of them", TipJar.choices(.once, usd, active: runs).count == 21)
check("Other Amount only where there is more than the buttons", TipJar.hasOther(.once, usd) && TipJar.hasOther(.monthly, usd)
      && !TipJar.hasOther(.once, usd.filter { Kind.once.presets.contains($0.dollars) }) && !TipJar.hasOther(.monthly, eur))
let twins = [offer(.once, 1, 100, "¥100"), offer(.once, 2, 100, "¥100"), offer(.once, 3, 100, "¥100"), offer(.once, 5, 300, "¥300")]
check("two at one price: one button, one choice", TipJar.choices(.once, twins).map(\.dollars) == [1, 5]
      && TipJar.buttons(.once, twins).map(\.dollars) == [3, 5])

// MARK: - Other Amount

let once = TipJar.choices(.once, usd)
func dollar(_ n: Int) -> TipOffer { once.first { $0.dollars == n }! }
check("exact", TipJar.match("25", once) == .exact(dollar(25)) && TipJar.match("1", once) == .exact(dollar(1)) && TipJar.match("250", once) == .exact(dollar(250)))
check("between: both, never one", TipJar.match("27", once) == .between(dollar(25), dollar(30)) && TipJar.match("120", once) == .between(dollar(100), dollar(150)))
check("above the largest", TipJar.match("251", once) == .above(dollar(250)) && TipJar.match("999999999", once) == .above(dollar(250)))
let each = TipJar.choices(.monthly, usd)
check("monthly: 100 is there, 101 and 250 are above it", { if case .exact(let o) = TipJar.match("100", each) { return o.dollars == 100 }; return false }()
      && ["101", "250"].allSatisfy { TipJar.match($0, each) == .above(each.last!) } && each.last?.dollars == 100)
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

// Are You Sure? has its buttons in one place, so a second tap can land on Yes: it must do nothing there. Points from the top of the
// screen, measured on the drawing of the page (2026-12-27): the amounts' buttons with the list not scrolled (each row, then the
// button of a typed 25 and of a typed 27), and the two buttons of Are You Sure?, the same one time, typed and monthly.
struct Screen { let name: String, rows: [ClosedRange<Double>], page: ClosedRange<Double>, back: ClosedRange<Double>, yes: ClosedRange<Double> }
let screens = [Screen(name: "iPhone", rows: [310...360, 370...420, 514...564, 586...636], page: 62...874, back: 718...768, yes: 778...828),
               Screen(name: "the closed Duo", rows: [256...306, 316...366, 460...510, 532...582], page: 8...678, back: 538...588, yes: 598...648),
               Screen(name: "iPad mini", rows: [442...492, 502...552, 646...696, 698...748], page: 216...916, back: 794...844, yes: 854...904)]
for s in screens {
    check("\(s.name): no amount's button is where Yes comes up, with the list not scrolled", !s.rows.contains { $0.overlaps(s.yes) })
}
// Scrolled, a button can be anywhere: every point of the page, every hundredth of a second of the wait.
var seconds = 0, onYes = 0, said = 0, stuck = 0
for s in screens {
    for y in stride(from: s.page.lowerBound, through: s.page.upperBound, by: 1) {
        for hundredth in 0..<70 {
            var f = TipFlow(); f.choose(ten); seconds += 1
            if s.yes.contains(y) {
                onYes += 1
                if f.yes(after: Double(hundredth) / 100) != nil || f.step != .sure(ten) { said += 1 }
            } else if s.back.contains(y) {
                f.goBack()
                if f.step != .amounts(cancelled: false) { stuck += 1 }
            }
        }
    }
}
check("\(seconds) second taps within 0.7 s: \(onYes) land on Yes and none says it (\(said)); Go Back answers each (\(stuck))", onYes > 10_000 && said == 0 && stuck == 0)
check("the wait: twice a double tap (0.35 s), and short enough for a yes that is meant", TipFlow.yesWaits >= 0.7 && TipFlow.yesWaits <= 1)

// MARK: - The words

func count(_ s: String, _ part: String) -> Int { s.components(separatedBy: part).count - 1 }
check("the row", Copy.rowTitle == "Tip Jar" && Copy.rowFootnote == "Totally optional. A tip doesn’t unlock anything.")
check("Are You Sure?, one time: the amount, and that it is once", Copy.sureTitle == "Are You Sure?" && Copy.sure(ten) == "Tip $10.00 once? Nothing gets unlocked. Sill is free either way."
      && Copy.sureLength(.once) == "one time" && !Copy.sure(ten).contains("month"))
check("monthly: its text", Copy.sure(five) == "Just making sure! You’re about to tip $5.00 every month. You’ll pay $5.00 today, then $5.00 each month until you cancel.")
check("monthly: every amount it takes, that it renews, until canceled", count(Copy.sure(five), "$5.00") == 3 && Copy.sure(five).contains("every month")
      && Copy.sure(five).contains("each month until you cancel") && Copy.sureLength(.monthly) == "Monthly Tip, every month")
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
      && Copy.found(TipJar.match("500", once))?.contains("$250.00") == true && Copy.found(TipJar.match("1", euros))?.contains("1,99 €") == true
      && Copy.found(.exact(ten)) == nil && Copy.found(.notAnAmount) == nil)
check("the monthly footnote", Copy.amountsFootnote(.monthly)?.contains("until you cancel") == true && Copy.amountsFootnote(.once) == nil)
let words = [Copy.rowTitle, Copy.rowFootnote, Copy.intro, Copy.test, Copy.noneNow, Copy.cancelled, Copy.sure(ten), Copy.sure(five), Copy.whereToCancel(device: "iPhone"),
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
        "RowName(TipJar.Copy.rowTitle).foregroundStyle(Palette.accent)",
        "case .tips: return TipJar.Copy.rowTitle",
        "case .tips: return [TipJar.Copy.rowFootnote]",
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
// One layout, whichever way someone came: the whole of the page as text, with no `if` in it.
let laid = page.firstIndex(of: "private func sure(_ offer: TipOffer) -> some View {").map { Array(page[$0...].prefix { $0 != "private func sureWords(_ offer: TipOffer) -> some View {" }) } ?? []
check("Are You Sure?: one layout for every tip, Go Back right over Yes at the bottom, only the words scrolling", laid == [
    "private func sure(_ offer: TipOffer) -> some View {", "VStack(spacing: 0) {",
    "ScrollView {", "sureWords(offer)", ".padding(.horizontal, 24)", ".frame(maxWidth: 520)", ".frame(maxWidth: .infinity)", "}", ".scrollBounceBehavior(.basedOnSize)",
    "VStack(spacing: 10) {", "goBack", "yesButton(offer)", "}", ".padding(.horizontal, 24)", ".padding(.vertical, 12)", ".frame(maxWidth: 520)", ".frame(maxWidth: .infinity)",
    ".background(Palette.bar)", "}", ".onAppear { sureSince = .now }", ".ignoresSafeArea(.keyboard)", "}"])
check("both ways to that page draw it", page.contains("case .sure(let offer): sure(offer)") && page.contains("case .buying(let offer): sure(offer)")
      && page.filter { $0 == "goBack" }.count == 1 && page.filter { $0.contains("yesButton(") }.count == 2)
check("Yes waits from when the page is up, not only from the tap", page.filter { $0.contains("sureSince = .now") }.count == 2
      && page.contains("let waited = sureSince.duration(to: .now) / .seconds(1)"))
check("Go Back answers at once", page.contains("TipButton(title: TipJar.Copy.goBack) { flow.goBack() }") && page.contains("Button(action: action) {")
      && page.filter { $0.contains(".disabled(") } == [".disabled(isBuying)", ".disabled(restoring)", ".disabled(busy)"])
check("no Done beside Are You Sure?, where it could read as a yes", page.contains("if !isAsking {"))
check("no key says yes", !page.contains { $0.contains("keyboardShortcut") || $0.contains("defaultAction") })
check("the sheet can't be swiped away during a purchase", page.contains(".interactiveDismissDisabled(isBuying)"))
check("a monthly tip's page: where to cancel, the privacy policy and the terms", page.contains("Text(TipJar.Copy.whereToCancel(device: device)).foregroundStyle(Palette.muted)")
      && page.contains("Link(TipJar.Copy.privacy, destination: SillLinks.privacy)") && page.contains("Link(TipJar.Copy.terms, destination: SillLinks.terms)"))
check("Apple's own sheet to change or cancel; Restore only on a tap", page.contains(".manageSubscriptionsSheet(isPresented: $managing)")
      && release.filter { $0.contains("AppStore.sync()") }.count == 1 && page.filter { $0.contains("store.restore()") }.count == 1)

// On and off from App Store Connect: no switch in the code, no message, and the country read before the App Store is asked.
check("no switch in the code: the row is what the App Store returned", !(jar + store + page).contains { $0.contains("isOn") }
      && release.contains("return TipJar.offered(in: country, offers: offers)"))
check("one listener, one request at a time", release.contains("guard real, listener == nil else { return }") && release.contains("guard real, loading == nil else { return }"))
func at(_ line: String) -> Int { release.firstIndex(of: line) ?? -1 }
let asks = "let found = (try? await Product.products(for: TipJar.allIDs)) ?? []"
check("the country first, read each time, then the products, in one question", at("let here = await Storefront.current?.countryCode") > 0
      && at("let here = await Storefront.current?.countryCode") < at("guard TipJar.sells(in: here) else { country = here; offers = []; products = [:]; return }")
      && at("guard TipJar.sells(in: here) else { country = here; offers = []; products = [:]; return }") < at("if TipJar.holds(offers, age: age, for: country, in: here) { return }")
      && at("if TipJar.holds(offers, age: age, for: country, in: here) { return }") < at(asks) && release.filter { $0.contains("Product.products(") }.count == 1)
let lands = "guard TipJar.sells(in: await Storefront.current?.countryCode) else { offers = []; return .failed }"
check("and again right before Apple's sheet", at(lands) > at("buying = true") && at(lands) < at("switch try await purchase(product) {"))
check("removed from sale meanwhile: the tips go", at("} catch Product.PurchaseError.productUnavailable, StoreKitError.notAvailableInStorefront {") > 0
      && release[at("} catch Product.PurchaseError.productUnavailable, StoreKitError.notAvailableInStorefront {") + 1] == "offers = []")
check("the page left open says so, and offers none", page.contains("if !store.offered { Section { Text(TipJar.Copy.noneNow).foregroundStyle(Palette.text) } } else { tips }"))
check("Debug asks Apple only with -SillTipsStore", release.contains("return mock == nil && UserDefaults.standard.bool(forKey: \"SillTipsStore\")"))
check("the prices are the App Store's", release.contains("guard let offer = TipOffer(id: product.id, price: product.price, shown: product.displayPrice,"))
let price = try! NSRegularExpression(pattern: #""[^"\\]*([$€£¥₩]\s?\d|\d[.,]\d\d)"#)
check("no price written in the code", !(jar + release + page).contains { price.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil })
check("made-up products in Debug alone", read(its[1]).contains("#if DEBUG\n/// `-SillTips <state>`") && read(its[1]).hasSuffix("#endif\n"))

// The texts that go with it: App Review's note, and the steps in App Store Connect with the 27 countries.
let metadata = read("docs/app-store-metadata.md"), steps = read("docs/release-checklist.md")
let note = metadata.components(separatedBy: "<!-- tip-jar note -->").dropFirst().first ?? ""
check("App Review's note: where, what it unlocks, the EU, off sale, in ASCII", note.allSatisfy(\.isASCII) && note.utf8.count < 1000
      && ["Settings > About and Help > Tip Jar", "unlock nothing", "EU", "removed from sale", "auto-renewable", "Are You Sure?"].allSatisfy(note.contains))
let names27 = ["Austria", "Belgium", "Bulgaria", "Croatia", "Cyprus", "Czechia", "Denmark", "Estonia", "Finland", "France", "Germany", "Greece", "Hungary",
               "Ireland", "Italy", "Latvia", "Lithuania", "Luxembourg", "Malta", "Netherlands", "Poland", "Portugal", "Romania", "Slovakia", "Slovenia", "Spain", "Sweden"]
check("the checklist names the 27 to leave out", steps.contains(names27.joined(separator: ", ")))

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
check("the StoreKit file: the 21 one-time tips, consumable", listed(tips, .once) && tips.allSatisfy { $0["type"] as? String == "Consumable" })
check("and the 18 monthly, one group, one level, one month", groups.count == 1 && listed(subs, .monthly)
      && subs.allSatisfy { $0["groupNumber"] as? Int == 1 && $0["recurringSubscriptionPeriod"] as? String == "P1M" })
let texts = (tips + subs).flatMap { $0["localizations"] as? [[String: String]] ?? [] }
check("names and descriptions as short as App Store Connect takes them (30, 45)", texts.count == 39
      && texts.allSatisfy { ($0["displayName"] ?? "").count <= 30 && ($0["description"] ?? "").count <= 45 && !($0["displayName"] ?? "").isEmpty })

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
