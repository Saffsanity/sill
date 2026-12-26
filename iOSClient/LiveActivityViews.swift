import AppIntents
import SwiftUI
import WidgetKit

// How Sill's Live Activity is drawn (the mockup Noah approved on 2026-12-26). In both targets: the extension shows these on the
// Lock Screen and in the island, and a Debug build of the app draws them on one page (LiveActivityGallery, `-SillLiveGallery`).
// Nothing here moves but the clock, which iOS draws.

/// The colours of a face: the microphone's orange, as iOS's own dot; the way back's in Sill's own blue.
struct LivePaint {
    let first: Color
    let second: Color
    /// Words and signs in the first colour, dark enough on white.
    let ink: Color

    init(_ face: LiveFace, stale: Bool, dark: Bool) {
        if stale {
            first = .gray; second = .gray; ink = dark ? Color(white: 0.75) : Color(white: 0.35)
        } else if face.held {
            first = Color(red: 0.608, green: 0.718, blue: 1); second = Color(red: 0.42, green: 0.9, blue: 0.77)
            ink = dark ? first : Color(red: 0.16, green: 0.32, blue: 0.75)
        } else {
            first = Color(red: 1, green: 0.68, blue: 0.24); second = Color(red: 1, green: 0.4, blue: 0.5)
            ink = dark ? Color(red: 1, green: 0.624, blue: 0.04) : Color(red: 0.7, green: 0.34, blue: 0)
        }
    }
}

/// A clock iOS runs by itself.
struct LiveClock: View {
    let range: ClosedRange<Date>
    var body: some View {
        Text(timerInterval: range, countsDown: false)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// The ring that empties while the session waits; iOS draws it. `counts`: the time left in it.
struct LiveRing: View {
    let range: ClosedRange<Date>
    let ink: Color
    var counts = false
    var sign: String?
    var body: some View {
        ProgressView(timerInterval: range, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            if counts {
                Text(timerInterval: range, countsDown: true).font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                    .multilineTextAlignment(.center).minimumScaleFactor(0.5)
            } else if let sign {
                Image(systemName: sign).font(.system(size: 10, weight: .semibold)).foregroundStyle(ink)
            }
        }
        .progressViewStyle(.circular)
        .tint(ink)
    }
}

/// The card on the Lock Screen.
struct LiveCard: View {
    let face: LiveFace
    let stale: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isActivityFullscreen) private var fills      // StandBy

    var body: some View {
        let paint = LivePaint(face, stale: stale, dark: scheme == .dark), words = face.words(stale: stale)
        VStack(spacing: 11) {
            HStack(spacing: 11) {
                tile(paint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(words.title).font(.system(size: 16.5, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.8)
                    Text(words.detail).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let clock = face.clock(stale: stale) {
                    LiveClock(range: clock)
                        .font(.system(size: 27, weight: .semibold, design: .rounded))
                        .foregroundStyle(paint.ink)
                        .frame(maxWidth: 78, alignment: .trailing)      // 59:59 whole; an hour's is smaller, so that "MacBook Pro hears you" keeps one line
                } else if let ring = face.ring(stale: stale) {
                    LiveRing(range: ring, ink: paint.ink, counts: true).frame(width: 42, height: 42)
                } else if face.held, stale || face.what == .ended {
                    Image(systemName: "arrow.clockwise").font(.system(size: 17, weight: .semibold)).foregroundStyle(paint.ink)
                        .frame(width: 40, height: 40).background(Circle().fill(paint.first.opacity(0.27))).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
            if face.stops(stale: stale) { LiveStop(ink: paint.ink, ground: paint.first) }
        }
        .padding(14)
        .background {
            if !fills {
                LinearGradient(colors: [paint.first.opacity(stale ? 0 : 0.26), paint.second.opacity(stale ? 0 : 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    private func tile(_ paint: LivePaint) -> some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(stale ? AnyShapeStyle(.quaternary) : AnyShapeStyle(LinearGradient(colors: [paint.first, paint.second], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .frame(width: 44, height: 44)
            .overlay {
                Image(systemName: MacIcon.symbol(face.kind)).font(.system(size: 20))
                    .foregroundStyle(stale ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.black))
            }
            .overlay(alignment: .bottomTrailing) {
                if !stale, !face.held {
                    Image(systemName: face.symbol(stale: false)).font(.system(size: 10, weight: .bold)).foregroundStyle(paint.ink)
                        .frame(width: 21, height: 21)
                        .background(Circle().fill(scheme == .dark ? Color(red: 0.067, green: 0.075, blue: 0.11) : .white))
                        .offset(x: 5, y: 5)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Stop Microphone, on the card and in the island when it is held.
struct LiveStop: View {
    let ink: Color
    let ground: Color
    var body: some View {
        Button(intent: StopMicrophoneIntent()) {
            Label(LiveFace.stop, systemImage: "mic.slash.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Capsule().fill(ground.opacity(0.27)))
        }
        .buttonStyle(.plain)
    }
}

/// The island's small signs. `tight`: the iPhone Duo, an iPhone on its side, two activities at once: no room for a clock.
struct LiveSign: View {
    enum Place { case leading, trailing, alone }
    let face: LiveFace
    let stale: Bool
    let place: Place
    let tight: Bool

    var body: some View {
        let paint = LivePaint(face, stale: stale, dark: true)
        Group {
            if place != .leading, let ring = face.ring(stale: stale) {
                LiveRing(range: ring, ink: paint.ink, sign: place == .alone ? face.symbol(stale: stale) : nil)
                    .frame(width: place == .alone ? 26 : 20, height: place == .alone ? 26 : 20)
            } else if place != .trailing {
                Image(systemName: face.symbol(stale: stale)).font(.system(size: 15, weight: .semibold))
            } else if !tight, let clock = face.clock(stale: stale) {
                LiveClock(range: clock).font(.system(size: 15, weight: .semibold)).frame(maxWidth: 50, alignment: .trailing)
            } else if face.held {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 13, weight: .semibold))
            } else {
                Image(systemName: MacIcon.symbol(face.kind)).font(.system(size: 13, weight: .semibold))
            }
        }
        .foregroundStyle(paint.ink)
        .accessibilityLabel(face.words(stale: stale).title)
    }
}

/// The words in the island when it is held.
struct LiveHeld: View {
    let face: LiveFace
    let stale: Bool
    var body: some View {
        let paint = LivePaint(face, stale: stale, dark: true), words = face.words(stale: stale)
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 1) {
                Text(words.title).font(.system(size: 16.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(words.detail).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 4)
            if face.stops(stale: stale) { LiveStop(ink: paint.ink, ground: paint.first) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG

/// `-SillLiveGallery light|dark`: every card and the island's signs on one page, by the views above, at an iPhone's width.
/// iOS's own ground, shape and island are imitated; the rest is what it shows.
struct LiveActivityGallery: View {
    let dark: Bool

    static var asked: LiveActivityGallery? {
        guard let look = UserDefaults.standard.string(forKey: "SillLiveGallery") else { return nil }
        return LiveActivityGallery(dark: look != "light")
    }

    /// The made-up Macs: a name, and the kind its picture comes from (MacIcon; Tests/checks/mac-kind reads `kind:` as no picture).
    private typealias MadeUp = (name: String, kind: String)
    private static let pro: MadeUp = (name: "MacBook Pro", kind: "macbookpro")
    private static let air: MadeUp = (name: "Noah’s MacBook Air Upstairs", kind: "macbookair")
    private static func face(_ what: LiveFace.What, _ mac: MadeUp = LiveActivityGallery.pro, since: Double = 761) -> LiveFace {
        LiveFace(what: what, mac: mac.name, kind: mac.kind, device: "iPhone", since: Date(timeIntervalSinceNow: what == .held ? -6 : -since),
                 until: what == .held ? Date(timeIntervalSinceNow: 24) : nil)
    }
    private var cards: [(LiveFace, Bool)] {
        LiveFace.What.allCases.map { (Self.face($0), false) }
            + [(Self.face(.hears), true), (Self.face(.hears, Self.air, since: 7300), false)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(0..<cards.count, id: \.self) { n in
                    LiveCard(face: cards[n].0, stale: cards[n].1)
                        .background(RoundedRectangle(cornerRadius: 28).fill(dark ? Color(red: 0.067, green: 0.075, blue: 0.11) : .white))
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                }
                ForEach(0..<cards.count, id: \.self) { n in
                    HStack(spacing: 14) {
                        island(cards[n], tight: false, gap: 125)
                        island(cards[n], tight: true, gap: 20)
                        LiveSign(face: cards[n].0, stale: cards[n].1, place: .alone, tight: true).frame(width: 37, height: 37).background(Circle().fill(.black))
                    }
                    .environment(\.colorScheme, .dark)
                }
                LiveHeld(face: Self.face(.hears), stale: false).padding(18)
                    .background(RoundedRectangle(cornerRadius: 40).fill(.black)).environment(\.colorScheme, .dark)
            }
            .frame(maxWidth: 371)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .background(dark ? Color(red: 0.13, green: 0.15, blue: 0.3) : Color(red: 0.86, green: 0.87, blue: 0.97))
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    private func island(_ card: (LiveFace, Bool), tight: Bool, gap: CGFloat) -> some View {
        HStack(spacing: gap) {
            LiveSign(face: card.0, stale: card.1, place: .leading, tight: tight)
            LiveSign(face: card.0, stale: card.1, place: .trailing, tight: tight)
        }
        .padding(.horizontal, 10).frame(height: 37).background(Capsule().fill(.black))
    }
}

#endif
