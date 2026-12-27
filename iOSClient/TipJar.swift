import Foundation

/// The Tip Jar (Noah, 2026-12-27; docs/tip-jar-plan.md): one-time and monthly tips through the App Store, from Settings ›
/// About and Help. This is everything about it that needs no StoreKit: the products' ids, where they are offered, which
/// amounts are buttons, what a typed amount finds, the steps from an amount to Apple's sheet (`TipFlow`, whose "Are you
/// sure?" nothing goes round), where that page puts its two buttons (`SurePlace`), and every word a person reads.
///
/// It has no switch in the code. It is turned on and off in App Store Connect, with no new version of Sill: the row shows
/// while the App Store has tips to sell and is absent, with no message, while it has none (`offered`).
///
/// A tip unlocks nothing: every feature is free for everyone, and no code outside TipJar, TipStore and TipJarPage may ask
/// whether someone tipped (Tests/checks/tip-jar reads the sources for it).
///
/// Pure (Foundation), so Tests/checks/tip-jar compiles it alone. StoreKit is in TipStore, the pages in TipJarPage.
enum TipJar {
    enum Kind: String, CaseIterable, Equatable, Hashable {
        /// A consumable.
        case once
        /// An auto-renewable subscription of one month, all of them in one group at one level.
        case monthly

        /// The smallest and the largest tip, in US dollars (Noah, 2026-12-27).
        var range: ClosedRange<Int> { self == .once ? 1...250 : 1...100 }
        /// The whole US dollars there may be a product for: every one up to 50, then every fifth. More than there are, so
        /// that one can be added in App Store Connect with no new version of Sill.
        func mayExist(_ dollars: Int) -> Bool { range.contains(dollars) && (dollars <= 50 || dollars % 5 == 0) }
        /// The amounts with a button of their own; any other is under Other Amount.
        var presets: [Int] { self == .once ? [3, 5, 10, 20, 50, 100] : [1, 3, 5, 10, 20, 50] }
        /// The products made first, 21 and 18 (docs/tip-jar-plan.md): every dollar up to 10, then wider steps.
        var firstSet: [Int] {
            (Array(1...10) + [15, 20, 25, 30, 40, 50, 75, 100, 150, 200, 250]).filter(range.contains)
        }
    }

    // MARK: - The products' ids

    /// `me.saffer.sill.tip.once.025`: a one-time tip whose price in the US is 25 dollars. The number names the product; what
    /// a person sees and pays is always the App Store's own price.
    static func id(_ kind: Kind, _ dollars: Int) -> String {
        let digits = String(dollars)
        return "me.saffer.sill.tip.\(kind.rawValue)." + String(repeating: "0", count: max(0, 3 - digits.count)) + digits
    }

    /// What an id says, or nil for one that is not a tip's.
    static func parse(_ id: String) -> (kind: Kind, dollars: Int)? {
        guard let dot = id.lastIndex(of: "."), let dollars = Int(id[id.index(after: dot)...]) else { return nil }
        return Kind.allCases.first { $0.mayExist(dollars) && self.id($0, dollars) == id }.map { ($0, dollars) }
    }

    /// Every id the app asks the App Store for, in one call; it leaves out the ones it does not sell.
    static let allIDs: [String] = Kind.allCases.flatMap { kind in kind.range.filter(kind.mayExist).map { id(kind, $0) } }

    // MARK: - Where

    /// The App Store countries with no tips, for now (Noah, 2026-12-27: "I wouldn't sell tips in the EU by day one"): the 27
    /// of the European Union, by the three letters StoreKit names a country with (`Storefront.countryCode`, ISO 3166-1
    /// alpha-3). The one list: next/tip-jar's create-products.py and the check read it from here. The products are not on
    /// sale there either (App Store Connect); this holds even if one were.
    static let noTipsIn: Set<String> = [
        "AUT", "BEL", "BGR", "HRV", "CYP", "CZE", "DNK", "EST", "FIN", "FRA", "DEU", "GRC", "HUN", "IRL",
        "ITA", "LVA", "LTU", "LUX", "MLT", "NLD", "POL", "PRT", "ROU", "SVK", "SVN", "ESP", "SWE",
    ]

    /// Whether tips are shown and sold in an App Store country: the Apple Account's own, wherever the person is. Not where
    /// the App Store does not say which it is.
    static func sells(in country: String?) -> Bool {
        guard let country, country.count == 3 else { return false }
        return !noTipsIn.contains(country.uppercased())
    }

    // MARK: - What shows

    /// Whether Settings has the Tip Jar's row: the App Store returned a tip, in a country with tips. It returns none before
    /// Apple approved the products, while they are removed from sale, while the Paid Apps Agreement is not active, in a
    /// country they are not sold in, and offline. (TestFlight's own App Store returns them on sale or not.)
    static func offered(in country: String?, offers: [TipOffer]) -> Bool { sells(in: country) && !offers.isEmpty }

    /// How long the App Store's answer is good for: Settings opened later asks again, so tips removed from sale go away in
    /// an app that was left running.
    static let answerLasts: TimeInterval = 60 * 60

    /// Whether the answer from `age` ago still holds: it had tips, it is no older than `answerLasts`, and the App Store's
    /// country is still the one it was for.
    static func holds(_ offers: [TipOffer], age: TimeInterval, for then: String?, in now: String?) -> Bool {
        !offers.isEmpty && (0..<answerLasts).contains(age) && then == now && now != nil
    }

    /// The kinds there is something of, in order: with one, no One Time | Monthly control.
    static func kinds(_ offers: [TipOffer]) -> [Kind] { Kind.allCases.filter { kind in offers.contains { $0.kind == kind } } }

    /// The offers of `kind` by price, one for each price, without the monthly tip the person has.
    static func choices(_ kind: Kind, _ offers: [TipOffer], active: ActiveTip? = nil) -> [TipOffer] {
        onePerPrice(offers.filter { $0.kind == kind && $0.id != active?.id })
    }

    /// The buttons: the presets the App Store returned.
    static func buttons(_ kind: Kind, _ offers: [TipOffer], active: ActiveTip? = nil) -> [TipOffer] {
        onePerPrice(offers.filter { $0.kind == kind && $0.id != active?.id && kind.presets.contains($0.dollars) })
    }

    /// Other Amount shows only where it finds more than the buttons do.
    static func hasOther(_ kind: Kind, _ offers: [TipOffer]) -> Bool {
        offers.contains { $0.kind == kind && !kind.presets.contains($0.dollars) }
    }

    /// Two products can come to one price in another currency: the smaller id stands for both.
    private static func onePerPrice(_ offers: [TipOffer]) -> [TipOffer] {
        var seen = Set<Decimal>()
        return offers.sorted { ($0.price, $0.dollars) < ($1.price, $1.dollars) }.filter { seen.insert($0.price).inserted }
    }

    // MARK: - Other Amount

    /// What a typed amount finds among the prices there are. Never a rounded amount: where there is no product at exactly
    /// that price, the person taps one of the closest.
    enum Match: Equatable {
        case exact(TipOffer)
        case between(TipOffer, TipOffer)
        /// Less than the smallest, or more than the largest, there is.
        case below(TipOffer)
        case above(TipOffer)
        /// Nothing typed, zero, or not a whole number.
        case notAnAmount

        /// The offers to tap, in order.
        var offers: [TipOffer] {
            switch self {
            case .exact(let o), .below(let o), .above(let o): return [o]
            case .between(let a, let b): return [a, b]
            case .notAnAmount: return []
            }
        }
    }

    static func match(_ typed: String, _ choices: [TipOffer]) -> Match {
        let sorted = onePerPrice(choices)
        guard let amount = whole(typed), let first = sorted.first, let last = sorted.last else { return .notAnAmount }
        let price = Decimal(amount)
        if let exact = sorted.first(where: { $0.price == price }) { return .exact(exact) }
        if price < first.price { return .below(first) }
        guard let above = sorted.firstIndex(where: { $0.price > price }) else { return .above(last) }
        return .between(sorted[above - 1], sorted[above])
    }

    /// A whole number of one or more, in any script's decimal digits, with spaces around it; nil for anything else.
    static func whole(_ typed: String) -> Int? {
        let digits = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...9).contains(digits.count) else { return nil }
        var n = 0
        for c in digits {
            guard c.unicodeScalars.count == 1, c.unicodeScalars.first?.properties.numericType == .decimal,
                  let digit = c.wholeNumberValue else { return nil }
            n = n * 10 + digit
        }
        return n > 0 ? n : nil
    }

    /// Minus and plus: the next price there is below or above the one they last landed on (`picked`), or else what is
    /// typed; from nothing, plus is the smallest. Nil at an end.
    static func step(_ typed: String, picked: TipOffer?, up: Bool, _ choices: [TipOffer]) -> TipOffer? {
        let sorted = onePerPrice(choices)
        guard let price = picked?.price ?? whole(typed).map({ Decimal($0) }) else { return up ? sorted.first : nil }
        return up ? sorted.first { $0.price > price } : sorted.last { $0.price < price }
    }

    /// What the field says for a price minus or plus landed on: the whole number at or just over it ("6" for 5,99 €; the
    /// button under it says 5,99 €).
    static func typed(for offer: TipOffer) -> String {
        var price = offer.price, up = Decimal()
        NSDecimalRound(&up, &price, 0, .up)
        return "\(up)"
    }
}

/// One tip the App Store sells here: its price as the App Store writes it.
struct TipOffer: Equatable, Hashable, Identifiable {
    let id: String
    let kind: TipJar.Kind
    /// The number in its id.
    let dollars: Int
    let price: Decimal
    /// The App Store's own words for the price (`Product.displayPrice`): what every page shows.
    let shown: String
    /// "USD", beside Other Amount.
    let currency: String

    /// Nil for an id that is not a tip's, or one with no price.
    init?(id: String, price: Decimal, shown: String, currency: String) {
        guard let (kind, dollars) = TipJar.parse(id), price > 0, !shown.isEmpty else { return nil }
        self.id = id; self.kind = kind; self.dollars = dollars
        self.price = price; self.shown = shown; self.currency = currency
    }
}

/// The monthly tip that runs now, on this Apple Account. Shown on the Tip Jar's page and nowhere else.
struct ActiveTip: Equatable {
    let id: String
    /// Its price, or nil where the App Store no longer lists it.
    let shown: String?
    /// The day it ends, once it is canceled; nil while it renews.
    let ends: Date?
}

/// What became of a tip once Apple's sheet closed.
enum TipOutcome: String, CaseIterable, Equatable {
    case tipped, cancelled
    /// Ask to Buy: someone has to approve it.
    case waiting
    case failed
    /// The price was no longer the one on "Are You Sure?", so Apple's sheet was never asked for.
    case changed
}

/// A tip the person said yes to on "Are You Sure?". `TipStore.buy`, the one way to a purchase, takes nothing else, and only
/// `TipFlow.yes` can make one: its init is this file's.
struct ConfirmedTip: Equatable {
    let offer: TipOffer
    fileprivate init(_ offer: TipOffer) { self.offer = offer }
}

/// The steps of the Tip Jar's page. An amount leads to "Are You Sure?" and nowhere else; only a yes there leads on.
struct TipFlow: Equatable {
    enum Step: Equatable {
        /// The amounts; `cancelled` after Apple's sheet was closed without a tip.
        case amounts(cancelled: Bool)
        case sure(TipOffer)
        /// Apple's own sheet is up.
        case buying(TipOffer)
        case thanks(TipOffer)
        case waiting(TipOffer)
        case failed
        case changed
    }

    private(set) var step: Step = .amounts(cancelled: false)

    /// Yes takes no tap in its first moment, so the second tap of a double tap on an amount can't be a yes.
    static let yesWaits = 0.7

    mutating func choose(_ offer: TipOffer) {
        guard case .amounts = step else { return }
        step = .sure(offer)
    }

    /// Back to the amounts, from anywhere but Apple's sheet.
    mutating func goBack() {
        if case .buying = step { return }
        step = .amounts(cancelled: false)
    }

    /// Yes, `seconds` after "Are You Sure?" showed. Once: a second tap finds the step gone.
    mutating func yes(after seconds: Double) -> ConfirmedTip? {
        guard case .sure(let offer) = step, seconds >= Self.yesWaits else { return nil }
        step = .buying(offer)
        return ConfirmedTip(offer)
    }

    mutating func ended(_ outcome: TipOutcome) {
        guard case .buying(let offer) = step else { return }
        switch outcome {
        case .tipped: step = .thanks(offer)
        case .cancelled: step = .amounts(cancelled: true)
        case .waiting: step = .waiting(offer)
        case .failed: step = .failed
        case .changed: step = .changed
        }
    }

    /// A tip that waited for approval went through while its page is still open.
    mutating func arrived(_ id: String) {
        guard case .waiting(let offer) = step, offer.id == id else { return }
        step = .thanks(offer)
    }
}

/// Where "Are You Sure?" puts Go Back (Noah, 2026-12-27: where the last button was, so that a second tap can't be a yes).
/// Yes is at the bottom of the page, and never under the finger that chose the amount. Numbers are the screen's own points,
/// from the top.
enum SurePlace: Equatable {
    /// Right where the amount's button was, `gap` under the words.
    case there(gap: Double)
    /// Over Yes: the words reach to where the button was, or nothing was tapped (a hardware keyboard's Return).
    case overYes
    /// At the bottom, `gap` under Yes: the button was where Yes would be, so Yes stands clear over that place.
    case underYes(gap: Double)

    /// The least room between the words and a button under them, and between the two buttons.
    static let room = 8.0

    /// `underYes`'s gap, or nil.
    var underYes: Double? { if case .underYes(let gap) = self { return gap } else { return nil } }

    /// `tapped`: the amount's button. `wordsEnd`: where this page's words end. `bottom`: the page's lowest button.
    static func place(tapped: ClosedRange<Double>?, wordsEnd: Double, bottom: ClosedRange<Double>) -> SurePlace {
        guard let tapped else { return .overYes }
        if tapped.overlaps(bottom) { return .underYes(gap: max(10, bottom.lowerBound - tapped.lowerBound + room)) }
        guard tapped.lowerBound >= wordsEnd + room, tapped.upperBound <= bottom.lowerBound - room else { return .overYes }
        return .there(gap: tapped.lowerBound - wordsEnd)
    }
}

// MARK: - The words

extension TipJar {
    /// Every word of the Tip Jar. Prices are only ever the App Store's (`TipOffer.shown`), handed in.
    enum Copy {
        static let rowTitle = "Tip Jar"
        static let rowFootnote = "Totally optional. A tip doesn’t unlock anything."

        static let pageTitle = "Tip Jar"
        static let intro = "Sill is free, and a tip doesn’t unlock anything. It just really helps me keep working on it. Thank you so much!"
        static let test = "This is a test version, so you won’t be charged."
        static func tab(_ kind: Kind) -> String { kind == .once ? "One Time" : "Monthly" }
        static func amountsFootnote(_ kind: Kind) -> String? {
            kind == .monthly ? "A monthly tip renews every month until you cancel." : nil
        }
        /// VoiceOver on an amount's button.
        static func amountLabel(_ offer: TipOffer) -> String {
            offer.kind == .once ? "Tip \(offer.shown), one time" : "Tip \(offer.shown) every month"
        }
        /// For a page that is open while the tips are taken off sale.
        static let noneNow = "Tips aren’t available right now."
        static let cancelled = "No problem! You didn’t tip, and you weren’t charged."

        static let other = "Other Amount"
        /// Over the prices a typed amount found; nil where it found itself, or nothing.
        static func found(_ match: Match) -> String? {
            switch match {
            case .exact, .notAnAmount: return nil
            case .between: return "I don’t have that exact amount. These are the closest:"
            case .below(let smallest): return "The smallest tip here is \(smallest.shown)."
            case .above(let largest): return "That’s so generous! The most you can tip here is \(largest.shown)."
            }
        }
        static func tipButton(_ offer: TipOffer) -> String { "Tip \(offer.shown)" }

        static let sureTitle = "Are You Sure?"
        /// Under the amount in large type. A subscription's page has to say its name (Apple's agreement, Schedule 2, 3.8).
        static func sureLength(_ kind: Kind) -> String { kind == .once ? "one time" : "Monthly Tip, every month" }
        static func sure(_ offer: TipOffer) -> String {
            offer.kind == .once
                ? "Tip \(offer.shown) once? Nothing gets unlocked. Sill is free either way."
                : "Just making sure! You’re about to tip \(offer.shown) every month. You’ll pay \(offer.shown) today, then \(offer.shown) each month until you cancel."
        }
        /// Where to cancel, on a monthly tip's "Are You Sure?".
        static func whereToCancel(device: String) -> String {
            "You can cancel any time, right here in the Tip Jar or in your \(device)’s Settings app, under your name › Subscriptions."
        }
        /// For someone who has a monthly tip already.
        static func replaces(_ active: ActiveTip) -> String {
            active.shown.map { "This replaces your \($0) a month." } ?? "This replaces the monthly tip you have now."
        }
        static func yes(_ offer: TipOffer) -> String {
            offer.kind == .once ? "Yes, Tip \(offer.shown)" : "Yes, Tip \(offer.shown) a Month"
        }
        static let goBack = "Go Back"
        static let buying = "Waiting for the App Store"
        static let privacy = "Privacy Policy"
        static let terms = "Terms"

        static let thanksTitle = "Thank You"
        static let thanks = "Thank you so much! This genuinely means a lot."
        static func thanksDetail(_ offer: TipOffer) -> String {
            offer.kind == .once ? "You tipped \(offer.shown), one time."
                : "You tip \(offer.shown) every month now. You can change or cancel it here any time."
        }
        static let waitingTitle = "Almost There"
        static let waiting = "Waiting for approval. Nothing has been charged yet."
        static let failedTitle = "Something Went Wrong"
        static let failed = "That didn’t go through, and I don’t think you were charged. Your receipts from Apple will tell you for sure."
        static let changedTitle = "The Price Changed"
        static let changed = "The price just changed, so I stopped before anything was charged. Please pick your amount again."

        static func active(_ tip: ActiveTip) -> String {
            tip.shown.map { "You tip \($0) every month. Thank you so much!" } ?? "You tip every month. Thank you so much!"
        }
        static func ends(on day: String) -> String { "You canceled it, so it ends on \(day)." }
        static let manage = "Change or Cancel"
        static let restore = "Restore Purchases"
        static let refund = "Ask Apple for a Refund"
    }
}
