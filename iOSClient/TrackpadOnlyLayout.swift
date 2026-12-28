import Foundation
import CoreGraphics

// Pure layout engine for iPhone Duo Trackpad Only mode (Phase 3).
//
// Foundation and CoreGraphics only — compiled alongside iOSClient/DuoPosture.swift by
// Tests/checks/trackpad-only-duo without UIKit or SwiftUI.
//
// In the laptop pose (horizontal fold across an upright inner display) the header, the widget deck and
// the optional modifier key row are above the `.division` fold band, the 64 pt taskbar is centred in the
// crease and reaches past both its edges, and the trackpad is below them. Opening or closing the software
// keyboard on the lower half therefore never moves or covers what is above it (#663).
//
// `size` is what the screen's GeometryReader reports: it starts under the top safe area, ends at the camera's
// column on the Duo's cover, and runs on to the screen's bottom edge. So the bottom inset is the only one
// taken off here; the top one and the column were counted twice until the review of this branch.

struct TrackpadOnlyLayout: Equatable {
    enum Arrangement: String, Equatable {
        case laptop
        case book
        case flat
        case cover
    }

    // MARK: - Layout constants

    static let minimumLaptopHalfHeight: CGFloat = 160
    static let laptopHeaderHeight: CGFloat = 48
    static let standardHeaderHeight: CGFloat = 44
    static let hingeTaskbarHeight: CGFloat = 64
    /// Laptop widget deck: a fixed 5-wide × 3-high grid of equal cells, which divide the deck
    /// (LaptopWidgetGrid); spacing is between them.
    static let laptopDeckColumns = 5
    static let laptopDeckRows = 3
    static let laptopDeckSpacing: CGFloat = 8
    static let creaseBottomClearance: CGFloat = 8
    static let bookBandClearance: CGFloat = 8
    static let keyRowHeight: CGFloat = 48
    static let compactKeyRowHeight: CGFloat = 44
    static let hintHeight: CGFloat = 32
    static let keyboardGap: CGFloat = 6
    /// Under the top of the reader: clear of the inner display's rounded corners, where the status bar is hidden.
    static let topMargin: CGFloat = 20
    static let coverTopMargin: CGFloat = 8

    // MARK: - Computed layout properties

    let arrangement: Arrangement
    let size: CGSize
    let foldBand: CGRect?

    /// Top bar (Mac status, Show Picture, Settings). In `.book`, this is the leading-page bar
    /// (clear of the vertical fold band) paired with `trailingHeader`.
    let header: CGRect
    /// Leading-page header bar in `.book` pose; `nil` in other arrangements.
    let leadingHeader: CGRect?
    /// Trailing-page header bar in `.book` pose; `nil` in other arrangements.
    let trailingHeader: CGRect?

    /// Extensible Shortcut & Control Deck in `.laptop` pose; `nil` in other arrangements.
    let shortcutDeck: CGRect?
    /// 64 pt quick-switcher taskbar centered in the crease (extending past both edges of the 40 pt fold
    /// band for comfortable reach) in `.laptop` pose; `nil` in other arrangements.
    let hingeTaskbar: CGRect?
    /// Optional modifier/key row. In `.laptop`, placed in the upper half between `shortcutDeck`
    /// and `hingeTaskbar` so the lower-half software keyboard never occludes it.
    let keyRow: CGRect?
    /// Primary haptic trackpad well.
    let trackpad: CGRect
    /// Floating status/gesture hint pill, kept clear of any fold band via `DuoPosture.offTheFold`.
    let hintFrame: CGRect

    /// Conservative bezel inset for `TrackpadPalmGuard`, tuned per posture.
    var edgeInset: CGFloat {
        switch arrangement {
        case .flat, .book: return 14
        case .laptop: return 10
        case .cover: return 8
        }
    }

    // MARK: - Init

    init(
        size: CGSize,
        safeBottom: CGFloat = 0,
        fold: FoldInfo = .inferred,
        keyboardTop: CGFloat? = nil,
        keyRowVisible: Bool = false
    ) {
        let clampedSize = CGSize(width: max(0, size.width), height: max(0, size.height))
        self.size = clampedSize

        let arrangement = Self.resolveArrangement(size: clampedSize, fold: fold)
        self.arrangement = arrangement

        switch arrangement {
        case .laptop:
            let band = fold.horizontalBand!
            self.foldBand = band

            // Generous corner-safe insets for the Duo's rounded inner display corners (status bar is hidden).
            let sidePad: CGFloat = 24
            let gap: CGFloat = 10
            let contentWidth = max(0, clampedSize.width - 2 * sidePad)
            let topY = Self.topMargin

            // The taskbar sits in the crease, centred on band.midY.
            let taskbarY = (band.midY - Self.hingeTaskbarHeight / 2).rounded()
            let taskbarRect = CGRect(
                x: sidePad,
                y: taskbarY,
                width: contentWidth,
                height: Self.hingeTaskbarHeight
            )
            let upperLimit = max(topY, taskbarRect.minY - gap)

            let headerRect = CGRect(
                x: sidePad,
                y: topY,
                width: contentWidth,
                height: min(Self.laptopHeaderHeight, max(0, upperLimit - topY))
            )

            let keyRowRect: CGRect?
            let deckBottom: CGFloat
            if keyRowVisible {
                let krBottom = max(headerRect.maxY, upperLimit)
                let krHeight = min(Self.keyRowHeight, max(0, krBottom - (headerRect.maxY + gap)))
                if krHeight > 0 {
                    let krRect = CGRect(
                        x: sidePad,
                        y: krBottom - krHeight,
                        width: contentWidth,
                        height: krHeight
                    )
                    keyRowRect = krRect
                    deckBottom = krRect.minY - gap
                } else {
                    keyRowRect = nil
                    deckBottom = upperLimit
                }
            } else {
                keyRowRect = nil
                deckBottom = upperLimit
            }

            let deckTop = headerRect.maxY + gap
            let deckHeight = max(0, deckBottom - deckTop)
            let deckRect: CGRect? = deckHeight > 0
                ? CGRect(x: sidePad, y: deckTop, width: contentWidth, height: deckHeight)
                : nil

            let trackpadTop = max(ceil(band.maxY), taskbarRect.maxY) + Self.creaseBottomClearance
            let trackpadBottom = max(trackpadTop, clampedSize.height - max(safeBottom, 16))
            let trackpadRect = CGRect(
                x: sidePad,
                y: trackpadTop,
                width: contentWidth,
                height: max(0, trackpadBottom - trackpadTop)
            )

            self.header = headerRect
            self.leadingHeader = nil
            self.trailingHeader = nil
            self.shortcutDeck = deckRect
            self.hingeTaskbar = taskbarRect
            self.keyRow = keyRowRect
            self.trackpad = trackpadRect
            self.hintFrame = Self.centeredHint(in: trackpadRect, screenWidth: clampedSize.width, margin: sidePad, fold: fold)

        case .book:
            let band = fold.verticalBand!
            self.foldBand = band

            let sidePad: CGFloat = 24
            let gap: CGFloat = 10
            let topY = Self.topMargin

            let leadingRight = max(sidePad, floor(band.minX) - Self.bookBandClearance)
            let leadingRect = CGRect(
                x: sidePad,
                y: topY,
                width: max(0, leadingRight - sidePad),
                height: Self.standardHeaderHeight
            )

            let trailingLeft = min(clampedSize.width - sidePad, ceil(band.maxX) + Self.bookBandClearance)
            let trailingRect = CGRect(
                x: trailingLeft,
                y: topY,
                width: max(0, clampedSize.width - sidePad - trailingLeft),
                height: Self.standardHeaderHeight
            )

            let bottomSafe = clampedSize.height - max(safeBottom, 12)
            let usableBottom: CGFloat
            if let kbTop = keyboardTop, kbTop < bottomSafe {
                usableBottom = max(leadingRect.maxY + gap, kbTop - Self.keyboardGap)
            } else {
                usableBottom = bottomSafe
            }

            let keyRowRect: CGRect?
            let trackpadBottom: CGFloat
            if keyRowVisible {
                // Place the compact key row cleanly on the wider page (leading on tie) so it never
                // crosses the vertical fold band.
                let useLeading = leadingRect.width >= trailingRect.width
                let krX = useLeading ? leadingRect.minX : trailingRect.minX
                let krW = useLeading ? leadingRect.width : trailingRect.width
                let krY = max(leadingRect.maxY + gap, usableBottom - Self.keyRowHeight)
                let krH = max(0, usableBottom - krY)
                if krW > 0, krH > 0 {
                    let rect = CGRect(x: krX, y: krY, width: krW, height: krH)
                    keyRowRect = rect
                    trackpadBottom = max(leadingRect.maxY + gap, rect.minY - gap)
                } else {
                    keyRowRect = nil
                    trackpadBottom = usableBottom
                }
            } else {
                keyRowRect = nil
                trackpadBottom = usableBottom
            }

            let trackpadTop = leadingRect.maxY + gap
            let trackpadRect = CGRect(
                x: sidePad,
                y: trackpadTop,
                width: max(0, clampedSize.width - 2 * sidePad),
                height: max(0, trackpadBottom - trackpadTop)
            )

            self.header = leadingRect
            self.leadingHeader = leadingRect
            self.trailingHeader = trailingRect
            self.shortcutDeck = nil
            self.hingeTaskbar = nil
            self.keyRow = keyRowRect
            self.trackpad = trackpadRect
            self.hintFrame = Self.centeredHint(in: trackpadRect, screenWidth: clampedSize.width, margin: sidePad, fold: fold)

        case .cover:
            self.foldBand = nil

            let sidePad: CGFloat = 10
            let gap: CGFloat = 8
            let topY = Self.coverTopMargin
            let fullWidth = max(0, clampedSize.width - 2 * sidePad)

            let headerRect = CGRect(
                x: sidePad,
                y: topY,
                width: fullWidth,
                height: Self.standardHeaderHeight
            )

            let bottomSafe = clampedSize.height - max(safeBottom, 10)
            let usableBottom: CGFloat
            if let kbTop = keyboardTop, kbTop < bottomSafe {
                usableBottom = max(headerRect.maxY + gap, kbTop - Self.keyboardGap)
            } else {
                usableBottom = bottomSafe
            }

            let keyRowRect: CGRect?
            let trackpadBottom: CGFloat
            if keyRowVisible {
                let krY = max(headerRect.maxY + gap, usableBottom - Self.compactKeyRowHeight)
                let krH = max(0, usableBottom - krY)
                if krH > 0 {
                    let rect = CGRect(x: sidePad, y: krY, width: fullWidth, height: krH)
                    keyRowRect = rect
                    trackpadBottom = max(headerRect.maxY + gap, rect.minY - gap)
                } else {
                    keyRowRect = nil
                    trackpadBottom = usableBottom
                }
            } else {
                keyRowRect = nil
                trackpadBottom = usableBottom
            }

            let trackpadTop = headerRect.maxY + gap
            let trackpadRect = CGRect(
                x: sidePad,
                y: trackpadTop,
                width: fullWidth,
                height: max(0, trackpadBottom - trackpadTop)
            )

            self.header = headerRect
            self.leadingHeader = nil
            self.trailingHeader = nil
            self.shortcutDeck = nil
            self.hingeTaskbar = nil
            self.keyRow = keyRowRect
            self.trackpad = trackpadRect
            self.hintFrame = Self.centeredHint(in: trackpadRect, screenWidth: clampedSize.width, margin: sidePad, fold: .known(nil))

        case .flat:
            self.foldBand = nil

            let sidePad: CGFloat = 24
            let gap: CGFloat = 10
            let topY = Self.topMargin
            let contentWidth = max(0, clampedSize.width - 2 * sidePad)

            let headerRect = CGRect(
                x: sidePad,
                y: topY,
                width: contentWidth,
                height: Self.standardHeaderHeight
            )

            let bottomSafe = clampedSize.height - max(safeBottom, 12)
            let usableBottom: CGFloat
            if let kbTop = keyboardTop, kbTop < bottomSafe {
                usableBottom = max(headerRect.maxY + gap, kbTop - Self.keyboardGap)
            } else {
                usableBottom = bottomSafe
            }

            let keyRowRect: CGRect?
            let trackpadBottom: CGFloat
            if keyRowVisible {
                let krY = max(headerRect.maxY + gap, usableBottom - Self.keyRowHeight)
                let krH = max(0, usableBottom - krY)
                if krH > 0 {
                    let rect = CGRect(x: sidePad, y: krY, width: contentWidth, height: krH)
                    keyRowRect = rect
                    trackpadBottom = max(headerRect.maxY + gap, rect.minY - gap)
                } else {
                    keyRowRect = nil
                    trackpadBottom = usableBottom
                }
            } else {
                keyRowRect = nil
                trackpadBottom = usableBottom
            }

            let trackpadTop = headerRect.maxY + gap
            let trackpadRect = CGRect(
                x: sidePad,
                y: trackpadTop,
                width: contentWidth,
                height: max(0, trackpadBottom - trackpadTop)
            )

            self.header = headerRect
            self.leadingHeader = nil
            self.trailingHeader = nil
            self.shortcutDeck = nil
            self.hingeTaskbar = nil
            self.keyRow = keyRowRect
            self.trackpad = trackpadRect
            self.hintFrame = Self.centeredHint(in: trackpadRect, screenWidth: clampedSize.width, margin: sidePad, fold: .known(nil))
        }
    }

    // MARK: - Helpers

    private static func resolveArrangement(size: CGSize, fold: FoldInfo) -> Arrangement {
        if let band = fold.horizontalBand,
           band.minY >= minimumLaptopHalfHeight,
           size.height - band.maxY >= minimumLaptopHalfHeight {
            return .laptop
        }
        if fold.verticalBand != nil {
            return .book
        }
        if size.width < 600 && size.height > size.width {
            return .cover
        }
        return .flat
    }

    private static func centeredHint(in trackpad: CGRect, screenWidth: CGFloat, margin: CGFloat, fold: FoldInfo) -> CGRect {
        let maxW: CGFloat = 260
        let hintWidth = min(maxW, max(0, trackpad.width - 24))
        let hintH = min(Self.hintHeight, max(0, trackpad.height))
        let rawX = trackpad.midX - hintWidth / 2
        let safeX = DuoPosture.offTheFold(x: rawX, width: hintWidth, screenWidth: screenWidth, margin: margin, fold: fold)
        let hintY = max(trackpad.minY, trackpad.maxY - hintH - 12)
        return CGRect(x: safeX, y: hintY, width: hintWidth, height: hintH)
    }
}
