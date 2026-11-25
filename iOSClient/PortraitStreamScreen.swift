import SwiftUI
import StreamProtocol

// MARK: - Screen

/// Everything the portrait layouts size: the halves at the inner display's size (`.regular`) and at
/// the outer display's (`.compact`), which an iPad window narrower than 600 pt keeps, and a phone
/// held upright (`.phone`), whose rects come from `PhonePortraitLayout`.
///
/// The compact halves are the same screen as the inner display's, not a different one: same 50/50
/// split, same three rows in the same order. They are only 500 pt wide, so the numbers shrink — but
/// nothing shrinks below a 44 pt touch target, which is what forces the one real change: twelve caps
/// do not fit across 472 pt at 44 pt each, so the key row folds into two rows of six.
struct PortraitMetrics {
    let padTop: CGFloat
    let padSide: CGFloat
    let padBottom: CGFloat
    let rowGap: CGFloat

    let barHeight: CGFloat
    let buttonWidth: CGFloat
    let buttonHeight: CGFloat
    let buttonRadius: CGFloat
    let buttonIcon: CGFloat
    let buttonSpacing: CGFloat

    let thumbWidth: CGFloat
    let thumbHeight: CGFloat
    let thumbRadius: CGFloat
    let thumbSpacing: CGFloat
    let thumbPad: CGFloat
    let thumbFade: Double
    let badge: CGFloat

    let capHeight: CGFloat
    let keyGap: CGFloat
    let keyRowGap: CGFloat
    /// Whether the key row folds into two.
    let splitKeys: Bool
    /// The phone's arrangement (`PhonePortraitLayout`) rather than the halves.
    let phone: Bool
    #if DEBUG
    /// The Small Trackpad's mockups (SmallTrackpadMock): the caps in rows of this many; nil: one row, or `splitKeys`' two.
    var keyColumns: Int? = nil
    #endif
    /// The empty room under the key row where that is not `rowGap`: over a keyboard's glass, what keeps the row off it. The
    /// dots of a row that slides stand there (KeyRowDots).
    var underKeys: CGFloat? = nil

    var keyBlockHeight: CGFloat {
        #if DEBUG
        if let keyColumns { return CGFloat(12 / keyColumns) * (capHeight + keyRowGap) - keyRowGap }
        #endif
        return splitKeys ? capHeight * 2 + keyRowGap : capHeight
    }

    /// The Laptop board at the inner display's 710×1000.
    static let regular = PortraitMetrics(
        padTop: 12, padSide: 14, padBottom: 22, rowGap: 10,
        barHeight: 78, buttonWidth: 64, buttonHeight: 58, buttonRadius: 16,
        buttonIcon: 22, buttonSpacing: 3,
        thumbWidth: 92, thumbHeight: 58, thumbRadius: 9, thumbSpacing: 14, thumbPad: 10,
        thumbFade: 0.88, badge: 24,
        capHeight: 48, keyGap: 8, keyRowGap: 8, splitKeys: false, phone: false)

    /// The same thing on the outer display's 500×710: an iPad window narrower than 600 pt held
    /// upright (Slide Over, a narrow Split View), as before the phone's arrangement.
    static let compact = PortraitMetrics(
        padTop: 10, padSide: 14, padBottom: 16, rowGap: 10,
        barHeight: 62, buttonWidth: 56, buttonHeight: 50, buttonRadius: 14,
        buttonIcon: 20, buttonSpacing: 3,
        thumbWidth: 80, thumbHeight: 50, thumbRadius: 8, thumbSpacing: 12, thumbPad: 6,
        thumbFade: 0.88, badge: 22,
        capHeight: 44, keyGap: 8, keyRowGap: 8, splitKeys: true, phone: false)

    /// A phone held upright, and the Duo's outer display upright (500×710): the compact styles
    /// (radii, symbol and thumbnail sizes, the badge, the fade). The sizes that place things are
    /// `PhonePortraitLayout`'s, and a button's width is its share of the row at the screen's width.
    static let phone = PortraitMetrics(
        padTop: PhonePortraitLayout.underPicture, padSide: PhonePortraitLayout.side,
        padBottom: PhonePortraitLayout.bottom, rowGap: PhonePortraitLayout.rowGap,
        barHeight: PhonePortraitLayout.stripHeight, buttonWidth: 0,
        buttonHeight: PhonePortraitLayout.buttonHeight, buttonRadius: 14,
        buttonIcon: 20, buttonSpacing: 3,
        thumbWidth: 80, thumbHeight: 50, thumbRadius: 8, thumbSpacing: 12,
        thumbPad: (PhonePortraitLayout.stripHeight - 50) / 2,
        thumbFade: 0.88, badge: 22,
        capHeight: PhonePortraitLayout.capHeight, keyGap: PhonePortraitLayout.gap,
        keyRowGap: PhonePortraitLayout.gap, splitKeys: false, phone: true)

    /// Row 1's symbols sit in a box this tall on the phone, so their labels share one line whatever
    /// each symbol's height (the keyboard's is 15 pt, the gear's 21), as a tab bar's do; Aa's text
    /// gets the same box (`TextScaleControl.iconBox`).
    static let phoneIconBox: CGFloat = 24

    /// The same for the bar of whichever arrangement this is (BarMetrics.iconBox for the halves').
    var iconBox: CGFloat { phone ? Self.phoneIconBox : BarMetrics.iconBox(symbol: buttonIcon) }

    /// These metrics with the laptop pose's key row alone above the software keyboard (#215): its caps
    /// `caps` tall, the row's gaps between them, in one row.
    func keyboardRow(caps: CGFloat) -> PortraitMetrics {
        PortraitMetrics(padTop: padTop, padSide: padSide, padBottom: padBottom, rowGap: rowGap,
                        barHeight: barHeight, buttonWidth: buttonWidth, buttonHeight: buttonHeight,
                        buttonRadius: buttonRadius, buttonIcon: buttonIcon, buttonSpacing: buttonSpacing,
                        thumbWidth: thumbWidth, thumbHeight: thumbHeight, thumbRadius: thumbRadius,
                        thumbSpacing: thumbSpacing, thumbPad: thumbPad, thumbFade: thumbFade, badge: badge,
                        capHeight: caps, keyGap: DuoPosture.keyboardRowGap, keyRowGap: keyRowGap, splitKeys: false,
                        phone: false, underKeys: DuoPosture.keyboardRowGlassGap)
    }
}

/// Portrait, in two arrangements. The halves (the inner display's, and an iPad window's) are the
/// "Laptop mode, half folded" board: the upper half is the streamed window on its own, touched
/// directly like in landscape; the lower half is the machine you drive it with (window bar, key
/// row, trackpad), the way a folded laptop's bottom half carries them. A phone's (Noah, 2026-09-27)
/// puts the picture in a fixed 16:10 pane at the top and gives the rest to the controls: row 1
/// (Apps, Aa, Keyboard, Desktop, Settings), the thumbnails, six keys and a taller trackpad
/// (`PhonePortraitLayout`). With Larger Picture (the Settings panel's This iPhone; issue #58) the
/// phone's thumbnails go and the picture grows down to the software keyboard while a window
/// streams; the Desktop keeps the usual arrangement (`largerKeyboard`; docs/larger-picture-plan.md).
/// The picture pane, the key row, the trackpad and the drawer are the same views in both; each
/// arrangement places them. Settings is a whole-screen pane over either (StreamScreen's).
struct PortraitStreamScreen: View {
    @ObservedObject var client: StreamClient
    var metrics: PortraitMetrics = .regular
    @Binding var drawerOpen: Bool
    /// AppDrawer's `searchPending`: StreamScreen's, set as the drawer opens.
    @Binding var drawerSearchPending: Bool
    @Binding var keyboardShown: Bool
    @Binding var textScale: Double?
    @Binding var scaleOpen: Bool
    @Binding var windowMenu: UInt32?
    @Binding var latched: KeyModifiers
    /// The part of `latched` a use does not spend: a modifier locked by a long press on its cap (ModifierLock).
    @Binding var locked: KeyModifiers
    let overlay: InputOverlayProxy
    /// Settings, the whole-screen pane `StreamScreen` owns and draws (see its `openSettings`): open lights
    /// the Settings button, which opens it.
    let settingsOpen: Bool
    let setSettings: (_ open: Bool, _ restoreKeyboard: Bool) -> Void
    /// The Menus pull-down opened and went (see `StreamScreen.menusOpened`).
    let menusOpened: () -> Void
    let menusClosed: () -> Void
    /// The stream panel's size in points, for the viewport `StreamScreen` sends the host.
    let onPanelSize: (CGSize) -> Void
    /// The line over the stream while the link cannot carry the quality, as StreamScreen shows it
    /// (docs/remote-bundle-plan.md §6.7); nil for none.
    var linkLine: String? = nil
    /// The line's most lines: the off-console view's three, the link's two (StreamScreen).
    var linkLineLines = 2
    /// Larger Picture on a phone: the software keyboard's height its rows are kept above
    /// (`PhonePortraitLayout.keyboard(for:largerPicture:foldable:)`, while a window streams with the
    /// switch on: `PhonePortraitLayout.largerPicture(switchOn:streaming:)`); nil for the phone's usual
    /// arrangement (the switch off, the Desktop or nothing streaming), and in the halves.
    var largerKeyboard: CGFloat? = nil
    /// The iPhone Duo's cover upright (StreamScreen's `coverColumn`): the camera's column at the screen's trailing
    /// edge, which the phone's rows under the picture reach into below what iOS keeps of it (Noah, 2026-12-20,
    /// mockup A); nil everywhere else. `coverScreen`: the screen's width with the column, from this screen's
    /// leading edge: this screen reaches over the column (it ignores the safe area there), and where it cannot
    /// (the swipe in's preview, framed in the safe area) the arrangement is drawn that wide all the same.
    var cover: PhonePortraitLayout.Column? = nil
    var coverScreen: CGFloat = 0
    /// This device's touch mode on the stream picture (`TouchMode`, issue #178).
    @AppStorage(TouchMode.defaultsKey) private var touchModeRaw: String?
    /// The picture's pinch zoom (StreamScreen's; StreamZoom): not watched here, only by the picture's
    /// own view, so a pinch redraws nothing else.
    let zoom: StreamZoomModel
    /// Full screen (docs/full-screen-plan.md; StreamScreen's `chrome`): nothing but the picture, at `room` (in
    /// this screen's space, which then covers the whole screen), with no margin, corner or rim. The picture's
    /// pane is the same view hidden or not, so it keeps its input view and its frame animates.
    var hidden = false
    var room: CGRect = .zero
    /// Whether the bar has Aa (AaButton.inBar, StreamScreen's `aaInBar`).
    var aaInBar = true
    /// The swipe in's picture of this layout (StreamScreen's `revealPreview`): the controls with the black they
    /// sit on and nothing of the picture's place (RevealCut.halves, RevealCut.phone), its trackpad only the well,
    /// no viewport and no console lines.
    var preview = false
    /// The tour points at the window bar and the key row, so Sill's own keyboard never stands in their place meanwhile, but on the
    /// keys' card, which is about that keyboard where it is on (TourPolicy.clearsLaptopKeyboard).
    var tour = false
    /// A card of the tour is up, whose words ask what the key row has (TourKeyRowKey).
    var tourReads = false
    /// Where the laptop layout has its crease, in this screen's space: the Duo's fold, or the same room on a screen without one
    /// that is large enough (LaptopScreen.place, StreamScreen's say); nil: no laptop layout here, and in Full Screen.
    var laptopPlace: CGRect? = nil
    /// How the controls go and come as the interface hides and shows (StreamScreen's `chromeTransition`).
    var chromeTransition: AnyTransition = .identity
    /// The hidden picture's Show Controls (HiddenPictureElement).
    var showChrome: () -> Void = {}

    private var streamShape: RoundedRectangle { RoundedRectangle(cornerRadius: hidden ? 0 : 12, style: .continuous) }
    /// The Duo's fold across this screen (StreamScreen, iOS 27.1): where the halves split.
    @Environment(\.duoFold) private var duoFold
    /// Where the fold lies, in the way or not: a keyboard UIKit reports from its top edge is the laptop pose's page, no
    /// keyboard's place open flat (DuoPane.reportsLaptopPage).
    @Environment(\.duoFoldBand) private var duoFoldBand
    /// The fold for what iOS says of its own keyboard: none open flat, laid out as the laptop pose or not (LaptopFlat).
    @Environment(\.duoBentFold) private var duoBentFold
    /// Where the software keyboard is: the laptop pose's key row goes above its glass (#215), and a phone's
    /// rows above its top (PhoneKeyboardLift).
    @ObservedObject private var keyboardFrame = KeyboardFrameMonitor.shared
    /// Hide Thumbnails While Typing (PhoneKeyboardLift.switchKey): off unless turned on, never sent.
    @AppStorage(PhoneKeyboardLift.switchKey) private var hideThumbnailsWhileTyping = PhoneKeyboardLift.defaultOn
    /// Touch Controller's switch: the halves of an iPad's small window split for it (TouchPadRoom.halves).
    @AppStorage(GamepadPolicy.touchSwitchKey) private var touchControllerOn = false
    /// Share Microphone's switch, Sill's one: the key row's Mic lights with it (ShareKeys).
    @ObservedObject private var microphoneSwitch = MicrophoneSwitch.shared
    /// Settings opened at a row (StreamScreen): where Mic or Camera was tapped and iOS refuses it.
    var openSettingsAt: (SettingsMenus.Row) -> Void = { _ in }
    /// The screen's pixels a point: Follow the Pointer finds the picture where PictureFit draws it (#408's one for one).
    @Environment(\.displayScale) private var displayScale
    /// Laptop Keyboard (LaptopKeyboard.switchKey, issue #403): off unless turned on, never sent. With it on, Sill's own keyboard
    /// stands over the trackpad in the laptop pose and on an iPad upright, but while the person put it away (until the next fold or turn).
    @AppStorage(LaptopKeyboard.switchKey) private var laptopKeyboardOn = LaptopKeyboard.defaultOn
    @State private var laptopKeyboardAway = false
    /// Controls in the Crease (CreaseStrip.switchKey): on unless turned off, never sent. With it on, the bar's and the key row's
    /// controls are a strip of icons under the bend while that keyboard stands in their place.
    @AppStorage(CreaseStrip.switchKey) private var creaseStripOn = CreaseStrip.defaultOn
    /// Its fingers, and the trackpad under it (held, not watched: a key redraws the keyboard alone).
    @State private var typing = LaptopTyping()
    @ObservedObject private var hardwareKeyboards = HardwareKeyboardMonitor.shared
    /// A text field of Sill's own that has the cursor (OwnField): Laptop Keyboard's keys stand over it, or make way for iOS's.
    @ObservedObject private var ownFields = OwnFieldBoard.shared

    var body: some View {
        GeometryReader { geo in
            if metrics.phone {
                // On the Duo's cover upright the arrangement runs on over the camera's column (this screen reaches
                // over it, below); where this screen could not, drawn from its top leading corner, wider than it.
                let size = CGSize(width: cover == nil ? geo.size.width : max(geo.size.width, coverScreen), height: geo.size.height)
                phone(PhonePortraitLayout(size: size, keyboard: largerKeyboard, column: cover, textSize: aaInBar), origin: geo.frame(in: .global).origin)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
            } else {
                halves(geo.size, origin: geo.frame(in: .global).origin)
            }
        }
        // The Duo's cover upright: over the camera's column, which the safe area keeps it out of (its rows reach
        // into it below what iOS keeps of it, and only there; PhonePortraitLayout.Column). Nowhere else.
        .ignoresSafeArea(.container, edges: cover != nil && metrics.phone ? .trailing : [])
        // Follow the Pointer (StreamZoom.FollowPointer, PR #327; off unless turned on), for every trackpad on
        // this screen (TrackpadFollow): each reads the picture's zoom at each move of its pointer and, with the
        // switch on, the zoomed picture follows that pointer near the pane's edges.
        .environment(\.trackpadFollow, TrackpadFollow(
            zoom: { [zoom] in zoom.zoom },
            follow: { [zoom, client, displayScale] point in
                zoom.followTrackpadPointer(point, videoSize: client.videoSize, screenScale: displayScale)
            }))
    }

    // MARK: Two halves: the inner display, an iPad window

    /// `origin`: this screen's in the window (the keyboard's frame is the screen's).
    private func halves(_ size: CGSize, origin: CGPoint) -> some View {
        // At the middle, as before; on the Duo (iOS 27.1) at the fold's real band half-folded, and
        // open flat at the picture's own shape (docs/iphone-duo-plan.md, (b1) and (b2)).
        var natural = DuoPosture.portraitSplit(size, duoFold, aspect: client.duoPaneAspect(textScale: textScale),
                                               controls: metrics.controlsHeight)
        // An iPad's small window with Touch Controller on: the picture gives the controller the room it needs.
        if TouchPadDebug.shows(touchControllerOn) {
            natural = TouchPadRoom.halves(natural, size: size, fold: duoFold, controls: metrics.controlsHeight, side: metrics.padSide)
        }
        #if DEBUG
        let split = SmallTrackpadMock.upright(natural, size: size, metrics: metrics, fold: duoFold)
        #else
        let split = natural
        #endif
        let half = split.picture
        // The inner display upright with the person's software keyboard over the key row: the key row alone
        // above the keyboard's glass, or for a keyboard that leaves it no room (or whose glass Sill cannot
        // know) the Keyboard toggle on the picture's corner (#215).
        let standIn = keyboardStandIn(size, origin: origin, split: split)
        let crease = creasePlace(size, split: split)
        let overBend = OwnField.listOverBend(keys: laptopKeyboard, field: ownFields.situation)
        // What the picture's input view carries of the key row's modifiers: nothing while no key row is on
        // screen to show them (full screen; the toggle, or nothing yet, in the row's place), #268.
        let keys = ModifierLock.keyRowOnScreen(upright: true, controlsHidden: hidden, rowDisplaced: standIn.map { $0.row == nil } ?? false)
        return ZStack(alignment: .topLeading) {
            // The swipe in's preview draws the controls with the black they sit on and nothing of the picture's
            // place (RevealCut.halves): the black only behind the controls' block, its top margin included.
            if preview {
                Color.black.placed(RevealCut.shown(RevealCut.halves(split), in: size), in: size)
            } else {
                Color.black
            }

            VStack(spacing: split.controls - half) {
                // Full screen: the room, with no margin (the pane's padding is the room's place in this screen).
                picturePane(measured: true, keys: keys)
                    .padding(hidden ? EdgeInsets(top: room.minY, leading: room.minX, bottom: max(0, size.height - room.maxY),
                                                 trailing: max(0, size.width - room.maxX))
                                    : EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    .frame(height: hidden ? size.height : half)
                // While the key row is alone or the toggle stands in, the window bar, the key row and the
                // trackpad stay where they are (the thumbnails' scroll, the trackpad's state), out of sight,
                // touch and VoiceOver, and come back as they were with the keyboard. Hidden from VoiceOver
                // only then: on an iPad, an iPhone and with the keyboard down the controls are exactly main's.
                if !hidden {
                    controls(width: size.width, height: size.height - split.controls, hidden: standIn != nil,
                             keysTop: crease.map { $0.keysTop - split.controls })
                        #if DEBUG
                        .modifier(SmallTrackpadUpright(controls: SmallTrackpadControls(client: client, latched: $latched, locked: $locked,
                                                                                       windowMenu: $windowMenu, keyboardShown: keyboardShown,
                                                                                       toggleKeyboard: { overlay.toggleKeyboard() }),
                                                       metrics: metrics, fold: duoFold))
                        #endif
                        .opacity(standIn == nil ? 1 : 0)
                        .allowsHitTesting(standIn == nil)
                        .accessibilityHidden(while: standIn != nil)
                        .frame(height: size.height - split.controls)
                        .transition(chromeTransition)
                }
            }

            if let row = standIn?.row {
                rowAlone(row)
                    .placed(row, in: size)
                    .transition(.opacity.lettingGo)
            }

            // Sill's own keyboard's controls, under the bend (CreaseStrip): over everything of the halves, so that all of its
            // room is its own. Swipe to Type's and Word Suggestions' three words take the strip's place, its icons away
            // meanwhile; with no strip they lie over the lower edge of the picture, just above the keys.
            SwipeWordsOver(desk: typing.swipe,
                           place: crease.map { SwipeToType.Place(strip: $0.strip, touch: $0.touch, low: $0.low) }
                               ?? SwipeToType.Place(width: size.width, sides: metrics.padSide, pictureFoot: split.picture - DuoPosture.paneInset,
                                                    keys: split.controls + creaseOver),
                           size: size, choose: { typing.choose($0) }) {
                if let crease {
                    creaseStrip(crease)
                        .placed(crease.touch, in: size)
                        .transition(.opacity.lettingGo)
                }
            }
            .animation(.easeOut(duration: 0.2), value: crease == nil)

            // Over the picture (above the input overlay, so a tap on it never reaches the Mac), right
            // after it for VoiceOver.
            if standIn?.toggle == true, !preview {
                let rect = toggleRect(size, origin: origin, split: split)
                keyboardToggle
                    .background { KeyboardToggleFrame() }      // the toggle's own 44 pt, before it is placed
                    .placed(rect, in: size)
                    .transition(.opacity.lettingGo)
            }

            // Same order as landscape: the dim goes over the stream so a tap with the drawer
            // open closes the drawer instead of clicking the Mac. It covers both halves. Never in the swipe
            // in's preview (nothing is open while the controls are hidden; nor is the picture's place drawn).
            if drawerOpen, !preview {
                dim

                drawer
                    .frame(width: min(380, size.width - 44))
                    .frame(maxHeight: .infinity)
                    .padding(.leading, 22)
                    // Hangs from just under the window bar, so the button that opened it stays visible. From the strip in the
                    // crease it opens over the bend, where iOS's keyboard, asked for at its search box, covers none of it; and so it
                    // does wherever Laptop Keyboard's keys are up or its search box has the cursor, which would lie under them.
                    .padding(.top, overBend ? 2 * DuoPosture.paneInset : split.controls + metrics.padTop + metrics.barHeight + 8)
                    .padding(.bottom, overBend ? size.height - split.picture + 2 * DuoPosture.paneInset : metrics.padBottom)
                    .transition(.opacity.lettingGo)
            }
        }
        // The card of a window held in the crease, over the bend, by the icon it is held on.
        .overlayPreferenceValue(CreaseHeldKey.self) { anchor in
            if let crease, let anchor, !preview, let id = windowMenu, let window = client.windows.first(where: { $0.id == id }) {
                GeometryReader { proxy in
                    CreaseWindowCard(window: window, picture: client.thumbnails[id],
                                     place: CreaseStrip.card(over: proxy[anchor].midX, width: size.width, pictureFoot: crease.touch.minY),
                                     command: { action in client.command(action, window: id); windowMenu = nil },
                                     dismiss: { windowMenu = nil })
                }
                .transition(.opacity.lettingGo)
            }
        }
        // The laptop pose with the person's keyboard up: KeyboardFrameMonitor reads where its glass is after
        // each change (a fold among them); nowhere else does it reload anything.
        .onChange(of: KeyboardReadings(wanted: !preview && wantsKeyboardReadings(size, origin: origin, split: split),
                                       controlsTop: origin.y + split.controls, openFlat: duoBentFold.horizontalBand == nil), initial: true) { _, now in
            if !preview { KeyboardFrameMonitor.shared.setWantsReadings(now.wanted, controlsTop: now.controlsTop, openFlat: now.openFlat) }
        }
        .onChange(of: DuoPane.flatHeight(here(keyboardFrame.frame, origin: origin), size: size, fold: duoBentFold, band: duoFoldBand),
                  initial: true) { _, height in
            if !preview, let height { KeyboardFrameMonitor.shared.lastFlat = height }
        }
        // What the person's keyboard is taken for here should iOS report it with no place (DuoPane.unplaced).
        .onChange(of: DuoPane.unplacedFrame(size: size, fold: duoBentFold, band: duoFoldBand, lastFlat: keyboardFrame.lastFlat)?
                    .offsetBy(dx: origin.x, dy: origin.y), initial: true) { _, frame in
            if !preview { KeyboardFrameMonitor.shared.unplaced = frame }
        }
        .onChange(of: duoBentFold) { _, _ in if !preview { KeyboardFrameMonitor.shared.poseChanged() } }
        .onDisappear { if !preview { KeyboardFrameMonitor.shared.setWantsReadings(false, controlsTop: 0) } }
        #if DEBUG
        .onChange(of: standIn, initial: true) { old, now in
            if now != nil || old != nil { print(keyboardStandInLine(now, size: size, origin: origin, split: split)) }
        }
        #endif
    }

    // MARK: The inner display upright with the software keyboard up (#215)

    /// What stands in for the window bar and the key row, or nil (the controls as they are): the inner
    /// display upright while the person's software keyboard is up and its glass (`DuoPosture.keyboardGlass`,
    /// from `KeyboardFrameMonitor`, in this screen's space) leaves them no room (`DuoPosture.keyboardStandIn`):
    /// the key row alone above the glass, or the toggle.
    private func keyboardStandIn(_ size: CGSize, origin: CGPoint, split: DuoPosture.PortraitSplit) -> DuoPosture.KeyboardStandIn? {
        guard keyboardShown else { return nil }
        // What the window bar and the key row take from the controls' top.
        let standard = metrics.padTop + metrics.barHeight + metrics.rowGap + metrics.keyBlockHeight
        return DuoPosture.keyboardStandIn(size: size, fold: duoFold, controlsTop: split.controls,
                                          glass: keyboardGlass(size, origin: origin, split: split),
                                          standardRows: standard, sides: metrics.padSide,
                                          settling: keyboardFrame.settling
                                            || (wantsKeyboardReadings(size, origin: origin, split: split) && !keyboardFrame.readingsWanted))
    }

    /// A frame of the keyboard's (the screen's coordinates) in this screen's space.
    private func here(_ frame: CGRect?, origin: CGPoint) -> CGRect? { frame?.offsetBy(dx: -origin.x, dy: -origin.y) }

    /// The glass in this screen's space: open flat as UIKit reports it, in the laptop pose as Sill read it (DuoPane.glass).
    private func keyboardGlass(_ size: CGSize, origin: CGPoint, split: DuoPosture.PortraitSplit) -> DuoPosture.KeyboardGlass? {
        DuoPane.glass(reported: here(keyboardFrame.frame, origin: origin), read: here(keyboardFrame.read, origin: origin),
                      lastFlat: keyboardFrame.lastFlat, size: size, fold: duoBentFold, band: duoFoldBand, controlsTop: split.controls)
    }

    /// The Duo's inner display upright in the laptop pose, or with UIKit's laptop page reported open flat, with the
    /// person's keyboard up: where a reading of the keyboard is needed (DuoPane.glass).
    private func wantsKeyboardReadings(_ size: CGSize, origin: CGPoint, split: DuoPosture.PortraitSplit) -> Bool {
        guard keyboardShown, size.height > size.width else { return false }
        return duoBentFold.horizontalBand != nil
            || DuoPane.reportsLaptopPage(DuoPane.reportedTop(here(keyboardFrame.frame, origin: origin), size: size), fold: duoBentFold, band: duoFoldBand)
    }

    /// The Keyboard toggle's place: the picture's corner, above the glass where a tall keyboard reaches the picture
    /// (DuoPane.toggleFoot).
    private func toggleRect(_ size: CGSize, origin: CGPoint, split: DuoPosture.PortraitSplit) -> CGRect {
        DuoPosture.keyboardToggle(paneBottom: DuoPane.toggleFoot(paneBottom: split.picture - DuoPosture.paneInset,
                                                                 glass: keyboardGlass(size, origin: origin, split: split)?.top),
                                  sides: metrics.padSide)
    }

    /// What KeyboardFrameMonitor is told: readings wanted, and where the controls begin on the screen.
    private struct KeyboardReadings: Equatable {
        var wanted: Bool
        var controlsTop: CGFloat
        var openFlat: Bool
    }

    /// The key row's caps as they are, the Keyboard cap among them (lit while the keyboard is up, a tap
    /// takes it down), at the row's height and gaps, with what is latched and locked. No tour target: the
    /// tour takes the keyboard down.
    private func rowAlone(_ rect: CGRect) -> some View {
        KeyRow(metrics: metrics.keyboardRow(caps: rect.height), keys: .full, latched: $latched, locked: $locked,
               keyboardShown: keyboardShown,
               send: { client.sendFromKeyRow($0) },
               toggleKeyboard: { overlay.toggleKeyboard() },
               showSpotlight: client.active == .desktop, share: ShareKeys(client, openSettingsAt: openSettingsAt),
               mac: client.macKeys, tell: { client.tell($0) },
               launch: { client.launch(bundleID: $0) }, savePicture: { client.savePicture($0) },
               pictureNow: { client.pictureNow($0) })
            #if DEBUG
            .keyboardTrapProbe("the key row alone over the keyboard")       // for the keyboard trap's record (KeyboardTrap)
            #endif
    }

    /// The Keyboard toggle (Noah, 2026-11-10): the bar's look, lit, the key row's Keyboard symbol; a tap puts
    /// the keyboard away, as the row's Keyboard cap does. At the accessibility text sizes a long press shows
    /// it large, as a phone's bar buttons do.
    private var keyboardToggle: some View {
        BarButton(open: true, width: DuoPosture.keyboardToggleSize, height: DuoPosture.keyboardToggleSize, radius: 11,
                  accessibilityLabel: String(localized: "Hide the keyboard"), action: { overlay.toggleKeyboard() }) {
            Image(systemName: "keyboard")
                .font(.system(size: 20))
                .foregroundStyle(Palette.accent)
        }
        .accessibilityShowsLargeContentViewer { Label("Keyboard", systemImage: "keyboard") }
        #if DEBUG
        .keyboardTrapProbe("the Keyboard toggle")
        #endif
    }

    #if DEBUG
    /// The console's line for the gates: `keyboard: the row 500–551 (51 pt): the glass at 555, 59 pt under
    /// the fold's edge at 496 (read: 0,555 669×396; reported 455.5)`, `keyboard: the toggle at 14,395
    /// (44 pt): the glass at 506, 10 pt under …` (its place from the leading edge), `keyboard: nothing yet
    /// (a reading on its way)`, `keyboard: the toggle …: the glass not known (no reading since the last
    /// change)`, open flat `keyboard: the row 498–549 (51 pt): the glass at 553, 129 pt under the picture's
    /// pane (reported)`, or `keyboard: none`.
    private func keyboardStandInLine(_ standIn: DuoPosture.KeyboardStandIn?, size: CGSize, origin: CGPoint,
                                     split: DuoPosture.PortraitSplit) -> String {
        func n(_ v: CGFloat) -> String { abs(v - v.rounded()) < 0.01 ? "\(Int(v.rounded()))" : String(format: "%.1f", v) }
        guard let standIn else { return "keyboard: none (the controls as they are)" }
        let laptop = duoBentFold.horizontalBand != nil
        let page = DuoPane.reportsLaptopPage(DuoPane.reportedTop(here(keyboardFrame.frame, origin: origin), size: size), fold: duoBentFold, band: duoFoldBand)
        let reported = keyboardFrame.frame.map { n($0.minY - origin.y) } ?? "none"
        let read = keyboardFrame.read.map { KeyboardFrameMonitor.describe($0.offsetBy(dx: -origin.x, dy: -origin.y)) } ?? "none"
        var parts: [String] = []
        if let row = standIn.row { parts.append("the row \(n(row.minY))–\(n(row.maxY)) (\(n(row.height)) pt)") }
        if standIn.toggle {
            let rect = toggleRect(size, origin: origin, split: split)
            parts.append("the toggle at \(n(rect.minX)),\(n(rect.minY)) (\(n(rect.width)) pt)")
        }
        let what = parts.isEmpty ? "nothing yet (a reading on its way)" : parts.joined(separator: " and ")
        guard let top = keyboardGlass(size, origin: origin, split: split)?.top else {
            return "keyboard: \(what): the glass not known (read: \(read); reported \(reported))"
        }
        let place = "the glass at \(n(top)), \(n(top - split.controls)) pt under "
            + (laptop ? "the fold's edge at \(n(split.controls))" : "the picture's pane")
        return "keyboard: \(what): \(place) (" + (laptop ? "read: \(read); reported \(reported)"
            : page ? "UIKit's laptop page, open flat; read: \(read)" : "reported") + ")"
    }
    #endif

    /// `height`: theirs, the trackpad's what the rows leave of it. `hidden`: the key row alone or the toggle above the
    /// software keyboard stands in for them (#215).
    /// `keysTop`: where Sill's own keyboard begins under them while the strip in the crease is over it; nil, at the fold's edge, or under
    /// its room on an iPad.
    private func controls(width: CGFloat, height: CGFloat, hidden: Bool = false, keysTop: CGFloat? = nil) -> some View {
        let laptop = laptopKeyboard.shows, row = width - 2 * metrics.padSide
        let pad = CGSize(width: row, height: height - metrics.controlsHeight)
        // Sill's keyboard begins under the crease: these controls do on the Duo, and on an iPad only while it shows, so that the
        // picture and, with it away, the bar and the key row are where they are without it.
        let top = laptop ? keysTop ?? creaseOver + LaptopKeyboard.top : metrics.padTop
        let key = LaptopKeyboard.keyHeight(width: row, room: height - top - metrics.rowGap - metrics.padBottom)
        return VStack(spacing: metrics.rowGap) {
            ZStack(alignment: .top) {
                // Where they are while Sill's own keyboard stands in their place, out of sight, touch and VoiceOver, so the
                // thumbnails' scroll is as it was when they come back.
                VStack(spacing: metrics.rowGap) {
                    windowBar(width: row)
                    // The key row stays: it holds the halves' Keyboard key.
                    keyRow(.full, hidden: hidden || laptop)
                }
                .opacity(laptop ? 0 : 1)
                .allowsHitTesting(!laptop)
                .accessibilityHidden(while: laptop)
                if laptop {
                    laptopKeys(width: row, keyHeight: key, crease: keysTop != nil)
                        .frame(height: LaptopKeyboard.height(keys: key))
                        .tourTarget(.keys)
                        .transition(.opacity.lettingGo)
                }
            }
            .frame(height: laptop ? LaptopKeyboard.height(keys: key) : nil, alignment: .top)
            // The touch controller, while it is on, in the trackpad's place, which stays empty here (StreamScreen draws it
            // there, in Full Screen too: TouchPadRoom.standing): no trackpad drawn or reachable
            // (TouchPadLayout.Placement.trackpadShown).
            if TouchPadLayout.Placement.trackpadShown(controllerOn: touchPadOn) {
                // The pad's own height, or a tall picture's shape (PhonePortraitLayout.tallPictureSpan), or on the Duo's
                // flat pad any picture's (DuoPane.padSpan); under Sill's own keyboard, where the pad is much wider than tall,
                // the picture's (LaptopKeyboard.padSpan).
                trackpad(verticalSpan: laptop ? LaptopKeyboard.padSpan(width: row, video: client.videoSize)
                             : PhonePortraitLayout.tallPictureSpan(padWidth: pad.width, video: client.videoSize)
                                ?? DuoPane.padSpan(pad: pad, video: client.videoSize, fold: duoFold),
                         hands: laptop ? typing.hands : nil)
            } else {
                Color.clear
            }
        }
        // Said on every card, so the keys' card has its own words from its first frame.
        .background { if tourReads { Color.clear.preference(key: TourKeyRowKey.self, value: TourKeyRow(laptop: laptopKeyboard(tour: false).shows)) } }
        .padding(.top, top)
        .padding(.horizontal, metrics.padSide)
        .padding(.bottom, metrics.padBottom)
        .animation(.easeOut(duration: 0.2), value: laptop)
        // Every fold into the pose starts with the keyboard, and so does its switch; a thumbnail's lights hang from the bar,
        // which goes, and a card in the crease from the strip, which goes with the keyboard.
        .onChange(of: [laptopKeyboard.folded, laptopKeyboardOn]) { _, now in if now == [true, true] { laptopKeyboardAway = false } }
        .onChange(of: laptop) { _, _ in if windowMenu != nil { windowMenu = nil } }
    }

    // MARK: Sill's own keyboard in the laptop pose (issue #403) and on an iPad upright

    /// The crease's room where it is not taken from the halves already: on a screen without a fold.
    private var creaseOver: CGFloat { duoFold.horizontalBand == nil ? laptopPlace?.height ?? 0 : 0 }

    /// Whether it shows, and whether the key row's Keyboard cap is its (LaptopKeyboard.Situation).
    private var laptopKeyboard: LaptopKeyboard.Situation { laptopKeyboard(tour: tour) }
    private func laptopKeyboard(tour: Bool) -> LaptopKeyboard.Situation {
        LaptopKeyboard.Situation(switchOn: laptopKeyboardOn, folded: !metrics.phone && laptopPlace != nil, controlsHidden: hidden,
                                 systemKeyboard: keyboardShown || ownFields.situation.systemShows, hardwareKeyboard: hardwareKeyboards.attached, controller: touchPadOn,
                                 tour: tour, away: laptopKeyboardAway)
    }

    /// Where the strip in the crease is (CreaseStrip.Place), hung from the middle of the fold, or of its room on an iPad; nil while it does not show.
    private func creasePlace(_ size: CGSize, split: DuoPosture.PortraitSplit) -> CreaseStrip.Place? {
        guard let band = laptopPlace, CreaseStrip.shows(switchOn: creaseStripOn, keyboard: laptopKeyboard) else { return nil }
        return CreaseStrip.Place(line: band.midY, width: size.width, sides: metrics.padSide, pictureFoot: split.picture - DuoPosture.paneInset, trial: .now)
    }

    private func creaseStrip(_ place: CreaseStrip.Place) -> some View {
        CreaseStripView(client: client, place: place, share: ShareKeys(client, openSettingsAt: openSettingsAt), aaInBar: aaInBar,
                        drawerOpen: drawerOpen, settingsOpen: settingsOpen, textScale: $textScale, scaleOpen: $scaleOpen, windowMenu: $windowMenu,
                        // The Apps button's own way, so its list opens without iOS's keyboard here (AppsKeyboard.opensReady).
                        openApps: { toggleDrawer() }, openSettings: { setSettings(!settingsOpen, true) },
                        menusOpened: menusOpened, menusClosed: menusClosed, live: !preview)
    }

    private func laptopKeys(width: CGFloat, keyHeight: CGFloat, crease: Bool) -> some View {
        let macTakes = SpecialKey.macTakes(client.hostSpecialKeys)
        let standard = UserDefaults.standard.bool(forKey: FunctionKey.standardKey)
        let legends = LaptopKeyboard.Legends(mac: client.hostKeyLegends)
        return LaptopKeyboardView(typing: typing, width: width, keyHeight: keyHeight, latched: latched, locked: locked, legends: legends,
                                  functionTap: FunctionKey.presses(macTakes: macTakes, standard: standard).tap,
                                  link: laptopLink, above: crease ? CreaseStrip.toKeys / 2 : LaptopKeyboard.top, live: !preview)
            .onAppear { if !preview { overlay.textFields.caretMoved = { [weak typing] in typing?.swipe.settled() } } }
            .onAppear { if !preview { overlay.textFields.personMoves = { [weak typing] in typing?.caretMayMove() } } }
            .onAppear { if !preview { overlay.textFields.refused = { [weak typing] in typing?.refused() } } }
    }

    /// What the keyboard needs of this screen, asked at each touch: what it sends goes as the key row's does, the latch is the
    /// key row's and the trackpad's.
    private var laptopLink: LaptopTyping.Link {
        LaptopTyping.Link(
            send: { event in OwnFieldBoard.shared.fromStream(event) { client.sendFromKeyRow($0) } },
            latch: { (latched, locked) },
            setLatch: { latched = $0; locked = $1 },
            rules: {
                let defaults = UserDefaults.standard, mac = client.macSwitching
                return LaptopKeys.Rules(holdToLock: defaults.bool(forKey: ModifierLock.switchKey),
                                        macTakesSpecialKeys: SpecialKey.macTakes(client.hostSpecialKeys),
                                        standardFunctionKeys: defaults.bool(forKey: FunctionKey.standardKey),
                                        capsLockSwitches: mac.takesInputSource && mac.capsLockSwitches,
                                        legends: LaptopKeyboard.Legends(mac: client.hostKeyLegends))
            },
            step: { step in
                switch step {
                case .putAway: laptopKeyboardAway = true
                case .systemKeyboard: overlay.toggleKeyboard()
                }
            },
            swipes: { UserDefaults.standard.bool(forKey: SwipeToType.switchKey) },
            field: { client.textField },
            suggests: {
                let defaults = UserDefaults.standard
                return TapSuggestions.on(stored: defaults.object(forKey: TapSuggestions.switchKey), swipe: defaults.bool(forKey: SwipeToType.switchKey))
            },
            looks: { TapSuggestions.macLooks(client.hostDictatedBreaks) },
            check: { client.dictatedBreakLink.send($0) },
            note: { client.noteForMac($0) })
    }

    /// The same Apps button and thumbnails as landscape, at the board's tighter size, with no
    /// Keyboard button (it is in the key row) but with the Aa control, whose ruler opens centred on
    /// it; the strip's end and the Desktop button fade while it is open. `width`: the bar's row.
    private func windowBar(width: CGFloat) -> some View {
        // Apps, Menus while the Mac sent some, Aa (AaButton), Desktop, Settings, and the strip, which gives way first in a
        // narrow window (DuoPosture.barRoom). Without Aa the others stand as beside it.
        let others = 3 + (client.menus.hasMenus ? 1 : 0)
        let bar = aaInBar
            ? DuoPosture.barRoom(width: width, buttons: others + 1, buttonWidth: metrics.buttonWidth, gap: 12, thumbWidth: metrics.thumbWidth)
            : DuoPosture.barRoom(withoutAa: others, width: width, buttonWidth: metrics.buttonWidth, gap: 12, thumbWidth: metrics.thumbWidth)
        return HStack(spacing: bar.gap) {
            appsButton(width: bar.buttonWidth)

            if bar.strip != nil {
                windowStrip
                    .opacity(scaleOpen ? 0.2 : 1)      // the slider unfolds over the strip's end
                    .allowsHitTesting(!scaleOpen)
                    .transition(.opacity.lettingGo)
            }

            // The Mac's menus, as in the landscape bar: only while the Mac sent some.
            if client.menus.hasMenus {
                MacMenuButton(client: client, width: bar.buttonWidth, height: metrics.buttonHeight,
                              radius: metrics.buttonRadius, iconSize: metrics.buttonIcon, spacing: metrics.buttonSpacing,
                              iconBox: metrics.iconBox, onOpen: menusOpened, onClose: menusClosed)
                    .opacity(scaleOpen ? 0 : 1)
                    .allowsHitTesting(!scaleOpen)
                    .transition(.opacity.lettingGo)
            }

            if aaInBar {
                TextScaleControl(scale: $textScale, open: $scaleOpen,
                                 width: bar.buttonWidth, height: metrics.buttonHeight,
                                 radius: metrics.buttonRadius, pointsPerStep: 36,
                                 iconBox: metrics.iconBox, iconSpacing: metrics.buttonSpacing,
                                 offered: client.textScaleOffersOff, available: client.textScaleSelectable,
                                 unavailableHint: client.textScaleUnavailableHint)
                    .transition(.opacity.lettingGo)
            }

            desktopButton(width: bar.buttonWidth)
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)

            settingsButton(width: bar.buttonWidth)
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)
        }
        .frame(height: metrics.barHeight)
        .animation(.easeOut(duration: 0.18), value: aaInBar)
        .animation(.easeOut(duration: 0.16), value: scaleOpen)
        .animation(.easeOut(duration: 0.18), value: client.menus.hasMenus)
    }

    // MARK: A phone held upright

    /// Every rect is `PhonePortraitLayout`'s, from this screen's size alone: the picture's pane is
    /// fixed at 16:10, so a 16:9 window gets black bars above and below and nothing under it moves.
    /// Row 1 holds the Keyboard button, which the software keyboard never covers; the keyboard
    /// covers the trackpad (this screen ignores its safe area, so nothing moves up). The drawer
    /// hangs under row 1, which stays live and undimmed while it is open, as the landscape bar does;
    /// the dim covers everything else, so a tap outside closes it and never reaches the Mac.
    /// Settings covers the whole screen (StreamScreen's pane).
    ///
    /// With Larger Picture (`layout.largerPicture`: the switch on while a window streams; the
    /// Desktop, which Aa never resizes, and nothing streaming keep the usual arrangement, so
    /// StreamScreen hands this no keyboard then) there is no thumbnails' row: the picture gets every
    /// point that keeps the key row 10 pt above the software keyboard, its pane at the picture's own
    /// shape at the top of that room (`pane(video:)`), the trackpad is the keyboard's footprint, and
    /// the Menus button joins row 1 after Apps. Windows come from Apps (an open app again shows its
    /// next window) and from the Mac's Window menu; the drawer opens above row 1, over the room
    /// (`layout.drawer`), so a keyboard up, the Mac's or its own search field's, covers none of it.
    /// The viewport is the layout's picture in both arrangements (with Larger Picture the whole
    /// room), so the Mac fits a window to all of it; a switch between the Desktop and a window
    /// changes the arrangement and so sends one new viewport, as a rotation does.
    private func phone(_ layout: PhonePortraitLayout, origin: CGPoint) -> some View {
        // The rows over the person's keyboard, whatever its height (PhoneKeyboardLift): placed from its real top,
        // and with Hide Thumbnails While Typing in the thumbnails' place. Never in full screen or the swipe in's
        // preview, whose rows are hidden or the layout's own. On the Duo's cover a lift up beside the camera's
        // column takes every row back to its width without the column (`lift.layout`, the widths drawn).
        let lift = PhoneKeyboardLift(layout, glass: hidden || preview ? nil : phoneGlass(origin: origin),
                                     tuck: hideThumbnailsWhileTyping)
        let span = lift.layout.trackpadSpan(video: client.videoSize)
        return phoneStack(layout, lift: lift, span: span)
            // The rows go up and come back with the keyboard (its own animation carries the frame's reports;
            // this one too a change that `keyboardShown` makes a moment after it).
            .animation(.easeOut(duration: 0.25), value: [lift.lift, lift.tucked ? 1 : 0])
            // The viewport: the picture's pane, or with Larger Picture its whole room (never the pane
            // at the picture's shape, which would hold a window at the shape it has); full screen, the room.
            // Never the lifted room: the Mac resizes nothing for a keyboard.
            .onChange(of: hidden ? room.size : layout.picture.size, initial: true) { _, size in onPanelSize(size) }
            // As the halves say it: the last keyboard's height here, and what one iOS reports with no place is taken for, so that
            // it covers no key (DuoPane.unplaced).
            .onChange(of: DuoPane.phoneHeight(here(keyboardFrame.frame, origin: origin), size: layout.size), initial: true) { _, height in
                if !preview, let height { KeyboardFrameMonitor.shared.lastPhone = height }
            }
            .onChange(of: DuoPane.unplacedPhoneFrame(size: layout.size, fold: duoFold, last: keyboardFrame.lastPhone)?
                        .offsetBy(dx: origin.x, dy: origin.y), initial: true) { _, frame in
                if !preview { KeyboardFrameMonitor.shared.unplaced = frame }
            }
            // A thumbnail's lights hang from the strip: as it tucks away they close, rather than wait unseen.
            .onChange(of: lift.tucked) { _, tucked in if tucked, windowMenu != nil { windowMenu = nil } }
            #if DEBUG
            .modifier(PhoneConsole(layout: layout, lift: lift, span: span, video: client.videoSize, origin: origin, quiet: preview || hidden))
            #endif
    }

    /// The software keyboard's top in this screen (`origin`: this screen's in the window, as the keyboard's
    /// frame is the screen's) while the person's own keyboard is up (`keyboardShown`: never the drawer's
    /// search field's, never a hardware keyboard's hold), as UIKit last reported it (KeyboardFrameMonitor,
    /// inside the keyboard's own animation); nil otherwise.
    private func phoneGlass(origin: CGPoint) -> CGFloat? {
        guard keyboardShown, let frame = keyboardFrame.frame else { return nil }
        return frame.minY - origin.y
    }

    private func phoneStack(_ layout: PhonePortraitLayout, lift: PhoneKeyboardLift, span: CGFloat) -> some View {
        let larger = layout.largerPicture
        // In reading order, which is also top to bottom: the picture, row 1, the strip (none with
        // Larger Picture), the key row, the trackpad. Full screen: the picture alone, at the room; the rows keep
        // their rects for the moment they slide out (and in), so none is ever placed anywhere else. With the
        // keyboard up, where PhoneKeyboardLift puts them (the layout's own while nothing needs to move), the
        // picture's frame at its shape in the room left above them.
        // The touch controller, while it is on, in the trackpad's place, and the key row's while the keyboard is down
        // (TouchPadLayout.Placement; StreamScreen draws it, TouchPadRoom.standing): both stay empty here. Row 1 keeps the
        // Keyboard button, and with the keyboard up the rows lift as ever.
        let keysShown = TouchPadLayout.Placement.phoneKeyRowShown(controllerOn: touchPadOn, keyboardUp: keyboardShown)
        let rows: [CGRect] = larger ? [lift.row1, lift.keys, lift.trackpad] : [lift.row1, lift.strip, lift.keys, lift.trackpad]
        let rects: [CGRect] = [hidden ? room : lift.frame(video: client.videoSize)] + rows
        return ZStack(alignment: .topLeading) {
            // The swipe in's preview draws the rows with the black they sit on and nothing of the picture's place
            // (RevealCut.phone): the black from the bottom of the picture's room down, so the gap above row 1
            // stays as it is once they land; never from the pane at the video's shape.
            if preview {
                // Never over what iOS keeps of the Duo's cover column, should that reach below the picture.
                Color.black.placed(RevealCut.shown(RevealCut.phone(layout), in: layout.size), in: layout.size)
                    .clipShape(RectWithout(hole: layout.column?.taken(in: layout.size)), style: FillStyle(eoFill: true))
            } else {
                Color.black
                    .clipShape(RectWithout(hole: layout.column?.taken(in: layout.size)), style: FillStyle(eoFill: true))
            }

            // While the drawer is open VoiceOver skips what it dims (a double-tap there would reach
            // the Mac, where a tap only closes the drawer): row 1, then the drawer. The drawer covers
            // the strip but for its first thumbnail's badge, which sticks out past row 1's leading
            // edge; the strip goes while it is open, so nothing cut shows beside it.
            PhoneRows(size: layout.size, rects: rects) {
                picturePane(measured: false, keys: ModifierLock.keyRowOnScreen(upright: true, controlsHidden: hidden, rowDisplaced: false))
                    .accessibilityHidden(drawerOpen)
                if !hidden {
                    phoneRow1(lift.layout, menus: larger && client.menus.hasMenus)
                        .transition(chromeTransition)
                    if !larger {
                        phoneRow2(lift.layout)
                            .opacity(drawerOpen ? 0 : 1)
                            .accessibilityHidden(drawerOpen)
                            .modifier(TuckedAway(tucked: lift.tucked))
                            .transition(chromeTransition)
                    }
                    if keysShown {
                        keyRow(.phone).accessibilityHidden(drawerOpen)
                            .transition(chromeTransition)
                    } else {
                        Color.clear.accessibilityHidden(true)
                    }
                    if TouchPadLayout.Placement.trackpadShown(controllerOn: touchPadOn) {
                        trackpad(verticalSpan: span).accessibilityHidden(drawerOpen)
                            .transition(chromeTransition)
                    } else {
                        Color.clear.accessibilityHidden(true)
                    }
                }
            }

            // The drawer and its dim follow row 1 when the keyboard lifts it (Apps leaves the keyboard up).
            if drawerOpen, !preview {
                ForEach(lift.dim.indices, id: \.self) { index in
                    dim.placed(lift.dim[index], in: layout.size)
                }
                drawer
                    .modifier(AfterRow1(active: larger))
                    .placed(lift.drawer, in: layout.size)
                    .transition(.opacity.lettingGo)
            }
        }
    }

    /// Row 1: the landscape bar's five, in its order, widened to share the row with the key row's
    /// whitespace between them (Noah). Aa's ruler unfolds over the row; the other four fade and take
    /// no touch until it folds. `menus`: Larger Picture's row 1 while the Mac sent menus, the Menus
    /// button after Apps, six to the row (`buttonsBesideMenus`), where the landscape bar has it.
    private func phoneRow1(_ layout: PhonePortraitLayout, menus: Bool) -> some View {
        let width = (menus ? layout.buttonsBesideMenus : layout.buttons)[PhonePortraitLayout.Button.apps.rawValue].width
        return HStack(spacing: PhonePortraitLayout.gap) {
            appsButton(width: width)
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)
                .tourTarget(.apps)

            if menus {
                MacMenuButton(client: client, width: layout.menus.width, height: layout.menus.height,
                              radius: metrics.buttonRadius, iconSize: metrics.buttonIcon, spacing: metrics.buttonSpacing,
                              iconBox: PortraitMetrics.phoneIconBox, onOpen: menusOpened, onClose: menusClosed)
                    .opacity(scaleOpen ? 0 : 1)
                    .allowsHitTesting(!scaleOpen)
                    .transition(.opacity.lettingGo)
            }

            // Hide Aa When It Can’t Be Used: gone while it could do nothing, the row shared by the rest (AaButton).
            if aaInBar {
                TextScaleControl(scale: $textScale, open: $scaleOpen,
                                 width: width, height: layout.row1.height,
                                 radius: metrics.buttonRadius, pointsPerStep: menus ? layout.rulerStepBesideMenus : layout.rulerStep,
                                 iconBox: PortraitMetrics.phoneIconBox, iconSpacing: metrics.buttonSpacing,
                                 offered: client.textScaleOffersOff, available: client.textScaleSelectable,
                                 unavailableHint: client.textScaleUnavailableHint)
                    .transition(.opacity.lettingGo)
            }

            barButton(open: keyboardShown, symbol: "keyboard", label: String(localized: "Keyboard"), width: width,
                      accessibilityLabel: keyboardShown ? String(localized: "Hide the keyboard") : String(localized: "Show the keyboard"),
                      action: {
                          setSettings(false, false)
                          overlay.toggleKeyboard()
                      })
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)

            desktopButton(width: width)
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)

            settingsButton(width: width)
                .opacity(scaleOpen ? 0 : 1)
                .allowsHitTesting(!scaleOpen)
        }
        .animation(.easeOut(duration: 0.18), value: aaInBar)
        .animation(.easeOut(duration: 0.16), value: scaleOpen)
        .animation(.easeOut(duration: 0.18), value: menus)
        #if DEBUG
        .keyboardTrapProbe("row 1")
        #endif
    }

    /// Row 2: the thumbnails, and at the row's end, under Settings, the Menus button while the Mac
    /// sent menus (`PhonePortraitLayout.menus`), which it takes from the strip's width: next to the
    /// thumbnails because its menus are the picked window's app's, as in the other bars, and out of
    /// row 1, whose five share the row (the approved mockup's). The strip still shows a whole
    /// thumbnail and more on every phone.
    private func phoneRow2(_ layout: PhonePortraitLayout) -> some View {
        let menus = client.menus.hasMenus
        let strip = menus ? layout.stripBesideMenus : layout.strip
        return ZStack(alignment: .topLeading) {
            windowStrip.frame(width: strip.width, height: strip.height)
            if menus {
                MacMenuButton(client: client, width: layout.menus.width, height: layout.menus.height,
                              radius: metrics.buttonRadius, iconSize: metrics.buttonIcon, spacing: metrics.buttonSpacing,
                              iconBox: PortraitMetrics.phoneIconBox, onOpen: menusOpened, onClose: menusClosed)
                    .offset(x: layout.menus.minX - layout.strip.minX, y: layout.menus.minY - layout.strip.minY)
                    .transition(.opacity.lettingGo)
            }
        }
        .frame(width: layout.strip.width, height: layout.strip.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.18), value: aaInBar)      // Menus keeps Settings' width
        .animation(.easeOut(duration: 0.18), value: menus)
    }

    // MARK: Shared by both

    /// Identical to the landscape stream panel, including the direct-touch overlay: in every layout
    /// this is the view that holds first responder, so the software keyboard types here. `measured`:
    /// its size is the panel the video is fitted into, which the viewport sends the Mac (the halves);
    /// a phone sends its layout's picture instead (`phone`), the same rect or, with Larger Picture,
    /// the room this pane sits at the top of.
    /// In the swipe in's preview, nothing at all: the picture's place (RevealCut), so no pane, panel, rim, cover
    /// or line can come in with the controls, by construction (there is one picture view, the hidden one).
    /// `keys`: a key row is on screen (ModifierLock.keyRowOnScreen), so what it latched and locked rides the
    /// keyboard's characters; none is, and nothing does (ModifierLock.carried, #268).
    @ViewBuilder
    private func picturePane(measured: Bool, keys: Bool) -> some View {
        if preview {
            Color.clear
        } else {
            livePicturePane(measured: measured, keys: keys)
        }
    }

    private func livePicturePane(measured: Bool, keys: Bool) -> some View {
        ZStack {
            // Scaled and moved by the picture's zoom, inside the clip below.
            ZoomedStreamView(client: client, zoom: zoom, videoSize: client.videoSize)
            #if DEBUG
            if HarnessPictureFill.on { HarnessPictureFill(videoSize: client.videoSize) }
            #endif
            InputOverlay(videoSize: client.videoSize,
                         send: { client.sendInput($0) },
                         setOwnPointer: { client.setOwnPointer($0, from: $1) },
                         proxy: overlay,
                         isKeyboardShown: $keyboardShown,
                         latchedModifiers: ModifierLock.carried(latched, keyRowOnScreen: keys),
                         lockedModifiers: ModifierLock.carried(locked, keyRowOnScreen: keys),
                         onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                         sendGesture: { client.sendGesture($0, fingers: $1) },
                         pen: client.penLink,
                         dictatedBreaks: client.dictatedBreakLink,
                         macRepeatsKeys: { KeyTyping.macRepeats(keyRepeat: client.hostKeyRepeat) },
                         macTakesPinch: { PinchRouting.macTakes(client.hostPinch) },
                         macHasISOKeys: { ISOKeys.macHasThem(keyRepeat: client.hostKeyRepeat) },
                         macHasLanguageKeys: { LanguageKeys.macHasThem(keyRepeat: client.hostKeyRepeat) },
                         macSwitching: { client.macSwitching },
                         readZoom: { [zoom] in zoom.zoom },
                         writeZoom: { [zoom] in zoom.set($0) },
                         native: client.nativeTouchLink)
            // Trackpad mode (TouchMode, #178): the whole picture is the Mac's trackpad, as StreamScreen's is, over
            // the one below it in the halves and on a phone upright. Its clicks carry the key row's latch and lock
            // as the input view's touches do, only while the row shows them (`keys`, #268); and it takes this
            // screen's Follow the Pointer link as the pad below does, with nothing to follow: no pinch reaches
            // the picture in Trackpad mode, and the mode's change gave back the whole picture (#327).
            if TouchMode.stored(touchModeRaw) == .trackpad {
                TrackpadView(send: { client.sendInput($0) },
                             setPointer: { client.setOwnPointer($0, from: .trackpad) },
                             feed: { let f = client.pointerFeedState; return (f.anchor, f.reseeds) },
                             onFingers: { client.trackpadFingers($0) },
                             latched: ModifierLock.carried(latched, keyRowOnScreen: keys),
                             onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                             locked: ModifierLock.carried(locked, keyRowOnScreen: keys),
                             verticalSpan: nil,
                             sendGesture: { client.sendGesture($0, fingers: $1) },
                             overPicture: true,
                             pointerTouch: { [overlay] in overlay.view?.takePointerTouch($0, $1, with: $2) },
                             // A palm resting here while the Pencil draws on the picture under it (PenStrokes.Palm, #175) says nothing.
                             fingersSilent: { client.fingersSilent(strokeBeganAt: $0) })
            }
            // The touch controller, upright in the trackpad's place, leaves the picture its touches; in Full Screen, where
            // the picture runs under it, it takes none (TouchPadRoom.pictureTakesTouches).
            PictureTouchGate()
        }
        // Full screen's letterbox is black, as a film's; the panel's own grey otherwise.
        .background(hidden ? Color.black : Palette.panel)
        // A locked Mac: its cover over the picture (LockedMac), under the link's line.
        .overlay { LockedMacShade(client: client) }
        // A recording's count and light (#284), over the cover too: it records what the Mac sends.
        .overlay { RecordingLight(client: client, linkLineShown: linkLine != nil) }
        .overlay(alignment: .top) { LinkLineView(text: linkLine, lines: linkLineLines) }
        // Full screen: the picture as one element for VoiceOver, Switch Control and Voice Control.
        .overlay { HiddenPictureElement(hidden: hidden, mac: client.macName.isEmpty ? String(localized: "The Mac") : client.macName, show: showChrome) }
        .clipShape(streamShape)
        .overlay(streamShape.strokeBorder(Color.white.opacity(hidden ? 0 : 0.09), lineWidth: 1))
        .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { if measured { onPanelSize($0) } })
        .tourTarget(.stream)
    }

    private var windowStrip: some View {
        WindowStrip(client: client, width: metrics.thumbWidth, height: metrics.thumbHeight,
                    radius: metrics.thumbRadius, spacing: metrics.thumbSpacing,
                    pad: metrics.thumbPad, fade: metrics.thumbFade, badge: metrics.badge,
                    // While the strip in the crease has the windows, their card is its own (CreaseWindowCard).
                    menuFor: laptopKeyboard.shows ? .constant(nil) : $windowMenu)
            .tourTarget(.strip, inset: WindowStrip.tourBand(pad: metrics.thumbPad))
    }

    /// A key row key keeps what the sprite shows (StreamClient.sendFromKeyRow). Its Keyboard cap brings Sill's own keyboard
    /// back where that was put away (LaptopKeyboard.Situation.bringsBack), else iOS's.
    private func keyRow(_ keys: KeyRow.Keys, hidden: Bool = false) -> some View {
        KeyRow(metrics: metrics, keys: keys, latched: $latched, locked: $locked, keyboardShown: keyboardShown,
               send: { client.sendFromKeyRow($0) },
               toggleKeyboard: { if laptopKeyboard.bringsBack { laptopKeyboardAway = false } else { overlay.toggleKeyboard() } },
               showSpotlight: client.active == .desktop, share: ShareKeys(client, openSettingsAt: openSettingsAt), hidden: hidden,
               mac: client.macKeys, tell: { client.tell($0) },
               launch: { client.launch(bundleID: $0) }, savePicture: { client.savePicture($0) },
               pictureNow: { client.pictureNow($0) }, tourReads: tourReads)
            // Under Sill's own keyboard the row is out of sight, and the keyboard is what the card lights.
            .tourTarget(laptopKeyboard.shows ? nil : .keys)
            #if DEBUG
            .keyboardTrapProbe("the key row")
            #endif
    }

    @ViewBuilder
    private func trackpad(verticalSpan: CGFloat?, hands: TypingHands? = nil) -> some View {
        if preview {
            // The swipe in's preview: the well as it looks, no surface (its recognizers, the pointer's feed).
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Palette.trackpad)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        } else {
            liveTrackpad(verticalSpan: verticalSpan, hands: hands)
        }
    }

    private func liveTrackpad(verticalSpan: CGFloat?, hands: TypingHands?) -> some View {
        Trackpad(send: { client.sendInput($0) },
                 setPointer: { client.setOwnPointer($0, from: .trackpad) },
                 feed: { let f = client.pointerFeedState; return (f.anchor, f.reseeds) },
                 onFingers: { client.trackpadFingers($0) },
                 latched: latched,
                 onModifiersConsumed: { latched = ModifierLock.spent(locked: locked) },
                 locked: locked,
                 verticalSpan: verticalSpan,
                 sendGesture: { client.sendGesture($0, fingers: $1) },
                 fingersSilent: { client.fingersSilent(strokeBeganAt: $0) },
                 hands: hands)
            .tourTarget(.trackpad)
    }

    /// The touch controller shows (StreamClient.touchPadShown, or the harness's `-SillTouchPad 1`).
    private var touchPadOn: Bool { TouchPadDebug.shows(client.touchPadShown) }

    private var drawer: some View { AppDrawer(client: client, drawerOpen: $drawerOpen, searchPending: $drawerSearchPending) }

    /// The drawer's dim: a tap on it closes the drawer instead of clicking the Mac.
    private var dim: some View {
        Color.black.opacity(0.58)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { drawerOpen = false } }
            .accessibilityHidden(true)
            .transition(.opacity.lettingGo)
    }

    private func appsButton(width: CGFloat? = nil) -> some View {
        barButton(open: drawerOpen, symbol: "magnifyingglass", label: String(localized: "Apps"), width: width,
                  accessibilityLabel: drawerOpen ? String(localized: "Close the app list") : String(localized: "Open the app list"),
                  action: { toggleDrawer() })
    }

    private func toggleDrawer() {
        setSettings(false, false)
        withAnimation(.easeOut(duration: 0.18)) { drawerOpen.toggle() }
    }

    /// The Desktop on the Mac's stop it shows, and with two stops or more the next at a tap
    /// (DesktopDisplays): "Desktop 2", a dot per stop while the Desktop streams, in each bar's bottom margin.
    private func desktopButton(width: CGFloat? = nil) -> some View {
        let desktop = client.desktopButton
        return barButton(open: client.active == .desktop, symbol: desktop.symbol, label: desktop.label, width: width,
                         accessibilityLabel: desktop.accessibilityLabel,
                         action: { client.tapDesktop() })
            .desktopStops(desktop, inset: metrics.phone ? 1.5 : metrics.buttonHeight >= 58 ? 3.5 : 2.5,
                          dot: metrics.phone ? 3 : 4)
            .tourTarget(.desktop)
    }

    /// Leave's old slot: Disconnect is the Settings panel's pinned last row now.
    private func settingsButton(width: CGFloat? = nil) -> some View {
        barButton(open: settingsOpen, symbol: "gearshape", label: String(localized: "Settings"), width: width,
                  accessibilityLabel: settingsOpen ? String(localized: "Close settings")
                      : client.macName.isEmpty ? String(localized: "Settings for the Mac") : String(localized: "Settings for \(client.macName)"),
                  action: { setSettings(!settingsOpen, true) })
            .tourTarget(.settings)
    }

    /// A bar button at the board's size, or at `width` (its share of a phone's row or a narrow window's).
    /// The symbol sits in a fixed box, so the labels share one line, and the labels stay on one
    /// line, shrinking a little before they would wrap (Bold Text at 320 pt); a phone's row does not grow
    /// with the text size, so at the accessibility sizes a long press shows the button large.
    @ViewBuilder
    private func barButton(open: Bool, symbol: String, label: String, width: CGFloat? = nil,
                           accessibilityLabel: String, action: @escaping () -> Void) -> some View {
        if metrics.phone {
            BarButton(open: open, width: width ?? metrics.buttonWidth, height: metrics.buttonHeight,
                      radius: metrics.buttonRadius, accessibilityLabel: accessibilityLabel,
                      action: action) {
                VStack(spacing: metrics.buttonSpacing) {
                    Image(systemName: symbol)
                        .font(.system(size: metrics.buttonIcon))
                        .foregroundStyle(open ? Palette.accent : Palette.text)
                        .frame(height: PortraitMetrics.phoneIconBox)
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(open ? Palette.accent : Palette.barLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(BarMetrics.labelShrink)
                }
            }
            .accessibilityShowsLargeContentViewer { Label(label, systemImage: symbol) }
        } else {
            BarButton(open: open, width: width ?? metrics.buttonWidth, height: metrics.buttonHeight,
                      radius: metrics.buttonRadius, accessibilityLabel: accessibilityLabel,
                      action: action) {
                VStack(spacing: metrics.buttonSpacing) {
                    Image(systemName: symbol)
                        .font(.system(size: metrics.buttonIcon))
                        .foregroundStyle(open ? Palette.accent : Palette.text)
                        .frame(height: metrics.iconBox)
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(open ? Palette.accent : Palette.barLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(BarMetrics.labelShrink)
                        .padding(.horizontal, 2)
                }
            }
        }
    }
}

/// Larger Picture's drawer, above row 1, read after it: the accessibility tree orders what is at one
/// level top to bottom, which would put the whole list before the Apps button that opened it, so a
/// swipe on from Apps would never reach it. As one container sorted after the rest, VoiceOver reads
/// row 1, then the list, as under row 1 in every other arrangement.
private struct AfterRow1: ViewModifier {
    let active: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if active {
            content.accessibilityElement(children: .contain).accessibilitySortPriority(-1)
        } else {
            content
        }
    }
}

/// The thumbnails' row while Hide Thumbnails While Typing tucks it away (`PhoneKeyboardLift.tucked`): out of
/// sight, touch and VoiceOver, and the same view, so its thumbnails' scroll is as it was when it comes back.
private struct TuckedAway: ViewModifier {
    let tucked: Bool

    func body(content: Content) -> some View {
        content
            .opacity(tucked ? 0 : 1)
            .allowsHitTesting(!tucked)
            .accessibilityHidden(while: tucked)
    }
}

/// The phone's parts at their `PhonePortraitLayout` rects, each proposed exactly its rect, in the
/// order they are declared (picture, row 1, strip, key row, trackpad; no strip with Larger Picture),
/// which is the reading order VoiceOver takes.
private struct PhoneRows: Layout {
    let size: CGSize
    let rects: [CGRect]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, rect) in zip(subviews, rects) {
            subview.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(rect.size))
        }
    }
}

#if DEBUG
/// The phone's console lines for the gates (ContentView's contract): `trackpad: 412×304 pt, vertical
/// span 410.1 pt (Larger Picture, …)` whenever the pad or its span changes, and `keyboard: up, 320 pt
/// tall, its top at 574 pt in the stream screen; the key row ends 10 pt above it, …` each time the
/// software keyboard has moved (its frame is the screen's; `origin` is the stream screen's in the
/// window). Once it has moved (the did-change notification): on fresh simulators the will-change
/// one went unheard now and then. And PhoneKeyboardLift's `keys: …` line each time the rows' places over the
/// keyboard change (`keys: lifted 34 pt, the key row 10 pt above the keyboard at 414, …`).
private struct PhoneConsole: ViewModifier {
    let layout: PhonePortraitLayout
    let lift: PhoneKeyboardLift
    let span: CGFloat
    let video: CGSize
    let origin: CGPoint
    /// Full screen's hidden layout and the swipe in's preview: no trackpad, nothing to say.
    var quiet = false

    func body(content: Content) -> some View {
        content
            .onChange(of: [layout.trackpad.width, layout.trackpad.height, span], initial: true) { _, _ in
                if !quiet { print(trackpadLine) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidChangeFrameNotification)) { note in
                guard !quiet, let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                print(keyboardLine(end))
            }
            .onChange(of: lift.line(video: video)) { _, line in
                if !quiet { print(line) }
            }
    }

    private var trackpadLine: String {
        var line = "trackpad: \(Self.points(layout.trackpad.width))×\(Self.points(layout.trackpad.height)) pt, vertical span "
        line += String(format: "%.1f", span) + " pt"
        if layout.largerPicture {
            let pane = layout.pane(video: video)
            line += " (Larger Picture: the picture \(Self.points(pane.width))×\(Self.points(pane.height))"
            line += " in a room of \(Self.points(layout.picture.width))×\(Self.points(layout.picture.height)))"
        }
        return line
    }

    /// Where the key row and row 1 are as the keyboard's frame lands (PhoneKeyboardLift's, which is the
    /// layout's own while nothing moved; the frame may come before the lift does, `keyboardShown` a moment
    /// later: the `keys: …` line then says where they went).
    private func keyboardLine(_ end: CGRect) -> String {
        let top: CGFloat = end.minY - origin.y
        guard end.height > 0, top < layout.size.height else { return "keyboard: down" }
        let clear: CGFloat = top - lift.keys.maxY
        var line = "keyboard: up, \(Self.points(end.height)) pt tall, its top at \(Self.points(top)) pt in the stream screen; "
        line += "the key row ends \(Self.points(abs(clear))) pt " + (clear >= 0 ? "above" : "under") + " it, "
        line += "row 1 \(Self.points(top - lift.row1.maxY)) pt above it"
        if let planned = layout.keyboard { line += " (Larger Picture, planned for a keyboard of \(Self.points(planned)) pt)" }
        return line
    }

    /// Whole points as whole numbers, anything else to a tenth.
    private static func points(_ value: CGFloat) -> String {
        abs(value - value.rounded()) < 0.01 ? "\(Int(value.rounded()))" : String(format: "%.1f", value)
    }
}
#endif

private extension View {
    /// This view with its top-leading corner at `origin`, in a view the size of the whole screen, so
    /// a transition's anchor is a point of the screen; the room around it takes no touch.
    func placed(at origin: CGPoint, in size: CGSize) -> some View {
        padding(.leading, origin.x)
            .padding(.top, origin.y)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// This view at exactly `rect`, in a view the size of the whole screen.
    func placed(_ rect: CGRect, in size: CGSize) -> some View {
        frame(width: rect.width, height: rect.height).placed(at: rect.origin, in: size)
    }

    /// Hidden from VoiceOver and the other assistive technologies while `hidden`, and otherwise as if the
    /// modifier were not there: an `accessibilityHidden(false)` over the window bar shows what its views
    /// hide themselves (MacMenuButton's drawn look, an unlabeled element beside "‹App› menus"). The same
    /// view either way, so what it holds (the thumbnails' scroll, the trackpad) stays. Before iOS 18 (no
    /// `isEnabled:`) nothing: what it hides for, the laptop pose's key row alone (#215), needs the iPhone
    /// Duo's fold, which only iOS 27.1 reports.
    @ViewBuilder func accessibilityHidden(while hidden: Bool) -> some View {
        if #available(iOS 18.0, *) {
            accessibilityHidden(true, isEnabled: hidden)
        } else {
            self
        }
    }
}

// MARK: - Key row

/// A key row cap that is held (HeldCap): dimmed while a finger is on it, and its press told as it
/// begins and ends (the Button's own pressed state), so its key is down on the Mac from the touch to
/// the release. The Button's action (which also ends a press whose end was not told), the Large Content
/// Viewer and the accessibility activation are the Button's, as for every other cap.
private struct HeldCapStyle: ButtonStyle {
    let pressed: (Bool) -> Void
    /// Lit by its hold (a function key's): never dimmed on top of it.
    var lit = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed && !lit ? 0.5 : 1)
            .onChange(of: configuration.isPressed) { _, isPressed in pressed(isPressed) }
    }
}

/// One cap in the key row, as data, so each layout can pick its own set and fold it.
enum KeyRowCap {
    /// A key that types itself: the cap's text, its HID usage, its accessibility label.
    case press(String, UInt16, String)
    /// An arrow: SF Symbol, HID usage, label.
    case arrow(String, UInt16, String)
    /// A latching modifier: cap text, the bit it holds, its name.
    case modifier(String, KeyModifiers, String)
    /// The software keyboard toggle.
    case keyboard
    /// Spotlight on the Mac: always exactly ⌘Space, whatever is latched.
    case spotlight
    /// F1 to F12, with the icon an Apple keyboard has on it (FunctionKeys.swift).
    case function(FunctionKey)
    /// Mic, Sound, Camera or Flip: this device's Share Microphone, the Mac's sound here, its Share Camera, and which camera that is (ShareKeys).
    case toggle(PhoneKeyRow.Toggle)
    /// A key of a row of one's own (KeyRow.ownKey), by its number there.
    case own(Int)

    #if DEBUG
    /// What the cap says, for `-SillInputTest` to find it by.
    var title: String? {
        switch self {
        case .press(let title, _, _), .modifier(let title, _, _): return title
        case .arrow, .keyboard, .spotlight, .function, .toggle, .own: return nil
        }
    }
    #endif
}

/// The keys a Mac needs that a software keyboard does not offer. In the halves (`.full`): escape,
/// tab, the four modifiers, the four arrows, Spotlight and the keyboard itself, twelve equal caps
/// across the screen at 48 pt tall, ≈49 pt wide at 710 pt — or, in the compact halves where twelve
/// 44 pt caps do not fit across 472 pt, six and then six, 72 pt wide at 500 pt. On a phone
/// (`.phone`): escape, tab and the four modifiers, six caps across the row; with Arrow Keys on
/// (Settings › This iPhone › Keys, off unless turned on; PhoneKeyRow, #287) the four arrows after shift
/// too, and with Function Keys on F1 to F12 (#297), in one row that slides sideways as the thumbnails above it do
/// and moves by whole pages of as many caps as fit at 44 pt or wider, a dot for each page under it
/// (`PhoneKeyStrip`). The halves' row with Function Keys on has F1 to F12 as a second page (`KeyPages`),
/// Keyboard last on it too. Mic and Camera (ShareKeys), each while the Mac takes it from this device: right after shift everywhere, before the arrows; the
/// halves' one line then slides as the phone's does, its Keyboard cap standing still at the end (`PhoneKeyRow.Pinned`). Flip
/// beside Camera, grey while that is off. Sound between Mic and Camera, for every Mac with sound, unless Sound Key is off (SoundKey).
/// The Keyboard button is in row 1, and Spotlight is cmd then space on the keyboard (a latched ⌘ turns
/// a typed space into ⌘Space). Escape, tab and the arrows are down on the
/// Mac while a finger holds them, so the Mac repeats them (HeldCap, #162), but for the phone's at the
/// accessibility text sizes, whose long press shows the cap large (`capsHold`).
struct KeyRow: View {
    enum Keys { case full, phone }

    let metrics: PortraitMetrics
    let keys: Keys
    @Binding var latched: KeyModifiers
    /// The part of `latched` a use does not spend (ModifierLock).
    @Binding var locked: KeyModifiers
    let keyboardShown: Bool
    let send: (InputEvent) -> Void
    let toggleKeyboard: () -> Void
    /// Spotlight's panel is its own Mac window, so it only shows up in the stream while the whole
    /// desktop is the source. Anywhere else the key would be a cap that does something invisible.
    let showSpotlight: Bool
    /// Mic, Sound, Camera and Flip: which are in the row, which are on, and what a tap does (none in the mockups' rows).
    var share = ShareKeys()
    /// Out of sight and touch under another row (the halves' key row while the laptop pose's key row
    /// stands alone above the software keyboard, #215): a cap held as that happens comes up at once, as
    /// it would leaving the screen, not when the finger that held it lifts.
    var hidden: Bool = false
    /// Escape, tab or an arrow held down (HeldCap): its key is down on the Mac until the finger leaves.
    @State var heldCap = HeldCap()
    /// Hold to Lock Modifiers (Settings › This iPad › Keys; ModifierLock.switchKey): off unless turned on.
    /// Off, the modifiers' caps act on their tap alone, as before the lock, and VoiceOver offers no lock.
    @AppStorage(ModifierLock.switchKey) private var holdToLock = ModifierLock.defaultOn
    /// The fingers on the modifiers' caps (ModifierHold): whether a hold locked, so the action as its finger
    /// lifts is the hold's end and not a tap, each cap on its own.
    @State private var modifierHold = ModifierHold()
    /// Each modifier's hold timer (by its raw value), started as a finger lands on its cap and cancelled as
    /// it leaves: at `ModifierLock.holdSeconds` it locks the modifier, if that finger is still on the cap.
    @State private var lockTimers: [UInt64: Task<Void, Never>] = [:]
    /// Continuous 2D cursor scrubbing when sliding across the arrow caps (`ArrowScrub`).
    @State private var arrowScrub = ArrowScrub()
    @State private var activeArrowCap: UInt16?
    @State private var scrubHoldTask: Task<Void, Never>?
    @State private var lastScrubHapticAt: Double = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Whether escape, tab and the arrows are held from the touch to the release: everywhere but where a
    /// long press shows a cap large (the phone's caps at the accessibility text sizes), so that long press
    /// stays a look, a tap at its release as before, and never a key held down and repeating on the Mac.
    var capsHold: Bool { !(keys == .phone && dynamicTypeSize.isAccessibilitySize) }
    /// Arrow Keys (Settings › This iPhone › Keys; PhoneKeyRow.arrowKeysKey): off unless turned on. On, a
    /// phone's row adds the four arrows and scrolls; an iPad's rows (`.full`) have them either way.
    @AppStorage(PhoneKeyRow.arrowKeysKey) private var arrowKeys = PhoneKeyRow.arrowKeysDefault
    /// Whether the Mac takes what the function keys' icons show (StreamScreen); else they are the plain F keys.
    @Environment(\.macTakesSpecialKeys) private var macTakesSpecialKeys
    /// Function Keys (PhoneKeyRow.functionKeysKey), and Standard Function Keys under it (FunctionKey.standardKey): both off
    /// unless turned on.
    @AppStorage(PhoneKeyRow.functionKeysKey) private var functionKeys = PhoneKeyRow.functionKeysDefault
    @AppStorage(FunctionKey.standardKey) private var standardFunctionKeys = FunctionKey.standardDefault
    /// The function caps under fingers (FunctionCaps), each one's hold timer, and those a hold has lit.
    @State private var functionCaps = FunctionCaps()
    @State private var functionTimers: [FunctionKey: Task<Void, Never>] = [:]
    @State private var functionsHeld: Set<FunctionKey> = []

    /// The rows this person made (KeyRowStore), and this one's: nil is the row as Sill draws it, below.
    @ObservedObject var kept = KeyRowStore.shared
    var slot: KeyRowLayout.Slot { keys == .phone ? .phone : .halves }
    var own: KeyRowLayout? {
        #if DEBUG
        if metrics.keyColumns != nil { return nil }
        #endif
        return kept.layouts[slot]
    }
    /// Switch App held (AppSwitchHold), its timer, and the second step of a key that has two.
    @State var switching = AppSwitchHold()
    @State var switchTimer: Task<Void, Never>?
    @State var secondStep: Task<Void, Never>?
    /// The keys the Mac does itself (kind 67, MacKeyLink): which it does now, how its toggles stand; none in the mockups' rows. A
    /// Mac's list that changes them lays a row of one's own out afresh.
    @ObservedObject var mac = MacKeyLink.none
    /// Says over the picture what one of them has to say (StreamClient.tell).
    var tell: (KeyRowMac.Notice) -> Void = { _ in }
    /// Those pressed whose answer has not come, and those that worked a moment ago, by their number in the layout; Sleep under a finger.
    @State var macAsked: Set<Int> = []
    @State var macDid: Set<Int> = []
    @State var sleepHold = ModifierHold()
    @State var sleepTimer: Task<Void, Never>?
    /// Brings an app of the Mac forward (StreamClient.launch): Hidden Files' and AirDrop's, Finder; nil in the mockups' rows.
    var launch: ((String) -> Void)? = nil
    /// Saves the picture to Photos (StreamClient.savePicture), and the word its key has meanwhile; nil in the mockups' rows.
    var savePicture: ((@escaping (StreamClient.SavedPicture) -> Void) -> Void)? = nil
    @State var saveWord: String?
    /// The picture held still, for Copy Text (StreamClient.pictureNow), and whether its page shows.
    var pictureNow: ((@escaping (CGImage?) -> Void) -> Void)? = nil
    @State var copyingText = false
    /// The tour is up and asks what the row has (`tourSays`).
    var tourReads = false

    /// Sound Key (Settings › Bar and Keys › Keys; SoundKey.switchKey): on unless turned off.
    @AppStorage(SoundKey.switchKey) private var soundKey = SoundKey.defaultOn
    /// The toggles in the row: what the Mac takes or has, Sound with its switch on.
    var toggles: [PhoneKeyRow.Toggle] { soundKey ? share.shown : share.shown.filter { $0 != .sound } }

    private static let all: [KeyRowCap] = [
        .press("esc", HIDKey.escape, String(localized: "Escape")),
        .press("tab", HIDKey.tab, String(localized: "Tab")),
        .modifier("ctrl", .control, String(localized: "Control")),
        .modifier("opt", .option, String(localized: "Option")),
        .modifier("cmd", .command, String(localized: "Command")),
        .modifier("shift", .shift, String(localized: "Shift")),
        .arrow("chevron.left", HIDKey.leftArrow, String(localized: "Left arrow")),
        .arrow("chevron.down", HIDKey.downArrow, String(localized: "Down arrow")),
        .arrow("chevron.up", HIDKey.upArrow, String(localized: "Up arrow")),
        .arrow("chevron.right", HIDKey.rightArrow, String(localized: "Right arrow")),
    ]

    /// The groups of a phone's row (PhoneKeyRow.groups), never Keyboard or Spotlight, which a phone has elsewhere; or of the
    /// halves' own caps, Mic and Camera not among them.
    private var groups: [PhoneKeyRow.Group] {
        keys == .phone ? PhoneKeyRow.groups(toggles: toggles, arrowKeys: arrowKeys, functionKeys: functionKeys)
            : PhoneKeyRow.own(spotlight: showSpotlight)
    }

    private var shown: [KeyRowCap] { groups.flatMap(\.list).map(Self.key) }

    /// What a cap of the row is.
    static func key(_ cap: PhoneKeyRow.Cap) -> KeyRowCap {
        switch cap {
        case .named(let i): return all[i]
        case .arrow(let i): return all[PhoneKeyRow.named + i]
        case .toggle(let toggle): return .toggle(toggle)
        case .keyboard: return .keyboard
        case .spotlight: return .spotlight
        case .function(let i): return functions[i]
        case .own(let id): return .own(id)
        }
    }

    private static let functions: [KeyRowCap] = FunctionKey.allCases.map(KeyRowCap.function)

    /// One row, or the compact halves' split: the six that name a key, then the four arrows, Spotlight
    /// and the keyboard. The break falls where the row changes job, not merely where it runs
    /// out of width.
    private var rows: [[KeyRowCap]] { split(shown) }

    private func split(_ keys: [KeyRowCap]) -> [[KeyRowCap]] {
        #if DEBUG
        if let n = metrics.keyColumns { return stride(from: 0, to: keys.count, by: n).map { Array(keys[$0..<min($0 + n, keys.count)]) } }
        #endif
        guard metrics.splitKeys else { return [keys] }
        return [Array(keys.prefix(6)), Array(keys.dropFirst(6))]
    }

    var body: some View {
        Group {
            if let own {
                // A row of one's own (KeyRowLayout): nothing below is asked. Without one, every line below is as it was.
                ownRow(own)
            } else if keys == .phone && PhoneKeyRow.scrolls(toggles: toggles, arrowKeys: arrowKeys, functionKeys: functionKeys) {
                strip(groups)
            } else if keys == .full, !toggles.isEmpty, !metrics.splitKeys {
                // The halves' one line with Mic or Camera: a phone's row, sliding, and Keyboard beside it, which stands still.
                pinned(PhoneKeyRow.halves(toggles: toggles, spotlight: showSpotlight, functionKeys: functionKeys))
            } else if functionKeys {
                // The halves: the row as it is without, and F1 to F12 as a second page of it.
                KeyPages(gap: metrics.keyGap, height: metrics.keyBlockHeight, under: metrics.underKeys ?? metrics.rowGap) { turn in
                    ownRows(action: (PhoneKeyRow.Copy.show(.functions), turn))
                } functions: { turn in
                    functionRows(action: (PhoneKeyRow.Copy.show(.modifiers), turn))
                }
            } else {
                ownRows()
            }
        }
        // A switch of the row's turned on or off with a cap held (another finger in Settings): the row it was in has
        // gone, and no release comes from it, so it comes up here.
        .onChange(of: [arrowKeys, functionKeys, standardFunctionKeys, macTakesSpecialKeys]) { _, _ in cancelArrowScrub(); heldCap.releaseAll().forEach(send); stopFunctions() }
        // The same as Mic, Sound or Camera comes or goes (the Mac's switch, Sound Key), which may lay the row out afresh; a modifier's hold too.
        .onChange(of: toggles) { _, _ in cancelArrowScrub(); heldCap.releaseAll().forEach(send); stopHolds(); stopFunctions(); stopOwn() }
        // The Mac does other keys now (it was locked, a switch there), which come or go in a row of one's own.
        .onChange(of: mac.offered) { _, _ in if own != nil { cancelArrowScrub(); heldCap.releaseAll().forEach(send); stopHolds(); stopFunctions(); stopOwn() } }
        // The row changed in Settings, or another key's place taken: the same.
        .onChange(of: own) { _, _ in cancelArrowScrub(); heldCap.releaseAll().forEach(send); stopHolds(); stopFunctions(); stopOwn() }
        .frame(height: metrics.keyBlockHeight)
        .background {
            if tourReads { GeometryReader { geo in Color.clear.preference(key: TourKeyRowKey.self, value: tourSays(width: geo.size.width)) } }
        }
        // Gone from the screen (a turn, the stream's end) with a cap held: no release comes, so it
        // comes up here, and a modifier's hold under way locks nothing; and hidden under the key row
        // alone, whose caps are now the ones to touch.
        .onDisappear { cancelArrowScrub(); heldCap.releaseAll().forEach(send); stopHolds(); stopFunctions(); stopOwn() }
        .onChange(of: hidden) { _, now in if now { cancelArrowScrub(); heldCap.releaseAll().forEach(send); stopHolds(); stopFunctions(); stopOwn() } }
        #if DEBUG
        .onAppear(perform: showPreset)
        .onAppear(perform: runInputTest)
        #endif
    }

    /// What the row has at `width`, for the tour's words: whether there is more of it than shows, and Mic and Camera.
    private func tourSays(width: CGFloat) -> TourKeyRow {
        guard !hidden else { return TourKeyRow() }
        if let own {
            let here = here, has = Set(own.all.filter { !here.hides($0) }.map(\.key))
            return TourKeyRow(pages: own.fit(width: width, lines: metrics.splitKeys ? 2 : 1, hidden: here.hides).pages.count > 1,
                              mic: has.contains("mic"), camera: has.contains("cam"))
        }
        let pages: Bool
        if keys == .phone, PhoneKeyRow.scrolls(toggles: toggles, arrowKeys: arrowKeys, functionKeys: functionKeys) {
            pages = !PhoneKeyRow.Strip(rowWidth: width, gap: PhoneKeyRow.gap(rowWidth: width, gap: metrics.keyGap, groups: groups), groups: groups).still
        } else if keys == .full, !toggles.isEmpty, !metrics.splitKeys {
            pages = !PhoneKeyRow.Pinned(rowWidth: width, gap: metrics.keyGap,
                                        groups: PhoneKeyRow.halves(toggles: toggles, spotlight: showSpotlight, functionKeys: functionKeys)).strip.still
        } else {
            pages = keys == .full && functionKeys
        }
        return TourKeyRow(pages: pages, mic: toggles.contains(.microphone), camera: toggles.contains(.camera))
    }

    /// The caps of `groups` in one line that slides where they do not all fit (PhoneKeyRow.Strip).
    private func strip(_ groups: [PhoneKeyRow.Group]) -> some View {
        GeometryReader { geo in
            let gap = PhoneKeyRow.gap(rowWidth: geo.size.width, gap: metrics.keyGap, groups: groups)
            slides(PhoneKeyRow.Strip(rowWidth: geo.size.width, gap: gap, groups: groups))
        }
            .frame(height: metrics.capHeight)
    }

    /// `strip`; where every cap is in view it stands still, no scroll view around it, so a cap's press begins as the finger lands,
    /// as in the row without a toggle (PhoneKeyRow.Strip.still).
    @ViewBuilder private func slides(_ strip: PhoneKeyRow.Strip, dotsShift: CGFloat = 0) -> some View {
        if strip.still {
            HStack(spacing: strip.gap) {
                ForEach(strip.caps, id: \.self) { key(Self.key($0)).frame(width: strip.capWidth, height: metrics.capHeight) }
            }
        } else {
            PhoneKeyStrip(strip: strip, height: metrics.capHeight, under: metrics.underKeys ?? metrics.rowGap, dotsShift: dotsShift) { key(Self.key($0)) }
        }
    }

    /// The halves' line that slides, and Keyboard after it, always there (PhoneKeyRow.Pinned).
    private func pinned(_ groups: [PhoneKeyRow.Group]) -> some View {
        GeometryReader { geo in
            let pinned = PhoneKeyRow.Pinned(rowWidth: geo.size.width, gap: metrics.keyGap, groups: groups), row = pinned.strip
            HStack(spacing: row.gap) {
                // Its dots under the middle of the whole row, Keyboard with it (PhoneKeyRow.Pinned.dotsShift).
                slides(row, dotsShift: pinned.dotsShift).frame(width: row.rowWidth)
                key(.keyboard).frame(width: row.capWidth, height: metrics.capHeight)
            }
        }
        .frame(height: metrics.capHeight)
    }

    /// The row's own caps; in the split row (an iPad window narrower than 600 pt) Mic and Camera right after shift, in its
    /// first line, which slides by itself where they do not fit beside the six (Slide Over).
    @ViewBuilder private func ownRows(action: (name: String, perform: () -> Void)? = nil) -> some View {
        if metrics.splitKeys, !toggles.isEmpty, let second = rows.dropFirst().first {
            VStack(spacing: metrics.keyRowGap) {
                strip([.modifiers, .toggles(toggles)])
                capRows([second], action: action)
            }
        } else {
            capRows(rows, action: action)
        }
    }

    /// Rows of equal caps. `action`: VoiceOver's on every one of them, to the row's other page.
    private func capRows(_ rows: [[KeyRowCap]], action: (name: String, perform: () -> Void)? = nil) -> some View {
        VStack(spacing: metrics.keyRowGap) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: metrics.keyGap) {
                    ForEach(rows[row].indices, id: \.self) { index in
                        key(rows[row][index]).modifier(NamedAction(action: action))
                    }
                }
                .frame(height: metrics.capHeight)
            }
        }
    }

    /// F1 to F12's page: Keyboard after the last of them, where and as wide as the row's own page has it
    /// (PhoneKeyRow.FunctionLine), so the slide between the two leaves it in its corner.
    private func functionRows(action: (name: String, perform: () -> Void)) -> some View {
        let lines = split(Self.functions), last = lines.last ?? [], own = rows.last?.count ?? last.count
        return VStack(spacing: metrics.keyRowGap) {
            ForEach(lines.indices.dropLast(), id: \.self) { capRows([lines[$0]], action: action) }
            GeometryReader { geo in
                let line = PhoneKeyRow.FunctionLine(rowWidth: geo.size.width, gap: metrics.keyGap, own: own, count: last.count)
                HStack(spacing: line.gap) {
                    ForEach(last.indices, id: \.self) { index in
                        key(last[index]).modifier(NamedAction(action: action)).frame(width: line.cap)
                    }
                    key(.keyboard).modifier(NamedAction(action: action)).frame(width: line.keyboard)
                }
            }
            .frame(height: metrics.capHeight)
        }
    }

    private func cancelArrowScrub() {
        scrubHoldTask?.cancel()
        scrubHoldTask = nil
        activeArrowCap = nil
        applyScrub(arrowScrub.cancel())
    }

    private func applyScrub(_ result: ArrowScrub.StepResult) {
        result.events.forEach(send)
        if result.spendsLatch { spendLatch() }
        if result.ticks > 0 {
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastScrubHapticAt >= 0.018 {
                lastScrubHapticAt = now
                UISelectionFeedbackGenerator().selectionChanged()
            }
        }
    }

    @ViewBuilder func key(_ key: KeyRowCap) -> some View {
        switch key {
        case .press(let title, let usage, let label):
            cap(open: false, label: label, largeContent: title, held: capsHold ? { touch(usage, down: $0) } : nil,
                action: { activate(usage) }) { text(title) }
        case .arrow(let symbol, let usage, let label):
            if keys == .full {
                scrubArrowCap(symbol: symbol, usage: usage, label: label)
            } else {
                cap(open: false, label: label, held: capsHold ? { touch(usage, down: $0) } : nil, action: { activate(usage) }) {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.text)
                }
            }
        case .modifier(let title, let flag, let label):
            latchKey(key, title, flag, label: label)
        case .keyboard:
            cap(open: keyboardShown,
                label: keyboardShown ? String(localized: "Hide the keyboard") : String(localized: "Show the keyboard"),
                action: { tap(key) }) {
                Image(systemName: "keyboard")
                    .font(.system(size: 20))
                    .foregroundStyle(keyboardShown ? Palette.accent : Palette.text)
            }
        case .spotlight:
            cap(open: false, label: String(localized: "Open Spotlight on the Mac"), action: { tap(key) }) {
                Image(systemName: Spotlight.symbol)
                    .font(.system(size: 19))
                    .foregroundStyle(Palette.text)
            }
        case .function(let function): functionCap(function)
        case .toggle(.sound): soundCap(share.sound ?? .off)
        case .toggle(let toggle): toggleCap(toggle)
        case .own: EmptyView()     // drawn by ownKey, which draws with this: neither type can hold the other
        }
    }

    /// Mic or Camera: this device's Share Microphone or Share Camera, lit while it is on. Its state is the switch's alone, in
    /// the row's own colours: that the Mac uses it now is iOS's dot to say (Noah, 2026-12-23). A tap turns the switch, as in
    /// Settings; it sends the Mac no key and leaves what is latched as it is. Flip is a button, never lit: Camera: Front | Back,
    /// the other one; grey, with no press, while Share Camera is off (PhoneKeyRow.live), its place in the row the same.
    private func toggleCap(_ toggle: PhoneKeyRow.Toggle) -> some View {
        let on = share.on.contains(toggle), live = share.live(toggle)
        return cap(open: on, label: share.label(toggle), largeContent: PhoneKeyRow.Copy.word(toggle), action: { share.tap(toggle) }) {
            toggleFace(ShareKeys.symbol(toggle, on: on), PhoneKeyRow.Copy.word(toggle), tint: on ? Palette.accent : nil)
                .opacity(live ? 1 : TextScaleControl.unavailableOpacity)     // as Aa while nothing streams that it could size
        }
        .disabled(!live)     // VoiceOver: "dimmed"
        .accessibilityHint(live ? "" : PhoneKeyRow.Copy.flipWaits)
        .accessibilityAddTraits(toggle == .flip ? [] : .isToggle)
        .accessibilityValue(share.value(toggle))
        .accessibilityInputLabels([share.label(toggle), PhoneKeyRow.Copy.word(toggle)])
    }

    /// A toggle's symbol over its word: `tint` both, or the row's own text and grey.
    func toggleFace(_ symbol: String, _ word: String, tint: Color?) -> some View {
        ZStack {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(tint ?? Palette.text)
                .offset(y: -6.5)
            Text(word)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(tint ?? Palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(PhoneKeyRow.wordShrink)
                .padding(.horizontal, PhoneKeyRow.wordAir)     // never from edge to edge of a narrow cap
                .offset(y: 12)
        }
    }

    /// Sound (SoundKey): a tap mutes this device, or brings the sound back; press and hold opens iOS's own menu with this device's
    /// Mute and Send Audio, the Mac's for every connected device. The menu and the tap are one control's, so the finger that
    /// opened the menu taps nothing as it lifts, and a slide of the row opens none. No large look on a long press at the
    /// accessibility text sizes, as the row's other caps have: the menu is what a hold shows, in the person's own text size.
    private func soundCap(_ state: SoundKey.State) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous), look = SoundKey.look(state)
        return Menu {
            SoundMenu(share: share)
        } label: {
            toggleFace(SoundKey.symbol(state), SoundKey.Copy.word(state),
                       tint: look == .lit ? Palette.accent : look == .warning ? .orange : nil)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(shape.fill(look == .lit ? Palette.controlOpen : Palette.control))
                .contentShape(shape)
        } primaryAction: {
            share.tap(.sound)
        }
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel(share.label(.sound))
        .accessibilityValue(share.value(.sound))
        .accessibilityAddTraits(state == .failed ? [] : .isToggle)
        .accessibilityInputLabels([share.label(.sound), PhoneKeyRow.Copy.word(.sound), SoundKey.Copy.word(state)])
        .accessibilityActions {
            Button(SoundKey.Copy.sendAction(on: share.sendsSound)) { share.sendSound(!share.sendsSound) }
        }
    }

    // MARK: F1 to F12

    /// One of F1 to F12: its icon over its name, the brighter of the two what a tap presses (FunctionKey.presses). Held, the
    /// cap lights as the other one goes out.
    private func functionCap(_ key: FunctionKey) -> some View {
        let presses = FunctionKey.presses(macTakes: macTakesSpecialKeys, standard: standardFunctionKeys)
        let lit = functionsHeld.contains(key)
        return cap(open: lit, label: key.label(tap: presses.tap), largeContent: "\(key.name), \(key.action)", lit: lit,
                   held: capsHold ? { functionTouch(key, presses, down: $0) } : nil,
                   action: { functionActivated(key, presses) }) {
            FunctionCapFace(key: key, tap: presses.tap, lit: lit)
        }
        .accessibilityActions {
            if let other = presses.hold {
                Button(key.otherAction(other)) { sendFunction(FunctionCaps.press(key, other, latched: latched)) }
            }
        }
    }

    /// A finger landed on a function cap, or left it (FunctionCaps): landed, its hold's timer starts. For a Mac that takes
    /// only the plain F keys, the cap is escape's: its key down as long as the finger is on it.
    private func functionTouch(_ key: FunctionKey, _ presses: (tap: FunctionKey.Press, hold: FunctionKey.Press?), down: Bool) {
        guard let hold = presses.hold else { touch(key.usage, down: down); return }
        functionTimers[key]?.cancel()
        functionTimers[key] = nil
        guard down else {
            let ups = functionCaps.touchUp(key, at: ProcessInfo.processInfo.systemUptime)
            note("\(key.name)'s press ended", ups)
            ups.forEach(send)
            functionsHeld.remove(key)
            return
        }
        let touch = functionCaps.touchDown(key)
        note("\(key.name)'s press began")
        functionTimers[key] = Task { @MainActor in
            try? await Task.sleep(for: .seconds(FunctionCaps.holdSeconds))
            guard !Task.isCancelled, let events = functionCaps.holdElapsed(key, touch: touch, press: hold, latched: latched) else { return }
            functionsHeld.insert(key)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()     // an iPhone's, as a modifier's lock has it
            note("\(key.name) held", events)
            sendFunction(events)
        }
    }

    /// A function cap's own action: a tap, or the end of a hold (FunctionCaps.activated).
    private func functionActivated(_ key: FunctionKey, _ presses: (tap: FunctionKey.Press, hold: FunctionKey.Press?)) {
        guard presses.hold != nil else { activate(key.usage); return }
        functionsHeld.remove(key)
        let events = functionCaps.activated(key, press: presses.tap, latched: latched, at: ProcessInfo.processInfo.systemUptime)
        note("\(key.name)'s action", events)
        sendFunction(events)
    }

    private func sendFunction(_ events: [InputEvent]) {
        events.forEach(send)
        if FunctionCaps.spendsLatch(events) { spendLatch() }
    }

    /// Every hold on a function cap stopped, and an F key one has down let go.
    private func stopFunctions() {
        functionTimers.values.forEach { $0.cancel() }
        functionTimers = [:]
        functionsHeld = []
        functionCaps.releaseAll().forEach(send)
    }

    /// A finger landed on escape, tab or an arrow, or left it (HeldCap): its key down with what is
    /// latched, which is spent, or its key up.
    func touch(_ usage: UInt16, down: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        guard down else {
            let ups = heldCap.touchUp(usage, at: now)
            note("key \(usage)'s press ended", ups)
            ups.forEach(send)
            return
        }
        let events = heldCap.touchDown(usage, latched: latched, at: now)
        note("key \(usage)'s press began", events)
        events.forEach(send)
        if HeldCap.spendsLatch(events) { spendLatch() }
    }

    /// Escape's, tab's or an arrow's action: nothing after a finger's touch (its key went down and up
    /// with it; or its up, if the press's end was not told yet); from a quick tap in a row that slides, whose
    /// press is told after it (`HeldCap.latePress`), from VoiceOver, Switch Control, Voice Control or a
    /// keyboard, or where the caps do not hold (`capsHold`), the whole press, as `tap`.
    func activate(_ usage: UInt16) {
        let events = heldCap.activated(usage, latched: latched, at: ProcessInfo.processInfo.systemUptime)
        note("key \(usage)'s action", events)
        events.forEach(send)
        if HeldCap.spendsLatch(events) { spendLatch() }
    }

    /// DEBUG `-SillKeyRowLog 1`: a console line for each thing a held cap is told (its press begun, its press ended, its
    /// action), in the order told, with what is latched and locked then and what the cap sends for it.
    func note(_ told: @autoclosure () -> String, _ events: [InputEvent] = []) {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "SillKeyRowLog") else { return }
        let sent = events.map { event -> String in
            switch event {
            case .key(let usage, let down, let modifiers): return "\(usage)\(down ? "↓" : "↑")/\(modifiers)"
            case .specialKey(let name, let modifiers): return "\(name)/\(modifiers)"
            case .combination(let character, let modifiers): return "\(character)/\(modifiers)"
            default: return "?"
            }
        }
        print(String(format: "keyrow: %.3f ", ProcessInfo.processInfo.systemUptime) + told()
              + "; latched \(latched.rawValue), locked \(locked.rawValue); sends [\(sent.joined(separator: " "))]")
        #endif
    }

    /// What a tap on each cap does (escape, tab and the arrows: a whole press at once, as an assistive
    /// technology's activation sends it).
    private func tap(_ key: KeyRowCap) {
        switch key {
        case .press(_, let usage, _), .arrow(_, let usage, _):
            press(usage)
        case .modifier(_, let flag, _):
            // The release after a hold that locked the cap is the hold's own, not a tap (ModifierHold).
            let isTap = modifierHold.activated(flag, at: ProcessInfo.processInfo.systemUptime)
            note("modifier \(flag.rawValue)'s action, " + (isTap ? "a tap" : "its hold's end"))
            guard isTap else { return }
            (latched, locked) = ModifierLock.tapped(flag, latched: latched, locked: locked)
        case .keyboard:
            toggleKeyboard()
        case .spotlight:
            // Latched modifiers do not join ⌘Space, but the tap still spends them.
            Spotlight.press(send: send)
            spendLatch()
        case .function(let function):
            functionActivated(function, FunctionKey.presses(macTakes: macTakesSpecialKeys, standard: standardFunctionKeys))
        case .toggle(let toggle):
            share.tap(toggle)
        case .own: break     // its own cap acts (ownKey)
        }
    }

    // MARK: Caps

    /// `largeContent`: the cap's text, which the phone's caps (fixed in size, as the row is) show
    /// large on a long press at the accessibility text sizes. `held`: told when a finger's press on the
    /// cap begins and ends (escape, tab and the arrows: HeldCap); the other caps act on their tap alone.
    @ViewBuilder
    func cap<Content: View>(open: Bool, label: String, largeContent: String? = nil, lit: Bool = false,
                                    held: ((Bool) -> Void)? = nil,
                                    action: @escaping () -> Void,
                                    @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let base = Button(action: action) {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(shape.fill(open ? Palette.controlOpen : Palette.control))
                .contentShape(shape)
        }
        let button = Group {
            if let held {
                base.buttonStyle(HeldCapStyle(pressed: held, lit: lit))
            } else {
                base.buttonStyle(.plain)
            }
        }
        .accessibilityLabel(label)
        if keys == .phone, let largeContent {
            button.accessibilityShowsLargeContentViewer { Text(largeContent) }
        } else {
            button
        }
    }

    /// An arrow cap that taps once, holds to repeat when stationary, and turns into a continuous 2D
    /// haptic cursor trackpad the moment the finger slides across it (`ArrowScrub`). Uses a UIKit touch
    /// surface (`ArrowScrubCap`) so Control Center / Screen Recording interruptions always deliver
    /// `touchesCancelled` cleanly without wedging SwiftUI's `DragGesture`.
    @ViewBuilder
    private func scrubArrowCap(symbol: String, usage: UInt16, label: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let active = activeArrowCap == usage
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(active && arrowScrub.isScrubbing ? Palette.accent : Palette.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(shape.fill(active ? Palette.controlOpen : Palette.control))
            .opacity(active && !arrowScrub.isScrubbing ? 0.65 : 1)
            .overlay {
                ArrowScrubCap(
                    label: label,
                    onBegin: { point, time in
                        heldCap.releaseAll().forEach(send)
                        activeArrowCap = usage
                        applyScrub(arrowScrub.begin(cap: usage, at: point, time: time, latched: latched))
                        scrubHoldTask?.cancel()
                        scrubHoldTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: UInt64(ArrowScrub.holdDelay * 1_000_000_000))
                            guard !Task.isCancelled, activeArrowCap == usage else { return }
                            let firedAt = max(ProcessInfo.processInfo.systemUptime, time + ArrowScrub.holdDelay)
                            applyScrub(arrowScrub.holdReady(at: firedAt))
                        }
                    },
                    onMove: { point, time in
                        guard activeArrowCap == usage else { return }
                        let res = arrowScrub.move(to: point, time: time)
                        if arrowScrub.isScrubbing { scrubHoldTask?.cancel(); scrubHoldTask = nil }
                        applyScrub(res)
                    },
                    onEnd: { point, time in
                        guard activeArrowCap == usage else { return }
                        scrubHoldTask?.cancel()
                        scrubHoldTask = nil
                        activeArrowCap = nil
                        applyScrub(arrowScrub.end(at: point, time: time))
                    },
                    onCancel: {
                        guard activeArrowCap == usage else { return }
                        cancelArrowScrub()
                    },
                    onActivate: {
                        activate(usage)
                    }
                )
            }
            .clipShape(shape)
    }

    func text(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Palette.text)
    }

    /// A latching modifier: it stays lit until something uses it, or until it is tapped again. With Hold
    /// to Lock Modifiers on (`holdToLock`), held for `ModifierLock.holdSeconds` it locks (a small lock on
    /// the cap) and stays lit through every use until it is tapped (#268). Where a long press shows the
    /// cap large (`capsHold`) the hold is that look's; the lock is then the accessibility action, as it is
    /// for anyone who cannot hold a cap. With the switch off the cap is a tap alone, as before the lock.
    private func latchKey(_ key: KeyRowCap, _ title: String, _ flag: KeyModifiers, label: String) -> some View {
        let isLocked = locked.contains(flag)
        let on = latched.contains(flag)
        return cap(open: on,
                   label: ModifierLock.Copy.capLabel(label, latched: on, locked: isLocked),
                   largeContent: title, held: holdToLock && capsHold ? { modifierTouch(flag, down: $0) } : nil,
                   action: { tap(key) }) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(on ? Palette.accent : Palette.text)
                .overlay(alignment: .topTrailing) {
                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Palette.accent)
                            .offset(x: 9, y: -6)
                            .accessibilityHidden(true)
                    }
                }
        }
        .accessibilityActions {
            if holdToLock, !isLocked { Button(ModifierLock.Copy.lockAction) { lock(flag) } }
        }
    }

    /// A finger landed on a modifier's cap, or left it (ModifierHold): landed, its hold's timer starts, and
    /// locks the modifier at `ModifierLock.holdSeconds` if that finger is still on the cap; left, the timer
    /// stops. Each cap's timer on its own, so a finger on another cap neither stops nor ends this one's.
    private func modifierTouch(_ flag: KeyModifiers, down: Bool) {
        lockTimers[flag.rawValue]?.cancel()
        lockTimers[flag.rawValue] = nil
        guard down else {
            modifierHold.touchUp(flag, at: ProcessInfo.processInfo.systemUptime)
            note("modifier \(flag.rawValue)'s press ended")
            return
        }
        let touch = modifierHold.touchDown(flag)
        note("modifier \(flag.rawValue)'s press began")
        lockTimers[flag.rawValue] = Task { @MainActor in
            try? await Task.sleep(for: .seconds(ModifierLock.holdSeconds))
            guard !Task.isCancelled, modifierHold.holdElapsed(flag, touch: touch) else { return }
            lock(flag)
        }
    }

    /// Every hold under way stopped (the row gone from the screen, or hidden under the row alone): none
    /// locks, and a finger still on a cap there is no longer one this row hears lift.
    func stopHolds() {
        lockTimers.values.forEach { $0.cancel() }
        lockTimers = [:]
        modifierHold = ModifierHold()
    }

    /// `flag` locked, with a tap of the Taptic Engine where there is one (an iPhone's) the first time.
    private func lock(_ flag: KeyModifiers) {
        if !locked.contains(flag) { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        (latched, locked) = ModifierLock.held(flag, latched: latched, locked: locked)
        note("modifier \(flag.rawValue) locks")
    }

    /// escape, tab and the arrows: down and up, carrying whatever is latched, and the latch is
    /// spent — ⌥← is one tap on opt then one on the left arrow.
    private func press(_ usage: UInt16) {
        KeyChord.press(usage, with: latched).forEach(send)
        spendLatch()
    }

    /// A key has used what is latched: a tapped modifier is gone, a locked one stays (ModifierLock).
    func spendLatch() { latched = ModifierLock.spent(locked: locked) }

    #if DEBUG
    /// DEBUG `-SillInputTest 1` (ContentView's contract), the key row's half: once per launch, taps
    /// cmd, esc, shift and ctrl through `tap`, as the caps do, 1.0, 1.4, 1.8 and 2.0 s after the row
    /// shows: ⌘esc goes out and spends the ⌘ latch, and shift and ctrl stay latched for the
    /// trackpad's tap (TrackpadSurface's half).
    private func runInputTest() {
        guard InputTest.claim("key row") else { return }
        for (time, title) in [(1.0, "cmd"), (1.4, "esc"), (1.8, "shift"), (2.0, "ctrl")] {
            DispatchQueue.main.asyncAfter(deadline: .now() + time) {
                guard let key = shown.first(where: { $0.title == title }) else {
                    print("input test: no \(title) cap in this key row"); return
                }
                tap(key)
                print("input test: the key row's \(title) tapped; latched now " + InputTest.describe(latched))
            }
        }
    }
    #endif
}

/// Where the Keyboard toggle is, in the stream screen's space (TourSpace), for the clipboard's chip to keep
/// clear of it (DuoPosture.clipboardChipMaxWidth); nil while it is not shown.
struct KeyboardToggleFrameKey: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) { value = nextValue() ?? value }
}

private struct KeyboardToggleFrame: View {
    var body: some View {
        GeometryReader { g in Color.clear.preference(key: KeyboardToggleFrameKey.self, value: g.frame(in: .named(TourSpace.name))) }
    }
}

/// Direct UIKit touch surface for an arrow cap (`ArrowScrub`): tracks a single finger from `touchesBegan`
/// through `touchesMoved`, `touchesEnded` and `touchesCancelled` in window coordinates so a cancelled press
/// always releases any held chord cleanly.
private struct ArrowScrubCap: UIViewRepresentable {
    let label: String
    var onBegin: (CGPoint, Double) -> Void
    var onMove: (CGPoint, Double) -> Void
    var onEnd: (CGPoint, Double) -> Void
    var onCancel: () -> Void
    var onActivate: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        view.isExclusiveTouch = true
        view.isAccessibilityElement = true
        view.accessibilityTraits = .button
        return view
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        uiView.accessibilityLabel = label
        uiView.onBegin = onBegin
        uiView.onMove = onMove
        uiView.onEnd = onEnd
        uiView.onCancel = onCancel
        uiView.onActivate = onActivate
    }

    final class TouchView: UIView {
        var onBegin: ((CGPoint, Double) -> Void)?
        var onMove: ((CGPoint, Double) -> Void)?
        var onEnd: ((CGPoint, Double) -> Void)?
        var onCancel: (() -> Void)?
        var onActivate: (() -> Void)?
        private weak var tracked: UITouch?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard tracked == nil, let touch = touches.first else { return }
            tracked = touch
            onBegin?(touch.location(in: nil), touch.timestamp)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let tracked, touches.contains(tracked) else { return }
            onMove?(tracked.location(in: nil), tracked.timestamp)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let tracked, touches.contains(tracked) else { return }
            self.tracked = nil
            onEnd?(tracked.location(in: nil), tracked.timestamp)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let tracked, touches.contains(tracked) else { return }
            self.tracked = nil
            onCancel?()
        }

        override func accessibilityActivate() -> Bool {
            onActivate?()
            return true
        }
    }
}

/// The phone's key row with Arrow Keys (#287, PR #315 by oyyblin) or Function Keys (#297) on: every cap in one row that
/// slides sideways, as the thumbnails above it do, laid out by `PhoneKeyRow.Strip`: as many whole caps as fit at 44 pt or
/// wider are a page, but no page ends among the four arrows, and it moves by whole pages (`SlidingKeys`). Its room is the row's 44 pt as before, so nothing else on
/// the screen moves (PhonePortraitLayout's `keys`). A cap goes down only once the scroll view has let the touch be a press, so
/// a slide that starts on a cap should slide and send nothing; a quick tap has lifted by then, so its action is told before its
/// press, and is one press all the same (HeldCap's `latePress`). VoiceOver:
/// every cap's actions ("Show the arrow keys") take the row to each of its other groups, and VoiceOver to its first cap
/// (#293's action). The halves' one line with Mic or Camera is the same strip. DEBUG: `-SillKeyScroll
/// toggles|arrows|functions|end|<page, from 1>` starts it there.
private struct PhoneKeyStrip<Cap: View>: View {
    let strip: PhoneKeyRow.Strip
    let height: CGFloat
    let under: CGFloat
    /// The dots' place right of this line's middle (SlidingKeys).
    var dotsShift: CGFloat = 0
    @ViewBuilder let cap: (PhoneKeyRow.Cap) -> Cap

    /// The cap VoiceOver's action puts VoiceOver on (PhoneKeyRow.Strip.reach).
    @AccessibilityFocusState private var focus: PhoneKeyRow.Cap?

    var body: some View {
        let caps = strip.caps
        SlidingKeys(rests: strip.rests, firsts: strip.firsts, content: strip.content, rowWidth: strip.rowWidth, height: height,
                    under: under, dotsShift: dotsShift, start: Self.start(strip), holds: { strip.page(keeping: $0) }) { page, turn in
            let offered = strip.offered(page: page)
            HStack(spacing: strip.gap) {
                ForEach(Array(caps.enumerated()), id: \.element) { index, one in
                    cap(one)
                        .frame(width: strip.width(at: index), height: height)
                        .accessibilityFocused($focus, equals: one)
                        .accessibilityActions {
                            ForEach(offered, id: \.self) { group in
                                Button(PhoneKeyRow.Copy.show(group)) {
                                    guard let reach = strip.reach(group, from: page) else { return }
                                    turn(reach.page)
                                    focus = caps[reach.cap]
                                }
                            }
                        }
                        .id(one)
                }
            }
            // The last page as wide as the others, whatever it holds, so that it too begins at the row's leading edge.
            .frame(width: strip.content, alignment: .leading)
        }
        .frame(height: height)
    }

    private static func start(_ strip: PhoneKeyRow.Strip) -> Int? {
        #if DEBUG
        let word = UserDefaults.standard.string(forKey: "SillKeyScroll")
        switch word {
        case "arrows"?: return strip.reach(.arrows, from: 0)?.page
        case "functions"?: return strip.reach(.functions, from: 0)?.page
        case "toggles"?:
            return strip.groups.first { if case .toggles = $0 { return true } else { return false } }.flatMap { strip.reach($0, from: 0)?.page }
        case "end"?: return strip.stops.count - 1
        default: return word.flatMap(Int.init).map { min(max(1, $0), strip.stops.count) - 1 }
        }
        #else
        return nil
        #endif
    }
}

/// The halves' key row with Function Keys on (#297): the row as it is without, and F1 to F12 as a second page as wide
/// (PhoneKeyRow.Pages), in as many rows (an iPad window's split row has two of six). `first` and `functions` are handed the
/// step to the other page, for VoiceOver's action on their caps. DEBUG: `-SillKeyScroll functions|end|2` starts it there.
private struct KeyPages<First: View, Functions: View>: View {
    let gap: CGFloat
    let height: CGFloat
    let under: CGFloat
    @ViewBuilder let first: (_ turn: @escaping () -> Void) -> First
    @ViewBuilder let functions: (_ turn: @escaping () -> Void) -> Functions

    var body: some View {
        GeometryReader { geo in
            let pages = PhoneKeyRow.Pages(rowWidth: geo.size.width, gap: gap), firsts = PhoneKeyRow.Pages.firsts
            SlidingKeys(rests: pages.rests, firsts: firsts, content: 2 * geo.size.width + gap, rowWidth: geo.size.width, height: height,
                        under: under, start: Self.start, holds: PhoneKeyRow.Pages.page(of:)) { _, turn in
                HStack(spacing: gap) {
                    first { turn(1) }.frame(width: geo.size.width, height: height).id(firsts[0])
                    functions { turn(0) }.frame(width: geo.size.width, height: height).id(firsts[1])
                }
            }
        }
        .frame(height: height)
    }

    private static var start: Int? {
        #if DEBUG
        return ["functions", "end", "2"].contains(UserDefaults.standard.string(forKey: "SillKeyScroll") ?? "") ? 1 : nil
        #else
        return nil
        #endif
    }
}

/// The key first on the key row's page, kept while the stream screen is up (StreamScreen): a turn of the device or a fold of
/// the iPhone Duo makes another row, and that one starts on the page with this key. Read and written on the main thread;
/// nothing is drawn from it.
final class KeyRowPlace {
    var key: PhoneKeyRow.Cap?
}

private struct KeyRowPlaceKey: EnvironmentKey { static let defaultValue: KeyRowPlace? = nil }

extension EnvironmentValues {
    var keyRowPlace: KeyRowPlace? {
        get { self[KeyRowPlaceKey.self] }
        set { self[KeyRowPlaceKey.self] = newValue }
    }
}

/// A key row that slides sideways and rests only at `rests`, a page each, where every cap in view is whole: one of them a
/// slide (PhoneKeyRow.turned). The caps cut at its edges fade while it moves (PhoneKeyRow.moving), and a dot for each page
/// stands in the room under it, the one it is on or going to lit (PhoneKeyRow.Paging). After a change of its width or its
/// caps it is on the page with the cap that was first when a person last turned it (`holds`). With Reduce Motion a page
/// changes at once. `keys` is handed the page and the step to another.
struct SlidingKeys<Content: View>: View {
    let rests: [CGFloat]
    /// Each page's first cap, which is the id of a view of `keys` that begins there.
    let firsts: [PhoneKeyRow.Cap]
    /// How wide `keys` are, all pages of them, and the row they slide under.
    let content: CGFloat
    let rowWidth: CGFloat
    let height: CGFloat
    let under: CGFloat
    /// How far right of its own middle the dots stand: 0 where this is the whole row, and half of what stands still beside
    /// it where a cap does (the halves' Keyboard, PhoneKeyRow.Pinned.dotsShift), so they are under the row's middle.
    var dotsShift: CGFloat = 0
    /// The page it starts on, for a photo; nil for the one the person left (KeyRowPlace), else the first.
    let start: Int?
    /// The page a cap is on, or the one next to it in the order where the row has not that cap.
    let holds: (PhoneKeyRow.Cap) -> Int
    @ViewBuilder let keys: (_ page: Int, _ turn: @escaping (Int) -> Void) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.keyRowPlace) private var place

    /// Where the row is, told by the scroll view as it slides; the main thread's alone. Not state: it changes with every
    /// frame of a slide, and only `Look` is drawn from.
    final class Slide {
        var paging = PhoneKeyRow.Paging()
        /// The first cap of the page a person last turned to: a new width or other caps move the row to its page and leave
        /// it as it is, so a fold there and back ends where it began.
        var key: PhoneKeyRow.Cap?
        /// The pages' places it was last taken to one of: while they are others, the row is being laid out afresh and no
        /// finger's slide ends.
        var rests: [CGFloat] = []
    }
    private struct Look: Equatable {
        var dot = 0
        /// In twentieths, so a slide redraws the row only near a rest.
        var fade: CGFloat = 0
    }
    /// What a change of the row is: its pages' places, or their caps.
    private struct Shape: Equatable {
        let rests: [CGFloat], firsts: [PhoneKeyRow.Cap]
    }
    @State private var slide = Slide()
    @State private var look = Look()

    private var rightToLeft: Bool { layoutDirection == .rightToLeft }
    /// How far the row has slid from its start, for its caps' left edge `x` left of the row's, and back.
    private func mirrored(_ x: CGFloat) -> CGFloat {
        PhoneKeyRow.mirrored(x, content: content, rowWidth: rowWidth, rightToLeft: rightToLeft)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                keys(min(look.dot, rests.count - 1)) { page in
                    turned(to: page)
                    show(page, proxy)
                }
                .onGeometryChange(for: CGFloat.self, of: { -$0.frame(in: .named("keyRow")).minX }, action: { x in
                    slide.paging.moved(mirrored(x), rests: rests)
                    redraw()
                })
            }
            .coordinateSpace(name: "keyRow")          // the scroll view's own, which the caps' place is read in
            .scrollTargetBehavior(KeyRowSnap(slide: slide, rests: rests, reduceMotion: reduceMotion, mirrored: mirrored) { page in
                turned(to: page)
                if reduceMotion { DispatchQueue.main.async { show(page, proxy) } }
            })
            .mask { edges }
            .onAppear {
                if slide.key == nil { slide.key = place?.key }
                slide.rests = rests
                guard let page = slide.key.map(holds) ?? start, page > 0 else { return }
                DispatchQueue.main.async { show(page, proxy) }
            }
            // Another width (a turn, a fold, an iPad's window), or caps come or gone (a switch in Settings; Mic, or Camera and
            // Flip, as the Mac's own switch turns; never a tap in the row): the page with the cap that was first.
            .onChange(of: Shape(rests: rests, firsts: firsts)) { _, _ in
                let page = slide.key.map(holds) ?? start ?? 0
                slide.paging.go(page, rests: rests)
                redraw()
                DispatchQueue.main.async { show(page, proxy) }
            }
        }
        .frame(height: height)
        .overlay(alignment: .bottom) {
            KeyRowDots(count: rests.count, lit: look.dot)
                .offset(x: rightToLeft ? -dotsShift : dotsShift, y: (under + KeyRowDots.dot) / 2)
        }
    }

    /// A person turned the row to `page`: its first cap is the one to keep in view from now on.
    private func turned(to page: Int) {
        guard firsts.indices.contains(page) else { return }
        slide.key = firsts[page]
        place?.key = firsts[page]
    }

    private func show(_ page: Int, _ proxy: ScrollViewProxy) {
        guard firsts.indices.contains(page) else { return }
        slide.rests = rests
        slide.paging.go(page, rests: rests)
        proxy.scrollTo(firsts[page], anchor: .leading)
        redraw()
    }

    private func redraw() {
        let now = Look(dot: slide.paging.dot, fade: (PhoneKeyRow.moving(scrolled: slide.paging.scrolled, rests: rests) * 20).rounded() / 20)
        if now != look { look = now }
    }

    /// Clear at both edges while the row moves, over the caps cut there; at rest nothing is.
    private var edges: some View {
        let cut = Color.black.opacity(1 - look.fade)
        return HStack(spacing: 0) {
            LinearGradient(colors: [cut, .black], startPoint: .leading, endPoint: .trailing).frame(width: PhoneKeyRow.fadeWidth)
            Color.black
            LinearGradient(colors: [.black, cut], startPoint: .leading, endPoint: .trailing).frame(width: PhoneKeyRow.fadeWidth)
        }
    }

    /// A slide of the key row ends on the next page, or back on the one it was on (PhoneKeyRow.turned). With Reduce Motion it
    /// ends where the finger left it, and `lifted` shows the page at once.
    private struct KeyRowSnap: ScrollTargetBehavior {
        let slide: Slide
        let rests: [CGFloat]
        let reduceMotion: Bool
        let mirrored: (CGFloat) -> CGFloat
        let lifted: (Int) -> Void

        func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
            // No slide, the scroll view asking after a change of its size: the page stays (`Shape`'s change shows it).
            guard slide.rests == rests, abs(target.rect.minX - context.originalTarget.rect.minX) > 0.01 else {
                if rests.indices.contains(slide.paging.page) { target.rect.origin.x = mirrored(rests[slide.paging.page]) }
                return
            }
            let stood = slide.paging.scrolled
            slide.paging.lifted(from: mirrored(context.originalTarget.rect.minX), to: mirrored(target.rect.minX), rests: rests)
            guard rests.indices.contains(slide.paging.page) else { return }
            target.rect.origin.x = mirrored(reduceMotion ? stood : rests[slide.paging.page])
            lifted(slide.paging.page)
        }
    }
}

/// A dot for each page of the key row, the one it is on, or going to, lit, as the Desktop button's dots (DesktopStopDots).
private struct KeyRowDots: View {
    static let dot: CGFloat = 3
    let count: Int
    let lit: Int

    var body: some View {
        HStack(spacing: Self.dot) {
            ForEach(0..<(count > 1 ? count : 0), id: \.self) { i in
                Circle().fill(Palette.accent.opacity(i == lit ? 1 : 0.32)).frame(width: Self.dot, height: Self.dot)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// VoiceOver's action on a cap, where there is one.
struct NamedAction: ViewModifier {
    let action: (name: String, perform: () -> Void)?

    @ViewBuilder func body(content: Content) -> some View {
        if let action {
            content.accessibilityAction(named: Text(action.name)) { action.perform() }
        } else {
            content
        }
    }
}

/// What press and hold on Sound opens, in the key row (KeyRow.soundCap) and in the crease (CreaseStripView): this device's Mute, and
/// Send Audio, the Mac's for every connected device (SoundKey).
struct SoundMenu: View {
    let share: ShareKeys

    var body: some View {
        Toggle(isOn: Binding(get: { share.muted }, set: { share.mute($0) })) {
            Label(SoundKey.Copy.mute(device: ShareKeys.device), systemImage: SoundKey.muteSymbol)
        }
        Toggle(isOn: Binding(get: { share.sendsSound }, set: { share.sendSound($0) })) {
            Text(SoundKey.Copy.send)
            Text(SoundKey.Copy.sendUnder)
            Image(systemName: SoundKey.sendSymbol)
        }
    }
}
