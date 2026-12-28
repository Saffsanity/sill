import StreamProtocol
import SwiftUI

/// The key row of one's own on the stream screen (KeyRowLayout; Noah, 2026-12-27): each key 45 by 45 points or 1½ or two of
/// them wide, whole pages of them as the row has always moved, and the pinned ones standing still at one end, a thin line
/// before them while there is more than one page. The keys the row has had are the very same caps here (`key`), Mic, Sound's
/// menu, a held esc and a locked cmd among them; the new ones are drawn as those with a word are. On an iPad's small window the
/// pages have two lines and the pinned keys end the second. It is laid out when the layout, the width or what the Mac takes
/// changes, and at no other time.
extension KeyRow {
    var here: KeyRowKey.Here {
        KeyRowKey.Here(toggles: Set(share.shown), halves: slot == .halves, macDoes: KeyRowMac.does(mac.offered))
    }
    /// 45 points, in the row's own room (44 on a phone, 48 in the halves): half a point into the air on each side of a
    /// phone's row, and nothing else on the screen moves.
    private var ownHeight: CGFloat { metrics.capHeight >= 44 ? KeyRowLayout.key : metrics.capHeight }

    func ownRow(_ layout: KeyRowLayout) -> some View {
        GeometryReader { geo in
            let here = here, fit = layout.fit(width: geo.size.width, lines: metrics.splitKeys ? 2 : 1, hidden: here.hides)
            OwnKeyRow(fit: fit, side: layout.side, height: ownHeight, block: metrics.keyBlockHeight,
                      under: metrics.underKeys ?? metrics.rowGap) { item, gap in ownItem(item, gap: gap) }
                // Its page is this layout's own: the keys Sill's row remembers a page by are not in it.
                .environment(\.keyRowPlace, nil)
        }
        .frame(height: metrics.keyBlockHeight)
        // Its toggles are asked how they stand as they come: once for each list that brings them, never by a clock.
        .onChange(of: KeyRowMac.toggles(layout.all, here: here), initial: true) { _, now in now.forEach { mac.look($0) } }
    }

    /// One key, or the four arrows `gap` apart.
    @ViewBuilder private func ownItem(_ item: KeyRowLayout.Item, gap: CGFloat) -> some View {
        let width = KeyRowLayout.points(item.width)
        if item.entry.key == KeyRowLayout.Entry.arrows {
            HStack(spacing: gap) {
                ForEach(0..<4) { key(Self.key(.arrow($0))).frame(width: width, height: ownHeight) }
            }
        } else {
            ownKey(item.entry.id).frame(width: width, height: ownHeight)
        }
    }

    @ViewBuilder func ownKey(_ id: Int) -> some View {
        if let entry = own?.all.first(where: { $0.id == id }), let one = KeyRowKeys.byID[entry.key] {
            switch one.act {
            case .today(.spotlight):
                // Its panel is a window of its own, in the picture only while the Desktop is: elsewhere it waits, grey.
                key(.spotlight)
                    .opacity(showSpotlight ? 1 : TextScaleControl.unavailableOpacity)
                    .disabled(!showSpotlight)
                    .accessibilityHint(showSpotlight ? "" : KeyRowCopy.spotlightWaits)
            case .today(let cap): key(Self.key(cap))
            case .key(let usage):
                cap(open: false, label: one.spoken, largeContent: one.title(entry.own), held: capsHold ? { touch(usage, down: $0) } : nil,
                    action: { activate(usage) }) { KeyRowFace(key: one, own: entry.own) }
            case .switchApp:
                cap(open: switching.held, label: one.spoken, largeContent: one.name, lit: switching.held,
                    held: capsHold ? { switchTouch(down: $0) } : nil, action: switchActivated) { KeyRowFace(key: one, own: entry.own, lit: switching.held) }
            case .savePicture:
                cap(open: saveWord != nil, label: one.spoken, largeContent: one.name, action: savePictureNow) {
                    KeyRowFace(key: one, own: saveWord.map { KeyRowLayout.Own(name: $0) }, lit: saveWord != nil)
                }
            case .copyText:
                cap(open: copyingText, label: one.spoken, largeContent: one.name, lit: copyingText, action: { if pictureNow != nil { copyingText = true } }) {
                    KeyRowFace(key: one, lit: copyingText)
                }
                .sheet(isPresented: $copyingText) { if let pictureNow { KeyRowCopyText(pictureNow: pictureNow) } }
            case .mac where !one.waitsForSetUp(entry.own): macCap(entry, one)
            default:
                cap(open: false, label: entry.own == nil ? one.spoken : one.title(entry.own), largeContent: one.title(entry.own),
                    action: { pressOwn(one, entry.own) }) { KeyRowFace(key: one, own: entry.own) }
                    .opacity(one.waitsForSetUp(entry.own) ? TextScaleControl.unavailableOpacity : 1)
                    .disabled(one.waitsForSetUp(entry.own))
                    .accessibilityHint(one.waitsForSetUp(entry.own) ? KeyRowCopy.waitsForSetUp : "")
            }
        }
    }

    /// A tap on a key that sends something of its own (KeyRowKeys.press); what was latched is spent with it.
    private func pressOwn(_ one: KeyRowKey, _ own: KeyRowLayout.Own?) {
        switch one.act {
        case .chords(let first, let with, let then, let and):
            KeyChord.press(first, with: with).forEach(send)
            after(KeyRowKeys.secondStep) { KeyChord.combination(then, with: and).forEach(send) }
        case .finder(let usage, let modifiers):
            guard let launch else { return }
            launch(KeyRowKeys.finder)
            after(KeyRowKeys.finderStep) { KeyChord.combination(usage, with: modifiers).forEach(send) }
        default:
            let events = KeyRowKeys.press(one, own: own, latched: latched, locked: locked,
                                          today: Date.now.formatted(date: .long, time: .omitted)) ?? []
            note("\(one.id)'s action", events)
            events.forEach(send)
        }
        spendLatch()
    }

    /// Save to Photos: its word says how it went, for a moment.
    private func savePictureNow() {
        guard saveWord == nil, let savePicture else { return }
        saveWord = KeyRowCopy.saving
        savePicture { end in
            let (word, spoken): (String, String)
            switch end {
            case .saved: (word, spoken) = (KeyRowCopy.saved, KeyRowCopy.savedSpoken)
            case .refused: (word, spoken) = (KeyRowCopy.noAccess, KeyRowCopy.noAccessSpoken)
            case .failed: (word, spoken) = (KeyRowCopy.notSaved, KeyRowCopy.notSavedSpoken)
            }
            saveWord = word
            UINotificationFeedbackGenerator().notificationOccurred(end == .saved ? .success : .error)
            AccessibilityNotification.Announcement(spoken).post()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { saveWord = nil }
        }
    }

    private func after(_ seconds: Double, _ step: @escaping () -> Void) {
        secondStep?.cancel()
        secondStep = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { step() }
        }
    }

    private func switchTouch(down: Bool) {
        switchTimer?.cancel()
        switchTimer = nil
        guard down else {
            switching.ended(at: ProcessInfo.processInfo.systemUptime).forEach(send)
            return
        }
        switchTimer = Task { @MainActor in
            try? await Task.sleep(for: .seconds(AppSwitchHold.holdSeconds))
            guard !Task.isCancelled else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            switching.holdElapsed().forEach(send)
        }
    }

    /// A tap. A Mac that does it itself (MacKey.switchApp) also shows the app's window to a device that watches one window.
    private func switchActivated() {
        let events = switching.activated(at: ProcessInfo.processInfo.systemUptime)
        if events == AppSwitchHold.tap, mac.offers(.switchApp) { ask(.switchApp, with: nil, for: nil) } else { events.forEach(send) }
        spendLatch()
    }

    // MARK: The keys the Mac does itself (KeyRowMac, kind 67)

    /// Lit while its toggle is on, pressed until the Mac has answered, and a check mark for a moment once it did it.
    @ViewBuilder private func macCap(_ entry: KeyRowLayout.Entry, _ one: KeyRowKey) -> some View {
        if let key = KeyRowMac.key(one) {
            let on = key.isToggle && mac.on[key] == true, did = macDid.contains(entry.id)
            cap(open: on || did || macAsked.contains(entry.id), label: entry.own == nil ? one.spoken : one.title(entry.own), largeContent: one.title(entry.own),
                held: key == .sleep ? { sleepTouch(entry.id, down: $0) } : nil,
                action: { if key == .sleep { sleepActivated(entry.id) } else { pressMac(key, entry) } }) {
                KeyRowFace(key: one, own: entry.own, lit: on || did, did: did)
            }
            .accessibilityAddTraits(key.isToggle ? .isToggle : [])
            .accessibilityValue(key.isToggle ? (on ? KeyRowCopy.on : KeyRowCopy.off) : "")
            .accessibilityActions { if key == .sleep { Button(KeyRowCopy.sleepNow) { pressMac(key, entry) } } }
        }
    }

    private func pressMac(_ key: MacKey, _ entry: KeyRowLayout.Entry) {
        guard !macAsked.contains(entry.id) else { return }
        if key == .open, let app = entry.own?.app {
            launch?(app)        // as the Apps list does it, on every Mac
            macWorked(entry.id)
        } else { ask(key, with: entry.own?.with, for: entry.id) }
        spendLatch()
    }

    private func ask(_ key: MacKey, with: String?, for id: Int?) {
        if let id { macAsked.insert(id) }
        mac.press(key, with: with) { answer in
            if let id { macAsked.remove(id) }
            let notice = KeyRowMac.notice(key, answer), worked = answer?.done == true
            if let notice { tell(notice) }
            if worked, let id { macWorked(id, says: notice == nil) } else if notice?.bad == true { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        }
    }

    private func macWorked(_ id: Int, says: Bool = true) {
        macDid.insert(id)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if says { AccessibilityNotification.Announcement(KeyRowCopy.macDid).post() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { macDid.remove(id) }
    }

    /// Sleep is held for a second, so no tap on the way to another key puts the Mac to sleep.
    private func sleepTouch(_ id: Int, down: Bool) {
        sleepTimer?.cancel()
        sleepTimer = nil
        guard down else { sleepHold.touchUp([], at: ProcessInfo.processInfo.systemUptime); return }
        let touch = sleepHold.touchDown([])
        sleepTimer = Task { @MainActor in
            try? await Task.sleep(for: .seconds(KeyRowMac.holdSeconds))
            guard !Task.isCancelled, sleepHold.holdElapsed([], touch: touch), let entry = own?.all.first(where: { $0.id == id }) else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            pressMac(.sleep, entry)
        }
    }

    /// The end of that hold, which has asked; a tap says how it is done; with VoiceOver or Switch Control it is the press.
    private func sleepActivated(_ id: Int) {
        guard sleepHold.activated([], at: ProcessInfo.processInfo.systemUptime) else { return }
        guard UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning, let entry = own?.all.first(where: { $0.id == id }) else {
            return tell(KeyRowMac.holdSleep)
        }
        pressMac(.sleep, entry)
    }

    /// The row gone, or another: ⌘ comes up if Switch App has it down, and no second step follows.
    func stopOwn() {
        switchTimer?.cancel()
        switchTimer = nil
        secondStep?.cancel()
        secondStep = nil
        sleepTimer?.cancel()
        sleepTimer = nil
        sleepHold = ModifierHold()
        switching.ended(at: ProcessInfo.processInfo.systemUptime).forEach(send)
    }
}

/// A key's face, on the row and in the editor: letters, or a symbol, with its word under it as Mic has.
struct KeyRowFace: View {
    let key: KeyRowKey
    var own: KeyRowLayout.Own? = nil
    var lit = false
    /// The Mac just did it: a check mark in place of its symbol.
    var did = false

    var body: some View {
        switch key.face {
        case .text(let text, let size):
            Text(text)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(lit ? Palette.accent : Palette.text)
        case .symbol(let symbol, let size, _):
            let word = key.word(own)
            ZStack {
                Image(systemName: did ? "checkmark" : key.id == "spot" ? Spotlight.symbol : symbol)
                    .font(.system(size: size, weight: .medium))
                    .foregroundStyle(lit ? Palette.accent : Palette.text)
                    .offset(y: word == nil ? 0 : -6.5)
                if let word {
                    Text(word)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(lit ? Palette.accent : Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(PhoneKeyRow.wordShrink)
                        .padding(.horizontal, PhoneKeyRow.wordAir)
                        .offset(y: 12)
                }
            }
        }
    }
}

/// `fit` drawn: its pages in the row's own sliding line (SlidingKeys), or standing still where there is one, and what is pinned
/// beside them. `item` draws a key, with the gap of the line it is in.
private struct OwnKeyRow<Item: View>: View {
    let fit: KeyRowLayout.Fit
    let side: KeyRowLayout.Side
    let height: CGFloat
    let block: CGFloat
    let under: CGFloat
    @ViewBuilder let item: (KeyRowLayout.Item, CGFloat) -> Item

    @Environment(\.layoutDirection) private var layoutDirection
    @AccessibilityFocusState private var focus: Int?

    private var two: Bool { fit.caps.count == 2 }
    /// The pinned keys lead: on the left, or on the right where the screen runs right to left.
    private var pinsLead: Bool { (side == .left) != (layoutDirection == .rightToLeft) }
    private var pinned: CGFloat { fit.pinnedPoints }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if two {
                // The pages behind, and the pinned keys on their own ground at the end of the second line.
                sliding(width: fit.width)
                if !fit.kept.isEmpty {
                    pins
                        .background(Color.black)
                        .offset(x: pinsLead ? 0 : fit.width - pinned, y: lineStep)
                }
            } else {
                HStack(spacing: 0) {
                    if pinsLead { pins }
                    sliding(width: fit.width - pinned)
                    if !pinsLead { pins }
                }
            }
        }
        .frame(width: fit.width, height: block, alignment: two ? .topLeading : .leading)
    }

    private var lineStep: CGFloat { height + KeyRowLayout.lineGap }
    private var tall: CGFloat { two ? height + lineStep : height }

    /// The pinned keys, the line's gap on the side of the pages, and a thin line in it while there is more than one page.
    @ViewBuilder private var pins: some View {
        if !fit.kept.isEmpty {
            HStack(spacing: 0) {
                if !pinsLead { edge }
                HStack(spacing: fit.gap) {
                    ForEach(pinsLead ? fit.kept.reversed() : fit.kept, id: \.entry.id) { item($0, fit.gap) }
                }
                if pinsLead { edge }
            }
            .frame(width: pinned, height: height)
        }
    }

    private var edge: some View {
        Color.clear.frame(width: fit.gap, height: height).overlay {
            if fit.pages.count > 1 {
                Capsule().fill(Palette.muted.opacity(0.35)).frame(width: 1.5, height: height - 12).accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func sliding(width: CGFloat) -> some View {
        if fit.pages.count > 1 {
            // The page's gap to the next is the row's, wide enough that no key of the next shows.
            let apart = max(fit.gap, 14), step = width + apart, firsts = fit.firsts.map(\.id)
            SlidingKeys(rests: fit.pages.indices.map { CGFloat($0) * step }, firsts: firsts.map(PhoneKeyRow.Cap.own),
                        content: CGFloat(fit.pages.count) * step - apart, rowWidth: width, height: tall, under: under,
                        dotsShift: two ? 0 : (pinsLead ? -pinned : pinned) / 2, start: Self.start(fit.pages.count),
                        holds: { cap in if case .own(let id) = cap { return fit.page(of: id) ?? 0 } else { return 0 } }) { page, turn in
                HStack(spacing: apart) {
                    ForEach(fit.pages.indices, id: \.self) { i in
                        lines(i, width: width)
                            .accessibilityActions {
                                if i > 0 { Button(KeyRowCopy.previousPage) { turn(i - 1); focus = firsts[i - 1] } }
                                if i + 1 < fit.pages.count { Button(KeyRowCopy.nextPage) { turn(i + 1); focus = firsts[i + 1] } }
                            }
                            .id(PhoneKeyRow.Cap.own(firsts[i]))
                    }
                }
            }
            .frame(width: width)
        } else {
            lines(0, width: width)
        }
    }

    private func lines(_ page: Int, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: KeyRowLayout.lineGap) {
            ForEach(fit.pages[page].lines.indices, id: \.self) { i in
                let gap = fit.spread(page: page, line: i), last = i == fit.pages[page].lines.count - 1
                HStack(spacing: gap) {
                    ForEach(fit.pages[page].lines[i], id: \.entry.id) { one in
                        item(one, gap).accessibilityFocused($focus, equals: one.entry.id)
                    }
                }
                .padding(.leading, two && last && pinsLead ? pinned : 0)
                .frame(width: width, height: height, alignment: .leading)
            }
        }
        .frame(width: width, height: tall)
    }

    private static func start(_ pages: Int) -> Int? {
        #if DEBUG
        // `-SillKeyScroll end|<page, from 1>`, as Sill's own row has it.
        let word = UserDefaults.standard.string(forKey: "SillKeyScroll")
        return word == "end" ? pages - 1 : word.flatMap(Int.init).map { min(max(1, $0), pages) - 1 }
        #else
        return nil
        #endif
    }
}

#if DEBUG
extension KeyRow {
    /// `-SillKeyRowPreset <preset>[,left][,wide]`: this row as that preset, never saved, for a harness photo: the pinned keys
    /// on the left; two Wide pinned keys more.
    func showPreset() {
        let words = (UserDefaults.standard.string(forKey: "SillKeyRowPreset") ?? "").split(separator: ",").map(String.init)
        guard let id = words.first, let preset = KeyRowPreset.all.first(where: { $0.id == id }), kept.layouts[slot] == nil else { return }
        let sides = (UserDefaults.standard.string(forKey: "SillLayout") ?? "").split(separator: "x").compactMap { Double($0) }
        let screen = sides.count == 2 ? sides.min()! : Double(min(UIScreen.main.bounds.width, UIScreen.main.bounds.height))
        let across = KeyRowLayout.across(KeyRowLayout.rowWidth(screen: metrics.splitKeys ? 744 : screen))
        var made = preset.layout(across: across, here: here).pinning(on: words.contains("left") ? .left : .right)
        if words.contains("wide") {
            for key in ["undo", "cmd"] {
                made = made.adding(.init(id: 0, key: key, width: .wide), to: .pins, at: 0, limit: KeyRowLayout.pinLimit(across: across)) ?? made
            }
        }
        kept.show(made, for: slot)
    }
}
#endif
