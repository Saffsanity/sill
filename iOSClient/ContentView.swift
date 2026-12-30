import SwiftUI
import Network
import StreamProtocol

struct ContentView: View {
    @StateObject private var client = StreamClient()
    /// Tells the host what this device sees, once a second while connected. Also covers the DEBUG
    /// harness's `-SillLive 1` session, which runs on this same client.
    @StateObject private var statsReporter = ClientStatsReporter()
    /// The first-time setup, on a new person's device alone (SetupPolicy).
    @ObservedObject private var setup = SetupMemory.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        root.onAppear {
                statsReporter.attach(to: client)
                #if DEBUG
                LatencyTest.shared?.attach(client)      // -SillLatency
                #endif
            }
            // This window's sound: a scene in the background is not heard, though another keeps the app
            // active (inactive is still on screen: Control Center over it, a headless simulator).
            .onChange(of: scenePhase, initial: true) { _, phase in client.sound.setSceneForeground(phase != .background) }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if let cases = FrameTest.asked {
            FrameTestView(cases: cases)     // -SillFrameTest: what this device's screen shows of 120 fps, with no Mac
        } else if HDRTest.asked {
            HDRTestView(client: client)     // -SillHDRTest: whether this device's screen goes over white for Sill, with no Mac
        } else if let right = HDRCompare.alone {
            HDRCompareView(right: right)    // -SillHDRCompare 2: one picture in two halves that say another brightness, with no Mac
        } else if let gallery = QuickWidgetGallery.asked {
            gallery                         // -SillWidgetGallery light|dark|tinted|clear: Sill's widgets on one page, with no Mac
                .onAppear { ScreenReport.start(screen: .zero) }
        } else if let gallery = LiveActivityGallery.asked {
            gallery                         // -SillLiveGallery light|dark: Sill's Live Activity in every state on one page, with no Mac
                .onAppear { ScreenReport.start(screen: .zero) }
        } else if let spec = LayoutHarness.Spec.fromLaunchArguments {
            // The harness gets the app's own client so `-SillLive 1` can put a real session inside
            // the fake screen; without that argument it never touches it.
            LayoutHarness(spec: spec, live: client)
        } else {
            app
        }
        #else
        app
        #endif
    }

    private var app: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if client.connected {
                StreamScreen(client: client)
            } else if setup.shows {
                SetupScreen(client: client, again: false) { _ in withAnimation(.easeOut(duration: 0.5)) { setup.end() } }
                    .transition(.opacity.lettingGo)
            } else {
                ConnectScreen(client: client)
            }
        }
        .preferredColorScheme(SetupLook.follows && setup.shows ? nil : .dark)
        // Tells MacMenuHub which window shows this session: the iPad's menu bar shows its menus while
        // it is the app's one window.
        .background(WindowSessionObserver(client: client))
        .onAppear {
            #if DEBUG
            SecondWindow.openFromLaunchArgument()   // -SillSecondWindow 1
            #endif
            setup.watch(client)
            client.startBrowsing()               // with the setup on screen: once it lets it (SetupMemory.holdsSearch)
            client.startRemote()                 // saved Macs without a key are cleared; DEBUG pairing arguments
            client.takeQuickOpens()              // the Control Center button's, one from before this window was there included
            #if DEBUG
            client.connectFromLaunchArgument()   // -SillConnect host:port, for the off-Bonjour test hosts
            client.quickOpenFromLaunchArgument() // -SillQuickOpen <Mac ID>|first,<what>
            Self.orientFromLaunchArgument()      // -SillOrientation landscape|portrait
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            client.takeQuickOpens()
            #if DEBUG
            QuickOpenRecorder.note("Sill is in front, " + (client.connected ? "connected" : "not connected"))
            #endif
        }
        .onChange(of: setup.holdsSearch) { _, holds in if !holds { client.startBrowsing() } }
        // sill://pair from the Camera, Messages or `xcrun simctl openurl`: a confirmation first. The setup on screen gives way
        // to whatever came, and shows at the next opening (SetupPolicy.gaveWay).
        .onOpenURL {
            setup.giveWay()
            client.handleOpenURL($0)
        }
    }

    #if DEBUG
    /// `-SillOrientation landscape|portrait`: the normal app asks its window scene for that
    /// orientation at launch, so a phone simulator shows the real layout sideways, its safe areas
    /// included, with no hand on the simulator (the harness's fake screen has no insets).
    private static func orientFromLaunchArgument() {
        guard let raw = UserDefaults.standard.string(forKey: "SillOrientation") else { return }
        let mask: UIInterfaceOrientationMask = raw == "portrait" ? .portrait : .landscapeRight
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                print("orientation: \(raw) refused: \(error.localizedDescription)")
            }
        }
    }
    #endif
}

#if DEBUG

// MARK: - Layout harness (DEBUG only)

/// Renders `StreamScreen` at an exact point size so an iPad simulator can stand in for the iPhone
/// Duo's screens — 951×669 for the inner display sideways (open flat, or the book pose), 669×951
/// upright (open flat, or the laptop pose), 466×678 and 678×466 for the cover (the first guesses,
/// 1000×710, 710×1000, 500×710 and 710×500, still work as before).
///
/// Only a launch argument turns it on. The whole contract:
///
/// * `-SillLayout 1000x710` — required; the fake screen's size in points. At the Duo's four sizes
///   (951x669, 669x951, 466x678, 678x466) the fake screen has the safe area that display gives Sill
///   (DuoPosture.displayInsets: the home indicator's 34 at the bottom; on the inner display the
///   status bar's strip, 84 pt at the right sideways and 82 at the top upright, but on the stream
///   screen upright with `-SillHinge half` or `flat`, which hides it; on the cover the camera's
///   84 pt strip, at the right upright and the left on its side); every other size has none, as
///   before. `-SillSafeArea T,L,B,R` sets it (`none` for none).
///   `-SillLayout device`: no fake screen: the mock's stream screen (or connect screen) is the window's own, with
///   the device's safe area, its hinge and fold as iOS reports them, and it turns with the device: what the app
///   does as an iPhone Duo is folded and turned while it runs (Scripts/harness-photos.sh's `--then`), with no Mac.
/// * `-SillMockVirtualDesktop 1` — the mock Mac streams its Virtual Desktop, which takes the size of the space the
///   picture has here as a Mac's does (MockVirtualDesktop): 0.4 s after a viewport that only Full Screen or the
///   controls changed, 1.4 s after a turn or a fold; no picture before the first.
/// * `-SillHinge closed|half|flat` — stands in for the Duo's hinge (iOS 27.1's `onHingeChange`) and
///   its fold (the `.division` reserved region): `half` the fold in the way, 40 pt across the middle
///   of the fake screen's longer side (the book pose sideways, the laptop pose upright); `flat` the
///   same fold, open flat; `closed` none, as on the cover. Without it the harness knows no hinge,
///   on the Duo's simulator too, and every layout is what the size alone gives, as before. With
///   `closed` at 466x678 it also stands in for what iOS reports in the cover's camera column (the
///   camera, and the clock's box 170 pt tall: DuoPosture.standInOcclusions), which the stream screen's
///   rows reach past; `-SillCoverBox N` makes the box N pt tall, `-SillCoverBox none` reads nothing.
///   At 678x466 it stands in for the camera and its box on the cover's side too (CameraCorner's style around it).
///   `-SillCameraCorner none|ripples|dots|sunRays|macBattery` chooses that style for the run, `-SillMockBattery
///   57,charging|none|unknown` the mock Mac's battery (64% without it), `-SillCornerName 1` holds the style's name as a
///   swipe shows it. `-SillPictureFill 1` draws the mock's picture (black otherwise) blue with a white rim, so a
///   photo shows where a picture of `-SillVideoSize`'s shape goes; `-SillPictureFill desktop` draws a desktop there at
///   its own size (HarnessDesktop: a menu bar, a window, a Dock), so a photo shows how large a Mac's things are.
/// * `-SillDrawer 1` — start with the app drawer open. This, `-SillScaleOpen 1` and `-SillSettings 1`
///   also work in a live session (the normal app with `-SillConnect`, and `-SillLive 1`), where each
///   opens 1.5 s after the stream screen shows, once the Desktop has started (StreamScreen);
///   `-SillDrawerOpenAt <s>` opens it s seconds in as the Apps button does (the mock too), with the
///   keyboard only by Keyboard When Apps Opens (`-Sill.appsKeyboard 1`) or with a hardware one; the Aa
///   ruler only while a window streams, so never over a synthetic host's Desktop.
///   `-SillDrawerSearch <text>`: the open drawer searches for that text with the keyboard up for its
///   field (in a live session the real keyboard), so a photo shows what the keyboard leaves in view.
///   In the mock, for the Apps list's favorites and sorts (AppsList): `-SillAppsMore 1` a Mac's worth of apps with dates,
///   `-SillAppsFewOpen 1` two apps open alone, `-SillAppsMenu 1` the sort's menu opened as a tap opens it, `-SillAppsEdit 1`
///   Edit Favorites on, `-SillAppDatesOld 1` a Mac from before the dates.
///   `-SillDrawerOpenAt <s>`: the drawer opened s seconds in as the Apps button opens it, its motion and all (the mock
///   too), and `-SillSlowMotion F` every motion on the stream screen F times slower (SwiftUI's and Core Animation's,
///   StreamScreen's `SlowMotion`), so a photo at a wait catches a frame of a motion (the harness takes one a launch).
/// * `-SillSpotlightPlace bar|menus` — Spotlight on its side (issue #549) as a button after Keyboard, or as the Menus
///   pull-down's first item, whatever the bar's room, while the Desktop streams (DuoPosture.spotlightPlace decides
///   without it), so each place can be photographed in each pose.
/// * `-SillScaleOpen 1` — start with the Aa slider unfolded (as while a finger holds it), where Aa
///   can be used: while a window streams (`-SillActive desktop` or `none`: Aa dimmed, no ruler;
///   TextScale.selectable); `-SillScale 1.5` sets the scale it opens at (none, or 0.25, Off's place: Off).
///   `-SillScaleScript '<s> <scale|off>[; …]'`, in a live session, sets Aa's value s seconds in as the
///   ruler's release does, whatever streams (a synthetic host streams only its Desktop): the console's
///   `viewport: …` lines, and the host's `win.fitOff` in its `[1s]` lines for a scale then Off (issue #179).
/// * `-SillWindowMenu 1` — open the first thumbnail's traffic lights and keep them open (`N`: the Nth's).
/// * `-SillTextField '<event>@<s>[;…]'` — Keyboard for Text Fields with no Mac to say where a tap landed: at s seconds
///   `tap` or `tap-low` (a tap in a text field in the middle, or at the foot, of the picture: the software keyboard
///   comes up with `-Sill.textFieldKeyboard 1`, in the mock too, and on its side the picture moves up for the low one), `field` or `leave` (the Mac's cursor
///   comes to a field, or leaves it, by itself), `spotlight` (its button) or `button` (the Keyboard button), so the
///   harness can photograph the keyboard that came up, or did not (the switch off, as by default, or `-SillFullScreen 1`).
/// * `-SillKeyboard 1` — start with the software keyboard shown: in the mock only the Keyboard
///   button lights (a real keyboard upsets the fake screen); under `-SillLive 1` and in the normal
///   app (with `-SillConnect`) the input view takes first responder half a second after the stream
///   screen shows, so the keyboard really comes up. A simulator shows it only while UIKit there
///   counts no hardware keyboard: a fresh one (Tests/keyrig's keys make it count one for good).
/// * `-SillKeyboardToggle <s>[,<s>…]` — at each of these seconds after the stream screen shows, the
///   keyboard toggles as the Keyboard button does (the Settings panel put away, then the input
///   view's first responder toggled): a stand-in for a tap, since no gate drives the UI. In the
///   normal app too, and in the mock (where a real keyboard then upsets the fake screen, but where
///   the fake screen is the simulator's own: `-SillLayout 669x951 -SillHinge half` on the iPhone Duo
///   simulator folded into the laptop pose draws the key row above the real keyboard, #215).
/// * `-Sill.laptopKeyboardFlat 1` — with the next one, Use When Open Flat on for one run (LaptopFlat; `-SillHinge flat`, upright).
/// * `-Sill.laptopKeyboard 1` — Laptop Keyboard on for one run (LaptopKeyboard, #403), in the normal app too, and
///   `-SillLaptopKeys '<what>[,<what>…]'` its keys as fingers leave them for a photo: `fn` and `caps` tapped, any other by
///   what stands on it (`g`, `esc`, `space`) held down, nothing sent (LaptopTyping.pose). `-Sill.creaseStrip 0` its Controls
///   in the Crease off, `-Sill.creaseStripTrial down4,low8` that strip and its icons moved, kept until `drawn` (CreaseStrip.Trial).
/// * `-SillOwnFieldType '<s> <what>[; …]'` — with Laptop Keyboard over a text field of Sill's own (OwnFieldBoard): its keys pressed s seconds after
///   they came, with no hand: letters (`saf`), `<return>`, `<delete>`, `<left>`, `<all>` (⌘A), `<iphone>` (the Keyboard key held, for iOS's own),
///   `<keyboard>` (tapped, which leaves the field); the console says what the field has then. `-SillOwnFieldFocus <s>` gives the first text field
///   on the screen the cursor s seconds after it shows, as a tap does (a card's address or code, which nothing else in the harness taps).
/// * `-Sill.swipeToType 1` — Swipe to Type on for one run (SwipeToType), in the normal app too, on Laptop Keyboard;
///   `-SillSwipe '<word>[,<word>…]'` for a photo: the first word swiped straight from key to key, the line still there, and all of
///   them its choices, nothing sent (SwipeDesk.pose); `-SillSwipeHunt 1` asks iOS's spelling checker for the words anew, with no
///   rests, and prints every one ("swipe: …"; SwipeWordBook).
/// * `-Sill.tapSuggestions 1` or `0` — Word Suggestions on or off for one run (TapSuggestions; unset it goes with Swipe to Type), in
///   the normal app too, on Laptop Keyboard; `-SillTapped '<word>[,<word>…]'` for a photo: these words over the keys, faded as
///   between two words where the first is `-` (SwipeDesk.poseTapped).
/// * `-SillTallKeyboard N` — a band N pt tall over the software keyboard (the stream's input view's input
///   accessory view, labelled a stand-in), so UIKit's keyboard is N pt taller and says so, as a third-party
///   keyboard with a bar of its own would be: a simulator installs none. With `-SillKeyboardToggle` on the
///   iPhone Duo's cover (`-SillLayout 466x678 -SillHinge closed`, the cover's own size) or a phone, the rows
///   stay above it (PhoneKeyboardLift; the console's `keys: …` lines). `-Sill.hideThumbnailsWhileTyping 1`
///   turns Hide Thumbnails While Typing on for one run, in the normal app too.
/// * `-SillKeyboardProbe 1` — every software keyboard notification on the console ("keyboard probe
///   12.345: UIKeyboardWillChangeFrameNotification: begin 0,555 669×396, end 0,455.5 669×495.5; a reading"),
///   and the keyboard's views when a look tells nothing: how the inner display's numbers were measured
///   (KeyboardFrameMonitor, DuoPosture.keyboardGlass). In the normal app too. `-SillKeyboardReadDelays
///   '0.05,0.1'` sets when the input views are reloaded after every change instead of
///   DuoPosture.keyboardReadDelays (empty: never), `-SillKeyboardReloadCap N` another cap than 40 in ten
///   seconds: tests only (reloads under typing, the world with no reloads). `-SillKeyboardNoPlace 1`: every report as
///   Noah's Duo gave them after Picture in Picture, a line in another window's space (DuoPane.unplaced).
/// * `-SillKeyboardGhostProbe 1` — from each show of the person's keyboard, every frame for 0.6 s, the keyboard's
///   windows' layers drawn in the top 40% of the screen (keys-flash, 2026-12-21: the Duo's letters over the picture):
///   `keyboard ghost: …` on the console and each show's summary in a label on the stream's window. In the normal app
///   too. Without it a Debug build still says `keyboard: show N (path), X s after the last hide` at each show.
/// * `-SillKeyboardTraits system` — the stream's input view asks for the keyboard a plain text field gets (corrections,
///   predictions, capitals) instead of Sill's bare one, for one run (keys-flash: whether the bare keyboard is what brings
///   the Duo's letters over the picture). What it corrects goes to the Mac. In the normal app too.
/// * `-SillHardwareKeyboard 1|0` — a hardware keyboard is attached, or not, for this run, whatever
///   GameController says (HardwareKeyboardMonitor; docs/hardware-keyboard-plan.md). A simulator's
///   GameController always counts the simulator's own keyboard, so without it the stream's input view
///   takes the keyboard by itself there (an empty input view: nothing drawn). The console says
///   "keyboard: …" for what the rule does, and "hwkey: usage 41 down via pressesBegan: to the Mac"
///   (or `keyCommand`) for every hardware key the input view sees.
/// * `-SillKeyProbe 1` — GameController's keyboard handler prints every key it sees as well
///   ("hwkey: usage 41 down via GameController"), beside UIKit's channels.
/// * `-SillEscViaCommand 1` — the input view hands a hardware Esc on from pressesBegan, as a device
///   that keeps it from there would, so its Esc key commands take it (UIKit's own dispatch).
/// * `-SillTurnAt <s>[,<s>…]` — at each of these seconds after the stream screen shows, the scene is
///   asked for the other orientation, a turn mid-session (an iPhone's; iPadOS's windowing refuses); sideways the
///   other way round with `-SillTurnTo left`.
/// * `-SillInputTest 1` — with `-SillConnect` on this Mac's loopback (127.0.0.1, ::1, [::1] or
///   localhost), once per launch, in the portrait key row's and trackpad's own code: the key row
///   taps cmd, esc, shift and ctrl through its caps' action 1.0, 1.4, 1.8 and 2.0 s after it shows
///   (⌘esc goes out; shift and ctrl stay latched), then the trackpad checks that a touch at its
///   centre lands on it and strokes 60 pt right and 40 down (2.6 s), taps with shift and ctrl held
///   around the click (3.2 s) and scrolls five 8 pt steps (3.8 s); in every layout, the stream's
///   input view sends Esc and ⇧Esc through its key command's own action (4.4 s, only while it holds
///   the keyboard), a trackpad's two-finger scroll of 40 pt down with its coast (5 s) and a wheel's
///   30 pt up (7.2 s). Each event goes out as the
///   controls send it, and the console says what ran ("input test: …"). A synthetic host counts
///   what it gets as `in.dry` and posts nothing; a real host (Sill.app, SillHost without
///   `--synthetic`) posts it on this Mac, and the test does not check which it reached: point it
///   only at a synthetic host, or put a relay that drops kind 8 (input) in front of the host.
/// * `-SillActive none` — start with nothing streaming (also `desktop`, or a window ID like `104`).
///   The mock otherwise starts on Code's window, as the boards draw it.
/// * `-SillActiveAt '<s> <desktop|none|window ID>[; …]'` — the mock streams something else at those seconds (the bar as
///   Aa goes and comes, Hide Aa When It Can’t Be Used being on unless `-Sill.hideAaUnusable 0`: AaButton).
/// * `-SillDesktopDisplays 3,2` — the mock's Mac has three stops, the Desktop on the second: the
///   Desktop button reads "Desktop 2", with three dots while the Desktop streams (`-SillActive desktop`)
///   and "2/7" from seven stops (DesktopDisplays, issue #91, docs/virtual-desktop-plan.md §1). `2` alone
///   is the first. The stops are named as a MacBook with monitors would name them ("Built-in Retina
///   Display", "DELL U2723QE", …), for VoiceOver's value; `-SillDesktopDisplayNames 'A|B|C'` names them.
/// * `-SillIdiom pad` — draw a screen taller than wide and narrower than 600 pt as an iPad draws
///   such a window (the compact halves), not as a phone does (`DuoLayout.phoneArrangement`), so an
///   iPhone simulator can photograph it; `phone` the other way round. Also in the normal app. The
///   Settings panel's "This iPad" or "This iPhone" follows it too (#291's photos, one simulator).
/// * `-SillLive 1` — host the app's *real* `StreamClient` in the frame instead of the mock, so the
///   simulator can connect to a Mac over Bonjour at a Duo size. Not connected yet shows the normal
///   connect screen inside the frame. Without it nothing touches the network, exactly as before.
/// * `-SillHUD 1` — not a harness argument, but it combines with these: the fps / frame age / RTT
///   readout on the display view (see `DiagnosticsHUDView`). It works with or without the harness.
/// * `-SillConnect 127.0.0.1:PORT` — connect straight to that address, in the normal app and under
///   `-SillLive 1`. The synthetic test hosts (`SillHost --synthetic`, the bare `SillMenuBar
///   --synthetic`) stay off Bonjour, so this is how the simulator reaches them.
/// * `-SillMoveTest 1` — with `-SillConnect`: that session counts as a direct (AWDL) one, and a
///   second later the same address is listed as the Mac's network row, so the move to the network
///   runs for real (a second connection shows the same host in its first window list and takes the
///   session over once the fence is down; the host logs a second "Client connected" and the first
///   "Client left", and streams on). `refused` lists port 1 instead: each try is given up after
///   5 s and the session stays direct. `other:PORT` lists that port of the same address under the
///   same name: another synthetic host there is refused at its first window list (another launch)
///   and not tried again while it stays listed; the first host's own port, with `-SillConnect`
///   going through a proxy that delays each direction, moves once the fence has waited out the
///   proxy's round trip. `to:HOST:PORT` lists that address under the same name, read as
///   `-SillConnect`'s is (`to:[::1]:P` works too): the same host reached another way, so the
///   Settings panel's route word changes at the hand-over (from `127.0.0.1`, none, to this Mac's
///   `fe80::…%en0`, "Wi-Fi"). The console says what happened
///   ("discovery: …", "move to the network …", "session: …" for the route;
///   `xcrun simctl launch --console-pty`).
/// * `-SillWiredTest HOST:PORT` — a "Wired" row's dial goes to the cable first and falls back to
///   the row as listed; this puts that fallback under test. `-SillConnect`'s dial, any network
///   row's (each counts as Wired) and a move's under `-SillMoveTest` go to HOST:PORT first, with
///   the address they would have dialled as the fallback: `192.0.2.1:9` (never answers) gives way
///   after 2.5 s, `127.0.0.1:1` (nothing listens) at once, and the session comes up on the
///   address as before ("wired dial … dialing unconstrained" on the console).
/// * `-SillPathTest '<spec>'` — with `-SillConnect`: the session's Mac is listed as a network row
///   whose interfaces change on cue, so the session follows the best path for real
///   (`StreamClient.followBestPath`). The spec: `wifi=HOST:PORT cable=HOST:PORT` (where a dial to
///   the row's Wi-Fi and to its cable goes), then events `SECONDS:WHAT` from the first `.ready`:
///   `+cable` (the row gains anpi0), `-cable` (it loses it, and a session on the cable is reported
///   unsatisfied, as iOS reports a pulled cable), `cut` (it loses it, and a session on the cable is
///   closed at once), `close` (the session's connection closed at once, the row as it is: the Mac
///   evicting the device), `-row` (it loses it, nothing more), `mute` (pongs stop counting),
///   `-wifi`, `+wifi`. With `ethernet=HOST:PORT` too (the Mac's own Ethernet, where a dial of it goes),
///   `+ethernet` and `-ethernet` make the row say one or none. A `cable=` that never answers (`192.0.2.1:9`), refuses (`127.0.0.1:1`) or
///   is another synthetic host fails each move to the cable (tried less often each time, and
///   another host's listing not again). `direct` counts the session as one over AWDL, so the row
///   is where the move from AWDL takes it. With the iPad on this Mac's cable, this Mac's own
///   `fe80::…%en14` reads "Wired" and `fe80::…%en0` "Wi-Fi": `-SillConnect fe80::…%en0:PORT
///   -SillPathTest 'wifi=fe80::…%en0:PORT cable=fe80::…%en14:PORT 3:+cable'` moves the session to
///   the cable 2 s after the cable is listed, and the host logs "Client connected: …%en14" and
///   "Client left: …%en0". The console says what happened ("path: …").
/// * `-SillSettings 1` — start with Settings open, the whole-screen pane (a real Mac's state under
///   `-SillLive 1`; docs/settings-pane-plan.md). The console's `settings: …` line says how it sits
///   ("two columns 423.5 pt wide, the Mac's at 16, this device's at 511.5, their scroll views
///   0–455.5 and 495.5–951, the fold 455.5–495.5 between (951×669, 34 pt kept at the bottom)", the
///   book pose; "one column 600 pt wide at 266.5, its scroll view 0–1133 (…)", an iPad mini on its
///   side; the last the home indicator's room it was given).
/// * `-SillSettingsEnd 1` — with `-SillSettings 1`: the panel's rows start scrolled to their end,
///   so a photo of a short screen shows the last groups (Direct Wireless, Away from home, This
///   iPad, Take the Tour, the version); in the book pose's columns each part at its own end. `-SillSettingsScroll gestures` starts them at the This iPad group
///   instead (its switches and rows, which the footnotes under them push out of the end's view on a
///   short screen), `-SillSettingsScroll sound` at the Send Audio row, `-SillSettingsScroll mute` at
///   the Mute row under Send Audio, `-SillSettingsScroll reverse` at its Reverse Scrolling switch, and
///   `-SillSettingsScroll hold` at its Hold to Show Window Controls stepper.
///   `-SillSettingsScroll camera` at Around the Camera (the iPhone Duo's).
///   `-SillSettingsScroll clipboardgroup` at the clipboard group's first row (its switches, Include Images among them),
///   `-SillSettingsScroll clipboard` at the clipboard's Paste row (it and the group's footnote, which
///   a short screen's `gestures` leaves under the two switches above them).
///   `-SillSettingsScroll follow` at its Follow the Pointer switch and its footnote (PR #327).
///   `-SillSettingsScroll touch` at Touch Mode's row and its footnote (#178).
///   `-SillSettingsScroll pip` at the This iPad group's title over its first row, the Picture in Picture
///   switch and its footnote (#291).
///   `-SillSettingsScroll pencil` at an iPad's Pencil Pressure and Tilt row and the rows under it
///   (`-Sill.pencilPressure 1` turns it on for the run; the `legacy` case, a Mac that takes no pen).
///   `-SillSettingsScroll appicon` at the App Icon group's title, its categories, its footnote and the version
///   under it (docs/app-icons-plan.md).
///   `-SillSettingsScroll camera` at Share Camera's rows and their footnote (docs/camera-plan.md).
/// * `-SillAppIcon <choice>|<name>` — the App Icon group's stand-in for iOS's alternate icon name: a choice's raw
///   value (`original`, `community`, `windowsill`, `retroBlue`, …, AppIconChoice's cases) or an unknown name
///   (which shows Original marked), so a photo shows each mark; a tap moves the stand-in alone, never the real
///   icon. `-SillAppIconFailed 1` shows the line for a change iOS refused. `-SillAppIconSet <choice>` makes a tap's
///   real call a second after the group appears (iOS's alert in a photo; the icon iOS keeps shows at the next
///   launch). The console says what happened ("app icon: …"). In the normal app too.
/// * `-SillCameraCase <case>` — what the mock Mac says of this device's camera, for the Settings group's
///   Share Camera rows (with `-Sill.shareCamera 1` for the switch on; it starts off at every launch):
///   `off`, `update`, `notready`, `unpaired`, `idle`, `inuse`, `another`, and while FaceTime wants it the
///   device's pauses `denied` (Open Settings), `multitasking`, `busy`, `thermal`, `nocamera`
///   (MockCatalog.seedCamera), and the key row's Camera with it. Nothing captures in the harness. `-SillCameraSource pattern` (a live session only, never a
///   photo) sends CameraPattern's moving pattern instead of the camera, on VideoToolbox's software encoder in
///   the simulator.
/// * `-SillMockDots microphone|front|back` — at the Duo's four sizes, what iOS draws on the real one while that runs (MockDots): the
///   inner display's pill or small dot, the cover's disc. A drawing; what makes way follows `-SillMicCase inuse`,
///   `-SillCameraCase inuse` and `-Sill.cameraPosition back`.
/// * `-SillCameraTapAt <s>[,<s>…]` — the mock's Share Camera turned on or off at those seconds, as the key row's Camera does,
///   its capture with it. The console's `picture:` lines say every place the picture's panel is laid out at.
/// * `-SillSettingsScrollArea 1` — with `-SillSettings 1`: each of Settings' scroll views outlined in
///   orange, so a still photo shows where a drag scrolls the rows (the whole screen in one column, out to
///   its edges; each page in the book pose); none where the rows fit without scrolling.
/// * `-SillSettingsSystemEdge 1` — with `-SillSettings 1`: Settings' scroll views keep iOS's own scroll
///   edge effect (iOS 26 and later), which the pane otherwise turns off on every edge
///   (`SettingsPane.Layout.systemEdgeEffectHidden`), so a photo shows what it does: on the 13-inch iPad's
///   sideways screen, drawn a quarter turn round (below), a blur over all but the last rows.
/// * `-SillSettingsCase <case>` — what the mock Mac's settings look like: `default` (Sill.app),
///   `cli`, `software`, `custom`, `vdproblem`, `vdstream`, `legacy`, `pending`, `timeout`,
///   `direct`, `directlink` (connected over it), `nodirect` (a host without it), `wired` or
///   `noroute`; and for the Away from home group, away from home: `remote` (through Tailscale,
///   48 ms, saved: "Paired"), `remoteinternet` or `remoteslow` (the slow-link callout); at home:
///   `remotepair` (over a plain door, not saved: Pair This iPad…), `remoteoff` (the footnote only)
///   or `noremote` (no kind 18: no group); pairing at home, a session over TLS: `paired`
///   (saved: "Paired", Remote Access on), `pairedoff` (the same with Remote Access off) or
///   `openpair` (not saved, on a Mac that lets any device in, Remote Access off: Pair This iPad…);
///   away from home and the link (docs/remote-bundle-plan.md): `away` (the away quality runs:
///   "Away: Low · Standard"), `awaymixed` (a device at home keeps the home quality), `awayhome` (at
///   home: the footnote says what runs away), `linkbehind` (the callout and its button), `linkmixed`
///   (the callout without one), `linklow` ("even at Low") and `linkstalled` (no callout: stalled is
///   the Mac's alone) (see `MockCatalog.SettingsCase`). The mock answers a pick after 0.35 s. The
///   session's route, the readout's last word: Wi-Fi, except `directlink` (Direct), `wired`
///   (Wired), `noroute` (none, as a connection whose path says nothing), and `remote`,
///   `remoteinternet`, `remoteslow` and the away and link cases but `awayhome` (none: the route line
///   under it says how instead).
/// * `-SillLinkLine behind` — the mock Mac reports this connection's link behind, whatever the
///   settings case: the stream screen's line shows (the panel closed; with it open, the callout).
/// * `-Sill.trackpadGestures 0` — not a harness argument either: this device's switch for
///   three-finger gestures (the Settings panel's last group, This iPad) off for one run, in the
///   normal app too. The mock Mac takes gestures (`WindowList.gestures` 1) in every settings case
///   but `legacy`, whose group then says to update Sill on the Mac.
/// * `-SillMockNativeTouch 2` — the mock Mac has native touch (`WindowList.nativeTouch`), so Touch Mode has its third choice;
///   with `-Sill.touchMode native` it is the one chosen; without, Direct Touch.
/// * `-SillBadgeWhy 1` — the card a tap on Touch Mode's badge opens is open as its row comes (TouchModeBadge).
/// * `-Sill.touchMode trackpad` — not a harness argument either: this device's Touch Mode (the Settings
///   panel's This iPad group, issue #178, TouchMode) at Trackpad for one run, in the normal app too: the
///   whole picture is the Mac's trackpad in every layout (the on-screen trackpad's surface laid over it,
///   which hands the Pencil and iPadOS's pointer on to the picture), this device's own arrow shows, and
///   the tour's picture card is "The Picture Is a Trackpad". Anything else is Direct Touch, as before.
/// * `-Sill.thumbnailHold 0.3` — not a harness argument either: how long a window's thumbnail is held
///   before its lights show and it can be dragged (ThumbnailHold, issue #113; the Settings panel's This
///   iPad group, 0.2 to 3 s, 0.5 s unless changed) held at 0.3 s for one run, in the normal app too (the
///   stepper's changes are saved for the next run; this one keeps 0.3). The console says
///   "thumbnails: hold 0.3 s" when a bar's thumbnails first read it and at each change.
/// * `-Sill.holdThenDrag 0` — not a harness argument either: this device's Hold, Then Drag (the Settings
///   panel's This iPad group, TouchHold, PR #292) off for one run, in the normal app too: the hold on the
///   picture right-clicks at once, as before, and the tour's picture card says only the right click.
///   On unless turned off (Noah, 2026-11-20): a finger held on the picture and then moved drags with the
///   left button, one lifted where it was pressed right-clicks at the lift, and the tour's picture card
///   says so; `-Sill.holdThenDrag 1` turns it on for one run where it was turned off.
///   `-SillSettingsScroll holddrag` starts the panel at its switch and footnote.
/// * `-Sill.shareClipboard 0` — not a harness argument either: this device's Share Clipboard (the
///   Settings panel's This iPad group) off for one run, in the normal app too; `-Sill.clipboardImages 1`
///   its Include Images on for one run (off unless turned on), in the normal app too. The mock Mac shares
///   its clipboard (`WindowList.clipboard` 2, text and images) in every settings case but `legacy`, whose
///   group then has no clipboard rows; `-SillMockClipboard 1` makes it a Mac that shares text alone (one
///   before images, or with its Include images off: no Include Images row). `-SillClipboardChip 1` offers the clipboard's chip over the mock's stream (as
///   after a copy on this device; it stays; `-SillMockMacName <name>` gives the mock Mac another name), and `-SillClipboardNote sent|long|notsent|pasted|sending|unreadable` shows a
///   Paste's note in its place and under the group's Paste (`pasted`: "Pasted on ‹Mac›.", the note
///   after ⌘V; docs/clipboard-plan.md).
/// * `-SillRecording count|starting|on|low` — the mock's recording of the stream (#284, docs/recording-plan.md;
///   no recorder runs): the count's "3", "Starting…", the light ("0:42 · 126 MB"), the light low on space ("1:42 ·
///   230 MB · 4 min left"), each over the picture and, with `-SillSettings 1`, as the row pinned at the top of
///   Settings; `-SillRecordingNote saved|parts|left|ended|space|failed|gaveup|nospace` the note after one, kept (over
///   the stream in the clipboard chip's corner, in Settings' top row, on the connect screen); `-SillSettingsScroll
///   recording` the panel at the This iPad group's recording rows (Start Recording, Record Sound, the footnote; the
///   mock Mac says `recordings` 1 in every settings case but `legacy`, whose footnote says it runs an older Sill;
///   `soundoff` dims Record Sound). Live (`-SillLive 1` or the normal app with `-SillConnect`): `-SillRecordFor S`
///   taps Start Recording 3 s after the stream screen shows and Stop S s after the light (the movie in the simulated
///   device's Documents/Sill Recordings; the console's "recording: …" lines say what happened), and
///   `-SillRecordingSpace <bytes>` is the free space the recording's space rule reads (in the normal app too).
/// * `-SillFilesHost off|old|none|gives` — files and photos (docs/files-plan.md): the mock Mac takes files
///   (`WindowList.files` 1) in every settings case but `legacy` and `cli`; this says its switch is off (0),
///   it is an older Sill (no `files`, a version: "update Sill"), it says nothing (the rows hidden), or it
///   also gives files (2). `-SillFiles preparing|offering|sending|finishing|saved|saved3|cancelled|refused|
///   lost|folder|ask` shows a transfer to the Mac in that state on the chip over the stream and on the
///   line under the Settings panel's Files rows (`ask`: a file shared into Sill, "Send ‹name› to ‹Mac›?");
///   `-SillFiles incoming|picking|receiving|received|received3|photosSaved|receiveStopped` a transfer from
///   the Mac (its question, Get Files waiting, the percentage, the end with Preview, Open and Save to Photos, Photos'
///   answer, a full device; `receivedmoved`: the file gone to Photos by the switch, no buttons; `receivedopen`: the
///   folder Open opens, over the stream, with three files made in it), the mock Mac then giving files (Get Files and the receiving switches show);
///   neither goes away by itself. `-SillSettingsScroll files` starts the panel at the Files rows.
/// * `-SillMacLocked 1|2|unlocking|view` — the mock Mac's screen is locked (1) or it is switched to another
///   user (2) (docs/locked-mac-plan.md): its list has no windows, apps or clipboard and says `locked` (and
///   `offConsole` for 2), its placeholder streams as the Desktop, the cover over the stream says why
///   (`LockedMac.title` and `detail`), and the Apps drawer and the Settings panel's header show the line
///   ("Mac mini is locked. Unlock it to see its windows."); `unlocking` shows the cover's "Unlocking…". A
///   live session against a locked test host (SILL_TEST_LOCKED=1, or SILL_TEST_LOCKED_FILE holding 1 or
///   2) shows the same. `view`: the off-console view (docs/off-console-plan.md): switched to another user, the
///   Mac showing this session anyway, its user's switch on: the mock's windows and picture as they are, no
///   cover, the line over the stream ("Your account’s own desktop, not this Mac’s screen. …"), the drawer's
///   and the Settings panel's line, Aa dimmed, no Menus button or Paste; a live session against a test host
///   with --off-console-view and SILL_TEST_LOCKED_FILE holding 2 shows the same.
/// * `-Sill.pasteRightAway 0` — not a harness argument either: this device's Paste on ‹Mac› Right Away
///   (the This iPad group, under Share Clipboard) off for one run, in the normal app too: a Paste's
///   receipt then presses no ⌘V on the Mac, and the chip, the note and the group's footnote say what
///   they said before paste right away ("Then press ⌘V there."). `-SillPasteDelay <s>` (DEBUG) sends
///   that ⌘V s seconds after the receipt instead of ClipboardPolicy.pasteDelay (0: right behind it),
///   for the race between it and the Mac's write of the text (docs/clipboard-plan.md, "Paste right
///   away").
/// * `-Sill.largerPicture 1` — not a harness argument either: this device's Larger Picture switch
///   (the Settings panel's This iPhone group; docs/larger-picture-plan.md) on for one run, in the
///   normal app too. A phone held upright then has, while a window streams, no thumbnails, the
///   picture's room down to the keyboard's estimated top less the rows (PhonePortraitLayout), and the
///   Menus button in row 1; with the Desktop or nothing streaming (`-SillActive desktop|none` in the
///   mock, whose default is a window) the usual arrangement, and the console's `larger picture: the
///   switch on, the Desktop streams: the standard arrangement` says so.
///   `-SillVideoSize 848x844` gives the mock's frame another shape (2800x1800 otherwise), so the
///   pane at the top of that room can be drawn as a window the Mac fitted to it, or a taller one.
///   `-SillLargerPictureToggle <s>[,<s>…]` switches it at those seconds after the stream screen
///   shows, as the Settings panel's switch does (saved; leave out `-Sill.largerPicture`, which would
///   hold it), so a live run shows the one new viewport each switch sends.
/// * `-Sill.pictureInPicture 1` — not a harness argument either: this device's Picture in Picture switch
///   (the Settings panel's This iPad group; docs/picture-in-picture-plan.md, #291) on for one run, in the
///   normal app too. `-SillPiPSupported 1|0` says iOS has Picture in Picture here, or not, for one run: the
///   switch shows (or not) whatever the simulator says, for the harness's photos (`-SillSettings 1
///   -SillSettingsScroll pip`); AVKit's own answer still decides whether a controller is made. In a live
///   session (the normal app with `-SillConnect`, or `-SillLive 1`), with the switch on:
///   `-SillPiPStartAt <s>` starts Picture in Picture s seconds after the picture is first offered, as iOS
///   starts it as Sill leaves (a stand-in for leaving, which a test cannot do: then `xcrun simctl launch
///   UDID com.apple.Preferences` sends Sill to the background and `xcrun simctl launch UDID me.saffer.sill`
///   brings it back); `-SillPiPPauseAt <s>[,<s>…]` presses the window's pause or play button at those
///   seconds after it started; `-SillPiPLockAt <s>` locks the device then, as iOS says it (protected data
///   going away); `-SillPiPSession active|inactive` holds the app's audio session active while the picture
///   is offered or shows (a device's default), or never (the simulator's). The console's `pip:` lines say
///   what happened ("pip: offered …", "pip: playing (iOS starts Picture in Picture)", "pip: stopping: …").
/// * `-SillAXDump <s>` — `s` seconds after the stream screen shows, and after the connect screen
///   shows, the console lists its accessibility elements in the order the accessibility tree hands
///   them to VoiceOver ("ax: 1 Open the app list (33,463 55×50)"). SwiftUI builds that tree only for
///   an assistive technology: on a private simulator, `xcrun simctl spawn UDID defaults write
///   com.apple.Accessibility ApplicationAccessibilityEnabled -bool true` first. In the mock and the
///   normal app. Each line ends in the element's custom actions ("actions “Copy”").
///   `-SillAXAction '<label>|<action>'`, with it: half a second after the dump, the custom action of
///   that name on the first element whose label begins with that label, as VoiceOver's actions do
///   it, then what the clipboard holds ("ax: performed “Copy” on “Sill version 0.6.2, build 1400”:
///   true; the clipboard holds “Sill 0.6.2 (1400)”"): a private simulator only (it writes that
///   simulator's clipboard, and Simulator.app, while it runs, can share it with the Mac's).
/// * `-SillScreenReport <word>` — once the mock's screen has come to rest, what is on it (each accessibility element's
///   words, kind and place, the scroll views, the safe area) in tmp/screen-report.json, for the sweep's photos
///   (ScreenReport; the same `defaults write` as above first, else it has no elements); `-SillScreenReportAfter S` not
///   before S seconds.
/// * `-SillAppVersion <v>` and `-SillAppBuild <b>` — the version label at the bottom of the connect
///   screen and of the Settings panel (VersionLabel.shown) shows these instead of the bundle's
///   CFBundleShortVersionString and CFBundleVersion (an empty one: as if the bundle had none), so a
///   photo shows a long version or a missing one without another build. The label alone: the hello
///   still says the bundle's. In the mock and the normal app.
/// * `-SillVoiceOver 1` — the Settings panel acts as if VoiceOver were on: the This iPad group's
///   footnote says VoiceOver keeps three fingers and its rows do the gestures instead (they are
///   accessibility actions whether or not it is on).
/// * `-SillScanOverlay 1` — the stream screen under Pair This iPad…'s overlay (a drawn viewfinder).
///   `-SillOverlayLine asking|shown|openonmac|locked|noanswer`: the line under its title over a
///   session at home that speaks TLS, as the Mac's answer to the overlay's ask sets it
///   (DiscoveryPolicy.overlayLine; the mock never asks). Under `-SillLive 1` the overlay opens over
///   the live session as soon as it connects, and asks its Mac as Pair This iPad… does.
/// * `-SillNoAutoDesktop 1` — (also in the normal app) the device never picks the Desktop by
///   itself: a live gate's session streams nothing, so no host encodes while it runs.
/// * `-SillMacMenu <case>` — the mock Mac's menus (docs/menu-bar-plan.md §7.8; see
///   `MockCatalog.MenuCase`): `code` (the default: VS Code's ten, File with shortcuts, sections, a ✓,
///   a disabled item and Open Recent ▸, Code › Settings ▸ Themes ▸ three deep, View › Appearance
///   with a mixed mark), `blender` (Blender and Window), `long` (a Window menu of 300 windows, and a
///   History of 600: 500 rows and "100 more on the Mac"), `stale` (every menu disabled under "Code
///   isn’t responding."), `noaccess` (the Accessibility note, no menus), `none` (no Menus button),
///   `slow` (each menu answered after 1.5 s, UIKit's placeholder meanwhile), `timeout` (never
///   answered: "Mac mini didn’t answer. Open the menu again." after 4 s) or `refuse` (every choice
///   refused). The mock answers a menu and a choice 0.2 s after it is asked. Ignored with
///   `-SillLive 1`, whose session has the Mac's own menus.
/// * `-SillMenusOpen 1` — the Menus button's pull-down opens after launch, as a tap opens it
///   (`performPrimaryAction`, iOS 17.4); `-SillMenusOpen 'File'` or `'Code/Settings'` opens it on
///   that menu's own items instead, each level fetched on the way as a tap on it would fetch it;
///   `-SillMenusAt <s>` opens it `s` seconds after the button shows (not 0.8), and
///   `-SillMenusCloseAfter <s>` dismisses it `s` seconds later, as a tap outside it would.
///   `-SillMenuPress 'File/Save'` chooses that item once the first top level is in, as a tap would
///   (the menus on the way fetched, the kind 25 sent). Both run once per launch, in the normal app
///   and under `-SillLive 1` too, but only on the mock's menus or the test app's: against a
///   synthetic host started with SILL_TEST_MENU_PID, dialled by `-SillConnect` to a loopback
///   address, whose window list gives no version and whose top level is menufixture's
///   (`-SillMenuPress 'Probe/Set Label A'`; `StreamClient.menuHarnessRefusal`). Against anything
///   else they print "refused" and open and choose nothing: on a real Mac a choice would be made in
///   whatever app it streams. A headless run cannot tap; these stand in for the taps.
/// * The iPad's menu bar (iPadOS 26), in the normal app too: `-SillMenuBarLayout perMenu|replace|one`
///   (where the Mac's menus go, the plan's Q1, for one run), `-SillMenuDump 1` (the main menu's
///   root after each build, on the console), `-SillMenuBuildTwice 1` (the insertion made twice in
///   one build: the second inserts nothing), `-SillMenuNoView 1` (View removed before the
///   insertion) and `-SillSecondWindow 1` (a second window opens 2 s after launch: with two, the bar
///   gets none of the Mac's menus). The console's "menus: …" and "menubar: …" lines say what
///   happened.
/// * `-SillWindowFrontAt <s>[,<s>…]` — with `-SillSecondWindow 1`, in the normal app: at each of these seconds the
///   Sill window that is out of sight comes to the front, as a person switching windows brings it. The console's
///   "window: …" lines say what each window's session does (WindowSessionPolicy, issue #359).
/// * `-SillPointer <state>` — the pointer sprite in one of docs/pointer-visibility-plan.md's states,
///   over the mock's 2800×1800 frame, drawn as a dim rectangle so a photo shows where the frame is
///   (the mock never streams): `mac@0.40,0.30` (the Mac has the pointer, over the stream: its arrow
///   in every layout), `device@0.62,0.55` (this device's trackpad: its arrow in portrait only),
///   `hidden` (the Mac has it, off the stream: none) or `pencil@0.50,0.50` (this device's Pencil:
///   none, unless `-SillPencilPointer 1`, Q2's flip, draws it in every layout), or `pen@0.50,0.50`
///   (the Pencil hovering as a pen: its arrow in every layout). Ignored with
///   `-SillLive 1`, whose session shows the real thing.
/// * `-SillZoom 'S@X,Y[; T S@X,Y …]'` — the picture's pinch zoom (StreamZoom, issue #65), in the mock
///   and live, and in the normal app: at T seconds (1 without one) one pinch step of factor S about that
///   fraction of the picture's pane (its middle without one), then the lift's settle: `2.5@0.3,0.4; 3
///   0.1` zooms in, then pinches all the way out. The console's "harness: -SillZoom …" line gives the
///   zoom.
/// * `-SillDesktopTapAt <s>[,<s>…]` — live: the Desktop button tapped at those seconds, as a finger does (on a
///   Mac of two stops or more, with the Desktop streaming, its next stop; full screen's gate shows a hide keeping
///   it). The console says "harness: the Desktop button tapped at … (it read …)".
/// * `-SillMockHardware 1` — an iPhone's Dynamic Island (where the fake safe area puts the sensor
///   housing), rounded corners and home indicator drawn over the fake screen (MockHardware), for photos of
///   where full screen's hidden picture goes; and Sill has that island for its style around the camera (CameraIsland;
///   `-SillCameraCorner` chooses the style). `-SillIsland trailing|busy|none`: on the other side, with an app's thing on
///   it, or no island. On a real screen (`-SillLayout device`) it is what iOS reports, and the console says `island: …`.
/// * `-SillTouchPad 1` — the touch controller shown whatever its switch says, and the picture and the trackpad
///   without their touches as with it on (TouchPadLayer; docs/game-controller-plan.md §10), and `-SillTouchPadDemo 1` with the left stick pushed up and
///   right and A and RT held, so a photo shows the controls lit (`2` the D-pad and R3, `3` a finger on its trackpad, `4` one just landed there;
///   `-SillTouchPadPane drawn` the trackpad's pane as before iOS 26). `-Sill.touchControllerTrackpad 0`:
///   without its trackpad. `-SillTouchPadNote STATE` stands in for the Mac's word on
///   why no game has the controller (PadStatus.State: `off`, `notReady`, `unpaired`, `full`, `locked`, `offConsole`; or
///   `update`), on the controller and under its switch. `-SillTouchPadSide row|stacked|lowest`: how low it goes on its
///   side (TouchPadLayout.Side), `row` without it. `-SillTouchPadWay up|upright|right|downright|down|downleft|left|upleft`: that way
///   of its D-pad held.
/// * `-SillPads 0|1|2` — Settings' Connected Controllers as with that many real controllers (PadsDemo): made up, nothing connected or
///   sent.
/// * `-SillPadDemo 1` — with `-Sill.gameController 1`: a controller of GameController's own making (hidden), handed to
///   Sill as a real one is, with A, RB, the right trigger and the left stick held (PadStandIn).
/// * `-SillFullScreen 1` — full screen (docs/full-screen-plan.md): Sill's controls hidden from the start, the
///   picture in the screen's room, in the mock and live, and in the normal app. With it,
///   `-SillFullScreenReveal P` catches the swipe in from the left edge P of the way (0…1), so the preview of the
///   controls coming in can be photographed. `-SillFullScreenHint 1` shows the hint every time the controls
///   hide (`hold`: and keeps it up, for a photo; with `-SillFullScreen 1` from the start; `refused`: the card of a
///   Settings › Full Screen that hid nothing instead, kept up over the shown controls).
///   `-SillFullScreenRoom screen|housing|safe` sets where the hidden picture goes (FullScreenPolicy.Room;
///   `housing`, clear of the sensor housing and down under the home indicator, is the default).
///   `-SillFullScreenToggle <s>[,<s>…]` hides or shows the controls at those seconds after the stream screen
///   shows, as Settings › Full Screen and the swipe in do (only while a hide may start: something open, or
///   nothing streaming, keeps them); `-SillFullScreenSwipe <s>[,<s>…]` plays a swipe in at those seconds (its
///   progress in steps, then its lift), `-SillFullScreenTakeBack <s>[,<s>…]` one taken back (in 60 % of the
///   width, then lifted moving back, so it springs back), and `-SillRevealSlow F` makes the swipe in's own
///   animations F times slower (1 to 50), for photos of them mid-way; `-SillShakeAt <s>[,<s>…]` a shake (the
///   window's notification, which Shake to Show Controls, `-Sill.shakeToShowControls 0`, turns off). The
///   console says "full screen: hidden by …" and "full screen: shown by …", and in a Debug build every touch the
///   swipe in judged at the left edge, "reveal: …" with its numbers (RevealEdgePan), and each lift's travel,
///   speed and verdict.
/// * `-SillInputScript '<t> <step>; …'` — with `-SillLive 1` only: input for the simulator gates,
///   which have no finger (`InputScript`): `t` is seconds since the session's first window list, and
///   a step is `down`, `pad DX,DY`, `lift`, `click` or `padscroll DX,DY` on the portrait pad, `tap
///   X,Y` (a frame fraction) or `drag DX,DY` on the stream, `key USAGE` (a hardware key), `type TEXT`
///   (the on-screen keyboard's typing) or `row USAGE` (a key of the portrait key row), `esc [MODS]`,
///   `scroll DX,DY`, `wheel DX,DY`, `keyboard
///   attach|detach`, `orient landscape|portrait`, or `pen hover|down|move|up,X,Y[,P[,ALT,AZ]]` and
///   `pen away` (an Apple Pencil over the stream; InputScript has them all). The console says
///   "input script: …" at each.
///   It runs only when the session was dialled by `-SillConnect` to a loopback address and the
///   host's first window list has no version
///   (Sill.app's always has, and would post the input to this Mac): else "input script: refused:
///   …" and nothing is sent. Point it only at `--synthetic` hosts.
/// * `-SillSettingsScript '<t> <step>; …'` — the Settings panel's controls for the simulator gates,
///   in the normal app too: `set K=V[,K=V]` (a control's change), `suggestion` (the link
///   callout's button), `paste TEXT` (the clipboard's Paste with TEXT, as the system's Paste control
///   hands it over, and with Paste on ‹Mac› Right Away on the ⌘V after its receipt) or `disconnect`
///   (the panel's Disconnect: with tiles on, the fresh keyframe first), `t` seconds after the
///   session's first window list, under `-SillInputScript`'s guard (a session dialled to a loopback
///   address whose host sends no version: never Sill.app).
///   The console says "settings script: …" (`SettingsScript`).
/// * `-SillMoveHomeTest to:HOST:PORT|refused|other:PORT` — with `-SillDialSaved 1`: a second after the
///   remote session's first window list, its saved Mac is listed as a network row with its Mac ID
///   (named "‹Mac› (home test)", so Sill.app's own row on this Mac never hides it) at a home door that
///   speaks TLS, so the move home runs for real against `SillHost --synthetic --remote --pairing`
///   with SILL_TEST_REMOTE_ORIGIN=vpn (one identity for both doors, SILL_TEST_REMOTE_DIR), dialed
///   pinned to the saved Mac's key, never plain: `to:` the host's home door, `refused` port 1 of the
///   remote session's host (each try fails), `other:` another synthetic host (another launch, or
///   another key). `-SillDialSaved remotely` dials the first saved Mac as Connect Remotely does (a
///   session that never moves home). The console says "remote: …".
/// * `-SillConnectCase <case>` — show the connect screen instead, in a discovery state: `looking`,
///   `hint` (nothing listed: the hint and Search Nearby), `nearby` (a Wi-Fi row and Direct
///   rows), `methods` (a row ending in each word: Wired, Wi-Fi, none, Direct, and long names) or
///   `denied` (Local Network access denied: the status says what to do, no hint); `update` (a Mac
///   refused this version: "Update Sill on your iPad to keep using Mac mini. It needs version 1.2
///   or later." as the status line above a Wi‑Fi row, and "Update Sill in the App Store" under it
///   when `-SillAppStoreURL https://apps.apple.com/app/id000000000` gives the link an address) or
///   `notice` (a goodbye reason this build does not know: the Mac's two-line message, no link);
///   or remote access's: `remote` (Remote rows), `addmac`, `addcode`, `addcodeerror`, `pairing`,
///   `remotedial`, `remotefail` (with `-SillRemoteFailure vpnoff|timeout|timeoutip|nocellular|refused|dns|
///   wrongmac|revoked|notsill|noaddress|gaveup|quit|removed|remoteoff`; under vpnoff, timeout, timeoutip,
///   nocellular, refused and notsill the line that says which way the dial went, with Copy, #525), `camera` (refused), `externalpair`
///   (an outside link's confirmation) or `addaddress` (a saved Mac's Add an Address card over its
///   Remote rows; `-SillAddressProblem address|zone|notkeepable|alreadydialed|full|missing` gives
///   it a problem line, `-SillAddressAdded 1` the added one); or pairing at home's
///   (docs/home-pairing-plan.md §7.9): `homerows` (a saved Wi-Fi row, "Not paired", an unpaired
///   "Wired" over the cable, a Wired row through a USB Ethernet adapter reading "Not paired", an
///   open door's row reading "Not paired", "Update Sill", and long names), `homeasking` (a tap's ask: "Pairing with Mac mini…", the row
///   lit), `homecard` (the home card, scanning), `homecode` (its typed path), `homecodeerror` (a
///   wrong code), `homelocked`, `homeopenonmac`, `homerevoked`, `homecabledone`, `homeolder` (a tap
///   on an "Update Sill" row) or `pairingrequired`; or `asleep` (issue #69: a saved Mac's row stays
///   listed and the automatic reconnect's dials of it have not connected: "Mac mini isn’t answering.
///   It may be asleep. Sill keeps trying, or tap it to try now."); or `tiles` (issue #116: the Macs as
///   tiles, six of them in Home, Work and Other: the Mac mini twice, its Wired row taken for it by its
///   name and its Remote row, showing its one picture (ConnectionList.tileMac), two more saved Macs with
///   a picture each, and two with the placeholder, the Office iMac (not saved) and the Mac mini (2) (no
///   picture kept); the mock's groups unless `-Sill.macGroups` gives others, and its pictures 208×132
///   unless `-SillVideoSize WxH` gives them that shape, 320 pt wide as a session's end keeps them); or `names`
///   (docs/names-plan.md: this device's names for four saved Macs, shown on the proven rows only, a row taken by
///   its name alone and an unsaved Mac keeping theirs; `-Sill.macNicknames '<JSON>'` gives others).
///   Ignored with `-SillLive 1`. The
///   mock never browses; Search Nearby and a row's tap only change what it shows (see
///   `MockCatalog.ConnectCase`).
/// * `-SillBrowserFail N` — in the normal app and under `-SillLive 1`: each of the first N network
///   browsers is reported failed with kDNSServiceErr_DefunctConnection (-65569) half a second after it
///   starts, as iOS reports a suspended app's, so the browser is made again after 1, 2, 4… s
///   (DiscoveryPolicy.rebuildBrowser): the simulator's browsers use the Mac's own mDNSResponder, which
///   never makes an app's connection defunct. The console says what happened ("browser: …"; the return
///   from the background makes the network browser again too, and the nearby one if it runs, "browser:
///   rebuilt … (back from the background)"), and the automatic reconnect its dials ("reconnect: …").
/// * `-SillLayerFail <s>[,<s>…]` — in the normal app and under `-SillLive 1`: at each of these seconds
///   after the launch's first picture, a frame that cannot decode goes onto the display layer, so the
///   picture's recovery runs for real (issue #101): the layer's own notification, the flush, the one
///   ask for a keyframe (kind 44, KeyframeRecovery; a repeat within 10 s waits 4, 8, 16, then 32 s
///   from the last ask, "the ask waits N s for the spacing") and the Mac's keyframe. The console says what happened
///   ("display: the picture was interrupted …", "keyframe: … asked the Mac for a keyframe", "display:
///   the picture is back, N ms after it was interrupted"), and the host "Keyframe for ‹device›: its
///   picture was interrupted." A synthetic host with `SILL_TEST_STILL_AFTER=<s>` stands in for a
///   still window, whose picture comes back only through that ask; with `SILL_TEST_KEYFRAME_IGNORE=<n>`
///   it ignores the first n asks, as a Mac from before kind 44 ignores every one, and the device asks
///   again once its keyframe is overdue ("keyframe: no keyframe 4.0 s after the last ask; asked
///   again").
/// * `-SillKeyframeLost <n>` — with `-SillLayerFail`: the first n keyframes that end a wait after an
///   interruption are thrown away by the layer's flush, as though the layer still read failed when they
///   came (as it can while another app holds the decoder): the console's "flushed with the keyframe it
///   waited for", the picture counted back and lost again, and the next ask a repeat's 4 s later.
/// * Pairing at home, in the normal app and under `-SillLive 1` (§7.9): `-SillServiceType
///   _silltest._tcp` (the browsers look for that type: a test host registered with
///   SILL_TEST_SERVICE_TYPE is a real row, and no real Mac is; the Debug build's Info.plist
///   declares it); `-SillHomeDoor paired|open|plain` (what a `-SillConnect` address counts as: an
///   address has no TXT record; `paired` is the one saved Mac when exactly one is saved, else an
///   unsaved Mac whose door asks for pairing); `-SillForgetHomeTLS 1` (dial an older Sill.app
///   plainly again); `-SillCableTest 1` (this device's path counts as the USB cable for the ask);
///   and for the gates, which drive no UI: `-SillTapRow <name prefix>` (taps that row once, as soon
///   as it is listed), `-SillHomeCode <digits>` and `-SillHomeLink <sill://pair…>` (typed into, or
///   scanned by, the home card once the Mac shows its code), `-SillOverlayCode <digits>` (Pair This
///   iPad… with that code, once, over a session at home over TLS).
/// * Real pairing, in the normal app and under `-SillLive 1` (not the mock): `-SillPairURL
///   '<sill://pair…>'` pairs with that link at launch, without the confirmation, at the link's own
///   addresses only, as Add a Mac… does (a link with none, a home-only one, pairs nothing): a
///   confirmed link tries the home rows first, which the gates reach with `-SillTapRow` and
///   `-SillHomeLink` above; `-SillPairCode
///   <12 digits> -SillPairAddress host:port` the typed path; `-SillDialSaved 1` dials the first
///   saved Mac as a tap on its Remote row would; `-SillForgetMacs 1` clears the saved Macs and
///   this device's key; `-SillDeviceKeySE 1` makes and uses a Secure Enclave device key under its
///   own tag (R0-a: a real device only, the simulator has no Secure Enclave);
///   `-Sill.savedMacs '<JSON>'` seeds the saved Macs for one run (never written; `'[]'` empties);
///   `-SillRemoteRoute vpn|internet` makes a remote session to a test host on loopback count as
///   one through Tailscale or over the internet (the 60 fps request, the slow-link callout), and
///   `-SillScreenFPS 120` makes the simulator's screen count as a 120 Hz one (also in the mock: High
///   Frame Rate Away's row shows, and with `-Sill.highFrameRateAway 1`, this device's own switch, not a
///   harness argument, the mock's away and link cases stream at 120; `-SillFrameRate <fps>` is the mock
///   Mac's Frame Rate, for photos of its row.
/// * `-Sill.directWirelessMacs '("Mac mini")'` — not a harness argument either: the device's saved
///   memory of Macs seen with Direct Wireless on, which a launch argument sets for one run (`'()'`
///   empties it), in the normal app and under `-SillLive 1`. Unlike `-Sill.savedMacs`, what the
///   run learns is still saved.
/// * `-Sill.connectionStyle tiles|list` and `-Sill.macGroups '{"HOMEPAIRING6":"Home"}'` — not harness
///   arguments either: the connect screen's arrangement and the saved Macs' groups (ConnectionList),
///   by Mac ID, for one run, in the mock, under `-SillLive 1` and in the normal app. Without either, and
///   with nothing stored, the arrangement is tiles, the default since 2026-10-27
///   (ConnectionList.defaultStyle); `-Sill.connectionStyle list` shows the list as main did by default.
///   `-Sill.macGroups` writes nothing back (`'{}'` empties). A launch argument outranks what the app
///   saves, so under `-Sill.connectionStyle` the switch beside the title changes nothing until the next
///   run: to try the switch, write the default instead (with Sill not running, `plutil -replace
///   Sill.connectionStyle -string list "$(xcrun simctl get_app_container <udid> me.saffer.sill
///   data)/Library/Preferences/me.saffer.sill.plist"`; a `simctl spawn … defaults write` never reaches
///   the app), or let `-SillStyleToggleAt <s>[,<s>…]` toggle it at
///   those seconds after the connect screen shows, as the switch does (it stores the choice; the
///   console says "connect: tiles → list at 4.0 s, …", and "connect: tiles (Sill.connectionStyle unset)"
///   as each connect screen shows). With tiles, a saved Mac's session that ends keeps its picture in
///   Library/Caches/SillPreviews (none is taken while the list shows, which hides the kept ones and keeps
///   their files until tiles come back: ConnectionList.previewPlan, StreamClient.syncPreviews): the session's
///   last keyframe, decoded (KeyframePicture), never a snapshot of the screen, and Disconnect asks the
///   Mac for a fresh one first (kind 44, every Mac) and waits up to 300 ms for it; the console's `tiles:`
///   lines say what came of it.
/// * Versions, in the normal app too: `-SillHelloVersion <v>` is the version this device's hello
///   (kind 23) gives, for a host's device floor under test (`SILL_TEST_MIN_DEVICE_VERSION`);
///   `-SillAppStoreURL <https url>` is the App Store link's address while SillLinks has none.
/// * The first-run tour (TourPolicy, TourOverlay), in the mock, under `-SillLive 1` and in the
///   normal app. Without one of these no Debug build ever shows it by itself, so every other photo
///   and live test looks as it did; Release and TestFlight builds always follow its rule.
///   `-SillTourState fresh|landscape|done|skipped|upgrade|saved` turns the automatic tour on: `fresh` is
///   a fresh install (the basics owed, What's New not), `landscape` the sideways basics seen (an upright
///   size shows the laptop card), `done` all of it, `skipped` Skip tapped, `upgrade` a device that saw
///   0.6's whole tour (What's New alone owed), each for this run only and never written; `saved`
///   reads and writes `Sill.tourSeen`, `Sill.tourSkipped` and `Sill.tourVersion`, as a Release build
///   does: an older tour version's memory is read once as this one has it and stored with it
///   (TourPolicy.upgraded, the console's "tour: memory of … read as version 4's"). Without `saved` no
///   Debug build writes `Sill.tourVersion`, so none uses up the What's New that a TestFlight or App
///   Store build shows once. In the mock the picture counts from launch. Each card's rows, and what
///   they looked at (TourFeatures), are a "tour: card …" line. `-SillTour
///   touch|bar|settings|laptop` starts the tour
///   at that step as Take the Tour shows it (the layout's basics, from that one; a step the layout
///   lacks starts at the first), and `-SillTour whatsNew` What's New as Settings › What's New shows
///   it, with no beat, at the first picture. Stand-ins for what the
///   gates may not do: `-SillTourPress next@S|skip@S` presses Next (Done on the last card) S
///   seconds after each card appears, or Skip once; `-SillTourActivityAt S` is a touch S seconds
///   after the picture of the app run's first session (the automatic reconnect's session after
///   it gets none); `-SillTakeTourAt S` opens the Settings panel S seconds after the picture and
///   presses its Take the Tour a second later; `-SillTourVoiceOver 1` gives the run and its words
///   as under VoiceOver. The console says what happened ("tour: …"). `-SillTourMac new|old` is a Mac with all of 0.8's (the
///   camera, the microphone, its files, games, its own keys) or none, to the words of both tours.
/// * The Settings Tour (SettingsTourPolicy, SettingsTourOverlay), with `-SillSettings 1`: `-SillSettingsTour offer` shows the
///   offer at the top of Settings' first screen, whatever is stored, and writes nothing; a card's name (`favorites`, `calls`,
///   `keyRow`, `laptop`, `clipboard`, `games`, `files`, `unlock`, `away`, `skipped`; `start` the first) begins the tour there as
///   Settings opens, where this Mac and this device have it; `saved`, in the normal app, offers and stores as a Release build does.
///   `-SillSetupSkipped touch,keyboard,sound,desktop,icon,camera` is what the setup's Not Now left. Without the first no Debug
///   build offers it.
/// * `-SillOrientation landscape|portrait` — the normal app only: asks the window scene for that
///   orientation at launch (a phone simulator sideways, with its real safe areas). The Duo's inner
///   display refuses it (UISceneErrorDomain 101): fold and turn its simulator with Tests/duorig.
/// * The Mac's sound (docs/audio-plan.md §7.8): the Settings panel's two switches, Send Audio (the
///   Mac's, for every device) and Mute right under it (this device's own). In the mock: `-SillSound
///   on|muted|off|failed` makes the mock Mac send its sound and this device play it or have it muted (Mute off or
///   on; the mock plays nothing), or send none, Send Audio off or macOS never answering (the key row's Sound, SoundKey;
///   `-SillSoundTapAt <s>[,<s>…]` taps it, `-SillSoundOffAt <s>` turns Send Audio off as another device would), and `-SillSettingsCase sound|soundoff|soundnote|nosound` the Send
///   Audio row on, off, on with the Mac's note (why no sound comes), or a Mac without sound (the row
///   disabled, "Update Sill…", no Mute). In the normal app and under `-SillLive 1`: `-SillSoundSink
///   manual|device` (the engine renders offline and opens no output device, the simulator's default
///   in every build, or it plays to the output; `device` in the simulator plays through the Mac's
///   speakers: never in a gate), `-SillSoundVolume 0` (the player's volume, a second guard),
///   `-SillSoundToggle <s>[,<s>…]` (Mute flipped at those seconds after the stream screen shows, as
///   a tap on the switch would) and `-SillSoundSwitchAt <s>` (Mute on, then off a second later);
///   `-SillSettingsScript`'s `set sendAudio=1` is the Send Audio switch. The console's "audio: …"
///   lines say what happened: the format, the engine and its latencies, a line a second while sound
///   plays (how far it trails the picture, the need, late packets, the error, frames added and
///   dropped, jumps, duplicates), and in manual rendering where each click of a synthetic host's test
///   tone was heard, against where it was placed and when it was due.
/// * HDR: `-SillHDRScreen 1` says this screen shows HDR for one run (the simulator's shows
///   none; the hello then says so too), and `-SillSettingsCase hdroff|hdron|hdrother|hdrnovd|hdrbehind` the Mac's
///   settings with it (MockCatalog); `hdrbehind` without `-SillSettings 1` shows the notice over the stream.
/// * The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md): `-SillSettingsCase
///   vdesk|vdeskon|vdeskunpaired|vdeskunavailable` its switch off, on and shown at 1218 × 800, 60 Hz, on a
///   session the Mac does not say is paired (disabled), or where the Mac cannot make it (disabled, the
///   Mac's note), with `-SillSettingsScroll vdesk` at its row; `-SillDesktopDisplays 3,3,v` the last
///   stop the Virtual Desktop (the button's dashed screen over "Virtual"). Open Apps on the Virtual Desktop
///   (2026-11-29): its row under the switch in each of those cases (on, disabled while the Virtual Desktop is
///   off), and `-SillSettingsCase vdeskappsoff` the Virtual Desktop on and shown, the row off.
///
/// A fake screen too wide for the simulator but fitting on its side (1133×744 on an iPad Pro 13"
/// held upright) is drawn a quarter turn clockwise: rotate the screenshot back
/// (`sips -r 270 shot.png`). Touches follow the rotation. Turned so that it fills the simulator (the
/// 13-inch iPad's own 1376×1032 on it), a scroll view as wide as the fake screen lies along the
/// simulator's top and bottom edges, and iOS 26's scroll edge effect blurred Settings' from its top down
/// over nearly its whole height (2026-11-24, docs/steps/2026-11-18-settings-pane.md): the harness's
/// alone, not the mini's 1133×744 turned, nor right to left (turned the other way). Settings turns the
/// system's effect off on its scroll views (`-SillSettingsSystemEdge 1` keeps it). One that fits neither way (the Duo's
/// 710×1000 on an iPhone) is drawn scaled down to fit, upright or turned, whichever is larger
/// (`Fit`); only the drawing shrinks, the stream screen still lays out at the fake size, and the
/// console says so ("harness: 710x1000 drawn at 0.62"). A fake screen that reaches into the
/// simulator's own safe area (a phone's whole container on that phone: 440x894 on an iPhone 18 Pro
/// Max, 402x812 on an 18 Pro) passes the stream screen the simulator's bottom inset, which it
/// ignores, so the trackpad runs past the fake screen's bottom edge: photograph such a size on a
/// larger simulator, or in the normal app.
///
/// Console lines for the gates, in the harness and the normal app alike: `viewport: 386×241 pt,
/// scale off, 60 fps` for each viewport the stream screen sends the Mac (StreamScreen); on a phone
/// held upright `trackpad: 412×389 pt, vertical span 257.5 pt` whenever the pad or its span changes,
/// and `keyboard: up, 320 pt tall, its top at 574 pt in the stream screen; the key row ends 10 pt
/// above it, …` each time the software keyboard moves (PortraitStreamScreen); `keyboard frame: top
/// 455.5, 495.5 pt tall` (or `none`) each time UIKit reports the keyboard elsewhere
/// (KeyboardFrameMonitor); and on the Duo's inner display upright `keyboard: the row 500–551 (51 pt): the
/// glass at 555, 59 pt under the fold's edge at 496 (read: 0,555 669×396; reported 455.5)`, under a tall
/// keyboard `keyboard: the toggle at 14,395 (44 pt): …`, `keyboard: nothing yet (a reading on its way)`,
/// or `keyboard: none`, as the key row or the toggle stands in for the rows and goes (#215), with the
/// monitor's `keyboard: looked: …`, `keyboard: assumed …`, `keyboard: reload …`, `keyboard: read …` and
/// `keyboard: remembered: …` lines that say where each reading came from.
///
/// Launch arguments land in `NSArgumentDomain`, which is not persisted, so a normal launch is
/// exactly the app it was before. None of this is built in Release.
///
/// The fake screen is a fixed frame centred on black with a 1 pt #333 ring so its bounds are
/// visible in a screenshot. The ring sits *outside* the frame, so the interior is exactly W×H.
/// The container ignores the safe area, and since the frame is centred and smaller than the
/// device's safe area, the iPad's own insets never reach `StreamScreen`: the fake screen behaves
/// like a device screen with zero insets.
/// DEBUG `-SillMockHardware 1` (ContentView's contract): the parts of an iPhone the fake screen does not
/// have, drawn over it for full screen's photos (docs/full-screen-plan.md, open question 5): the Dynamic Island
/// (`island`, as iOS reports an iPhone 17's: 125.3×36.7 pt, 14 from the edge where the safe area is 62, 11 where it is
/// 59) on the side the fake safe area says the sensor housing is (its top inset
/// upright, its left inset sideways, its right one with `-SillIsland trailing`), the display's rounded corners (55 pt, the clip), and the home indicator
/// (134×5 pt, 8 pt from the bottom). Nothing here touches the stream screen's own layout.
struct MockHardware: View {
    let size: CGSize
    let insets: EdgeInsets?
    static let wanted = UserDefaults.standard.bool(forKey: "SillMockHardware")
    static let cornerRadius: CGFloat = 55

    /// The island of the fake screen, which the style around the camera goes round (DuoEnvironment.island); nil without
    /// `-SillMockHardware 1` and with `-SillIsland none`. `-SillIsland busy`: an app has something on it.
    static func island(_ size: CGSize, _ insets: EdgeInsets?) -> CameraIsland? {
        let asked = UserDefaults.standard.string(forKey: "SillIsland")
        guard wanted, let insets, asked != "none" else { return nil }
        let edge: CameraIsland.Edge = size.height > size.width ? .top : asked == "trailing" ? .trailing : .leading
        let inset = edge == .top ? insets.top : edge == .leading ? insets.leading : insets.trailing
        return inset > 55 ? .standIn(inset: inset, edge: edge, size: size, busy: asked == "busy") : nil
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let island = Self.island(size, insets) {
                // With an app's thing on it, 52 longer at each end upright, 28 sideways (Apple's figures).
                let more: CGFloat = island.busy ? (island.edge == .top ? 52 : 28) : 0
                let frame = island.frame.insetBy(dx: island.edge == .top ? -more : 0, dy: island.edge == .top ? 0 : -more)
                Capsule().fill(Color.black)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
            Capsule().fill(Color.white.opacity(0.85))
                .frame(width: 134, height: 5)
                .offset(x: (size.width - 134) / 2, y: size.height - 8 - 5)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The fake screen's clip: the display's rounded corners with the mock hardware, else the plain clip the
    /// harness always had (so every photo without it is pixel for pixel as before).
    struct Clip: ViewModifier {
        @ViewBuilder func body(content: Content) -> some View {
            if MockHardware.wanted {
                content.clipShape(RoundedRectangle(cornerRadius: MockHardware.cornerRadius, style: .continuous))
            } else {
                content.clipped()
            }
        }
    }
}

/// DEBUG `-SillMockDots microphone|front|back` (ContentView's contract): what iOS 27.3 draws on the real iPhone Duo with its status
/// bar hidden while the microphone, the front or the back camera runs, which no simulator draws. On the inner display the front
/// camera's black pill (`DuoPosture.standInCamera`) or the small dot in the corner; on the cover the disc at its camera
/// (CameraCorner.disc, without its margin). Places from Noah's screenshots (2026-12-23). A drawing for photos: nothing here
/// touches the stream screen's own layout.
struct MockDots: View {
    let runs: String
    let size: CGSize
    let duo: DuoEnvironment
    static let wanted = UserDefaults.standard.string(forKey: "SillMockDots")

    var body: some View {
        let sideways = size.width > size.height
        let dot = Circle().fill(runs == "microphone" ? Color.orange : Color.green).frame(width: 6, height: 6)
        ZStack(alignment: .topLeading) {
            if duo.hinge == .closed {
                if let kept = CameraCorner.disc(duo.occlusions, screen: CGRect(origin: .zero, size: size)) {
                    let disc = kept.insetBy(dx: CameraCorner.discMargin, dy: CameraCorner.discMargin)
                    Capsule().fill(Color.black).overlay(alignment: .bottom) { dot.padding(.bottom, 15) }
                        .frame(width: disc.width, height: disc.height)
                        .offset(x: disc.minX, y: disc.minY)
                }
            } else if runs == "front", let camera = DuoPosture.standInCamera(size) {
                Capsule().fill(Color.black).overlay(alignment: sideways ? .trailing : .top) { dot.padding(sideways ? .trailing : .top, 14) }
                    .frame(width: camera.width, height: camera.height)
                    .offset(x: camera.minX, y: camera.minY)
            } else {
                Circle().fill(Color.black).overlay { dot }.frame(width: 12, height: 12)
                    .offset(x: size.width - 33, y: 20)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct LayoutHarness: View {
    struct Spec {
        /// The fake screen's size; `.zero` for the window's own (`-SillLayout device`).
        let size: CGSize
        var device: Bool { size == .zero }
        let drawerOpen: Bool
        let keyboardShown: Bool
        let scaleOpen: Bool
        let textScale: Double?
        let live: Bool
        /// What the mock should be streaming. Ignored when `live`.
        let mockActive: StreamSource
        let settingsOpen: Bool
        /// The mock Mac's settings. Ignored when `live`.
        let settingsCase: MockCatalog.SettingsCase
        /// The connect screen in a discovery state, instead of the stream screen. Ignored when `live`.
        let connectCase: MockCatalog.ConnectCase?
        /// The stream screen under the pairing overlay.
        let scanOverlay: Bool
        /// The mock Mac's menus. Ignored when `live`, whose session has the Mac's own.
        let macMenu: MockCatalog.MenuCase
        /// The mock's pointer state (`-SillPointer`), and Q2's flip (`-SillPencilPointer 1`). Ignored
        /// when `live`.
        let pointer: String?
        let pencilPointer: Bool
        /// The Duo's hinge stand-in (`-SillHinge`), nil for none; the fake screen's safe area.
        let hinge: DuoPosture.Hinge?
        let insets: EdgeInsets?

        /// What the screens read of the hinge here: the stand-in, or nothing (never the device's:
        /// without `-SillHinge`, a stand-in of no hinge and no fold, so that the Duo simulator's own
        /// fold, which DuoPosture.read goes by before a hinge is reported, never reaches the screen).
        var duoEnvironment: DuoEnvironment {
            guard let hinge else { return DuoEnvironment(hinge: .unknown, source: .standIn(nil), island: MockHardware.island(size, insets)) }
            // Closed, the cover's occlusions as the probe measured them (`-SillCoverBox N|none` for others).
            // On its side with the strip at the trailing edge (`-SillSafeArea 0,0,34,84`), the other turn: the same
            // occlusions half a turn round, the camera and its box at the bottom trailing corner, as the probe measured.
            let turned = size == CGSize(width: 678, height: 466) && (insets?.trailing ?? 0) > (insets?.leading ?? 0)
            let occlusions = hinge == .closed
                ? DuoPosture.standInOcclusions(size, boxBottom: UserDefaults.standard.string(forKey: "SillCoverBox")) : nil
            return DuoEnvironment(hinge: hinge, source: .standIn(hinge == .closed ? nil : DuoPosture.standInFold(size)),
                                  occlusions: turned
                                      ? occlusions?.map { CGRect(x: size.width - $0.maxX, y: size.height - $0.maxY, width: $0.width, height: $0.height) }
                                      : occlusions, window: CGRect(origin: .zero, size: size),
                                  innerCamera: hinge == .closed ? nil : DuoPosture.standInCamera(size))
        }

        static var fromLaunchArguments: Spec? {
            let defaults = UserDefaults.standard
            guard let raw = defaults.string(forKey: "SillLayout") else { return nil }
            let device = raw.lowercased() == "device"
            let parts = device ? ["0", "0"] : raw.lowercased().split(separator: "x")
            guard parts.count == 2,
                  let width = Double(parts[0]), let height = Double(parts[1]),
                  device || (width > 0 && height > 0) else { return nil }
            return Spec(size: CGSize(width: width, height: height),
                        drawerOpen: defaults.bool(forKey: "SillDrawer"),
                        keyboardShown: defaults.bool(forKey: "SillKeyboard"),
                        scaleOpen: defaults.bool(forKey: "SillScaleOpen"),
                        textScale: defaults.double(forKey: "SillScale") > 0 ? TextScale.scale(at: defaults.double(forKey: "SillScale")) : nil,
                        live: defaults.bool(forKey: "SillLive"),
                        mockActive: mockActive(defaults.string(forKey: "SillActive")),
                        settingsOpen: defaults.bool(forKey: "SillSettings"),
                        settingsCase: MockCatalog.SettingsCase(rawValue: defaults.string(forKey: "SillSettingsCase") ?? "") ?? .default,
                        connectCase: MockCatalog.ConnectCase(rawValue: defaults.string(forKey: "SillConnectCase") ?? ""),
                        scanOverlay: defaults.bool(forKey: "SillScanOverlay"),
                        macMenu: MockCatalog.MenuCase(rawValue: defaults.string(forKey: "SillMacMenu") ?? "") ?? .code,
                        pointer: defaults.string(forKey: "SillPointer"),
                        pencilPointer: defaults.bool(forKey: "SillPencilPointer"),
                        hinge: DuoPosture.hinge(argument: defaults.string(forKey: "SillHinge")),
                        insets: insets(defaults.string(forKey: "SillSafeArea"), size: CGSize(width: width, height: height),
                                       streamScreen: defaults.bool(forKey: "SillLive")
                                           || MockCatalog.ConnectCase(rawValue: defaults.string(forKey: "SillConnectCase") ?? "") == nil,
                                       hinge: DuoPosture.hinge(argument: defaults.string(forKey: "SillHinge"))))
        }

        /// `-SillSafeArea T,L,B,R` (or `none`), else the Duo's display's own at its four sizes, with
        /// the status bar as this build shows it there: hidden on the stream screen with a hinge
        /// open, every pose (DuoPosture.hidesStatusBar), shown on every other screen and the cover.
        private static func insets(_ raw: String?, size: CGSize, streamScreen: Bool, hinge: DuoPosture.Hinge?) -> EdgeInsets? {
            if let raw {
                let n = raw.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                guard n.count == 4 else { return nil }
                return EdgeInsets(top: n[0], leading: n[1], bottom: n[2], trailing: n[3])
            }
            let hidden = streamScreen && DuoPosture.hidesStatusBar(DuoPosture(hinge: hinge ?? .unknown).pose(size))
            return DuoPosture.displayInsets(size, statusBarHidden: hidden)
                .map { EdgeInsets(top: $0.top, leading: $0.leading, bottom: $0.bottom, trailing: $0.trailing) }
        }

        private static func mockActive(_ raw: String?) -> StreamSource {
            switch raw?.lowercased() {
            case "none": return .none
            case "desktop": return .desktop
            case let value?: return UInt32(value).map { StreamSource.window($0) } ?? .window(102)
            case nil: return .window(102)
            }
        }
    }

    let spec: Spec
    /// The app's real client, used only when `-SillLive 1` was passed.
    @ObservedObject var live: StreamClient
    @StateObject private var mock: StreamClient

    init(spec: Spec, live: StreamClient) {
        self.spec = spec
        self.live = live
        _mock = StateObject(wrappedValue: Self.withDisplays(spec.connectCase.map(MockCatalog.connectClient)
                                ?? MockCatalog.client(active: spec.mockActive, settings: spec.settingsCase,
                                                      menus: spec.live ? nil : spec.macMenu,
                                                      pointer: spec.pointer, pencilPointer: spec.pencilPointer)))
    }

    /// `-SillDesktopDisplays 3,2`: the mock's Mac has three stops and the Desktop is on the second
    /// (DesktopDisplays: the Desktop button reads "Desktop 2"); `2` alone, the first. Named as a MacBook's
    /// screens would be, or by `-SillDesktopDisplayNames 'A|B|C'`. A last part `v`: the last stop is the
    /// Virtual Desktop (`WindowList.desktopVirtual`, phase 2b), named so: `3,3,v` shows the button on it.
    private static func withDisplays(_ client: StreamClient) -> StreamClient {
        let raw = (UserDefaults.standard.string(forKey: "SillDesktopDisplays") ?? "").split(separator: ",").map(String.init)
        let parts = raw.compactMap { Int($0) }
        if let count = parts.first {
            client.hostDesktopDisplays = count
            client.hostDesktopDisplay = parts.count > 1 ? parts[1] : 1
            let given = (UserDefaults.standard.string(forKey: "SillDesktopDisplayNames") ?? "").split(separator: "|").map(String.init)
            let mock = ["Built-in Retina Display", "DELL U2723QE", "LG HDR 4K", "Studio Display", "Sidecar Display (iPad)",
                        "BenQ PD2705U", "SAMSUNG", "PHL 346B1C", "ASUS PA279CV"]
            var names = given.count == count ? given : (0..<max(0, count)).map { mock[$0 % mock.count] }
            if raw.last == "v", count > 1 {
                client.hostDesktopVirtual = count
                if given.count != count { names[count - 1] = DesktopDisplays.virtualDesktopName }
            }
            client.hostDesktopDisplayNames = names
        }
        return client
    }

    var body: some View {
        Group {
            if spec.device { onDevice } else { fakeScreen }
        }
        .onAppear { ScreenReport.start(screen: spec.size) }     // -SillScreenReport
    }

    /// `-SillLayout device`: the mock's screen as the app shows its own (ContentView's `app`), the hinge and the safe
    /// area the device's.
    private var onDevice: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            screen
        }
        .preferredColorScheme(.dark)
        .background(WindowSessionObserver(client: mock))
    }

    private var fakeScreen: some View {
        GeometryReader { geo in
            let fit = Fit(screen: spec.size, room: geo.size)
            ZStack {
                Color.black
                insetScreen
                    .environment(\.duoEnvironment, spec.duoEnvironment)
                    // The fake screen's safe area, which full screen measures its room by (a device: the window's).
                    .environment(\.harnessSafeArea, spec.insets ?? EdgeInsets())
                    .frame(width: spec.size.width, height: spec.size.height)
                    .coordinateSpace(.named(DuoPosture.displaySpace))
                    // `-SillMockHardware 1`: an iPhone's Dynamic Island, rounded corners and home indicator drawn
                    // over the fake screen, for full screen's photos of where the hidden picture goes.
                    .overlay { if MockHardware.wanted { MockHardware(size: spec.size, insets: spec.insets) } }
                    // `-SillMockDots microphone|front|back`: what iOS draws on the Duo while one runs.
                    .overlay { if let runs = MockDots.wanted { MockDots(runs: runs, size: spec.size, duo: spec.duoEnvironment) } }
                    .modifier(MockHardware.Clip())
                    .padding(1)
                    .background(Color(hex: 0x333333))
                    .modifier(NoScrollEdge(on: fit.turned))
                    .rotationEffect(.degrees(fit.turned ? 90 : 0))
                    // Only the drawing shrinks: the stream screen still lays out at the fake size.
                    .scaleEffect(fit.scale)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .onAppear {
                if fit.scale < 1 {
                    print("harness: \(Int(spec.size.width))x\(Int(spec.size.height)) drawn at "
                          + String(format: "%.2f", fit.scale) + (fit.turned ? ", turned" : ""))
                }
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .statusBar(hidden: true)
        // The iPad's menu bar follows the client this frame shows, as the app's does.
        .background(WindowSessionObserver(client: spec.live ? live : mock))
        .onAppear {
            SecondWindow.openFromLaunchArgument()   // -SillSecondWindow 1
            if spec.live {
                live.startBrowsing()
                live.startRemote()
                live.connectFromLaunchArgument()
            }
        }
    }

    /// iOS 26's scroll edge effect goes by the window, not by the turned drawing, and there blurs most of a list as no device
    /// does (docs/steps/2026-11-18-settings-pane.md): left out where the fake screen is turned.
    private struct NoScrollEdge: ViewModifier {
        let on: Bool
        @ViewBuilder func body(content: Content) -> some View {
            if #available(iOS 26.0, *), on { content.scrollEdgeEffectHidden(true, for: .all) } else { content }
        }
    }

    /// How the fake screen goes on the simulator's: as it is when it fits, a quarter turn when it
    /// fits only on its side, and otherwise scaled down, upright or turned, whichever is larger (the
    /// Duo's and the iPad's sizes on an iPhone simulator). The ring is counted in the scaled case.
    struct Fit: Equatable {
        let turned: Bool
        let scale: CGFloat
        init(screen: CGSize, room: CGSize) {
            if screen.width <= room.width && screen.height <= room.height {
                turned = false; scale = 1
            } else if screen.height <= room.width && screen.width <= room.height {
                turned = true; scale = 1
            } else {
                let w = screen.width + 2, h = screen.height + 2
                let upright = min(room.width / w, room.height / h)
                let onItsSide = min(room.width / h, room.height / w)
                turned = onItsSide > upright
                scale = max(0.01, max(upright, onItsSide))
            }
        }
    }

    /// The fake screen with the safe area it stands for: what the simulator's own already gives it
    /// where they overlap (the Duo's simulator at the display's size), and the rest added.
    @ViewBuilder private var insetScreen: some View {
        if let want = spec.insets {
            GeometryReader { g in
                let have = g.safeAreaInsets
                screen.safeAreaPadding(EdgeInsets(top: max(0, want.top - have.top), leading: max(0, want.leading - have.leading),
                                                  bottom: max(0, want.bottom - have.bottom),
                                                  trailing: max(0, want.trailing - have.trailing)))
                    // Black under the insets too, as the app's own root is (ContentView's `app`).
                    .background(Color.black)
            }
        } else {
            screen
        }
    }

    @ViewBuilder private var screen: some View {
        if spec.live {
            ZStack {
                Color.black
                if live.connected {
                    StreamScreen(client: live,
                                 drawerOpen: spec.drawerOpen,
                                 keyboardShown: spec.keyboardShown,
                                 scaleOpen: spec.scaleOpen, textScale: spec.textScale,
                                 settingsOpen: spec.settingsOpen,
                                 pairingOverlay: spec.scanOverlay, scannerOverride: spec.scanOverlay ? .placeholder : nil)
                } else {
                    ConnectScreen(client: live)
                }
            }
        } else if SetupHarness.asked != nil, !SetupHarness.overStream {
            // `-SillSetup <page>[:<choice>]`: the first-time setup (SetupHarness has its other arguments).
            ZStack {
                Color.black
                SetupScreen(client: mock, again: SetupHarness.again) { _ in }
            }
        } else if let c = spec.connectCase {
            let options = MockCatalog.connectScreenOptions(c)
            ZStack {
                Color.black
                ConnectScreen(client: mock, adding: options.adding, typed: options.typed, scannerOverride: options.scanner,
                              addressCard: options.addressCard)
            }
        } else {
            StreamScreen(client: mock,
                         drawerOpen: spec.drawerOpen,
                         keyboardShown: spec.keyboardShown,
                         scaleOpen: spec.scaleOpen, textScale: spec.textScale,
                         settingsOpen: spec.settingsOpen,
                         pairingOverlay: spec.scanOverlay, scannerOverride: .placeholder)
        }
    }
}

/// `-SillInputScript '<t> <step>; …'` (with `-SillLive 1`): input for the simulator gates of
/// docs/pointer-visibility-plan.md (S2–S5), which cannot put a finger on the simulator. `t` is
/// seconds since the session's first window list; a step is
/// * `down` — a finger lands on the portrait pad: a stroke starts, its cursor from the anchor;
/// * `pad DX,DY` — that finger moves DX, DY points (a stroke starts first if none is down);
/// * `lift` — it comes up;
/// * `click` — a tap on the pad: a click where its cursor is;
/// * `padscroll DX,DY` — two fingers on the pad: a scroll of DX, DY points in five steps, lifted at
///   600 pt/s (so it coasts), through the pad's own scroll path (Reverse Scrolling turns it around);
/// * `tap X,Y` — a finger's tap on the stream at that fraction of the frame (where the picture's zoom
///   shows it);
/// * `touch X,Y` — a finger's tap at that fraction of the picture's pane on screen, whatever the zoom
///   shows there; the console says where in the frame it went out (StreamZoom);
/// * `pinch FACTOR[@X,Y]` — two fingers 60 pt apart about that fraction of the pane (its middle without
///   one) moving to FACTOR times that apart, then lifted, through the stroke rule's own path (who owns
///   the stroke, the pinch, the settle at the lift: StreamZoom.Stroke); the console gives the zoom after;
/// * `drag DX,DY` — a finger dragged over the stream: a scroll of DX, DY points in five steps at the
///   picture's middle, lifted at 600 pt/s (so it coasts), through the finger pan's scroll path
///   (Reverse Scrolling turns it around);
/// * `key USAGE` — a hardware key (a HID usage), down and up: this device's pointer hides;
/// * `type TEXT` — the on-screen keyboard's typing: TEXT (one word) handed to the input view as the
///   keyboard hands it its keys (`insertText`), typed text for the Mac;
/// * `row USAGE` — a key of the portrait key row: what the sprite shows stays;
/// * `gesture NAME[,FINGERS]` — a three-finger (or four-finger) gesture a surface decided, through
///   `StreamClient.sendGesture` as a surface's decision goes (the switch, the Mac's `gestures`, the
///   Desktop first while a window streams): swipeUp, swipeDown, swipeLeft, swipeRight, pinch or
///   spread; the console says whether it went ("input script: t=… gesture swipeUp: sent");
/// * `esc [MODS]` — Esc through the stream's key command, as UIKit hands it the command, with MODS
///   (`shift+command` and the like), only while the input view takes Esc (it holds the keyboard and no
///   EscapeKey is on screen in its window); the console says whether it went;
/// * `scroll DX,DY` — the iPad's trackpad: a two-finger scroll of DX, DY points in five steps, lifted at
///   600 pt/s (so it coasts), through the scroll path its recognizer takes (iPadOS's own Natural
///   Scrolling has set its direction: Reverse Scrolling leaves it);
/// * `wheel DX,DY` — a mouse's wheel: the same steps as plain deltas, no gesture, no coast (and, as a
///   trackpad's, never turned around);
/// * `keyboard attach|detach` — a hardware keyboard attaching or going, as GameController says it;
/// * `orient landscape|portrait` — the scene asked for that orientation (an iPhone's);
/// * `pen hover|down|move|up,X,Y[,P[,ALT,AZ]]` and `pen away` — an Apple Pencil over the stream at
///   that fraction of the frame, with a pressure (0…1) and its altitude and azimuth in radians,
///   through the overlay's own Pencil path under its touch callbacks (docs/pencil-pressure-plan.md
///   §5.2): as a pen's (kind 45) or, with the switch off or a Mac that takes no pen, as the mouse
///   events those callbacks send; `away` ends its hover. The console says which ("input script:
///   t=… pen down,0.3,0.5,0.2: a pen's").
/// The pad and the overlay register themselves as they join a window, and each step calls their
/// own methods, so the feed, the anchor and the sprite get what a finger would give them. The
/// console prints "input script: t=… <step>" as each runs. Once per launch.
///
/// Only against a test host on this Mac (`refusal`): the steps send real input, and Sill.app, whose
/// home door admits loopback, would post it, clicking, typing and moving the Mac's real pointer. So
/// the session must have been dialled to a loopback address, and its first window list must carry
/// no `hostVersion` (Sill.app always sends one; SillHost and the bare SillMenuBar never do). The
/// gates start only `--synthetic` hosts, which post nothing; SillHost or the bare SillMenuBar without
/// `--synthetic` would post the input, so never point a script at one.
enum InputScript {
    enum Step: Equatable, CustomStringConvertible {
        case down, pad(dx: Double, dy: Double), lift, click, padScroll(dx: Double, dy: Double)
        case tap(x: Double, y: Double), drag(dx: Double, dy: Double), key(UInt16), type(String), row(UInt16)
        case touch(x: Double, y: Double), pinch(factor: Double, x: Double, y: Double)
        case gesture(TrackpadGestures.Gesture, fingers: Int)
        case esc(modifiers: String), scroll(dx: Double, dy: Double), wheel(dx: Double, dy: Double)
        case keyboard(attached: Bool), orient(String)
        /// hover, down, move, up or away, then X, Y and optionally P, ALT, AZ.
        case pen(String, [Double])

        var description: String {
            switch self {
            case .down: return "down"
            case .pad(let dx, let dy): return "pad \(dx),\(dy)"
            case .lift: return "lift"
            case .click: return "click"
            case .padScroll(let dx, let dy): return "padscroll \(dx),\(dy)"
            case .tap(let x, let y): return "tap \(x),\(y)"
            case .touch(let x, let y): return "touch \(x),\(y)"
            case .pinch(let factor, let x, let y): return "pinch \(factor)@\(x),\(y)"
            case .drag(let dx, let dy): return "drag \(dx),\(dy)"
            case .key(let usage): return "key \(usage)"
            case .type(let text): return "type \(text)"
            case .row(let usage): return "row \(usage)"
            case .gesture(let g, let fingers): return "gesture \(g.rawValue)" + (fingers == 3 ? "" : ",\(fingers)")
            case .esc(let modifiers): return "esc" + (modifiers.isEmpty ? "" : " \(modifiers)")
            case .scroll(let dx, let dy): return "scroll \(dx),\(dy)"
            case .wheel(let dx, let dy): return "wheel \(dx),\(dy)"
            case .keyboard(let attached): return "keyboard \(attached ? "attach" : "detach")"
            case .orient(let orientation): return "orient \(orientation)"
            case .pen(let what, let values): return "pen \(([what] + values.map { "\($0)" }).joined(separator: ","))"
            }
        }

        /// `esc`'s modifiers, "shift+command" and the like, as the key command's flags; nil when a name
        /// does not read.
        static func flags(_ names: String) -> UIKeyModifierFlags? {
            var flags = UIKeyModifierFlags()
            for name in names.split(separator: "+") where !name.isEmpty {
                switch name {
                case "shift": flags.insert(.shift)
                case "control", "ctrl": flags.insert(.control)
                case "option", "opt": flags.insert(.alternate)
                case "command", "cmd": flags.insert(.command)
                default: return nil
                }
            }
            return flags
        }
    }

    /// The portrait pad and the stream's overlay now in a window (TrackpadSurface, InputOverlayView).
    static weak var pad: TrackpadSurface?
    static weak var overlay: InputOverlayView?
    private static var started = false

    /// The steps of a script, in its order; nil when a step does not read.
    static func parse(_ text: String) -> [(at: Double, step: Step)]? {
        var steps: [(at: Double, step: Step)] = []
        for item in text.split(separator: ";") {
            let words = item.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard words.count >= 2, let at = Double(words[0]), at.isFinite, at >= 0 else { return nil }
            let pair = words.count == 3 ? words[2].split(separator: ",").compactMap { Double($0) } : []
            let step: Step
            switch (words[1], words.count) {
            case ("down", 2): step = .down
            case ("lift", 2): step = .lift
            case ("click", 2): step = .click
            case ("pad", 3) where pair.count == 2: step = .pad(dx: pair[0], dy: pair[1])
            case ("padscroll", 3) where pair.count == 2: step = .padScroll(dx: pair[0], dy: pair[1])
            case ("tap", 3) where pair.count == 2: step = .tap(x: pair[0], y: pair[1])
            case ("touch", 3) where pair.count == 2: step = .touch(x: pair[0], y: pair[1])
            case ("pinch", 3):
                let parts = words[2].split(separator: "@")
                guard parts.count <= 2, let factor = Double(parts[0]), factor > 0 else { return nil }
                let xy = parts.count == 2 ? parts[1].split(separator: ",").compactMap { Double($0) } : [0.5, 0.5]
                guard xy.count == 2 else { return nil }
                step = .pinch(factor: factor, x: xy[0], y: xy[1])
            case ("drag", 3) where pair.count == 2: step = .drag(dx: pair[0], dy: pair[1])
            case ("key", 3): guard let usage = UInt16(words[2]) else { return nil }; step = .key(usage)
            case ("type", 3): step = .type(words[2])
            case ("row", 3): guard let usage = UInt16(words[2]) else { return nil }; step = .row(usage)
            case ("gesture", 3):
                let parts = words[2].split(separator: ",").map(String.init)
                guard let g = TrackpadGestures.Gesture(rawValue: parts[0]), parts.count <= 2 else { return nil }
                let fingers = parts.count == 2 ? Int(parts[1]) : 3
                guard let fingers, fingers == 3 || fingers == 4 else { return nil }
                step = .gesture(g, fingers: fingers)
            case ("esc", 2): step = .esc(modifiers: "")
            case ("esc", 3): guard Step.flags(words[2]) != nil else { return nil }; step = .esc(modifiers: words[2])
            case ("scroll", 3) where pair.count == 2: step = .scroll(dx: pair[0], dy: pair[1])
            case ("wheel", 3) where pair.count == 2: step = .wheel(dx: pair[0], dy: pair[1])
            case ("keyboard", 3) where words[2] == "attach" || words[2] == "detach": step = .keyboard(attached: words[2] == "attach")
            case ("orient", 3) where words[2] == "landscape" || words[2] == "portrait": step = .orient(words[2])
            case ("pen", 3):
                let parts = words[2].split(separator: ",").map(String.init)
                let values = parts.dropFirst().compactMap { Double($0) }
                guard let what = parts.first, ["hover", "down", "move", "up", "away"].contains(what), values.count == parts.count - 1,
                      what == "away" ? values.isEmpty : [2, 3, 5].contains(values.count), values.allSatisfy(\.isFinite) else { return nil }
                step = .pen(what, values)
            default: return nil
            }
            steps.append((at, step))
        }
        return steps
    }

    /// Why the script must not run against this session, or nil when it may: it runs only when the
    /// session was dialled to a loopback address (`-SillConnect 127.0.0.1:PORT`, `::1:PORT`,
    /// `[::1]:PORT` or `localhost:PORT`; a Bonjour row, a saved Mac or any other address never is)
    /// and the host's first window list carries no `hostVersion`, which Sill.app always sends.
    /// (UserDefaults drops `[::1]:PORT`, a launch argument that starts like a property list but is
    /// not one; StreamClient.init puts it back from the command line.)
    static func refusal(endpoint: NWEndpoint?, hostVersion: String?) -> String? {
        guard let endpoint, isLoopback(endpoint) else {
            return "the session was not dialled to a loopback address (-SillConnect 127.0.0.1:PORT)"
        }
        if let hostVersion { return "the host says it is Sill \(hostVersion), which posts input to this Mac" }
        return nil
    }

    /// An address on this Mac's loopback: 127.0.0.0/8, ::1 (also as an IPv4-mapped address), or
    /// the name localhost.
    static func isLoopback(_ endpoint: NWEndpoint) -> Bool {
        guard case .hostPort(let host, _) = endpoint else { return false }
        switch host {
        case .ipv4(let address): return address.isLoopback
        case .ipv6(let address): return address.isLoopback || address.asIPv4?.isLoopback == true
        case .name(let name, _): return name.lowercased() == "localhost"
        @unknown default: return false
        }
    }

    /// The session's first window list is in (StreamClient): the script starts, once per launch,
    /// if `refusal` lets it.
    static func sessionListed(_ client: StreamClient) {
        let defaults = UserDefaults.standard
        guard !started, defaults.bool(forKey: "SillLive"), let text = defaults.string(forKey: "SillInputScript") else { return }
        started = true
        if let why = refusal(endpoint: client.connection?.endpoint, hostVersion: client.hostVersion) {
            print("input script: refused: \(why)")
            return
        }
        guard let steps = parse(text) else {
            print("input script: cannot read it: \(text)")
            return
        }
        print("input script: \(steps.count) steps")
        for (at, step) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak client] in
                guard let client else { return }
                run(step, at: at, client: client)
            }
        }
    }

    private static func run(_ step: Step, at: Double, client: StreamClient) {
        var done = true
        switch step {
        case .down: if let pad { pad.scriptDown() } else { done = false }
        case .pad(let dx, let dy): if let pad { pad.scriptMove(dx: dx, dy: dy) } else { done = false }
        case .lift: if let pad { pad.scriptLift() } else { done = false }
        case .click: if let pad { pad.scriptClick() } else { done = false }
        case .padScroll(let dx, let dy): if let pad { pad.scriptScroll(dx: dx, dy: dy) } else { done = false }
        case .tap(let x, let y): if let overlay { overlay.scriptTap(x: x, y: y) } else { done = false }
        case .touch(let x, let y):
            guard let overlay else { done = false; break }
            let went = overlay.scriptTouch(x: x, y: y)
            print(String(format: "input script: t=%.2f ", at) + "\(step): "
                  + (went.map { String(format: "went out at (%.4f, %.4f) of the frame", $0.x, $0.y) } ?? "the letterbox, or no picture: nothing sent")
                  + ", the zoom " + StreamScreen.zoomLine(overlay.zoom))
            return
        case .pinch(let factor, let x, let y):
            guard let overlay else { done = false; break }
            let zoom = overlay.scriptPinch(factor: factor, x: x, y: y)
            print(String(format: "input script: t=%.2f ", at) + "\(step): the zoom " + StreamScreen.zoomLine(zoom))
            return
        case .drag(let dx, let dy): if let overlay { overlay.scriptScroll(dx: dx, dy: dy, from: .finger) } else { done = false }
        case .key(let usage): if let overlay { overlay.scriptKey(usage) } else { done = false }
        case .type(let text): if let overlay { overlay.scriptType(text) } else { done = false }
        case .row(let usage):
            client.sendFromKeyRow(.key(hidUsage: usage, down: true, modifiers: 0))
            client.sendFromKeyRow(.key(hidUsage: usage, down: false, modifiers: 0))
        case .pen(let what, let v):
            guard let overlay else { done = false; break }
            let went = overlay.scriptPen(what, x: v.count > 1 ? v[0] : 0, y: v.count > 1 ? v[1] : 0, pressure: v.count > 2 ? v[2] : nil,
                                         altitude: v.count > 4 ? v[3] : nil, azimuth: v.count > 4 ? v[4] : nil)
            print(String(format: "input script: t=%.2f ", at) + "\(step): \(went)")
            return
        case .gesture(let g, let fingers):
            let went = client.sendGesture(g, fingers: fingers)
            print(String(format: "input script: t=%.2f ", at) + "\(step): " + (went ? "sent" : "not sent (the switch is off, or the Mac takes none)"))
            return
        case .esc(let names):
            let taken = overlay?.scriptEscape(Step.flags(names) ?? []) ?? false
            print(String(format: "input script: t=%.2f ", at) + "\(step): "
                  + (taken ? "the stream's key command sent it" : "not the stream's (it does not hold the keyboard, or an EscapeKey is on screen in its window)"))
            return
        case .scroll(let dx, let dy): if let overlay { overlay.scriptScroll(dx: dx, dy: dy, from: .trackpad) } else { done = false }
        case .wheel(let dx, let dy): if let overlay { overlay.scriptScroll(dx: dx, dy: dy, from: .wheel) } else { done = false }
        case .keyboard(let attached): HardwareKeyboardMonitor.shared.scriptSet(attached: attached)
        case .orient(let orientation):
            let mask: UIInterfaceOrientationMask = orientation == "portrait" ? .portrait : .landscapeRight
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                    print("input script: orient \(orientation) refused: \(error.localizedDescription)")
                }
            }
        }
        print(String(format: "input script: t=%.2f ", at) + (done ? "\(step)" : "\(step): nothing to take it in this layout"))
    }
}

/// `-SillSettingsScript '<t> <step>; …'`: the Settings panel's controls for the simulator gates, which
/// have no finger (docs/remote-bundle-plan.md S3): `t` is seconds since the session's first window
/// list; a step is `set K=V[,K=V]` (maxFPS, bitrate, captureScale, prioritizeSpeed, virtualDisplay,
/// sendAudio: a control's change, through `changeSettings` as the panel sends it), `suggestion` (the link
/// callout's button: the Mac's suggestion as the panel offers it, or nothing when it offers none),
/// `paste TEXT` (the clipboard's Paste, as the system's Paste control hands TEXT over, through
/// `sendClipboard`, the receipt, the ⌘V after it while Paste on ‹Mac› Right Away is on, and the note
/// included: docs/clipboard-plan.md) or `disconnect` (the panel's Disconnect, through `disconnect`:
/// with tiles on, the tile's fresh keyframe first). The console says "settings script: …" at each.
/// It runs in the normal app too, under InputScript's
/// guard: only a session dialled to a loopback address (a remote dial's winner through a relay
/// counts) whose host's first window list has no version, so never Sill.app's settings.
enum SettingsScript {
    private static var started = false

    static func sessionListed(_ client: StreamClient) {
        guard !started, let text = UserDefaults.standard.string(forKey: "SillSettingsScript") else { return }
        started = true
        if let why = InputScript.refusal(endpoint: client.connection?.endpoint, hostVersion: client.hostVersion) {
            print("settings script: refused: \(why)")
            return
        }
        for item in text.split(separator: ";") {
            let words = item.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard words.count >= 2, let at = Double(words[0]), at >= 0 else { print("settings script: cannot read \(item)"); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak client] in
                guard let client else { return }
                run(Array(words.dropFirst()), at: at, client: client)
            }
        }
    }

    private static func run(_ words: [String], at: Double, client: StreamClient) {
        let when = String(format: "settings script: t=%.2f ", at)
        switch words[0] {
        case "suggestion":
            let host = client.settings.host
            guard let callout = AwayCopy.callout(link: host?.link, away: host?.away, mac: client.macName, rateFromSwitch: client.rateFromSwitch),
                  let button = callout.button else {
                print(when + "suggestion: the panel offers none now")
                return
            }
            print(when + "suggestion: the callout's button, “\(button.title)”")
            if let change = button.change { client.changeSettings(change) } else { UserDefaults.standard.set(false, forKey: StreamFrameRate.highFrameRateAwayKey) }
        case "disconnect":
            // The panel's Disconnect, as its button calls it: with tiles on, the fresh keyframe first
            // (ConnectionList.freshPicture), then the session's end and the tile's picture.
            print(when + "disconnect")
            client.disconnect()
        case "paste" where words.count >= 2:
            // The Settings group's Paste (or the chip's), as the system's Paste control hands over
            // what it read: the rest of the step is the text (docs/clipboard-plan.md, the receipt).
            let text = words.dropFirst().joined(separator: " ")
            print(when + "paste \(text.utf8.count) bytes")
            client.sendClipboard([text])
        case "set" where words.count == 2:
            var change = HostSettingsChange()
            for pair in words[1].split(separator: ",") {
                let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
                guard kv.count == 2 else { continue }
                let on = ["1", "true", "on"].contains(kv[1])
                switch kv[0] {
                case "maxFPS": change.maxFPS = Int(kv[1])
                case "bitrate": change.bitrate = Int(kv[1])
                case "captureScale": change.captureScale = Double(kv[1])
                case "prioritizeSpeed": change.prioritizeSpeed = on
                case "virtualDisplay": change.virtualDisplay = on
                case "sendAudio": change.sendAudio = on
                default: print(when + "no setting \(kv[0])")
                }
            }
            print(when + "set \(words[1])")
            client.changeSettings(change)
        default:
            print(when + "cannot read \(words.joined(separator: " "))")
        }
    }
}
#endif

/// Before a Mac is picked: the Macs the browsers found and the saved ones they do not list, as
/// drawer-style rows that end in how each is reachable ("Wired", "Wi-Fi", or "Direct" for one
/// reached over peer-to-peer Wi-Fi; "Remote" for a saved Mac dialed through its VPN or the internet;
/// nothing when the device cannot tell), or, at home, in what a tap does first: "Not paired" (the
/// Mac shows a code), "Wired" for an unpaired Mac on the USB cable (it pairs by itself), "Update
/// Sill" (its Sill is too old for this build) (docs/home-pairing-plan.md §7.3); when none turns up
/// on the network, why, with Search Nearby; and Add a Mac… last, which unfolds the pairing card in
/// the column's place (docs/remote-access-plan.md §7.8, §7.10). When a tap's ask makes the Mac show
/// its code, the home card unfolds there instead, for that row (§7.5, §7.8). A saved Mac's row has a
/// menu: Connect or Connect Remotely, and Forget. Along the bottom, a footer says Sill needs its
/// free Mac app and where to get it, and links support and the privacy policy (App Review
/// guidelines 1.5, 2.1 and 5.1.1(i)). None of it shows while connected: the stream screen takes
/// this one's place (`ContentView`).
struct ConnectScreen: View {
    @ObservedObject var client: StreamClient
    @State private var adding: Bool
    /// The home card's Mac: a tap on its row asked, and the Mac shows its code (`homeAsk`). Kept
    /// through the pairing's end, "Paired with…", while the session after it comes up.
    @State private var homeCard: String?
    @State private var typed: Bool
    /// A field of the card has the keyboard.
    @State private var editing = false
    /// The DEBUG harness's stand-in for the camera (the simulator has none); nil on a device.
    let scannerOverride: CodeScanner.Mode?
    @AccessibilityFocusState private var titleFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The Duo's hinge (iOS 27.1): with the fold, where the column goes (ConnectLayout).
    @Environment(\.duoEnvironment) private var duoEnvironment
    /// Rows or tiles on the connect screen (ConnectionList): what the switch beside the title or a saved
    /// Mac's menu stored, nil while nothing is, which `ConnectionList.storedStyle` reads as the default
    /// (tiles). Written only by `toggleStyle`.
    @AppStorage(ConnectionList.styleKey) private var styleRaw: String?
    /// The saved Mac whose New Group… alert is up, and the name typed there.
    @State private var newGroupFor: String?
    @State private var newGroupName = ""
    /// The saved Mac whose Add an Address card is up (its row's menu), by Mac ID.
    @State private var addressCard: String?
    /// The saved Mac whose Rename… alert is up, and the name typed there (MacTitles: this device's only).
    @State private var renameFor: String?
    @State private var renameText = ""

    private var style: ConnectionList.Style {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "SillConnectCase") == "tiles" { return .tiles }
        #endif
        return ConnectionList.storedStyle(styleRaw)
    }

    init(client: StreamClient, adding: Bool = false, typed: Bool = false, scannerOverride: CodeScanner.Mode? = nil,
         addressCard: String? = nil) {
        self.client = client
        self.scannerOverride = scannerOverride
        _adding = State(initialValue: adding)
        _homeCard = State(initialValue: client.homeAsk.flatMap { $0.phase == .shown ? $0.name : nil })
        _typed = State(initialValue: typed)
        _addressCard = State(initialValue: addressCard)
    }

    /// A card is up in the rows' place: Add a Mac, the home card, or Add an Address.
    private var carded: Bool { adding || homeCard != nil || addressCard != nil }

    /// A card with the scanner is up: its side-by-side layout at a short height. Add an Address has
    /// no scanner: the column stays its own width.
    private var scannerCarded: Bool { adding || homeCard != nil }

    /// "Pair with Mac mini" over the home card; "Add a Mac" over Add a Mac and an outside link's
    /// confirmation; "Add an Address" over a saved Mac's address card.
    private var title: String {
        if client.pendingLink != nil || adding { return String(localized: "Add a Mac") }
        if let mac = homeCard { return DiscoveryPolicy.HomeCopy.cardTitle(mac: mac) }
        if addressCard != nil { return String(localized: "Add an Address") }
        return String(localized: "Connect to a Mac")
    }

    private var device: String { StreamClient.deviceWord }
    private var scannerMode: CodeScanner.Mode { scannerOverride ?? CodeScanner.currentMode }
    /// Where the scanner cannot run (the simulator), the card starts on the typed path.
    private var scannerUsable: Bool { scannerOverride != nil || CodeScanner.isSupported }

    /// The least room between the column and the footer.
    private static let footerGap: CGFloat = 24
    /// How far a footer link's tap area reaches above and below its words: a footnote line is about
    /// 16 pt, so the area is about 44 pt tall at the default size. The layout never sees it (the
    /// Settings panel's Done does the same).
    private static let linkReach: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let posture = DuoPosture.read(geo, duoEnvironment)
            let layout = ConnectLayout(size: geo.size, fold: posture.info(in: geo.size))
            // A field has the keyboard: the column goes to the top (the half-folded Duo's is already
            // in the top half), so Pair stays above the keyboard. The screen ignores the keyboard's
            // safe area below, so nothing else moves (the footer stays under the keyboard).
            let toTop = editing && !layout.topHalf
            // The column where it sat before there was a footer, and the footer along the bottom:
            // the footer never moves the title. Only a column that would come within the gap of the
            // footer rises to keep it; one too tall for that even at the top (many Macs on a phone
            // held sideways) scrolls above the footer, which stays in reach, as the Settings panel
            // keeps its header and foot. One scroll view whatever the fit, so a fit that changes
            // (the card's words folding while a field has the keyboard, a row more) never builds
            // the column anew: the card keeps its fields and its camera.
            VStack(spacing: 0) {
                ScrollView(.vertical) {
                    ColumnOverFooter(
                        // The Duo half-folded: centred above the fold, at most 500 pt tall, so nothing
                        // crosses it and the keyboard has the lower half (the footer stays along the
                        // bottom, under the keyboard while it is up); where the device reports the
                        // fold (iOS 27.1) the room above it is the scroll view's, so a long list
                        // scrolls there rather than run onto it. Elsewhere centred in the whole
                        // height, as before.
                        centreHeight: layout.topRoom.map { min($0, 500) } ?? geo.size.height,
                        visibleHeight: geo.size.height, scrollHeight: layout.roomAboveFold,
                        gap: Self.footerGap, atTop: toTop) {
                        column(layout)
                            .frame(width: scannerCarded && layout.short && !typed ? layout.sideBySideWidth : layout.columnWidth,
                                   alignment: .leading)
                            // Placed by its leading edge, not centred: the side-by-side card is wider
                            // than the rows, and centring it moved the title sideways as the card
                            // unfolded.
                            .padding(.leading, layout.columnX)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        // The footer's height, measured here; the one shown is the one below.
                        footer(layout)
                            .hidden()
                            .accessibilityHidden(true)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                // A column that scrolls fades out above the footer instead of being cut off at it, and
                // keeps a little room before it. Both are in the gap, which a column that fits keeps
                // clear, so neither ever reaches one.
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: Self.footerGap / 2)
                        Color.clear.frame(height: Self.footerGap / 2)
                    }
                }
                // The laptop pose: the room above the fold, and nothing between it and the footer.
                .frame(height: layout.roomAboveFold)
                if layout.roomAboveFold != nil { Spacer(minLength: 0) }
                footer(layout)
            }
            .duoLog(posture, size: geo.size, screen: "connect screen")
            // DEBUG: what iOS reports here ("duo: cover: connect screen: …").
            .duoCoverLog(DuoPosture.coverReport(geo, posture), screen: "connect screen", known: posture.hinge != .unknown)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .modifier(ConnectFields())
        // After a session ended while this window recorded (#284): where the movie went, for a moment.
        .overlay(alignment: .top) {
            if let note = client.recordingNote {
                RecordingNoteView(note: note)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .transition(.opacity.lettingGo)
            }
        }
        .alert("New Group", isPresented: Binding(get: { newGroupFor != nil }, set: { if !$0 { newGroupFor = nil } })) {
            TextField("Name", text: $newGroupName)
            // A blank name, or Other (where the Macs with no group already are), names no group: Add
            // would only take the Mac out of the one it is in.
            Button("Add") { if let id = newGroupFor { client.setGroup(newGroupName, for: id) } }
                .disabled(ConnectionList.cleanGroup(newGroupName) == nil)
            Button("Cancel", role: .cancel) {}
        }
        // Rename… (docs/names-plan.md): this device's own name for a saved Mac, shown only where that Mac is
        // proven; an empty name brings the Mac's own back.
        .alert(MacTitles.Copy.alertTitle, isPresented: Binding(get: { renameFor != nil }, set: { if !$0 { renameFor = nil } })) {
            TextField(renameFor.map { client.ownName($0) } ?? String(localized: "Name"), text: $renameText)
            Button("Save") { if let id = renameFor { client.setNickname(renameText, for: id) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(MacTitles.Copy.alertMessage(own: renameFor.map { client.ownName($0) } ?? String(localized: "Mac"), device: device))
        }
        // The switch beside the title or a saved Mac's menu: the list hides the pictures and keeps their
        // files, and tiles show them again at once (ConnectionList.previewPlan); none is taken while the
        // list shows (ConnectionList.takesPreview).
        .onChange(of: styleRaw) { _, raw in
            client.syncPreviews(to: ConnectionList.storedStyle(raw))
        }
        .onChange(of: client.pairing) { old, new in
            // Paired but no session came (10 s): the card closes, and the Mac is a saved row.
            if case .paired = old, new == .idle, !client.connected { fold() }
        }
        .onChange(of: client.homeAsk) { _, ask in
            if let ask, ask.phase == .shown {
                // The Mac shows its code: the home card for that row.
                if homeCard != ask.name { unfoldHome(ask.name) }
            } else if ask == nil, homeCard != nil {
                // The ask ended while the card was up. A pairing that went through keeps the card
                // ("Paired with…") until the session comes, or the 10 s above fold it.
                switch client.pairing {
                case .working, .paired: break
                case .idle, .failed: foldHome()
                }
            }
        }
        // VoiceOver hears each status line (§7.8): a remote dial and why it failed, a reconnect,
        // "Stopped trying…", "… is saved", Forget, and the line a session ended with (why the Mac
        // closed it), which is already set when this screen comes back. A changed Text alone is
        // never spoken, and the rows keep the focus.
        .onAppear {
            announce(client.status)
            // The style changed in another Sill window while this one streamed: its pictures follow it.
            client.syncPreviews(to: ConnectionList.storedStyle(styleRaw))
            #if DEBUG
            print("connect: \(style.rawValue) (Sill.connectionStyle \(styleRaw ?? "unset"))")
            scheduleStyleToggles()
            // `-SillAXDump <s>`: the connect screen's accessibility elements too, s seconds after it shows,
            // and `-SillAXAction '<label>|<action>'` half a second later.
            // Not once a session has taken the screen: the stream screen dumps itself.
            let dump = UserDefaults.standard.double(forKey: "SillAXDump")
            if dump > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + dump) { [client] in
                    if !client.connected { StreamScreen.accessibilityDump() }
                }
            }
            if dump > 0, let spec = UserDefaults.standard.string(forKey: "SillAXAction") {
                DispatchQueue.main.asyncAfter(deadline: .now() + dump + 0.5) { [client] in
                    if !client.connected { StreamScreen.accessibilityPerform(spec) }
                }
            }
            #endif
        }
        .onChange(of: client.status) { _, line in announce(line) }
    }

    /// Not the idle "Looking for Macs…" lines, which change as the search does.
    private func announce(_ line: String) {
        guard !line.isEmpty, !client.statusKind.isQuietSearch else { return }
        AccessibilityNotification.Announcement(line).post()
    }

    /// The switch beside the title, and Show as List/Tiles in a saved Mac's menu: stores the other style,
    /// the person's choice from then on (ConnectionList.storedStyle), in every Sill window.
    private func toggleStyle() {
        styleRaw = style.toggled.rawValue
    }

    #if DEBUG
    /// `-SillStyleToggleAt <s>[,<s>…]`: at each of these seconds after the connect screen shows, the
    /// style is toggled as the switch beside the title toggles it (`toggleStyle`), so the gates, which
    /// have no finger, store a choice and see it across a relaunch. Once per run.
    private static var styleTogglesScheduled = false

    private func scheduleStyleToggles() {
        guard !Self.styleTogglesScheduled, let spec = UserDefaults.standard.string(forKey: "SillStyleToggleAt") else { return }
        Self.styleTogglesScheduled = true
        let times = spec.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        for at in times {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [self] in
                let from = style
                toggleStyle()
                print("connect: \(from.rawValue) → \(from.toggled.rawValue) at \(at) s, as the switch beside the title does (Sill.connectionStyle \(UserDefaults.standard.string(forKey: ConnectionList.styleKey) ?? "unset"))")
            }
        }
    }
    #endif

    private func column(_ layout: ConnectLayout) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Leading, so the title never jumps sideways when the hint, a row or the card widens the
            // column. Vertically it is still centred (ColumnOverFooter): what adds height moves it up
            // by half as much. It wraps, never truncates, under the home card ("Pair with" and a
            // long Mac name).
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .accessibilityAddTraits(carded ? .isHeader : [])
                .accessibilityFocused($titleFocused)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The switch between rows and tiles: a 44 pt target over the title's line, which it
                // overhangs above and below (an overlay, so the column is laid out as before it). Always
                // (Noah, 2026-10-27: "The list/tiles switch should always show"), whichever style is on
                // and whether or not a Mac is listed; only the card, which takes the title's place, and a
                // link's confirmation leave it out. #117 showed it for tiles alone while the list was the
                // default, which with tiles the default left someone with no Mac who chose the list no way
                // back.
                .overlay(alignment: .trailing) {
                    if !carded, client.pendingLink == nil {
                        Button {
                            toggleStyle()
                        } label: {
                            Image(systemName: style == .tiles ? "list.bullet" : "square.grid.2x2")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Palette.accent)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(style == .tiles ? String(localized: "Show as list") : String(localized: "Show as tiles"))
                    }
                }

            if let link = client.pendingLink {
                LinkConfirmation(link: link, pair: {
                    // The card shows the pairing's progress; should it fail, the scanner (or the
                    // typed path where there is none) is there to try again. Add a Mac's card, even
                    // over the home card: the link may name another Mac.
                    typed = !scannerUsable
                    adding = true
                    client.confirmPendingLink()
                }, cancel: { client.cancelPendingLink() })
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .transition(.opacity.lettingGo)
            } else if adding {
                AddMacCard(client: client, layout: layout, typed: $typed, scannerMode: scannerMode, close: fold, editing: $editing)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .transition((reduceMotion ? AnyTransition.opacity : .opacity.combined(with: .move(edge: .top))).lettingGo)
            } else if let id = addressCard, let mac = client.savedMac(id) {
                // Forgotten while the card was up: the rows come back (the client's problem line
                // never shows, the record it would name is gone).
                AddressCard(client: client, layout: layout, mac: mac, close: foldAddress, editing: $editing)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .transition((reduceMotion ? AnyTransition.opacity : .opacity.combined(with: .move(edge: .top))).lettingGo)
            } else if let mac = homeCard {
                AddMacCard(client: client, layout: layout, typed: $typed, scannerMode: scannerMode, close: fold, editing: $editing,
                           home: mac)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .transition((reduceMotion ? AnyTransition.opacity : .opacity.combined(with: .move(edge: .top))).lettingGo)
            } else {
                // Over a card that comes in their place until its spring is still, and touched no more.
                Group { rows(layout) }.transition(.opacity.lettingGo)
            }
        }
    }

    @ViewBuilder private func rows(_ layout: ConnectLayout) -> some View {
        Text(client.status)
            .font(.system(size: 13))
            .foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.bottom, 4)

        // Which way a remote dial that failed went, under the words it failed with, while they are the status line (#525).
        if let note = client.dialNote, note.status == client.status {
            DialNoteLine(note: note)
        }

        // A file shared into Sill (StreamClient+Files) waits for a session that takes files: once there is one,
        // the stream's chip asks to send it; until then this line says so, with Cancel.
        if let shared = client.filesShared, !client.connected {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "square.and.arrow.up").foregroundStyle(Palette.muted).accessibilityHidden(true)
                Text(DeviceFilesCopy.sharedWaits(shared.names))
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(DeviceFilesCopy.cancel) { client.cancelShared() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityLabel("Don’t send \(DeviceFilesCopy.what(shared.names))")
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
        }

        // A Mac that no longer serves this version said so (GoodbyePolicy's "update", its words the
        // status line above): where to get the new one, while the status line still says why. Not
        // before Sill's App Store address is known (SillLinks): the words say what to do anyway.
        if let notice = client.notice, notice.storeLink, let url = SillLinks.appStore {
            Link(destination: url) {
                Text("Update Sill in the App Store")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the App Store.")
        }

        // Every row of one Mac in its group, a row taken for it by its name too (ConnectionList.tileMac).
        let sections = ConnectionList.sections(for: client.macs, macID: { ConnectionList.tileMac(macID: $0.macID, savedByName: $0.savedByName) },
                                               groups: client.macGroups)
        if style == .list, sections.count <= 1, sections.first?.title == nil {
            ForEach(client.macs) { mac in
                macRow(mac)
            }
        } else {
            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                if let sectionTitle = section.title {
                    Text(ConnectionList.displayName(sectionTitle))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 10)
                        .padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)
                }
                if style == .tiles {
                    let cols = ConnectionList.columns(forWidth: layout.columnWidth, accessibleText: typeSize.isAccessibilitySize)
                    TileGrid(columns: cols) {
                        ForEach(section.items) { mac in
                            macTile(mac)
                        }
                    }
                    .padding(.horizontal, 10)
                } else {
                    ForEach(section.items) { mac in
                        macRow(mac)
                    }
                }
            }
        }

        if client.showsNearbyHint {
            Text("Your Mac has to be on the same Wi\u{2011}Fi network as this \(device), or have Direct Wireless Connection turned on in Sill. Away from home, add it once with a code from your Mac.")
                .font(.system(size: 13))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
            // Once the nearby search runs, a line in the button's place says so, whatever the
            // status line says (a disconnect's message stays there), at the button's height so
            // nothing moves.
            if client.searchingNearby {
                Text("Also looking nearby")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 10)
            } else {
                Button(action: {
                    client.searchNearby()
                    // The button leaves from under VoiceOver's cursor: say what it started.
                    AccessibilityNotification.Announcement(String(localized: "Also looking nearby")).post()
                }) {
                    Text("Search Nearby")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Also looks for a Mac with Direct Wireless Connection turned on, without a Wi\u{2011}Fi network.")
            }
        }

        // Always the last line, from the first frame, so nothing moves when it is needed.
        Button(action: unfold) {
            Text("Add a Mac…")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Pairs this \(device) with a Mac so you can reach it away from home.")
    }

    /// A saved Mac's row or tile: Connect (a Remote row) or Connect Remotely (its network row, to
    /// try the VPN path at home), Group, Show as Tiles/List, Remove Preview Picture, and Forget.
    /// Other Macs' rows have no menu.
    @ViewBuilder private func menu(for mac: FoundMac) -> some View {
        if let id = mac.macID {
            if mac.route == .remote {
                Button { client.connect(to: mac) } label: { Label("Connect", systemImage: "globe") }
            } else if mac.route == .network {
                Button { client.connectRemotely(id) } label: { Label("Connect Remotely", systemImage: "globe") }
            }
            // Only a saved Mac's record can take one, and the card needs the record to name it.
            if client.savedMac(id) != nil {
                Button { unfoldAddress(id) } label: { Label("Add an Address…", systemImage: "plus.circle") }
            }
            let currentGroup = ConnectionList.cleanGroup(client.macGroups[id])
            Menu {
                // One choice of None and the groups: the system's checkmark on the current one, and
                // VoiceOver's "selected".
                Picker("Group", selection: Binding(get: { currentGroup }, set: { client.setGroup($0, for: id) })) {
                    Text("None").tag(String?.none)
                    ForEach(ConnectionList.availableGroups(in: client.macGroups), id: \.self) { group in
                        Text(ConnectionList.displayName(group)).tag(String?.some(group))
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Button { newGroupName = ""; newGroupFor = id } label: {
                    Label("New Group…", systemImage: "folder.badge.plus")
                }
            } label: {
                Label(currentGroup.map { String(localized: "Group: \(ConnectionList.displayName($0))") } ?? String(localized: "Group"), systemImage: "folder")
            }
            Button {
                renameText = client.macNicknames[id] ?? ""
                renameFor = id
            } label: {
                Label(MacTitles.Copy.rename, systemImage: "pencil")
            }
            Button {
                toggleStyle()
            } label: {
                Label(style == .tiles ? String(localized: "Show as List") : String(localized: "Show as Tiles"),
                      systemImage: style == .tiles ? "list.bullet" : "square.grid.2x2")
            }
            if style == .tiles, client.macPreviews[id] != nil {
                Button(role: .destructive) { client.removePreview(for: id) } label: {
                    Label("Remove Preview Picture", systemImage: "photo.badge.minus")
                }
            }
            let name = client.savedMac(id) != nil ? client.displayName(id) : mac.name
            Button(role: .destructive) { client.forget(id) } label: { Label("Forget \(name)", systemImage: "trash") }
        }
    }

    private func macRow(_ mac: FoundMac) -> some View {
        // The kind of link, never the Wi-Fi network's name: that needs Location access, which
        // Sill does not ask for (DiscoveryPolicy.method); "Remote" for a saved Mac dialed away
        // from home; at home, what a tap does first when it pairs ("Not paired", "Wired" over
        // the cable) or cannot connect ("Update Sill"), with VoiceOver's label and hint for it
        // (DiscoveryPolicy.RowWord). The row a tap's ask is waiting on is lit, as the drawer
        // lights the app on screen, while the status line says "Pairing with…".
        DrawerRow(height: 50, highlighted: asking(mac),
                  title: title(mac), trailing: mac.word,
                  action: { client.connect(to: mac) }) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.iconFallback)
                Image(systemName: client.macSymbol(mac))
                    .font(.system(size: 16))
                    .foregroundStyle(.white)
            }
            .frame(width: 32, height: 32)
        }
        .accessibilityLabel(rowLabel(mac))
        .accessibilityHint(rowHint(mac))
        .contextMenu { menu(for: mac) }
    }

    /// The row or tile a tap's ask is waiting on.
    private func asking(_ mac: FoundMac) -> Bool {
        client.homeAsk.map { ($0.isWaiting || $0.phase == .asking && !$0.plugged) && $0.target.row == mac.id } ?? false
    }

    /// A row's or tile's title (MacTitles.row): this device's name for the saved Mac on a row that is proven to
    /// be it (its tag resolved, or its Remote row), else the name the network lists.
    private func title(_ mac: FoundMac) -> String {
        MacTitles.row(listed: mac.name, macID: mac.macID, saved: { id in
            client.macNicknames[id] != nil && client.savedMac(id) != nil ? client.displayName(id) : nil
        })
    }

    /// VoiceOver reads a nicknamed Mac's own name after its title: "Studio, Mac mini, Wi‑Fi".
    private func rowLabel(_ mac: FoundMac) -> String {
        let name = MacTitles.Copy.spoken(title: title(mac), own: mac.name)
        return mac.route == .remote ? String(localized: "\(name), Remote")
            : mac.homeWord.label(name: name) + VersionTXT.spoken(version: mac.version, saysRoute: mac.homeWord.saysRoute)
    }

    private func rowHint(_ mac: FoundMac) -> String {
        mac.route == .remote ? String(localized: "Connects through your VPN or the internet.")
            : mac.homeWord == .pairsOverCable && mac.cableAsks ? CableAskPolicy.Copy.hint(mac: mac.name)
            : mac.homeWord.hint(name: mac.name, device: device, direct: mac.direct)
    }

    private func macTile(_ mac: FoundMac) -> some View {
        let highlighted = asking(mac)
        // Every row of one Mac shows its one picture: Wired, Wi-Fi, Direct and Remote (ConnectionList.tileMac).
        let preview = ConnectionList.tileMac(macID: mac.macID, savedByName: mac.savedByName).flatMap { client.macPreviews[$0] }
        return Button(action: { client.connect(to: mac) }) {
            VStack(alignment: .leading, spacing: 0) {
                // The band sets the size; the picture fills it as an overlay, which never sizes the
                // tile, and is clipped to it. In the band's place, a picture wider than its cell (a
                // 16:9 or 2.39:1 screen) made the tile wider than its column.
                Rectangle()
                    .fill(Palette.iconFallback.opacity(0.35))
                    .frame(height: 92)
                    .overlay {
                        if let preview {
                            Image(uiImage: preview)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Image(systemName: client.macSymbol(mac))
                                .font(.system(size: 24))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                    .clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(mac))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.text)
                        // Up to two lines, and a name too long for those cut in its middle, so that its end shows: Macs
                        // named alike ("Noah's MacBook Pro", "Noah's MacBook Air") differ at the end. Always the lines
                        // it wants, never fewer for a height a rounding short.
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let word = mac.word {
                        Text(word)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                // As tall as its row's tallest tile (TileGrid): the words under the band in line with its neighbour's,
                // a name with no word under it in the middle, as ever.
                .frame(maxWidth: .infinity, minHeight: 46, maxHeight: .infinity, alignment: mac.word == nil ? .leading : .topLeading)
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(highlighted ? Palette.accent.opacity(0.22) : Palette.control))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(highlighted ? Palette.accent.opacity(0.55) : Color.white.opacity(0.08), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(rowLabel(mac))
        .accessibilityHint(rowHint(mac))
        .contextMenu { menu(for: mac) }
    }

    private func unfold() {
        client.cancelHomeAsk()      // a tap's ask still waiting for its answer: Add a Mac is another way
        client.pairing = .idle
        typed = !scannerUsable
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.3, bounce: 0.1)) {
            adding = true
            addressCard = nil
        }
        titleFocused = true
    }

    /// The Mac shows its code: its card, on the scanner (the typed path where there is none). The
    /// pairing is left as it is: the DEBUG gates type the code as the answer arrives.
    private func unfoldHome(_ mac: String) {
        typed = !scannerUsable
        editing = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.3, bounce: 0.1)) {
            adding = false
            homeCard = mac
            addressCard = nil
        }
        titleFocused = true
    }

    /// Cancel, Esc and the escape gesture, on either card: the ask or pairing in flight stops, and
    /// the rows come back.
    private func fold() {
        client.cancelPairing()
        editing = false
        withAnimation(.easeOut(duration: 0.18)) {
            adding = false
            homeCard = nil
            addressCard = nil
        }
        titleFocused = true
    }

    /// The home card's ask ended some other way: nothing left to cancel.
    private func foldHome() {
        editing = false
        withAnimation(.easeOut(duration: 0.18)) { homeCard = nil }
        titleFocused = true
    }

    /// A saved Mac's Add an Address card, from its row's or tile's menu: the rows fold away for it,
    /// and a tap's ask still waiting for its answer stops (as Add a Mac's unfold does): its reply
    /// would take this card's place with the home card, and the address being typed with it.
    private func unfoldAddress(_ macID: String) {
        client.cancelHomeAsk()
        editing = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.3, bounce: 0.1)) {
            adding = false
            homeCard = nil
            addressCard = macID
        }
        titleFocused = true
    }

    /// Cancel, Esc and the escape gesture on the address card: nothing to stop, the rows come back.
    private func foldAddress() {
        editing = false
        withAnimation(.easeOut(duration: 0.18)) { addressCard = nil }
        titleFocused = true
    }

    // MARK: The footer

    /// For someone who found Sill here first, and for App Review: what else it needs, where to get
    /// it, where to get help, and the privacy policy; and this app's version, for a bug report. Muted
    /// and 13 pt like the status line, but it follows the text size, up to the Settings panel's cap
    /// (the column keeps its fixed sizes); it wraps, never truncates. Each link opens in Safari (a
    /// Link hands its URL to the environment's openURL), and VoiceOver reads it as a link. The
    /// addresses are SillLinks'.
    ///
    /// The version (VersionLine, docs/version-label-plan.md) sits at the footer's trailing edge, on a
    /// line the footer has wherever it fits there, so the footer is no taller for it and the column
    /// never moves for it (ColumnOverFooter measures this view): after "Needs the free Sill app on your
    /// Mac." (every screen from 390 pt wide at the default text size); else a line of its own under
    /// the links on one line; else, the links on two lines, beside Support and the privacy policy, or
    /// beside the download link, the shorter; else a line of its own under those. VoiceOver reads it
    /// last in the footer, wherever it is.
    private func footer(_ layout: ConnectLayout) -> some View {
        Group {
            if let version = VersionLabel.shown {
                ViewThatFits(in: .horizontal) {
                    // After the sentence; the links are on one line whenever this fits.
                    VStack(alignment: .leading, spacing: 8) {
                        atLineEnd(needsMac, version)
                        linksOnOneLine
                    }
                    // A line of its own under the links on one line.
                    VStack(alignment: .leading, spacing: 8) {
                        needsMac
                        linksOnOneLine
                        onItsOwnLine(version)
                    }
                    // The links on two lines: beside Support and the privacy policy, else beside the
                    // download link, the shorter.
                    VStack(alignment: .leading, spacing: 8) {
                        needsMac
                        VStack(alignment: .leading, spacing: 2 * Self.linkReach) {
                            downloadLink
                            atLineEnd(supportAndPrivacy, version)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        needsMac
                        VStack(alignment: .leading, spacing: 2 * Self.linkReach) {
                            atLineEnd(downloadLink, version)
                            supportAndPrivacy
                        }
                    }
                    // A line of its own under the two lines of links.
                    VStack(alignment: .leading, spacing: 8) {
                        needsMac
                        linksOnTwoLines
                        onItsOwnLine(version)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    needsMac
                    links
                }
            }
        }
        // One container, so VoiceOver can read the version after the links (VersionLine's sort
        // priority) where it is drawn beside the sentence above them.
        .accessibilityElement(children: .contain)
        .font(.footnote)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 10)
        // Under the column's own edge and as wide as the rows, so the two line up; on a screen
        // narrower than 412 pt (a phone, a window in Slide Over) that is the screen's width less
        // the margins, so the links go to a second line rather than past the edge.
        .frame(width: layout.columnWidth, alignment: .leading)
        .padding(.leading, layout.columnX)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Room for the last link's tap area, which then stays on the screen.
        .padding(.bottom, Self.linkReach)
    }

    /// The least room between the version and the words before it on their line.
    private static let versionGap: CGFloat = 12

    /// The version at the end of a line of the footer, at its trailing edge. The gap is the version's
    /// own padding, so it is part of the line's width when ViewThatFits asks whether the line fits
    /// (the Spacer beside it asks for none). Read after the links (the footer is one container).
    private func atLineEnd(_ words: some View, _ version: VersionLabel) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            words
            Spacer(minLength: 0)
            VersionLine(label: version).padding(.leading, Self.versionGap).accessibilitySortPriority(-1)
        }
    }

    /// The version on a line of its own under the links, at the trailing edge, and behind them: the
    /// links' tap areas reach 14 pt below their words, into this line, as they reached below the
    /// footer's last line before.
    private func onItsOwnLine(_ version: VersionLabel) -> some View {
        VersionLine(label: version)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilitySortPriority(-1)
            .zIndex(-1)
    }

    private var needsMac: some View {
        Text("Needs the free Sill app on your Mac.")
            .foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// All three on one line while they fit, else the download link over the other two, the lines
    /// far enough apart that their tap areas meet without overlapping. Upward the areas reach a
    /// little into the line above, which is plain text.
    private var links: some View {
        ViewThatFits(in: .horizontal) {
            linksOnOneLine
            linksOnTwoLines
        }
    }

    private var linksOnOneLine: some View {
        HStack(spacing: 0) {
            downloadLink
            linkSeparator
            supportAndPrivacy
        }
    }

    private var linksOnTwoLines: some View {
        VStack(alignment: .leading, spacing: 2 * Self.linkReach) {
            downloadLink
            supportAndPrivacy
        }
    }

    private var downloadLink: some View {
        footerLink("Get it at \(SillLinks.siteName)", to: SillLinks.download)
    }

    /// Support, then the privacy policy, on one line.
    private var supportAndPrivacy: some View {
        HStack(spacing: 0) {
            footerLink("Support", to: SillLinks.support)
            linkSeparator
            footerLink("Privacy Policy", to: SillLinks.privacy)
        }
    }

    /// The dot between two links on a line. VoiceOver skips it.
    private var linkSeparator: some View {
        Text(" · ")
            .foregroundStyle(Palette.muted)
            .accessibilityHidden(true)
    }

    private func footerLink(_ title: LocalizedStringKey, to url: URL) -> some View {
        Link(destination: url) {
            Text(title)
                .foregroundStyle(Palette.accent)
                // A link centres a label that wraps (a longer address); keep it on the footer's edge.
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Self.linkReach)
                .contentShape(Rectangle())
        }
        .padding(.vertical, -Self.linkReach)
    }
}

/// This app's version and build, "Sill 0.6.2 (1400)" (VersionLabel), at the bottom of the connect
/// screen's footer and as the Settings panel's last line (Noah, 2026-11-11; docs/version-label-plan.md),
/// in the muted colour, at the size of the text around it (the footnote style both give it). One
/// element for VoiceOver, "Sill version 0.6.2, build 1400". A long press offers Copy (a context menu:
/// a tap and a scroll pass by), which puts the words shown on the clipboard for a bug report;
/// VoiceOver has it as an action. Copy Details for Support beside it adds what support asks for: the device, its
/// network, and how Sill last ended when nobody ended it (LastClose, issue #526). It wraps rather than truncate, on a screen too narrow for it.
struct VersionLine: View {
    let label: VersionLabel

    var body: some View {
        Text(label.text)
            .foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .contextMenu {
                Button("Copy", systemImage: "doc.on.doc", action: copy)
                Button(Self.detailsTitle, systemImage: "list.clipboard", action: copyDetails)
            }
            .accessibilityLabel(label.spoken)
            .accessibilityAction(named: "Copy", copy)
            .accessibilityAction(named: Self.detailsTitle, copyDetails)
    }

    private func copy() {
        StreamClient.copyFromSill(label.text)
    }

    static let detailsTitle = "Copy Details for Support"

    private func copyDetails() {
        let details = LastCloseKeeper.shared.details
        #if DEBUG
        print("details for support, copied:\n\(details)")
        #endif
        StreamClient.copyFromSill(details)
    }
}

/// Which way a remote dial that failed went ("Sill tried 100.101.102.103 over cellular, not through your VPN."), under the
/// status line it failed with, and Copy, which puts the dial's whole report on the clipboard for a bug report (DialNote,
/// DialReport, issue #525): a button, not a long press, so that someone asked for it can find it.
struct DialNoteLine: View {
    let note: DialNote
    @State private var copied = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(note.line)
                .font(.system(size: 13))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(action: copy) {
                Text(copied ? DialReport.Copy.copied : DialReport.Copy.button)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    // About 44 pt to tap, which the layout never sees (as the footer's links).
                    .padding(.vertical, 14)
                    .padding(.horizontal, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -14)
            .padding(.horizontal, -10)
            .accessibilityLabel(copied ? DialReport.Copy.copied : DialReport.Copy.spoken)
            .accessibilityHint(DialReport.Copy.hint)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .onChange(of: note) { _, _ in copied = false }
    }

    private func copy() {
        UIPasteboard.general.string = note.copied
        AccessibilityNotification.Announcement(DialReport.Copy.copied).post()
        withAnimation(.easeOut(duration: 0.15)) { copied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation(.easeOut(duration: 0.2)) { copied = false } }
    }
}

extension VersionLabel {
    /// This app's, from its bundle's Info.plist. DEBUG: `-SillAppVersion <v>` and `-SillAppBuild <b>`
    /// stand in for the bundle's values in the label alone (not the hello), so the harness photographs
    /// a long version or a missing one (an empty value) without another build.
    static let shown: VersionLabel? = {
        var info = Bundle.main.infoDictionary ?? [:]
        #if DEBUG
        if let v = UserDefaults.standard.string(forKey: "SillAppVersion") { info["CFBundleShortVersionString"] = v }
        if let b = UserDefaults.standard.string(forKey: "SillAppBuild") { info["CFBundleVersion"] = b }
        #endif
        return VersionLabel(info: info)
    }()
}

/// The connect screen's tiles, every tile of a row as tall as its tallest (ConnectionList.tileFrames): in a LazyVGrid
/// each kept its own height, so one without a word under its name stood out of line with its neighbour. Nothing is
/// lost by laying them all out: there are as many as there are Macs.
private struct TileGrid: Layout {
    let columns: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ConnectionList.twoColumnMinWidth
        return CGSize(width: width, height: frames(width: width, subviews).last?.maxY ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (tile, frame) in zip(subviews, frames(width: bounds.width, subviews)) {
            tile.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading,
                       proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let tile = ProposedViewSize(width: ConnectionList.tileWidth(width: width, columns: columns), height: nil)
        return ConnectionList.tileFrames(heights: subviews.map { $0.sizeThatFits(tile).height }, width: width, columns: columns)
    }
}

/// The connect screen's column inside the scroll view that sits above its footer. The column sits
/// where it would without a footer: centred in `centreHeight` (the whole height, or the Duo's top
/// half) or, while a field has the keyboard, at the top. A column that would come within `gap` of
/// the footer rises to keep it, but never closer than 16 pt to the top. The content is then exactly
/// the scroll view's height, so nothing scrolls; a column that cannot keep both makes the content
/// taller, with the same 16 pt above it, and scrolls. So at the switch the column neither moves nor
/// jumps: it rises until it is 16 pt from the top, and from there it scrolls.
///
/// The second subview is the footer again, hidden, which only gives the footer's height: the scroll
/// view is `visibleHeight` less that, and its content never learns its container's height. In the
/// Duo's laptop pose the scroll view is the room above the fold instead (`scrollHeight`).
private struct ColumnOverFooter: Layout {
    /// The height the column is centred in, from the top.
    let centreHeight: CGFloat
    /// The scroll view and the footer together: the screen's height.
    let visibleHeight: CGFloat
    /// The scroll view's own height when it is not the screen less the footer: the laptop pose's
    /// room above the fold.
    var scrollHeight: CGFloat? = nil
    let gap: CGFloat
    /// A field has the keyboard: the column at the top.
    let atTop: Bool
    /// The least room above the column, however it sits: risen, at the top or scrolling.
    private let topRoom: CGFloat = 16

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let (column, footer) = sizes(width: proposal.width, subviews) else { return .zero }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? max(column.width, footer.width)
        let room = scrollHeight ?? (visibleHeight - footer.height)
        // A point short of the scroll view while it fits, so no rounding ever lets it scroll.
        return CGSize(width: width, height: fits(column: column.height, room: room) ? max(0, room - 1)
                                                                                   : topRoom + column.height + gap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let (column, footer) = sizes(width: bounds.width, subviews) else { return }
        let room = scrollHeight ?? (visibleHeight - footer.height)
        let y: CGFloat
        if !fits(column: column.height, room: room) || atTop {
            y = topRoom
        } else {
            let centred = centreHeight / 2 - column.height / 2
            let clear = room - gap - column.height
            y = max(topRoom, min(centred, clear))
        }
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + y), anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: column.height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: footer.height))
    }

    /// Whether the column keeps the room above it and the gap below without scrolling.
    private func fits(column: CGFloat, room: CGFloat) -> Bool {
        topRoom + column + gap <= room
    }

    /// The column's and the footer's heights at this width, each as tall as it wants.
    private func sizes(width: CGFloat?, _ subviews: Subviews) -> (CGSize, CGSize)? {
        guard subviews.count == 2 else { return nil }
        let proposal = ProposedViewSize(width: width, height: nil)
        return (subviews[0].sizeThatFits(proposal), subviews[1].sizeThatFits(proposal))
    }
}
