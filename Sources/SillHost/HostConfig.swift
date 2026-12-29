import CoreGraphics
import StreamProtocol

/// The host's knobs, as one value. The CLI streams with `standard` (plus its --virtual-display and
/// --direct-wireless flags); the menu bar app starts from `app`, the same values with the virtual display
/// and Send Audio on, and lets Settings change them while it runs. Change `standard`, rebuild, measure: both pick it up.
///
/// The coordinator takes a new value only between pipelines (inside `select`), so one pipeline
/// never mixes two settings. See `StreamCoordinator.setTarget`.
package struct HostConfig: Equatable, Sendable {
    /// Ceiling for the stream rate; each device asks for its own panel's rate (60 until it does).
    package var maxFPS: Int
    /// 2 = Retina capture, 1 = points (much cheaper). Pixels per point at most: a capture runs at the
    /// lesser of this and its display's own scale (CaptureScale), so on a 1x display both are 1x.
    package var captureScale: CGFloat
    /// Bits per second per 60 fps; a faster stream gets proportionally more.
    package var bitrate: Int
    /// The away quality (docs/remote-bundle-plan.md §5): what streams while every connected device is
    /// away from home (through a VPN or over the internet). Per 60 fps and 2/1, like `bitrate` and
    /// `captureScale`, which are the home quality: what the Mac's menu sets and what runs while any
    /// device is at home. A device away sets these, never the home pair (`applyingAway`).
    package var awayBitrate: Int
    package var awayCaptureScale: CGFloat
    /// Apple: trades quality for encode speed; try after the baseline.
    package var prioritizeSpeed: Bool
    /// A picked window streams from its own HiDPI virtual display (see VirtualStage). Needs the
    /// AppKit event loop, so the CLI turns it on only with --virtual-display. On in Sill.app (`app`).
    package var virtualDisplay: Bool
    /// Direct Wireless Connection: peer-to-peer Wi-Fi (AWDL) on the listener and its Bonjour
    /// registration, so a device with no network in common can find and reach the Mac. Off by
    /// default: while it is on the kernel keeps AWDL up and the Mac's one radio leaves its Wi-Fi
    /// channel up to ~97 ms every 524 ms (CLAUDE.md, trackpad stutter). The listener's, not the
    /// pipeline's: a change replaces the listener (StreamServer.setPeerToPeer) and never restarts
    /// the stream. On, it rests while a device is connected another way (DirectRest).
    package var directWireless: Bool
    /// Remote access: the remote door runs (TLS 1.3, paired devices only; RemoteAccess). The Mac's
    /// alone: absent from StreamSettings, HostSettingsChange, DeviceSettings.accepted, `applying`
    /// and `restartNeeded`, so no device can widen who reaches the Mac.
    package var remoteAccess: Bool
    /// The remote door's port. 7455 in `standard`; 0 = any free port (SillHost --remote without a
    /// port). Never another port by itself: saved addresses depend on it.
    package var remotePort: Int
    /// The remote door also admits sources outside this Mac's networks and VPNs (a router port
    /// forward).
    package var internetAccess: Bool
    /// Require pairing: the home door admits only paired keys (TLS either way;
    /// docs/home-pairing-plan.md §4.1). The Mac's alone, like Remote Access: absent from
    /// StreamSettings, HostSettingsChange, DeviceSettings.accepted, `applying` and `restartNeeded`.
    /// Counts only on a host whose home door speaks TLS (Sill.app; SillHost --pairing); the CLI's
    /// default plain door has no pairing at all. In Sill.app it is kept with the trust list (the
    /// identity store), never in UserDefaults or a launch argument: any process of this user can
    /// write those, and this is the one switch that would let an unpaired key in.
    package var requirePairing: Bool
    /// Pair over the USB cable without asking (CableAsk): off, this Mac asks on its screen before a device plugged in by
    /// cable is paired. The Mac's alone and kept as Require pairing is, in the identity store.
    package var cablePairsByItself: Bool
    /// Share clipboard with devices (docs/clipboard-plan.md, HostClipboard): a device that asks (kind
    /// 32) is sent the text copied on this Mac while it shares the clipboard, and its own text becomes
    /// this Mac's. The Mac's alone, like Remote Access: absent from StreamSettings,
    /// HostSettingsChange, DeviceSettings.accepted, `applying` and `restartNeeded`, so no device turns
    /// it on. Applied at once (`StreamCoordinator.setTarget`), not between pipelines.
    package var shareClipboard: Bool
    /// Send Audio: every connected device that plays the Mac's sound (its hello lists a codec) gets the
    /// sound of what streams, the streamed window's app or every app for the Desktop (AudioPipeline,
    /// kind 43). Off in `standard` (the CLI's `--audio` opts in), on in Sill.app since 2026-10-27 (`app`):
    /// the Mac keeps playing its own sound, so a device beside it doubles every sound a moment late
    /// until it mutes. The sound's own stream's, not the pipeline's: a change starts
    /// or stops that stream and never restarts the picture (absent from `restartNeeded`), whoever makes
    /// it. One value home or away, set from the Mac's menu and Settings, the CLI's `--audio`, or any
    /// device's Settings panel (`DeviceSettings.accepted`, then `applying` or `applyingAway` like every
    /// shared field: Noah, 2026-10-27, docs/audio-plan.md's Q8 as revised); each device mutes it for
    /// itself alone, and that never reaches the Mac.
    package var sendAudio: Bool
    /// Show this account while another user is on the screen (docs/off-console-plan.md, issue #316): while
    /// another user's session, the login window or nobody holds this Mac's console, devices see this session's
    /// own desktop and windows, to look at, and nothing they send acts on it (LockPolicy's off-console view).
    /// Off in both `standard` and `app`: by default such a Mac shows nothing of this session (0.6.0's rule).
    /// The Mac's alone, like Share clipboard: absent from StreamSettings, HostSettingsChange,
    /// DeviceSettings.accepted, `applying` and `restartNeeded`, so no device turns it on. Applied at once
    /// (`StreamCoordinator.setTarget`: the lock's gate takes it), never by a restart of its own.
    package var offConsoleView: Bool
    /// Include images, under Share clipboard with devices (docs/clipboard-plan.md, "Generation 2"): the
    /// Mac owner's say on images. On, the lists say `clipboard` 2 and the Mac sends an image copied here
    /// to each device whose Include Images is on, and takes the one a device sends with Paste; off, they
    /// say 1 and no image goes either way (ClipboardPolicy.hostGeneration). On in `standard` and `app`
    /// (the evaluation of #300: a device's own switch, off unless turned on, is the one opt-in), the CLI's
    /// `--no-clipboard-images` turns it off. The Mac's alone, like Share clipboard: absent from
    /// StreamSettings, HostSettingsChange, DeviceSettings.accepted, `applying` and `restartNeeded`, so no
    /// device turns it on. Applied at once (`StreamCoordinator.setTarget`), not between pipelines.
    package var shareClipboardImages: Bool
    /// Lock this Mac when the last device leaves (docs/privacy-mode-plan.md, part 1; issues #283 and #275): 30 s after
    /// the last session ends, unless one comes back, the Mac locks and (`lockSleepsDisplay`) its display sleeps
    /// (PrivacyPolicy, PrivacyLock). Off in both `standard` and `app`; the CLI takes it only with --synthetic, and only
    /// Sill.app itself ever locks (PrivacyPolicy.locksForReal: everything else is a dry run). The Mac's alone,
    /// like Share clipboard: absent from StreamSettings, HostSettingsChange, DeviceSettings.accepted, `applying` and
    /// `restartNeeded`, so no device turns it on or off. Applied at once (`StreamCoordinator.setTarget`), never by a
    /// restart. Its two switches below are shown under it, and kept, whatever it says.
    package var lockAfterSession: Bool
    /// Turn off its display too, under Lock this Mac when the last device leaves (#275's half of it, a switch of its
    /// own since the review of PR #402, Noah's "a toggle wherever sensible" of 2026-11-18): once the lock shows, the
    /// displays sleep (`pmset displaysleepnow`); off, the lock screen stays lit until macOS turns the display off. A
    /// lock that fails still puts the display to sleep instead, either way (PrivacyPolicy). On in both `standard` and
    /// `app` (the plan's open decision 6). The Mac's alone, applied at once, like `lockAfterSession`.
    package var lockSleepsDisplay: Bool
    /// Only after a device away from home, under Lock this Mac when the last device leaves (the plan's open decision 5,
    /// a switch since the review of PR #402): the last departure starts the wait only when a session of that visit was
    /// away from home (AwayPolicy.isAway), so an iPad used beside the Mac never locks it. Off in both `standard` and
    /// `app`: every session counts (#283's words). The Mac's alone, applied at once, like `lockAfterSession`.
    package var lockOnlyAfterAway: Bool
    /// Darken this Mac's screen while a device uses it (docs/privacy-mode-plan.md, part 2; issues #133 and #323;
    /// DarkenPolicy, PrivacyScreen): off, only while a device away from home is connected, or whenever one is. Off in
    /// both `standard` and `app`; the CLI takes it only with --synthetic (`--darken=away|any`), where it darkens nothing
    /// and says what it would do; Sill.app's switches are in Settings › Devices (Darken this Mac's screen, and Only while
    /// a device is away from home under it: DarkenPolicy.scope). The Mac's alone, like Share clipboard: absent from
    /// StreamSettings, HostSettingsChange, DeviceSettings.accepted, `applying` and `restartNeeded`, so no device turns it
    /// on or off. Applied at once (`StreamCoordinator.setTarget`), never by a restart.
    package var darkenScreen: Darken
    /// While this Mac's screen is dark, a key or click on it locks it (DarkenPolicy rule 7); off, they reach its apps
    /// unseen and its screen says how to lock it (⌃⌘Q). On in both: it only counts while `darkenScreen` is on. The Mac's
    /// alone, applied at once, like `darkenScreen`.
    package var darkenKeysLock: Bool
    /// How long this Mac's screen stays dark after the last device that darkens it leaves, in case it comes back
    /// (DarkenPolicy rule 6; Settings › Devices' Stay dark after the last device leaves): 5 s (`short`) in both `standard`
    /// and `app` (Noah, 2026-11-24, after his first try: 30 s was too long, "could we make it fast?"), or 30 s
    /// (`long`, the lock's own wait, through which a connection that drops and comes back never shows the desktop).
    /// With Lock this Mac when the last device leaves on, the black holds until the lock whatever this says. The Mac's
    /// alone, applied at once, like `darkenScreen`.
    package var darkenWait: DarkenWait
    /// While this Mac's screen is dark, its pointer is hidden there too (DarkenPolicy rule 15; Settings › Devices' Hide
    /// the pointer too; Noah, 2026-11-24: "The cursor is still shown when darkened"). On in both. The Mac's alone,
    /// applied at once, like `darkenScreen`.
    package var darkenHidesPointer: Bool
    /// After a dropped connection (the Mac stopped hearing the device, or its link stalled: DarkenPolicy.dropped), this
    /// Mac's screen stays dark 30 s, the old cover, whatever `darkenWait` says; a device that leaves on purpose still
    /// gets `darkenWait` (DarkenPolicy rule 6, run 9; Settings › Devices' Stay dark 30 seconds if a connection drops; PR
    /// #400's known defect 1). On in both. The Mac's alone, applied at once, like `darkenScreen`.
    package var darkenCoversDrops: Bool
    /// While this Mac's screen is dark, VoiceOver starting on it locks it, keys locking or passing, since it would read
    /// the covered windows aloud (DarkenPolicy rule 7, run 9; Settings › Devices' Starting VoiceOver on this Mac locks
    /// it; known defect 12). On in both. The Mac's alone, applied at once, like `darkenScreen`.
    package var darkenVoiceOverLocks: Bool
    /// Under Lock this Mac when the last device leaves, while Darken this Mac's screen is on: a visit whose last unlock was
    /// at this Mac itself (DarkenPolicy rule 8's witness) is not locked at its end, and such an unlock during the lock's
    /// wait ends it (PrivacyPolicy, run 9 of PR #400; Settings › Devices' Not if you unlocked it here meanwhile; known
    /// defect 3). On in both; with darkening off it does nothing, so the lock alone is main's. The Mac's alone, applied
    /// at once, like `lockAfterSession`.
    package var lockNotAfterUnlockHere: Bool
    /// While this Mac's screen is dark, its speakers are silent: a muted Core Audio tap of every app's sound, macOS 14.2
    /// and later, with System Audio Recording (DarkenPolicy.Speakers, run 9; Settings › Devices' Silence this Mac's
    /// speakers too; known defect 2; Noah, 2026-11-29: "switch that is off until someone turns it on"). Off in both. The
    /// Mac's alone, applied at once, like `darkenScreen`. Last in the init with a default, so every HostConfig made before
    /// it keeps it off.
    package var darkenSilencesSpeakers: Bool
    /// A Mac with no screen (PR #200, issues #61 and #298): when no real screen works (a MacBook with its lid closed and
    /// nothing attached, a Mac mini with no monitor), Sill makes a display of its own for a device's Desktop, the size of
    /// that device, so its login screen streams and takes the password (HeadlessDesktopPolicy, the coordinator's
    /// `ensureHeadlessDisplayIfNeeded`). On in both `standard` and `app` (Noah on #61: "a Mac with its lid closed or no
    /// monitor gets a display of its own"); the gate also needs the AppKit loop, so the CLI makes one only with
    /// --virtual-display, as #200 did, and `--no-headless-display` turns it off there. Sill.app's switch is in Settings ›
    /// Virtual Display (Noah, 2026-11-18: "Anything that it would make sense to add a toggle to you should add a
    /// toggle"): the display changes the Mac's screens through a private interface, and #380's stops, #333's monitors and
    /// #357 are its known risks. The Mac's alone, like Share clipboard: absent from StreamSettings, HostSettingsChange,
    /// DeviceSettings.accepted, `applying` and `restartNeeded`, so no device turns it on or off. Applied at once
    /// (`StreamCoordinator.adopt`): off removes Sill's display now, on asks again for a Desktop that streams with no
    /// screen.
    package var headlessDisplay: Bool
    /// The Virtual Desktop (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18; #281, #91): a display of Sill's
    /// own after the Mac's screens, the Desktop's last stop, by default the size and refresh rate of the device that shows
    /// it (Noah, 2026-11-18: "should default to resolution and refresh of client device"), there only while a device shows
    /// it or, since 2026-12-24, while one that showed it is connected, and `virtualDesktopWait` after (VirtualDesktopLife). Off in both `standard` and `app` (Noah, 2026-11-11: off by default; the
    /// overview of 2026-11-18: a switch that changes the Mac's screens starts off). Set from the Mac (Sill.app's key
    /// `virtualDesktop`) and from a paired device's Settings panel, home or away (`DeviceSettings.accepted`, then `applying`
    /// or `applyingAway`: open decision 11); never from an unpaired session. Applied at once, never by a restart of the
    /// pipeline (absent from `restartNeeded`).
    package var virtualDesktop: Bool
    /// The Virtual Desktop's size, the person's choice (Noah, 2026-11-18: "allow the user to select resolution"):
    /// "device" (This device, the default: the size of the device that shows it, VirtualDesktopSize.device), "main" (Same
    /// as main display), one of VirtualDesktopSize.offered as "WxH@S", or since 2026-11-25 a size the person typed in the
    /// same form (VirtualDesktopSize.custom: Noah, 2026-11-24, custom sizes up to a device's budget, VirtualDesktopBudget);
    /// anything else is This device (`validated`), and a Sill for Mac before custom sizes reads a typed one so too. Set on
    /// the Mac (Sill.app's Settings › Displays, its key `virtualDesktopSize`; the CLI's --virtual-desktop=…); a device's
    /// pickers and their wire fields are phase 3's. Taken the next time the Virtual Desktop is made.
    package var virtualDesktopSize: String
    /// Its refresh rate: 0 (Automatic, the default: the fastest device's screen's, VirtualDesktopSize.rate), or 24 to 120 Hz
    /// (VirtualDesktopSize.rateAllowed: the picker's 30, 60, 80 and 120, or one typed), whatever the Frame Rate limit, which
    /// holds what is sent; anything else is Automatic (`validated`).
    package var virtualDesktopHz: Int
    /// Use iPhone and iPad cameras (docs/camera-plan.md §10): a paired device whose Share Camera is on may
    /// be Sill Camera, the camera other apps on this Mac choose (CameraReceiver, kind 46). Off in both
    /// `standard` and `app`: a switch that installs something into macOS starts off (the 2026-11-18
    /// overview, §2.1). The Mac's alone, like Share clipboard: absent from StreamSettings,
    /// HostSettingsChange, DeviceSettings.accepted, `applying` and `restartNeeded`, so no device turns it
    /// on; applied at once (`StreamCoordinator.setTarget`). Counts only where a receiver runs: the CLI has
    /// none (it cannot host Sill Camera, so it never says `camera`), a test host has one under
    /// SILL_TEST_CAMERA, and Sill.app gets its own with Sill Camera's extension (the plan's step 8).
    package var deviceCamera: Bool
    /// Crop an upright picture to fill the frame (2026-12-22, docs/camera-plan.md §24; CameraFitPolicy): a device held
    /// upright sends a tall picture and apps take wide ones, so its middle fills the frame, as Continuity Camera's does; off,
    /// the whole picture with black at its sides. On in both `standard` and `app`. The Mac's alone, as `deviceCamera` is, and
    /// read by Sill.app's CameraSink only: at once, with the next picture.
    package var cameraFillsUpright: Bool
    /// Open Apps on the Virtual Desktop (Noah, 2026-11-29: "I'd also like to have a settings toggle (on by default) when the app
    /// launcher is used when virtual desktop is selected, it launches it on the virtual desktop instead of in its own
    /// window"; VirtualDesktopApps): while the stream shows the Virtual Desktop, an app picked from a device's Apps list
    /// opens there and nothing is picked, the devices staying on it; an app open already moves its window over, and back
    /// where it was when the Virtual Desktop goes. A tapped thumbnail picks as before, and so does the Apps list anywhere
    /// else. On in both `standard` and `app` (his "on by default"); the CLI's `--no-virtual-desktop-apps` turns it off.
    /// Set from a paired device's Settings panel, home or away, as the Virtual Desktop's own switch (`DeviceSettings.accepted`),
    /// and kept in Sill.app's key `virtualDesktopApps`. Since 2026-12-15 only for devices on Sill 0.7.x: a device whose hello
    /// says `desktopPick` has Bring Windows to the Desktop in its place, its own switch (DesktopBring.launchRoute), and Sill
    /// for Mac's row for it is gone (its key, `-SillSetAfter` and the CLI's word stay). Read at each launch, never by a
    /// restart of the pipeline (absent from `restartNeeded`).
    package var virtualDesktopApps: Bool
    /// How long the Virtual Desktop stays once the devices that showed it are gone, or, with `virtualDesktopOnlyWhileShown`,
    /// once no device shows it (VirtualDesktopLife's grace; Settings › Displays' Keep it after…): 5 s (`short`) or 30 s (`long`,
    /// through which a connection that drops and comes back finds it and its windows still there). Noah, 2026-11-29, after his
    /// Mac's screens dimmed at its removal 30 s after his iPad stepped off it: "a choice in Settings of 5 or 30 seconds, with
    /// 5 as the default"; 2026-12-26, now that it stays while its device is connected: not gone "unless the app disconnects
    /// for … 30 seconds". So `app` has 30 s, for both rules (one value, one picker), and a wait somebody saved is kept;
    /// `standard` keeps 5 s, or the CLI's removal line would say another number. The Mac's alone,
    /// like `darkenWait`: absent from StreamSettings, HostSettingsChange, DeviceSettings.accepted, `applying` and
    /// `restartNeeded`; a device's sentences about the Virtual Desktop name no wait. Applied at once (`StreamCoordinator.adopt`:
    /// the rule looks again with it). The spacing (VirtualDesktopLife: 3 s between changes, ten a minute) stays either way.
    package var virtualDesktopWait: VirtualDesktopWait
    /// Remove the Virtual Desktop when no device shows it (Settings › Displays; Noah, 2026-12-24: "a toggle that is off by
    /// default, meaning it gets the new behavior"). Off in both `standard` and `app`: it stays for as long as a device that
    /// has shown it is connected, whatever that device shows now, and `virtualDesktopWait` counts from the last one's
    /// disconnect, so no window on it moves to the Mac's screen while a device may step back to it. On: the rule from
    /// 2026-11-11 until then, `virtualDesktopWait` after no device shows it (VirtualDesktopLife.stays). The Mac's alone, like
    /// `virtualDesktopWait`: Sill.app's key `virtualDesktopOnlyWhileShown`, the CLI's --virtual-desktop-only-while-shown,
    /// nothing on the wire. Applied at once (`StreamCoordinator.adopt`: turned on, the wait counts from then), never by a
    /// restart of the pipeline. Not a parameter of `init`: set after it.
    package var virtualDesktopOnlyWhileShown = false
    /// Show the Virtual Desktop on this Mac's screens too (Settings › Displays; ScreenMirror, issue #212): each screen mirrors
    /// it, so the Mac and the device show one desktop at the device's shape. Off in both `standard` and `app`. Nothing while
    /// `virtualDesktop` is off or `darkenScreen` is not. The Mac's alone, like `virtualDesktopOnlyWhileShown`: Sill.app's key
    /// `virtualDesktopMirrored`, the CLI's --virtual-desktop-mirrored, nothing on the wire. Applied at once
    /// (`StreamCoordinator.adopt`), never by a restart of the pipeline. Not a parameter of `init`: set after it.
    package var virtualDesktopMirrored = false
    /// How long after the last device leaves this Mac locks, with Lock this Mac when the last device leaves on (PrivacyPolicy;
    /// Settings › Devices' Wait before locking): 30 s (`long`, the lock's only wait until 2026-12-08) in both `standard`
    /// and `app`, so no Mac's lock changes by itself, or 5 s (`short`). Noah, 2026-12-08, once the log showed it locked
    /// 30 s after he left: "It does work. Make it a choice of 5 or 30 like darkening has." A dropped connection (the Mac
    /// stopped hearing the device, or its link stalled: DarkenPolicy.dropped) still waits 30 s whatever this says, so a
    /// device that drops and comes back never finds the Mac locked. The Mac's alone, like `darkenWait`: absent from
    /// StreamSettings, HostSettingsChange, DeviceSettings.accepted, `applying` and `restartNeeded`. Applied at once to the
    /// next departure (a wait under way keeps its length). Last in the init with a default, so every HostConfig made
    /// before it waits 30 s.
    package var lockWait: LockWait

    /// When this Mac's screen is dark (DarkenPolicy rule 2): never, while a device away from home is connected (the
    /// remote door from a VPN, the internet or a relay on this Mac), or while any device is.
    package enum Darken: String, CaseIterable, Equatable, Sendable {
        case off, away, any
    }

    /// How long this Mac's screen stays dark after the last device leaves (`darkenWait`): Settings' two choices, in
    /// seconds (their raw values, as saved and as the CLI's `--darken-wait=5|30` takes them).
    package enum DarkenWait: Int, CaseIterable, Equatable, Sendable {
        case short = 5, long = 30
        package var seconds: Double { Double(rawValue) }
    }
    /// Share files with devices (docs/files-plan.md, FileHub): a paired device sends files to this Mac, which
    /// keeps them in `filesFolder`, marked as downloaded. On in `standard` and `app` (the plan's question 1:
    /// every transfer is a person's act on a paired device, as the clipboard), and only on a host with an
    /// identity (the CLI's plain door, which no device can pair with, takes none: `WindowList.files` is left
    /// out there). The Mac's alone, like Share clipboard: absent from StreamSettings, HostSettingsChange,
    /// DeviceSettings.accepted, `applying` and `restartNeeded`, so no device turns it on. Applied at once
    /// (`StreamCoordinator.setTarget`): off stops every transfer.
    package var shareFiles: Bool
    /// Where files from devices are kept: a folder's path, nil for Downloads › Sill (FileStore.defaultDestination),
    /// a folder Sill makes, so macOS asks nothing. The Mac's alone, as `shareFiles`.
    package var filesFolder: String?
    /// Sync the Sill Folder with Devices (docs/files-sync-plan.md, FolderSync): ~/Sill Folder kept in sync with each
    /// paired device that turns on its own Sync the Sill Folder, while it is connected. Off unless turned on (Noah's
    /// rule for new behaviour), and only on a host with an identity (`WindowList.sync` is left out at the CLI's plain
    /// door). The Mac's alone, as `shareFiles`; applied at once: off stops every round and its transfers.
    package var syncFolder: Bool
    /// Let devices unlock this Mac (Settings › Devices; kind 51, UnlockTyping; docs/unlock-biometric-plan.md): a paired
    /// device that keeps this Mac's password behind its Face ID or Touch ID may have this Mac type it at its own lock
    /// screen. Off in both `standard` and `app`: a Mac takes its password from a device only once its user says so.
    /// The Mac's alone, as `shareFiles`: no device turns it on. Applied at once (`StreamCoordinator.setTarget`): off,
    /// the lists leave `unlockTyping` out and kind 51 is refused.
    package var unlockByDevices: Bool
    /// Use iPhone and iPad controllers (docs/game-controller-plan.md, PadHub): a controller connected to a paired
    /// device becomes a game controller on this Mac while it plays. Off in `standard` and `app`. The Mac's alone, as
    /// `shareFiles`: absent from StreamSettings, HostSettingsChange and DeviceSettings, so no device turns it on.
    /// Applied at once (`StreamCoordinator.setTarget`): off removes every player.
    package var deviceControllers: Bool

    /// How long after the last device leaves this Mac locks (`lockWait`): Settings' two choices, in seconds (their raw
    /// values, as saved and as the CLI's `--lock-wait=5|30` takes them), as the darkening's are.
    package enum LockWait: Int, CaseIterable, Equatable, Sendable {
        case short = 5, long = 30
        package var seconds: Double { Double(rawValue) }
    }

    /// How long the Virtual Desktop stays once no device shows it (`virtualDesktopWait`): Settings' two choices, in seconds
    /// (their raw values, as saved and as the CLI's `--virtual-desktop-wait=5|30` takes them), as the darkening's are.
    package enum VirtualDesktopWait: Int, CaseIterable, Equatable, Sendable {
        case short = 5, long = 30
        package var seconds: Double { Double(rawValue) }
    }
    /// Use iPhone and iPad microphones (docs/microphone-plan.md §3.3): a paired device whose Share Microphone
    /// is on may be Sill Microphone, the microphone other apps on this Mac choose (MicrophoneReceiver, kind 48).
    /// Off in both `standard` and `app`: a switch that installs something into macOS starts off (the 2026-11-18
    /// overview, §2.1). The Mac's alone, like Share clipboard: absent from StreamSettings, HostSettingsChange,
    /// DeviceSettings.accepted, `applying` and `restartNeeded`, so no device turns it on; applied at once
    /// (`StreamCoordinator.setTarget`). Counts only where a receiver runs: the CLI has none (it cannot feed
    /// Sill Microphone, so it never says `microphone`), a test host has one under SILL_TEST_MIC_SINK, and
    /// Sill.app gets its own with Sill Microphone, the plan's next part.
    package var deviceMicrophone: Bool

    /// Fill the Picture (issue #518; Noah, 2026-12-15: "Fill the picture when an app can't shrink"): a window whose app will
    /// not make it as small as the device's picture is made wider or taller, in the picture's shape, instead of coming with
    /// black bars; its text keeps its size (StageFill). On in both `standard` and `app`; the CLI's `--no-fill-picture` turns
    /// it off, and a Mac whose user or device turned it off keeps it off. Set from the Mac (Sill.app's key `fillPicture`,
    /// Settings › Displays) and from a device's Settings, home or away, as Virtual Display is (`DeviceSettings.accepted`).
    /// A change sizes the window streaming again (`restartNeeded`). Not a parameter of `init`: set after it.
    package var fillPicture = true

    /// Follow apps in full screen (Noah, 2026-12-25; FullScreenPick.Handover): an app that streams from the Mac's full screen
    /// brings another app's forward just after a device's own tap, key or button, and the stream goes to that one. On in
    /// both `standard` and `app`. The Mac's alone, as `shareFiles`: absent from StreamSettings, HostSettingsChange and
    /// DeviceSettings, so no device changes it. Read at each look: a change restarts nothing. Set after `init`, as
    /// `fillPicture` is.
    package var followsFullScreenApps = true
    /// Devices Can Run Your Shortcuts (Settings › Devices; kind 67's `shortcut`, MacKeyHub): a paired device's key row lists
    /// the shortcuts of this Mac's Shortcuts app and runs one. On in both `standard` and `app`: whoever holds a paired device
    /// can open the Shortcuts app through it anyway. The Mac's alone, as `unlockByDevices`: no device turns it on. Applied at
    /// once (`StreamCoordinator.setTarget`): off, the lists leave `shortcut` out and an ask for one is refused. Not a parameter
    /// of `init`: set after it.
    package var shortcutsByDevices = true

    /// HDR (HDRPolicy): today's 8-bit picture, or a 10-bit one in PQ, while every connected
    /// device's screen shows HDR; HLG, which is not offered, is SDR (`HDRChoice.asOffered`), whoever sets it. Off in
    /// both `standard` and `app`. Set from the Mac (Sill.app's key `hdr`, Settings › Displays; the row Color; the CLI's `--hdr=hdr`) and from a paired device's
    /// Settings, home or away, as the Virtual Desktop's own switch (`DeviceSettings.accepted`). A change makes the Virtual
    /// Desktop anew, or starts its stream again (`StreamCoordinator.lookAtHDR`). Not a parameter of `init`: set after it.
    package var hdr = HDRChoice.off { didSet { hdr = hdr.asOffered } }

    /// Native Touch (NativeTouchPolicy; docs/steps/2026-12-26-native-touch-next.md): a device whose Touch Mode is Native Touch
    /// has its fingers reach this Mac's apps as touches. On in `app` (Noah, 2026-12-26: "Also on the Mac side, it should
    /// default to on for native touch"), off in `standard`: only Sill.app can make a touchscreen. Nothing is made until a
    /// device asks. The Mac's alone, as `shareFiles`: absent from StreamSettings, HostSettingsChange and DeviceSettings.
    /// Applied at once (`StreamCoordinator.setTarget`): off removes the touchscreen, and the lists say nothing of it. Not a
    /// parameter of `init`: set after it.
    package var nativeTouch = false

    /// Every knob is required, so the compiler finds each place that builds one when a knob is added.
    package init(maxFPS: Int, captureScale: CGFloat, bitrate: Int, awayBitrate: Int, awayCaptureScale: CGFloat,
                 prioritizeSpeed: Bool, virtualDisplay: Bool, directWireless: Bool, remoteAccess: Bool, remotePort: Int,
                 internetAccess: Bool, requirePairing: Bool, shareClipboard: Bool, sendAudio: Bool, shareClipboardImages: Bool,
                 offConsoleView: Bool, lockAfterSession: Bool, lockSleepsDisplay: Bool, lockOnlyAfterAway: Bool,
                 darkenScreen: Darken, darkenKeysLock: Bool, headlessDisplay: Bool,
                 virtualDesktop: Bool, virtualDesktopSize: String, virtualDesktopHz: Int,
                 darkenWait: DarkenWait, darkenHidesPointer: Bool, virtualDesktopApps: Bool,
                 shareFiles: Bool, filesFolder: String?,
                 darkenCoversDrops: Bool, darkenVoiceOverLocks: Bool, lockNotAfterUnlockHere: Bool,
                 virtualDesktopWait: VirtualDesktopWait, darkenSilencesSpeakers: Bool = false, lockWait: LockWait = .long,
                 syncFolder: Bool = false, unlockByDevices: Bool = false, deviceControllers: Bool = false,
                 deviceMicrophone: Bool = false, deviceCamera: Bool = false, cablePairsByItself: Bool = false,
                 cameraFillsUpright: Bool = true) {
        self.maxFPS = maxFPS
        self.captureScale = captureScale
        self.bitrate = bitrate
        self.awayBitrate = awayBitrate
        self.awayCaptureScale = awayCaptureScale
        self.prioritizeSpeed = prioritizeSpeed
        self.virtualDisplay = virtualDisplay
        self.directWireless = directWireless
        self.remoteAccess = remoteAccess
        self.remotePort = remotePort
        self.internetAccess = internetAccess
        self.requirePairing = requirePairing
        self.cablePairsByItself = cablePairsByItself
        self.shareClipboard = shareClipboard
        self.sendAudio = sendAudio
        self.shareClipboardImages = shareClipboardImages
        self.offConsoleView = offConsoleView
        self.lockAfterSession = lockAfterSession
        self.lockSleepsDisplay = lockSleepsDisplay
        self.lockOnlyAfterAway = lockOnlyAfterAway
        self.darkenScreen = darkenScreen
        self.darkenKeysLock = darkenKeysLock
        self.headlessDisplay = headlessDisplay
        self.virtualDesktop = virtualDesktop
        self.virtualDesktopSize = virtualDesktopSize
        self.virtualDesktopHz = virtualDesktopHz
        self.darkenWait = darkenWait
        self.darkenHidesPointer = darkenHidesPointer
        self.virtualDesktopApps = virtualDesktopApps
        self.shareFiles = shareFiles
        self.filesFolder = filesFolder
        self.darkenCoversDrops = darkenCoversDrops
        self.darkenVoiceOverLocks = darkenVoiceOverLocks
        self.lockNotAfterUnlockHere = lockNotAfterUnlockHere
        self.darkenSilencesSpeakers = darkenSilencesSpeakers
        self.virtualDesktopWait = virtualDesktopWait
        self.lockWait = lockWait
        self.syncFolder = syncFolder
        self.unlockByDevices = unlockByDevices
        self.deviceControllers = deviceControllers
        self.deviceMicrophone = deviceMicrophone
        self.deviceCamera = deviceCamera
        self.cameraFillsUpright = cameraFillsUpright
    }

    /// The spike's knobs, formerly the `let`s at the top of the CLI's main.swift: the CLI's values, and
    /// the app's but for the virtual display, Send Audio, Native Touch and the Virtual Desktop's wait (`app`). Virtual display off here: the CLI turns it on
    /// with --virtual-display, which runs the AppKit loop the display needs. Direct Wireless off in
    /// both (Noah, 2026-09-24): AWDL costs every Wi-Fi stream its steadiness, and a shared network needs
    /// none of it. Remote access and internet access off in both: only the Mac's own user widens
    /// exposure. 7455 is unassigned at IANA and below the ephemeral range. Away from home, Low ·
    /// Standard (Noah, 2026-09-25): a slow connection never starts at the home quality. Require
    /// pairing on: a home door that speaks TLS admits only paired devices until the Mac's user says
    /// otherwise. Share clipboard with devices on (2026-10-14): each device has its own switch too; and
    /// its Include images on, the Mac owner's veto (each device's Include Images is off until turned on).
    /// Send Audio off here; Sill.app's is on since 2026-10-27
    /// (`app`). Lock this Mac when the last device leaves off in both: a Mac locks by itself only once its user says so;
    /// under it, Turn off its display too on and Only after a device away from home off (the plan's recommendations).
    /// Darken this Mac's screen off in both, its keys locking once it is on: a screen goes dark only by its user's choice;
    /// once on, dark 5 s after the last device leaves and the pointer hidden on the black (Noah, 2026-11-24); 30 s after a
    /// dropped connection, VoiceOver starting locks the Mac, and the lock spares a visit unlocked at the Mac (run 9).
    /// A Mac with no screen's display on in both (Noah on #61); without the AppKit loop none is made. The
    /// Virtual Desktop off in both (Noah, 2026-11-11), and apps opened on it, once it is on, in both (Noah, 2026-11-29);
    /// it stays while a device that showed it is connected (Noah, 2026-12-24) and 5 s after (Noah, 2026-11-29). The lock waits 30 s after the last device leaves, as it
    /// always did, until its user picks 5 (Noah, 2026-12-08).
    package static let standard = HostConfig(maxFPS: 120, captureScale: 2, bitrate: 15_000_000,
                                             awayBitrate: 4_000_000, awayCaptureScale: 1,
                                             prioritizeSpeed: false, virtualDisplay: false, directWireless: false,
                                             remoteAccess: false, remotePort: 7455, internetAccess: false,
                                             requirePairing: true, shareClipboard: true, sendAudio: false,
                                             shareClipboardImages: true,
                                             offConsoleView: false, lockAfterSession: false,
                                             lockSleepsDisplay: true, lockOnlyAfterAway: false,
                                             darkenScreen: .off, darkenKeysLock: true,
                                             headlessDisplay: true, virtualDesktop: false,
                                             virtualDesktopSize: VirtualDesktopSize.deviceChoice, virtualDesktopHz: 0,
                                             darkenWait: .short, darkenHidesPointer: true, virtualDesktopApps: true,
                                             shareFiles: true, filesFolder: nil,
                                             darkenCoversDrops: true, darkenVoiceOverLocks: true, lockNotAfterUnlockHere: true,
                                             virtualDesktopWait: .short,
                                             lockWait: .long, deviceMicrophone: false, deviceCamera: false)

    /// Sill.app's defaults: `standard` with the virtual display on (Noah, 2026-10-27: "have Virtual
    /// Desktop on by default. Of course, if a user changes a setting remember their choice for future
    /// sessions as you do now"). HostSettings registers these, so a key the Mac's user or a device ever
    /// set (`virtualDisplay` in me.saffer.sill.mac) always wins, and only an install that never set it
    /// streams a picked window from the virtual display by default. The CLI keeps `standard`.
    package static let app: HostConfig = {
        var c = standard
        c.virtualDisplay = true
        // Send Audio on too (Noah, 2026-10-27: "Send Audio should be on by default"): a fresh Sill.app
        // sends the Mac's sound to its devices; the CLI's `--audio` still opts in. A saved key wins.
        c.sendAudio = true
        c.nativeTouch = true
        // The Virtual Desktop kept 30 s once its devices are gone (Noah, 2026-12-26). A saved key wins.
        c.virtualDesktopWait = .long
        return c
    }()

    /// What Sill.app saves for Send Audio at launch, before it registers its defaults (issue #419),
    /// or nil to save nothing. An update keeps what its user had, and a fresh install starts with
    /// Send Audio on, as since 2026-10-27 (#236). Sill.app before 0.6.0 had no Send Audio, so a Mac
    /// coming from 0.5.x heard nothing on its devices; registering the default on would start sending
    /// its sound with no one choosing it, so that Mac gets it saved off. One on 0.6.x keeps the
    /// default it had (on), and a fresh install too.
    /// No key tells 0.5.x from 0.6.x, so the update check's last release seen (`lastReleaseSeen`,
    /// updateLatestTag, on by default and daily) does: one named before 0.6.0 means this Mac never ran
    /// 0.6.x since. A Mac with no such tag (a fresh install, or update checks off) keeps the default.
    /// Once only (`settled`), and a saved choice (`saved`) always wins.
    package static func sendAudioToSave(saved: Bool?, settled: Bool, lastReleaseSeen: String?) -> Bool? {
        guard saved == nil, !settled, let tag = lastReleaseSeen, releaseBeforeSendAudio(tag) else { return nil }
        return false
    }

    /// Whether a release tag ("v0.5.1", "0.4.0") names a Sill.app from before Send Audio (0.6.0).
    /// Anything else, "nightly" included, is not.
    package static func releaseBeforeSendAudio(_ tag: String) -> Bool {
        let parts = (tag.hasPrefix("v") ? String(tag.dropFirst()) : tag).split(separator: ".")
        guard parts.count >= 2, let major = Int(parts[0]), let minor = Int(parts[1]) else { return false }
        return (major, minor) < (0, 6)
    }

    /// The remote door's port when none is set.
    package static let defaultRemotePort = 7455

    /// Within what the pipeline supports: 24…120 fps, Retina or points, 1–200 Mbps per 60 fps
    /// (so up to 400 Mbps at 120 fps; the top preset, Extreme, is 150), the away pair within the
    /// same bounds, a remote port of 0 (any) or 1024…65535 (else 7455). A hand-edited default or a
    /// launch argument can hold anything; a device can set only a preset (`DeviceSettings`).
    package func validated() -> HostConfig {
        var c = self
        c.maxFPS = min(max(maxFPS, 24), 120)
        c.captureScale = captureScale >= 1.5 ? 2 : 1
        c.bitrate = min(max(bitrate, 1_000_000), 200_000_000)
        c.awayCaptureScale = awayCaptureScale >= 1.5 ? 2 : 1
        c.awayBitrate = min(max(awayBitrate, 1_000_000), 200_000_000)
        if remotePort != 0 && !(1024...65535).contains(remotePort) { c.remotePort = Self.defaultRemotePort }
        if VirtualDesktopSize.choice(virtualDesktopSize) == nil { c.virtualDesktopSize = VirtualDesktopSize.deviceChoice }
        if !VirtualDesktopSize.rateAllowed(virtualDesktopHz) { c.virtualDesktopHz = 0 }
        return c
    }

    /// What differs from `new`, for the log: "frame rate limit 120 → 60 fps, bitrate 15 → 8 Mbps
    /// per 60 fps, Retina → points, away bitrate 4 → 15 Mbps per 60 fps, away points → Retina, speed
    /// off → on, virtual display off → on, direct wireless off → on, remote access off → on, remote
    /// port 7455 → 7460, internet access off → on, require pairing on → off, share clipboard on → off,
    /// clipboard images on → off, send audio off → on, lock when the last device leaves off → on, its display off with the lock on → off, lock
    /// only after a device away from home off → on, lock after the last device leaves 30 → 5 s, darken the screen off → away, a key on the dark Mac locks →
    /// passes, dark after the last device leaves 5 → 30 s, the pointer on the dark screen hidden → shown, headless
    /// display on → off, virtual desktop off → on, virtual desktop size Match the device → 1920 × 1080 (Retina),
    /// virtual desktop rate Automatic → 60 Hz, apps on the virtual desktop on → off, virtual desktop kept after no
    /// device shows it 5 → 30 s".
    package func changes(to new: HostConfig) -> String {
        func onOff(_ b: Bool) -> String { b ? "on" : "off" }
        func scaleName(_ s: CGFloat) -> String { s >= 1.5 ? "Retina" : "points" }
        var parts: [String] = []
        if maxFPS != new.maxFPS { parts.append("frame rate limit \(maxFPS) → \(new.maxFPS) fps") }
        if bitrate != new.bitrate { parts.append("bitrate \(Self.mbps(bitrate)) → \(Self.mbps(new.bitrate)) Mbps per 60 fps") }
        if captureScale != new.captureScale { parts.append("\(scaleName(captureScale)) → \(scaleName(new.captureScale))") }
        if awayBitrate != new.awayBitrate { parts.append("away bitrate \(Self.mbps(awayBitrate)) → \(Self.mbps(new.awayBitrate)) Mbps per 60 fps") }
        if awayCaptureScale != new.awayCaptureScale { parts.append("away \(scaleName(awayCaptureScale)) → \(scaleName(new.awayCaptureScale))") }
        if prioritizeSpeed != new.prioritizeSpeed { parts.append("speed \(onOff(prioritizeSpeed)) → \(onOff(new.prioritizeSpeed))") }
        if virtualDisplay != new.virtualDisplay { parts.append("virtual display \(onOff(virtualDisplay)) → \(onOff(new.virtualDisplay))") }
        if directWireless != new.directWireless { parts.append("direct wireless \(onOff(directWireless)) → \(onOff(new.directWireless))") }
        if remoteAccess != new.remoteAccess { parts.append("remote access \(onOff(remoteAccess)) → \(onOff(new.remoteAccess))") }
        if remotePort != new.remotePort { parts.append("remote port \(remotePort) → \(new.remotePort)") }
        if internetAccess != new.internetAccess { parts.append("internet access \(onOff(internetAccess)) → \(onOff(new.internetAccess))") }
        if requirePairing != new.requirePairing { parts.append("require pairing \(onOff(requirePairing)) → \(onOff(new.requirePairing))") }
        if cablePairsByItself != new.cablePairsByItself { parts.append("pair over the cable without asking \(onOff(cablePairsByItself)) → \(onOff(new.cablePairsByItself))") }
        if shareClipboard != new.shareClipboard { parts.append("share clipboard \(onOff(shareClipboard)) → \(onOff(new.shareClipboard))") }
        if shareClipboardImages != new.shareClipboardImages {
            parts.append("clipboard images \(onOff(shareClipboardImages)) → \(onOff(new.shareClipboardImages))")
        }
        if sendAudio != new.sendAudio { parts.append("send audio \(onOff(sendAudio)) → \(onOff(new.sendAudio))") }
        if offConsoleView != new.offConsoleView { parts.append("off-console view \(onOff(offConsoleView)) → \(onOff(new.offConsoleView))") }
        if lockAfterSession != new.lockAfterSession {
            parts.append("lock when the last device leaves \(onOff(lockAfterSession)) → \(onOff(new.lockAfterSession))")
        }
        if lockSleepsDisplay != new.lockSleepsDisplay {
            parts.append("its display off with the lock \(onOff(lockSleepsDisplay)) → \(onOff(new.lockSleepsDisplay))")
        }
        if lockOnlyAfterAway != new.lockOnlyAfterAway {
            parts.append("lock only after a device away from home \(onOff(lockOnlyAfterAway)) → \(onOff(new.lockOnlyAfterAway))")
        }
        if lockWait != new.lockWait {
            parts.append("lock after the last device leaves \(lockWait.rawValue) → \(new.lockWait.rawValue) s")
        }
        if darkenScreen != new.darkenScreen { parts.append("darken the screen \(darkenScreen.rawValue) → \(new.darkenScreen.rawValue)") }
        if darkenKeysLock != new.darkenKeysLock {
            parts.append("a key on the dark Mac \(darkenKeysLock ? "locks" : "passes") → \(new.darkenKeysLock ? "locks" : "passes")")
        }
        if darkenWait != new.darkenWait {
            parts.append("dark after the last device leaves \(darkenWait.rawValue) → \(new.darkenWait.rawValue) s")
        }
        if darkenHidesPointer != new.darkenHidesPointer {
            parts.append("the pointer on the dark screen \(darkenHidesPointer ? "hidden" : "shown") → \(new.darkenHidesPointer ? "hidden" : "shown")")
        }
        if darkenCoversDrops != new.darkenCoversDrops {
            parts.append("dark 30 s after a dropped connection \(onOff(darkenCoversDrops)) → \(onOff(new.darkenCoversDrops))")
        }
        if darkenVoiceOverLocks != new.darkenVoiceOverLocks {
            parts.append("VoiceOver on the dark Mac \(darkenVoiceOverLocks ? "locks it" : "passes") → \(new.darkenVoiceOverLocks ? "locks it" : "passes")")
        }
        if lockNotAfterUnlockHere != new.lockNotAfterUnlockHere {
            parts.append("no lock after an unlock here \(onOff(lockNotAfterUnlockHere)) → \(onOff(new.lockNotAfterUnlockHere))")
        }
        if darkenSilencesSpeakers != new.darkenSilencesSpeakers {
            parts.append("the speakers silent while dark \(onOff(darkenSilencesSpeakers)) → \(onOff(new.darkenSilencesSpeakers))")
        }
        if headlessDisplay != new.headlessDisplay { parts.append("headless display \(onOff(headlessDisplay)) → \(onOff(new.headlessDisplay))") }
        if virtualDesktop != new.virtualDesktop { parts.append("virtual desktop \(onOff(virtualDesktop)) → \(onOff(new.virtualDesktop))") }
        if virtualDesktopSize != new.virtualDesktopSize {
            parts.append("virtual desktop size \(VirtualDesktopSize.words(virtualDesktopSize)) → \(VirtualDesktopSize.words(new.virtualDesktopSize))")
        }
        if virtualDesktopHz != new.virtualDesktopHz {
            parts.append("virtual desktop rate \(VirtualDesktopSize.rateWords(virtualDesktopHz)) → \(VirtualDesktopSize.rateWords(new.virtualDesktopHz))")
        }
        if hdr != new.hdr { parts.append("\(HDRWords.row) \(HDRWords.name(hdr)) → \(HDRWords.name(new.hdr))") }
        if fillPicture != new.fillPicture { parts.append("fill the picture \(onOff(fillPicture)) → \(onOff(new.fillPicture))") }
        if followsFullScreenApps != new.followsFullScreenApps {
            parts.append("follow apps in full screen \(onOff(followsFullScreenApps)) → \(onOff(new.followsFullScreenApps))")
        }
        if virtualDesktopApps != new.virtualDesktopApps {
            parts.append("apps on the virtual desktop \(onOff(virtualDesktopApps)) → \(onOff(new.virtualDesktopApps))")
        }
        if shareFiles != new.shareFiles { parts.append("share files \(onOff(shareFiles)) → \(onOff(new.shareFiles))") }
        if syncFolder != new.syncFolder { parts.append("sync the Sill Folder \(onOff(syncFolder)) → \(onOff(new.syncFolder))") }
        if shortcutsByDevices != new.shortcutsByDevices {
            parts.append("devices can run your shortcuts \(onOff(shortcutsByDevices)) → \(onOff(new.shortcutsByDevices))")
        }
        if unlockByDevices != new.unlockByDevices {
            parts.append("let devices unlock this Mac \(onOff(unlockByDevices)) → \(onOff(new.unlockByDevices))")
        }
        if deviceControllers != new.deviceControllers {
            parts.append("device controllers \(onOff(deviceControllers)) → \(onOff(new.deviceControllers))")
        }
        if nativeTouch != new.nativeTouch { parts.append("native touch \(onOff(nativeTouch)) → \(onOff(new.nativeTouch))") }
        if filesFolder != new.filesFolder { parts.append("files folder \(filesFolder == nil ? "Downloads/Sill" : "another") → \(new.filesFolder == nil ? "Downloads/Sill" : "another")") }
        if virtualDesktopOnlyWhileShown != new.virtualDesktopOnlyWhileShown {
            parts.append("virtual desktop removed when no device shows it \(onOff(virtualDesktopOnlyWhileShown)) → \(onOff(new.virtualDesktopOnlyWhileShown))")
        }
        if virtualDesktopMirrored != new.virtualDesktopMirrored {
            parts.append("virtual desktop on this Mac's screens too \(onOff(virtualDesktopMirrored)) → \(onOff(new.virtualDesktopMirrored))")
        }
        if virtualDesktopWait != new.virtualDesktopWait {
            parts.append("virtual desktop kept after no device shows it \(virtualDesktopWait.rawValue) → \(new.virtualDesktopWait.rawValue) s")
        }
        if deviceMicrophone != new.deviceMicrophone { parts.append("device microphones \(onOff(deviceMicrophone)) → \(onOff(new.deviceMicrophone))") }
        if deviceCamera != new.deviceCamera { parts.append("device cameras \(onOff(deviceCamera)) → \(onOff(new.deviceCamera))") }
        if cameraFillsUpright != new.cameraFillsUpright { parts.append("upright pictures cropped to fill \(onOff(cameraFillsUpright)) → \(onOff(new.cameraFillsUpright))") }
        return parts.isEmpty ? "no change" : parts.joined(separator: ", ")
    }

    /// The quality the pipeline runs (docs/remote-bundle-plan.md §5.4): the away pair while every
    /// connected device is away (`away`), else the home one.
    package func effective(away: Bool) -> (bitrate: Int, captureScale: CGFloat) {
        away ? (awayBitrate, awayCaptureScale) : (bitrate, captureScale)
    }

    /// "15", or "8.5" for a bitrate that is not whole megabits.
    package static func mbps(_ bitsPerSecond: Int) -> String {
        bitsPerSecond % 1_000_000 == 0 ? "\(bitsPerSecond / 1_000_000)"
                                       : String(format: "%.1f", Double(bitsPerSecond) / 1_000_000)
    }
}
