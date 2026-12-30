import Foundation

/// Sill Camera in Sill.app (docs/camera-plan.md §6.5, §7, §10, §11): what Sill asks macOS for (to activate the camera
/// extension, to replace an older one, to remove it) and what macOS answers, as one reducer; and what Settings ›
/// Streaming's "Camera and Microphone (beta)" section says from that, from Sill's feed into Sill Camera (CameraSink) and
/// from the app that uses it: a line, a button and a log line for each state. Pure: Foundation only, checked with swiftc
/// (Tests/checks/camera-app). CameraExtensionManager carries it out with OSSystemExtensionRequest, or with a TEST ONLY
/// dry run in the bare SillMenuBar binary.
///
/// - Off (the default) asks nothing of macOS: no request, no prompt, no extension.
/// - On asks macOS to activate Sill Camera (an administrator allows it once in System Settings), at once and at every
///   launch while it stays on, as Apple expects: an active extension answers at once, another build's in its place is
///   kept or replaced (macOS asks only when the versions differ), one waiting for approval waits on.
/// - Another build's Sill Camera is replaced only where it is another Sill Camera (`keeps`, 2026-12-24, docs/camera-plan.md
///   §25): both carry the stamp of what they were built from (Scripts/camera-stamp.sh), and with the same one the installed
///   one stays, since macOS sometimes reports a replacement active and never starts it. A Sill Camera kept that does not
///   start is replaced once after all (`notStarting`).
/// - Only Sill.app's own code asks for real, and only from the Applications folder with Sill Camera inside and the
///   install entitlement in its signature; any other Sill.app says why without asking (`refusal`). The bare binary's
///   dry run says what it would ask.
/// - Off again only stops Sill's feed, and never asks macOS anything: Sill Camera stays installed and unused (§18 Q19:
///   removing it asks an administrator each time, and an app keeps the camera it was set to), showing its own words.
///   Remove Sill Camera… is the one way Sill removes it: the feed stops, then Sill asks macOS, with one line in the log
///   and no "stays installed" before it; macOS may finish only at the next restart, and then says so (the copy is
///   listed as waiting to uninstall until then, and turning this on meanwhile installs a fresh one beside it).
/// - Once Sill's feed reaches Sill Camera, it works, whatever this launch's request says (`shown`). Until then nothing
///   waits in silence (2026-11-29): a feed Sill Camera refused, one it has not answered within
///   CameraSinkPolicy.answerWait, a Sill Camera that has not shown up within deviceWait of its activation, and an older
///   Sill Camera still running each have their line and what to do.
enum CameraExtensionPolicy {
    /// Sill Camera's bundle identifier, the name of its folder in Contents/Library/SystemExtensions.
    static let identifier = "me.saffer.sill.mac.camera"
    /// SystemExtensions' error domain (OSSystemExtensionErrorDomain).
    static let errorDomain = "OSSystemExtensionErrorDomain"

    // MARK: What Sill knows of itself, read once at launch

    struct Facts: Equatable {
        /// Sill.app's own code: its requests are real. The bare binary's are a dry run.
        var real: Bool
        /// Running from /Applications, the only place macOS activates an extension from.
        var inApplications: Bool
        /// Sill Camera inside this Sill (Scripts/make-app.sh with SILL_CAMERA_EXTENSION=1).
        var extensionInside: Bool
        /// com.apple.developer.system-extension.install in its signature (a profile with the capability).
        var entitled: Bool
        /// The build of Sill Camera this Mac's Sill last activated, or kept (remembered across launches); nil when none is.
        var installedBuild: String?
        /// This Sill's Sill Camera build.
        var build: String
    }

    /// Why a real Sill.app asks nothing, which it says instead: no Sill Camera it may install, or not in the
    /// Applications folder. Nil when it asks (always for the dry run, which asks nobody).
    static func refusal(_ f: Facts) -> CameraExtensionState? {
        guard f.real else { return nil }
        if !f.extensionInside || !f.entitled { return .unsupportedBuild }
        if !f.inApplications { return .needsApplications }
        return nil
    }

    // MARK: Kept, or replaced

    /// The Sill Camera macOS found installed when it asks whether this Sill's may take its place (its
    /// OSSystemExtensionProperties, and the stamp read from its bundle: `stamp(of:...)`).
    struct Installed: Equatable {
        var build: String
        /// What it was built from (SillCameraStamp in its Info.plist); nil when it has none, or none could be read.
        var stamp: String?
        /// Its switch in System Settings.
        var enabled = true
        var awaitingApproval = false
        var uninstalling = false
    }

    /// A stamp as Scripts/camera-stamp.sh writes one: a SHA-256, 64 lowercase hexadecimal digits. Anything else counts as none.
    static func isStamp(_ s: String?) -> Bool {
        guard let s, s.utf8.count == 64 else { return false }
        return s.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    /// Whether the installed Sill Camera stays, rather than this Sill's (`own`, its stamp) taking its place: only when both
    /// were built from the same. Never one without a stamp (every build before 2026-12-24), one nobody approved yet (its
    /// approval belongs to a request that ended with an earlier Sill) or one on its way out; nor the one that was kept
    /// and did not start (`mustReplace`). One switched off in System Settings is kept, off: that is the person's choice.
    static func keeps(_ installed: Installed, own: String?, mustReplace: Bool) -> Bool {
        guard isStamp(own), installed.stamp == own else { return false }
        return !mustReplace && !installed.awaitingApproval && !installed.uninstalling
    }

    /// A Sill Camera's Info.plist as read from the disk.
    struct Bundled: Equatable {
        var path: String
        var identifier: String?
        var build: String?
        var version: String?
        var stamp: String?
    }

    /// Where macOS keeps the extensions it runs: its own copies, never the ones inside the apps.
    static let systemFolder = "/Library/SystemExtensions/"

    /// The stamp of the installed Sill Camera of that build and version, among the copies in `systemFolder`; nil when none is
    /// there, or two of them were not built from the same. The app's own copy never answers for the installed one: at an
    /// update the new Sill already stands where the old one's was.
    static func stamp(of build: String, version: String, among copies: [Bundled]) -> String? {
        let its = copies.filter { $0.path.hasPrefix(systemFolder) && $0.identifier == identifier && $0.build == build && $0.version == version }
        guard let first = its.first?.stamp, isStamp(first), its.allSatisfy({ $0.stamp == first }) else { return nil }
        return first
    }

    // MARK: The request, and what came back

    /// An error macOS answered with: its domain and code.
    struct Failure: Equatable {
        var domain: String
        var code: Int
        static func systemExtension(_ code: Int) -> Failure { Failure(domain: CameraExtensionPolicy.errorDomain, code: code) }
        var isSystemExtension: Bool { domain == CameraExtensionPolicy.errorDomain }
    }

    /// What this launch asked of macOS and the last answer.
    enum Request: Equatable {
        /// Nothing asked this launch.
        case none
        /// An activation asked, no answer yet.
        case activating(Activating)
        /// macOS waits for an administrator to allow it in System Settings (the request stays pending while Sill runs).
        case needsApproval
        /// macOS says Sill Camera is active: this Sill's, or the installed one that was kept.
        case activated
        /// Active once this Mac restarts.
        case rebootNeeded
        case failed(Failure)
        case removing
        case removed
        case removeFailed(Failure)
    }

    /// What an activation does, by what this Mac's Sill last activated: a first install, a start of the one installed,
    /// or an update of an older (or other) build to this Sill's (known once macOS asks and Sill does not keep it).
    enum Activating: Equatable { case install, start, update }

    struct Model: Equatable {
        var facts: Facts
        var switchOn = false
        var request: Request = .none
        /// The person turned Sill Camera off in System Settings (macOS 15.1 and later say so).
        var disabledInSettings = false
        /// A removal macOS finishes only at the next restart (it lists the copy as waiting to uninstall until then).
        var removalAwaitsRestart = false
        /// Sill told macOS to keep the installed Sill Camera, whose answer to the request is still to come.
        var keeping: Keeping?
        /// The Sill Camera that is active was kept, not put there by this launch.
        var kept = false
        /// A kept one did not start: this launch replaces whatever macOS asks about.
        var mustReplace = false
        struct Keeping: Equatable {
            var build: String
            var enabled: Bool
        }
        init(facts: Facts) { self.facts = facts }
    }

    enum Event: Equatable {
        /// Use iPhone and iPad cameras, at launch and as the person turns it.
        case switchChanged(Bool)
        /// Try Again, after a failure.
        case tryAgain
        /// Remove Sill Camera… (the switch goes off with it).
        case remove
        /// macOS's answers to an activation.
        case replacing(from: String, to: String)
        /// macOS asked about replacing `build`, and Sill keeps it (`keeps`): the request then fails as cancelled.
        case keeping(build: String, enabled: Bool)
        case needsApproval
        case completed
        case completesAfterReboot
        case failed(Failure)
        /// macOS's answers to a removal: done, or done once this Mac restarts (OSSystemExtensionRequest's
        /// willCompleteAfterReboot).
        case removeCompleted(afterRestart: Bool)
        case removeFailed(Failure)
        /// macOS 15.1 and later: the person turned Sill Camera on or off in System Settings.
        case enabledInSettings(Bool)
        /// CameraSinkPolicy.Missing.replace: macOS says Sill Camera is active, and no program has listed it for a while.
        case notStarting
    }

    enum Effect: Equatable {
        /// Submit an activation request (OSSystemExtensionRequest.activationRequest).
        case activate
        /// Submit a deactivation request.
        case deactivate
        /// Remember the build now installed (nil: none).
        case remember(String?)
        /// Sill Camera is active: Sill's feed waits for its device from now (CameraSink.activated).
        case active
        /// Its switch went on again in System Settings: look for it at once, and every second for a while.
        case lookAgain
        case line(String)
    }

    static func handle(_ event: Event, _ m: inout Model) -> [Effect] {
        switch event {
        case .switchChanged(let on):
            guard on != m.switchOn else { return [] }
            m.switchOn = on
            if on { return ask(&m) }
            // Nothing to cancel: an activation that waits for approval stays pending until Sill quits, and an approval
            // given meanwhile still installs Sill Camera (`completed` remembers it); a removal under way goes on. Off
            // never removes Sill Camera: Remove Sill Camera… does, and turns the switch off first itself (`remove`), so
            // this line is never written for a removal.
            switch m.request {
            case .removing, .removed, .removeFailed: break
            default: m.request = .none
            }
            return [.line(m.facts.installedBuild == nil
                          ? "Camera extension: Use iPhone and iPad cameras off; Sill Camera is not installed."
                          : "Camera extension: Use iPhone and iPad cameras off: Sill stops feeding Sill Camera, which stays installed (Remove Sill Camera… takes it off this Mac).")]
        case .tryAgain:
            guard m.switchOn else { return [] }
            return ask(&m)
        case .remove:
            m.switchOn = false
            m.request = .removing
            m.keeping = nil
            return [.deactivate, .line("Camera extension: Remove Sill Camera…: Sill stops feeding it and asks macOS to remove it\(m.facts.real ? "" : " (dry run: nothing asked of macOS)").")]
        case .replacing(let from, let to):
            guard case .activating = m.request else { return [] }
            m.request = .activating(.update)
            m.keeping = nil
            return [.line("Camera extension: replacing build \(from) with \(to).")]
        case .keeping(let build, let enabled):
            guard case .activating = m.request else { return [] }
            m.keeping = Model.Keeping(build: build, enabled: enabled)
            return []
        case .needsApproval:
            guard case .activating = m.request else { return [] }
            m.request = .needsApproval
            return [.line("Camera extension: waits for approval in System Settings.")]
        case .completed:
            if let k = m.keeping { return kept(k, &m) }
            m.kept = false
            // Remembered whatever the switch says now: an approval given after it went off still installed it.
            m.request = m.switchOn ? .activated : .none
            m.disabledInSettings = false
            m.facts.installedBuild = m.facts.build
            return [.remember(m.facts.build), .active, .line("Camera extension: activated (build \(m.facts.build)).")]
        case .completesAfterReboot:
            m.request = m.switchOn ? .rebootNeeded : .none
            m.facts.installedBuild = m.facts.build
            return [.remember(m.facts.build), .line("Camera extension: activated once this Mac restarts (build \(m.facts.build)).")]
        case .failed(let f):
            // A newer request took the place of an earlier one: its own answer follows.
            if f == .systemExtension(12) { return [] }
            // What keeping the installed one answers, by Apple's words (requestCanceled): no failure.
            if let k = m.keeping, f == .systemExtension(11) { return kept(k, &m) }
            m.keeping = nil
            if m.switchOn { m.request = .failed(f) }
            return [.line("Camera extension: failed: \(reason(f)).")]
        case .removeCompleted(let afterRestart):
            m.request = .removed
            m.facts.installedBuild = nil
            if afterRestart { m.removalAwaitsRestart = true }
            return [.remember(nil), .line(afterRestart
                                          ? "Camera extension: removed once this Mac restarts (until then macOS lists it as waiting to uninstall)."
                                          : "Camera extension: removed.")]
        case .removeFailed(let f):
            // Not there to remove: as good as removed (an install this Mac's Sill no longer remembers right).
            if f == .systemExtension(4) {
                m.request = .removed
                m.facts.installedBuild = nil
                return [.remember(nil), .line("Camera extension: removed (it was not installed).")]
            }
            m.request = .removeFailed(f)
            return [.line("Camera extension: removal failed: \(reason(f)).")]
        case .enabledInSettings(let on):
            let changed = m.disabledInSettings == on
            m.disabledInSettings = !on
            // Only once it is active: macOS also says "off" and "on" while it replaces one, before the new one is there.
            let looks = on && m.switchOn && m.request == .activated
            return (changed ? [.line("Camera extension: turned \(on ? "on" : "off") in System Settings.")] : []) + (looks ? [.lookAgain] : [])
        case .notStarting:
            // Replacing it is what macOS takes as a reason to register it anew, and only another build may be replaced: so
            // only one that was kept, and once.
            guard m.switchOn, m.request == .activated, m.kept, !m.mustReplace, !m.disabledInSettings else { return [] }
            m.mustReplace = true
            return [.line("Camera extension: the one kept (build \(m.facts.installedBuild ?? "?")) doesn't start; Sill puts its own in its place.")] + ask(&m)
        }
    }

    /// The installed Sill Camera stays, and is this Sill's to feed: as one that was already there.
    private static func kept(_ k: Model.Keeping, _ m: inout Model) -> [Effect] {
        m.keeping = nil
        m.kept = true
        m.request = m.switchOn ? .activated : .none
        m.disabledInSettings = !k.enabled
        m.facts.installedBuild = k.build
        return [.remember(k.build), .active, .line("Camera extension: unchanged since build \(k.build), kept\(k.enabled ? "" : " (turned off in System Settings)").")]
    }

    /// The switch went on, or Try Again: an activation, unless a real Sill.app may not ask (it says why instead).
    private static func ask(_ m: inout Model) -> [Effect] {
        if let r = refusal(m.facts) {
            m.request = .none
            return [.line("Camera extension: not asked: \(words(r, macOS: 15).line ?? "\(r)")")]
        }
        // An update only once macOS has asked about the installed one and Sill does not keep it (`replacing`).
        m.request = .activating(m.facts.installedBuild == nil ? .install : .start)
        m.keeping = nil
        let pending = m.removalAwaitsRestart ? "; the copy removed earlier stays listed by macOS until this Mac restarts" : ""
        return [.activate, .line("Camera extension: activation requested\(m.facts.real ? "" : " (dry run: nothing asked of macOS)")\(pending).")]
    }

    /// An error in a few words, for the log.
    static func reason(_ f: Failure) -> String {
        guard f.isSystemExtension else { return "error \(f.code) (\(f.domain))" }
        switch f.code {
        case 1: return "macOS gave no reason"
        case 2: return "this build of Sill isn’t allowed to install it"
        case 3: return "Sill isn’t in the Applications folder"
        case 4: return "this build of Sill has no Sill Camera inside"
        case 5: return "its bundle has no identifier"
        case 6: return "another copy of it is in the way"
        case 7: return "macOS doesn’t know its kind of extension"
        case 8: return "its signature isn’t valid"
        case 9: return "macOS couldn’t validate it"
        case 10: return "this Mac’s administrator doesn’t allow it"
        case 11: return "the request was cancelled"
        case 12: return "a newer request took its place"
        case 13: return "an administrator has to allow it"
        default: return "error \(f.code)"
        }
    }

    /// The same for the section's failure line, in the app's language: the piece after “Couldn’t install Sill Camera: ”.
    static func shownReason(_ f: Failure) -> String {
        guard f.isSystemExtension else { return "error \(f.code) (\(f.domain))" }
        switch f.code {
        case 1: return String(localized: "macOS gave no reason")
        case 2: return String(localized: "this build of Sill isn’t allowed to install it")
        case 3: return String(localized: "Sill isn’t in the Applications folder")
        case 4: return String(localized: "this build of Sill has no Sill Camera inside")
        case 5: return String(localized: "its bundle has no identifier")
        case 6: return String(localized: "another copy of it is in the way")
        case 7: return String(localized: "macOS doesn’t know its kind of extension")
        case 8: return String(localized: "its signature isn’t valid")
        case 9: return String(localized: "macOS couldn’t validate it")
        case 10: return String(localized: "this Mac’s administrator doesn’t allow it")
        case 11: return String(localized: "the request was cancelled")
        case 12: return String(localized: "a newer request took its place")
        case 13: return String(localized: "an administrator has to allow it")
        default: return "error \(f.code)"
        }
    }

    // MARK: What the section shows

    /// Sill's feed into Sill Camera (CameraSink), as the section needs it.
    enum Sink: Equatable {
        /// Not looking: the switch is off.
        case stopped
        /// Looking for Sill Camera's device, which is not there yet.
        case looking
        /// Still not there CameraSinkPolicy.deviceWait after looking began (or after macOS activated it).
        case notFound
        /// Not in this Sill's list of cameras, though a program started now lists it: Sill read the list before Sill
        /// Camera registered (CameraSinkPolicy, "The first look"), and only opening Sill again reads it anew.
        case stale
        /// The device there is an older Sill Camera's (its demand has no `v`), which refuses every Sill: not fed.
        case oldExtension
        /// Sill asked Sill Camera's sink to start and waits for Sill Camera to name it as its feeder.
        case connecting
        /// Sill Camera names Sill as its feeder: it takes Sill's frames.
        case feeding
        /// The same, but the app that uses it has seen words for CameraSinkPolicy.unseenAfter seconds while the device's
        /// pictures went in.
        case unseen
        /// Sill Camera refused Sill's feed: its reason (a CameraFeedPolicy.Refusal's raw value), nil when the start
        /// failed and Sill Camera said nothing.
        case refused(String?)
        /// No answer within CameraSinkPolicy.answerWait of asking.
        case noAnswer
        /// macOS denied Sill access to cameras, which starting the sink may need (docs/camera-plan.md §17, V2).
        case cameraDenied
    }

    /// Why Sill Camera, installed, takes no pictures from Sill (the section's `.notFed`).
    enum Why: Equatable {
        /// Sill Camera says this copy of Sill isn't signed by Sill's developer.
        case notSill
        /// Sill was replaced since it was opened, so the Sill that runs isn't the one Sill Camera finds.
        case changed
        /// Sill Camera looks for Sill only in the Applications folder.
        case elsewhere
        /// Sill Camera couldn't check that this is Sill.
        case unchecked
        /// Another Sill feeds Sill Camera.
        case busy
        /// The start failed and Sill Camera gave no reason.
        case unknown
        /// Sill Camera hasn't answered.
        case noAnswer
        /// Sill Camera hasn't shown up as a camera since macOS activated it: macOS did not start it (seen after updates,
        /// 2026-12-24; its switch in System Settings, off and on, starts it).
        case notFound
        /// An older Sill Camera is still the one running.
        case old
        /// Sill Camera started after this Sill read the Mac's cameras: Sill must be opened again to see it.
        case stale
    }

    /// A refusal's reason as Sill Camera says it (CameraFeedPolicy.Refusal's raw values), read as the section's.
    static func why(_ reason: String?) -> Why {
        switch reason {
        case "notSill"?: return .notSill
        case "changed"?: return .changed
        case "elsewhere"?: return .elsewhere
        case "unchecked"?: return .unchecked
        case "busy"?: return .busy
        default: return .unknown
        }
    }

    /// What the sink says is wrong, when Sill Camera is active and should take Sill's pictures; nil while all is well or
    /// it is too soon to say. Not found and old count only once macOS said it activated this Sill's Sill Camera.
    static func failure(_ sink: Sink, activated: Bool) -> Why? {
        switch sink {
        case .refused(let reason): return why(reason)
        case .noAnswer: return .noAnswer
        case .notFound: return activated ? .notFound : nil
        case .stale: return .stale
        case .oldExtension: return activated ? .old : nil
        case .stopped, .looking, .connecting, .feeding, .unseen, .cameraDenied: return nil
        }
    }

    /// An app on this Mac using Sill Camera with a device's camera: the app (nil when Sill Camera cannot tell) and the
    /// device's name.
    struct Use: Equatable {
        var app: String?
        var device: String
    }

    static func shown(_ m: Model, sink: Sink, use: Use?) -> CameraExtensionState {
        guard m.switchOn else {
            switch m.request {
            case .removing: return .removing
            case .removed: return .removed(afterRestart: m.removalAwaitsRestart)
            case .removeFailed(let f): return .removeFailed(shownReason(f))
            default: return .off(installed: m.facts.installedBuild != nil)
            }
        }
        // Sill's feed reaches Sill Camera: it works, whatever this launch's request says.
        if sink == .unseen, let use { return .noPicture(app: use.app, device: use.device) }
        if sink == .feeding || sink == .unseen { return use.map { .inUse(app: $0.app, device: $0.device) } ?? .ready }
        if sink == .cameraDenied { return .cameraDenied }
        if m.disabledInSettings { return .disabledInSettings }
        if let r = refusal(m.facts) { return r }
        switch m.request {
        // Sill Camera installed and asked to start: what the feed says, never "Starting…" for ever.
        case .none, .activating(.start), .activated:
            if let why = failure(sink, activated: m.request == .activated) { return .notFed(why) }
            return .starting
        case .activating(.install): return .installing
        case .activating(.update): return .updating
        case .needsApproval: return .awaitingApproval
        case .rebootNeeded: return .needsRestart
        case .failed(let f):
            guard f.isSystemExtension else { return .failed(shownReason(f)) }
            switch f.code {
            case 2, 4: return .unsupportedBuild
            case 3: return .needsApplications
            case 10: return .forbidden
            default: return .failed(shownReason(f))
            }
        case .removing: return .removing
        case .removed: return .removed(afterRestart: m.removalAwaitsRestart)
        case .removeFailed(let f): return .removeFailed(shownReason(f))
        }
    }

    // MARK: The words

    enum Copy {
        static let header = String(localized: "Camera and Microphone (beta)")
        static let toggle = String(localized: "Use iPhone and iPad cameras")
        static let footnote = String(localized: "Apps on this Mac, such as FaceTime and Zoom, can choose “Sill Camera” to use the camera of a connected iPhone or iPad that has Share Camera on. Its camera turns on only while an app here uses it. Sill installs Sill Camera once, and an administrator allows it in System Settings.")
        /// The section's second switch, shown while the first is on, and its footnote (what they do: CameraFitPolicy).
        static let cropToggle = String(localized: "Crop an upright picture to fill the frame")
        static let cropFootnote = String(localized: "An iPhone or iPad held upright sends a tall picture, and apps take wide ones. On, the middle of the picture fills the frame, as with Continuity Camera. Off, the whole picture shows, with black at its sides. Held sideways, the whole picture fills the frame either way.")
        static let openSettings = String(localized: "Open System Settings…")
        static let tryAgain = String(localized: "Try Again")
        static let remove = String(localized: "Remove Sill Camera…")
        /// The card's camera row: "Camera: FaceTime" over "iPad’s camera".
        static func cardTitle(app: String?) -> String { String(localized: "Camera: \(app.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "In Use"))") }
        static func cardDetail(device: String) -> String { String(localized: "\(device)’s camera") }
    }

    /// Where Open System Settings… goes: Login Items & Extensions (macOS 15 and later: the approval and the switch
    /// for Sill Camera), Privacy & Security (macOS 14's approval), or Privacy & Security › Camera.
    enum Pane: Equatable { case loginItems, privacySecurity, camera }

    enum Button: Equatable {
        case openSettings(Pane)
        case tryAgain
    }

    struct Words: Equatable {
        /// The status line under the switch; nil when the switch and its footnote say it all.
        var line: String?
        /// Drawn as a problem (orange, with its sign).
        var attention: Bool
        var button: Button?
        /// Remove Sill Camera… beside it.
        var remove: Bool
    }

    /// `macOS`: the running macOS's major version (14 asks for approval in Privacy & Security, 15 and later in Login
    /// Items & Extensions).
    static func words(_ s: CameraExtensionState, macOS: Int) -> Words {
        let loginItems = macOS >= 15
        switch s {
        case .off(let installed):
            return installed
                ? Words(line: String(localized: "Sill Camera stays installed while this is off, and apps still list it."), attention: false, button: nil, remove: true)
                : Words(line: nil, attention: false, button: nil, remove: false)
        case .installing:
            return Words(line: String(localized: "Installing Sill Camera…"), attention: false, button: nil, remove: false)
        case .starting:
            return Words(line: String(localized: "Starting Sill Camera…"), attention: false, button: nil, remove: false)
        case .updating:
            return Words(line: String(localized: "Updating Sill Camera to this version of Sill…"), attention: false, button: nil, remove: false)
        case .awaitingApproval:
            return Words(line: loginItems
                         ? String(localized: "Waiting for approval: in System Settings › General › Login Items & Extensions, click ⓘ beside Camera Extensions and turn on Sill Camera.")
                         : String(localized: "Waiting for approval: in System Settings › Privacy & Security, click Allow for Sill."),
                         attention: true, button: .openSettings(loginItems ? .loginItems : .privacySecurity), remove: false)
        case .needsApplications:
            return Words(line: String(localized: "Move Sill to the Applications folder, open it from there, and turn this on again."), attention: true, button: nil, remove: false)
        case .disabledInSettings:
            return Words(line: String(localized: "Sill Camera is turned off in System Settings › General › Login Items & Extensions."),
                         attention: true, button: .openSettings(.loginItems), remove: true)
        case .forbidden:
            return Words(line: String(localized: "This Mac’s administrator doesn’t allow camera extensions from other developers."), attention: true, button: nil, remove: false)
        case .unsupportedBuild:
            return Words(line: String(localized: "This build of Sill can’t install Sill Camera."), attention: true, button: nil, remove: false)
        case .needsRestart:
            return Words(line: String(localized: "Restart this Mac to finish installing Sill Camera."), attention: true, button: nil, remove: false)
        case .cameraDenied:
            return Words(line: String(localized: "Sill isn’t allowed to use cameras, which it needs to pass a device’s camera to apps here. In System Settings › Privacy & Security › Camera, turn on Sill."),
                         attention: true, button: .openSettings(.camera), remove: true)
        case .notFed(let why):
            let line: String
            switch why {
            case .notSill: line = String(localized: "Sill Camera didn’t take Sill’s pictures: it doesn’t recognize this copy of Sill. Download Sill again from getsill.app.")
            case .changed: line = String(localized: "Sill was replaced while it was open, so Sill Camera doesn’t recognize it. Quit Sill and open it again.")
            case .elsewhere: line = String(localized: "Sill Camera takes pictures only from Sill in the Applications folder. Move Sill there, open it from there, and turn this on again.")
            case .unchecked: line = String(localized: "Sill Camera couldn’t check that this is Sill, so it didn’t take its pictures. Turn this off and on to try again.")
            case .busy: line = String(localized: "Another Sill is feeding Sill Camera, perhaps another user’s on this Mac. Quit it, then turn this off and on.")
            case .unknown: line = String(localized: "Sill Camera is installed but didn’t take Sill’s pictures. Turn this off and on to try again.")
            case .noAnswer: line = String(localized: "Sill Camera isn’t answering. Quit Sill and open it again; if it still doesn’t answer, restart this Mac.")
            case .notFound:
                guard loginItems else {        // macOS 14 has no switch for it
                    line = String(localized: "Sill Camera didn’t start. Quit Sill and open it again. If it still doesn’t start, restart this Mac.")
                    break
                }
                return Words(line: String(localized: "Sill Camera didn’t start. In System Settings › General › Login Items & Extensions, click ⓘ beside Camera Extensions, then turn Sill Camera off and on again. If it still doesn’t start, restart this Mac."),
                             attention: true, button: .openSettings(.loginItems), remove: true)
            case .old: line = String(localized: "An older Sill Camera is still running. Restart this Mac to finish updating it.")
            case .stale: line = String(localized: "Sill Camera started after Sill did, so Sill can’t see it yet. Quit Sill and open it again.")
            }
            return Words(line: line, attention: true, button: nil, remove: true)
        case .ready:
            return Words(line: String(localized: "Ready. Apps on this Mac can choose “Sill Camera”."), attention: false, button: nil, remove: true)
        case .inUse(let app, let device):
            return Words(line: String(localized: "In use by \(app.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "an app")), with \(device)’s camera."), attention: false, button: nil, remove: true)
        case .noPicture(let app, let device):
            return Words(line: String(localized: "\(app.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "An app")) shows Sill Camera’s words, not \(device)’s picture, though it comes. Quit Sill and open it again; Show Log… in Sill’s menu says why."),
                         attention: true, button: nil, remove: true)
        case .failed(let reason):
            return Words(line: String(localized: "Couldn’t install Sill Camera: \(reason)."), attention: true, button: .tryAgain, remove: false)
        case .removing:
            return Words(line: String(localized: "Removing Sill Camera…"), attention: false, button: nil, remove: false)
        case .removed(let afterRestart):
            return Words(line: afterRestart ? String(localized: "Sill Camera will be removed when this Mac restarts.") : String(localized: "Sill Camera was removed."),
                         attention: false, button: nil, remove: false)
        case .removeFailed(let reason):
            return Words(line: String(localized: "Couldn’t remove Sill Camera: \(reason)."), attention: true, button: nil, remove: true)
        }
    }

    /// The menu's line, with the orange sign, when Sill Camera did not start: nobody looks in Settings for a camera that
    /// worked until an update. It opens Settings › Streaming, whose line says what to do. Nil in every other state.
    static func menuNotice(_ s: CameraExtensionState) -> (title: String, subtitle: String)? {
        guard s == .notFed(.notFound) else { return nil }
        return (String(localized: "Sill Camera Didn’t Start"), String(localized: "Settings › Streaming says how to start it."))
    }

    // MARK: Settings › Permissions (AGENT-RULES rule 16)

    /// Sill Camera's two rows in Settings › Permissions, in the form of Screen Recording's and Accessibility's (Noah,
    /// 2026-11-29: "All the new permissions (e.g. camera) should show in the permissions section same as the current
    /// 2, with status and all and buttons to take the user to the permissions in settings"): Sill Camera, the camera
    /// extension macOS asks an administrator to approve, and Camera, Sill's own access to cameras, which macOS may ask
    /// for the first time Sill feeds Sill Camera (CameraSink reads it, never asks). Shown wherever Settings › Streaming
    /// shows Use iPhone and iPad cameras: every Sill for Mac with this feature.
    enum Row: Equatable {
        /// The other rows' "Allowed" with a green check.
        case allowed
        /// Open System Settings… to `pane`; `warning`: the other rows' orange triangle before it.
        case button(String, warning: Bool, pane: Pane)
        /// Plain words, no button: nothing to allow yet, or nothing System Settings can change.
        case words(String)
    }

    /// Sill Camera's row for the section's state: allowed once macOS runs it (Sill's pictures reach it or not, which
    /// Settings › Streaming says), the approval's button while macOS waits for it, its switch in System Settings is
    /// off or macOS did not start it, and plain words for everything else, which the switch's own line explains.
    static func extensionRow(_ s: CameraExtensionState, macOS: Int) -> Row {
        switch s {
        case .notFed(.notFound): return macOS >= 15 ? .button(RowCopy.openSettings, warning: true, pane: .loginItems) : .words(RowCopy.notStarted)
        case .ready, .inUse, .noPicture, .notFed, .cameraDenied: return .allowed
        case .awaitingApproval: return .button(RowCopy.openSettings, warning: true, pane: macOS >= 15 ? .loginItems : .privacySecurity)
        case .disabledInSettings: return .button(RowCopy.openSettings, warning: true, pane: .loginItems)
        case .off(let installed): return .words(installed ? RowCopy.installed : RowCopy.notInstalled)
        case .removeFailed: return .words(RowCopy.installed)
        case .installing, .updating: return .words(RowCopy.installing)
        case .starting: return .words(RowCopy.starting)
        case .needsRestart: return .words(RowCopy.restart)
        case .forbidden: return .words(RowCopy.forbidden)
        case .removing: return .words(RowCopy.removing)
        case .needsApplications, .unsupportedBuild, .failed, .removed: return .words(RowCopy.notInstalled)
        }
    }

    /// What the row says under its name: what it is for, and first what to do when macOS did not start it (its switch then
    /// stands on in System Settings, so the button alone would not say).
    static func extensionExplanation(_ s: CameraExtensionState, macOS: Int) -> String {
        guard s == .notFed(.notFound), macOS >= 15 else { return RowCopy.extensionExplanation }
        return RowCopy.extensionNotStarted
    }

    /// Sill's own access to cameras, as AVCaptureDevice.authorizationStatus says it (read, never asked).
    enum CameraAccess: Equatable { case allowed, denied, notAsked }

    /// The Camera row: allowed; refused (or restricted), Privacy & Security › Camera's button with the triangle; not
    /// asked yet, plain words, since Sill is not listed there until macOS has asked.
    static func cameraRow(_ access: CameraAccess) -> Row {
        switch access {
        case .allowed: return .allowed
        case .denied: return .button(RowCopy.openSettings, warning: true, pane: .camera)
        case .notAsked: return .words(RowCopy.notAsked)
        }
    }

    enum RowCopy {
        static let extensionTitle = String(localized: "Sill Camera")
        static let extensionExplanation = String(localized: "Lets apps on this Mac, such as FaceTime and Zoom, use the camera of your iPhone or iPad. macOS asks you to approve it when you turn on Use iPhone and iPad cameras in Streaming.")
        static let extensionNotStarted = String(localized: "It’s allowed but didn’t start. Click ⓘ beside Camera Extensions, then turn Sill Camera off and on again.")
        static let cameraTitle = String(localized: "Camera")
        static let cameraExplanation = String(localized: "Lets Sill pass your iPhone’s or iPad’s camera to Sill Camera. Sill never uses this Mac’s own camera. macOS asks the first time an app uses Sill Camera.")
        static let allowed = String(localized: "Allowed")
        static let openSettings = String(localized: "Open System Settings…")
        static let notAsked = String(localized: "Not asked yet")
        static let notInstalled = String(localized: "Not installed")
        static let installed = String(localized: "Installed")
        static let installing = String(localized: "Installing…")
        static let starting = String(localized: "Starting…")
        static let notStarted = String(localized: "Didn’t start")
        static let restart = String(localized: "Restart this Mac to finish")
        static let forbidden = String(localized: "Not allowed on this Mac")
        static let removing = String(localized: "Removing…")
    }

    // MARK: TEST ONLY: the dry run's answers

    /// The bare binary's `-SillCameraDryRun '<s> <answer>[; …]'`: what macOS would answer, s seconds after the dry run's
    /// request (activation or removal), one of `approval`, `complete`, `reboot`, `replace:A>B`, `keep:A` (Sill keeps build A;
    /// macOS then answers `fail:11`), `fail:N`, `disabled`,
    /// `enabled`, `removed`, `removedreboot` (removed once the Mac restarts) and `removefail:N`. Nil when a step does not read (the whole is refused), or there are more
    /// than 16. Without it the dry run answers an activation as macOS answers a build with no Sill Camera inside (code
    /// 4) and a removal as one with nothing to remove (code 4 again: removed).
    static func dryRunScript(_ raw: String) -> [(at: Double, event: Event)]? {
        var steps: [(at: Double, event: Event)] = []
        for part in raw.split(separator: ";") {
            let words = part.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard words.count == 2, let at = Double(words[0]), at.isFinite, at >= 0, at <= 600 else { return nil }
            let w = words[1]
            let event: Event
            if w == "approval" { event = .needsApproval }
            else if w == "complete" { event = .completed }
            else if w == "reboot" { event = .completesAfterReboot }
            else if w == "disabled" { event = .enabledInSettings(false) }
            else if w == "enabled" { event = .enabledInSettings(true) }
            else if w == "removed" { event = .removeCompleted(afterRestart: false) }
            else if w == "removedreboot" { event = .removeCompleted(afterRestart: true) }
            else if w.hasPrefix("fail:"), let n = Int(w.dropFirst(5)), (1...99).contains(n) { event = .failed(.systemExtension(n)) }
            else if w.hasPrefix("removefail:"), let n = Int(w.dropFirst(11)), (1...99).contains(n) { event = .removeFailed(.systemExtension(n)) }
            else if w.hasPrefix("keep:"), (1...16).contains(w.count - 5) { event = .keeping(build: String(w.dropFirst(5)), enabled: true) }
            else if w.hasPrefix("replace:") {
                let builds = w.dropFirst(8).split(separator: ">", omittingEmptySubsequences: false).map(String.init)
                guard builds.count == 2, !builds[0].isEmpty, !builds[1].isEmpty, builds.allSatisfy({ $0.count <= 16 }) else { return nil }
                event = .replacing(from: builds[0], to: builds[1])
            } else { return nil }
            steps.append((at, event))
        }
        guard !steps.isEmpty, steps.count <= 16 else { return nil }
        return steps.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
    }
}

/// What Settings › Streaming's camera section says (CameraExtensionPolicy.shown, .words).
enum CameraExtensionState: Equatable {
    /// The switch is off: nothing asked. `installed`: Sill Camera stays installed from an earlier activation here.
    case off(installed: Bool)
    case installing
    case starting
    /// An older Sill Camera is being replaced by this Sill's.
    case updating
    case awaitingApproval
    case needsApplications
    case disabledInSettings
    case forbidden
    case unsupportedBuild
    case needsRestart
    case cameraDenied
    /// Installed and active, but Sill's feed is not taken, and why.
    case notFed(CameraExtensionPolicy.Why)
    case ready
    case inUse(app: String?, device: String)
    /// In use, and the app shows words though the device's pictures come (CameraExtensionPolicy.Sink.unseen).
    case noPicture(app: String?, device: String)
    case failed(String)
    case removing
    /// Removed, or removed once this Mac restarts.
    case removed(afterRestart: Bool)
    case removeFailed(String)
}
