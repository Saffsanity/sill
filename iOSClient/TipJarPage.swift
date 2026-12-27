import StoreKit
import SwiftUI

/// The Tip Jar's page (docs/tip-jar-plan.md), a sheet over Settings from its row in About and Help, dark as the app, built
/// as ThanksPage is: the amounts, one time or monthly; "Are You Sure?" with the amount in big type, every time; then Apple's
/// own sheet, and what became of it. `TipFlow` says which step shows, TipStore what there is to show and to buy.
struct TipJarPage: View {
    @ObservedObject private var store = TipStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase
    @State private var flow = TipFlow()
    @State private var kind = TipJar.Kind.once
    /// Other Amount's field, kept while "Are You Sure?" shows.
    @State private var typed = ""
    /// The price its minus and plus landed on, until something is typed.
    @State private var picked: TipOffer?
    /// When "Are You Sure?" came up (TipFlow.yesWaits).
    @State private var sureSince = ContinuousClock.now
    @State private var restoring = false
    /// Where the amount's button was on the screen, where the lowest button of "Are You Sure?" is, and how tall its words
    /// are: what `SurePlace` puts Go Back by.
    @State private var tapped: ClosedRange<Double>?
    @State private var bottomSlot: ClosedRange<Double>?
    @State private var wordsHeight = 0.0
    /// VoiceOver goes to each step's first words.
    @AccessibilityFocusState private var headline: Bool

    /// "iPhone" or "iPad", for the words.
    let device: String

    var body: some View {
        NavigationStack {
            step
                .background(Palette.bar.ignoresSafeArea())
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // None beside "Are You Sure?", where Done could read as a yes: Yes and Go Back are that page's two ways on.
                    if !isAsking {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                    }
                }
        }
        .tint(Palette.accent)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(isBuying)
        .task {
            startAtOnce()
            await store.pageOpened()
        }
        .onChange(of: store.arrived) { _, id in if let id { flow.arrived(id) } }
        .onChange(of: flow.step) { headline = true }
    }

    private var isBuying: Bool { if case .buying = flow.step { return true } else { return false } }

    private var isAsking: Bool { if case .sure = flow.step { return true } else { return isBuying } }

    private var title: String {
        switch flow.step {
        case .amounts: return TipJar.Copy.pageTitle
        case .sure, .buying: return TipJar.Copy.sureTitle
        case .thanks: return TipJar.Copy.thanksTitle
        case .waiting: return TipJar.Copy.waitingTitle
        case .failed: return TipJar.Copy.failedTitle
        case .changed: return TipJar.Copy.changedTitle
        }
    }

    @ViewBuilder private var step: some View {
        switch flow.step {
        case .amounts(let cancelled):
            TipAmounts(store: store, kind: $kind, typed: $typed, picked: $picked, restoring: $restoring, cancelled: cancelled,
                       choose: choose)
        case .sure(let offer): sure(offer)
        case .buying(let offer): sure(offer)
        case .thanks(let offer):
            TipWords(symbol: "heart.fill", words: TipJar.Copy.thanks, detail: TipJar.Copy.thanksDetail(offer), focus: $headline)
        case .waiting: TipWords(symbol: "hourglass", words: TipJar.Copy.waiting, focus: $headline)
        case .failed:
            TipWords(symbol: "exclamationmark.triangle.fill", words: TipJar.Copy.failed, focus: $headline) { flow.goBack() }
        case .changed:
            TipWords(symbol: "exclamationmark.triangle.fill", words: TipJar.Copy.changed, focus: $headline) { flow.goBack() }
        }
    }

    private func choose(_ offer: TipOffer, _ button: CGRect?) {
        sureSince = .now
        tapped = button.map(Self.span)
        flow.choose(offer)
    }

    // MARK: - Are You Sure?

    /// The step no tip goes round. Neither button answers a hardware keyboard's Return. Yes is at the bottom; Go Back is
    /// where the amount's button was (`SurePlace`).
    private func sure(_ offer: TipOffer) -> some View {
        GeometryReader { page in
            let place = bottomSlot.map {
                SurePlace.place(tapped: tapped, wordsEnd: Double(page.frame(in: .global).minY) + wordsHeight, bottom: $0)
            }
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        sureWords(offer)
                            .onGeometryChange(for: Double.self, of: { Double($0.size.height) }) { wordsHeight = $0 }
                        if case .there(let gap)? = place { goBack.padding(.top, gap) }
                    }
                    .padding(.horizontal, 24)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                VStack(spacing: 0) {
                    if place == .overYes { goBack.padding(.bottom, 10) }
                    let under = place?.underYes
                    if let under { yesButton(offer).padding(.bottom, under) }
                    Group { if under != nil { goBack } else { yesButton(offer) } }
                        .onGeometryChange(for: ClosedRange<Double>.self, of: { Self.span($0.frame(in: .global)) }) { bottomSlot = $0 }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .background(Palette.bar)
            }
        }
        // The keyboard Other Amount had up may still be leaving: it moves no button here.
        .ignoresSafeArea(.keyboard)
    }

    private func sureWords(_ offer: TipOffer) -> some View {
        VStack(spacing: 0) {
            TipPrice(shown: offer.shown)
            Text(TipJar.Copy.sureLength(offer.kind))
                .font(.title3.weight(.medium))
                .foregroundStyle(Palette.muted)
                .padding(.bottom, 14)
            VStack(alignment: .leading, spacing: 14) {
                Text(TipJar.Copy.sure(offer))
                    .accessibilityFocused($headline)
                if offer.kind == .monthly {
                    if let active = store.active { Text(TipJar.Copy.replaces(active)) }
                    Text(TipJar.Copy.whereToCancel(device: device)).foregroundStyle(Palette.muted)
                    TipLinks()
                }
            }
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 4)
    }

    private var goBack: some View {
        TipButton(title: TipJar.Copy.goBack) { flow.goBack() }
            .disabled(isBuying)
            .opacity(isBuying ? 0.4 : 1)
    }

    private func yesButton(_ offer: TipOffer) -> some View {
        TipButton(title: TipJar.Copy.yes(offer), filled: true, busy: isBuying) { yes() }
    }

    private static func span(_ frame: CGRect) -> ClosedRange<Double> { Double(frame.minY)...Double(frame.maxY) }

    private func yes() {
        let waited = sureSince.duration(to: .now) / .seconds(1)
        guard let confirmed = flow.yes(after: waited) else { return }
        Task { flow.ended(await store.buy(confirmed, with: purchase)) }
    }

    /// One kind alone here (Apple has no monthly tips, or no one-time ones): that one. DEBUG `-SillTips`: its state.
    private func startAtOnce() {
        if let only = TipJar.kinds(store.offers).first, TipJar.kinds(store.offers).count == 1 { kind = only }
        #if DEBUG
        if let mock = store.mock { kind = mock.kind; typed = mock.typed; tapped = mock.tapped; flow = mock.flow }
        #endif
    }
}

// MARK: - The amounts

private struct TipAmounts: View {
    @ObservedObject var store: TipStore
    @Binding var kind: TipJar.Kind
    @Binding var typed: String
    @Binding var picked: TipOffer?
    @Binding var restoring: Bool
    let cancelled: Bool
    /// The amount, and where its button is (nil for Return).
    let choose: (TipOffer, CGRect?) -> Void

    @State private var managing = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var choices: [TipOffer] { TipJar.choices(kind, store.offers, active: store.active) }

    var body: some View {
        List {
            Section {
                if cancelled { Text(TipJar.Copy.cancelled).foregroundStyle(Palette.text) }
                Text(TipJar.Copy.intro).foregroundStyle(Palette.text)
                if store.isTest { Text(TipJar.Copy.test).foregroundStyle(Palette.muted) }
            }
            if let active = store.active { activeTip(active) }
            if !store.offered { Section { Text(TipJar.Copy.noneNow).foregroundStyle(Palette.text) } } else { tips }
            Section {
                if !TipJar.choices(.monthly, store.offers).isEmpty {
                    Button(TipJar.Copy.restore) {
                        restoring = true
                        Task { await store.restore(); restoring = false }
                    }
                    .disabled(restoring)
                }
                Link(TipJar.Copy.refund, destination: SillLinks.appleRefund)
                TipLinks()
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .manageSubscriptionsSheet(isPresented: $managing)
        .onChange(of: managing) { _, shown in if !shown { Task { await store.refreshActive() } } }
        .onChange(of: kind) { typed = ""; picked = nil }
    }

    /// One Time | Monthly, the buttons and Other Amount.
    @ViewBuilder private var tips: some View {
        Section {
            if TipJar.kinds(store.offers).count > 1 {
                Picker(TipJar.Copy.pageTitle, selection: $kind) {
                    ForEach(TipJar.Kind.allCases, id: \.self) { Text(TipJar.Copy.tab($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .bareRow()
            }
            prices(TipJar.buttons(kind, store.offers, active: store.active), across: 3) { $0.shown }
        } footer: {
            if let note = TipJar.Copy.amountsFootnote(kind) { Text(note) }
        }
        if TipJar.hasOther(kind, store.offers) { other }
    }

    /// The monthly tip that runs: thanks, and Apple's own sheet to change or cancel it.
    private func activeTip(_ active: ActiveTip) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(TipJar.Copy.active(active)).foregroundStyle(Palette.text)
                if let day = active.ends {
                    Text(TipJar.Copy.ends(on: day.formatted(date: .long, time: .omitted)))
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                }
            }
            Button(TipJar.Copy.manage) { managing = true }
        }
    }

    /// `across` to a line, one fewer at the accessibility sizes.
    private func prices(_ offers: [TipOffer], across: Int, title: @escaping (TipOffer) -> String) -> some View {
        let columns = max(1, typeSize.isAccessibilitySize ? across - 1 : across)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(offers) { offer in
                TipButton(title: title(offer), tappedAt: { choose(offer, $0) })
                    .accessibilityLabel(TipJar.Copy.amountLabel(offer))
            }
        }
        .bareRow()
    }

    /// Other Amount: a whole number, minus and plus through the prices there are, and under it the price it found, or the
    /// two closest. Each is a button to "Are You Sure?"; nothing is rounded.
    private var other: some View {
        let match = picked.map { TipJar.Match.exact($0) } ?? TipJar.match(typed, choices)
        let field = Binding(get: { typed }, set: { new in
            if new != typed { typed = new; picked = nil }
        })
        return Section {
            HStack(spacing: 10) {
                TextField(TipJar.Copy.other, text: field)
                    .keyboardType(.numberPad)
                    .onSubmit { if case .exact(let offer) = match { choose(offer, nil) } }
                if let currency = choices.first?.currency {
                    Text(currency).foregroundStyle(Palette.muted)
                }
                Stepper(TipJar.Copy.other, onIncrement: { step(up: true) }, onDecrement: { step(up: false) })
                    .labelsHidden()
            }
            if let words = TipJar.Copy.found(match) {
                Text(words).foregroundStyle(Palette.text)
            }
            if !match.offers.isEmpty {
                prices(match.offers, across: match.offers.count) { TipJar.Copy.tipButton($0) }
            }
        }
    }

    private func step(up: Bool) {
        guard let next = TipJar.step(typed, picked: picked, up: up, choices) else { return }
        typed = TipJar.typed(for: next)
        picked = next
    }
}

// MARK: - The parts

/// The amount in the largest type on the page.
private struct TipPrice: View {
    let shown: String
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 60
    var body: some View {
        Text(shown)
            .font(.system(size: min(size, 96), weight: .bold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(Palette.accent)
            .accessibilityAddTraits(.isHeader)
    }
}

/// What became of a tip.
private struct TipWords: View {
    let symbol: String
    let words: String
    var detail: String?
    var focus: AccessibilityFocusState<Bool>.Binding
    var back: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 44))
                    .foregroundStyle(back == nil ? Palette.accent : .orange)
                    .accessibilityHidden(true)
                Text(words)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.text)
                    .accessibilityFocused(focus)
                if let detail { Text(detail).foregroundStyle(Palette.muted) }
                if let back { TipButton(title: TipJar.Copy.goBack, action: back).padding(.top, 8) }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
            .padding(.vertical, 36)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct TipButton: View {
    let title: String
    var filled = false
    var busy = false
    var action: () -> Void = {}
    /// Instead of `action`, with the button's place on the screen.
    var tappedAt: ((CGRect) -> Void)?
    /// A box, so that scrolling draws nothing again.
    @State private var place = Place()
    private final class Place { var frame = CGRect.zero }

    var body: some View {
        Button { if let tappedAt { tappedAt(place.frame) } else { action() } } label: {
            ZStack {
                Text(title)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(Palette.bar) }
            }
            .foregroundStyle(filled ? Palette.bar : Palette.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 50)
            // The cards' own colour, as the list beside it draws them.
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(filled ? Palette.accent : Color(uiColor: .secondarySystemGroupedBackground)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { [place] in place.frame = $0 }
        .hoverEffect(.highlight)
        .disabled(busy)
        .accessibilityLabel(busy ? TipJar.Copy.buying : title)
    }
}

/// What a page that sells a subscription must link to.
private struct TipLinks: View {
    var body: some View {
        Link(TipJar.Copy.privacy, destination: SillLinks.privacy)
        Link(TipJar.Copy.terms, destination: SillLinks.terms)
    }
}

private extension View {
    /// A list row without its card, for what draws its own.
    func bareRow() -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
            .listRowSeparator(.hidden)
    }
}
