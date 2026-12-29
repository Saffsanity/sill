import SwiftUI
import UIKit
import StreamProtocol

/// Settings: the Mac's streaming settings, changed from here the way the Sill menu on the Mac changes
/// them (one change, one apply, at most one short restart; Sill.app saves them), then this device's own.
///
/// A whole-screen pane over the stream screen on every device and in every layout (Noah, 2026-11-18:
/// "Whole screen everywhere: Settings covers the stream completely on every device, with Done to go back,
/// like a settings page"; docs/settings-pane-plan.md), the floating panel it was until 2026-11-18 grown to the
/// screen. In the view hierarchy, not a sheet or a full-screen cover: the client has no system
/// presentation anywhere; sheets adapt by size class, which is unknown for the Duo; the layout harness
/// draws a fake Duo screen inside the simulator's, which a presentation would escape; and a presentation
/// knows nothing of the half-folded crease. Its two parts are the places for rows: the Mac's (`SettingsMenus.Content`'s
/// `mac`, under the pinned header with Done, then Disconnect, `withDisconnect`) and this device's (its `device`): one
/// column on every screen without a fold to keep to (Noah, 2026-11-23), the iPhone Duo's laptop pose among them (Noah, 2026-12-25), both parts in one scroll view with
/// Disconnect under them (`SettingsPane.Layout`). Since 2026-12-25 a
/// large screen on its side has two pages side by side (the iPhone Duo half open like a book or flat, an iPad), which slide
/// on as menus open (`book`, SettingsBook). Each scroll
/// view spans its page, the whole screen in one column, its column inside it, so a drag anywhere scrolls the
/// rows (Noah, 2026-11-23). A
/// feature's rows go into the part whose they are: a group is a `Rows` with its `Footnote`, and a group that
/// begins a topic carries a header as Away from home and This iPad do.
///
/// Every control shows `client.settings.displayed` (the Mac's value with this device's unanswered
/// pick over it) and sends through `client.changeSettings`, one field per control, from its action
/// only, Send Audio's switch among them (for every device, as Quality: docs/audio-plan.md, Q8 as Noah
/// revised it on 2026-10-27), with Mute right under it (this device's own of the Mac's sound, off by
/// default, `StreamClient.soundMuted`, while the Mac has sound, on or off; Noah, 2026-10-27). Errors show
/// inline, never in alerts. After the Mac's settings come the device's own groups: This iPad (or
/// iPhone), whose switches are local preferences (High Frame Rate Away, Picture in Picture,
/// `StreamClient.pictureInPictureKey`, where iOS has it, #291; Larger Picture,
/// `StreamClient.largerPictureKey`,
/// on an iPhone without a hinge whose picture it makes larger, `largerPictureOffered`; Hide Thumbnails While
/// Typing, `PhoneKeyboardLift.switchKey`, on every iPhone; Share Clipboard,
/// `StreamClient.clipboardKey`, while the Mac shares its clipboard, with the system's Paste for this
/// device's text; Reverse Scrolling, `StreamClient.reverseScrollKey`; Hold to Show Window Controls, a
/// stepper, `ThumbnailHold.key`; Three-Finger Gestures, `StreamClient.gesturesKey`), and whose gesture
/// rows, as accessibility actions, do their gestures
/// `StreamClient.clipboardKey`, while the Mac shares its clipboard, with Paste on ‹Mac› Right Away,
/// `StreamClient.pasteRightAwayKey`, Include Images, `StreamClient.clipboardImagesKey`, while the Mac
/// takes images, and the system's Paste for this device's text (and image); Reverse
/// Scrolling, `StreamClient.reverseScrollKey`; Three-Finger Gestures, `StreamClient.gesturesKey`),
/// and whose gesture rows, as accessibility actions, do their gestures
/// (`client.sendGesture`), since VoiceOver keeps three fingers for itself; on an iPhone, Keys (Arrow Keys,
/// `PhoneKeyRow.arrowKeysKey`, #287); on an iPad, Apple Pencil's switches, `PencilSettings`: Pencil Pressure and
/// Tilt and, while it is on, the three under it; then Take the Tour, App Icon (the Home
/// Screen icon, AppIconPicker), and last this app's version, "Sill 0.6.2 (1400)" (VersionLine).
///
/// Since 2026-12-21 the rows are in menus (Noah: "there are way too many settings in the app. Is there anyway we could
/// add a menu inside of settings except for the key settings that need to be toggled constantly like frame rate, link
/// speed, resolution, and full screen mode?"; docs/settings-pane-plan.md, "Menus"). The first screen keeps Quality,
/// Resolution and Frame Rate and Full Screen, then More Settings, a card of menus, the version and Disconnect; each menu
/// opens its page in the pane, with "‹ Settings" back and Done, its rows the same views as before. Which row is on which
/// page, in which order, which menus show here and what each one's summary says is `SettingsMenus`' (pure, with its
/// check); each group of rows is its own getter, drawn behind an `AnyView` of its own (`rowView`), so the type of no
/// view grows with the rows (the iOS 27.3 crash, docs/steps/2026-12-20-build-b.md).
struct HostSettingsPanel: View {
    @ObservedObject var client: StreamClient
    /// Share Microphone, the app's one switch (MicrophoneSwitch; docs/microphone-plan.md).
    @ObservedObject private var microphoneSwitch = MicrophoneSwitch.shared
    /// Done, Esc or ⌘., and the VoiceOver escape gesture.
    let close: () -> Void
    /// Pair This iPad…: the stream screen puts the panel away and covers the stream with the
    /// pairing overlay.
    var pairThisDevice: () -> Void = {}
    /// Take the Tour: the stream screen puts the panel away and shows the tour of its layout.
    var takeTour: () -> Void = {}
    /// What's New: the same, with What's New's one card (TourPolicy.whatsNewRun).
    var whatsNew: () -> Void = {}
    /// Set Up Sill Again (SetupPolicy): the same, with the first-time setup's questions, each on what is so now.
    var setUpAgain: () -> Void = {}
    /// Full Screen in This iPad (docs/full-screen-plan.md): the stream screen puts the panel away and hides
    /// its controls; nil where the panel shows no such row.
    var fullScreen: FullScreenRow? = nil
    /// The safe area at the screen's bottom edge, the home indicator's, which the stream screen ignores: the
    /// pane's content keeps clear of it. The window's (StreamScreen's `deviceInsets`; in the harness its fake
    /// screen's), since a reader that ignores an edge reports no inset there, this pane's own included.
    var bottomInset: CGFloat = 0
    /// The row it opens at, on its menu's page (StreamScreen's `openSettings(at:)`); nil: the first screen, as ever.
    var startRow: SettingsMenus.Row? = nil
    @State private var startRowSeen = false
    /// The offer of the Settings Tour stands at the top of the first screen, decided as Settings opened (StreamScreen,
    /// SettingsTourPolicy.offers), until Not Now, Show Me or Done.
    var offersTour = false
    @State private var offerGone = false
    private var offerShows: Bool { offersTour && !offerGone }
    /// The Settings Tour on screen (SettingsTourPolicy, SettingsTourOverlay): its cards, where the rows it lights stand, each card's
    /// turn to be scrolled to, and the pages it has been on, which keep the room under their rows until they are left.
    @State private var tourRun: SettingsTourRun?
    @State private var tourFrames: [SettingsTourTarget: CGRect] = [:]
    @State private var tourTurn = 0
    @State private var tourPages: Set<SettingsMenus.Page> = []

    /// Full Screen's row: whether a hide can start now (FullScreenPolicy.hideAllowed, the panel itself not
    /// counted), whether Sill's window covers the screen (FullScreenPolicy.offered: the footnote says why the
    /// row is dimmed when it does not), and the hide.
    struct FullScreenRow {
        let offered: Bool
        /// The words under it (FullScreenPolicy.Copy.rowNote).
        let note: String
        let hide: () -> Void
    }

    /// Where VoiceOver goes as the pane or a page opens, and as a page closes: the first screen's title (the Mac's name), the
    /// menu's page's, one of Connection Test's, the connection's card's, or the menu it was opened from. `unseen`: a header there for its room alone.
    enum HeaderFocus: Hashable { case first, page, deep(SettingsMenus.Deep), connection, menu(SettingsMenus.Page), unseen }
    @AccessibilityFocusState private var headerFocus: HeaderFocus?
    /// Two seconds on this connection and still no state: the Mac runs a Sill without settings.
    @State private var olderMac = false
    /// Bumped when Low Power Mode or the screen's mode changes, so the frame rate rows update.
    @State private var frameRateRevision = 0
    @AppStorage(StreamFrameRate.ownKey) private var ownFrameRate = 0
    @AppStorage(StreamFrameRate.highFrameRateAwayKey) private var highFrameRateAway = StreamFrameRate.highFrameRateAwayDefault
    /// This device's switch for three-finger gestures (docs/trackpad-gestures-plan.md §8): on unless
    /// turned off, read by `StreamClient.sendGesture` at each gesture, never sent.
    @AppStorage(StreamClient.gesturesKey) private var gesturesOn = true
    /// This device's Picture Smoothing (PictureSmoothing): Automatic unless chosen, never sent; every window's
    /// client reads it again when it changes (`PictureSmoothing.store`).
    @AppStorage(PictureSmoothing.defaultsKey) private var smoothingRaw = PictureSmoothing.automatic.rawValue
    /// This device's switch for Reverse Scrolling (issue #143): off unless turned on, read by the
    /// picture's input view and the on-screen trackpad as each scroll begins (`ScrollDirection`), never
    /// sent.
    @AppStorage(StreamClient.reverseScrollKey) private var reverseScroll = false
    /// This device's Hold to Lock Modifiers (#268; ModifierLock.switchKey): off unless turned on, read by the
    /// key row's modifier caps (a hold locks), never sent; turned off, the stream screen lets every lock go.
    @AppStorage(ModifierLock.switchKey) private var holdToLock = ModifierLock.defaultOn
    /// Bring Windows to the Desktop and Fill the Desktop (DesktopPick; Noah, 2026-12-15): this device's own, both on unless
    /// turned off; StreamClient reads them at each pick.
    @AppStorage(DesktopPick.switchKey) private var bringWindows = DesktopPick.defaultOn
    @AppStorage(DesktopPick.fillKey) private var bringFill = DesktopPick.fillDefaultOn
    /// Start on the Virtual Desktop (DesktopDisplays; Noah, 2026-12-22): this device's own, off unless turned on; its hello
    /// asks the Mac for it as it connects, and its Desktop button counts from the Virtual Desktop.
    @AppStorage(DesktopDisplays.startKey) private var startOnVirtual = DesktopDisplays.startDefaultOn
    /// Send ⌘ Shortcuts to ‹Mac› (#129, PR #263; MacKeyCommands): on unless turned off, offered on a Mac running the
    /// iPad app alone, read by the stream's input view at each ask for its key commands, never sent.
    @AppStorage(MacKeyCommands.key) private var macKeyCommands = MacKeyCommands.defaultOn
    /// This device's choice of what a two-finger pinch on the picture does, Zoom Stream (false, the
    /// picture) or Zoom App (true, the Mac's own pinch): Zoom Stream unless chosen, read by the input
    /// view at each touch, never sent.
    @AppStorage(PinchRouting.zoomOnMacKey) private var pinchZoomsMac = PinchRouting.zoomOnMacDefault
    /// This device's Rotate on ‹Mac› (PinchRouting): off unless turned on, read as each stroke begins and as a
    /// trackpad's turn begins, never sent.
    @AppStorage(PinchRouting.rotateKey) private var rotateOnMac = PinchRouting.rotateDefault
    /// This device's Zoom from the Trackpad (PinchRouting, issue #508): off unless turned on, read by the on-screen
    /// trackpad as each stroke begins, never sent.
    @AppStorage(PinchRouting.trackpadZoomsKey) private var trackpadZooms = PinchRouting.trackpadZoomsDefault
    private var trackpadRowShown: Bool { PinchRouting.trackpadRowShown(zoomOnMac: pinchZoomsMac, macTakesPinch: macTakesPinch) }
    /// It acts: on, and the picture is what a pinch zooms.
    private var trackpadZoomsNow: Bool { trackpadZooms && trackpadRowShown }
    /// This device's switch for Picture in Picture (#291, docs/picture-in-picture-plan.md): off unless turned
    /// on (`PictureInPicturePolicy.defaultOn`), read by PictureInPictureHub, never sent.
    @AppStorage(StreamClient.pictureInPictureKey) private var pictureInPicture = PictureInPicturePolicy.defaultOn
    /// This device's switch for Stay Connected in the Background (BackgroundStay): on unless turned off, read by
    /// StreamClient as Sill goes to the background (`keepInBackgroundOn`), never sent.
    @AppStorage(BackgroundStay.key) private var keepInBackground = BackgroundStay.defaultOn
    /// Live Activities (LiveActivities): the switch, on unless turned off, and whether a tick was moved: the ticks
    /// themselves are read through `LiveActivities.choice`.
    @AppStorage(LiveActivities.key) private var liveActivities = LiveActivities.defaultOn
    @State private var liveTicks = 0
    @ObservedObject private var liveKeeper = LiveActivityKeeper.shared
    /// This device's switch for Larger Picture (docs/larger-picture-plan.md): off unless turned on,
    /// read by the stream screen, never sent.
    @AppStorage(StreamClient.largerPictureKey) private var largerPicture = false
    /// This iPhone's Arrow Keys (#287; PhoneKeyRow.arrowKeysKey): off unless turned on, read by the key row
    /// (the four arrows after shift, in a row that scrolls), never sent; offered on an iPhone alone.
    @AppStorage(PhoneKeyRow.arrowKeysKey) private var arrowKeys = PhoneKeyRow.arrowKeysDefault
    /// Sound Key (SoundKey.switchKey): whether the key row has Sound, on unless turned off, never sent.
    @AppStorage(SoundKey.switchKey) private var soundKey = SoundKey.defaultOn
    /// This device's Function Keys (#297; PhoneKeyRow.functionKeysKey) and Standard Function Keys under it
    /// (FunctionKey.standardKey): both off unless turned on, read by the key row, never sent.
    @AppStorage(PhoneKeyRow.functionKeysKey) private var functionKeys = PhoneKeyRow.functionKeysDefault
    @AppStorage(FunctionKey.standardKey) private var standardFunctionKeys = FunctionKey.standardDefault
    /// Dictated Line Breaks (#437, PR #440; SoftNewlines.switchKey): off unless turned on, read by the input view
    /// at each edit, never sent; line breaks in dictated text go to the Mac as ⇧Return.
    @AppStorage(SoftNewlines.switchKey) private var dictatedLineBreaks = SoftNewlines.defaultOn
    /// Laptop Keyboard (#403; LaptopKeyboard.switchKey): off unless turned on, read by the stream screen, never sent.
    @AppStorage(LaptopKeyboard.switchKey) private var laptopKeyboard = LaptopKeyboard.defaultOn
    /// Controls in the Crease under it (CreaseStrip.switchKey): on unless turned off, read by the stream screen, never sent.
    @AppStorage(CreaseStrip.switchKey) private var creaseStrip = CreaseStrip.defaultOn
    /// Use When Open Flat under it (LaptopFlat): off unless turned on, read by the stream screen, never sent.
    @AppStorage(LaptopFlat.switchKey) private var laptopFlat = LaptopFlat.defaultOn
    /// Shake to Show Controls (full screen, docs/full-screen-plan.md): on unless turned off, never sent.
    @AppStorage(FullScreenPolicy.shakeKey) private var shakeShowsControls = true
    @AppStorage(FullScreenPolicy.startKey) private var startInFullScreen = false
    /// Record Sound (#284, #303's key): the Mac's sound in the next recording, while it sends it; on unless turned
    /// off, never sent.
    @AppStorage(StreamClient.recordSoundKey) private var recordSound = true
    /// Whether the switch is offered here, the stream screen's say (`largerPictureOffered`): only on an
    /// iPhone without a hinge whose picture it makes larger.
    @Environment(\.largerPictureOffered) private var offersLargerPicture
    /// This device's switch for Hold, Then Drag (issue #178, PR #292; TouchHold): on unless turned off
    /// (`TouchHold.defaultOn`, Noah 2026-11-20), read by the picture's input view as each hold begins, never sent.
    @AppStorage(TouchHold.key) private var holdThenDrag = TouchHold.defaultOn
    /// This device's switch for the clipboard (docs/clipboard-plan.md): on unless turned off, read by
    /// StreamClient+Clipboard at each decision; a change subscribes or stops at once.
    @AppStorage(StreamClient.clipboardKey) private var clipboardOn = true
    /// This device's Touch Mode on the picture (`TouchMode`, issue #178): Direct Touch unless Trackpad is chosen,
    /// read by the stream screens at once, never sent.
    @AppStorage(TouchMode.defaultsKey) private var touchModeRaw: String?
    /// Trackpad Speed as it is kept, for its number in words (TrackpadSpeedRow is its row).
    @AppStorage(TrackpadSpeed.defaultsKey) private var trackpadSpeedRaw = TrackpadSpeed.standard.raw
    /// This device's Stats for Nerds (docs/stats-plan.md): off unless turned on, never sent; the stream screen starts or
    /// stops the overlay and the Mac's figures with it.
    @AppStorage(StatsForNerds.key) private var statsForNerds = StatsForNerds.defaultOn
    #if DEBUG
    /// DEBUG ONLY: this device's Debug Mode (MoveCount.swift): off unless turned on, never sent.
    @AppStorage(DebugMode.key) private var debugMode = DebugMode.defaultOn
    #endif
    /// This device's Even Motion (docs/frame-pacing-plan.md): on unless turned off, never sent; every window's picture hears of
    /// a change at once (FrameClock.setEven).
    @AppStorage(EvenMotion.key) private var evenMotion = EvenMotion.defaultOn
    /// Hold, Then Drag and Follow the Pointer act in Direct Touch alone: dimmed in Trackpad mode (TouchMode).
    private var directTouchRowsAct: Bool { TouchMode.directTouchRowsAct(touchMode) }
    /// The mode as this Mac makes it (Native Touch only with one that has it).
    private var touchMode: TouchMode { TouchMode.stored(touchModeRaw, mac: client.hostNativeTouch) }
    /// This device's switches for the Apple Pencil (docs/pencil-pressure-plan.md §5.4, PencilSettings):
    /// Pencil Pressure and Tilt, off unless turned on (Noah, 2026-11-18: new behaviour is off unless
    /// turned on), and under it Ignore Fingers While Drawing (on), Smooth Pencil Lines and Brush Outline
    /// While Hovering (both off). Read as each stroke or hover begins, never sent.
    @AppStorage(PencilSettings.pressureKey) private var pencilOn = false
    @AppStorage(PencilSettings.ignoreFingersKey) private var pencilIgnoresFingers = true
    @AppStorage(PencilSettings.smoothingKey) private var pencilSmooths = false
    @AppStorage(PencilSettings.brushOutlineKey) private var pencilOutline = false
    /// Game Controller (docs/game-controller-plan.md, GamepadPolicy): off unless turned on; read by StreamClient at
    /// each change (`gamepadsChanged`), never sent.
    @AppStorage(GamepadPolicy.switchKey) private var gameControllerOn = false
    /// Touch Controller (TouchPadLayout, GamepadPolicy): off unless turned on; read by StreamClient (`gamepadsChanged`)
    /// and the stream screens (TouchPadLayer), never sent.
    @AppStorage(GamepadPolicy.touchSwitchKey) private var touchControllerOn = false
    /// The trackpad in its middle, on unless turned off: read by the stream screen (`touchPad`), never sent.
    @AppStorage(GamepadPolicy.touchTrackpadKey) private var controllerTrackpad = GamepadPolicy.touchTrackpadDefaultOn
    /// Combine Controllers (GamepadPolicy): off unless turned on; read by StreamClient (`gamepadsChanged`), never sent but
    /// in what it makes of the controllers.
    @AppStorage(GamepadPolicy.combineSwitchKey) private var combineControllersOn = false
    /// This device's hold before a thumbnail's lights (issue #113, ThumbnailHold): 0.5 s unless changed,
    /// read by every bar's thumbnails at once, never sent. Read for its changes; the length through
    /// `ThumbnailHold.seconds(stored:)`, which takes `-Sill.thumbnailHold 0.3`'s string too.
    @AppStorage(ThumbnailHold.key) private var storedThumbnailHold = ThumbnailHold.standard
    private var thumbnailHold: Double {
        _ = storedThumbnailHold
        return ThumbnailHold.seconds(stored: UserDefaults.standard.object(forKey: ThumbnailHold.key))
    }
    /// This device's Keyboard for Text Fields (TextFieldKeyboard): off unless turned on, read by the stream screen at each
    /// tap; a change tells the Mac to go on looking or to stop.
    @AppStorage(TextFieldKeyboard.key) private var textFieldKeyboard = TextFieldKeyboard.defaultOn
    /// This device's Autocorrect and Suggestions (SystemSuggestions): off unless turned on.
    @AppStorage(SystemSuggestions.key) private var systemSuggestions = SystemSuggestions.defaultOn
    /// This iPhone's Hide Thumbnails While Typing (PhoneKeyboardLift.switchKey): off unless turned on, read by
    /// the stream screen held upright while the keyboard is up, never sent; offered on an iPhone alone.
    @AppStorage(PhoneKeyboardLift.switchKey) private var hideThumbnailsWhileTyping = PhoneKeyboardLift.defaultOn
    /// This device's Keyboard When Apps Opens (AppsKeyboard): off unless turned on, read as the Apps list opens, never sent.
    @AppStorage(AppsKeyboard.key) private var appsKeyboard = AppsKeyboard.defaultOn
    /// This device's switch for Follow the Pointer (PR #327, issue #311; StreamZoom.FollowPointer): off
    /// unless turned on, read by the on-screen trackpad at each move of its pointer, never sent.
    @AppStorage(StreamZoom.FollowPointer.key) private var followPointer = StreamZoom.FollowPointer.defaultOn
    /// Paste on ‹Mac› Right Away (paste right away, ClipboardPolicy.pastesOnReceipt): on unless turned
    /// off, read by StreamClient+Clipboard at each receipt, never sent.
    @AppStorage(StreamClient.pasteRightAwayKey) private var pasteRightAway = true
    /// Include Images (the clipboard's generation 2, StreamClient.clipboardImagesOn): off unless turned on,
    /// shown under Paste on ‹Mac› Right Away while the Mac says it takes images; a change subscribes again.
    @AppStorage(StreamClient.clipboardImagesKey) private var clipboardImages = false
    /// This device's own name in Sill (issue #118, PR #199; `NameRow` edits it).
    @AppStorage(CustomDeviceName.key) private var customDeviceName = ""
    /// Favorites (SettingsFavorites; Noah, 2026-12-25): this device's own, for every Mac, in the person's order, never sent.
    @AppStorage(SettingsFavorites.key) private var storedFavorites = ""
    /// The list as it was changed here, until the store says so too: a stored value comes back in a change of its own, and a row let
    /// go must be in its new place in the very change that takes it from under the finger.
    @State private var changedFavorites: String?
    /// Edit is on; the menu to add from is open, over the right page or up from the foot; how often one was added, so its page
    /// follows; how tall the first page's rows are.
    @State private var editingFavorites = false
    @State private var addingFavorites = false
    @State private var favoritesAdded = 0
    @State private var rowsRoom = RowsRoom()
    /// The keyboard's top edge in the window, while there is one: the pane is laid out under it (StreamScreen ignores its room).
    @State private var keyboardTop: CGFloat?
    /// Laptop Keyboard's keys over a field of the pane (OwnField), which end the rows as iOS's keyboard does: whichever is up.
    @ObservedObject private var ownFields = OwnFieldBoard.shared
    private var keysTop: CGFloat? { ownFields.top ?? keyboardTop }
    /// The setting a menu was opened at, from its row in Favorites: scrolled to and lit for a moment.
    @State private var landing: Landing?
    private struct Landing: Equatable {
        let setting: SettingsMenus.Setting
        let turn: Int
        var place: Place { Place(setting: setting) }
        /// Its row in its own menu, and nothing else: by the setting alone the row of the same name in Favorites answers too (their
        /// lists go by it), and the page beside the menu scrolled along.
        struct Place: Hashable { let setting: SettingsMenus.Setting }
    }
    @ObservedObject private var keyboards = HardwareKeyboardMonitor.shared
    /// What is typed in the search over the list of menus (Noah, 2026-12-25: "a search bar that actually surfaces the toggle instead
    /// of just a link to the toggle"), kept while menus are opened from what it finds; and whether it has the keyboard.
    @State private var sought = ""
    @FocusState private var seeking: Bool
    @State private var soughtKept = SettingsSearchKept()
    /// The same through a turn or a fold, which makes the field anew.
    @State private var searchKeyboard = SettingsSearch.Keyboard()
    @State private var foundPlace = SettingsPlaceKeeper()
    /// Its results stand where the list does.
    private var finds: Bool { !SettingsSearch.words(sought).isEmpty }
    /// Share Camera (docs/camera-plan.md §10, a beta): off at every launch until turned on, read by
    /// StreamClient+Camera at each decision; a change offers the camera or stops it at once.
    @AppStorage(StreamClient.shareCameraKey) private var shareCamera = false
    /// Camera: Front | Back under it while it is on: front unless chosen, remembered.
    @AppStorage(StreamClient.cameraPositionKey) private var cameraPosition = CameraCodec.positionFront
    /// Mirror Camera under that: the pictures left to right, off unless turned on (CameraPolicy.mirrorDefaultOn).
    @AppStorage(StreamClient.cameraMirroredKey) private var cameraMirrored = CameraPolicy.mirrorDefaultOn
    /// VoiceOver is on: it keeps three-finger swipes and taps for itself, so the This iPad group says
    /// its rows do the gestures instead.
    @State private var voiceOver = HostSettingsPanel.voiceOverRunning
    /// The Duo's fold across the stream screen, in its space, which the pane shares (StreamScreen, iOS 27.1):
    /// the pane's parts keep off it in the book pose (SettingsPane.Layout).
    @Environment(\.duoFold) private var duoFold
    /// The iPhone Duo's hinge (any other device: unknown): Around the Camera's row shows only on the Duo.
    @Environment(\.duoEnvironment) private var duoEnvironment
    /// Around the Camera (CameraCorner): the style around the Duo's cover camera or an iPhone's Dynamic Island, this device's own, never sent.
    @AppStorage(CameraCorner.key) private var cameraCornerRaw = CameraCorner.defaultStyle.rawValue
    @AppStorage(CoverTurning.key) private var hingeDownOnly = CoverTurning.defaultOn
    /// Hide Aa When It Can’t Be Used (AaButton): on unless turned off, this device's own, never sent.
    @AppStorage(AaButton.key) private var hidesAa = AaButton.defaultOn
    /// Right to left (Arabic, Hebrew): the Mac's part is still on the leading side, and a fold's pages swap.
    @Environment(\.layoutDirection) private var layoutDirection
    /// The Files rows' pickers (docs/files-plan.md §8.1): the system's Files picker and its Photos picker.
    @State private var filesPickerShown = false
    @State private var photosPickerShown = false
    /// The thank-you page (ThanksPage, issue #154) over the pane. DEBUG `-SillThanks 1` opens it at once, for a photo.
    @State private var thanksShown = HostSettingsPanel.thanksAtStart
    /// The key row's editor (KeyRowEditor) over Bar and Keys, from its first row; and the rows it makes, which the
    /// switches of that group turn too (`rowSwitch`). DEBUG `-SillKeyRowEditor <words>` opens it at once, for a photo.
    @State private var keyRowShown = HostSettingsPanel.keyRowAtStart
    @ObservedObject private var keyRows = KeyRowStore.shared
    /// The Tip Jar (TipStore; docs/tip-jar-plan.md): whether its row shows, and its page over the pane.
    @ObservedObject private var tipStore = TipStore.shared
    @State private var tipsShown = HostSettingsPanel.tipsAtStart
    /// Files from the Mac (docs/files-plan.md §9): Ask Before Receiving Files, on unless turned off; Save Photos and
    /// Videos to Photos, off unless turned on (it asks for add-only access as it goes on). Read by StreamClient+Files.
    @AppStorage(StreamClient.askBeforeReceivingKey) private var askBeforeReceiving = true
    @AppStorage(StreamClient.photosAutoSaveKey) private var photosAutoSave = false
    @AppStorage(StreamClient.syncFolderKey) private var syncFolder = false
    /// Under it: Show Sync Notices, on unless turned off, and Include This iPhone’s Changes, off unless turned on.
    @AppStorage(StreamClient.syncNoticesKey) private var syncNotices = true
    @AppStorage(StreamClient.syncOwnNoticesKey) private var syncOwnNotices = false
    /// Photos' add-only access was refused as the switch went on: the footnote says where to allow it.
    @State private var photosDenied = false
    /// The menu's page that shows (SettingsMenus), or nil for the first screen, where Settings opens each time (the
    /// pane is made afresh at each opening). DEBUG `-SillSettingsPage` or `-SillSettingsScroll` open on a page.
    @State private var page: SettingsMenus.Page? = HostSettingsPanel.pageAtStart
    /// This opening of Settings (SettingsPaneKey), and where the open page's rows were left through a turn or a fold; the first
    /// screen's place outlives the pane (`SettingsPlaceKeeper.first`).
    @State private var opening = UUID()
    @State private var pagePlace = SettingsPlaceKeeper()
    /// The pages over a menu's (SettingsMenus.Deep: Connection Test, then All Figures), the last on top, and where each one's
    /// rows were left.
    @State private var deep: [SettingsMenus.Deep] = HostSettingsPanel.deepAtStart
    /// How many pages the last opening went on by (SettingsBook).
    @State private var jump = 1
    @State private var testPlace = SettingsPlaceKeeper()
    @State private var figuresPlace = SettingsPlaceKeeper()
    private var firstPlace: SettingsPlaceKeeper { SettingsPlaceKeeper.first(of: client) }
    /// The card about the connection is open (ConnectionPane), from its line in the header.
    @State private var showsConnection = HostSettingsPanel.connectionAtStart
    /// Reduce Motion: a page fades in and out instead of sliding.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if DEBUG
    /// `-SillSettingsGo`'s `scroll` (SettingsHarness): what the rows scroll to, a menu's row or a group's; and its `swipe`,
    /// how far a finger holds the page drawn back.
    @State private var harnessScroll: AnyHashable?
    @State private var harnessPull: CGFloat?
    /// Its `turn`: the stream screen the pane is laid out for instead of the one it is on.
    @State private var harnessScreen: (size: CGSize, fold: FoldInfo)?
    #endif
    /// A finger's hold on a page for a harness photo (DEBUG `-SillSettingsGo`'s `swipe`; nil in Release).
    private var heldPull: CGFloat? {
        #if DEBUG
        return harnessPull
        #else
        return nil
        #endif
    }

    private var mac: String { macInWords ?? (client.macName.isEmpty ? String(localized: "the Mac") : client.macName) }
    /// The Mac's name as the search's words have it, with its marks (SettingsSearch.naming), in the copy of this panel that `entries`
    /// asks for them; nil in the one that is drawn.
    var macInWords: String? = nil
    /// DEBUG `-SillSettingsEnd 1`: the rows start scrolled to their end, so a photo of a short
    /// screen shows the last groups (Direct Wireless, Away from home, This iPad, Take the Tour, the version);
    /// in the book pose's columns each part at its end (the Mac's at Away from home, this device's at the version).
    /// `-SillSettingsScroll` below goes to its row's page and scrolls it there.
    private static var startsAtEnd: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "SillSettingsEnd")
        #else
        return false
        #endif
    }
    /// DEBUG `-SillSettingsScroll <key>`: Settings opens on the page of the key's row and scrolls to it, so a photo of
    /// a short screen shows it (SettingsMenus.anchor: `gestures`, `sound`, `mute`, `reverse`, `follow`, `touch`,
    /// `speed`, `commands`, `hold`, `textfields`, `typing`, `clipboard`, `clipboardgroup`, `pinch`, `pip`, `holddrag`, `fullscreen`,
    /// `vdesk`, `fill` (Fill the Picture, under Virtual Display), `bring`, `keys`, `camera`, `cameracorner`, `aa`, `appicon`, `recording`, `pencil`, `files`, `getfiles`, `sync`,
    /// `thanks`, `name`, `gamepad`, `mic`, `unlock`, `background`, `direct`, `away`, `smoothing`, `evenmotion`, `tour`, `stats`;
    /// `-SillMicCase` sets the microphone's state). DEBUG `-SillSettingsPage <page>` (`picture`, `sound`, `touch`, `keyboard`,
    /// `controllers`, `pencil`, `files`, `recording`, `connection`, `look`, `about`): Settings opens on that page.
    /// DEBUG `-SillThanks 1`: the thank-you page open as the pane appears (a harness photo of it); never in Release.
    /// `-SillThanks 2` the same, the page at the Contributors (ThanksPage).
    private static var thanksAtStart: Bool {
        #if DEBUG
        UserDefaults.standard.integer(forKey: "SillThanks") != 0
        #else
        false
        #endif
    }

    private static var keyRowAtStart: Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "SillKeyRowEditor") != nil
        #else
        false
        #endif
    }

    /// DEBUG `-SillTips <state>`: the Tip Jar's page open at that state as the pane appears, with made-up products (TipMock);
    /// never in Release.
    private static var tipsAtStart: Bool {
        #if DEBUG
        TipStore.shared.mock?.opensPage == true
        #else
        false
        #endif
    }

    /// The row `-SillSettingsScroll` names (DEBUG; nil in Release).
    private static var startsAt: SettingsMenus.Row? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "SillSettingsScroll").flatMap(SettingsMenus.anchor)
        #else
        return nil
        #endif
    }

    /// The page Settings opens on: the first screen, always, but for a harness photo's DEBUG `-SillSettingsPage` or
    /// `-SillSettingsScroll` (SettingsMenus.startPage).
    private static var pageAtStart: SettingsMenus.Page? {
        #if DEBUG
        return SettingsMenus.startPage(page: UserDefaults.standard.string(forKey: "SillSettingsPage"),
                                       scroll: UserDefaults.standard.string(forKey: "SillSettingsScroll"))
        #else
        return nil
        #endif
    }

    /// `UIAccessibility.isVoiceOverRunning`; DEBUG `-SillVoiceOver 1` says it is, for the harness's
    /// photos of the group's VoiceOver footnote.
    static var voiceOverRunning: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "SillVoiceOver") { return true }
        #endif
        return UIAccessibility.isVoiceOverRunning
    }
    /// A Mac running the iPad app, where Keys has Send ⌘ Shortcuts to ‹Mac› (MacKeyCommands.offered) and there is no
    /// Touch Mode (TouchMode.offered); DEBUG `-SillSettingsMac 1` says it is, for a photo of the pane as a Mac shows it
    /// on a simulator (nothing else acts as on a Mac).
    private static var onAMac: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "SillSettingsMac") { return true }
        #endif
        return ProcessInfo.processInfo.isiOSAppOnMac
    }

    /// The rows grow with Dynamic Type to the third accessibility size: the screen has the room the panel
    /// lacked, and each row stacks its control under its words when they need the width. The pinned header
    /// and Disconnect stop at xxLarge, as the panel did, so on a phone on its side they never take the room
    /// the rows scroll in.
    private static let largestRowType = DynamicTypeSize.accessibility3
    private static let largestPinnedType = DynamicTypeSize.xxLarge

    var body: some View {
        GeometryReader { geo in
            // The safe area beside the stream screen, by the sensor housing of an iPhone on its side or the Duo's
            // cover's camera: this reader's own, which follows a turn in the same layout as the pager that covers it;
            // leading and trailing, as the layout counts from the leading edge.
            #if DEBUG
            let size = harnessScreen?.size ?? geo.size, fold = harnessScreen?.fold ?? duoFold
            #else
            let size = geo.size, fold = duoFold
            #endif
            let layout = SettingsPane.Layout(size: size, topInset: geo.safeAreaInsets.top, bottomInset: bottomInset,
                                             leadingInset: geo.safeAreaInsets.leading, trailingInset: geo.safeAreaInsets.trailing,
                                             fold: fold, rightToLeft: layoutDirection == .rightToLeft)
            // Across the whole width, the insets beside the stream screen too: taken here, where nothing moves, so no width
            // inside follows where a page is.
            pages(layout)
                .environment(\.settingsTourLights, tourRun.map { SettingsTourPolicy.targets($0.at, tourFacts) } ?? [])
                .allowsHitTesting(tourRun == nil)
                .accessibilityHidden(tourRun != nil || addingFavorites && layout.arrangement != .twoColumns)
                .overlay(alignment: .topLeading) { adder(layout, topInset: geo.safeAreaInsets.top) }
                .ignoresSafeArea(edges: .horizontal)
                .environment(\.settingsFoldBand, layout.arrangement == .oneColumn ? fold.horizontalBand : nil)
                // A turn or a fold goes from one list to two pages at once: neither fades over the other.
                .transaction(value: layout.arrangement) { $0.animation = nil }
                .accessibilityHidden(showsConnection && layout.cardPlace(around: fold) != .page && connectionDetails != nil)
                .overlay(alignment: .topLeading) { AnyView(connectionPane(layout, fold)) }
                // The search's field is another view there: it has the keyboard if the one before had it. Asked for once the old
                // one is gone, and from false: asked for while it still reads true, nothing would change.
                .onChange(of: layout.arrangement) {
                    guard searchKeyboard.comesBack(at: ProcessInfo.processInfo.systemUptime) else { return }
                    if layout.arrangement == .oneColumn { uncoverSearch() }
                    seeking = false
                    DispatchQueue.main.async { seeking = true }
                }
                .onChange(of: seeking) { _, has in
                    searchKeyboard.changed(has, at: ProcessInfo.processInfo.systemUptime)
                    #if DEBUG
                    print("settings: the search \(has ? "has" : "does not have") the keyboard")
                    #endif
                }
                // What a tapped badge says, over everything here.
                .overlayPreferenceValue(BadgeWhy.Key.self, alignment: .topLeading) { AnyView(BadgeCardPlace(why: $0, layout: layout)) }
                .onPreferenceChange(SettingsTourFrames.self) { tourFrames = $0 }
                .overlay(alignment: .topLeading) { settingsTour(layout, fold) }
                // Turned or folded with a card up: its rows are laid out anew, and scrolled to again.
                .onChange(of: layout) { if tourRun != nil { DispatchQueue.main.async { tourTurn += 1 } } }
            #if DEBUG
            // The console's line for the photo gates: how the pane sits on this screen, at each change.
            .onChange(of: layout.description, initial: true) { _, line in print("settings: " + line) }
            .onChange(of: page, initial: true) { _, p in print("settings: page " + (p?.rawValue ?? "first")) }
            #endif
        }
        .coordinateSpace(.named(SettingsFoldRest.pane))
        // The bars' colour over the whole screen: under the status bar and into the side insets too, as the
        // top bar's runs; the content keeps to the safe area.
        .background(Palette.bar.ignoresSafeArea())
        .tint(Palette.accent)
        // VoiceOver stays inside while it is open, the escape gesture closes it, and focus starts
        // on the Mac's name.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        // On a page, VoiceOver's escape gesture goes back to the first screen, as it does in a navigation; there, it
        // closes Settings. Done, Esc and ⌘. close it from anywhere.
        .accessibilityAction(.escape) { if page != nil, !showsConnection { goBack() } else { escape() } }
        // Settings closed: a test it runs is over (its picture would come back to a screen that shows it).
        .onDisappear { if !deep.isEmpty { client.connectionTester.stop() } }
        // Esc on a hardware keyboard closes it, with priority over the text and focus systems, as the
        // tour's and the pairing overlay's do: SwiftUI's `.cancelAction` shortcut on Done (kept for
        // ⌘.) does not ask for priority (docs/hardware-keyboard-plan.md §1).
        .background(EscapeKey(action: escape))
        // The Files rows' pickers, here once: the rows sit in `middle`, which ViewThatFits lays out twice.
        .fileImporter(isPresented: $filesPickerShown, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { client.sendFiles(FilePickers.sources(files: urls)) }
        }
        // Sponsors and Contributors' page, here once for the same reason.
        .sheet(isPresented: $thanksShown) { ThanksPage() }
        .sheet(isPresented: $tipsShown) { TipJarPage(device: device) }
        #if DEBUG
        // What to try by hand in a test build (Trials), once here for the same reason. Never in Release.
        .modifier(TrialsSheet(client: client))
        #endif
        .sheet(isPresented: $photosPickerShown) {
            PhotosPickerSheet { results in
                photosPickerShown = false
                FilePickers.send(results, client: client)
            }
            .ignoresSafeArea()
        }
        .onAppear {
            #if DEBUG
            Moves.step("rows made")
            #endif
            tipStore.settingsOpened()       // the App Store's tips, if it has any here: the Tip Jar's row
            // Opened at a row: its menu's page at once, with no motion of its own under the pane's.
            if let startRow, page == nil, let its = SettingsMenus.page(of: startRow) {
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { page = its }
            }
            headerFocus = page == nil ? .first : .page
            if offersTour { SettingsTourStore.keep(.shown) }
            #if DEBUG
            if let topic = SettingsTourStore.harnessStart { startSettingsTour(at: topic) }
            #endif
        }
        #if DEBUG
        .task { await SettingsHarness.run(harnessStep) }
        #endif
        // VoiceOver goes to the new page's title, and back to the menu it came from.
        .onChange(of: page) { old, new in
            if let old, tourRun == nil { tourPages.remove(old) }
            if new != nil { showsConnection = false }       // beside the fold the first screen's rows can open one with the card there
            if old != nil { startRowSeen = true }          // the page left: opened again by hand, it starts where it was
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(SettingsPane.openSeconds))
                if tourRun != nil { return }                // VoiceOver is on its card
                if new != nil { headerFocus = .page } else if let old { headerFocus = .menu(old) } else { headerFocus = .first }
            }
        }
        // The same for Connection Test's pages.
        .onChange(of: deep) { old, new in
            guard page != nil, old != new else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(SettingsPane.openSeconds))
                headerFocus = new.last.map(HeaderFocus.deep) ?? .page
            }
        }
        // A refused change: the control has already gone back to the Mac's value, and the reason
        // is in the footer or the note. The haptic is a no-op on an iPad.
        .sensoryFeedback(.warning, trigger: client.settingsRefusals)
        .onChange(of: client.settingsRefusals) { _, _ in
            AccessibilityNotification.Announcement(String(localized: "\(mac) kept its setting")).post()
        }
        .onChange(of: client.settingsProblem) { _, problem in
            if let problem { AccessibilityNotification.Announcement(problem).post() }
        }
        .task(id: client.connectedAt) {
            olderMac = false
            let elapsed = client.connectedAt.map { Date().timeIntervalSince($0) } ?? 0
            if elapsed < 2 { try? await Task.sleep(for: .seconds(2 - elapsed)) }
            if !Task.isCancelled { olderMac = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            frameRateRevision += 1
        }
        .onChange(of: storedFavorites) { changedFavorites = nil }          // another window's change too
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            let top = KeyboardEdge.top(note)
            if top != keyboardTop { keyboardTop = top }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.modeDidChangeNotification).receive(on: RunLoop.main)) { _ in
            frameRateRevision += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification).receive(on: RunLoop.main)) { _ in
            voiceOver = Self.voiceOverRunning
        }
    }

    // MARK: The pane's arrangement (SettingsPane.Layout)

    /// Two pages side by side where the layout has them, else the first screen and a menu's page over it (SettingsPager). Which
    /// menu is open, and where each screen was left, are this view's own, so a turn or a fold goes from one to the other with the
    /// same menu open.
    @ViewBuilder private func pages(_ l: SettingsPane.Layout) -> some View {
        if l.arrangement == .twoColumns {
            // The key row's editor needs the room of both: it comes over the two of them, and goes back to them.
            SettingsPager(page: keyRowPage, first: AnyView(book(l)), over: keyRowEditor(l),
                          width: l.span.width, fades: reduceMotion, motion: pageMotion, back: goBack, held: keyRowShown ? heldPull : nil,
                          nests: true, covered: tourRun != nil, moves: true)
        } else {
            SettingsPager(page: page, first: AnyView(spanned(l, nil)), over: page.map { pageOver(l, $0) },
                          width: l.span.width, fades: reduceMotion, motion: pageMotion, back: goBack, held: heldPull,
                          nests: page == .connection || page == .bar, covered: !deep.isEmpty || keyRowShown || tourRun != nil)
        }
    }

    private var keyRowPage: AnyHashable? { keyRowShown ? AnyHashable(KeyRowCopy.title) : nil }

    /// The key row's editor (KeyRowEditor) across the pane, over Bar and Keys or over two pages; it moves by itself: a key glides to
    /// where it goes.
    private func keyRowEditor(_ l: SettingsPane.Layout) -> AnyView? {
        guard keyRowShown else { return nil }
        return AnyView(KeyRowEditor(client: client, mac: client.macKeys, fold: duoFold, bottomInset: bottomInset, lead: -l.span.x,
                                    trail: l.span.width + l.span.x - l.size.width, back: goBack, close: close))
    }

    /// The pages side by side (SettingsBook), what stands on each SettingsMenus.leaves', with the way back over the leading page's
    /// column and Done at the trailing page's column's end.
    private func book(_ l: SettingsPane.Layout) -> some View {
        let leaves = SettingsMenus.leaves(page, deep), level = leaves.count - 2
        return SettingsBook(pages: leaves.enumerated().map { i, leaf in
                                SettingsBook.Page(id: leaf, x: l.stands(i - level), view: AnyView(leafPage(l, leaf, leads: i <= level, on: i == level)))
                            },
                            width: l.span.width, turn: l.turn, jump: jump, fades: reduceMotion, motion: pageMotion, held: keyRowShown ? nil : heldPull,
                            covered: keyRowShown || tourRun != nil, back: goBack) { shows in
            AnyView(SettingsPageHeader(title: nil, way: SettingsMenus.back(leaves), hint: SettingsMenus.backHint(leaves), shows: shows, words: nil,
                                       focus: $headerFocus, back: goBack) { doneButton }
                .headerRoom()
                .inColumn(x: l.header.x - l.span.x, width: l.header.width))
        }
    }

    /// One of them, laid out as the leading page (`leads`) or the trailing one: its header, then all its rows in one scroll view of
    /// its own, Disconnect under the important settings alone. `on`: it stands on the leading page now, not past it.
    private func leafPage(_ l: SettingsPane.Layout, _ leaf: SettingsMenus.Leaf, leads: Bool, on: Bool) -> some View {
        let column = leads ? l.mac : l.device, scroll = leads ? l.macScroll : l.deviceScroll, page = l.page(scroll)
        let screen = SettingsScreen(place: place(leaf), layout: SettingsPaneKey(opening: opening, l),
                                    opened: leaf == .first ? l.macScroll : l.deviceScroll)
        let list = SettingsMenus.rows(leaf, here)
        return VStack(spacing: 0) {
            leafHeader(leaf, words: l.headerWords, on: on).inColumn(x: column.minX - page.minX, width: column.width)
            if leaf == .menus { searchField.inColumn(x: column.minX - page.minX, width: column.width) }
            if leaf == .menus, finds {
                results(l, column: column, scroll: scroll, page: page)
            } else {
                rowsWithFoot(leaf == .first, footBottom: l.footBottom, bottom: l.bottom + tourRoom(leaf, l), column: column, scroll: scroll, page: page,
                             screen: screen, systemEdges: l.systemEdgeEffectHidden) {
                    if leaf == .first { tourOffer(l) }
                    rows(list)
                }
                    .modifier(ClearOfKeyboard(top: leaf == .menus && seeking ? keysTop : ownFields.top))
            }
        }
        .frame(width: page.width, height: l.size.height)
        // The menu favorites are added from stands over the list of menus, which is away meanwhile.
        .opacity(leaf == .menus && addingFavorites ? 0 : 1)
        .animation(.easeOut(duration: 0.3), value: leaf == .menus && addingFavorites)
        .allowsHitTesting(!(leaf == .menus && addingFavorites))
        .accessibilityHidden(leaf == .menus && addingFavorites)
    }

    /// Where a page's rows are left: the important settings and the list of menus together, as one list has them.
    private func place(_ leaf: SettingsMenus.Leaf) -> SettingsPlaceKeeper {
        switch leaf {
        case .first, .menus: return firstPlace
        case .page: return pagePlace
        case .deep(let deep): return deep == .test ? testPlace : figuresPlace
        }
    }

    /// A page's own header, under the pinned line: the Mac's name and its lines; over the list of menus the same, unseen, so both
    /// lists begin at one height; or the page's name. Recording's row stands on the leading page, whichever that is, never a scroll
    /// or a way back off, and the others keep its room.
    @ViewBuilder private func leafHeader(_ leaf: SettingsMenus.Leaf, words: CGFloat?, on: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            switch leaf {
            case .first: headerRow(words: words, done: false)
            case .menus: headerRow(words: words, done: false, focus: .unseen).opacity(0).allowsHitTesting(false).accessibilityHidden(true)
            case .page(let page): leafName(page.title, .page, words: words)
            case .deep(let deep): leafName(deep.title, .deep(deep), words: words)
            }
            recordingTopRow
                .padding(.horizontal, SettingsPane.Layout.headerInset)
                .opacity(on ? 1 : 0)
                .allowsHitTesting(on)
                .accessibilityHidden(!on)
        }
        // As tall as its lines and no taller: `hidden()` took half the page over the list of menus (iOS 27.1, 2026-12-25).
        .fixedSize(horizontal: false, vertical: true)
    }

    private func leafName(_ title: String, _ name: HeaderFocus, words: CGFloat?) -> some View {
        SettingsPageHeader(title: title, way: nil, words: words, focus: $headerFocus, name: name, back: goBack) { EmptyView() }.headerRoom()
    }

    /// The header, the two parts and Disconnect where the layout puts them, in the leading-edge space (so right
    /// to left mirrors them): one column, the header pinned over both
    /// parts and Disconnect under them, as the panel had them. Two pages side by side are `book`'s. Each part is laid out on its page (`page(macScroll)`, the whole
    /// screen in one column) and its scroll view goes on into the safe area beside the screen, so it takes a drag
    /// anywhere on the pane (`macScroll`, `deviceScroll`); the header, the rows and Disconnect keep to their
    /// column inside it (`inColumn`, and the scroll view's content margins). `page`: a menu's page, or nil for the
    /// first screen; both are there while a page is over the first screen (SettingsPager).
    @ViewBuilder private func arranged(_ l: SettingsPane.Layout, _ page: SettingsMenus.Page?, _ deep: SettingsMenus.Deep? = nil) -> some View {
        let macPage = l.page(l.macScroll)
        let edges = l.systemEdgeEffectHidden
        // What this screen holds (SettingsMenus): the first screen's rows or the page's, the Mac's and this device's.
        // Disconnect ends the first screen alone; a page ends with its rows.
        let content = deep?.content ?? page.map { SettingsMenus.content($0, here) } ?? SettingsMenus.firstScreen(here)
        let foot = page == nil
        let screen = SettingsScreen(place: page == nil ? firstPlace : deep == nil ? pagePlace : deep == .test ? testPlace : figuresPlace, layout: SettingsPaneKey(opening: opening, l))
        switch l.arrangement {
        case .oneColumn:
            VStack(spacing: 0) {
                header(page, deep, words: nil).inColumn(x: l.header.x - macPage.minX, width: l.header.width)
                if foot { searchField.inColumn(x: l.header.x - macPage.minX, width: l.header.width) }
                if foot, finds {
                    results(l, column: l.mac, scroll: l.macScroll, page: macPage)
                } else {
                    rowsWithFoot(foot, footBottom: l.footBottom, bottom: l.bottom + tourRoom(page.map { .page($0) } ?? .first, l), column: l.mac, scroll: l.macScroll, page: macPage,
                                 screen: screen, systemEdges: edges) {
                        if foot { tourOffer(l) }
                        rows(content.mac)
                        rows(content.device)
                    }
                }
            }
            .frame(width: macPage.width, height: macPage.height)
            .paneAt(x: macPage.minX, y: macPage.minY, in: l.size)
        case .twoColumns:
            // Two pages side by side are `book`'s.
            EmptyView()
        }
    }

    /// A menu's page; Bar and Keys with the key row's editor over it; Connection and Security with the test over it, and All Figures over that, each in a pager of its own.
    private func pageOver(_ l: SettingsPane.Layout, _ page: SettingsMenus.Page) -> AnyView {
        if page == .bar {
            return AnyView(SettingsPager(page: keyRowPage, first: AnyView(spanned(l, page)), over: keyRowEditor(l),
                                         width: l.span.width, fades: reduceMotion, motion: pageMotion, back: goBack, held: keyRowShown ? heldPull : nil, nests: true))
        }
        guard page == .connection else { return AnyView(spanned(l, page)) }
        func pager(_ under: AnyView, _ i: Int, over: AnyView?, nests: Bool) -> AnyView {
            AnyView(SettingsPager(page: deep.count > i ? deep[i] : nil, first: under, over: deep.count > i ? over : nil,
                                  width: l.span.width, fades: reduceMotion, motion: pageMotion, back: goBack,
                                  held: heldPull, nests: nests, covered: deep.count > i + 1))
        }
        let figures = pager(AnyView(spanned(l, page, .test)), 1, over: AnyView(spanned(l, page, .figures)), nests: false)
        return pager(AnyView(spanned(l, page)), 0, over: figures, nests: true)
    }

    /// `arranged` in the pager's width: the stream screen's between the insets beside it.
    private func spanned(_ l: SettingsPane.Layout, _ page: SettingsMenus.Page?, _ deep: SettingsMenus.Deep? = nil) -> some View {
        arranged(l, page, deep)
            .padding(.leading, -l.span.x)
            .padding(.trailing, l.span.x + l.span.width - l.size.width)
    }

    /// The first screen's rows with Disconnect under them (`withDisconnect`), or a page's alone in their scroll view
    /// (`part`), `bottom` kept under them where the scroll view reaches the screen's bottom edge.
    @ViewBuilder private func rowsWithFoot<Content: View>(_ foot: Bool, footBottom: CGFloat, bottom: CGFloat, column: CGRect,
                                                          scroll: CGRect, page: CGRect, screen: SettingsScreen,
                                                          systemEdges: SettingsPane.Edges,
                                                          @ViewBuilder _ content: () -> Content) -> some View {
        if foot {
            withDisconnect(footBottom: footBottom, column: column, scroll: scroll, page: page, screen: screen,
                           systemEdges: systemEdges, content)
        } else {
            part(bottom: bottom, column: column, scroll: scroll, page: page, screen: screen, systemEdges: systemEdges, content)
        }
    }

    /// Rows, then Disconnect, in reach either way, as the panel had them: right under the rows while they fit
    /// (an iPad's tall column), else pinned under the rows' scroll view; `footBottom` under it either way
    /// (SettingsPane.Layout's: the home indicator's room at the screen's foot), so it never sits in that room: the
    /// rows fit only if it is left under Disconnect too.
    /// The rows and Disconnect in `column`, on the part's `page`; the rows' scroll view, where they scroll, is
    /// `scroll` (`part`).
    @ViewBuilder private func withDisconnect<Content: View>(footBottom: CGFloat, column: CGRect, scroll: CGRect, page: CGRect,
                                                            screen: SettingsScreen, systemEdges: SettingsPane.Edges,
                                                            @ViewBuilder _ content: () -> Content) -> some View {
        // Favorites that come, go and change into Edit's rows move what is under them, too.
        let rows = VStack(alignment: .leading, spacing: 0) { content() }
            .animation(favoritesMotion, value: FavoritesSection.Look(shown: favoritesShown, editing: editingFavorites))
            // The offer goes and the rows under it glide up to its place.
            .animation(favoritesMotion, value: offerShows)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                // The offer went: where the rows fit without scrolling, Disconnect goes up with them.
                withAnimation(offersTour && offerGone ? favoritesMotion : nil) { rowsRoom.height = height + ScrollEdgeFade.height }
            }
        let x = column.minX - page.minX
        // While favorites are added the rows scroll whatever their height, no taller than they are, so the page can follow the
        // newest above the keyboard; Disconnect stays right under them.
        let scrolling = VStack(spacing: 0) {
            part(bottom: 0, column: column, scroll: scroll, page: page, screen: screen, systemEdges: systemEdges) { rows }
                .modifier(ClearOfKeyboard(top: addingFavorites ? keysTop : ownFields.top))
                .modifier(HugsRows(on: addingFavorites || offersTour, room: rowsRoom))
            foot.inColumn(x: x, width: column.width).padding(.bottom, footBottom)
            if addingFavorites || offersTour { Spacer(minLength: 0) }
        }
        // Rows that scrolled as Settings was closed are not made a second time to see whether they fit: making both is most of the
        // wait before an opening's first frame (docs/full-rate-plan.md, "Before the first frame").
        // Nor in an opening with the offer: the rows that scroll with it may fit without it, and stay the same view as it goes.
        if offersTour || screen.place.start(screen.scrolling(scroll)).scrolls {
            scrolling
        } else {
            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    rows
                        .padding(.top, ScrollEdgeFade.height)
                        .dynamicTypeSize(...Self.largestRowType)
                        .inColumn(x: x, width: column.width)
                    foot.inColumn(x: x, width: column.width)
                    Spacer(minLength: footBottom)
                }
                // Never what fits while favorites are added; rows that scroll already stay as they stand.
                .frame(minHeight: addingFavorites ? 100_000 : nil)
                scrolling
            }
        }
    }

    /// One part's rows in a scroll view of their own, which bounces only where they do not fit. The scroll view
    /// spans `scroll` (SettingsPane.Layout's: the part's page, the whole screen in one column, out to the screen's
    /// edges through the safe area beside it), and the rows keep to `column` inside it, so a drag beside them
    /// scrolls them too (Noah, 2026-11-23: "on iPad in landscape, you have to touch the middle 3rd of the display
    /// to scroll instead of anywhere on the screen"). The scroll view is laid out on its `page` and as wide as
    /// `scroll`, on to the screen's edge wherever the page meets one: the pager has taken the safe area there, so none is
    /// left inside, and the column's place is measured from `scroll`'s leading edge, as the scroll view's content
    /// margins. Every width is said, none found (2026-12-22): found by `ignoresSafeArea`, it followed where a page was as it
    /// slid, and a row that asked for more than its column moved the whole page beside its place (Touch and Trackpad on
    /// the Duo's cover, 13 pt).
    /// Its indicator is at its trailing edge, as in a system list whose rows keep a readable width. `bottom`: the
    /// room kept under the rows where the scroll view reaches the screen's bottom edge (the home indicator's), so
    /// they scroll under it and their last line rests above it. Its edges fade (`ScrollEdgeFade`), so a row cut by
    /// the header or Disconnect reads as scrolled away; the rows begin under the top's fade. iOS's own
    /// scroll edge effect stays off it at `systemEdges` (SettingsPane.Layout's `systemEdgeEffectHidden`: every
    /// edge), so the fade is the only one it has (`SystemEdgeEffect`).
    private func part<Content: View>(bottom: CGFloat, column: CGRect, scroll: CGRect, page: CGRect, screen: SettingsScreen,
                                     systemEdges: SettingsPane.Edges,
                                     @ViewBuilder _ content: () -> Content) -> some View {
        let rows = content(), screen = screen.scrolling(scroll)
        // The column as the scroll view's content margins at its sides, not as padding round the rows: the scroll
        // view lays the rows out at the column's width and places them, pixel for pixel as when it was the column's
        // width wherever the column falls on whole points (the book pose, an upright iPhone, the cover); padded,
        // they were drawn a fraction of a pixel off there. Full Screen's footnote breaks "them back." onto a second
        // line at 600 pt either way: its words need a little more than the 572 pt the column leaves them
        // (docs/steps/2026-11-18-settings-pane.md, 2026-11-24).
        let margins = EdgeInsets(top: 0, leading: max(0, column.minX - scroll.minX), bottom: bottom,
                                 trailing: max(0, scroll.maxX - column.maxX))
        return ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { rows }
                    .frame(width: column.width, alignment: .leading)
                    .padding(.top, ScrollEdgeFade.height)
                    .coordinateSpace(.named(SettingsPlaceKeeper.rows))
            }
            .scrollIndicatorsFlash(onAppear: true)
            .scrollBounceBehavior(.basedOnSize)
            .modifier(StartAnchor(atEnd: Self.startsAtEnd))
            .settingsStart(screen)
            // Half open with the fold across them, the rows come to rest with it between two of them.
            .modifier(SettingsFoldRest())
            .contentMargins([.leading, .bottom, .trailing], margins, for: .scrollContent)
            .modifier(SystemEdgeEffect(hidden: systemEdges))
            .modifier(ScrollEdgeFade())
            .modifier(ScrollAreaOutline())
            .frame(width: scroll.width)
            .padding(.leading, scroll.minX - page.minX)
            .padding(.trailing, page.maxX - scroll.maxX)
            .dynamicTypeSize(...Self.largestRowType)
            // Where the person left these rows, through a turn, a fold or a closing (SettingsPlaceKeeper).
            .environment(\.settingsScreen, screen)
            .settingsPlace(screen, reader)
            .onAppear { if let id = startRow ?? Self.startsAt, startRow == nil || !startRowSeen { reader.scrollTo(id, anchor: .top) } }
            // A menu opened at one of its settings, and the newest favorite, kept in sight as it is added.
            .onAppear { if let landing { reader.scrollTo(landing.place, anchor: Self.landingAnchor) } }
            .onChange(of: landing) { _, landing in if let landing { reader.scrollTo(landing.place, anchor: Self.landingAnchor) } }
            // The Settings Tour's card: its rows near the top, at once, under the dim.
            .onAppear { if let id = tourScroll { reader.scrollTo(id, anchor: Self.tourAnchor) } }
            .onChange(of: tourTurn) { if let id = tourScroll { reader.scrollTo(id, anchor: Self.tourAnchor) } }
            .onChange(of: sought) { reader.scrollTo(SettingsFound.top, anchor: .top) }
            .onChange(of: favoritesAdded) { DispatchQueue.main.async { reader.scrollTo(FavoritesSection.foot) } }
            // And Add a Favorite whole over the keyboard as it comes up with the menu.
            .onChange(of: keysTop) { _, top in
                if addingFavorites, top != nil { DispatchQueue.main.async { reader.scrollTo(FavoritesSection.foot) } }
            }
            #if DEBUG
            .onChange(of: harnessScroll) { _, id in if let id { reader.scrollTo(id, anchor: .center) } }
            #endif
        }
    }

    // MARK: The Settings Tour (SettingsTourPolicy, SettingsTourOverlay; Noah, 2026-12-28)

    /// The offer, first in the first screen's rows.
    @ViewBuilder private func tourOffer(_ l: SettingsPane.Layout) -> some View {
        if offerShows {
            SettingsTourOffer(oneLine: SettingsTourPolicy.oneLine(height: l.size.height), notNow: {
                client.noteAction()
                offerGone = true
                headerFocus = .first
            }, showMe: { startSettingsTour() })
            .transition(.opacity.lettingGo)
        }
    }

    /// What its cards go by, now.
    private var tourFacts: SettingsTourFacts {
        // Where its row can be turned on: Face ID or Touch ID there and set up.
        let unlock = UnlockPasswordStore.availability()
        return SettingsTourFacts(here: here, mac: client.tourMac, unlockName: UnlockPolicy.Copy.unavailable(unlock, device: device) == nil ? unlock.method?.name : nil,
                                 unlockOn: client.session?.macID.map(UnlockPasswordStore.isSaved) == true, laptopOn: laptopKeyboard, skipped: SettingsTourStore.skipped)
    }

    /// From Show Me, and from its row in About and Help: what else is open over the rows goes first.
    private func startSettingsTour(at topic: SettingsTourTopic? = nil) {
        guard tourRun == nil, let run = SettingsTourRun(SettingsTourPolicy.steps(tourFacts), at: topic) else { return }
        client.noteAction()
        SettingsTourStore.keep(.started)
        leaveFavorites()
        sought = ""
        landing = nil
        showsConnection = false
        offerGone = true
        show(run)
    }

    /// A card, its page under it: over the first screen a page slides in and back as by hand; from one page to another the next takes
    /// its place at once, under the dim.
    private func show(_ run: SettingsTourRun) {
        let to = run.at.page, slides = page == nil || to == nil
        if let to { tourPages.insert(to) }
        if let to, page != to {
            if page == nil { firstPlace.opens(to) }
            pagePlace.forget()
        }
        jump = 1
        withAnimation(pageMotion) {
            tourRun = run
            if slides { goTo(to) }
        }
        if !slides { goTo(to) }
        tourTurn += 1
    }

    private func goTo(_ to: SettingsMenus.Page?) {
        keyRowShown = false
        deep = []
        if page != to { page = to }
    }

    /// Done, Skip and Set Up Sill: Settings stays on the page the card was on.
    private func endSettingsTour() {
        client.noteAction()
        withAnimation(.easeOut(duration: 0.2)) { tourRun = nil }
        headerFocus = page == nil ? .first : .page
    }

    /// Where the card's rows are in their list (`rows`, `one`), and how far up they go.
    private var tourScroll: AnyHashable? {
        guard let run = tourRun, let first = SettingsTourPolicy.targets(run.at, tourFacts).first else { return nil }
        switch first {
        case .row(let row): return AnyHashable(row)
        case .setting(let setting): return AnyHashable(Landing.Place(setting: setting))
        }
    }
    private static let tourAnchor = UnitPoint(x: 0.5, y: SettingsTourPolicy.anchor)

    /// The room under a page's rows for the card, on the pages the tour has been on.
    private func tourRoom(_ leaf: SettingsMenus.Leaf, _ l: SettingsPane.Layout) -> CGFloat {
        guard case .page(let page) = leaf, tourPages.contains(page) else { return 0 }
        return SettingsTourPolicy.roomUnder(height: l.size.height)
    }

    /// Its layer over the pane. The card keeps to the page its rows are on, where there are two.
    private func settingsTour(_ l: SettingsPane.Layout, _ fold: FoldInfo) -> AnyView {
        guard let run = tourRun else { return AnyView(EmptyView()) }
        let facts = tourFacts
        return AnyView(
            SettingsTourOverlay(run: run, copy: SettingsTourPolicy.copy(run.at, facts, mac: client.macName, device: device, voiceOver: voiceOver),
                                targets: SettingsTourPolicy.targets(run.at, facts), frames: tourFrames,
                                room: { lit in
                                    let leading = l.onScreen(l.page(l.macScroll)), trailing = l.onScreen(l.page(l.deviceScroll))
                                    let on = lit.map { leading.contains(CGPoint(x: $0.midX, y: leading.midY)) } ?? (run.at.page == nil)
                                    return SettingsTourPolicy.Room(page: on ? leading : trailing, bottomInset: l.bottom,
                                                                   bend: l.arrangement == .oneColumn ? fold.horizontalBand : nil)
                                },
                                screen: l.size,
                                next: { if let next = run.next { client.noteAction(); show(next) } else { endSettingsTour() } },
                                back: { if let back = run.back { client.noteAction(); show(back) } },
                                skip: endSettingsTour,
                                setUp: { endSettingsTour(); setUpAgain() }, device: device)
                .transition(.opacity.lettingGo))
    }

    // MARK: The search (SettingsSearch, SettingsSearchView; Noah, 2026-12-25)

    /// Over the list of menus on two pages, going to the left page with it; under the header where Settings is one list.
    private var searchField: some View {
        SettingsSearchField(typed: $sought, focused: $seeking)
            .padding(.top, 12)
            .dynamicTypeSize(...Self.largestPinnedType)
    }

    /// What is typed finds, in place of the list: the settings' own rows, each menu's under its name. They stay as they are while
    /// one of them is changed, whatever that does to the words under it.
    private func results(_ l: SettingsPane.Layout, column: CGRect, scroll: CGRect, page: CGRect) -> some View {
        let found = soughtKept.groups(entries(SettingsMenus.settings(here)), typed: sought)
        return part(bottom: l.bottom, column: column, scroll: scroll, page: page,
                    screen: SettingsScreen(place: foundPlace, layout: SettingsPaneKey(opening: opening, l)), systemEdges: l.systemEdgeEffectHidden) {
            SettingsFound(groups: found, typed: sought, mac: mac, opened: self.page, row: foundRow, open: open)
                .id(SettingsFound.top)
                .environment(\.settingsSought, SettingsSought(typed: sought, found: found))
        }
        .scrollDismissesKeyboard(.immediately)
        .modifier(ClearOfKeyboard(top: seeking ? keysTop : ownFields.top))
    }

    /// A setting among them: its row as Favorites have it, and App Icon and Around the Camera with their pictures, in one row that
    /// scrolls sideways.
    private func foundRow(_ setting: SettingsMenus.Setting) -> AnyView {
        guard setting.pictures else { return favoriteRow(setting) }
        return AnyView(VStack(alignment: .leading, spacing: 0) {
            RowName(title(setting, mac: mac)).foregroundStyle(Palette.text)
                .padding(.horizontal, 14)
                .padding(.top, 11)
                .accessibilityAddTraits(.isHeader)
            if setting == .appIcon { AppIconPicker(oneRow: true) } else { control(setting) }
        })
    }

    /// A little under the rows' top, so what is over the setting shows.
    private static let landingAnchor = UnitPoint(x: 0.5, y: 0.1)

    // MARK: Header and foot (pinned)

    /// `words`: how wide the Mac's name and lines may be (the book pose: the leading page's column, so they keep
    /// off the fold); nil: the row's room beside Done.
    private func header(_ page: SettingsMenus.Page?, _ deep: SettingsMenus.Deep? = nil, words: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let page {
                pageHeader(page, deep, words: words)
            } else {
                headerRow(words: words)
            }
            // While this window counts or records (#284): Cancel or Stop, pinned under the header in every pose,
            // never a scroll away (set-070-b: the recording branch's top row, in the whole-screen pane's header).
            recordingTopRow
                .padding(.horizontal, SettingsPane.Layout.headerInset)
        }
    }

    /// What the header's line and its card say about this connection; nil where its hellos were not read.
    private var connectionDetails: ConnectionDetails? {
        var system = KeyExchange.thisSystem, pairedAt = client.provenMacID.flatMap(client.savedMac)?.pairedAt
        #if DEBUG
        if let mock = UserDefaults.standard.string(forKey: "SillMockKeyExchange") {
            if mock == "olddevice" { system = 18 }              // the harness's older iPhone
            pairedAt = pairedAt ?? MockCatalog.pairedAt
        }
        #endif
        let facts = ConnectionFacts(exchange: client.keyExchange, standing: client.quantumStanding, route: remoteRoute?.phrase ?? client.route?.word, since: client.connectedAt, pairedAt: pairedAt)
        return ConnectionDetails(facts, side: .device(mac: mac, device: device), ownSystem: system, now: Date())
    }

    /// Whether this connection is quantum-safe, and what it needs when it is not, and the Mac's identity (docs/post-quantum-plan.md, steps
    /// 2 and 3): a line under the readout, which a tap opens. Its 44 pt lie over the lines beside it, which take no tap.
    private func connectionLine(_ details: ConnectionDetails) -> some View {
        Button {
            client.noteAction()
            withAnimation(pageMotion) { showsConnection = true }
        } label: {
            ConnectionLine(details: details)
                .padding(.vertical, 12)
                .padding(.trailing, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -12)
        .padding(.trailing, -12)
        .font(.footnote)
        .foregroundStyle(Palette.muted)
        .accessibilityLabel(details.spoken)
        .accessibilityHint(ConnectionDetails.hint)
        .accessibilityFocused($headerFocus, equals: .connection)
    }

    private func connectionPane(_ layout: SettingsPane.Layout, _ fold: FoldInfo) -> some View {
        ConnectionPane(details: showsConnection ? connectionDetails : nil, layout: layout, fold: fold, fades: reduceMotion, motion: pageMotion,
                       focus: $headerFocus, back: closeConnection) { doneButton }
    }

    private func closeConnection() {
        client.noteAction()
        withAnimation(pageMotion) { showsConnection = false }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(SettingsPane.openSeconds))
            headerFocus = .connection
        }
    }

    /// DEBUG `-SillConnectionDetails 1`: the card open as Settings opens, for a harness photo.
    private static var connectionAtStart: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "SillConnectionDetails")
        #else
        return false
        #endif
    }

    /// `done`: Done at its end, but on two pages side by side, where it is pinned over them (`book`).
    private func headerRow(words: CGFloat?, done: Bool = true, focus: HeaderFocus = .first) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                // The page's title: the Mac's name, larger than the panel's headline.
                Text(client.macName.isEmpty ? String(localized: "Mac") : client.macName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($headerFocus, equals: focus)
                if let state = client.settings.host {
                    // The round trip follows the client's closed seconds; nothing else of the panel does.
                    EachSecond(second: client.linkSecond) { second in
                        VStack(alignment: .leading, spacing: 1) {
                            // Wraps rather than cutting the bitrate off at larger text sizes; each
                            // value keeps its unit (no-break spaces), and a wrap falls after a "·".
                            // It ends in how this device's connection reaches the Mac, the connect
                            // screen's word; "Direct" is the old "Connected directly" line.
                            Text(Self.readout(state.stream, route: client.route))
                                .fixedSize(horizontal: false, vertical: true)
                            // Its own line: beside the numbers it never fit the panel's width, and it
                            // is what confirms the Virtual Display switch took effect.
                            if state.stream?.onVirtualDisplay == true {
                                Text("On the virtual display")
                            }
                            // From afar, how, with the round trip (it needs no clock agreement between
                            // the two devices, unlike frame age); the readout above then ends in the
                            // bitrate. Wraps like the readout (larger text on the outer display cut it
                            // off), after a "·" as the readout does, and never inside the route: its
                            // spaces are no-break ones, as on the Mac's card (at xxLarge on the outer
                            // display it read "Connected through" / "Tailscale · 48 ms").
                            if let r = remoteRoute {
                                Text("Connected \(r.phrase.replacingOccurrences(of: " ", with: "\u{00A0}"))\u{00A0}· \(Self.rttText(second))")
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            // Away from home (docs/remote-bundle-plan.md §5.8): which quality this
                            // connection's Mac runs for it, from the Mac's word. Its own line, wrapping
                            // like the readout; the quality kept whole.
                            if let line = AwayCopy.headerLine(state.away) {
                                Text(line.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Palette.muted)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Self.spokenReadout(state.stream, route: client.route, remote: remoteRoute,
                                                               rttMs: second?.rtt?.median)
                                            + (AwayCopy.headerLine(state.away)?.spoken ?? ""))
                    }
                    if let details = connectionDetails { connectionLine(details) }
                }
                // A locked Mac's lists have no windows while it shows nothing of itself (its LockPolicy,
                // docs/locked-mac-plan.md): why, under the readout, its own element for VoiceOver.
                if let why = client.lockWhy {
                    // The off-console view's own (docs/off-console-plan.md): the picture is this account's, live.
                    Text(client.lockView ? LockedMac.viewPanelLine : LockedMac.line(mac: client.macName, why: why))
                        .font(.footnote)
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: words, alignment: .leading)
            if done {
                Spacer(minLength: 8)
                doneButton
            }
        }
        .headerRoom()
    }

    /// A menu's page's header (SettingsPageHeader): "‹ Settings", back to the first screen, with Done, over the page's name.
    /// The header's insets, type and Done are the first screen's.
    private func pageHeader(_ page: SettingsMenus.Page, _ deep: SettingsMenus.Deep?, words: CGFloat?) -> some View {
        SettingsPageHeader(title: deep?.title ?? page.title, way: deep?.back ?? SettingsMenus.back, hint: deep?.backHint ?? SettingsMenus.backHint, words: words, focus: $headerFocus, name: deep.map(HeaderFocus.deep) ?? .page, back: goBack) { doneButton }
            .headerRoom()
    }

    /// Done: closes Settings from the first screen or a page (while favorites are added it is under their menu, which ⌘. closes). A 44 pt tall tap area (the word alone is about 42×22)
    /// without moving the header: the padding and the shape sit inside the label, which is what the button
    /// hit-tests, and the layout takes them back outside.
    private var doneButton: some View {
        Button(action: { addingFavorites ? closeAdding() : close() }) {
            Text("Done")
                .padding(.vertical, 11)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
        }
        .padding(.vertical, -11)
        .padding(.horizontal, -4)
        .font(.body.weight(.semibold))
        // ⌘. (and Esc where SwiftUI gets it first); Esc itself is the panel's EscapeKey.
        .keyboardShortcut(.cancelAction)
    }

    /// Opens a menu's page (SettingsMenus), sliding it in over the first screen, which keeps its place, or beside the list of
    /// menus. From that list, while a menu is open beside it, another takes its place at once and nothing slides.
    private func open(_ p: SettingsMenus.Page, at setting: SettingsMenus.Setting? = nil) {
        leaveFavorites()
        land(at: setting)
        guard page != p else { return }
        client.noteAction()
        keyRowShown = false
        firstPlace.opens(p)
        pagePlace.forget()
        guard page == nil else { page = p; return }
        jump = 1
        withAnimation(pageMotion) { page = p }
    }

    /// The page that opens goes to `setting` (`part`) and lights it (`LandedRow`), once: laid out again later it stays where it is.
    private func land(at setting: SettingsMenus.Setting?) {
        landing = setting.map { Landing(setting: $0, turn: (landing?.turn ?? 0) + 1) }
        guard let now = landing else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(SettingsPane.openSeconds + 1))
            if landing == now { landing = nil }
        }
    }

    /// Connection Test, from its row or from the slow link's warning on the first screen, which opens its menu's page under it.
    private func openTest() {
        guard deep.isEmpty else { return }          // its row beside it, marked
        leaveFavorites()
        landing = nil
        client.noteAction()
        jump = page == nil ? 2 : 1
        testPlace.forget()
        if page == nil { firstPlace.opens(.connection); pagePlace.forget() }
        withAnimation(pageMotion) { page = .connection; deep = [.test] }
    }

    /// The key row's editor, from its row wherever that is: Bar and Keys opens under it.
    private func openKeyRow() {
        guard !keyRowShown else { return }
        leaveFavorites()
        landing = nil
        client.noteAction()
        jump = 1
        if page == nil { firstPlace.opens(.bar) }
        if page != .bar { pagePlace.forget() }
        withAnimation(pageMotion) { page = .bar; deep = []; keyRowShown = true }
    }

    private func openFigures() {
        guard deep.last != .figures else { return }
        client.noteAction()
        jump = 1
        figuresPlace.forget()
        withAnimation(pageMotion) { deep = [.test, .figures] }
    }

    /// DEBUG `-SillSettingsDeep test|figures`, with `-SillSettingsPage connection`: open there, for a harness photo.
    private static var deepAtStart: [SettingsMenus.Deep] {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "SillSettingsDeep").flatMap(SettingsMenus.Deep.init(rawValue:)) {
        case .test?: return [.test]
        case .figures?: return [.test, .figures]
        case nil: return []
        }
        #else
        return []
        #endif
    }

    /// Connection Test's row, first on Connection and Security.
    @ViewBuilder private var connectionTestRow: some View {
        Rows { one(.connectionTest) }
        .padding(.bottom, 12)
    }

    private var testTop: some View { testRows(.top) }
    private var testParts: some View { testRows(.parts) }
    private var testMore: some View { testRows(.more) }
    private var figuresFirst: some View { testRows(.figuresFirst) }
    private var figuresRest: some View { testRows(.figuresRest) }
    private func testRows(_ group: ConnectionTestRows.Group) -> some View {
        ConnectionTestRows(group: group, tester: client.connectionTester, device: device, mac: mac, macSymbol: client.sessionMacSymbol,
                           frameRates: client.frameRates,
                           openFigures: openFigures, figuresOpen: deep.contains(.figures),
                           // From beside All Figures, which has none while it runs: back to the test, which shows it.
                           starts: { if deep.last == .figures { goBack() } })
    }

    /// Back to the first screen from a page: "‹ Settings", ⌘[, the swipe in from the leading edge, VoiceOver's escape.
    private func goBack() {
        guard page != nil, tourRun == nil else { return }
        client.noteAction()
        if keyRowShown {
            withAnimation(pageMotion) { keyRowShown = false }
            return
        }
        if let top = deep.last {
            if top == .test { client.connectionTester.stop() }
            withAnimation(pageMotion) { _ = deep.removeLast() }
            return
        }
        withAnimation(pageMotion) { page = nil }
    }

    #if DEBUG
    /// One of `-SillSettingsGo`'s steps (SettingsHarness), by the path a finger's takes.
    private func harnessStep(_ step: SettingsHarness.Step) {
        switch step {
        case .open(let p): open(p)
        case .back: goBack()
        case .scrollToMenu(let p): harnessScroll = AnyHashable(p)
        case .scrollToRow(let r): harnessScroll = AnyHashable(r)
        case .swipe(let share): harnessPull = share
        case .lift: harnessPull = nil
        case .roll(let seconds): FullRate.roll(seconds)
        case .touch: SettingsTouch.say()
        case .rest(let at): SettingsTouch.letGo(at)
        case .turn(let size, let fold): harnessScreen = (size, fold)
        case .seek(let words):
            sought = words
            seeking = true
        case .reach(let setting): if let menu = setting.menu { open(menu, at: setting) }
        case .add: addFavorites()
        case .type(let words): harnessTyped = words
        case .pick(let setting): toggleFavorite(setting)
        case .shut: closeAdding()
        case .edit: editingFavorites.toggle()
        case .minus(let setting): harnessHeld = .asked(setting)
        case .carry(let setting, let by): harnessHeld = .carried(setting, by)
        case .finger(let setting, let ways): Task { await FavoriteGrip.Coordinator.finger(on: setting, ways) }
        case .up: FavoriteGrip.Coordinator.up()
        }
    }
    #endif

    /// A page's motion: the pane's own, or a fade under Reduce Motion.
    private var pageMotion: Animation { reduceMotion ? .easeOut(duration: 0.2) : .settingsMove }

    /// Disconnect, in Leave's old place of honour: the bar's last slot is Settings now.
    private var foot: some View {
        Button(action: { client.disconnect() }) {
            // The header already names the Mac: when a long name leaves no room, "Disconnect"
            // alone says enough (a truncated "Disconnect from…ah's MacBook Pro" read badly).
            ViewThatFits(in: .horizontal) {
                Label("Disconnect from \(mac)", systemImage: "xmark.circle").lineLimit(1)
                Label("Disconnect", systemImage: "xmark.circle").lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.accent)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
        .accessibilityLabel(String(localized: "Disconnect from \(mac)"))
        .padding(.top, 10)
        .dynamicTypeSize(...Self.largestPinnedType)
    }

    // MARK: The Mac's rows (each shows while the Mac's settings do; SettingsMenus puts them)

    /// Over Quality, Resolution and Frame Rate on the first screen: what to know before touching anything there, the
    /// encoder, a refused change, the link.
    @ViewBuilder private var notices: some View {
        if let state = client.settings.host {
            if state.softwareEncoder {
                // Neither a restart nor a return is promised: hosts before 2026-09-25 keep the
                // software encoder until they relaunch, newer ones go back by themselves.
                Callout(text: String(localized: "\(mac)’s hardware encoder is busy or not responding, so for now streams run at up to 60 fps at Standard."))
            }
            if let problem = client.settingsProblem {
                Callout(text: problem)
            }
            // The link cannot carry the quality (the Mac's own judgement, docs/remote-bundle-plan.md
            // §6.7): what it recommends, with a button that picks it. From an older Mac, which
            // judges nothing, the round-trip test away from home as before.
            // A stream made fast by High Frame Rate Away: 60 fps first, this device's own switch, before a lower quality.
            if let callout = AwayCopy.callout(link: state.link, away: state.away, mac: mac, rateFromSwitch: client.rateFromSwitch) {
                Callout(text: callout.text, button: callout.button.map { b in
                    Callout.Action(title: b.title, spoken: b.spoken) {
                        if let change = b.change { client.changeSettings(change) } else { highFrameRateAway = false; client.noteAction() }
                    }
                }, test: openTest)
            } else if AwayCopy.showsRttCallout(away: state.away, remote: remoteRoute != nil, slowLink: client.slowLink) {
                Callout(text: String(localized: "The picture is arriving slowly from \(mac). Choose Low quality or Standard resolution."), test: openTest)
            }
            // The encoder can't hold the rate in HDR: the notice's words and its levers, for when it was closed.
            if let hdr = state.hdr, let about = hdr.keepsUpAt, let stream = state.stream {
                Callout(text: HDRWords.noticeTitle(rate: stream.fps) + ". " + HDRWords.noticeBody(mac: mac, about: about),
                        levers: HDRLeverButtons(rate: stream.fps, levers: HDRLever.offered(rate: stream.fps, about: about, rates: client.frameRates, captureScale: state.settings.captureScale,
                                                                                                      paired: state.takesVirtualDesktop),
                                                leading: true) { client.changeSettings($0.change) })
            }
        }
    }

    /// A refused change's callout over a page's Mac rows: the control has gone back to the Mac's value, and why is here.
    @ViewBuilder private var problemNotice: some View {
        if client.settings.host != nil, let problem = client.settingsProblem {
            Callout(text: problem)
        }
    }

    /// Quality, Resolution and Frame Rate, most-changed first, with their footnotes: what Quality counts, which quality
    /// these rows set away from home or at home, and that a change applies to every device and restarts the stream.
    @ViewBuilder private var stream: some View {
        if let state = client.settings.host, let shown = client.settings.displayed {
            let notes = SettingsLook.shown.notes
            let away = AwayCopy.footnote(state.away, mac: mac, remoteAccessOn: client.macInfo?.remoteAccess == true)
            streamRows(shown)
            if notes.contains(.quality) { Footnote(text: streamFooter) }
            // Which quality these rows set, away from home or at home.
            if let away { Footnote(text: away, top: notes.contains(.quality) ? 0 : 6) }
            if notes.contains(.applies) { Footnote(text: appliesToEveryDevice, top: 0) }
            if notes.contains(.now) { Footnote(text: qualityNow(shown), top: away == nil ? 6 : 0) }
            // Why the card's Full Screen row is dimmed, in the looks that have it there.
            if SettingsLook.shown.fullScreenInCard, let fullScreen, fullScreen.note != FullScreenPolicy.Copy.footnote {
                Footnote(text: fullScreen.note, top: 0)
            }
        }
    }

    /// The Mac's settings have not come: still loading, or a Mac that sends none (an older Sill), in their place on the
    /// first screen and on each page that has the Mac's rows.
    @ViewBuilder private var macStatus: some View {
        if olderMac {
            Label("Update Sill on \(mac) to change these from here.", systemImage: "arrow.down.circle")
                .font(.body)
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 4)
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(Palette.muted)
                Text("Loading settings…")
            }
            .font(.footnote)
            .foregroundStyle(Palette.muted)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 4)
        }
    }

    /// Under the Mac's rows that every device shares: the card on the first screen, and on Picture and Display.
    private var appliesToEveryDevice: String { SettingsLook.applies(device: device, mac: mac) }

    /// Picture and Display's note after the Mac's rows (SettingsMenus.Row.appliesNote).
    @ViewBuilder private var appliesNote: some View {
        if client.settings.host != nil {
            Footnote(text: appliesToEveryDevice)
        }
    }

    /// As in the Mac's Settings › Streaming: its own group, the Mac's name for it, and what it trades away.
    @ViewBuilder private var prioritizeSpeed: some View {
        if client.settings.host != nil, client.settings.displayed != nil {
            Rows {
                one(.prioritizeSpeed)
            }
            Footnote(text: prioritizeSpeedNote)
        }
    }

    @ViewBuilder private var virtualDisplay: some View {
        if let state = client.settings.host, let shown = client.settings.displayed {
            Rows {
                one(.virtualDisplay)
                // Fill the Picture (issue #518), right under it: how a window that can't get as small as the picture
                // shows, on the virtual display or where it is. No row for a Mac without it.
                if shown.fillPicture != nil {
                    RowDivider()
                    one(.fillPicture)
                }
            }
            if let note = state.virtualDisplayNote {
                Footnote(text: note, warning: true)
            } else {
                Footnote(text: virtualDisplayNote)
            }
            if let fills = shown.fillPicture {
                Footnote(text: FillPictureWords.footnote(on: fills), top: 0)
            }
        }
    }

    /// The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md): a desktop of the Mac's own after its screens, the
    /// Desktop button's last stop, for every device. Set from a paired device alone, home or away (the ledger's rule
    /// 11), off and disabled while the Mac says it cannot make it (its note under it); turning it on shows it to this
    /// device at once. No row for a Mac without it. #393's whole-screen pane moves this row into its Mac part.
    @ViewBuilder private var virtualDesktop: some View {
        if let state = client.settings.host, let shown = client.settings.displayed, let vdesk = shown.virtualDesktop {
            let vstate = state.virtualDesktopState
            let paired = state.takesVirtualDesktop
            Rows {
                one(.virtualDesktop)
                // Open Apps on the Virtual Desktop (2026-11-29), right under it and set the same way (the ledger's
                // rules 9 and 11): it means nothing while the Virtual Desktop is off, so it is disabled then, its
                // footnote saying so. No row for a Mac without it.
                if shown.virtualDesktopApps != nil, !DesktopPick.offered(host: client.hostDesktopPick) {
                    RowDivider()
                    one(.virtualDesktopApps)
                }
            }
            if !paired {
                Footnote(text: VirtualDesktopWords.unpaired(mac: mac), warning: true)
            } else if let note = vstate?.note {
                Footnote(text: note, warning: true)
            }
            Footnote(text: VirtualDesktopWords.panelFootnote(on: vdesk, mac: mac,
                                                             size: vstate?.size.flatMap(VirtualDesktopState.parse).map { ($0.widthPt, $0.heightPt) },
                                                             hz: vstate?.hz))
            if shown.virtualDesktopApps != nil, !DesktopPick.offered(host: client.hostDesktopPick) {
                Footnote(text: VirtualDesktopWords.appsPanelFootnote(virtualDesktopOn: vdesk), top: 0)
            }
        }
    }

    /// Color (HDRWords has every sentence), right under the Virtual Desktop: SDR or HDR, for every device,
    /// from a paired one alone (the ledger's rule 11), whether the Virtual Desktop is on or not, since the Mac's own HDR screens
    /// follow it too. No row for a Mac that can't stream HDR, nor on a device whose screen can't show it (`Here.hdr`). While another
    /// connected device's can't, a line says so and the choice is kept.
    @ViewBuilder private var hdrRow: some View {
        if let state = client.settings.host, let shown = client.settings.displayed, let word = shown.hdr {
            Rows {
                one(.hdr)
            }
            if HDRChoice.read(word).isOn, let other = state.hdr?.without {
                Footnote(text: HDRWords.without(SafeText.label(other)), warning: true)
            }
            Footnote(text: HDRWords.footnote(mac: mac))
        }
    }

    /// Send Audio (docs/audio-plan.md §7.7): after the closing footer, whose "the stream restarts"
    /// is not true of it (the sound has a stream of its own), like Direct Wireless after it. Set
    /// from here for every device, as Quality is (Noah, 2026-10-27: the plan's Q8 revised): the
    /// Mac saves it and tells every device; an older Mac that refuses it sends it back, with the
    /// warning haptic. Why no sound comes, when the Mac says, under it. A beta: a tag after its
    /// title ("Send Audio, beta" to VoiceOver) and the footnote's first word; Mute, right under it,
    /// this device's own, carries none. A Mac without sound (nil: Sill for Mac 0.5.1 and older)
    /// shows the row off and disabled, its footnote saying to update Sill there, as the panel
    /// says for what else an older Mac lacks.
    @ViewBuilder private var sendAudio: some View {
        if let state = client.settings.host, let shown = client.settings.displayed {
            let send = shown.sendAudio
            Rows {
                one(.sendAudio)
                // Mute, right under Send Audio (Noah, 2026-10-27): this device's own (`soundMuted`,
                // off by default, remembered, never sent), which the key row's Sound turns too (SoundKey). For every Mac with sound, Send Audio on
                // or off, so a device can keep itself silent before any device turns the sound on,
                // and the row never comes and goes with the switch above it; none for a Mac without
                // sound, whose Send Audio row says to update it.
                if client.macHasSound {
                    RowDivider()
                    one(.mute)
                }
            }
            if send == true, let note = state.audioNote {
                Footnote(text: note, warning: true)
            }
            Footnote(text: Self.sendAudioFooter(send, muted: client.soundMuted, mac: mac, device: device))
        }
    }

    /// Direct Wireless Connection: how devices reach the Mac, not how it streams; after the
    /// closing footer, whose "the stream restarts" is not true of it, and last, the least
    /// changed row with the longest footer (the compact halves' 259 pt shows the rest
    /// first). Disabled away from home (the Mac refuses it from a remote connection) and on
    /// a session the Mac says is not paired (it takes it only from a paired device:
    /// `takesDirectWireless`, 2026-10-29): off from a directly connected device is
    /// allowed, as on the Mac, and its consequence is written beside it. No row for a host
    /// without it.
    @ViewBuilder private var directWireless: some View {
        if let state = client.settings.host, let shown = client.settings.displayed, let direct = shown.directWireless {
            let locked = Self.directWirelessLock(remote: remoteRoute != nil, takes: state.takesDirectWireless, mac: mac)
            Rows {
                one(.directWireless)
            }
            Footnote(text: locked ?? directFooter(on: direct))
        }
    }

    /// SillHost (the CLI) keeps the Mac's settings until it quits.
    @ViewBuilder private var sillHostNote: some View {
        if let state = client.settings.host, !state.persistent {
            Footnote(text: String(localized: "SillHost keeps these until it quits."))
        }
    }

    /// Start on the Virtual Desktop (DesktopDisplays; Noah, 2026-12-22), after the note that closes the Mac's rows and right
    /// above Bring Windows to the Desktop: this device's own, off unless turned on. Dimmed while the Virtual Desktop is off,
    /// its footnote saying it needs it, and for a Mac that does not take it (`hostDesktopStart` nil), with one line. No row
    /// for a Mac without the Virtual Desktop.
    @ViewBuilder private var startOnVirtualRow: some View {
        if let vdesk = client.settings.displayed?.virtualDesktop {
            let offered = DesktopDisplays.startOffered(host: client.hostDesktopStart)
            let footnote = VirtualDesktopWords.startFootnote(virtualDesktopOn: vdesk, mac: mac)
            Rows {
                one(.startOnVirtual)
            }
            if !offered { Footnote(text: DesktopPick.needsNewerMac(mac: mac), warning: true) }
            Footnote(text: footnote, top: offered ? 6 : 0)
        }
    }

    /// Bring Windows to the Desktop, and under it while it is on, Fill the Desktop (DesktopPick): this device's own, both on
    /// unless turned off. Dimmed, with one line, for a Mac that does not take kind 54 (`hostDesktopPick` nil). Turning the
    /// first one either way marks it as the person's, so a Mac's old Open Apps on the Virtual Desktop no longer sets it.
    @ViewBuilder private var bringWindowsRows: some View {
        let offered = DesktopPick.offered(host: client.hostDesktopPick)
        Rows {
            one(.bringWindows)
            if bringWindows {
                RowDivider()
                one(.fillDesktop)
            }
        }
        if !offered { Footnote(text: DesktopPick.needsNewerMac(mac: mac), warning: true) }
        Footnote(text: DesktopPick.footnote(on: bringWindows, fill: bringFill), top: offered ? 6 : 0)
    }

    // MARK: The rows, as SettingsMenus places them

    /// What this device and this Mac have now (SettingsMenus.Here): the same tests the rows make, so the menus that
    /// show and their summaries name only what their pages hold here.
    private var here: SettingsMenus.Here {
        var h = SettingsMenus.Here()
        let shown = client.settings.displayed
        h.macSettings = client.settings.host != nil && shown != nil
        h.virtualDesktop = shown?.virtualDesktop != nil
        h.hdr = shown?.hdr != nil && HDRScreen.shows
        h.directWireless = shown?.directWireless != nil
        h.awayFromHome = client.macInfo != nil
        h.macHasSound = client.macHasSound
        if case .shown = client.microphoneRow { h.microphone = true }
        h.iPad = device == "iPad"
        h.controllerTrackpad = touchControllerOn
        h.pencilRowsUnder = PencilSettings(pressure: pencilOn).showsRowsUnder(hostPencil: client.hostPencil)
        h.pictureInPicture = PictureInPicture.supported
        h.fastScreen = offersHighFrameRateAway
        h.largerPicture = offersLargerPicture
        h.hideThumbnails = PhoneKeyboardLift.offered(phoneArrangement: DuoLayout.phoneArrangement)
        h.laptopKeyboardRowsUnder = laptopKeyboard
        h.arrowKeys = PhoneKeyRow.offered(phoneArrangement: DuoLayout.phoneArrangement)
        h.macKeyCommands = MacKeyCommands.offered(isiOSAppOnMac: Self.onAMac)
        h.touchMode = TouchMode.offered(isiOSAppOnMac: Self.onAMac)
        h.setup = !Self.onAMac
        h.clipboard = ClipboardPolicy.hostTakes(client.hostClipboard)
        h.sendFiles = DeviceFilesCopy.rows(client.filesOffering).shown
        h.getFiles = client.filesGetting != .hidden
        h.syncFolder = client.syncState != nil
        h.camera = CameraPolicy.row(hostCamera: client.hostCamera, hostVersion: client.hostVersion, locked: client.macLocked) != .hidden
        h.unlock = client.session?.macID != nil && client.settings.host?.sessionPaired == true
        h.fullScreen = fullScreen != nil
        h.liveActivities = !StreamClient.liveActivityKinds.isEmpty
        h.appIcon = AppIconPicker.offered
        h.duo = folds
        h.laptopKeyboard = offersLaptopKeyboard
        h.language = AppLanguage.ofThisApp != nil && !Self.onAMac
        h.fillPicture = shown?.fillPicture != nil
        h.virtualDesktopApps = shown?.virtualDesktopApps != nil && !DesktopPick.offered(host: client.hostDesktopPick)
        h.fillDesktop = bringWindows
        h.cameraRowsUnder = cameraRowsUnder
        h.rotate = PinchRouting.rotateRowShown(zoomOnMac: pinchZoomsMac, macTakesPinch: macTakesPinch)
        h.trackpadZooms = trackpadRowShown
        h.clipboardRowsUnder = clipboardOn
        h.clipboardImages = ClipboardPolicy.hostTakesImages(client.hostClipboard)
        h.standardFunctionKeys = rowHasFunctionKeys && macTakesSpecialKeys
        h.optionAsCommand = HardwareKeyRows.shown(keyboards.attached)
        h.capsLock = h.optionAsCommand && !Self.onAMac
        h.syncNotices = syncFolder
        h.syncOwnNotices = syncNotices
        if let info = client.macInfo, case .pairThisDevice = awayState(info) { h.pairsHere = true }
        h.aroundCamera = aroundCamera
        h.tips = tipStore.offered
        return h
    }

    /// Rows in order, each behind an `AnyView` of its own (`rowView`) and known by its `SettingsMenus.Row`, which the
    /// harness's `-SillSettingsScroll` scrolls to.
    private func rows(_ list: [SettingsMenus.Row]) -> some View {
        ForEach(list, id: \.self) { row in
            // One view whatever a group holds (a card and its footnotes), so it has one place (SettingsMark).
            VStack(alignment: .leading, spacing: 0) { rowView(row) }
                #if DEBUG
                .modifier(SettingsRuler())
                #endif
                .id(row)
                // The menus and the favorites tell theirs one by one.
                .modifier(SettingsMark(row == .menus || row == .favorites ? nil : .row(row)))
                .modifier(SettingsTourMark(target: .row(row)))
        }
    }

    /// One group of rows: its getter's view, its type erased, so the type of the pane, the first screen or a page
    /// is a list of `AnyView`s however many rows there are. Settings crashed on iOS 27.3 while all of This iPad's rows
    /// were one view's type (the Swift runtime's type decoder overflowed the main thread's stack; the 16 MB stack and
    /// the getters fixed it: docs/steps/2026-12-20-build-b.md); each getter here is a group of rows, never a page.
    private func rowView(_ row: SettingsMenus.Row) -> AnyView {
        #if DEBUG
        if SettingsTry.plain { return AnyView(RoundedRectangle(cornerRadius: 12).fill(Palette.control).frame(height: 132).padding(.bottom, 12)) }
        #endif
        switch row {
        case .notices: return AnyView(notices)
        case .stream: return AnyView(stream)
        case .fullScreen: return AnyView(fullScreenButton)
        case .favorites: return AnyView(favorites)
        case .menus: return AnyView(menus)
        case .version: return AnyView(versionLine)
        case .macStatus: return AnyView(macStatus)
        case .problem: return AnyView(problemNotice)
        case .deviceHeading: return AnyView(deviceHeading)
        case .virtualDisplay: return AnyView(virtualDisplay)
        case .virtualDesktop: return AnyView(virtualDesktop)
        case .hdr: return AnyView(hdrRow)
        case .prioritizeSpeed: return AnyView(prioritizeSpeed)
        case .appliesNote: return AnyView(appliesNote)
        case .startOnVirtual: return AnyView(startOnVirtualRow)
        case .bringWindows: return AnyView(bringWindowsRows)
        case .smoothing: return AnyView(smoothingRow)
        case .evenMotion: return AnyView(evenMotionRow)
        case .largerPicture: return AnyView(largerPictureRow)
        case .startInFullScreen: return AnyView(startInFullScreenRow)
        case .shake: return AnyView(shakeRow)
        case .pictureInPicture: return AnyView(pictureInPictureRow)
        case .statsForNerds: return AnyView(statsForNerdsRow)
        case .sendAudio: return AnyView(sendAudio)
        case .microphone: return AnyView(microphoneRows)
        case .touchMode: return AnyView(touchModeRow)
        case .trackpadSpeed: return AnyView(trackpadSpeedRow)
        case .holdThenDrag: return AnyView(holdThenDragRow)
        case .reverseScrolling: return AnyView(reverseScrollingRow)
        case .followPointer: return AnyView(followPointerRow)
        case .thumbnailHold: return AnyView(thumbnailHoldRow)
        case .gestures: return AnyView(gesturesRows)
        case .pinch: return AnyView(pinchRows)
        case .textFields: return AnyView(textFieldsRow)
        case .suggestions: return AnyView(suggestionsRow)
        case .hideThumbnails: return AnyView(hideThumbnailsRow)
        case .clipboard: return AnyView(clipboardRows)
        case .keyRow: return AnyView(keyRowRow)
        case .rowKeys: return AnyView(rowKeys)
        case .laptopKeys: return AnyView(laptopKeys)
        case .keys: return AnyView(keys)
        case .gameController: return AnyView(gameController)
        case .pencil: return AnyView(pencil)
        case .sendFiles: return AnyView(filesRows)
        case .getFiles: return AnyView(receiveRows)
        case .syncFolder: return AnyView(syncRows)
        case .camera: return AnyView(cameraRows)
        case .recording: return AnyView(recordingRows)
        case .connectionTest: return AnyView(connectionTestRow)
        case .testTop: return AnyView(testTop)
        case .testParts: return AnyView(testParts)
        case .testMore: return AnyView(testMore)
        case .figuresFirst: return AnyView(figuresFirst)
        case .figuresRest: return AnyView(figuresRest)
        case .directWireless: return AnyView(directWireless)
        case .sillHostNote: return AnyView(sillHostNote)
        case .awayFromHome: return AnyView(awayFromHome)
        case .name: return AnyView(nameRow)
        case .keepInBackground: return AnyView(keepInBackgroundRow)
        case .liveActivities: return AnyView(liveActivityRows)
        case .highFrameRateAway: return AnyView(highFrameRateAwayRow)
        case .unlock: return AnyView(unlockRow)
        case .appIcon: return AnyView(appIcon)
        case .cameraCorner: return AnyView(cameraCorner)
        case .hingeDown: return AnyView(hingeDownRow)
        case .hideAa: return AnyView(hideAaRow)
        case .language: return AnyView(languageRow)
        case .tour: return AnyView(tour)
        case .tips: return AnyView(tips)
        case .thanks: return AnyView(thanks)
        }
    }

    // MARK: Every single setting (SettingsMenus.Setting)

    /// A setting's own row, its control in it: the one its menu's group shows, Favorites and a search. More than one can be on the
    /// pane at once, so what a change does beside its value (an `onChange`) may be done twice, and none of it minds.
    private func control(_ setting: SettingsMenus.Setting) -> AnyView {
        switch setting {
        case .quality: return AnyView(qualityControl)
        case .resolution: return AnyView(resolutionControl)
        case .frameRate: return AnyView(frameRateControl)
        case .fullScreen: return fullScreen.map { AnyView(fullScreenRow($0)) } ?? AnyView(EmptyView())
        case .virtualDisplay: return AnyView(virtualDisplayControl)
        case .fillPicture: return AnyView(fillPictureControl)
        case .virtualDesktop: return AnyView(virtualDesktopControl)
        case .virtualDesktopApps: return AnyView(virtualDesktopAppsControl)
        case .hdr: return AnyView(hdrControl)
        case .prioritizeSpeed: return AnyView(prioritizeSpeedControl)
        case .startOnVirtual: return AnyView(startOnVirtualControl)
        case .bringWindows: return AnyView(bringWindowsControl)
        case .fillDesktop: return AnyView(fillDesktopControl)
        case .smoothing: return AnyView(smoothingControl)
        case .evenMotion: return AnyView(evenMotionControl)
        case .largerPicture: return AnyView(largerPictureControl)
        case .startInFullScreen: return AnyView(startInFullScreenControl)
        case .shake: return AnyView(shakeControl)
        case .pictureInPicture: return AnyView(pictureInPictureControl)
        case .statsForNerds: return AnyView(statsForNerdsControl)
        case .sendAudio: return AnyView(sendAudioControl)
        case .mute: return AnyView(muteControl)
        case .camera: return AnyView(cameraControl)
        case .cameraPosition: return AnyView(cameraPositionRow)
        case .cameraMirror: return AnyView(cameraMirrorRow)
        case .microphone: return AnyView(microphoneControl)
        case .touchMode: return AnyView(touchModeControl)
        case .trackpadSpeed: return AnyView(trackpadSpeedControl)
        case .holdThenDrag: return AnyView(holdThenDragControl)
        case .reverseScrolling: return AnyView(reverseScrollingControl)
        case .followPointer: return AnyView(followPointerControl)
        case .thumbnailHold: return AnyView(thumbnailHoldControl)
        case .gestures: return AnyView(gesturesControl)
        case .pinch: return AnyView(pinchControl)
        case .rotate: return AnyView(rotateControl)
        case .trackpadZooms: return AnyView(trackpadZoomsControl)
        case .textFields: return AnyView(textFieldsControl)
        case .suggestions: return AnyView(suggestionsControl)
        case .hideThumbnails: return AnyView(hideThumbnailsControl)
        case .clipboard: return AnyView(clipboardControl)
        case .pasteRightAway: return AnyView(pasteRightAwayControl)
        case .clipboardImages: return AnyView(clipboardImagesControl)
        case .paste: return AnyView(pasteControl)
        case .keyRow: return AnyView(keyRowControl)
        case .laptopKeyboard: return AnyView(laptopKeyboardControl)
        case .laptopFlat: return AnyView(laptopFlatControl)
        case .creaseStrip: return AnyView(creaseStripControl)
        case .swipeToType: return AnyView(SwipeToTypeRow(offered: TextFocus.hostSays(client.hostTextFocus), mac: mac))
        case .wordSuggestions: return AnyView(TapSuggestionsRow(offered: TextFocus.hostSays(client.hostTextFocus), mac: mac))
        case .soundKey: return AnyView(soundKeyControl)
        case .arrowKeys: return AnyView(arrowKeysControl)
        case .functionKeys: return AnyView(functionKeysControl)
        case .standardFunctionKeys: return AnyView(standardFunctionKeysControl)
        case .appsKeyboard: return AnyView(appsKeyboardControl)
        case .holdToLock: return AnyView(holdToLockControl)
        case .dictatedLineBreaks: return AnyView(dictatedLineBreaksControl)
        case .macKeyCommands: return AnyView(macKeyCommandsControl)
        case .optionAsCommand: return AnyView(OptionAsCommandRow())
        case .capsLock: return AnyView(CapsLockRow(device: device))
        case .gameController: return AnyView(gameControllerControl)
        case .touchController: return AnyView(touchControllerControl)
        case .controllerTrackpad: return AnyView(controllerTrackpadControl)
        case .combineControllers: return AnyView(combineControllersControl)
        case .pencil: return AnyView(pencilControl)
        case .pencilIgnoresFingers: return AnyView(pencilSwitch(PencilSettings.ignoreFingersTitle, $pencilIgnoresFingers))
        case .pencilSmoothing: return AnyView(pencilSwitch(PencilSettings.smoothingTitle, $pencilSmooths))
        case .pencilOutline: return AnyView(pencilSwitch(PencilSettings.brushOutlineTitle, $pencilOutline))
        case .sendFiles: return AnyView(sendFilesControl)
        case .sendPhotos: return AnyView(sendPhotosControl)
        case .getFiles: return AnyView(getFilesControl)
        case .askBeforeReceiving: return AnyView(askBeforeReceivingControl)
        case .savePhotos: return AnyView(savePhotosControl)
        case .syncFolder: return AnyView(syncFolderControl)
        case .syncNotices: return AnyView(syncNoticesControl)
        case .syncOwnNotices: return AnyView(syncOwnNoticesControl)
        case .recording: return AnyView(recordingControl)
        case .recordSound: return AnyView(recordSoundControl)
        case .connectionTest: return AnyView(connectionTestControl)
        case .directWireless: return AnyView(directWirelessControl)
        case .pairDevice: return AnyView(pairDeviceControl)
        case .highFrameRateAway: return AnyView(highFrameRateAwayControl)
        case .name: return AnyView(NameRow(device: device))
        case .keepInBackground: return AnyView(keepInBackgroundControl)
        case .liveActivities: return AnyView(liveActivitiesControl)
        case .unlock: return AnyView(unlockControl)
        case .appIcon: return AnyView(AppIconPicker())
        case .cameraCorner: return AnyView(CameraCornerPicker(battery: client.macBattery, stored: $cameraCornerRaw))
        case .hingeDown: return AnyView(hingeDownControl)
        case .hideAa: return AnyView(hideAaControl)
        case .language: return AnyView(languageControl)
        case .tour: return AnyView(tourControl)
        case .settingsTour: return AnyView(settingsTourControl)
        case .whatsNew: return AnyView(whatsNewControl)
        case .setUpAgain: return AnyView(setUpAgainControl)
        case .tips: return AnyView(tipsControl)
        case .thanks: return AnyView(thanksControl)
        }
    }

    /// It in its menu, where a menu opened at it goes and lights it for a moment.
    private func one(_ setting: SettingsMenus.Setting) -> some View {
        control(setting)
            .modifier(LandedRow(turn: landing?.setting == setting ? landing?.turn : nil))
            .modifier(SettingsTourMark(target: .setting(setting)))
            .id(Landing.Place(setting: setting))
    }

    @ViewBuilder private var qualityControl: some View {
        if let shown = client.settings.displayed {
            AdaptiveRow(title: String(localized: "Quality"), since: client.settings.pendingSince(.bitrate)) {
                qualityPicker(shown)
            }
        }
    }

    @ViewBuilder private var resolutionControl: some View {
        if let shown = client.settings.displayed {
            AdaptiveRow(title: String(localized: "Resolution"), since: client.settings.pendingSince(.captureScale)) {
                Picker("Resolution", selection: binding(shown.captureScale) { HostSettingsChange(captureScale: $0) }) {
                    Text("Retina").tag(2.0)
                    Text("Standard").tag(1.0)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
    }

    @ViewBuilder private var frameRateControl: some View {
        if let shown = client.settings.displayed {
            // Every rate beside the title where that fits; on a screen too narrow for five of them a menu, so that the row stays one row.
            AdaptiveRow(title: String(localized: "Frame Rate"), since: client.settings.pendingSince(.maxFPS), narrow: AnyView(ratePicker(shown).pickerStyle(.menu).fixedSize())) {
                ratePicker(shown).pickerStyle(.segmented).fixedSize()
            }
        }
    }

    @ViewBuilder private var prioritizeSpeedControl: some View {
        if let shown = client.settings.displayed {
            Toggle(isOn: binding(shown.prioritizeSpeed) { HostSettingsChange(prioritizeSpeed: $0) }) {
                RowTitle(title: String(localized: "Prioritize Encoding Speed"), since: client.settings.pendingSince(.prioritizeSpeed))
            }
            .rowFrame()
        }
    }

    @ViewBuilder private var virtualDisplayControl: some View {
        if let state = client.settings.host, let shown = client.settings.displayed {
            let unavailable = !state.virtualDisplayAvailable && !shown.virtualDisplay
            Toggle(isOn: binding(shown.virtualDisplay) { HostSettingsChange(virtualDisplay: $0) }) {
                RowTitle(title: String(localized: "Virtual Display"), since: client.settings.pendingSince(.virtualDisplay))
            }
            // Off and impossible on this host: disabled, the reason under it. On, it can
            // always be turned off, as from the Mac's own menu.
            .disabled(unavailable)
            .accessibilityHint(state.virtualDisplayNote ?? "")
            .rowFrame()
        }
    }

    @ViewBuilder private var fillPictureControl: some View {
        if let fills = client.settings.displayed?.fillPicture {
            Toggle(isOn: binding(fills) { HostSettingsChange.fillPicture($0) }) {
                RowTitle(title: FillPictureWords.row, since: client.settings.pendingSince(.fillPicture))
            }
            .rowFrame()
        }
    }

    @ViewBuilder private var virtualDesktopControl: some View {
        if let state = client.settings.host, let vdesk = client.settings.displayed?.virtualDesktop {
            let vstate = state.virtualDesktopState, paired = state.takesVirtualDesktop
            let unavailable = vstate?.available == false && !vdesk
            Toggle(isOn: binding(vdesk) { HostSettingsChange(virtualDesktop: $0) }) {
                RowTitle(title: VirtualDesktopWords.name, since: client.settings.pendingSince(.virtualDesktop))
            }
            .disabled(!paired || unavailable)
            .accessibilityHint(!paired ? VirtualDesktopWords.unpaired(mac: mac) : unavailable ? (vstate?.note ?? "") : "")
            .rowFrame()
        }
    }

    @ViewBuilder private var virtualDesktopAppsControl: some View {
        if let state = client.settings.host, let shown = client.settings.displayed, let vdesk = shown.virtualDesktop, let apps = shown.virtualDesktopApps {
            let paired = state.takesVirtualDesktop
            Toggle(isOn: binding(apps) { HostSettingsChange(virtualDesktopApps: $0) }) {
                RowTitle(title: VirtualDesktopWords.appsRow, since: client.settings.pendingSince(.virtualDesktopApps))
            }
            .disabled(!paired || !vdesk)
            .accessibilityHint(!paired ? VirtualDesktopWords.unpaired(mac: mac)
                               : !vdesk ? VirtualDesktopWords.appsPanelFootnote(virtualDesktopOn: false) : "")
            .padding(.vertical, 6)          // two lines on the Duo's cover, a Slide Over and larger text
            .rowFrame()
        }
    }

    @ViewBuilder private var hdrControl: some View {
        if let state = client.settings.host, let word = client.settings.displayed?.hdr {
            let paired = state.takesVirtualDesktop
            let choice = HDRChoice.read(word).onRow, choices = HDRChoice.offered(by: state.hdr?.choices)
            AdaptiveRow(title: HDRWords.row, since: client.settings.pendingSince(.hdr)) {
                ColorSegments(choice: binding(choice) { HostSettingsChange.hdr($0.rawValue) }, choices: choices)
            }
            .disabled(!paired)
        }
    }

    @ViewBuilder private var sendAudioControl: some View {
        if let send = client.settings.displayed.map(\.sendAudio) {
            Toggle(isOn: binding(send ?? false) { HostSettingsChange(sendAudio: $0) }) {
                HStack(spacing: 8) {
                    RowName(String(localized: "Send Audio")).foregroundStyle(Palette.text)
                    BetaTag()
                    PendingSpinner(since: client.settings.pendingSince(.sendAudio))
                }
            }
            .disabled(send == nil)
            .accessibilityLabel("Send Audio, beta")
            .accessibilityInputLabels([String(localized: "Send Audio")])
            .accessibilityHint(send == nil ? String(localized: "Update Sill on \(mac) to use this.") : "")
            .rowFrame()
        }
    }

    @ViewBuilder private var muteControl: some View {
        Toggle(isOn: Binding(get: { client.soundMuted }, set: { client.setSoundMuted($0) })) {
            RowName(String(localized: "Mute")).foregroundStyle(Palette.text)
        }
        .accessibilityLabel("Mute sound from \(mac)")
        .accessibilityInputLabels([String(localized: "Mute"), String(localized: "Mute sound from \(mac)")])
        .rowFrame()
    }

    @ViewBuilder private var directWirelessControl: some View {
        if let state = client.settings.host, let direct = client.settings.displayed?.directWireless {
            let locked = Self.directWirelessLock(remote: remoteRoute != nil, takes: state.takesDirectWireless, mac: mac)
            Toggle(isOn: binding(direct) { HostSettingsChange(directWireless: $0) }) {
                RowTitle(title: String(localized: "Direct Wireless Connection"), since: client.settings.pendingSince(.directWireless))
            }
            // A warning about turning it off, so only while the switch shows on and works.
            .accessibilityHint(locked == nil && client.connectedDirectly && direct ? String(localized: "Turning this off disconnects this \(device).") : "")
            // From afar, or unpaired, the Mac refuses it anyway: how devices near the Mac
            // reach it is the Mac's and its paired devices' to change.
            .disabled(locked != nil)
            .rowFrame()
        }
    }

    @ViewBuilder private var startOnVirtualControl: some View {
        if let vdesk = client.settings.displayed?.virtualDesktop {
            let offered = DesktopDisplays.startOffered(host: client.hostDesktopStart)
            let footnote = VirtualDesktopWords.startFootnote(virtualDesktopOn: vdesk, mac: mac)
            Toggle(isOn: Binding(get: { startOnVirtual }, set: { client.setStartsOnVirtualDesktop($0) })) {
                RowName(VirtualDesktopWords.startRow).foregroundStyle(Palette.text)
            }
            .disabled(!offered || !vdesk)
            .accessibilityHint(!offered ? DesktopPick.needsNewerMac(mac: mac) : vdesk ? "" : footnote)
            .padding(.vertical, 6)          // two lines on the Duo's cover, a Slide Over and larger text
            .rowFrame()
        }
    }

    @ViewBuilder private var bringWindowsControl: some View {
        let offered = DesktopPick.offered(host: client.hostDesktopPick)
        let on = Binding(get: { bringWindows }, set: {
            bringWindows = $0
            UserDefaults.standard.set(true, forKey: DesktopPick.seededKey)
        })
        Toggle(isOn: on) {
            RowName(DesktopPick.row).foregroundStyle(Palette.text)
        }
        .disabled(!offered)
        .accessibilityHint(offered ? "" : DesktopPick.needsNewerMac(mac: mac))
        .padding(.vertical, 6)          // two lines on the Duo's cover, a Slide Over and larger text
        .rowFrame()
    }

    @ViewBuilder private var fillDesktopControl: some View {
        let offered = DesktopPick.offered(host: client.hostDesktopPick)
        Toggle(isOn: $bringFill) {
            RowName(DesktopPick.fillRow).foregroundStyle(Palette.text)
        }
        .disabled(!offered)
        .rowFrame()
    }

    @ViewBuilder private var hingeDownControl: some View {
        Toggle(isOn: $hingeDownOnly) {
            RowName(CoverTurning.Copy.rowTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: hingeDownOnly) { client.noteAction() }
    }

    @ViewBuilder private var languageControl: some View {
        if let language = AppLanguage.ofThisApp {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                AdaptiveRow(title: AppLanguage.title, since: nil) {
                    HStack(spacing: 6) {
                        Text(language).foregroundStyle(Palette.accent)
                        Image(systemName: "arrow.up.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(AppLanguage.title)
            .accessibilityValue(language)
            .accessibilityHint(Self.languageHint)
        }
    }

    @ViewBuilder private var hideAaControl: some View {
        Toggle(isOn: $hidesAa) {
            RowName(AaButton.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: hidesAa) { client.noteAction() }
    }

    @ViewBuilder private var tourControl: some View {
        tourButton(TourPolicy.takeTourTitle, hint: TourPolicy.takeTourHint(device: device), action: takeTour)
    }

    @ViewBuilder private var settingsTourControl: some View {
        tourButton(TourPolicy.settingsTourTitle, hint: SettingsTourPolicy.Copy.hint(device: device), action: { startSettingsTour() })
    }

    @ViewBuilder private var whatsNewControl: some View {
        tourButton(TourPolicy.whatsNewTitle, hint: TourPolicy.whatsNewHint, action: whatsNew)
    }

    @ViewBuilder private var setUpAgainControl: some View {
        tourButton(SetupCopy.settingsTitle, hint: SetupCopy.settingsHint(device: device), action: setUpAgain)
    }

    @ViewBuilder private var tipsControl: some View {
        Button { tipsShown = true } label: {
            HStack(spacing: 10) {
                RowName(TipJar.Copy.rowTitle).foregroundStyle(Palette.accent)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowFrame()
    }

    @ViewBuilder private var thanksControl: some View {
        Button { thanksShown = true } label: {
            HStack(spacing: 10) {
                RowName(Thanks.Copy.rowTitle).foregroundStyle(Palette.accent)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowFrame()
    }

    @ViewBuilder private var startInFullScreenControl: some View {
        Toggle(isOn: $startInFullScreen) {
            RowName(FullScreenPolicy.Copy.startTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: startInFullScreen) { _, on in
            client.noteAction()
            #if DEBUG
            print("full screen: Start in Full Screen \(on ? "on" : "off")")
            #endif
        }
    }

    @ViewBuilder private var shakeControl: some View {
        Toggle(isOn: $shakeShowsControls) {
            RowName(FullScreenPolicy.Copy.shakeTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: shakeShowsControls) { _, on in
            client.noteAction()
            #if DEBUG
            print("full screen: Shake to Show Controls \(on ? "on" : "off")")
            #endif
        }
    }

    @ViewBuilder private var pairDeviceControl: some View {
        Button(action: pairThisDevice) {
            RowName(String(localized: "Pair This \(device)…"))
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowFrame()
    }

    @ViewBuilder private var microphoneControl: some View {
        if case .shown(let enabled, _) = client.microphoneRow {
            Toggle(isOn: Binding(get: { client.sharesMicrophone || microphoneSwitch.asking },      // for this Mac (SharedWith)
                                 set: { on in client.noteAction(); client.shareMicrophone(on) })) {
                HStack(spacing: 8) {
                    RowName(MicrophonePolicy.Copy.rowTitle).foregroundStyle(Palette.text)
                    BetaTag()
                }
            }
            .disabled(!enabled)
            .accessibilityLabel("\(MicrophonePolicy.Copy.rowTitle), beta")
            .accessibilityInputLabels([MicrophonePolicy.Copy.rowTitle])
            .accessibilityHint(MicrophonePolicy.Copy.rowSpoken(mac: mac, device: device))
            .rowFrame()
        }
    }

    @ViewBuilder private var recordingControl: some View {
        let row = client.recordingRow
        let dimmed: Bool = { if case .startDimmed = row { return true } else { return false } }()
        Button {
            switch row {
            case .start:
                client.startRecording()
                if case .counting = client.recording.phase { close() }
            case .cancel:
                client.stopRecording(.cancel)
            case .stop:
                client.stopRecording(.stop)
            case .startDimmed:
                break
            }
        } label: {
            RowName(Self.recordingTitle(row))
                .foregroundStyle(dimmed ? Palette.muted : (row == .start ? Palette.accent : Color.red))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .disabled(dimmed)
        .accessibilityHint(dimmed ? RecordingPolicy.Copy.dimmedHint : "")
        .rowFrame()
    }

    @ViewBuilder private var recordSoundControl: some View {
        let soundRow = RecordingPolicy.soundRow(macHasSound: client.macHasSound, sendAudio: client.settings.displayed?.sendAudio)
        // Dimmed shows off, not its stored value: no sound can be recorded while Send Audio is off.
        Toggle(isOn: soundRow == .dimmed ? .constant(false) : $recordSound) {
            RowName(RecordingPolicy.Copy.recordSound).foregroundStyle(Palette.text)
        }
        .disabled(soundRow == .dimmed)
        .rowFrame()
        .onChange(of: recordSound) { _, _ in client.noteAction() }
    }

    @ViewBuilder private var pictureInPictureControl: some View {
        Toggle(isOn: $pictureInPicture) {
            RowName(PictureInPicturePolicy.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: pictureInPicture) { _, on in
            client.noteAction()
            PictureInPictureHub.shared.update()
            #if DEBUG
            print("pip: the switch \(on ? "on" : "off")")
            #endif
        }
    }

    @ViewBuilder private var statsForNerdsControl: some View {
        Toggle(isOn: $statsForNerds) {
            RowName(StatsForNerds.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: statsForNerds) { _, _ in client.noteAction() }
    }

    @ViewBuilder private var liveActivitiesControl: some View {
        Toggle(isOn: $liveActivities) {
            RowName(LiveActivities.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: liveActivities) { _, _ in client.liveActivitiesChosen() }
    }

    @ViewBuilder private var keepInBackgroundControl: some View {
        Toggle(isOn: $keepInBackground) {
            RowName(BackgroundStay.title).foregroundStyle(Palette.text)
        }
        .padding(.vertical, 6)          // two lines on a narrow iPhone
        .rowFrame()
        .onChange(of: keepInBackground) { _, on in
            client.noteAction()
            #if DEBUG
            print("background: the switch \(on ? "on" : "off")")
            #endif
        }
    }

    @ViewBuilder private var highFrameRateAwayControl: some View {
        Toggle(isOn: $highFrameRateAway) {
            RowName(StreamFrameRate.awayTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: highFrameRateAway) { _, _ in client.noteAction() }
    }

    @ViewBuilder private var smoothingControl: some View {
        AdaptiveRow(title: PictureSmoothing.title, since: nil) {
            MenuPicker(title: PictureSmoothing.title, value: PictureSmoothing.stored(smoothingRaw).title,
                       selection: Binding(get: { PictureSmoothing.stored(smoothingRaw) }, set: { PictureSmoothing.store($0) })) {
                ForEach(PictureSmoothing.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }
    }

    @ViewBuilder private var evenMotionControl: some View {
        Toggle(isOn: $evenMotion) {
            RowName(EvenMotion.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: evenMotion) { _, on in
            FrameClock.setEven(on)
            client.noteAction()
        }
    }

    @ViewBuilder private var largerPictureControl: some View {
        Toggle(isOn: $largerPicture) {
            RowName(String(localized: "Larger Picture")).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var textFieldsControl: some View {
        let offered = TextFocus.hostSays(client.hostTextFocus)
        Toggle(isOn: $textFieldKeyboard) {
            RowName(TextFieldKeyboard.Copy.title).foregroundStyle(Palette.text)
        }
        .disabled(!offered)
        .accessibilityHint(offered ? "" : TextFieldKeyboard.Copy.olderMac(mac: mac))
        .padding(.vertical, 6)          // two lines on the Duo's cover and at larger text
        .rowFrame()
        .onChange(of: textFieldKeyboard) { _, _ in client.updateTextFocusAsk() }
    }

    @ViewBuilder private var suggestionsControl: some View {
        Toggle(isOn: $systemSuggestions) {
            RowName(SystemSuggestions.Copy.title).foregroundStyle(Palette.text)
        }
        .padding(.vertical, 6)          // two lines on the Duo's cover and at larger text
        .rowFrame()
        .onChange(of: systemSuggestions) { _, _ in
            client.updateTextFocusAsk()
            client.onTextField?(.suggestionsSwitched)
        }
    }

    @ViewBuilder private var hideThumbnailsControl: some View {
        Toggle(isOn: $hideThumbnailsWhileTyping) {
            RowName(PhoneKeyboardLift.Copy.title).foregroundStyle(Palette.text)
        }
        .padding(.vertical, 6)          // two lines on the Duo's cover and a narrow iPhone
        .rowFrame()
    }

    @ViewBuilder private var clipboardControl: some View {
        Toggle(isOn: $clipboardOn) {
            RowName(ClipboardPolicy.Copy.switchTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: clipboardOn) { _, _ in client.clipboardSwitchChanged() }
    }

    @ViewBuilder private var pasteRightAwayControl: some View {
        Toggle(isOn: $pasteRightAway) {
            RowName(ClipboardPolicy.Copy.rightAwayTitle(mac: mac)).foregroundStyle(Palette.text)
        }
        .padding(.vertical, 6)          // a long Mac name takes two lines
        .rowFrame()
    }

    @ViewBuilder private var clipboardImagesControl: some View {
        Toggle(isOn: $clipboardImages) {
            RowName(ClipboardPolicy.Copy.imagesTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: clipboardImages) { _, _ in client.clipboardImagesSwitchChanged() }
    }

    @ViewBuilder private var pasteControl: some View {
        ClipboardPasteRow(client: client, title: ClipboardPolicy.Copy.rowTitle(mac: mac))
    }

    private var touchModeControl: some View { VStack(alignment: .leading, spacing: 0) {
        AdaptiveRow(title: String(localized: "Touch Mode"), since: nil,
                    badge: TouchModeBadge(mode: touchMode, choices: TouchMode.choices(mac: client.hostNativeTouch), mac: mac)) {
            SegmentsOrMenu(title: String(localized: "Touch Mode"), value: touchMode.title,
                           selection: Binding(get: { touchMode }, set: { touchModeRaw = $0.rawValue })) {
                ForEach(TouchMode.choices(mac: client.hostNativeTouch), id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
        }
    } }

    @ViewBuilder private var trackpadSpeedControl: some View {
        TrackpadSpeedRow { client.noteAction() }
            .rowFrame()
    }

    @ViewBuilder private var holdThenDragControl: some View {
        Toggle(isOn: $holdThenDrag) {
            RowName(TouchHold.title).foregroundStyle(Palette.text)
        }
        .disabled(!directTouchRowsAct)
        .rowFrame()
    }

    @ViewBuilder private var reverseScrollingControl: some View {
        Toggle(isOn: $reverseScroll) {
            RowName(String(localized: "Reverse Scrolling")).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var followPointerControl: some View {
        Toggle(isOn: $followPointer) {
            RowName(StreamZoom.FollowPointer.title).foregroundStyle(Palette.text)
        }
        .disabled(!TouchMode.followPointerActs(touchMode, trackpadZooms: trackpadZoomsNow))
        .rowFrame()
    }

    @ViewBuilder private var thumbnailHoldControl: some View {
        ThumbnailHoldRow(seconds: thumbnailHold) { storedThumbnailHold = $0 }
    }

    @ViewBuilder private var gesturesControl: some View {
        Toggle(isOn: $gesturesOn) {
            RowName(String(localized: "Three-Finger Gestures")).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var pinchControl: some View {
        AdaptiveRow(title: PinchRouting.title, since: nil) {
            Picker(PinchRouting.title, selection: Binding(
                get: { PinchRouting.shownZoomOnMac(stored: pinchZoomsMac, macTakesPinch: macTakesPinch) },
                set: { pinchZoomsMac = $0 })) {
                Text(PinchRouting.zoomPictureTitle).tag(false)
                Text(PinchRouting.zoomOnMacTitle(mac: mac)).tag(true)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .disabled(!PinchRouting.enabled(macTakesPinch: macTakesPinch))
        }
    }

    @ViewBuilder private var trackpadZoomsControl: some View {
        // On, Follow the Pointer with it: in Trackpad mode nothing else moves a zoomed picture. It can be turned off after.
        Toggle(isOn: Binding(get: { trackpadZooms }, set: { trackpadZooms = $0; if $0 { followPointer = true } })) {
            RowName(PinchRouting.trackpadTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var rotateControl: some View {
        Toggle(isOn: $rotateOnMac) {
            RowName(PinchRouting.rotateTitle(mac: mac)).foregroundStyle(Palette.text)
        }
        .padding(.vertical, 6)          // a long Mac name takes two lines
        .rowFrame()
    }

    @ViewBuilder private var gameControllerControl: some View {
        Toggle(isOn: $gameControllerOn) {
            RowName(GamepadPolicy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: gameControllerOn) { _, _ in client.gamepadsChanged() }
    }

    @ViewBuilder private var touchControllerControl: some View {
        Toggle(isOn: $touchControllerOn) {
            RowName(GamepadPolicy.touchTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: touchControllerOn) { _, _ in client.gamepadsChanged() }
    }

    @ViewBuilder private var controllerTrackpadControl: some View {
        Toggle(isOn: $controllerTrackpad) {
            RowName(GamepadPolicy.touchTrackpadTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var combineControllersControl: some View {
        Toggle(isOn: $combineControllersOn) {
            RowName(GamepadPolicy.combineTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: combineControllersOn) { _, _ in client.gamepadsChanged() }
    }

    @ViewBuilder private var laptopKeyboardControl: some View {
        Toggle(isOn: $laptopKeyboard) {
            RowName(LaptopKeyboard.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var laptopFlatControl: some View {
        Toggle(isOn: $laptopFlat) {
            RowName(LaptopFlat.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var creaseStripControl: some View {
        Toggle(isOn: $creaseStrip) {
            RowName(folds ? CreaseStrip.Copy.title : CreaseStrip.Copy.titleIPad).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var soundKeyControl: some View {
        Toggle(isOn: rowSwitch($soundKey, KeyRowKeys.soundKey)) {
            RowName(SoundKey.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var arrowKeysControl: some View {
        Toggle(isOn: rowSwitch($arrowKeys, KeyRowKeys.arrowKeys, slots: [.phone])) {
            RowName(PhoneKeyRow.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var appsKeyboardControl: some View {
        Toggle(isOn: $appsKeyboard) {
            RowName(AppsKeyboard.Copy.title).foregroundStyle(Palette.text)
        }
        .padding(.vertical, 6)          // two lines on the Duo's cover and at larger text
        .rowFrame()
    }

    @ViewBuilder private var holdToLockControl: some View {
        Toggle(isOn: $holdToLock) {
            RowName(ModifierLock.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var dictatedLineBreaksControl: some View {
        Toggle(isOn: $dictatedLineBreaks) {
            RowName(SoftNewlines.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var macKeyCommandsControl: some View {
        Toggle(isOn: $macKeyCommands) {
            RowName(MacKeyCommands.Copy.title(mac: mac)).foregroundStyle(Palette.text)
        }
        .padding(.vertical, 6)          // a long Mac name takes two lines
        .rowFrame()
    }

    @ViewBuilder private var functionKeysControl: some View {
        Toggle(isOn: rowSwitch($functionKeys, KeyRowKeys.functionKeys)) {
            RowName(FunctionKey.Copy.title).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var standardFunctionKeysControl: some View {
        Toggle(isOn: $standardFunctionKeys) {
            RowName(FunctionKey.Copy.standardTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var sendFilesControl: some View {
        let rows = DeviceFilesCopy.rows(client.filesOffering)
        filesButton(DeviceFilesCopy.sendFiles(mac: mac), systemImage: "doc", enabled: rows.enabled) { filesPickerShown = true }
    }

    @ViewBuilder private var sendPhotosControl: some View {
        let rows = DeviceFilesCopy.rows(client.filesOffering)
        filesButton(DeviceFilesCopy.sendPhotos(mac: mac), systemImage: "photo.on.rectangle", enabled: rows.enabled) { photosPickerShown = true }
    }

    @ViewBuilder private var getFilesControl: some View {
        let getting = client.filesGetting
        filesButton(DeviceFilesCopy.getFiles(mac: mac), systemImage: "arrow.down.doc", enabled: getting == .yes) { client.getFiles(); close() }
    }

    @ViewBuilder private var askBeforeReceivingControl: some View {
        Toggle(isOn: $askBeforeReceiving) {
            RowName(DeviceFilesCopy.askBeforeTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: askBeforeReceiving) { _, _ in client.updateFilesContext() }
    }

    @ViewBuilder private var savePhotosControl: some View {
        Toggle(isOn: Binding(get: { photosAutoSave }, set: { on in
            guard on else { photosAutoSave = false; return }
            PhotoSaver.ask { given in
                photosAutoSave = given
                photosDenied = !given
            }
        })) {
            RowName(DeviceFilesCopy.photosTitle).foregroundStyle(Palette.text)
        }
        .padding(.vertical, 6)          // two lines on a small iPhone
        .rowFrame()
    }

    @ViewBuilder private var syncFolderControl: some View {
        Toggle(isOn: $syncFolder) {
            RowName(SyncCopy.deviceSwitch).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: syncFolder) { _, _ in client.updateFilesContext() }
    }

    @ViewBuilder private var syncNoticesControl: some View {
        Toggle(isOn: $syncNotices) {
            RowName(SyncNotices.switchTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: syncNotices) { _, _ in client.tellSyncBoard() }
    }

    @ViewBuilder private var syncOwnNoticesControl: some View {
        Toggle(isOn: $syncOwnNotices) {
            RowName(SyncNotices.ownTitle(device: device)).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: syncOwnNotices) { _, _ in client.tellSyncBoard() }
    }

    @ViewBuilder private var cameraControl: some View {
        let row = cameraRow, sharing = cameraShared
        Toggle(isOn: Binding(get: { sharing }, set: { on in client.noteAction(); client.shareCamera(on) })) {
            HStack(spacing: 8) {
                RowName(CameraPolicy.Copy.row).foregroundStyle(Palette.text)
                BetaTag()
            }
        }
        .disabled(row != .enabled)
        .accessibilityLabel("\(CameraPolicy.Copy.row), beta")
        .accessibilityInputLabels([CameraPolicy.Copy.row])
        .rowFrame()
    }

    @ViewBuilder private var pencilControl: some View {
        Toggle(isOn: $pencilOn) {
            RowName(PencilSettings.pressureTitle).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    @ViewBuilder private var unlockControl: some View {
        if let macID = client.session?.macID {
            let availability = UnlockPasswordStore.availability()
            UnlockPasswordRow(client: client, macID: macID, mac: mac, availability: availability)
        }
    }

    /// Key Row opens its editor over Bar and Keys, from Favorites and a search too.
    private var keyRowControl: some View {
        MenuRow(title: KeyRowCopy.title, lines: [KeyRowCopy.rowNote]) { openKeyRow() }
    }

    private var connectionTestControl: some View {
        MenuRow(title: ConnectionTest.Words.title,
                lines: [ConnectionTest.Words.rowNote(.device(device, mac: mac))]) { openTest() }
            .modifier(OpenRow(open: !deep.isEmpty))
    }

    // MARK: Favorites (SettingsFavorites, SettingsFavoritesView; Noah, 2026-12-25)

    #if DEBUG
    /// `-SillFavorites none|three|many|<names>` (SettingsHarness): a list for this run alone, never kept.
    @State private var harnessFavorites = SettingsHarness.favorites
    @State private var harnessHeld: FavoritesSection.Held?
    @State private var harnessTyped: String?
    #endif
    private var favoritesKept: SettingsFavorites {
        #if DEBUG
        if let harnessFavorites { return SettingsFavorites(stored: harnessFavorites) }
        #endif
        return SettingsFavorites(stored: changedFavorites ?? storedFavorites)
    }

    private func keep(_ list: SettingsFavorites) {
        client.noteAction()
        #if DEBUG
        print("settings: favorites " + (list.names.isEmpty ? "none" : list.stored))
        if harnessFavorites != nil { harnessFavorites = list.stored; return }
        #endif
        changedFavorites = list.stored
        storedFavorites = list.stored
    }

    /// In at the end of the list, or out.
    private func toggleFavorite(_ setting: SettingsMenus.Setting) {
        var list = favoritesKept
        list.toggle(setting)
        keep(list)
        if list.contains(setting) { favoritesAdded += 1 } else { firstPlace.gone(.favorite(setting)) }
        if favoritesShown.isEmpty { editingFavorites = false }
    }

    private var favoritesShown: [SettingsMenus.Setting] {
        let h = here
        return favoritesKept.shown { SettingsMenus.shows($0, h) }
    }

    /// The rows' own changes, under a pane that keeps still what moves it (`still`): nothing under Reduce Motion.
    private var favoritesMotion: Animation? { reduceMotion ? nil : .easeOut(duration: 0.28) }

    private var favorites: some View {
        #if DEBUG
        let held = harnessHeld
        #else
        let held: FavoritesSection.Held? = nil
        #endif
        return FavoritesSection(shown: favoritesShown, adding: addingFavorites, editing: $editingFavorites, held: held,
                                title: { title($0, mac: mac) }, row: favoriteRow, motion: favoritesMotion, add: addFavorites, delete: toggleFavorite) { order in
            var list = favoritesKept
            list.order(order)
            keep(list)
        }
    }

    /// A setting in Favorites: its row without its notes; where iOS refused what a switch asked, why it went back off.
    private func favoriteRow(_ setting: SettingsMenus.Setting) -> AnyView {
        if setting.pictures { return AnyView(picturesRow(setting)) }
        guard let refusal = refusal(setting) else { return control(setting) }
        return AnyView(VStack(alignment: .leading, spacing: 0) {
            control(setting)
            Footnote(text: refusal, warning: true, top: 0)
        })
    }

    private func refusal(_ setting: SettingsMenus.Setting) -> String? {
        switch setting {
        case .microphone: if microphoneSwitch.permission == .denied, case .shown(_, let footnote) = client.microphoneRow { return footnote }
        case .camera: if cameraShared, CameraPolicy.Copy.showsOpenSettings(pause: client.cameraLook.pause) { return cameraNote }
        case .savePhotos: if photosDenied { return DeviceFilesCopy.photosLine(.denied) }
        default: break
        }
        return nil
    }

    /// App Icon and Around the Camera: their pictures are too tall for a list of rows, so the row says the one chosen and opens
    /// them in their menu.
    private func picturesRow(_ setting: SettingsMenus.Setting) -> some View {
        Button { if let menu = setting.menu { open(menu, at: setting) } } label: {
            HStack(spacing: 8) {
                Text(title(setting, mac: mac)).foregroundStyle(Palette.text)
                Spacer(minLength: 8)
                Text(state(setting)).foregroundStyle(Palette.muted)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(SettingsMenus.menuHint)
        .rowFrame()
    }

    private func addFavorites() {
        guard !addingFavorites else { return }
        client.noteAction()
        editingFavorites = false
        withAnimation(pageMotion) { addingFavorites = true }
    }

    private func closeAdding() {
        guard addingFavorites else { return }
        client.noteAction()
        // The keyboard goes with the menu, not once it is gone.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(pageMotion) { addingFavorites = false }
    }

    /// Another page comes: neither the menu to add from nor Edit goes along, nor the search's keyboard, nor that of a row's own field
    /// (Name, as a favorite or where a search found it): the field stays under the page, or beside it out of sight, and would keep
    /// the keyboard over what opened. What is typed in the search stays.
    private func leaveFavorites() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        seeking = false
        searchKeyboard.putAway()
        closeAdding()
        editingFavorites = false
    }

    /// Two pages became one list while something is typed in the search with a menu open beside it: that menu's page would lie over the
    /// field and what it found, the keyboard up for neither. So the first page is there, with no motion of its own under the fold's.
    private func uncoverSearch() {
        guard page != nil else { return }
        if !deep.isEmpty { client.connectionTester.stop(); deep = [] }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { page = nil }
    }

    /// Esc, and VoiceOver's escape on the first page: the menu to add from first, then what is typed in the search, then Settings.
    private func escape() {
        if showsConnection { closeConnection() } else if addingFavorites { closeAdding() } else if seeking, !sought.isEmpty { sought = "" } else { close() }
    }

    /// The menu favorites are added from: over the right page where Settings has two, its first page live beside it; up from the
    /// foot of the screen where Settings is one list. In the space `pages` is drawn in, from the pane's leading edge.
    @ViewBuilder private func adder(_ l: SettingsPane.Layout, topInset: CGFloat) -> some View {
        let place = FavoritePicker.Place(l, topInset: topInset)
        ZStack(alignment: .topLeading) {
            if addingFavorites, !place.floats {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .onTapGesture(perform: closeAdding)
                    .accessibilityHidden(true)
                    .transition(.opacity.lettingGo)
            }
            if addingFavorites {
                picker(place)
                    .transition((reduceMotion ? AnyTransition.opacity : MovedWhole.rising(SettingsPane.travel(height: l.size.height, topInset: topInset))).lettingGo)
                    .zIndex(1)
            }
        }
        .frame(width: l.span.width, height: l.size.height, alignment: .topLeading)
        .allowsHitTesting(addingFavorites)
    }

    private func picker(_ place: FavoritePicker.Place) -> some View {
        let h = here
        #if DEBUG
        let typed = harnessTyped
        #else
        let typed: String? = nil
        #endif
        return FavoritePicker(place: place, entries: entries(SettingsMenus.settings(h)), chosen: favoritesKept, keyboardTop: keysTop,
                              typedByHarness: typed, largestRows: Self.largestRowType, largestPinned: Self.largestPinnedType,
                              state: state, toggle: toggleFavorite, close: closeAdding)
    }

    // MARK: A setting in words (the menu favorites are added from, and its search)

    /// The settings in words. The same functions give what the rows draw, so the Mac's name is told to them with its marks by a copy of
    /// this panel, and stays known by its place in a sentence whatever the Mac is called.
    private func entries(_ settings: [SettingsMenus.Setting]) -> [SettingsSearch.Entry] {
        var named = self
        named.macInWords = SettingsSearch.naming(mac)
        return settings.map(named.entry)
    }

    private func entry(_ setting: SettingsMenus.Setting) -> SettingsSearch.Entry {
        SettingsSearch.Entry(setting: setting, title: title(setting, mac: mac), choices: choices(setting), notes: notes(setting))
    }

    /// Its name, as its row has it.
    private func title(_ setting: SettingsMenus.Setting, mac: String) -> String {
        switch setting {
        case .quality: return String(localized: "Quality")
        case .resolution: return String(localized: "Resolution")
        case .frameRate: return String(localized: "Frame Rate")
        case .fullScreen: return FullScreenPolicy.Copy.rowTitle
        case .virtualDisplay: return String(localized: "Virtual Display")
        case .fillPicture: return FillPictureWords.row
        case .virtualDesktop: return VirtualDesktopWords.name
        case .virtualDesktopApps: return VirtualDesktopWords.appsRow
        case .hdr: return HDRWords.row
        case .prioritizeSpeed: return String(localized: "Prioritize Encoding Speed")
        case .startOnVirtual: return VirtualDesktopWords.startRow
        case .bringWindows: return DesktopPick.row
        case .fillDesktop: return DesktopPick.fillRow
        case .smoothing: return PictureSmoothing.title
        case .evenMotion: return EvenMotion.title
        case .largerPicture: return String(localized: "Larger Picture")
        case .startInFullScreen: return FullScreenPolicy.Copy.startTitle
        case .shake: return FullScreenPolicy.Copy.shakeTitle
        case .pictureInPicture: return PictureInPicturePolicy.Copy.title
        case .statsForNerds: return StatsForNerds.Copy.title
        case .sendAudio: return String(localized: "Send Audio")
        case .mute: return String(localized: "Mute")
        case .camera: return CameraPolicy.Copy.row
        case .cameraPosition: return CameraPolicy.Copy.position
        case .cameraMirror: return CameraPolicy.Copy.mirror
        case .microphone: return MicrophonePolicy.Copy.rowTitle
        case .touchMode: return String(localized: "Touch Mode")
        case .trackpadSpeed: return TrackpadSpeed.rowTitle
        case .holdThenDrag: return TouchHold.title
        case .reverseScrolling: return String(localized: "Reverse Scrolling")
        case .followPointer: return StreamZoom.FollowPointer.title
        case .thumbnailHold: return ThumbnailHold.title
        case .gestures: return String(localized: "Three-Finger Gestures")
        case .pinch: return PinchRouting.title
        case .rotate: return PinchRouting.rotateTitle(mac: mac)
        case .trackpadZooms: return PinchRouting.trackpadTitle
        case .textFields: return TextFieldKeyboard.Copy.title
        case .suggestions: return SystemSuggestions.Copy.title
        case .hideThumbnails: return PhoneKeyboardLift.Copy.title
        case .clipboard: return ClipboardPolicy.Copy.switchTitle
        case .pasteRightAway: return ClipboardPolicy.Copy.rightAwayTitle(mac: mac)
        case .clipboardImages: return ClipboardPolicy.Copy.imagesTitle
        case .paste: return ClipboardPolicy.Copy.rowTitle(mac: mac)
        case .keyRow: return KeyRowCopy.title
        case .laptopKeyboard: return LaptopKeyboard.Copy.title
        case .laptopFlat: return LaptopFlat.Copy.title
        case .creaseStrip: return folds ? CreaseStrip.Copy.title : CreaseStrip.Copy.titleIPad
        case .swipeToType: return SwipeToType.Copy.title
        case .wordSuggestions: return TapSuggestions.Copy.title
        case .soundKey: return SoundKey.Copy.title
        case .arrowKeys: return PhoneKeyRow.Copy.title
        case .functionKeys: return FunctionKey.Copy.title
        case .standardFunctionKeys: return FunctionKey.Copy.standardTitle
        case .appsKeyboard: return AppsKeyboard.Copy.title
        case .holdToLock: return ModifierLock.Copy.title
        case .dictatedLineBreaks: return SoftNewlines.Copy.title
        case .macKeyCommands: return MacKeyCommands.Copy.title(mac: mac)
        case .optionAsCommand: return OptionAsCommand.Copy.title
        case .capsLock: return CapsLockUse.Copy.title
        case .gameController: return GamepadPolicy.title
        case .touchController: return GamepadPolicy.touchTitle
        case .controllerTrackpad: return GamepadPolicy.touchTrackpadTitle
        case .combineControllers: return GamepadPolicy.combineTitle
        case .pencil: return PencilSettings.pressureTitle
        case .pencilIgnoresFingers: return PencilSettings.ignoreFingersTitle
        case .pencilSmoothing: return PencilSettings.smoothingTitle
        case .pencilOutline: return PencilSettings.brushOutlineTitle
        case .sendFiles: return DeviceFilesCopy.sendFiles(mac: mac)
        case .sendPhotos: return DeviceFilesCopy.sendPhotos(mac: mac)
        case .getFiles: return DeviceFilesCopy.getFiles(mac: mac)
        case .askBeforeReceiving: return DeviceFilesCopy.askBeforeTitle
        case .savePhotos: return DeviceFilesCopy.photosTitle
        case .syncFolder: return SyncCopy.deviceSwitch
        case .syncNotices: return SyncNotices.switchTitle
        case .syncOwnNotices: return SyncNotices.ownTitle(device: device)
        case .recording: return RecordingPolicy.Copy.start
        case .recordSound: return RecordingPolicy.Copy.recordSound
        case .connectionTest: return ConnectionTest.Words.title
        case .directWireless: return String(localized: "Direct Wireless Connection")
        case .pairDevice: return String(localized: "Pair This \(device)…")
        case .highFrameRateAway: return StreamFrameRate.awayTitle
        case .name: return CustomDeviceName.Copy.rowTitle
        case .keepInBackground: return BackgroundStay.title
        case .liveActivities: return LiveActivities.Copy.title
        case .unlock: return UnlockPolicy.Copy.rowTitle(mac: mac, method: UnlockPasswordStore.availability().method ?? .faceID)
        case .appIcon: return AppIconChoice.Copy.title
        case .cameraCorner: return CameraCorner.Copy.rowTitle
        case .hingeDown: return CoverTurning.Copy.rowTitle
        case .hideAa: return AaButton.Copy.title
        case .language: return AppLanguage.title
        case .tour: return TourPolicy.takeTourTitle
        case .settingsTour: return TourPolicy.settingsTourTitle
        case .whatsNew: return TourPolicy.whatsNewTitle
        case .setUpAgain: return SetupCopy.settingsTitle
        case .tips: return TipJar.Copy.rowTitle
        case .thanks: return Thanks.Copy.rowTitle
        }
    }

    /// What it can be set to, where that is more than on and off.
    private func choices(_ setting: SettingsMenus.Setting) -> [String] {
        switch setting {
        case .quality: return QualityPreset.allCases.map(\.name)
        case .resolution: return [String(localized: "Retina"), String(localized: "Standard")]
        case .frameRate: return client.frameRates.map { "\($0) fps" }
        case .hdr: return HDRChoice.offered(by: client.settings.host?.hdr?.choices).map(HDRWords.name)
        case .smoothing: return PictureSmoothing.allCases.map(\.title)
        case .cameraPosition: return [CameraPolicy.Copy.front, CameraPolicy.Copy.back]
        case .touchMode: return TouchMode.choices(mac: client.hostNativeTouch).flatMap { [$0.title, $0.badge].compactMap { $0 } }
        case .pinch: return [PinchRouting.zoomPictureTitle, PinchRouting.zoomOnMacTitle(mac: mac)]
        case .optionAsCommand: return OptionAsCommand.allCases.map(OptionAsCommand.Copy.choice)
        case .capsLock: return CapsLockUse.allCases.map { CapsLockUse.Copy.choice($0, device: device) }
        case .appIcon: return AppIconChoice.allCases.map(\.title)
        case .cameraCorner: return CameraCorner.offered(battery: client.macBattery).map(\.name)
        default: return []
        }
    }

    /// What it is set to now, in a word or two; nothing for a row that does something.
    private func state(_ setting: SettingsMenus.Setting) -> String {
        func on(_ on: Bool?) -> String { on == true ? String(localized: "On") : String(localized: "Off") }
        let shown = client.settings.displayed
        switch setting {
        case .quality: return shown.map { QualityPreset.name(forBitrate: $0.bitrate) } ?? ""
        case .resolution: return shown.map { $0.captureScale >= 1.5 ? String(localized: "Retina") : String(localized: "Standard") } ?? ""
        case .frameRate: return shown.map { "\(rateShown($0)) fps" } ?? ""
        case .virtualDisplay: return on(shown?.virtualDisplay)
        case .fillPicture: return on(shown?.fillPicture)
        case .virtualDesktop: return on(shown?.virtualDesktop)
        case .virtualDesktopApps: return on(shown?.virtualDesktopApps)
        case .hdr: return HDRWords.name(HDRChoice.read(shown?.hdr).onRow)
        case .prioritizeSpeed: return on(shown?.prioritizeSpeed)
        case .startOnVirtual: return on(startOnVirtual)
        case .bringWindows: return on(bringWindows)
        case .fillDesktop: return on(bringFill)
        case .smoothing: return PictureSmoothing.stored(smoothingRaw).title
        case .evenMotion: return on(evenMotion)
        case .largerPicture: return on(largerPicture)
        case .startInFullScreen: return on(startInFullScreen)
        case .shake: return on(shakeShowsControls)
        case .pictureInPicture: return on(pictureInPicture)
        case .statsForNerds: return on(statsForNerds)
        case .sendAudio: return on(shown?.sendAudio)
        case .mute: return on(client.soundMuted)
        case .camera: return on(cameraShared)
        case .cameraPosition: return cameraPosition == CameraCodec.positionBack ? CameraPolicy.Copy.back : CameraPolicy.Copy.front
        case .cameraMirror: return on(cameraMirrored)
        case .microphone: return on(client.sharesMicrophone || microphoneSwitch.asking)
        case .touchMode: return touchMode.title
        case .trackpadSpeed: return TrackpadSpeed.stored(trackpadSpeedRaw).label
        case .holdThenDrag: return on(holdThenDrag)
        case .reverseScrolling: return on(reverseScroll)
        case .followPointer: return on(followPointer)
        case .thumbnailHold: return ThumbnailHold.valueText(thumbnailHold)
        case .gestures: return on(gesturesOn)
        case .pinch: return PinchRouting.shownZoomOnMac(stored: pinchZoomsMac, macTakesPinch: macTakesPinch)
            ? PinchRouting.zoomOnMacTitle(mac: mac) : PinchRouting.zoomPictureTitle
        case .rotate: return on(rotateOnMac)
        case .trackpadZooms: return on(trackpadZooms)
        case .textFields: return on(textFieldKeyboard)
        case .suggestions: return on(systemSuggestions)
        case .hideThumbnails: return on(hideThumbnailsWhileTyping)
        case .clipboard: return on(clipboardOn)
        case .pasteRightAway: return on(pasteRightAway)
        case .clipboardImages: return on(clipboardImages)
        case .laptopKeyboard: return on(laptopKeyboard)
        case .laptopFlat: return on(laptopFlat)
        case .creaseStrip: return on(creaseStrip)
        case .swipeToType: return on(UserDefaults.standard.bool(forKey: SwipeToType.switchKey))
        case .wordSuggestions:
            return on(TapSuggestions.on(stored: UserDefaults.standard.object(forKey: TapSuggestions.switchKey), swipe: UserDefaults.standard.bool(forKey: SwipeToType.switchKey)))
        case .soundKey: return on(rowSwitch($soundKey, KeyRowKeys.soundKey).wrappedValue)
        case .arrowKeys: return on(rowSwitch($arrowKeys, KeyRowKeys.arrowKeys, slots: [.phone]).wrappedValue)
        case .functionKeys: return on(rowSwitch($functionKeys, KeyRowKeys.functionKeys).wrappedValue)
        case .standardFunctionKeys: return on(standardFunctionKeys)
        case .appsKeyboard: return on(appsKeyboard)
        case .holdToLock: return on(holdToLock)
        case .dictatedLineBreaks: return on(dictatedLineBreaks)
        case .macKeyCommands: return on(macKeyCommands)
        case .optionAsCommand: return OptionAsCommand.Copy.choice(.stored(UserDefaults.standard.string(forKey: OptionAsCommand.key)))
        case .capsLock: return CapsLockUse.Copy.choice(.stored(UserDefaults.standard.string(forKey: CapsLockUse.key)), device: device)
        case .gameController: return on(gameControllerOn)
        case .touchController: return on(touchControllerOn)
        case .controllerTrackpad: return on(controllerTrackpad)
        case .combineControllers: return on(combineControllersOn)
        case .pencil: return on(pencilOn)
        case .pencilIgnoresFingers: return on(pencilIgnoresFingers)
        case .pencilSmoothing: return on(pencilSmooths)
        case .pencilOutline: return on(pencilOutline)
        case .askBeforeReceiving: return on(askBeforeReceiving)
        case .savePhotos: return on(photosAutoSave)
        case .syncFolder: return on(syncFolder)
        case .syncNotices: return on(syncNotices)
        case .syncOwnNotices: return on(syncOwnNotices)
        case .recordSound: return on(recordSound && shown?.sendAudio == true)
        case .connectionTest: return ConnectionTest.Words.rowNote(.device(device, mac: mac))
        case .directWireless: return on(shown?.directWireless)
        case .highFrameRateAway: return on(highFrameRateAway)
        case .name: return customDeviceName.isEmpty ? device : customDeviceName
        case .keepInBackground: return on(keepInBackground)
        case .liveActivities: return on(liveActivities)
        case .unlock: return on(client.session?.macID.map(UnlockPasswordStore.isSaved))
        case .appIcon: return AppIconChoice.current(alternateIconName: AppIconNow.alternateName()).title
        case .cameraCorner: return CameraCorner.shown(CameraCorner.stored(cameraCornerRaw), battery: client.macBattery).name
        case .hingeDown: return on(hingeDownOnly)
        case .hideAa: return on(hidesAa)
        case .language: return AppLanguage.ofThisApp ?? ""
        case .fullScreen, .keyRow, .paste, .sendFiles, .sendPhotos, .getFiles, .recording, .pairDevice, .tour, .settingsTour, .whatsNew, .setUpAgain, .tips, .thanks: return ""
        }
    }

    /// The notes under it that are about it, as its menu shows them now: what a search looks through after the names.
    private func notes(_ setting: SettingsMenus.Setting) -> [String] {
        switch setting {
        case .quality, .frameRate:
            // One note under the three first rows: what it says of frames is Frame Rate's.
            guard let now = client.settings.displayed else { return [] }
            return SettingsSearch.sentences(qualityNow(now)).filter { $0.contains(" fps") == (setting == .frameRate) }
        case .fullScreen: return fullScreen.map { [$0.note] } ?? []
        case .virtualDisplay: return [virtualDisplayNote]
        case .fillPicture: return [FillPictureWords.footnote(on: client.settings.displayed?.fillPicture == true)]
        case .virtualDesktop: return [VirtualDesktopWords.panelFootnote(on: client.settings.displayed?.virtualDesktop == true, mac: mac, size: nil, hz: nil)]
        case .virtualDesktopApps: return [VirtualDesktopWords.appsPanelFootnote(virtualDesktopOn: client.settings.displayed?.virtualDesktop == true)]
        case .hdr: return [HDRWords.footnote(mac: mac)]
        case .prioritizeSpeed: return [prioritizeSpeedNote]
        case .startOnVirtual: return [VirtualDesktopWords.startFootnote(virtualDesktopOn: client.settings.displayed?.virtualDesktop == true, mac: mac)]
        case .bringWindows: return [DesktopPick.footnote(on: bringWindows, fill: bringFill)]
        case .smoothing: return [PictureSmoothing.footnote]
        case .evenMotion: return [EvenMotion.footnote]
        case .largerPicture: return [Self.largerPictureFooter(brings: client.bringsToDesktop)]
        case .startInFullScreen: return [FullScreenPolicy.Copy.startFootnote]
        case .shake: return [FullScreenPolicy.Copy.shakeFootnote(device: device)]
        case .pictureInPicture: return [PictureInPicturePolicy.Copy.footnote(mac: mac, device: device)]
        case .statsForNerds: return [StatsForNerds.Copy.footnote(device: device)]
        case .sendAudio, .mute:
            let note = Self.sendAudioFooter(client.settings.displayed?.sendAudio, muted: client.soundMuted, mac: mac, device: device)
            return SettingsSearch.about(title(setting, mac: mac), in: note, titles: [title(.sendAudio, mac: mac), title(.mute, mac: mac)])
        case .camera: return [cameraNote]
        case .cameraMirror: return [CameraPolicy.Copy.mirrorFootnote(mac: mac)]
        case .microphone: if case .shown(_, let footnote) = client.microphoneRow(mac: mac) { return [footnote] } else { return [] }
        case .touchMode: return [TouchMode.footnote(mac: mac, device: device, native: TouchMode.offersNative(client.hostNativeTouch), trackpadZooms: trackpadZoomsNow)]
            + (TouchMode.offersNative(client.hostNativeTouch) ? [TouchMode.whenTouchesStop] : [])
        case .trackpadSpeed: return [TrackpadSpeed.footnote(device: device, isiOSAppOnMac: Self.onAMac)]
        case .holdThenDrag: return [TouchHold.footnote]
        case .reverseScrolling: return [Self.reverseScrollFooter(device: device)]
        case .followPointer: return [StreamZoom.FollowPointer.footnote]
        case .thumbnailHold: return [ThumbnailHold.footnote]
        case .gestures: return [gesturesFooter]
        case .pinch: return [PinchRouting.footnote(mac: mac, device: device, macTakesPinch: macTakesPinch)]
        case .rotate: return [PinchRouting.rotateFootnote]
        case .trackpadZooms: return [PinchRouting.trackpadFootnote]
        case .textFields: return [TextFieldKeyboard.Copy.footnote(mac: mac)]
        case .suggestions: return [SystemSuggestions.Copy.footnote(mac: mac, device: device)]
        case .hideThumbnails: return [PhoneKeyboardLift.Copy.footnote]
        case .clipboard, .pasteRightAway, .clipboardImages, .paste:
            let titles = [SettingsMenus.Setting.clipboard, .pasteRightAway, .clipboardImages, .paste].map { title($0, mac: mac) }
            return SettingsSearch.about(title(setting, mac: mac), in: clipboardFootnote, titles: titles)
        case .keyRow: return [KeyRowCopy.rowNote]
        case .laptopKeyboard: return [folds ? LaptopKeyboard.Copy.footnote : LaptopKeyboard.Copy.footnoteIPad]
        case .laptopFlat: return [LaptopFlat.Copy.footnote]
        case .creaseStrip: return [folds ? CreaseStrip.Copy.footnote : CreaseStrip.Copy.footnoteIPad]
        case .swipeToType: return [SwipeToType.Copy.footnote(iPad: !DuoLayout.phoneArrangement)]
        case .wordSuggestions: return [TapSuggestions.Copy.footnote]
        case .soundKey: return [SoundKey.Copy.footnote(device: device)]
        case .arrowKeys: return [PhoneKeyRow.Copy.footnote]
        case .functionKeys: return [functionKeysNote]
        case .appsKeyboard: return [AppsKeyboard.Copy.footnote]
        case .holdToLock: return [ModifierLock.Copy.footnote]
        case .dictatedLineBreaks: return [SoftNewlines.Copy.footnote]
        case .macKeyCommands: return [MacKeyCommands.Copy.footnote(mac: mac)]
        case .optionAsCommand:
            return [OptionAsCommand.Copy.footnote(.stored(UserDefaults.standard.string(forKey: OptionAsCommand.key)), mac: mac,
                                                  keeper: Self.onAMac ? String(localized: "This Mac") : String(localized: "This \(device)"))]
        case .capsLock:
            return [CapsLockUse.Copy.footnote(.stored(UserDefaults.standard.string(forKey: CapsLockUse.key)), mac: mac, device: device,
                                              macSwitches: client.hostCapsLockSwitches)]
        case .gameController:
            return [GamepadPolicy.footnote(on: false, device: device, mac: mac, waiting: nil, found: false)]
        case .touchController: return [GamepadPolicy.touchFootnote(on: touchControllerOn, trackpad: controllerTrackpad, mac: mac, waiting: nil)]
        case .controllerTrackpad: return [GamepadPolicy.touchTrackpadFootnote]
        case .combineControllers: return [GamepadPolicy.combineFootnote(device: device, mac: mac)]
        case .pencil: return [PencilSettings.pressureFootnote(on: pencilOn, hostPencil: client.hostPencil, mac: mac)]
        case .pencilIgnoresFingers: return [PencilSettings.ignoreFingersFootnote]
        case .pencilSmoothing: return [PencilSettings.smoothingFootnote]
        case .pencilOutline: return [PencilSettings.brushOutlineFootnote]
        case .sendFiles: return DeviceFilesCopy.footnote(client.filesOffering, mac: mac, device: device).map { [$0] } ?? []
        case .getFiles: return [DeviceFilesCopy.receiveFootnote(askBefore: askBeforeReceiving, photos: photosAutoSave, mac: mac, device: device)]
        case .syncFolder: return client.syncState.map { [SyncCopy.deviceLine($0, mac: mac)] } ?? []
        case .syncNotices: return [SyncNotices.footnote(on: syncNotices, own: syncOwnNotices, mac: mac, device: device)]
        case .recording: return [recordingNote]
        case .connectionTest: return [ConnectionTest.Words.rowNote(.device(device, mac: mac))]
        case .directWireless: return [directFooter(on: client.settings.displayed?.directWireless == true)]
        case .pairDevice: return [pairNote(atHome: remoteRoute == nil && client.sessionAtHomeOverTLS)]
        case .highFrameRateAway: return [StreamFrameRate.awayFootnote(device: device), StreamFrameRate.awayWarning(bitrate: bitrateAway)]
        case .name: return [nameNote]
        case .keepInBackground: return [keepInBackgroundNote]
        case .liveActivities: return [liveActivitiesNote]
        case .unlock: return [UnlockPolicy.Copy.footnote(mac: mac, method: UnlockPasswordStore.availability().method ?? .faceID, device: device)]
        case .appIcon: return [AppIconChoice.Copy.footnote(device: device)]
        case .cameraCorner:
            return [CameraCorner.Copy.footnote(mac: mac, batteryOffered: CameraCorner.offered(battery: client.macBattery).contains(.macBattery),
                                                 island: duoEnvironment.hinge == .unknown)]
        case .hingeDown: return [CoverTurning.Copy.footnote]
        case .hideAa: return [AaButton.Copy.footnote]
        case .language: return [Self.languageFooter]
        case .tour: return [TourPolicy.takeTourFootnote(device: device)]
        case .tips: return [TipJar.Copy.rowFootnote]
        case .thanks: return [Thanks.Copy.rowFootnote]
        case .resolution, .frameRate, .fillDesktop, .cameraPosition, .standardFunctionKeys, .sendPhotos, .askBeforeReceiving, .savePhotos,
             .syncOwnNotices, .recordSound, .settingsTour, .whatsNew, .setUpAgain: return []
        }
    }

    private var prioritizeSpeedNote: String { String(localized: "Lower latency when \(mac) is busy, at a softer picture.") }
    private var virtualDisplayNote: String {
        String(localized: "The window you pick moves onto an invisible display on \(mac) while it streams, so it keeps updating when covered.")
            + (client.bringsToDesktop ? sentenceGap + String(localized: "\(DesktopPick.row) is on, so the windows you pick here come to the Desktop instead.") : "")
    }

    /// "More Settings" and its card (Noah, 2026-12-21): each menu that shows here (SettingsMenus.menus), its name, what
    /// its page holds here in a line under it in the footnotes' colour, and a chevron; a tap opens its page. The heading,
    /// the lines and the cards are the look's (SettingsLook).
    @ViewBuilder private var menus: some View {
        let h = here
        let shown = SettingsMenus.menus(h)
        let look = SettingsLook.shown
        if look.heading {
            Text(SettingsMenus.moreSettings)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
        }
        // A group's gap under each card, which a footnote gives elsewhere.
        ForEach(look.cards(shown), id: \.self) { card in
            // Beside its page, on two pages side by side, the menu that is open is marked.
            let opened = page.flatMap { card.firstIndex(of: $0) }
            Rows {
                ForEach(card, id: \.self) { p in
                    if p != card.first {
                        let i = card.firstIndex(of: p) ?? 0
                        RowDivider().modifier(BesideOpenRow(open: opened == i || opened == i - 1))
                    }
                    MenuRow(title: p.title, lines: look.lines(SettingsMenus.summaryItems(p, h, device: device))) { open(p) }
                        .modifier(OpenRow(open: page == p, first: p == card.first, last: p == card.last))
                        .id(p)
                        .accessibilityFocused($headerFocus, equals: .menu(p))
                        .modifier(SettingsMark(.menu(p)))
                }
            }
            .padding(.bottom, 12)
        }
    }

    /// "This iPad" ("This iPhone") over this device's rows, on a page that has the Mac's rows first.
    private var deviceHeading: some View {
        Text("This \(device)")
            .font(.footnote.weight(.medium))
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    /// Sill's Home Screen icon, chosen here beside the version (Noah, 2026-11-18; docs/app-icons-plan.md): the
    /// group's title, the categories of icons (AppIconPicker), and under them what the choice changes and the way
    /// back (AppIconChoice). Only where iOS can change the icon.
    @ViewBuilder private var appIcon: some View {
        if AppIconPicker.offered {
            Text(AppIconChoice.Copy.title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            Rows { one(.appIcon) }
            Footnote(text: AppIconChoice.Copy.footnote(device: device))
        }
    }

    /// The Tip Jar: one row that opens its page (TipJarPage), with its footnote. Only while the App Store sells tips here
    /// (SettingsMenus.shows, TipStore.offered).
    @ViewBuilder private var tips: some View {
        Rows {
            one(.tips)
        }
        Footnote(text: TipJar.Copy.rowFootnote)
    }

    /// Sponsors and Contributors (issue #154): one row, before the version, that opens the thank-you page (ThanksPage,
    /// its list built in from `Thanks`), with its footnote. On every device; nothing is sent or fetched.
    @ViewBuilder private var thanks: some View {
        Rows {
            one(.thanks)
        }
        Footnote(text: Thanks.Copy.rowFootnote)
    }

    /// Around the Camera (CameraCorner; Noah, 2026-12-20: "the settings page should show the effects in a select screen
    /// the same way the icons are shown, also put them below the icons. This is only on the Duo for now."): what the
    /// iPhone Duo's cover draws round its camera when it is closed, the same choice a swipe there makes, as App Icon's
    /// tiles (CameraCornerPicker), right under them; on the Duo, and since 2026-12-26 on an iPhone whose Dynamic Island iOS
    /// reports (Noah: "The same settings group"), the footnote in its own words there. The Mac Battery only while the Mac says its battery,
    /// and the tile marked is what the cover shows (the default while the choice is not offered). Its own getter, small:
    /// the panel's type depth overflowed the main thread's stack on iOS 27.3.
    @ViewBuilder private var cameraCorner: some View {
        if aroundCamera {
            let offered = CameraCorner.offered(battery: client.macBattery)
            Text(CameraCorner.Copy.rowTitle)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            Rows { one(.cameraCorner) }
            Footnote(text: CameraCorner.Copy.footnote(mac: mac, batteryOffered: offered.contains(.macBattery),
                                                      island: duoEnvironment.hinge == .unknown))
        }
    }

    private var aroundCamera: Bool { CameraCorner.offers(duo: duoEnvironment.hinge != .unknown, island: duoEnvironment.island) }

    /// Hinge Down When Sideways (CoverTurning): the closed iPhone Duo turned sideways only with the hinge at the bottom, on
    /// unless turned off; on the Duo alone. The app's root hears the change (CoverTurningKeeper).
    @ViewBuilder private var hingeDownRow: some View {
        if duoEnvironment.hinge != .unknown {
            Rows {
                one(.hingeDown)
            }
            Footnote(text: CoverTurning.Copy.footnote)
        }
    }

    /// Hide Aa When It Can’t Be Used (AaButton; Noah, 2026-12-23): on every device, on Look; the bar follows at once.
    @ViewBuilder private var hideAaRow: some View {
        Rows {
            one(.hideAa)
        }
        Footnote(text: AaButton.Copy.footnote)
    }

    /// Language (AppLanguage; Noah, 2026-12-25): the language Sill is in, in its own name, last on Look; a tap opens
    /// Sill's page in the Settings app, where iOS keeps the choice. iOS has the choice there while the device has two
    /// languages, and with one because Info.plist asks for it (UIPrefersShowingLanguageSettings); the footnote says the way
    /// to it where neither holds. No arrow of a menu's: this leaves Sill.
    @ViewBuilder private var languageRow: some View {
        Rows {
            one(.language)
        }
        Footnote(text: Self.languageFooter)
    }
    /// Under Language, and VoiceOver's hint on it.
    static let languageFooter = String(localized: "Opens Sill’s page in the Settings app, where you choose its language. If Language isn’t there, first add a second language in the Settings app under General › Language & Region.")
    static let languageHint = String(localized: "Opens Sill’s page in the Settings app.")

    /// The last line, after Take the Tour's footnote (Noah, 2026-11-11: "at the bottom of settings";
    /// docs/version-label-plan.md): this app's version and build, "Sill 0.6.2 (1400)" (VersionLine),
    /// in the footnotes' size, colour and inset, the gap between groups above it (the footnote's own)
    /// and below it. In the part that scrolls, so the header and Disconnect stay as they are.
    @ViewBuilder private var versionLine: some View {
        #if DEBUG
        TrialsRow()
        #endif
        if let label = VersionLabel.shown {
            VersionLine(label: label)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
        }
    }

    /// The last group: this device's, not the Mac's, so after everything about the Mac, and there
    /// whatever the Mac is (while settings load, and for a Mac without them). It sends nothing. It
    /// comes after This iPad's gestures and Pencil, under their footnote, so it needs no space of its own above
    /// it even while the Mac's settings load. Take the Tour, then Settings Tour, What's New, and
    /// Set Up Sill Again (Noah, 2026-12-26: "next to the tour button and the what's new button"), one footnote for all.
    @ViewBuilder private var tour: some View {
        Rows {
            one(.tour)
            RowDivider()
            one(.settingsTour)
            RowDivider()
            one(.whatsNew)
            if !Self.onAMac {
                RowDivider()
                one(.setUpAgain)
            }
        }
        Footnote(text: !Self.onAMac ? SetupCopy.settingsFootnote(device: device) : TourPolicy.takeTourFootnote(device: device))
    }

    #if DEBUG
    /// DEBUG ONLY: the dictation record (DictationRecord), with which build and system made it, on the clipboard.
    private func copyDictationRecord() {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        StreamClient.copyFromSill(DictationRecord.text(
            header: "Dictation record: Sill \(version) (\(build)), iOS \(UIDevice.current.systemVersion), \(UIDevice.current.model)"))
    }
    #endif

    private func tourButton(_ title: String, hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RowName(title)
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(hint)
        .rowFrame()
    }

    /// Full Screen (docs/full-screen-plan.md), Start in Full Screen (#416) and Shake to Show Controls, each with its words
    /// under it: the way in now (a button: the interface is shown whenever this row is seen), whether each connection
    /// hides the controls by itself, and whether a shake brings them back. Three groups, a footnote under each, so they
    /// never touch. Full Screen is on the first screen, after Frame Rate (Noah, 2026-12-21: "full screen should not be
    /// a drop-down box but a button"); the other two on Picture and Display.
    @ViewBuilder private var fullScreenButton: some View {
        // Not here in the looks that have it in the everyday card, while that card shows.
        if let fullScreen, !(SettingsLook.shown.fullScreenInCard && client.settings.host != nil) {
            Rows { one(.fullScreen) }
            // The look's words for the way back; why it is dimmed, or what is in its way (FullScreenPolicy.Copy.rowNote), as they are.
            Footnote(text: fullScreen.note == FullScreenPolicy.Copy.footnote
                     ? SettingsLook.shown.fullScreenNote(whole: FullScreenPolicy.Copy.footnote) : fullScreen.note)
        }
    }

    private func fullScreenRow(_ fullScreen: FullScreenRow) -> some View {
        Button(action: fullScreen.hide) {
            HStack(spacing: 10) {
                RowName(FullScreenPolicy.Copy.rowTitle)
                    .foregroundStyle(fullScreen.offered ? Palette.accent : Palette.muted)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .foregroundStyle(fullScreen.offered ? Palette.accent : Palette.muted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!fullScreen.offered)
        .accessibilityHint(FullScreenPolicy.Copy.rowHint)
        .rowFrame()
    }

    /// Start in Full Screen (#416): each connection hides the controls once the picture comes. Off by default.
    @ViewBuilder private var startInFullScreenRow: some View {
        if fullScreen != nil {
            Rows {
                one(.startInFullScreen)
            }
            Footnote(text: FullScreenPolicy.Copy.startFootnote)
        }
    }

    /// Shake to Show Controls: on unless turned off.
    @ViewBuilder private var shakeRow: some View {
        if fullScreen != nil {
            Rows {
                one(.shake)
            }
            Footnote(text: FullScreenPolicy.Copy.shakeFootnote(device: device))
        }
    }

    /// Most-changed first, so the compact halves' 259 pt shows Quality, Resolution and Frame Rate
    /// before anything scrolls.
    private func streamRows(_ shown: StreamSettings) -> some View {
        Rows {
            one(.quality)
            RowDivider()
            one(.resolution)
            RowDivider()
            one(.frameRate)
            if SettingsLook.shown.fullScreenInCard, let fullScreen {
                RowDivider()
                fullScreenRow(fullScreen)
            }
        }
    }

    /// A Mac-held value such as 75 selects no segment, as on the Mac. 30 and 80 only on a Mac that takes them (#489:
    /// HostSettingsState.frameRates), an older one would refuse them; and 80 only where this screen has one, 120 where it shows it (SettingsChoices.even).
    ///
    /// The rate is this device's own since 2026-12-27 (StreamFrameRate.picked): the Mac's own Frame Rate goes up for it, never down.
    private func ratePicker(_ shown: StreamSettings) -> some View {
        Picker("Frame Rate", selection: Binding(get: { rateShown(shown) }, set: { fps in
            let pick = StreamFrameRate.picked(fps, limit: shown.maxFPS)
            ownFrameRate = pick.own
            if let raises = pick.raises { client.changeSettings(HostSettingsChange(maxFPS: raises)) } else { client.noteAction() }
        })) {
            ForEach(client.frameRates, id: \.self) { Text("\($0) fps").tag($0) }
        }
    }

    /// What the row shows (`ownFrameRate` read here, so that it is drawn again as it changes).
    private func rateShown(_ shown: StreamSettings) -> Int {
        _ = ownFrameRate
        return StreamFrameRate.shown(own: client.ownFrameRate, limit: shown.maxFPS, screen: StreamClient.screenFacts()?.hz)
    }

    /// Quality's menu. The row shows the quality's name alone ("Extreme"; "12 Mbps" for a bitrate set by hand on
    /// the Mac) and the menu lists each quality with its rate ("Extreme — 150 Mbps"): with the rate in the row
    /// too, Extreme's did not fit beside the title on an iPhone on its side and the row stacked (Noah,
    /// 2026-11-12: "just showing the Mbps in the menu itself would work to solve this"). A menu's own label can
    /// differ from its choices from iOS 18 on; before that the row shows the whole title, as it did.
    private func qualityPicker(_ shown: StreamSettings) -> some View {
        MenuPicker(title: String(localized: "Quality"), value: QualityPreset.name(forBitrate: shown.bitrate),
                   selection: binding(shown.bitrate) { HostSettingsChange(bitrate: $0) }) { qualityChoices(shown) }
    }

    @ViewBuilder private func qualityChoices(_ shown: StreamSettings) -> some View {
        ForEach(QualityPreset.allCases) { Text($0.title).tag($0.rawValue) }
        if QualityPreset(rawValue: shown.bitrate) == nil {
            // Set by hand on the Mac: shown, never offered (the Mac's menu does the same).
            Text(QualityPreset.title(forBitrate: shown.bitrate)).tag(shown.bitrate)
        }
    }

    /// Shows the value the panel displays; moving the control sends that one field. Nothing else
    /// ever sends (not `onChange(of:)`, not a state arriving).
    private func binding<V>(_ value: V, _ change: @escaping (V) -> HostSettingsChange) -> Binding<V> {
        Binding(get: { value }, set: { client.changeSettings(change($0)) })
    }

    // MARK: Away from home

    /// This connection's way in from afar, when it is one.
    private var remoteRoute: RemoteRoute? { client.remoteRoute }

    /// The Mac's last group (docs/remote-access-plan.md §7.11, docs/home-pairing-plan.md §7.6):
    /// whether this device is paired with the Mac and can reach it away from home, from the Mac's
    /// kind 18 (DiscoveryPolicy.awayFromHome). "Paired" for a saved Mac, however it paired; Pair This
    /// iPad… only in an unpaired session: at home over TLS on a Mac that lets any device in (it pairs
    /// at this session's own door, Remote Access on or not), or over a plain door with Remote Access
    /// on (through the remote door, as before). None from an older Mac (no kind 18 on this
    /// connection).
    @ViewBuilder private var awayFromHome: some View {
        if let info = client.macInfo {
            Text("Away from home")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            switch awayState(info) {
            case .paired(let reach):
                Rows {
                    Label("Paired", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Palette.text)
                        .rowFrame()
                }
                switch reach {
                case .connected:
                    if let r = remoteRoute {
                        // The way this connection went, address by address, for a bug report (DialReport, #525): a long
                        // press, as the version line's Copy.
                        Footnote(text: String(localized: "Connected \(r.phrase)."))
                            .contentShape(Rectangle())
                            .contextMenu { Button(DialReport.Copy.button, systemImage: "doc.on.doc") { copyDial(r) } }
                            .accessibilityAction(named: DialReport.Copy.spoken) { copyDial(r) }
                    }
                case .reaches:
                    Footnote(text: Self.reach(info, mac: mac))
                case .turnOnRemoteAccess:
                    Footnote(text: Self.turnOnRemoteAccess(mac))
                }
            case .pairThisDevice(let atHome):
                Rows {
                    one(.pairDevice)
                }
                Footnote(text: pairNote(atHome: atHome))
            case .turnOnRemoteAccess:
                Footnote(text: Self.turnOnRemoteAccess(mac))
            }
        }
    }

    private func awayState(_ info: MacInfo) -> DiscoveryPolicy.AwayFromHome {
        DiscoveryPolicy.awayFromHome(saved: client.macInfoSaved, remoteSession: remoteRoute != nil,
                                     remoteAccess: info.remoteAccess, tlsAtHome: client.sessionAtHomeOverTLS)
    }

    private func pairNote(atHome: Bool) -> String {
        atHome ? DiscoveryPolicy.HomeCopy.pairThisDeviceAtHome(mac: mac, device: device)
            : String(localized: "Pair once to reach \(mac) through your VPN or the internet. \(mac) shows a code; scan it with this \(device).")
    }

    private func copyDial(_ route: RemoteRoute) {
        client.noteAction()
        UIPasteboard.general.string = client.copiedDial(route) ?? DialReport.result(connected: route.phrase)
    }

    /// With Remote Access off on the Mac: how to reach it away from home.
    static func turnOnRemoteAccess(_ mac: String) -> String {
        String(localized: "To reach \(mac) away from home, turn on Remote Access in Sill’s Settings on the Mac.")
    }

    // MARK: This device

    /// Share Microphone (docs/microphone-plan.md §7, §8; #191's name): this device's microphone as Sill Microphone
    /// on the Mac, a beta. After the clipboard's rows, with the other Share switch, in the whole-screen Settings
    /// pane's device part (#393), This ‹device›. Shown as MicrophonePolicy.row says: none for a Mac
    /// that cannot take it (the CLI) or a locked one (the header says why); off and dimmed with the Mac's word
    /// while it cannot; "Update Sill" for an older Sill.app. Turning it on asks for the permission the first time;
    /// refused, the switch goes back off and the footnote says so, with Open Settings.
    @ViewBuilder private var microphoneRows: some View {
        if case .shown(_, let footnote) = client.microphoneRow {
            Rows {
                one(.microphone)
                if microphoneSwitch.permission == .denied {
                    RowDivider()
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Text(MicrophonePolicy.Copy.openSettings).foregroundStyle(Palette.accent)
                    }
                    .rowFrame()
                }
            }
            Footnote(text: footnote)
        }
    }

    // MARK: Recording the stream (#284, docs/recording-plan.md)

    /// This iPad's (This iPhone's) first rows: Start Recording (Settings closes for the count over the picture;
    /// Cancel Recording during the count, Stop Recording while it records, both also pinned at the top), Record
    /// Sound (shown while the Mac has sound, dimmed and off while Send Audio is off), and the footnote: what is
    /// recorded, where it goes, what the Mac says. For every Mac, an older one too (it records; the footnote says
    /// its menu won't show it); dimmed, with its hint, while nothing streams. When the whole-screen Settings pane
    /// (#393) landed, these went into its device part and the Stop row into its header (set-070-b).
    @ViewBuilder private var recordingRows: some View {
        let soundRow = RecordingPolicy.soundRow(macHasSound: client.macHasSound, sendAudio: client.settings.displayed?.sendAudio)
        Rows {
            one(.recording)
            if soundRow != .hidden {
                RowDivider()
                one(.recordSound)
            }
        }
        Footnote(text: recordingNote)
    }

    /// Under them: why there is nothing to record, what is recorded and where it goes.
    private var recordingNote: String {
        let dimmed: Bool = { if case .startDimmed = client.recordingRow { return true } else { return false } }()
        return (dimmed ? RecordingPolicy.Copy.dimmedHint + " " : "")
            + RecordingPolicy.Copy.footnote(mac: client.macName.isEmpty ? nil : mac, device: device,
                                            macShowsIt: RecordingPolicy.Copy.macShowsIt(recordings: client.hostRecordings),
                                            soundRow: RecordingPolicy.soundRow(macHasSound: client.macHasSound, sendAudio: client.settings.displayed?.sendAudio))
    }

    static func recordingTitle(_ row: RecordingPolicy.Row) -> String {
        switch row {
        case .start, .startDimmed: return RecordingPolicy.Copy.start
        case .cancel: return RecordingPolicy.Copy.cancel
        case .stop: return RecordingPolicy.Copy.stop
        }
    }

    /// Pinned under the header while this window counts or records: Cancel Recording, or Stop Recording with the
    /// light's words under it ("Recording · 1:42 · 230 MB"); after a recording ends, its note in its place while
    /// the note lasts (Stop tapped here: its "Saved…" right where it was tapped; a Start refused for space: why).
    @ViewBuilder private var recordingTopRow: some View {
        let r = client.recording
        switch r.phase {
        case .counting, .starting, .recording:
            let counting: Bool = { if case .counting = r.phase { return true } else { return false } }()
            let seconds: Double? = r.phase == .recording ? r.seconds ?? 0 : nil
            Button {
                client.stopRecording(counting ? .cancel : .stop)
            } label: {
                HStack(spacing: 10) {
                    Circle().fill(Color.red).frame(width: 10, height: 10).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(counting ? RecordingPolicy.Copy.cancel : RecordingPolicy.Copy.stop)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.red)
                        if !counting {
                            Text(RecordingPolicy.Copy.topRow(seconds: seconds, bytes: r.bytes, minutesLeft: r.minutesLeft))
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(r.minutesLeft == nil ? Palette.muted : Color.orange)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
            .accessibilityLabel(counting ? RecordingPolicy.Copy.cancel
                                         : RecordingPolicy.Copy.topRowSpoken(seconds: seconds, bytes: r.bytes, minutesLeft: r.minutesLeft))
            .padding(.bottom, 10)
        case .idle, .finishing:
            if let note = client.recordingNote {
                Footnote(text: note.text, warning: note.warning, top: 0)
            }
        }
    }

    /// This device's own group, after the Mac's: recording the stream first (#284, `recordingRows`), then Picture
    /// in Picture where iOS has it (#291) and High Frame Rate Away on faster screens. Full Screen and Shake to
    /// Show Controls while the Mac's settings do not show; on an iPhone Larger Picture and Hide Thumbnails While
    /// Typing (PhoneKeyboardLift); Share Clipboard while the Mac shares its clipboard, with Paste on ‹Mac› Right Away
    /// (whether a Paste also presses ⌘V there) and Paste on ‹Mac› (the system's Paste control) under it while on;
    /// then the rows about touch: Touch Mode (#178, TouchMode: Direct Touch, or the whole picture as the Mac's
    /// trackpad), Trackpad Speed (#86, TrackpadSpeed), Hold, Then Drag (TouchHold, #292: Direct Touch's, dimmed in Trackpad mode), Reverse Scrolling,
    /// Follow the Pointer (StreamZoom.FollowPointer, #327: the on-screen trackpad's pointer and the zoomed
    /// picture), how long a thumbnail is held for its window's lights, and the switch for three-finger gestures
    /// with what each does when the Mac takes them; then Keys (`keys`: the key row's switches); Take the Tour
    /// follows it. After the Mac's rows because it is the least changed, and the compact halves' 259 pt show the
    /// Mac's rows first. For every Mac: each changes only what this device sends (a drag being the left button's
    /// down, moves and up), which every Sill for Mac takes. The clipboard switch subscribes or stops, and
    /// High Frame Rate Away sets this device's viewport request. A gesture row, activated by VoiceOver, Voice Control or Switch
    /// Control, does its gesture on the Mac as three fingers would (`sendGesture`: the switch, the Mac's
    /// `gestures`, the Desktop first while a window streams).
    /// This ‹device›'s rows, each group its own getter, drawn behind an `AnyView` of its own (`rowView`): with every row
    /// in one builder the type was deep enough that making it overflowed the main thread's stack when Settings opened
    /// (an iPhone Duo on iOS 27.3, 2026-12-20: SIGSEGV in the Swift runtime's type decoder under `thisDevice.getter`).
    /// A new row is a getter of its own and a `SettingsMenus.Row` on its page.
    ///
    /// Name (issue #118, PR #199 by addhumal; docs/names-plan.md): on Connection and Security, under the Mac's rows.
    /// Macs this device paired list it by this name; it goes to no other Mac.
    @ViewBuilder private var nameRow: some View {
        Rows { one(.name) }
        Footnote(text: nameNote)
    }

    private var nameNote: String {
        CustomDeviceName.Copy.footnote(device: device)
            + (client.connected && client.sessionPinnedMacID == nil ? sentenceGap + CustomDeviceName.Copy.notPaired(mac: mac, device: device) : "")
    }

    /// Picture in Picture (#291, docs/picture-in-picture-plan.md): where iOS has it. The hub looks again when it
    /// changes. Last on Picture and Display.
    @ViewBuilder private var pictureInPictureRow: some View {
        if PictureInPicture.supported {
            Rows {
                one(.pictureInPicture)
            }
            Footnote(text: PictureInPicturePolicy.Copy.footnote(mac: mac, device: device))
        }
    }

    /// Stats for Nerds (docs/stats-plan.md; Noah, 2026-12-20): this device's switch, last on Picture and Display; the
    /// overlay over the picture shows or goes as it moves, no reconnect.
    @ViewBuilder private var statsForNerdsRow: some View {
        Rows {
            one(.statsForNerds)
        }
        Footnote(text: StatsForNerds.Copy.footnote(device: device))
        #if DEBUG
        // DEBUG ONLY (DebugMode): in this row's own view, so the rows' model (SettingsMenus) and every other build have none.
        Rows {
            Toggle(isOn: $debugMode) {
                Text(DebugMode.Copy.title).foregroundStyle(Palette.text)
            }
            .rowFrame()
            .onChange(of: debugMode) { _, _ in client.noteAction() }
        }
        Footnote(text: DebugMode.Copy.footnote)
        #endif
    }

    /// Stay Connected in the Background: about leaving Sill with a session. On unless turned off, on every iPhone and
    /// iPad.
    @ViewBuilder private var keepInBackgroundRow: some View {
        Rows {
            one(.keepInBackground)
        }
        // Where Sill opens several windows (an iPad, the iPhone Duo), that it keeps one behind the others too (#359).
        Footnote(text: keepInBackgroundNote)
    }

    private var keepInBackgroundNote: String {
        BackgroundStay.footnote(mac: mac)
            + (UIApplication.shared.supportsMultipleScenes ? WindowSessionPolicy.Copy.staysConnected : "")
    }

    /// Live Activities (LiveActivities; Noah, 2026-12-26: "a switch in settings and there to be a checkbox menu"): the
    /// switch, on unless turned off, and while it is on each kind this device has with its tick and its one sentence.
    @ViewBuilder private var liveActivityRows: some View {
        let _ = liveTicks               // a tick moved draws the rows again
        let kinds = StreamClient.liveActivityKinds, choice = StreamClient.liveActivities
        Rows {
            one(.liveActivities)
            if liveActivities {
                if !liveKeeper.allowed {
                    RowDivider()
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Text(LiveActivities.Copy.openSettings).foregroundStyle(Palette.accent)
                    }
                    .rowFrame()
                }
                ForEach(kinds, id: \.self) { kind in
                    RowDivider()
                    TickRow(title: LiveActivities.Copy.name(kind), line: LiveActivities.Copy.line(kind, mac: mac, device: device, stays: keepInBackground), ticked: !choice.unticked.contains(kind)) {
                        UserDefaults.standard.set(choice.unticked.contains(kind), forKey: LiveActivities.tickKey(kind))
                        liveTicks += 1
                        client.liveActivitiesChosen()
                    }
                }
            }
        }
        Footnote(text: liveActivitiesNote)
    }

    private var liveActivitiesNote: String {
        (liveActivities && !liveKeeper.allowed ? LiveActivities.Copy.blocked(device: device) + sentenceGap : "")
            + LiveActivities.Copy.footnote(on: liveActivities, device: device, kinds: StreamClient.liveActivityKinds)
    }

    /// High Frame Rate Away (#561, by mrkinglollipop): on Connection and Security, under Away from home, where this
    /// device's screen shows more than 60 fps. Off unless turned on; it changes what this device asks for alone. Under
    /// it what it asks for, then what it costs in data and steadiness (Noah, 2026-12-22), in the panel's warning footnote
    /// from the moment it is on.
    @ViewBuilder private var highFrameRateAwayRow: some View {
        Rows {
            one(.highFrameRateAway)
        }
        Footnote(text: StreamFrameRate.awayFootnote(device: device))
        Footnote(text: StreamFrameRate.awayWarning(bitrate: bitrateAway), warning: highFrameRateAway, top: 0)
    }

    /// The quality High Frame Rate Away's warning counts with, per 60 fps: away, the one this connection sets; at home,
    /// the Mac's quality away from home, else (a Mac with one quality for both) the one it runs; nil before the Mac says.
    private var bitrateAway: Int? {
        let shown = client.settings.displayed?.bitrate
        guard client.remoteRoute?.capsFrameRateByDefault != true else { return shown }
        return client.settings.host?.away?.awayBitrate ?? shown
    }

    @ViewBuilder private var smoothingRow: some View {
        // Picture Smoothing (issue #106, addhumal's #107; PictureSmoothing): how the picture is scaled to fit, this
        // device's own, never sent; Automatic (the system's layer, as always) unless chosen. Beside Picture in
        // Picture, the other row about the picture itself. The control shows what is stored (`stored`: anything
        // unknown is Automatic); a choice is stored and every window told (`store`).
        Rows {
            one(.smoothing)
        }
        Footnote(text: PictureSmoothing.footnote)
        if PictureSmoothing.stored(smoothingRaw).usesOwnRenderer, client.hdrPicture.isOn { Footnote(text: HDRWords.smoothing, top: 0) }
    }

    /// Even Motion (docs/frame-pacing-plan.md; Noah, 2026-12-22): this device's switch, where its screen is faster than 60 Hz.
    @ViewBuilder private var evenMotionRow: some View {
        Rows {
            one(.evenMotion)
        }
        Footnote(text: EvenMotion.footnote).accessibilityLabel(EvenMotion.footnoteSpoken)
    }

    @ViewBuilder private var largerPictureRow: some View {
        if offersLargerPicture {
            Rows {
                one(.largerPicture)
            }
            Footnote(text: Self.largerPictureFooter(brings: client.bringsToDesktop))
        }
    }

    /// Keyboard for Text Fields (issues #310 and #470, TextFieldKeyboard). Dimmed, with one line, for a Mac that does not
    /// say where taps land (`hostTextFocus` nil).
    @ViewBuilder private var textFieldsRow: some View {
        let offered = TextFocus.hostSays(client.hostTextFocus)
        Rows {
            one(.textFields)
        }
        if !offered { Footnote(text: TextFieldKeyboard.Copy.olderMac(mac: mac), warning: true) }
        Footnote(text: TextFieldKeyboard.Copy.footnote(mac: mac) + laptopKeyboardLine(folds ? laptopFlat ? LaptopFlat.Copy.textFields : LaptopKeyboard.Copy.textFields : LaptopKeyboard.Copy.textFieldsIPad), top: offered ? 6 : 0)
    }

    /// This device folds (an iPhone Duo); and whether it has Laptop Keyboard, which every iPad has too (LaptopScreen).
    private var folds: Bool { duoEnvironment.hinge != .unknown }
    private var offersLaptopKeyboard: Bool { LaptopScreen.offered(foldable: folds, iPad: !DuoLayout.phoneArrangement, onAMac: Self.onAMac) }

    /// What a switch that brings iOS's keyboard up says more on an iPhone Duo and an iPad while Laptop Keyboard is on, which is
    /// the keyboard of the laptop layout (LaptopKeyboard.Situation.takesPlace). The switch itself stays as it is set.
    private func laptopKeyboardLine(_ line: String) -> String {
        laptopKeyboard && offersLaptopKeyboard ? sentenceGap + line : ""
    }

    /// Autocorrect and Suggestions (SystemSuggestions). A Mac that does not say the kind of place has it all the same, with a
    /// line that says what that means.
    @ViewBuilder private var suggestionsRow: some View {
        let knows = TextFocus.hostSaysPlaces(client.hostTextFocus)
        Rows {
            one(.suggestions)
        }
        if !knows { Footnote(text: SystemSuggestions.Copy.olderMac(mac: mac), warning: true) }
        Footnote(text: SystemSuggestions.Copy.footnote(mac: mac, device: device), top: knows ? 6 : 0)
    }

    /// Hide Thumbnails While Typing (PhoneKeyboardLift): the thumbnails' row of an iPhone held upright while the keyboard
    /// is up. On every iPhone, the iPhone Duo too (its cover), never on an iPad.
    @ViewBuilder private var hideThumbnailsRow: some View {
        if PhoneKeyboardLift.offered(phoneArrangement: DuoLayout.phoneArrangement) {
            Rows {
                one(.hideThumbnails)
            }
            Footnote(text: PhoneKeyboardLift.Copy.footnote)
        }
    }

    /// The clipboard (docs/clipboard-plan.md): only while the Mac says it shares it.
    @ViewBuilder private var clipboardRows: some View {
        if ClipboardPolicy.hostTakes(client.hostClipboard) {
            Rows {
                one(.clipboard)
                if clipboardOn {
                    RowDivider()
                    // Paste right away (2026-10-29): with it on, a Paste's receipt presses ⌘V on the Mac.
                    one(.pasteRightAway)
                    // Include Images (generation 2): only while the Mac says it takes images.
                    if ClipboardPolicy.hostTakesImages(client.hostClipboard) {
                        RowDivider()
                        one(.clipboardImages)
                    }
                    RowDivider()
                    one(.paste)
                }
            }
            if clipboardOn, let note = client.clipboardNote {
                Footnote(text: note.text, warning: note.warning, top: 6)
                    .padding(.bottom, -6)
                    .accessibilityHidden(true)      // announced as it came
            }
            Footnote(text: clipboardFootnote)
        }
    }

    private var clipboardFootnote: String {
        client.macUnproven && clipboardOn ? ClipboardPolicy.Copy.unpairedFootnote(mac: mac, device: device)
            : ClipboardPolicy.Copy.footnote(on: clipboardOn, rightAway: pasteRightAway,
                                            images: ClipboardPolicy.hostTakesImages(client.hostClipboard) ? clipboardImages : nil,
                                            mac: mac, device: device)
    }

    @ViewBuilder private var unlockRow: some View {
        // Unlocking this Mac with Face ID or Touch ID (docs/unlock-biometric-plan.md): for a saved Mac,
        // on a session the Mac says is paired.
        if client.session?.macID != nil, client.settings.host?.sessionPaired == true {
            let availability = UnlockPasswordStore.availability()
            Rows {
                one(.unlock)
            }
            if let why = UnlockPolicy.Copy.unavailable(availability, device: device) {
                Footnote(text: why)
            } else {
                Footnote(text: UnlockPolicy.Copy.footnote(mac: mac, method: availability.method ?? .faceID, device: device))
                if UnlockPolicy.saysTurnOn(unlockTyping: client.hostUnlockTyping, screenLocked: client.lockWhy == .screenLocked) {
                    Footnote(text: UnlockPolicy.Copy.turnOnMac(mac: mac), top: 0)
                }
            }
        }
    }

    @ViewBuilder private var touchModeRow: some View {
        // Touch Mode (issue #178, TouchMode): Direct Touch or the whole picture as the Mac's trackpad, this device's
        // own, never sent; the first of the rows about touch, on an iPhone and an iPad (never on a Mac, which has no
        // touch screen: TouchMode.offered). The control shows what the stream screens do with what is stored
        // (TouchMode.stored: anything but "trackpad" is Direct Touch), so a stray value never leaves it with no
        // segment chosen.
        if TouchMode.offered(isiOSAppOnMac: Self.onAMac) {
            Rows {
                one(.touchMode)
            }
            Footnote(text: TouchMode.footnote(mac: mac, device: device, native: TouchMode.offersNative(client.hostNativeTouch), trackpadZooms: trackpadZoomsNow))
            if TouchMode.offersNative(client.hostNativeTouch) { Footnote(text: TouchMode.whenTouchesStop, top: 0) }
        }
    }

    @ViewBuilder private var trackpadSpeedRow: some View {
        // Trackpad Speed (issues #86 and #428, TrackpadSpeed; PR #172): how far the pointer moves for a stroke on the
        // trackpad below the picture and on the picture in Trackpad mode, this device's own, never sent; a slider with its
        // number (TrackpadSpeedRow), 1.0×, the default, the movement before the setting. On every device, since the
        // trackpad below the picture shows wherever a portrait layout does; after Touch Mode, the row that makes the
        // picture a trackpad.
        Rows {
            one(.trackpadSpeed)
        }
        Footnote(text: TrackpadSpeed.footnote(device: device, isiOSAppOnMac: Self.onAMac))
    }

    @ViewBuilder private var holdThenDragRow: some View {
        // Hold, Then Drag (issue #178, PR #292; TouchHold): on unless turned off (Noah, 2026-11-20), this device's
        // own, never sent: Direct Touch's, under Touch Mode, and dimmed in Trackpad mode, its footnote saying why
        // (the pad over the picture takes the fingers, with its own touch and hold, then drag:
        // TouchMode.directTouchRowsAct).
        Rows {
            one(.holdThenDrag)
        }
        Footnote(text: TouchHold.footnote + (TouchMode.holdThenDragNote(touchMode, mac: mac).map { sentenceGap + $0 } ?? ""))
    }

    @ViewBuilder private var reverseScrollingRow: some View {
        Rows {
            one(.reverseScrolling)
        }
        Footnote(text: Self.reverseScrollFooter(device: device))
    }

    @ViewBuilder private var followPointerRow: some View {
        // Follow the Pointer (PR #327, issue #311; StreamZoom.FollowPointer): off unless turned on, on every
        // device (the on-screen trackpad shows wherever a portrait layout does: a phone or the iPhone Duo
        // upright, an iPad's narrow window). Beside Reverse Scrolling, the other row about the trackpad and
        // the picture. Dimmed in Trackpad mode, which zooms nothing without Zoom from the Trackpad
        // (TouchMode.followPointerActs).
        Rows {
            one(.followPointer)
        }
        Footnote(text: StreamZoom.FollowPointer.footnote + (TouchMode.followPointerNote(touchMode, trackpadZooms: trackpadZoomsNow).map { sentenceGap + $0 } ?? ""))
    }

    @ViewBuilder private var thumbnailHoldRow: some View {
        // How long a thumbnail is held before its window's lights show and it can be dragged (issue #113;
        // Noah, 2026-10-29).
        Rows {
            one(.thumbnailHold)
        }
        Footnote(text: ThumbnailHold.footnote)
    }

    @ViewBuilder private var gesturesRows: some View {
        Rows {
            one(.gestures)
            if gesturesOn, macTakesGestures {
                ForEach(Self.gestureRows, id: \.gesture) { row in
                    RowDivider()
                    GestureRow(symbol: row.symbol, gesture: row.gesture, action: row.action, does: row.does) {
                        _ = client.sendGesture($0, fingers: 3)
                    }
                }
            }
        }
        Footnote(text: gesturesFooter)
    }

    @ViewBuilder private var pinchRows: some View {
        // Pinch (PinchRouting; issue #260, PR #261 and its review of 2026-11-18): Zoom Picture or Zoom on ‹Mac›, this
        // device's own, never sent, and Rotate on ‹Mac› under it while Zoom on ‹Mac› is. For every Mac: one that cannot
        // take the pinch shows Zoom Picture, dimmed, whatever is stored (the picture zooms there), and says to update
        // Sill on it. Here, after the gestures and before the Keys group (set-070-b: the whole-screen pane, #393, has
        // no Touch and Zoom group, so the touch rows stay together under This ‹device›).
        Rows {
            one(.pinch)
            if PinchRouting.rotateRowShown(zoomOnMac: pinchZoomsMac, macTakesPinch: macTakesPinch) {
                RowDivider()
                one(.rotate)
            }
            // Zoom from the Trackpad (#508) in Rotate's place while the picture is what a pinch zooms.
            if trackpadRowShown {
                RowDivider()
                one(.trackpadZooms)
            }
        }
        Footnote(text: PinchRouting.footnote(mac: mac, device: device, macTakesPinch: macTakesPinch)
                 + sentenceGap + (trackpadRowShown ? PinchRouting.trackpadFootnote : PinchRouting.rotateFootnote))
    }

    /// Game Controller, Touch Controller and Combine Controllers (GamepadPolicy), each with its footnote, then the controllers
    /// there are.
    @ViewBuilder private var gameController: some View {
        Rows {
            one(.gameController)
        }
        GameControllerNote(client: client, on: gameControllerOn, device: device, mac: mac)
        // Touch Controller: sticks and buttons in place of the trackpad, and over the picture on its side, its own switch (one
        // arrangement since Noah picked A, so no Layout row). Off gives the touches back at once.
        Rows {
            one(.touchController)
        }
        // Why no game has it yet, while it is on, then what it does.
        TouchControllerNote(client: client, on: touchControllerOn, trackpad: controllerTrackpad, mac: mac)
        // Its trackpad, while it is on: without it there is nothing for the switch to act on.
        if touchControllerOn {
            Rows {
                one(.controllerTrackpad)
            }
            Footnote(text: GamepadPolicy.touchTrackpadFootnote)
        }
        // Combine Controllers: all of them one player on the Mac, for a game that takes one.
        Rows {
            one(.combineControllers)
        }
        Footnote(text: GamepadPolicy.combineFootnote(device: device, mac: mac))
        ConnectedControllers(client: client, readings: client.padReadings, pads: gameControllerOn, touch: touchControllerOn,
                             combined: combineControllersOn)
    }

    /// Key Row, first on Bar and Keys (KeyRowEditor; Noah, 2026-12-27): which keys, in which order, how wide, which are pinned.
    @ViewBuilder private var keyRowRow: some View {
        Rows { one(.keyRow) }
            .padding(.bottom, 12)
    }

    /// Keys, the switches of this device's key row: on an iPhone, Arrow Keys (#287, PhoneKeyRow), off unless turned on, with
    /// what it does under it (PhoneKeyRow.Copy), nothing of it on an iPad, whose key row has the arrows; on every
    /// device, Function Keys (#297, `functionKeyRows`), off unless turned on, Sound Key (SoundKey), on unless turned off, and
    /// Hold to Lock Modifiers (#268, ModifierLock), off unless turned on. For every Mac: the row is this device's own, and the
    /// Mac sees only the keys it sends.
    @ViewBuilder private var rowKeys: some View {
        keysHeading
        if PhoneKeyRow.offered(phoneArrangement: DuoLayout.phoneArrangement) {
            Rows {
                one(.arrowKeys)
            }
            Footnote(text: PhoneKeyRow.Copy.footnote)
        }
        functionKeyRows
        // Sound Key (SoundKey), on every device and for every Mac: one without sound has no key, whatever this says.
        Rows {
            one(.soundKey)
        }
        Footnote(text: SoundKey.Copy.footnote(device: device))
        Rows {
            one(.holdToLock)
        }
        Footnote(text: ModifierLock.Copy.footnote)
    }

    /// "Keys", over the key row's switches on Bar and Keys and over Laptop Keyboard's on Keyboard and Dictation.
    private var keysHeading: some View {
        Text(ModifierLock.Copy.group)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    /// Laptop Keyboard's own section on Keyboard and Dictation: it is the keyboard's, not the bar's (the brief of 2026-12-27), and
    /// Controls in the Crease, Swipe to Type and Word Suggestions hang on it.
    @ViewBuilder private var laptopKeys: some View {
        // Laptop Keyboard (issue #403, LaptopKeyboard): an iPhone Duo's, folded or flat, and an iPad's, held upright (LaptopScreen).
        if offersLaptopKeyboard {
            keysHeading
            Rows {
                one(.laptopKeyboard)
                // Use When Open Flat (LaptopFlat), the Duo's alone, and the strip of controls over it (CreaseStrip): there only with it.
                if laptopKeyboard {
                    if folds {
                        RowDivider()
                        one(.laptopFlat)
                    }
                    RowDivider()
                    one(.creaseStrip)
                }
            }
            Footnote(text: folds ? LaptopKeyboard.Copy.footnote : LaptopKeyboard.Copy.footnoteIPad)
            if laptopKeyboard {
                if folds { Footnote(text: LaptopFlat.Copy.footnote) }
                Footnote(text: folds ? CreaseStrip.Copy.footnote : CreaseStrip.Copy.footnoteIPad)
                // Swipe to Type (SwipeToType), a trial: there only with it too.
                Rows { one(.swipeToType) }.padding(.top, 10)
                SwipeToTypeNotes(offered: TextFocus.hostSays(client.hostTextFocus), mac: mac)
                // Word Suggestions (TapSuggestions), which goes with it until it is touched.
                Rows { one(.wordSuggestions) }.padding(.top, 10)
                TapSuggestionsNotes()
            }
        }
    }

    /// The rest of the keyboard: Keyboard When Apps Opens, and Dictated Line Breaks (#437, PR #440, SoftNewlines), off unless
    /// turned on, with what it does under it (SoftNewlines.Copy); on a Mac running the iPad app, Send ⌘ Shortcuts to ‹Mac› (#129,
    /// MacKeyCommands), on unless turned off, which is about a hardware keyboard's ⌘ shortcuts there.
    @ViewBuilder private var keys: some View {
        // Keyboard When Apps Opens (AppsKeyboard), on every device.
        Rows {
            one(.appsKeyboard)
        }
        Footnote(text: AppsKeyboard.Copy.footnote + laptopKeyboardLine(folds ? laptopFlat ? LaptopFlat.Copy.apps : LaptopKeyboard.Copy.apps : LaptopKeyboard.Copy.appsIPad))
        Rows {
            one(.dictatedLineBreaks)
        }
        Footnote(text: SoftNewlines.Copy.footnote)
        #if DEBUG
        // DEBUG ONLY (DictationRecord): while Dictated Line Breaks is on, the shape of what the keyboard and
        // dictation sent, never the words, copied to paste into a mail.
        if dictatedLineBreaks {
            Rows {
                Button(action: copyDictationRecord) {
                    Text(DictationRecord.Copy.button)
                        .foregroundStyle(Palette.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .rowFrame()
            }
            Footnote(text: DictationRecord.Copy.footnote(DictationRecord.entries.count))
        }
        #endif
        // Send ⌘ Shortcuts to ‹Mac› (#129, PR #263; MacKeyCommands): on a Mac running the iPad app alone, on
        // unless turned off; the input view reads it at each ask for its key commands.
        if MacKeyCommands.offered(isiOSAppOnMac: Self.onAMac) {
            Rows {
                one(.macKeyCommands)
            }
            Footnote(text: MacKeyCommands.Copy.footnote(mac: mac))
        }
        // Use Option as ⌘ and Caps Lock (HardwareKeyMap, issues #549 and #482): while a hardware keyboard is attached.
        HardwareKeyRows(mac: mac, device: device, onAMac: Self.onAMac, macSwitches: client.hostCapsLockSwitches) { AnyView(one($0)) }
    }

    /// The key row on screen: a phone's, or the halves' (an iPad's, and the iPhone Duo's inner screen).
    private var keyRowSlot: KeyRowLayout.Slot {
        guard DuoLayout.phoneArrangement else { return .halves }
        return duoEnvironment.hinge == .unknown || duoEnvironment.hinge == .closed ? .phone : .halves
    }

    /// A switch that adds keys to the row: `kept` for the row as Sill draws it, and in one a person made (KeyRowStore) whether it
    /// has those keys, put in and taken out there.
    private func rowSwitch(_ kept: Binding<Bool>, _ keys: [String], slots: [KeyRowLayout.Slot] = KeyRowLayout.Slot.allCases) -> Binding<Bool> {
        let slot = slots.contains(keyRowSlot) ? keyRowSlot : slots[0]
        return Binding(get: { keyRows.has(keys, in: slot) ?? kept.wrappedValue }, set: { on in
            kept.wrappedValue = on
            keyRows.turn(keys, on: on, in: slots)
        })
    }

    /// Function Keys (#297, FunctionKeys.swift), on every device, off unless turned on, and while it is on and the Mac takes
    /// what the icons show, Standard Function Keys. The words say what a tap does with this Mac: a locked one, whose list
    /// offers nothing, is not taken for an older one.
    @ViewBuilder private var functionKeyRows: some View {
        Rows {
            one(.functionKeys)
            if rowHasFunctionKeys, macTakesSpecialKeys {
                RowDivider()
                one(.standardFunctionKeys)
            }
        }
        Footnote(text: functionKeysNote)
    }

    /// Whether the row has function keys, for the words and the switch under Function Keys: in a row of one's own, any of them.
    private var rowHasFunctionKeys: Bool {
        keyRows.layouts[keyRowSlot].map { $0.all.contains { KeyRowKeys.functionKeys.contains($0.key) } } ?? functionKeys
    }
    private var macTakesSpecialKeys: Bool { SpecialKey.macTakes(client.hostSpecialKeys) || client.lockWhy != nil }
    private var functionKeysNote: String {
        FunctionKey.Copy.footnote(on: rowHasFunctionKeys, macTakes: macTakesSpecialKeys, standard: standardFunctionKeys, mac: mac)
    }

    /// The Mac's window list said it takes a two-finger pinch and turn (`WindowList.pinch`).
    private var macTakesPinch: Bool { PinchRouting.macTakes(client.hostPinch) }

    /// The Files rows (docs/files-plan.md §9): Send Files to ‹Mac›… (the system's Files picker) and Send Photos
    /// to ‹Mac›… (its Photos picker), shown while the Mac says `files` (or is older: what to update), enabled only
    /// while this session may send (FilePolicy.deviceOffers: paired, the Mac's switch on, nothing of this device's
    /// on its way), with Stop Sending while a transfer runs, its line under them, and the footnote: where the
    /// files go, or why the rows are disabled. Hidden on a locked Mac (the header says why) and the CLI.
    @ViewBuilder private var filesRows: some View {
        let offering = client.filesOffering
        let rows = DeviceFilesCopy.rows(offering)
        if rows.shown {
            Rows {
                one(.sendFiles)
                RowDivider()
                one(.sendPhotos)
                if OutgoingFiles.holdsMoves(client.fileOut) {
                    RowDivider()
                    filesButton(DeviceFilesCopy.stopSending, systemImage: "xmark.circle", enabled: true) { client.cancelFiles() }
                }
            }
            if let out = client.fileOut {
                Footnote(text: DeviceFilesCopy.panelLine(out, mac: mac, device: device), warning: DeviceFilesCopy.warns(out), top: 6)
                    .padding(.bottom, -6)
                    .accessibilityHidden(true)      // announced as it starts and ends
            }
            if let note = DeviceFilesCopy.footnote(offering, mac: mac, device: device) {
                Footnote(text: note)
            }
        }
    }

    /// Files from the Mac (docs/files-plan.md §9): Get Files from ‹Mac›… (the Mac's Open panel, in the picture, so Settings
    /// closes) and the two receiving switches, shown only where the Mac gives files (FilePolicy.deviceGets), enabled while this
    /// session may ask; the transfer's line while one runs, and the footnote. They move into settings-pane's
    /// whole-screen pane (#393) with the rest of This ‹device›.
    @ViewBuilder private var receiveRows: some View {
        let getting = client.filesGetting
        if getting != .hidden {
            Rows {
                // Settings closes: the Mac's Open panel comes up in the picture under it.
                one(.getFiles)
                RowDivider()
                one(.askBeforeReceiving)
                RowDivider()
                one(.savePhotos)
            }
            if let i = client.fileIn, DeviceFilesCopy.incomingEndShown(i) {
                Footnote(text: DeviceFilesCopy.incomingTitle(i, mac: mac, device: device) + (DeviceFilesCopy.incomingDetail(i).map { " · " + $0 } ?? ""),
                         warning: DeviceFilesCopy.incomingWarns(i), top: 6)
                    .padding(.bottom, -6)
                    .accessibilityHidden(true)      // announced as it starts and ends
            }
            if photosDenied {
                Footnote(text: DeviceFilesCopy.photosLine(.denied), warning: true, top: 6)
                    .padding(.bottom, -6)
            }
            Footnote(text: DeviceFilesCopy.receiveFootnote(askBefore: askBeforeReceiving, photos: photosAutoSave, mac: mac, device: device))
        }
    }

    /// The Sill Folder (docs/files-sync-plan.md): Sync the Sill Folder, off unless turned on, and its line (what the Mac
    /// says, where the folder is, the last round); under it while it is on, Show Sync Notices (§12), and under that Include
    /// This iPhone’s Changes. Shown wherever the Mac says anything of it, or is older (what to update).
    @ViewBuilder private var syncRows: some View {
        if let state = client.syncState {
            Rows {
                one(.syncFolder)
                if syncFolder { syncNoticeRows }
            }
            Footnote(text: SyncCopy.deviceLine(state, mac: mac),
                     warning: state == .unreadable || { if case .refused = state { return true }; return false }())
            if syncFolder {
                Footnote(text: SyncNotices.footnote(on: syncNotices, own: syncOwnNotices, mac: mac, device: device))
            }
        }
    }

    @ViewBuilder private var syncNoticeRows: some View {
        RowDivider()
        one(.syncNotices)
        if syncNotices {
            RowDivider()
            one(.syncOwnNotices)
        }
    }

    private func filesButton(_ title: String, systemImage: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Every symbol in a box as wide as the widest of them, Send Photos', at every text size, so that the words
            // of these rows begin on one line.
            Label {
                RowName(title)
            } icon: {
                ZStack(alignment: .centerFirstTextBaseline) {
                    Image(systemName: "photo.on.rectangle").hidden()
                    Image(systemName: systemImage)
                }
            }
                .foregroundStyle(enabled ? Palette.accent : Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .rowFrame()
    }

    /// Share Camera (docs/camera-plan.md §10, §11; a beta): shown while the Mac's list says `camera` (disabled at its
    /// 0, with the Mac's words), "Update Sill" for a Sill.app from before it, nothing for the CLI or a locked Mac
    /// (CameraPolicy.row); Camera: Front | Back under the switch while it is on; the footnote from kind 16's word, this
    /// device's pause and the switch (CameraPolicy.Copy.footnote), and Open Settings when iOS refuses the camera.
    /// Share Camera's Camera: Front | Back, a getter of its own so cameraRows' type stays shallow (the Settings
    /// panel's getters on iOS 27.3: docs/steps/2026-12-20-build-b.md).
    private var cameraPositionRow: some View {
        HStack(spacing: 12) {
            RowName(CameraPolicy.Copy.position).foregroundStyle(Palette.text)
            Spacer(minLength: 8)
            Picker(CameraPolicy.Copy.position, selection: $cameraPosition) {
                Text(CameraPolicy.Copy.front).tag(CameraCodec.positionFront)
                Text(CameraPolicy.Copy.back).tag(CameraCodec.positionBack)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        .rowFrame()
        .onChange(of: cameraPosition) { _, _ in
            client.noteAction()
            client.cameraPositionChanged()
        }
    }

    /// Mirror Camera (Noah, 2026-12-23), under Camera: Front | Back while Share Camera is on, a getter of its own as that is.
    private var cameraMirrorRow: some View {
        Toggle(isOn: $cameraMirrored) {
            RowName(CameraPolicy.Copy.mirror).foregroundStyle(Palette.text)
        }
        .rowFrame()
        .onChange(of: cameraMirrored) { _, _ in
            client.noteAction()
            client.cameraMirrorChanged()
        }
    }

    private var cameraRow: CameraPolicy.Row {
        CameraPolicy.row(hostCamera: client.hostCamera, hostVersion: client.hostVersion, locked: client.macLocked)
    }
    /// On, and on for this window's Mac (SharedWith); `shareCamera` read so the row follows the switch from anywhere.
    private var cameraShared: Bool { shareCamera && client.sharesCamera }
    private var cameraRowsUnder: Bool { cameraShared && cameraRow == .enabled }
    private var cameraNote: String {
        CameraPolicy.Copy.footnote(row: cameraRow, switchOn: cameraShared, state: client.cameraState, pause: client.cameraLook.pause,
                                   mac: mac, device: device)
    }

    @ViewBuilder private var cameraRows: some View {
        let row = cameraRow, sharing = cameraShared
        if row != .hidden {
            Rows {
                one(.camera)
                if cameraRowsUnder {
                    RowDivider()
                    one(.cameraPosition)
                    RowDivider()
                    one(.cameraMirror)
                }
            }
            Footnote(text: cameraNote)
            if sharing, CameraPolicy.Copy.showsOpenSettings(pause: client.cameraLook.pause) {
                Button(CameraPolicy.Copy.openSettings) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .frame(minHeight: 44)
                .padding(.horizontal, 14)
                .padding(.top, -6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if cameraRowsUnder {
                Footnote(text: CameraPolicy.Copy.mirrorFootnote(mac: mac))
            }
        }
    }

    /// Under Send Audio's switch and the Mute row below it (docs/audio-plan.md §7.7): on, that every
    /// device hears it and that Mute silences this one alone; off, what turning it on does, and Mute
    /// the same; either way, that this device is muted while it is; for a Mac without sound (nil), what
    /// to update (no Mute row then). Each starts with "Beta.".
    static func sendAudioFooter(_ send: Bool?, muted: Bool, mac: String, device: String) -> String {
        let mute = sentenceGap + String(localized: "Mute silences just this \(device). Everything else keeps playing.")
            + (muted ? sentenceGap + String(localized: "This \(device) is muted.") : "")
        switch send {
        case true?:
            return String(localized: "Beta. Every connected device hears what streams, and \(mac) keeps playing it too.") + mute
        case false?:
            return String(localized: "Beta. Turn this on to hear what streams on every connected device; \(mac) keeps playing it too.") + mute
        case nil:
            return String(localized: "Beta. Update Sill on \(mac) to hear its sound on this \(device).")
        }
    }

    /// Under Reverse Scrolling's switch: what it turns around, a finger's drag over the picture and two
    /// fingers on the on-screen trackpad, their coast too (`ScrollDirection`); and, on an iPad, that a
    /// trackpad or mouse connected to it keeps the direction iPadOS's own Natural Scrolling gives it
    /// (with the trackpad's and the mouse's settings, under Settings › General), which the switch
    /// leaves alone.
    static func reverseScrollFooter(device: String) -> String {
        String(localized: "Turns a finger’s drag and the trackpad’s two-finger scroll around.")
            + (device == "iPad" ? sentenceGap + String(localized: "A trackpad or mouse connected to the iPad follows its own Natural Scrolling setting.") : "")
    }

    /// The Mac's window list said it takes the gestures (`WindowList.gestures`).
    private var macTakesGestures: Bool { (client.hostGestures ?? 0) >= TrackpadGesture.generation }

    /// Under Larger Picture's switch: that it is a window's picture (the Desktop, which Aa never
    /// resizes, keeps the thumbnails: `PhonePortraitLayout.largerPicture(switchOn:streaming:)`), what
    /// it gives up, where windows come from instead, that the Mac fits a window to the taller picture
    /// once Aa sets its text size (or on the virtual display), and that a change applies as the panel
    /// closes (StreamScreen's `largerPictureHeld`). With Bring Windows to the Desktop on (`brings`) every pick comes to
    /// the Desktop, so no window streams by itself and the switch does nothing: it says so.
    static func largerPictureFooter(brings: Bool) -> String {
        String(localized: "Held upright, a window’s picture takes the place of the window thumbnails and reaches down to where the keyboard comes up. The Desktop keeps the thumbnails.")
            + sentenceGap + (brings ? String(localized: "\(DesktopPick.row) is on, so windows come to the Desktop and this changes nothing.")
                      : String(localized: "Switch windows with Apps: tap an open app again for its next window. To fill the taller picture with a window, set its text size with Aa. A change applies when you close Settings."))
    }

    /// This iPad's switches for the Apple Pencil, under the gestures' footnote and in the same group (an
    /// iPhone has no Pencil, so none there; they move into the whole-screen Settings pane with the rest
    /// of This iPad). Pencil Pressure and Tilt off, a Pencil is the mouse, as on a Mac that does not take
    /// a pen; on, with a Mac that takes one, the three under it show, each with its words
    /// (PencilSettings). None reaches the Mac, and a stroke under way keeps the way it began (PenStrokes).
    @ViewBuilder private var pencil: some View {
        if device == "iPad" {
            Rows {
                one(.pencil)
            }
            Footnote(text: PencilSettings.pressureFootnote(on: pencilOn, hostPencil: client.hostPencil, mac: mac))
            if PencilSettings(pressure: pencilOn).showsRowsUnder(hostPencil: client.hostPencil) {
                pencilRow(.pencilIgnoresFingers, PencilSettings.ignoreFingersFootnote)
                pencilRow(.pencilSmoothing, PencilSettings.smoothingFootnote)
                pencilRow(.pencilOutline, PencilSettings.brushOutlineFootnote)
            }
        }
    }

    /// One of the switches under Pencil Pressure and Tilt, with its words.
    @ViewBuilder private func pencilRow(_ setting: SettingsMenus.Setting, _ words: String) -> some View {
        Rows { one(setting) }
        Footnote(text: words)
    }

    private func pencilSwitch(_ title: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            RowName(title).foregroundStyle(Palette.text)
        }
        .rowFrame()
    }

    /// What each gesture does on the Mac, and what the row does as an accessibility action: its one
    /// gesture, or, for the Spaces, one action each way (natural direction: a swipe left brings the
    /// Space on the right). The pinch opens Launchpad on macOS 14 and 15, from the same key.
    private static var gestureRows: [(symbol: String, gesture: String, action: String, does: [GestureRow.Action])] { [
        ("arrow.up", String(localized: "Swipe Up"), String(localized: "Mission Control"), [GestureRow.Action(name: String(localized: "Mission Control"), gesture: .swipeUp)]),
        ("arrow.down", String(localized: "Swipe Down"), String(localized: "App Exposé"), [GestureRow.Action(name: String(localized: "App Exposé"), gesture: .swipeDown)]),
        ("arrow.left.and.right", String(localized: "Swipe Left or Right"), String(localized: "Spaces"), [GestureRow.Action(name: String(localized: "Space on the Right"), gesture: .swipeLeft),
                                                                   GestureRow.Action(name: String(localized: "Space on the Left"), gesture: .swipeRight)]),
        ("arrow.down.right.and.arrow.up.left", String(localized: "Pinch"), String(localized: "Apps"), [GestureRow.Action(name: String(localized: "Apps"), gesture: .pinch)]),
        ("arrow.up.left.and.arrow.down.right", String(localized: "Spread"), String(localized: "Show Desktop"), [GestureRow.Action(name: String(localized: "Show Desktop"), gesture: .spread)]),
    ] }

    /// Under the switch: where the gestures go and what they do, or why nothing happens.
    private var gesturesFooter: String {
        guard gesturesOn else { return String(localized: "Three-finger strokes do nothing while this is off.") }
        guard macTakesGestures else { return String(localized: "Update Sill on \(mac) to use these.") }
        // VoiceOver keeps three-finger swipes and taps for itself, and no touch of them reaches Sill.
        var text = voiceOver ? String(localized: "VoiceOver keeps three-finger gestures for itself, so the rows above do them on \(mac) instead.")
            : String(localized: "Three fingers on the trackpad or over the stream.")
        text += sentenceGap + String(localized: "While a window streams, a gesture shows the Desktop first, and the opposite gesture closes what one opened. \(mac) does these with its own keyboard shortcuts: one turned off in its Keyboard settings does nothing.")
        if device == "iPad" { text += sentenceGap + String(localized: "Four-finger swipes and a Magic Keyboard trackpad’s gestures stay with iPadOS.") }
        return text
    }

    /// "Away from home, Sill reaches Mac mini through Tailscale (mac-mini.tail1234.ts.net).": the first
    /// VPN or internet address the Mac gave; otherwise "… through your VPN or the internet.". Whole
    /// sentences, one per way, so each can be translated.
    static func reach(_ info: MacInfo, mac: String) -> String {
        guard let a = info.addresses.first(where: { $0.kind == MacAddress.vpn || $0.kind == MacAddress.internet }) else {
            return String(localized: "Away from home, Sill reaches \(mac) through your VPN or the internet.")
        }
        if a.kind == MacAddress.internet { return String(localized: "Away from home, Sill reaches \(mac) over the internet (\(a.host)).") }
        if a.via.isEmpty || a.via.hasPrefix("VPN (") { return String(localized: "Away from home, Sill reaches \(mac) through your VPN (\(a.host)).") }
        return String(localized: "Away from home, Sill reaches \(mac) through \(a.via) (\(a.host)).")
    }

    // MARK: Copy

    /// Under the Mac's name: what actually runs, which confirms a change took effect and shows
    /// what the software encoder caps, then how this device's connection reaches the Mac
    /// ("… · 15 Mbps · Wi-Fi"; StreamClient.route), when its path says (never on a remote session:
    /// its route line says how instead). Whether it runs on the virtual display is a line of its
    /// own (see `header`). A no-break space before each "·" keeps it with the value before it, so a
    /// wrap at larger text never starts a line with one.
    static func readout(_ stream: RunningStream?, route: DiscoveryPolicy.Method? = nil) -> String {
        let values = stream.map { ["\($0.width)×\($0.height)", "\($0.fps)\u{00A0}fps", "\($0.mbps)\u{00A0}Mbps"] } ?? [String(localized: "Not streaming")]
        return (values + [route?.word].compactMap { $0 }).joined(separator: "\u{00A0}· ")
    }

    /// "48 ms", the last second's median round trip; "–" for a second without a pong.
    static func rttText(_ stats: StreamClient.LinkStats?) -> String {
        stats?.rtt.map { "\($0.median)\u{00A0}ms" } ?? "–"
    }

    /// The readout as VoiceOver says it, ending in how this device reaches the Mac: its link, or
    /// from afar the remote route with the round trip, which wins (a remote session has no link
    /// word; see `header`).
    static func spokenReadout(_ stream: RunningStream?, route: DiscoveryPolicy.Method? = nil, remote: RemoteRoute? = nil,
                              rttMs: Int? = nil) -> String {
        var link = route.map { spoken($0) } ?? ""
        if let remote {
            link = rttMs.map { String(localized: ", connected \(remote.phrase), \($0) millisecond round trip") }
                ?? String(localized: ", connected \(remote.phrase)")
        }
        guard let s = stream else { return String(localized: "Not streaming") + link }
        return (s.onVirtualDisplay
                ? String(localized: "Streaming \(String(s.width)) by \(String(s.height)), \(s.fps) frames per second, \(s.mbps) megabits per second, on the virtual display")
                : String(localized: "Streaming \(String(s.width)) by \(String(s.height)), \(s.fps) frames per second, \(s.mbps) megabits per second"))
            + link
    }

    /// The route as VoiceOver says it: a sentence's end rather than the bare word, with its leading
    /// comma (", connected by cable").
    private static func spoken(_ route: DiscoveryPolicy.Method) -> String {
        switch route {
        case .wired: return String(localized: "connected by cable")
        case .ethernet: return String(localized: "connected over Ethernet")   // never this device's own link's word (DiscoveryPolicy.Method)
        case .wifi: return String(localized: "connected over Wi-Fi")
        case .direct: return String(localized: "connected directly")
        }
    }

    /// "iPhone" or "iPad", for copy about this device.
    /// "iPhone" or "iPad", by the idiom the layouts read (`DuoLayout.phoneArrangement`: the device's own, or
    /// DEBUG `-SillIdiom phone|pad`, so one simulator photographs the panel as either says it).
    private var device: String { DuoLayout.phoneArrangement ? "iPhone" : "iPad" }

    /// Why the Direct Wireless Connection switch is disabled, as its footnote says it, or nil while
    /// this device may change it: away from home (`remote`) the Mac refuses it from a remote
    /// connection, and on a session it says is not paired (`takes` false:
    /// `HostSettingsState.takesDirectWireless`) from any device it did not pair.
    static func directWirelessLock(remote: Bool, takes: Bool, mac: String) -> String? {
        if remote { return String(localized: "Change this on \(mac), or from a device near it.") }
        if !takes { return String(localized: "Change this on \(mac), or from a device paired with it.") }
        return nil
    }

    /// Under the Direct Wireless Connection row: what it does and costs, and, while the switch shows
    /// on and this device is connected over it, what turning it off does to this device: the Mac
    /// disconnects every device on peer-to-peer Wi-Fi once its listener has changed (1.5 s), and a
    /// device still connected directly shares no network the Mac is listed on (one that does moves
    /// to it by itself), so it cannot come back until it does. Once the switch shows off (turned
    /// off here or on the Mac, with this connection still up for that moment) the warning is moot.
    private func directFooter(on: Bool) -> String {
        var text = String(localized: "Lets devices reach \(mac) without a shared Wi\u{2011}Fi network, the way AirDrop does. While it’s on, \(mac)’s Wi\u{2011}Fi can be slower.")
        if on, client.connectedDirectly { text += sentenceGap + String(localized: "This \(device) is connected directly: turning this off disconnects it.") }
        return text
    }

    /// The preference is useful on screens that can show more than 60 fps, even while Low Power Mode is on. Even Motion is offered there too.
    private var offersHighFrameRateAway: Bool {
        _ = frameRateRevision
        return EvenMotion.offered(screen: StreamClient.screenMaximumFPS())
    }

    /// Under the stream rows, describe the device's request separately from the Mac's limit.
    private var streamFooter: String {
        String(localized: "Quality is per 60 fps; a 120 fps stream gets twice as much.") + sentenceGap + QualityPreset.fastLinkNote
            + (rateNote(under: 120).map { sentenceGap + $0 } ?? "")
    }

    /// What this device asks for where that is less than `fps`, and why; nil where it is not.
    private func rateNote(under fps: Int) -> String? {
        _ = frameRateRevision
        let wanted = StreamClient.wantedFPS(route: client.remoteRoute, highFrameRateAway: highFrameRateAway)
        guard wanted < fps else { return nil }
        if offersHighFrameRateAway, ProcessInfo.processInfo.isLowPowerModeEnabled {
            return String(localized: "Low Power Mode holds this \(device) to \(wanted) fps.")
        } else if offersHighFrameRateAway, client.remoteRoute?.capsFrameRateByDefault == true, !highFrameRateAway {
            return String(localized: "Away from home, this \(device) asks for \(wanted) fps, which halves the data your Mac sends; High Frame Rate Away, in Connection and Security, asks for more.")
        }
        return String(localized: "This \(device) shows up to \(wanted) fps.")
    }

    /// The one footnote of the looks that have one (SettingsLook.qualityNow).
    private func qualityNow(_ shown: StreamSettings) -> String {
        SettingsLook.qualityNow(fps: rateShown(shown), fastLink: shown.bitrate >= QualityPreset.ultra.rawValue,
                                fastLinkNote: QualityPreset.fastLinkNote, showsNote: rateNote(under: rateShown(shown)),
                                applies: appliesToEveryDevice)
    }
}

// MARK: - Rows

/// An inset group of rows on the drawer's control colour.
struct Rows<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(spacing: 0) { content }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
            .modifier(FoldMark(.row))
    }
}

/// One of the first screen's menus (SettingsMenus): its name, what its page holds here in a line under it in the
/// footnotes' size and colour, and a chevron, as the Sponsors and Contributors row has it. One button for VoiceOver,
/// read as its name and all its page holds, with a hint.
private struct MenuRow: View {
    let title: String
    /// Under the name (SettingsLook.lines): nothing, one text on as many lines as it takes, or, of several, the first that
    /// fits on one.
    let lines: [String]
    let action: () -> Void
    /// Measured afresh when the text size changes, as `AdaptiveRow` is.
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    RowName(title).foregroundStyle(Palette.text)
                    if let whole = lines.first {
                        words
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                            .accessibilityLabel(whole)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityHint(SettingsMenus.menuHint)
        .rowFrame()
    }

    @ViewBuilder private var words: some View {
        if lines.count > 1 {
            ViewThatFits(in: .horizontal) { ForEach(lines, id: \.self) { Text($0) } }.id(typeSize)
        } else {
            Text(lines.first ?? "")
        }
    }
}

/// "Beta" after a row's title, for a feature still being tried (Send Audio): small, muted, in a thin
/// capsule, and grows with the text. Hidden from VoiceOver: the row's label says "beta".
struct BetaTag: View {
    var body: some View {
        Text("Beta")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(Capsule().strokeBorder(Palette.muted.opacity(0.6), lineWidth: 1))
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// Swipe to Type's switch, under Laptop Keyboard while that is on: dimmed for a Mac that does not say where its cursor stands.
private struct SwipeToTypeRow: View {
    let offered: Bool
    let mac: String
    @AppStorage(SwipeToType.switchKey) private var on = SwipeToType.defaultOn

    var body: some View {
        Toggle(isOn: $on) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { words }.fixedSize()
                VStack(alignment: .leading, spacing: 3) { words }
            }
            .accessibilityElement(children: .combine)
        }
        .disabled(!offered)
        .accessibilityHint(offered ? "" : SwipeToType.Copy.olderMac(mac: mac))
        .rowFrame()
        // The words stay for Word Suggestions, where that was turned on by itself.
        .onChange(of: on) { _, now in
            SwipeWordBook.shared.want(TapSuggestions.on(stored: UserDefaults.standard.object(forKey: TapSuggestions.switchKey), swipe: now) || now)
        }
    }
    @ViewBuilder private var words: some View {
        RowName(SwipeToType.Copy.title).foregroundStyle(Palette.text)
        ExperimentalBadge(text: SwipeToType.Copy.badge)
    }
}

/// The lines under it: a Mac too old for it, what it does, and how the words are coming along.
private struct SwipeToTypeNotes: View {
    let offered: Bool
    let mac: String
    @AppStorage(SwipeToType.switchKey) private var on = SwipeToType.defaultOn
    @ObservedObject private var book = SwipeWordBook.shared

    var body: some View {
        if !offered { Footnote(text: SwipeToType.Copy.olderMac(mac: mac), warning: true) }
        Footnote(text: SwipeToType.Copy.footnote(iPad: !DuoLayout.phoneArrangement))
        if on, book.state == .gettingReady { Footnote(text: SwipeToType.Copy.gettingReady) }
        if on, case .usable(let percent) = book.state { Footnote(text: SwipeToType.Copy.usable(percent: percent)) }
        if on, book.state == .ready { Footnote(text: SwipeToType.Copy.ready) }
        if on, book.state == .noEnglish { Footnote(text: SwipeToType.Copy.noEnglish(iPad: !DuoLayout.phoneArrangement), warning: true) }
        #if DEBUG
        if on { Footnote(text: SwipeToType.Copy.recorded) }
        #endif
    }
}

/// Word Suggestions' switch, under Swipe to Type: as that one until it is touched, dimmed with it for a Mac that does not say where
/// its cursor stands (the line above says so).
private struct TapSuggestionsRow: View {
    let offered: Bool
    let mac: String
    @AppStorage(SwipeToType.switchKey) private var swipe = SwipeToType.defaultOn
    /// Watched, so that its change is seen; what it says is TapSuggestions.on's.
    @AppStorage(TapSuggestions.switchKey) private var stored: Bool?

    var body: some View {
        let _ = stored
        Toggle(isOn: Binding(get: { TapSuggestions.on(stored: UserDefaults.standard.object(forKey: TapSuggestions.switchKey), swipe: swipe) }, set: { now in
            stored = now
            SwipeWordBook.shared.want(now || swipe)
        })) {
            RowName(TapSuggestions.Copy.title).foregroundStyle(Palette.text)
        }
        .disabled(!offered)
        .accessibilityHint(offered ? "" : SwipeToType.Copy.olderMac(mac: mac))
        .rowFrame()
    }
}

/// The lines under it: what it does, and how the words fare only while Swipe to Type, whose lines say it, is off.
private struct TapSuggestionsNotes: View {
    @AppStorage(SwipeToType.switchKey) private var swipe = SwipeToType.defaultOn
    @AppStorage(TapSuggestions.switchKey) private var stored: Bool?
    @ObservedObject private var book = SwipeWordBook.shared

    var body: some View {
        let _ = stored
        let on = TapSuggestions.on(stored: UserDefaults.standard.object(forKey: TapSuggestions.switchKey), swipe: swipe)
        Footnote(text: TapSuggestions.Copy.footnote)
        if on, !swipe {
            if book.state == .gettingReady { Footnote(text: SwipeToType.Copy.gettingReady) }
            if case .usable(let percent) = book.state { Footnote(text: TapSuggestions.Copy.usable(percent: percent)) }
            if book.state == .ready { Footnote(text: SwipeToType.Copy.ready) }
            if book.state == .noEnglish { Footnote(text: TapSuggestions.Copy.noEnglish(iPad: !DuoLayout.phoneArrangement), warning: true) }
        }
    }
}

/// After "Touch Mode", the badge of the choice made: Recommended in green, Experimental in amber, none in Trackpad. It keeps the room
/// of the widest of its choices' badges, so the choices never move under the finger that picks one. A tap on it says why (BadgeCard),
/// wherever the row is.
private struct TouchModeBadge: View {
    let mode: TouchMode
    let choices: [TouchMode]
    let mac: String
    @State private var open = Self.openAtStart
    @AccessibilityFocusState private var heard: Bool
    var body: some View {
        Button { open = true } label: {
            ZStack(alignment: .leading) {
                ForEach(choices.filter { $0.badge != nil }, id: \.self) { choice in
                    Group {
                        if choice == .direct { RecommendedBadge(text: choice.badge ?? "") } else { ExperimentalBadge(text: choice.badge ?? "") }
                    }
                    .opacity(choice == mode ? 1 : 0)
                }
            }
            // A finger's room around it, which the row does not feel; the choices under it keep theirs.
            .padding(.vertical, 12)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -12)
        .padding(.horizontal, -4)
        .anchorPreference(key: BadgeWhy.Key.self, value: .bounds) { place in
            guard open, let why = mode.why(mac: mac) else { return nil }
            return BadgeWhy(title: why.title, lines: why.lines, badge: place) { open = false; heard = true }
        }
        .onChange(of: mode) { open = false }
        .allowsHitTesting(mode.badge != nil)
        // The control carries the row's title for VoiceOver, so the title beside this one is not heard.
        .accessibilityLabel([String(localized: "Touch Mode"), mode.badge].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(TouchMode.whyHint)
        .accessibilityFocused($heard)
        .accessibilityHidden(mode.badge == nil)
    }

    /// DEBUG `-SillBadgeWhy 1`: the card is open as the row comes, for a photo.
    private static var openAtStart: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "SillBadgeWhy")
        #else
        return false
        #endif
    }
}

/// What a tapped badge says and where the badge is, handed up from its row to the pane, which draws the card over all its rows.
private struct BadgeWhy {
    let title: String
    let lines: [String]
    let badge: Anchor<CGRect>
    let close: () -> Void

    struct Key: PreferenceKey {
        static var defaultValue: BadgeWhy? { nil }
        static func reduce(value: inout BadgeWhy?, nextValue: () -> BadgeWhy?) { value = nextValue() ?? value }
    }
}

/// The card by its badge (SettingsPane.Layout.note), the rest of Settings dimmed behind it. It goes with its X, a tap anywhere else, Esc
/// and VoiceOver's escape. In the pane, not a system popover (HostSettingsPanel says why there is none).
private struct BadgeCardPlace: View {
    let why: BadgeWhy?
    let layout: SettingsPane.Layout
    var body: some View {
        ZStack(alignment: .topLeading) {
            if let why {
                GeometryReader { space in
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture(perform: why.close)
                        .accessibilityHidden(true)
                    // An anchor counts from the left, also right to left.
                    ByBadge(layout: layout, badge: layout.onScreen(space[why.badge])) { BadgeCard(why: why) }
                }
                .background(EscapeKey(action: why.close))
                .transition(.opacity.lettingGo)
            }
        }
        .animation(.easeOut(duration: 0.15), value: why != nil)
    }
}

/// Its one view where `SettingsPane.Layout.note` puts it. A layout counts from the leading edge, as the pane's does.
private struct ByBadge: Layout {
    let layout: SettingsPane.Layout
    let badge: CGRect
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let card = subviews.first else { return }
        let at = layout.note(by: badge) { card.sizeThatFits(ProposedViewSize($0)).height }
        card.place(at: CGPoint(x: bounds.minX + at.minX, y: bounds.minY + at.minY), proposal: ProposedViewSize(at.size))
    }
}

/// Why a badge says what it says, in the HDR notice's shape (`noticeCard`).
private struct BadgeCard: View {
    let why: BadgeWhy
    @AccessibilityFocusState private var heard: Bool
    var body: some View {
        ViewThatFits(in: .vertical) {
            words
            ScrollView { words }.scrollBounceBehavior(.basedOnSize)
        }
        .noticeCard(largest: .accessibility3, ground: 1, close: why.close, label: TouchMode.whyClose)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, why.close)
        .onAppear { heard = true }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(why.title).fontWeight(.semibold).foregroundStyle(Palette.text)
                .padding(.trailing, 36)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($heard)
            ForEach(why.lines, id: \.self) { Text($0).foregroundStyle(Palette.barLabel) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 2)
        .padding(.top, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Experimental" as the first-time setup draws it, in amber.
struct ExperimentalBadge: View {
    let text: String
    var body: some View { CapsuleBadge(text: text, ink: Color(hex: 0xFFC46B), fill: Color(hex: 0xFFB450, opacity: 0.15)) }
}

/// "Recommended", the same in green.
struct RecommendedBadge: View {
    let text: String
    var body: some View { CapsuleBadge(text: text, ink: Color(hex: 0x84DDA3), fill: Color(hex: 0x50DC82, opacity: 0.15)) }
}

/// A word in a thin capsule of its color, growing with the text to twice its size.
private struct CapsuleBadge: View {
    let text: String
    let ink: Color
    let fill: Color
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    var body: some View {
        Text(text)
            .font(.system(size: 11.5 * min(textScale, 2), weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(ink)
            .padding(.horizontal, 8)
            .frame(minHeight: 20)
            .background {
                Capsule().fill(fill)
                Capsule().strokeBorder(ink.opacity(0.62), lineWidth: 1)
            }
    }
}

/// A row's title with the pending spinner beside it.
private struct RowTitle: View {
    let title: String
    let since: Double?
    var body: some View {
        HStack(spacing: 6) {
            RowName(title).foregroundStyle(Palette.text)
            PendingSpinner(since: since)
        }
    }
}

/// An `AdaptiveRow`'s title with its badge (Touch Mode's) after it, or under it where larger text leaves no room (`stacks`).
/// The control carries the same title for VoiceOver, so this one is not heard; its badge is, a button: "Touch Mode, Recommended".
private struct BadgedTitle: View {
    let title: String
    let since: Double?
    let badge: TouchModeBadge?
    var stacks = false
    var body: some View {
        Group {
            if let badge {
                if stacks {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { name; badge }.fixedSize()
                        VStack(alignment: .leading, spacing: 4) { name; badge }
                    }
                } else {
                    HStack(spacing: 8) { name; badge }
                }
            } else {
                name
            }
        }
    }
    private var name: some View { RowTitle(title: title, since: since).accessibilityHidden(true) }
}

/// A title with its control beside it, or under it when larger text or a badge leaves no room beside.
private struct AdaptiveRow<Control: View>: View {
    let title: String
    let since: Double?
    let badge: TouchModeBadge?
    let control: Control
    /// Beside the title where `control` does not fit there.
    let narrow: AnyView?
    /// A text size change while the panel is open left the menu picker measured at the old size
    /// (seen going from accessibility sizes back to Large: the row stayed stacked), so the row is
    /// rebuilt, and measured afresh, whenever it changes.
    @Environment(\.dynamicTypeSize) private var typeSize
    init(title: String, since: Double?, badge: TouchModeBadge? = nil, narrow: AnyView? = nil, @ViewBuilder control: () -> Control) {
        self.title = title; self.since = since; self.badge = badge; self.narrow = narrow; self.control = control()
    }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                BadgedTitle(title: title, since: since, badge: badge)
                Spacer(minLength: 8)
                control
            }
            if let narrow {
                HStack(spacing: 8) {
                    BadgedTitle(title: title, since: since, badge: badge)
                    Spacer(minLength: 8)
                    narrow
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                BadgedTitle(title: title, since: since, badge: badge, stacks: true)
                control.environment(\.underItsTitle, true)
            }
            .padding(.vertical, 8)
        }
        .id(typeSize)
        .rowFrame()
    }
}

private struct UnderItsTitleKey: EnvironmentKey { static let defaultValue = false }
private extension EnvironmentValues {
    /// An `AdaptiveRow`'s control under its title, not beside it.
    var underItsTitle: Bool {
        get { self[UnderItsTitleKey.self] }
        set { self[UnderItsTitleKey.self] = newValue }
    }
}

/// An `AdaptiveRow`'s menu: the system's menu picker, showing `value`. The system keeps room at both sides of that
/// picker's words, so under the title, where larger text puts it, its value stood 19 pt further in than everything
/// else in the card. There it is the same system menu with the value written as the row's own words, in line.
private struct MenuPicker<Value: Hashable, Choices: View>: View {
    let title: String
    let value: String
    let selection: Binding<Value>
    let choices: Choices
    @Environment(\.underItsTitle) private var underItsTitle
    init(title: String, value: String, selection: Binding<Value>, @ViewBuilder choices: () -> Choices) {
        self.title = title; self.value = value; self.selection = selection; self.choices = choices()
    }
    var body: some View {
        if underItsTitle {
            Menu {
                Picker(title, selection: selection) { choices }
                    .pickerStyle(.inline)
                    .labelsHidden()
            } label: {
                HStack(spacing: 8) {
                    Text(value).multilineTextAlignment(.leading)
                    Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                }
                .foregroundStyle(Palette.accent)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(value)
        } else if #available(iOS 18.0, *) {
            Picker(title, selection: selection) { choices } currentValueLabel: { Text(value) }
                .pickerStyle(.menu)
                .fixedSize()     // one line; the row stacks instead when it does not fit beside the title
        } else {
            Picker(title, selection: selection) { choices }
                .pickerStyle(.menu)
                .fixedSize()
        }
    }
}

/// An `AdaptiveRow`'s segments, each as wide as its longest word, or its menu where they do not fit under the title either: Touch Mode's
/// three names in German were wider than an iPhone, so the card ran past the screen's edge and Trackpad with it (photos of 2026-12-26).
private struct SegmentsOrMenu<Value: Hashable, Choices: View>: View {
    let title: String
    let value: String
    let selection: Binding<Value>
    let choices: Choices
    @Environment(\.underItsTitle) private var underItsTitle
    init(title: String, value: String, selection: Binding<Value>, @ViewBuilder choices: () -> Choices) {
        self.title = title; self.value = value; self.selection = selection; self.choices = choices()
    }
    var body: some View {
        if underItsTitle {
            ViewThatFits(in: .horizontal) {
                segments
                MenuPicker(title: title, value: value, selection: selection) { choices }
            }
        } else {
            segments
        }
    }
    private var segments: some View { Picker(title, selection: selection) { choices }.pickerStyle(.segmented).fixedSize() }
}

/// One gesture and what it does on the Mac: the words side by side when they fit and stacked when
/// larger text leaves no room, never cut off; one VoiceOver element ("Swipe Up, Mission Control").
/// A touch does nothing here; activated by VoiceOver, Voice Control or Switch Control (which cannot
/// make three-finger strokes, or keep them) it does its gesture: a button for one, a named action
/// each way for the Spaces.
private struct GestureRow: View {
    struct Action { let name: String; let gesture: TrackpadGestures.Gesture }
    let symbol: String
    let gesture: String
    let action: String
    let does: [Action]
    let perform: (TrackpadGestures.Gesture) -> Void
    /// Measured afresh when the text size changes, as `AdaptiveRow` is.
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        if let only = does.first, does.count == 1 {
            row.accessibilityAddTraits(.isButton).accessibilityAction { perform(only.gesture) }
        } else {
            row.accessibilityActions {
                ForEach(does, id: \.name) { item in Button(item.name) { perform(item.gesture) } }
            }
        }
    }
    private var row: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                icon
                Text(gesture).foregroundStyle(Palette.text)
                Spacer(minLength: 8)
                Text(action).foregroundStyle(Palette.muted)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                icon
                VStack(alignment: .leading, spacing: 2) {
                    Text(gesture).foregroundStyle(Palette.text)
                    Text(action).foregroundStyle(Palette.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 8)
        }
        .id(typeSize)
        .rowFrame()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(gesture), \(action)")
    }
    private var icon: some View {
        Image(systemName: symbol)
            .foregroundStyle(Palette.muted)
            .frame(width: 24)
            .accessibilityHidden(true)
    }
}

/// Hold to Show Window Controls (issue #113; ThumbnailHold): the title, the length beside it ("0.5 s")
/// and the system's stepper, − and + a tenth of a second a press from 0.2 to 2 s (the capsule on iOS 26
/// and later), counting whole tenths so no sum of presses drifts off the grid. The title wraps beside the
/// stepper, as a switch's does, rather than the row stacking: in a panel 340 or 360 pt wide it never fits
/// on one line beside the value and the stepper (two lines there, three at the larger text sizes). It stays
/// beside them only while it has room for three lines with every word whole (`ThumbnailHold.titleLines`):
/// in a narrower panel (a 320 pt iPhone with Display Zoom, an iPad window as narrow as Slide Over) the row
/// stacks, the title over the length and the stepper, as `AdaptiveRow` does; beside them it ran to four
/// lines there, and at the larger text sizes to seven, "Win-dow" and "Con-trols" broken (the review,
/// 2026-10-29).
///
/// For VoiceOver one adjustable element: "Hold to show window controls, 0.5 seconds", a swipe up or down a
/// tenth (`ThumbnailHold.adjusted`). The system's stepper on iOS 27 is two buttons instead, each read with
/// the whole label and the visible "0.5 s" ("…, 0.5 s, Hold to show window controls, Decrement"), which
/// says neither the value in words nor what the row is.
private struct ThumbnailHoldRow: View {
    let seconds: Double
    let set: (Double) -> Void
    /// Measured afresh when the text size changes, as `AdaptiveRow` is.
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        ViewThatFits(in: .horizontal) {
            stepper {
                HStack(spacing: 8) {
                    WrappingTitle {
                        // Never shown: what the title must have room for beside the stepper.
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(ThumbnailHold.titleLines, id: \.self) { Text($0) }
                        }
                        .hidden()
                        title
                    }
                    Spacer(minLength: 8)
                    value
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                title.fixedSize(horizontal: false, vertical: true)
                stepper { value }
            }
            .padding(.vertical, 8)
        }
        .id(typeSize)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ThumbnailHold.spokenTitle)
        .accessibilityValue(ThumbnailHold.spokenValue(seconds))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(ThumbnailHold.adjusted(seconds, up: true))
            case .decrement: set(ThumbnailHold.adjusted(seconds, up: false))
            @unknown default: break
            }
        }
        .padding(.vertical, 4)
        // Never wider than the panel offers it. At the edge of fitting the title beside the stepper, its lines'
        // widths, rounded to the pixel, can come to a third of a point more than the row was offered (the Duo's
        // cover upright at xxLarge: 298.333 pt in 298), and `rowFrame`'s frame, a maximum alone, passes that on:
        // every row of the panel grew by it and the panel's edge moved a pixel past main's (the review,
        // 2026-10-29). With a minimum too, the frame takes what it is offered, whatever the row asks.
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .rowFrame()
    }

    private var title: some View { RowName(ThumbnailHold.title).foregroundStyle(Palette.text) }

    private var value: some View {
        Text(ThumbnailHold.valueText(seconds))
            .monospacedDigit()
            .foregroundStyle(Palette.muted)
            .fixedSize()
    }

    /// The system's stepper over whole tenths, with its label beside it.
    private func stepper<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        Stepper(value: Binding(get: { ThumbnailHold.tenths(seconds) }, set: { set(ThumbnailHold.seconds(tenths: $0)) }),
                in: ThumbnailHold.tenthsRange, label: label)
    }
}

/// A title that wraps in the width it is given, as a Text does (the second view), but whose ideal width,
/// which `ViewThatFits` measures a row by, is the first view's (never shown): the narrowest it may be.
private struct WrappingTitle: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        guard let width = proposal.width else {
            let floor = subviews[0].sizeThatFits(.unspecified).width
            return CGSize(width: floor, height: subviews[1].sizeThatFits(ProposedViewSize(width: floor, height: nil)).height)
        }
        return subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: .zero)
        subviews[1].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// "Paste on ‹Mac›" with the system's Paste button (ClipboardPasteButton): beside it when they fit,
/// under it when larger text leaves no room, as `AdaptiveRow` does. The title is the row's words for
/// VoiceOver; the button reads "Paste" with its hint.
private struct ClipboardPasteRow: View {
    @ObservedObject var client: StreamClient
    let title: String
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                RowName(title).foregroundStyle(Palette.text)
                Spacer(minLength: 8)
                ClipboardPasteButton(client: client)
            }
            VStack(alignment: .leading, spacing: 8) {
                RowName(title).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
                ClipboardPasteButton(client: client)
            }
            .padding(.vertical, 8)
        }
        .id(typeSize)
        .rowFrame()
    }
}

/// A hardware keyboard's own rows, the last of the Keys group (issues #549 and #482; HardwareKeyMap): Use Option as ⌘,
/// off unless chosen, and Caps Lock, Automatic unless chosen otherwise, each with what the choice does under it. This
/// device's own, never sent; read by the stream's input view as each key goes down. Shown while a hardware keyboard is
/// attached, or where one of the two was changed, so it can always be changed back. On a Mac running the iPad app Caps
/// Lock is that Mac's (CapsLockUse.acting), so its row is not there.
private struct HardwareKeyRows: View {
    let mac: String
    let device: String
    let onAMac: Bool
    /// The Mac's own Caps Lock switches its input source.
    let macSwitches: Bool
    /// The two rows, as the panel draws every single setting's.
    let one: (SettingsMenus.Setting) -> AnyView
    @AppStorage(OptionAsCommand.key) private var storedOption = OptionAsCommand.standard.rawValue
    @AppStorage(CapsLockUse.key) private var storedCapsLock = CapsLockUse.standard.rawValue
    @ObservedObject private var keyboards = HardwareKeyboardMonitor.shared

    private var option: OptionAsCommand { .stored(storedOption) }
    private var capsLock: CapsLockUse { .stored(storedCapsLock) }

    /// Whether they show, with a keyboard `attached` or not.
    static func shown(_ attached: Bool) -> Bool {
        let kept = UserDefaults.standard
        return attached || OptionAsCommand.stored(kept.string(forKey: OptionAsCommand.key) ?? "") != .standard
            || CapsLockUse.stored(kept.string(forKey: CapsLockUse.key) ?? "") != .standard
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if Self.shown(keyboards.attached) {
                Rows { one(.optionAsCommand) }
                Footnote(text: OptionAsCommand.Copy.footnote(option, mac: mac, keeper: onAMac ? String(localized: "This Mac") : String(localized: "This \(device)")))
                if !onAMac {
                    Rows { one(.capsLock) }
                    Footnote(text: CapsLockUse.Copy.footnote(capsLock, mac: mac, device: device, macSwitches: macSwitches))
                }
            }
        }
    }
}

private struct OptionAsCommandRow: View {
    @AppStorage(OptionAsCommand.key) private var stored = OptionAsCommand.standard.rawValue
    var body: some View {
        AdaptiveRow(title: OptionAsCommand.Copy.title, since: nil) {
            MenuPicker(title: OptionAsCommand.Copy.title, value: OptionAsCommand.Copy.choice(.stored(stored)),
                       selection: Binding(get: { OptionAsCommand.stored(stored) }, set: { stored = $0.rawValue })) {
                ForEach(OptionAsCommand.allCases, id: \.self) { Text(OptionAsCommand.Copy.choice($0)).tag($0) }
            }
        }
    }
}

private struct CapsLockRow: View {
    let device: String
    @AppStorage(CapsLockUse.key) private var stored = CapsLockUse.standard.rawValue
    var body: some View {
        AdaptiveRow(title: CapsLockUse.Copy.title, since: nil) {
            MenuPicker(title: CapsLockUse.Copy.title, value: CapsLockUse.Copy.choice(.stored(stored), device: device),
                       selection: Binding(get: { CapsLockUse.stored(stored) }, set: { stored = $0.rawValue })) {
                ForEach(CapsLockUse.allCases, id: \.self) { Text(CapsLockUse.Copy.choice($0, device: device)).tag($0) }
            }
        }
    }
}

/// A row of a list the person picks from: a tick or an empty circle, its name, and a sentence under it. The whole row is
/// the button; VoiceOver hears the name, the sentence and whether it is on, as of a switch.
private struct TickRow: View {
    let title: String
    let line: String
    let ticked: Bool
    let turn: () -> Void
    var body: some View {
        Button(action: turn) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: ticked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21))
                    .foregroundStyle(ticked ? Palette.accent : Palette.muted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Palette.text)
                    Text(line).font(.footnote).foregroundStyle(Palette.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 10)
            .rowFrame()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(LiveActivities.Copy.spoken(ticked: ticked))
        .accessibilityHint(line)
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction(.default, turn)
    }
}

/// A hairline between rows, inset like the system's.
struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5).padding(.leading, 14).modifier(FoldMark(.line))
    }
}

/// Name (issue #118, PR #199; CustomDeviceName): this device's own name in Sill, stored under `Sill.customDeviceName` only when the
/// field is committed (Return, or leaving it), never each keystroke, so a Mac never hears "S", "St", "Stu". A view of its own:
/// the row can be in its menu and in Favorites at once, each with its own keyboard.
private struct NameRow: View {
    let device: String
    @AppStorage(CustomDeviceName.key) private var name = ""
    @State private var draft: String?
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            RowName(CustomDeviceName.Copy.rowTitle)
                .foregroundStyle(Palette.text)
            Spacer(minLength: 8)
            TextField(device, text: Binding(get: { draft ?? name }, set: { draft = $0 }))
                .typedOnLaptopKeyboard()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Palette.text)
                .submitLabel(.done)
                .autocorrectionDisabled()
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) { _, focused in if !focused { commit() } }
                .accessibilityLabel(CustomDeviceName.Copy.rowTitle)
        }
        .rowFrame()
        // Done, Esc and the way back to the first screen take the field away with the keyboard still in it, and a view
        // being removed is not promised its `onChange`: what was typed is kept as the row goes.
        .onDisappear(perform: commit)
    }

    /// The cleaned name stored, or the key removed for an empty one (the default); the next stats report carries it to a paired
    /// Mac within a second.
    private func commit() {
        guard let typed = draft else { return }
        draft = nil
        if let kept = CustomDeviceName.committed(typed) { name = kept } else { UserDefaults.standard.removeObject(forKey: CustomDeviceName.key) }
    }
}

/// A setting its menu was opened at, lit for a moment (`HostSettingsPanel.open(_:at:)`); `turn`, which opening, nil for every other.
private struct LandedRow: ViewModifier {
    let turn: Int?
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.controlOpen)
                    .opacity(lit ? 1 : 0)
                    .animation(lit ? nil : .easeOut(duration: 0.7), value: lit)
            }
            .task(id: turn) {
                guard turn != nil else { return }
                lit = true
                try? await Task.sleep(for: .seconds(SettingsPane.openSeconds + 0.6))
                lit = false
            }
    }
}

/// A small spinner shown only once a pick has waited 300 ms for its answer: a quick Mac never
/// makes it flicker.
private struct PendingSpinner: View {
    let since: Double?
    @State private var shown = false
    var body: some View {
        ZStack {
            if shown { ProgressView().controlSize(.small).tint(Palette.muted) }
        }
        .frame(width: shown ? nil : 0)
        .accessibilityHidden(true)
        .task(id: since) {
            shown = false
            guard let since else { return }
            let wait = 0.3 - (ProcessInfo.processInfo.systemUptime - since)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if !Task.isCancelled { shown = true }
        }
    }
}

/// A group's footer: small, muted, from the leading edge; orange with a warning sign for a problem.
/// `top` 0 continues the footer above it.
/// Game Controller's footnote (GamepadPolicy.footnote).
private struct GameControllerNote: View {
    @ObservedObject var client: StreamClient
    let on: Bool
    let device: String
    let mac: String
    var body: some View {
        Footnote(text: GamepadPolicy.footnote(on: on, device: device, mac: mac, waiting: client.controllersWaiting, found: client.controllerFound))
    }
}

/// Connected Controllers (GamepadPolicy.rows): each controller with its player on the Mac and, live, what it reads (PadReadings,
/// ten times a second while Settings shows and something changes). Nothing at all when there is none.
private struct ConnectedControllers: View {
    @ObservedObject var client: StreamClient
    @ObservedObject var readings: PadReadings
    let pads: Bool
    let touch: Bool
    let combined: Bool
    var body: some View {
        let rows = client.controllerRows(pads: pads, touch: touch, combined: combined, readings: readings.lines)
        if !rows.isEmpty {
            Text(GamepadPolicy.listTitle)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            Rows {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { RowDivider() }
                    VStack(alignment: .leading, spacing: 2) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { name(row); Spacer(minLength: 8); status(row) }
                            VStack(alignment: .leading, spacing: 2) { name(row); status(row) }
                        }
                        if let detail = row.detail {
                            Text(detail)
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .rowFrame()
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.bottom, 12)
        }
    }
    private func name(_ row: GamepadPolicy.Row) -> some View { Text(row.name).foregroundStyle(Palette.text) }
    private func status(_ row: GamepadPolicy.Row) -> some View { Text(row.status).foregroundStyle(Palette.muted) }
}

/// Touch Controller's footnote (GamepadPolicy.touchFootnote).
private struct TouchControllerNote: View {
    @ObservedObject var client: StreamClient
    let on: Bool
    let trackpad: Bool
    let mac: String
    var body: some View {
        Footnote(text: GamepadPolicy.touchFootnote(on: on, trackpad: trackpad, mac: mac, waiting: client.controllersWaiting))
    }
}

private struct Footnote: View {
    let text: String
    var warning = false
    var top: CGFloat = 6
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if warning { Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true) }
            Text(text)
        }
        .font(.footnote)
        .foregroundStyle(warning ? Color.orange : Palette.muted)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FoldMark(.row))
        .padding(.horizontal, 14)
        .padding(.top, top)
        .padding(.bottom, 12)
    }
}

/// Something to know before touching anything: the Mac did not answer, its hardware encoder is
/// down, or the link cannot carry the quality, with a button that picks what the Mac recommends
/// (at least 44 pt tall, like the rows). Above the groups.
private struct Callout: View {
    struct Action {
        let title: String
        let spoken: String
        let perform: () -> Void
    }
    let text: String
    var button: Action? = nil
    /// A slow link's: opens Connection Test.
    var test: (() -> Void)? = nil
    /// HDR's ways out when the encoder can't hold the rate (HDRLever).
    var levers: HDRLeverButtons? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text(text).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if let button {
                Button(action: button.perform) {
                    Text(button.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.control))
                .accessibilityLabel(button.spoken)
            }
            if let test {
                Button(action: test) {
                    Text(ConnectionTest.Words.fromWarning)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.control))
            }
            if let levers { levers }
        }
        .font(.footnote)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.14)))
        .accessibilityElement(children: .contain)
        .modifier(FoldMark(.row))
        .padding(.bottom, 10)
    }
}

extension View {
    /// A row inside a group: at least 44 pt tall, inset 14 pt.
    func rowFrame() -> some View {
        frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 14)
    }
}

private extension View {
    /// The room round a header's first line and its name or words, and its type, which stops at xxLarge. 16 pt from the top: clear
    /// of the Duo's inner display's rounded corners, where the stream screen hides the status bar. 4 under it, and the rows' 12
    /// (their top fade's) before the first group.
    func headerRoom() -> some View {
        padding(.horizontal, SettingsPane.Layout.headerInset)
            .padding(.top, 16)
            .padding(.bottom, 4)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// This view with its top-leading corner at (x, y) of the leading-edge space (SettingsPane.Layout's), in a
    /// view the stream screen's size: measured from the leading edge, so right to left mirrors it.
    func paneAt(x: CGFloat, y: CGFloat, in size: CGSize) -> some View {
        padding(.leading, x)
            .padding(.top, y)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// This view as wide as a column `x` from its container's leading edge, the container's whole width taken
    /// (SettingsPane.Layout's column on its part's page): the header, Disconnect, and the rows where they fit
    /// without scrolling keep to the column while the part spans its page (the rows that scroll keep to it by
    /// their scroll view's content margins, `part`). From the leading edge, so right to left mirrors it.
    func inColumn(x: CGFloat, width: CGFloat) -> some View {
        frame(width: max(0, width))
            .padding(.leading, max(0, x))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A part's top and bottom edges, where its rows scroll out of sight under the header or Disconnect:
/// 12 pt over which they fade, so a row cut there reads as scrolled away rather than cut off (the panel cut them
/// sharply). The rows begin 12 pt down and end in a footnote's 12 pt, so at rest nothing shows faded.
struct ScrollEdgeFade: ViewModifier {
    static let height: CGFloat = 12
    @ViewBuilder func body(content: Content) -> some View {
        #if DEBUG
        if SettingsTry.unfaded { content } else { faded(content) }
        #else
        faded(content)
        #endif
    }

    private func faded(_ content: Content) -> some View {
        content.mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.height)
                Color.black
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.height)
            }
        }
    }
}

/// iOS's own scroll edge effect (iOS 26 and later: a blur that deepens toward an edge the system judges something
/// lies over) kept off a part's scroll view at `hidden` (SettingsPane.Layout's `systemEdgeEffectHidden`: every edge,
/// on every screen), so `ScrollEdgeFade` is its only edge. Nothing of the system's lies over these scroll views; the
/// pane's header and Disconnect sit beside them, not over them. Left on, the system's effect blurred all but the last
/// rows of the 13-inch iPad's sideways harness photos (2026-11-24): turned a quarter round to fill the upright
/// simulator, the scroll view lay along the simulator's own top and bottom edges, and the effect took its whole
/// height for the top's (docs/steps/2026-11-18-settings-pane.md). DEBUG `-SillSettingsSystemEdge 1` leaves it on,
/// as before, for photos of what it does. Before iOS 26 there is no such effect.
struct SystemEdgeEffect: ViewModifier {
    let hidden: SettingsPane.Edges
    private static var keptForPhotos: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "SillSettingsSystemEdge")
        #else
        return false
        #endif
    }
    private var edges: Edge.Set {
        var set: Edge.Set = []
        if hidden.contains(.top) { set.insert(.top) }
        if hidden.contains(.leading) { set.insert(.leading) }
        if hidden.contains(.bottom) { set.insert(.bottom) }
        if hidden.contains(.trailing) { set.insert(.trailing) }
        return set
    }
    @ViewBuilder func body(content: Content) -> some View {
        if Self.keptForPhotos || hidden.isEmpty {
            content
        } else if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: edges)
        } else {
            content
        }
    }
}

/// DEBUG `-SillSettingsScrollArea 1`: each scroll view's frame drawn, an orange line just inside its edges, so a
/// still photo shows where a drag scrolls the rows (Noah, 2026-11-23: "anywhere on the screen"): the whole screen
/// in one column, out to its edges, and each page in the book pose. Where the rows fit there is no scroll view,
/// and no line. Never in a release build.
private struct ScrollAreaOutline: ViewModifier {
    private static var shown: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "SillSettingsScrollArea")
        #else
        return false
        #endif
    }
    @ViewBuilder func body(content: Content) -> some View {
        if Self.shown {
            content.overlay {
                Rectangle().strokeBorder(Color.orange, lineWidth: 2).allowsHitTesting(false).accessibilityHidden(true)
            }
        } else {
            content
        }
    }
}

/// DEBUG `-SillSettingsEnd 1`: each part starts scrolled to its end and stays there as its size or its rows'
/// settle after the first layout (the review of #393: with the initial offset alone an upright iPhone's one column
/// stopped short of Take the Tour's footnote and the version, which the panel's plain anchor, every role, had
/// kept). Rows shorter than their room still sit at its top: iOS 18's initial-offset and size-change roles, not
/// the alignment's; before it the plain anchor, the panel's, only where its rows scrolled.
private struct StartAnchor: ViewModifier {
    let atEnd: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if !atEnd {
            content
        } else if #available(iOS 18.0, *) {
            content
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                .defaultScrollAnchor(.bottom, for: .sizeChanges)
        } else {
            content.defaultScrollAnchor(.bottom)
        }
    }
}

/// Whether the Settings panel offers Larger Picture (This iPhone's first switch, or its second after
/// Mute while the Mac has sound): the stream screen's say, true on an iPhone without a hinge whose
/// picture Larger Picture makes larger (`PhonePortraitLayout.offersLargerPicture`); false everywhere
/// else, the iPhone Duo and an iPad included, and on an iPhone that Display Zoom makes 320 pt wide.
private struct LargerPictureOfferedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var largerPictureOffered: Bool {
        get { self[LargerPictureOfferedKey.self] }
        set { self[LargerPictureOfferedKey.self] = newValue }
    }
}

/// What shows a figure of the client's last second (`StreamClient.linkSecond`), drawn again as each closes, alone.
private struct EachSecond<Content: View>: View {
    @ObservedObject var second: StreamClient.LinkSecond
    @ViewBuilder let content: (StreamClient.LinkStats?) -> Content
    var body: some View { content(second.stats) }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese.
fileprivate var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
