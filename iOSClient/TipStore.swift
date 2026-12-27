import StoreKit
import SwiftUI

/// The Tip Jar's App Store side, StoreKit 2 and nothing else: no server, no account, nothing kept or sent by Sill. The rules
/// and words are TipJar's, the pages TipJarPage's; no other file imports StoreKit (Tests/checks/tip-jar).
///
/// One listener from launch, which waits and takes no time at rest (`listen`), and one request for the products when Settings
/// opens (`settingsOpened`), asked again only once its answer no longer holds (`TipJar.holds`). In a country with no tips
/// (`TipJar.noTipsIn`) the App Store is not even asked for them.
@MainActor
final class TipStore: ObservableObject {
    static let shared = TipStore()

    /// The tips the App Store sells here, at its own prices. Empty: no row.
    @Published private(set) var offers: [TipOffer] = []
    /// The monthly tip that runs now. For the Tip Jar's page alone.
    @Published private(set) var active: ActiveTip?
    /// TestFlight or Xcode: no money moves.
    @Published private(set) var isTest = false
    /// The last tip that came through outside `buy`: one a parent approved later.
    @Published private(set) var arrived: String?

    private var products: [String: Product] = [:]
    /// The App Store country `offers` are for, and when they came.
    @Published private(set) var country: String?
    private var answered = ContinuousClock.now
    private var loading: Task<Void, Never>?
    private var listener: Task<Void, Never>?
    private var buying = false

    #if DEBUG
    /// `-SillTips <state>`: made-up products and purchases, for harness photos; the App Store is never asked.
    let mock = TipMock.fromArguments
    #endif

    private init() {
        #if DEBUG
        if let mock { offers = mock.offers; active = mock.active; isTest = mock.isTest }
        #endif
    }

    /// Whether Settings has the Tip Jar's row.
    var offered: Bool {
        #if DEBUG
        if let mock { return TipJar.offered(in: mock.country, offers: offers) }
        #endif
        return TipJar.offered(in: country, offers: offers)
    }

    /// Whether StoreKit is asked at all: always in Release; in Debug only with `-SillTipsStore 1` (Xcode's own App Store, or
    /// the sandbox), so that no harness photo or test hangs on it.
    private var real: Bool {
        #if DEBUG
        return mock == nil && UserDefaults.standard.bool(forKey: "SillTipsStore")
        #else
        return true
        #endif
    }

    /// From launch: tips that come through later (approved by a parent, renewed, or cut off by a quit) are finished, or the
    /// App Store would hand them over again at every launch.
    func listen() {
        guard real, listener == nil else { return }
        listener = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard case .verified(let transaction) = result, TipJar.parse(transaction.productID) != nil else { continue }
                await transaction.finish()
                if transaction.revocationDate == nil { self?.arrived = transaction.productID }
                await self?.refreshActive()
            }
        }
    }

    /// Settings opened.
    func settingsOpened() {
        guard real, loading == nil else { return }
        loading = Task { [weak self] in
            await self?.load()
            self?.loading = nil
        }
    }

    private func load() async {
        // Off under Screen Time's restrictions: no row for what can't be bought.
        guard AppStore.canMakePayments else { offers = []; return }
        // The country of the Apple Account that buys, read each time: Apple says not to keep it.
        let here = await Storefront.current?.countryCode
        guard TipJar.sells(in: here) else { country = here; offers = []; products = [:]; return }
        let age = answered.duration(to: .now) / .seconds(1)
        if TipJar.holds(offers, age: age, for: country, in: here) { return }
        // None on sale, or no answer: no row, and nothing says so.
        let found = (try? await Product.products(for: TipJar.allIDs)) ?? []
        var kept: [String: Product] = [:]
        var list: [TipOffer] = []
        for product in found {
            guard let offer = Self.offer(product) else { continue }
            kept[product.id] = product
            list.append(offer)
        }
        products = kept
        offers = list
        country = here
        answered = .now
    }

    /// A product as the pages show it; nil for one that is not what its id says (a consumable, or one month renewing).
    private static func offer(_ product: Product) -> TipOffer? {
        guard let offer = TipOffer(id: product.id, price: product.price, shown: product.displayPrice,
                                   currency: product.priceFormatStyle.currencyCode) else { return nil }
        switch offer.kind {
        case .once: return product.type == .consumable ? offer : nil
        case .monthly:
            guard product.type == .autoRenewable, let period = product.subscription?.subscriptionPeriod else { return nil }
            return period.unit == .month && period.value == 1 ? offer : nil
        }
    }

    /// The Tip Jar's page opened: the monthly tip that runs, and whether this is a test version.
    func pageOpened() async {
        guard real else { return }
        await refreshActive()
        if case .verified(let app)? = try? await AppTransaction.shared { isTest = app.environment != .production }
    }

    func refreshActive() async {
        guard real else { return }
        var found: ActiveTip?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, TipJar.parse(transaction.productID)?.kind == .monthly,
                  transaction.revocationDate == nil else { continue }
            var renews = true
            if let group = transaction.subscriptionGroupID,
               let statuses = try? await Product.SubscriptionInfo.status(for: group) {
                for status in statuses {
                    if case .verified(let info) = status.renewalInfo, info.currentProductID == transaction.productID {
                        renews = info.willAutoRenew
                    }
                }
            }
            found = ActiveTip(id: transaction.productID, shown: products[transaction.productID]?.displayPrice,
                              ends: renews ? nil : transaction.expirationDate)
        }
        active = found
    }

    /// Apple's own sheet for a tip that was said yes to on "Are You Sure?" (`ConfirmedTip`, which only that yes makes): the
    /// one purchase in the app, at the price that page showed or not at all.
    func buy(_ confirmed: ConfirmedTip, with purchase: PurchaseAction) async -> TipOutcome {
        #if DEBUG
        if let mock { return await mock.buy() }
        #endif
        // One at a time, in however many windows.
        guard real, !buying else { return .cancelled }
        guard let product = products[confirmed.offer.id], Self.offer(product) == confirmed.offer else { return .changed }
        buying = true
        defer { buying = false }
        // The country may have changed since Settings opened.
        guard TipJar.sells(in: await Storefront.current?.countryCode) else { offers = []; return .failed }
        do {
            switch try await purchase(product) {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refreshActive()
                return .tipped
            case .success(.unverified): return .failed
            case .userCancelled: return .cancelled
            case .pending: return .waiting
            @unknown default: return .failed
            }
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch Product.PurchaseError.productUnavailable, StoreKitError.notAvailableInStorefront {
            // Removed from sale since Settings opened: the row goes too.
            offers = []
            return .failed
        } catch {
            return .failed
        }
    }

    /// Restore Purchases, only on a tap: iOS may ask for the Apple Account's password.
    func restore() async {
        guard real else { return }
        try? await AppStore.sync()
        await refreshActive()
    }
}

#if DEBUG
/// `-SillTips <state>`: the Tip Jar with made-up products, for harness photos and the flow by hand, without Apple. `row`: the
/// row alone; any other opens the page there. `-SillTipsMoney cad`: Canadian prices. `-SillTipsCountry DEU`: that App Store
/// country (USA). `-SillTipsEnds <TipOutcome>`: what Yes comes to.
struct TipMock {
    enum State: String, CaseIterable {
        case row, once, monthly, exact, between, above, sureonce, suremonthly, replace, buying, thanks, thanksmonthly, active, ending,
             waiting, failed, changed, cancelled, test
    }
    let state: State
    let canadian: Bool
    let country: String
    let ends: TipOutcome

    static var fromArguments: TipMock? {
        let d = UserDefaults.standard
        guard let state = d.string(forKey: "SillTips").flatMap(State.init) else { return nil }
        return TipMock(state: state, canadian: d.string(forKey: "SillTipsMoney") == "cad",
                       country: d.string(forKey: "SillTipsCountry") ?? "USA",
                       ends: d.string(forKey: "SillTipsEnds").flatMap(TipOutcome.init) ?? .tipped)
    }

    var offers: [TipOffer] {
        TipJar.Kind.allCases.flatMap { kind in
            kind.firstSet.compactMap { n in
                TipOffer(id: TipJar.id(kind, n), price: canadian ? Decimal(n) + Decimal(string: "0.99")! : Decimal(n),
                         shown: canadian ? "$\(n).99" : "$\(n).00", currency: canadian ? "CAD" : "USD")
            }
        }
    }
    private func offer(_ kind: TipJar.Kind, _ n: Int) -> TipOffer { offers.first { $0.id == TipJar.id(kind, n) }! }

    var active: ActiveTip? {
        guard [.active, .ending, .replace].contains(state) else { return nil }
        let its = offer(.monthly, 5)
        return ActiveTip(id: its.id, shown: its.shown, ends: state == .ending ? Date(timeIntervalSince1970: 1_801_051_200) : nil)
    }
    var isTest: Bool { state == .test }
    var opensPage: Bool { state != .row }
    var kind: TipJar.Kind { [.monthly, .suremonthly, .replace, .thanksmonthly, .active, .ending].contains(state) ? .monthly : .once }
    /// `-SillTipsTapped <y>`: the amount's button was 50 points tall, its top there on the screen (SurePlace).
    var tapped: ClosedRange<Double>? {
        let y = UserDefaults.standard.double(forKey: "SillTipsTapped")
        return y > 0 ? y...(y + 50) : nil
    }
    var typed: String { state == .exact ? "25" : state == .between ? "27" : state == .above ? "500" : "" }

    /// The page's step, reached the way a person does.
    var flow: TipFlow {
        var flow = TipFlow()
        let steps: [State: (TipJar.Kind, Int, TipOutcome?)] = [
            .sureonce: (.once, 25, nil), .suremonthly: (.monthly, 5, nil), .replace: (.monthly, 10, nil), .buying: (.once, 25, nil),
            .thanks: (.once, 25, .tipped), .thanksmonthly: (.monthly, 5, .tipped), .waiting: (.once, 25, .waiting),
            .failed: (.once, 25, .failed), .changed: (.once, 25, .changed), .cancelled: (.once, 25, .cancelled)]
        guard let (kind, n, outcome) = steps[state] else { return flow }
        flow.choose(offer(kind, n))
        if state == .buying || outcome != nil { _ = flow.yes(after: TipFlow.yesWaits) }
        if let outcome { flow.ended(outcome) }
        return flow
    }

    func buy() async -> TipOutcome {
        try? await Task.sleep(for: .seconds(1))
        return ends
    }
}
#endif
