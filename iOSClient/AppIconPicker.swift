import SwiftUI
import UIKit

/// Settings' App Icon group, its categories and pictures (AppIconChoice; Noah, 2026-11-18: "let's have categories that
/// you scroll through ideally"; docs/app-icons-plan.md): each category's word over a row of its icons, the categories
/// one under another, a row scrolling sideways when its icons do not fit (larger text, a narrow screen) and starting at
/// the icon shown. Each icon is its picture over its word, the community's with their credit, the one the Home Screen
/// shows marked with a ring and a check; each picture is its document as the system draws it in its Default look
/// (rendered by Icon Composer's own tool, Scripts/app-icon-previews.sh; AppIconChoice.previewImageName says why only
/// that look). A tap asks iOS for that icon (`UIApplication.setAlternateIconName`), and iOS confirms the change with
/// its own alert; nothing else changes it. The original comes first, in the first category, one tap away in any
/// session (Settings is a session's, so only while a Mac is connected; the footnote says so). In this device's part of
/// Settings, beside the version (HostSettingsPanel's `appIcon`, which gives it the group's title and footnote).
///
/// DEBUG `-SillAppIcon <choice>|<name>` (a choice's raw value: original, community, windowsill, retroBlue, …):
/// the harness's stand-in for iOS's alternate icon name (an unknown name too, as iOS could hand one back), so a
/// photo shows each mark without a change; a tap then moves the stand-in alone. `-SillAppIconFailed 1`: the
/// refusal's line, as though iOS had said no. `-SillAppIconSet <choice>`: a second after the group appears, the
/// real call a tap makes, so a photo of the harness's own simulator shows iOS's alert, and a later launch the
/// icon iOS kept; never with `-SillAppIcon`, whose stand-in it would move instead.
struct AppIconPicker: View {
    /// Every icon in one row, without the categories' words: among what a search of Settings finds.
    var oneRow = false
    /// iOS's alternate icon name (nil: the primary icon), read when the group appears and when Sill comes back to
    /// the front (a change made while Settings was open elsewhere).
    @State private var name: String? = AppIconPicker.currentName()
    /// A change iOS has not answered yet: the pictures wait for it.
    @State private var changing = false
    /// iOS did not change the icon: the orange line under the categories, until the next tap.
    @State private var failed = AppIconPicker.startsFailed
    /// The picture's side: 60 pt at the standard text size, growing with it to 96 pt (the previews' 288 pixels
    /// at 3x), so at the accessibility sizes the words grow and the pictures stay whole.
    @ScaledMetric(relativeTo: .body) private var scaledSide: CGFloat = 60
    private var side: CGFloat { min(scaledSide, 96) }
    /// A picture's column: room for most words at the footnote's size on one line ("Mac in Hand"; "Point and
    /// Touch" takes two), and never narrower than the picture and its ring.
    @ScaledMetric(relativeTo: .footnote) private var scaledColumn: CGFloat = 92
    private var column: CGFloat { max(scaledColumn, side + 20) }

    /// Whether Settings shows the group: where iOS can change this app's icon.
    static var offered: Bool {
        AppIconChoice.offered(supportsAlternateIcons: UIApplication.shared.supportsAlternateIcons)
    }

    var body: some View {
        let current = AppIconChoice.current(alternateIconName: name)
        VStack(alignment: .leading, spacing: 0) {
            if oneRow { row(AppIconChoice.allCases, current: current).padding(.vertical, 12) }
            ForEach(Array((oneRow ? [] : AppIconChoice.Category.allCases).enumerated()), id: \.element) { i, category in
                if i > 0 {
                    // The rows' own divider (HostSettingsPanel's RowDivider): a hairline from the words' inset.
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5).padding(.leading, 14).modifier(FoldMark(.line))
                }
                shelf(category, current: current)
            }
            if failed {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    Text(AppIconChoice.Copy.failed)
                }
                .font(.footnote)
                .foregroundStyle(Color.orange)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            name = Self.currentName()
        }
        #if DEBUG
        .onAppear {
            print("app icon: \(current.rawValue) shown (\(name.map { "alternate \($0)" } ?? "the primary icon")), categories "
                  + AppIconChoice.Category.allCases.map { "\($0.title) \($0.choices.count)" }.joined(separator: ", "))
        }
        .task {
            guard let word = UserDefaults.standard.string(forKey: "SillAppIconSet"), let choice = AppIconChoice(rawValue: word) else { return }
            try? await Task.sleep(for: .seconds(1))
            print("app icon: asking iOS for \(choice.rawValue), as a tap does (-SillAppIconSet)")
            choose(choice)
        }
        #endif
    }

    /// One category: its word, a header for VoiceOver's rotor, over a row of its icons that scrolls sideways when
    /// they do not fit, starting at the icon shown when it is this row's (`StartsAt`). The row runs to the group's
    /// edges, so a picture scrolled away slides under them; its first ring's edge 14 pt in, where the words start.
    private func shelf(_ category: AppIconChoice.Category, current: AppIconChoice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(category.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 14)
                .accessibilityAddTraits(.isHeader)
            row(category.choices, current: current)
        }
        .padding(.vertical, 12)
    }

    private func row(_ choices: [AppIconChoice], current: AppIconChoice) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(choices) { choice in
                    tile(choice, selected: choice == current)
                        .frame(width: column)
                }
            }
            .padding(.horizontal, max(0, 14 - (column - side - 10) / 2))
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .modifier(StartsAt(anchor: Self.startAnchor(choices, current: current)))
    }

    /// Where a row that does not fit starts: at the icon shown when it is this row's (its first at the leading edge,
    /// its last at the trailing edge, one between in proportion), else at the row's start.
    private static func startAnchor(_ choices: [AppIconChoice], current: AppIconChoice) -> UnitPoint {
        guard let i = choices.firstIndex(of: current), choices.count > 1 else { return .leading }
        return UnitPoint(x: CGFloat(i) / CGFloat(choices.count - 1), y: 0.5)
    }

    /// One icon: its picture, ringed and checked when it is Sill's icon now, over its word and credit; one
    /// VoiceOver button, selected when it is the one.
    private func tile(_ choice: AppIconChoice, selected: Bool) -> some View {
        Button { choose(choice) } label: {
            VStack(spacing: 7) {
                Image(choice.previewImageName)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: side, height: side)
                    .padding(5)
                    .overlay {
                        // The icon's own shape, a little larger: its corners are about a quarter of its side.
                        RoundedRectangle(cornerRadius: side * 0.25 + 5, style: .continuous)
                            .strokeBorder(Palette.accent, lineWidth: 2.5)
                            .opacity(selected ? 1 : 0)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(Palette.control, Palette.accent)
                                .font(.system(size: side * 0.3, weight: .semibold))
                                .background(Circle().fill(Palette.control).padding(-2.5))
                                .offset(x: 3, y: 3)
                        }
                    }
                VStack(spacing: 1) {
                    Text(choice.title)
                        .font(.footnote.weight(selected ? .semibold : .regular))
                        .foregroundStyle(Palette.text)
                    if let credit = choice.credit {
                        Text(credit)
                            .font(.caption2)
                            .foregroundStyle(Palette.muted)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(changing)
        // The button is one element already; its words replace what its picture and lines would say (the
        // picture's asset name among them).
        .accessibilityLabel(choice.spoken)
        .accessibilityHint(AppIconChoice.Copy.hint(selected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// A tap: what AppIconChoice says to ask of iOS, if anything, then iOS's own name again once it answers.
    private func choose(_ choice: AppIconChoice) {
        failed = false
        guard case .set(let target) = AppIconChoice.request(choice, from: name) else { return }
        #if DEBUG
        if AppIconNow.standIn != nil {
            AppIconNow.standIn = .some(target)
            name = target
            AppIconNow.refresh()
            print("app icon: the stand-in now \(target ?? "the primary icon") (no change asked of iOS)")
            return
        }
        #endif
        changing = true
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(target)
                #if DEBUG
                print("app icon: iOS shows \(UIApplication.shared.alternateIconName.map { "the alternate \($0)" } ?? "the primary icon") now")
                #endif
            } catch {
                failed = true
                #if DEBUG
                print("app icon: iOS did not change it to \(target ?? "the primary icon"): \(error)")
                #endif
            }
            changing = false
            name = Self.currentName()
            AppIconNow.refresh()
        }
    }

    /// iOS's alternate icon name, or the harness's stand-in for it.
    private static func currentName() -> String? { AppIconNow.alternateName() }

    /// A row's first offset, set once and in that row alone: iOS 18's initial offset, so a row that fits keeps to its
    /// leading edge and the pane around it never moves (a ScrollViewReader's scrollTo here scrolled the whole pane to
    /// the row: the harness's photos of 2026-11-29, Settings opened with Houseplant set). On iOS 17 every row starts
    /// at its start, and the icon shown may need a swipe of its row at the largest text sizes.
    private struct StartsAt: ViewModifier {
        let anchor: UnitPoint
        func body(content: Content) -> some View {
            if #available(iOS 18.0, *) {
                content.defaultScrollAnchor(anchor, for: .initialOffset)
            } else {
                content
            }
        }
    }

    #if DEBUG
    private static let startsFailed = UserDefaults.standard.bool(forKey: "SillAppIconFailed")
    #else
    private static let startsFailed = false
    #endif
}

/// This device's app icon: iOS's own word for it, and its name as the Mac hears it (`Hello.appIcon`,
/// `ClientStats.appIcon`; issue #495: Sill for Mac's menu bar icon can match it). iOS is asked on the main thread
/// (`refresh`: as the client is made, and as a choice in Settings changes the icon, the only way it changes); a hello is
/// written from the network's queue too, so the name is kept here. The name is AppIconChoice's raw value: the original's
/// for an icon this build does not ship, which iOS shows then.
enum AppIconNow {
    private static let lock = NSLock()
    private static var said = AppIconChoice.standard.rawValue

    /// The name to tell a Mac. Any thread.
    static var name: String {
        lock.lock()
        defer { lock.unlock() }
        return said
    }

    /// Asks iOS (or the harness's stand-in) again. Main thread.
    static func refresh() {
        let now = AppIconChoice.current(alternateIconName: alternateName()).rawValue
        lock.lock()
        defer { lock.unlock() }
        said = now
    }

    /// iOS's alternate icon name (nil: the primary icon), or the harness's stand-in for it. Main thread.
    static func alternateName() -> String? {
        #if DEBUG
        if let standIn { return standIn }
        #endif
        return UIApplication.shared.alternateIconName
    }

    #if DEBUG
    /// `-SillAppIcon`'s stand-in: none without it; `original` the primary icon (nil), another choice's raw value
    /// its alternate, any other word that name.
    static var standIn: String?? = {
        guard let word = UserDefaults.standard.string(forKey: "SillAppIcon") else { return nil }
        return .some(AppIconChoice(rawValue: word).map(\.alternateIconName) ?? word)
    }()
    #endif
}
