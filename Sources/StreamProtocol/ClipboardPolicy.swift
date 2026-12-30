import Foundation

/// The clipboard's rules, both ends (kind 32, docs/clipboard-plan.md): what a device's message asks
/// of the host, which change of the Mac's pasteboard the host sends and to whom, when a device
/// subscribes and stops, which text from the Mac a device writes, when the device offers its own
/// clipboard to the Mac (the chip), when a Paste also presses ⌘V there, and every word. Pure
/// (Foundation only): the host (HostClipboard) and the device (StreamClient+Clipboard) do only what
/// reads and writes a pasteboard, and Tests/checks/clipboard checks this file with StreamProtocol's
/// sources.
public enum ClipboardPolicy {
    /// `WindowList.clipboard` from a host that takes and sends text (1) and images (2, `imageGeneration`):
    /// this build's most. A host says 2 only while its Include images is on (`hostGeneration`).
    public static let generation = 2
    /// The generation from which a host and a subscription take images.
    public static let imageGeneration = 2
    /// The most image a sender sends away from home (AwayPolicy's away: through a VPN, over the internet,
    /// through a relay): 2 MiB, a bigger one made smaller to fit (ClipboardImage.fitted). An image is one
    /// message, and nothing else reaches that device while it crosses (the picture waits: StreamServer's
    /// image path), so the cap bounds the frozen picture: 2 MiB is 2.8 MB of JSON, about 6 s at 4 Mbit/s,
    /// where 8 MiB's 11 MB would be 22 s. A receiver takes up to `Clipboard.maxImageBytes` whatever its
    /// route. A default for Noah to confirm (the evaluation of #300, decision 3 (a)).
    public static let awayImageBytes = 2 << 20
    /// The most image a sender sends to or from a device: `Clipboard.maxImageBytes` at home,
    /// `awayImageBytes` away.
    public static func imageCap(away: Bool) -> Int { away ? awayImageBytes : Clipboard.maxImageBytes }

    /// `WindowList.clipboard` from a host: nil while Share clipboard with devices is off, else 2 while
    /// its Include images is on (the Mac owner's say: it sends and takes images) and 1 while it is off
    /// (text alone, as a host of generation 1: devices then offer it none).
    public static func hostGeneration(shareClipboard: Bool, images: Bool) -> Int? {
        guard shareClipboard else { return nil }
        return images ? imageGeneration : 1
    }
    /// The most a kind 32's JSON may be, either way (Clipboard.maxTextBytes says why).
    public static let maxPayload = StreamMessage.maxClientPayload
    /// A device's subscriptions and texts a second, per connection: a tap sends one. More is a runaway
    /// or hostile client, and each could replace the Mac's clipboard. A stop is never limited
    /// (`hostReceives`).
    public static let perSecond = 4
    /// How often the host looks at its pasteboard's change count while a device subscribes.
    public static let lookInterval = 0.25
    /// How long the Mac's text stays on the device's clipboard.
    public static let deviceExpiry = 600.0
    /// How long the chip stays at most.
    public static let chipLifetime = 20.0
    /// A session whose first list comes this soon after Sill became active still gets that look: an
    /// app switch long enough for the Mac to evict the suspended device brings a reconnect first.
    public static let activationWindow = 15.0
    /// How long "Sent to…" or "Too long…" stays.
    public static let noteLifetime = 3.0
    /// How long the host waits for an empty pasteboard to get its contents (`hostWaits`).
    public static let settleWindow = 1.0

    // MARK: The wire

    /// A kind 32 that sets the other side's clipboard to `text`: its JSON, or nil when the text is
    /// empty, longer than `Clipboard.maxTextBytes`, or its JSON longer than `maxPayload`.
    public static func payload(text: String) -> Data? {
        guard !text.isEmpty, text.utf8.count <= Clipboard.maxTextBytes else { return nil }
        let data = Wire.encode(Clipboard(text: text))
        guard !data.isEmpty, data.count <= maxPayload else { return nil }
        return data
    }

    /// A device's subscription: `{"accepts":2}` with its Include Images on (text and images; a host of
    /// generation 1 reads it as `{}`), `{}` with it off (text alone, as every device before images).
    public static func subscription(images: Bool) -> Data {
        Wire.encode(images ? Clipboard(accepts: imageGeneration) : Clipboard())
    }

    /// A kind 32 that sets the other side's clipboard to this PNG or JPEG image, or nil when it is
    /// neither, empty, or over `Clipboard.maxImageBytes` (ClipboardImage.fitted makes it fit first).
    public static func payload(image: Data) -> Data? {
        guard image.count <= Clipboard.maxImageBytes, Clipboard.imageType(image) != nil else { return nil }
        let data = Wire.encode(Clipboard(image: image))
        guard data.count <= StreamMessage.maxClipboardPayload else { return nil }
        return data
    }

    /// Whether a subscriber takes images after its kind 32 (`clip`; `was`, what it took before, nil for a
    /// connection not subscribed yet). What a message says of `accepts` counts, whatever else it carries
    /// (2 or more: images too). A message that does not say it: a subscription (`{}`, neither text nor an
    /// image) is generation 1's, text alone; a Paste (text or an image) leaves it as it was, nothing for a
    /// connection whose first kind 32 is one. Found in review (#300's D1): every kind 32 set it from its own
    /// `accepts`, and a Paste carries none, so one Paste from a device stopped the Mac's images reaching it
    /// for the rest of the session.
    public static func subscriberTakesImages(_ clip: Clipboard, was: Bool?) -> Bool {
        if let accepts = clip.accepts { return accepts >= imageGeneration }
        let pastes = (clip.text.map { !$0.isEmpty } ?? false) || clip.image != nil
        return pastes ? (was ?? false) : false
    }

    /// Who a device's image (`bytes` long) goes to: the other subscribers whose subscription takes
    /// images, one away from home only when it is within `awayImageBytes` (the Mac never re-encodes a
    /// device's image: parsing it would happen inside Sill, which holds Accessibility and Screen
    /// Recording), in the order given.
    public static func forwardImage<ID: Equatable>(to subscribers: [(id: ID, images: Bool, away: Bool)], from sender: ID,
                                                   bytes: Int) -> [ID] {
        subscribers.filter { $0.id != sender && $0.images && bytes <= imageCap(away: $0.away) }.map(\.id)
    }
    /// A device's switch going off: `{"stop":true}`.
    public static var stopping: Data { Wire.encode(Clipboard(stop: true)) }

    // MARK: The host

    /// A password manager's copy (marked `org.nspasteboard.ConcealedType`, or transient) goes to the
    /// devices like any other copy since 2026-10-29 (Noah, having pasted one: "I think its fine to
    /// copy password apps"); the builds before skipped the marked items unread.
    /// What came to the Mac from another of the person's devices through Universal Clipboard. Not
    /// sent: reading it would fetch it from that device (macOS shows that it is pasting from it) for
    /// every copy made there, and those devices have it already.
    public static let remoteClipboardType = "com.apple.is-remote-clipboard"
    /// On every item the host writes from a device's text, its value the host's launch ID
    /// (`WindowList.launchID`): this launch's own write is never sent back out.
    public static let ownType = "me.saffer.sill.clipboard"
    /// A copy of files in the Finder: never sent as an image (its items carry the files' icons).
    public static let fileURLType = "public.file-url"

    public enum HostSkip: String, Equatable, Sendable {
        /// From another of the person's devices through Universal Clipboard (`remoteClipboardType`).
        case remote
        /// What this host wrote itself from a device's text.
        case own
        /// No text (an image, a file without a name as text).
        case noText
        /// Empty text.
        case empty
        /// Longer than `Clipboard.maxTextBytes`, or its JSON longer than `maxPayload`.
        case tooLong
    }

    public enum HostDecision: Equatable, Sendable {
        /// To every subscriber, this kind 32.
        case send(Data)
        /// To every subscriber that takes images, this image, as the pasteboard holds it (its PNG, JPEG,
        /// HEIC or TIFF), once fitted to each subscriber's cap (ClipboardImage.fitted, `imageCap`) off the
        /// pasteboard's queue.
        case sendImage(Data)
        case skip(HostSkip)
    }

    /// A change whose pasteboard has no items yet: the host looks again before deciding, for up to
    /// `settleWindow` from its first look at that change count (`firstLook`). An app that copies
    /// clears the pasteboard (which moves the change count) and then writes, and the count does not
    /// move again for the write: a look between the two that took the count as dealt with would lose
    /// the copy (found live, a test copy lost to a look between them). A pasteboard left empty is
    /// decided once the window is over.
    public static func hostWaits(types: [String], firstLook: Double, now: Double) -> Bool {
        types.isEmpty && now - firstLook < settleWindow
    }

    /// A change of the Mac's pasteboard (`changeCount`, its items' `types`): whether the host sends
    /// it. Its own write first (`ownChangeCount`, the count after it; or its marker naming this
    /// launch), then Universal Clipboard's, from the types alone, so another device's copy is never
    /// read; only then the text (`text`), and the
    /// marker's value (`ownMarker`) only when its type is there.
    /// With no text, an image (`image`: the pasteboard's as it is there, read only when given: nil while no
    /// subscriber takes images or this Mac's Include images is off, so nothing of an image is read for
    /// nobody), never for a copy of files (`fileURLType`), whose items carry the files' icons as images.
    public static func hostDecides(types: [String], changeCount: Int, ownChangeCount: Int?, launchID: String,
                                   ownMarker: () -> String?, text: () -> String?,
                                   image: (() -> Data?)? = nil) -> HostDecision {
        if let own = ownChangeCount, own == changeCount { return .skip(.own) }
        if types.contains(remoteClipboardType) { return .skip(.remote) }
        if types.contains(ownType), ownMarker() == launchID { return .skip(.own) }
        guard let text = text() else {
            guard let image, !types.contains(fileURLType), let picture = image(), !picture.isEmpty else { return .skip(.noText) }
            return .sendImage(picture)
        }
        guard !text.isEmpty else { return .skip(.empty) }
        guard let data = payload(text: text) else { return .skip(.tooLong) }
        return .send(data)
    }

    public enum Refusal: String, Equatable, Sendable {
        /// Not a Clipboard's JSON.
        case undecodable
        /// Text longer than `Clipboard.maxTextBytes` (a device of this change never sends it).
        case tooLong
        /// A subscription or text past `perSecond` in a second (`hostReceives`).
        case rate
        /// An image while this Mac takes none (its Include images off: its lists say 1, so no device of
        /// this generation sends one).
        case images
    }

    /// What a device's kind 32 asks of the host.
    public enum FromDevice: Equatable, Sendable {
        /// Send this connection the Mac's copies from now on.
        case subscribe
        /// The same, and this text becomes the Mac's clipboard (and goes to every other subscriber).
        case set(String)
        /// The same, and this PNG or JPEG becomes the Mac's clipboard (and goes to every other subscriber
        /// that takes images).
        case setImage(Data)
        /// Send this connection nothing more.
        case stop
        /// Nothing: not subscribed, nothing set.
        case refuse(Refusal)
    }

    /// `stop` wins over anything with it; text that is not empty sets; else an image sets (a PNG or
    /// JPEG within `Clipboard.maxImageBytes`; anything else refused); anything else (`{}`, empty text)
    /// subscribes.
    public static func fromDevice(_ payload: Data) -> FromDevice { fromDevice(Wire.decode(Clipboard.self, from: payload)) }

    /// The same for a kind 32 decoded once (nil: it did not decode): the host decodes a device's message
    /// once, for the lock and for this (#300's D7: an image's 11 MB of JSON was decoded three times on the
    /// main actor, where every device's input is handled).
    public static func fromDevice(_ clip: Clipboard?) -> FromDevice {
        guard let clip else { return .refuse(.undecodable) }
        if clip.stop == true { return .stop }
        guard let text = clip.text, !text.isEmpty else {
            guard let image = clip.image else { return .subscribe }
            guard image.count <= Clipboard.maxImageBytes else { return .refuse(.tooLong) }
            return Clipboard.imageType(image) == nil ? .refuse(.undecodable) : .setImage(image)
        }
        guard text.utf8.count <= Clipboard.maxTextBytes else { return .refuse(.tooLong) }
        return .set(text)
    }

    /// Who a device's text goes to: every subscriber but the one that sent it, in the order given.
    public static func forward<ID: Equatable>(to subscribers: [ID], from sender: ID) -> [ID] {
        subscribers.filter { $0 != sender }
    }

    /// A device's kind 32 at `now`, as the host takes it: what it asks (`fromDevice`), and the
    /// connection's `arrivals` to keep (the times of its subscriptions and texts taken in the last
    /// second). A subscription or text is taken at most `perSecond` times in any second (`admits`),
    /// the rest refused (`rate`). A stop is always taken, past the rate too: the device's switch went
    /// off, and a stop lost to the rate left the Mac's copies going to that device (found in review:
    /// off, on, off, on, off within a second, and the next copy still went). Neither a stop nor a
    /// refusal counts against the rate.
    public static func hostReceives(_ payload: Data, arrivals: [Double], now: Double, imagesOn: Bool = true) -> (ask: FromDevice, kept: [Double]) {
        hostReceives(Wire.decode(Clipboard.self, from: payload), arrivals: arrivals, now: now, imagesOn: imagesOn)
    }

    /// The same for a kind 32 decoded once. While this Mac's Include images is off (`imagesOn` false) a
    /// device's image is refused (`images`) and sets nothing.
    public static func hostReceives(_ clip: Clipboard?, arrivals: [Double], now: Double, imagesOn: Bool) -> (ask: FromDevice, kept: [Double]) {
        var ask = fromDevice(clip)
        if case .setImage = ask, !imagesOn { ask = .refuse(.images) }
        guard countsAgainstRate(ask) else { return (ask, arrivals) }
        let admitted = admits(arrivals: arrivals, now: now)
        return (admitted.taken ? ask : .refuse(.rate), admitted.kept)
    }

    /// What the rate counts: a subscription or text, each of which can replace the Mac's clipboard
    /// or print a line. Never a stop, which only ends what goes to the device, nor a refusal, which
    /// does nothing.
    static func countsAgainstRate(_ ask: FromDevice) -> Bool {
        switch ask {
        case .subscribe, .set, .setImage: return true
        case .stop, .refuse: return false
        }
    }

    /// The rate of a connection's subscriptions and texts at `now`, after `arrivals` (the times of its
    /// earlier ones taken): whether this one is taken, at most `perSecond` in any second, and the
    /// arrivals to keep (the last second's, with this one when taken).
    public static func admits(arrivals: [Double], now: Double) -> (taken: Bool, kept: [Double]) {
        let recent = arrivals.filter { now - $0 < 1 }
        guard recent.count < perSecond else { return (false, recent) }
        return (true, recent + [now])
    }

    // MARK: The host: an image on its way to a device (StreamServer's image path)

    /// A connection holding no more than this that it has not taken holds nothing but control messages
    /// (the files plan's `idleBytes`).
    public static let imageIdleBytes = 64 * 1024

    /// Whether the Mac starts an image to a device now: only while its connection holds no more than
    /// `imageIdleBytes` it has not taken and no keyframe is still crossing to it, so the image never
    /// queues behind the picture's backlog and a keyframe never waits for an image (#300's D4: one copied
    /// image held every frame behind it, and the device was dropped as not draining). An image is one
    /// message: from the moment one waits for a device until it has crossed, that device's frames are
    /// withheld (its queue drains, and nothing waits behind the image), and a keyframe brings its picture
    /// back after. It goes on a path of its own, as the sound's: never counted as the picture's messages or
    /// in the drain eviction, its bytes counted as every message's are (the link judge, remote pacing).
    public static func hostMaySendImage(pendingBytes: Int, keyframesInFlight: Int) -> Bool {
        pendingBytes <= imageIdleBytes && keyframesInFlight == 0
    }

    /// While an image waits for a device or crosses to it, its frames are withheld, so the home door's
    /// drain eviction (a frame not taken for 4 s) never meets a device that has gone: one silent this
    /// long then, connected at least as long, is dropped, at either door (a device pings four times a
    /// second; the remote door drops any device silent this long, StreamServer.remoteSilence).
    public static let imageSilence = 8.0
    public static func dropsSilentWhileImage(silentFor: Double, connectedFor: Double) -> Bool {
        connectedFor >= imageSilence && silentFor > imageSilence
    }

    /// A device that still pings but takes nothing (its frames withheld meanwhile, so no drain eviction
    /// meets it either): one whose image has waited or crossed longer than `imageSilence` and its `bytes`
    /// at the receipt's floor (`receiptFloorBytesPerSecond`, 2 Mbit/s: 11 MB, 53 s) is dropped as not
    /// draining.
    public static func imageStalls(busyFor: Double, bytes: Int) -> Bool {
        busyFor > imageSilence + Double(bytes) / receiptFloorBytesPerSecond
    }

    // MARK: The host: macOS's paste privacy

    /// What macOS lets Sill do with the Mac's clipboard: NSPasteboard's `accessBehavior` (macOS 15.4
    /// and later; AppKit's NSPasteboard.h). macOS can ask before each read an app makes on its own, as
    /// iOS does, and lists the apps it has asked about in System Settings › Privacy & Security ›
    /// Paste from Other Apps, where each can be set to ask, allow or deny. Sill reads the clipboard at
    /// each copy while a device shares it, with no one at the Mac asking it to, so it reads only
    /// while macOS allows every read (`hostLooks`; found in review: the access was never checked).
    public enum MacAccess: String, Equatable, Sendable {
        /// Every read allowed: `.alwaysAllow`, or a macOS before 15.4, which never asks.
        case allowed
        /// macOS would ask before each read, and has not asked about Sill yet (`.default`): Sill is
        /// not listed in System Settings until it has.
        case notAsked
        /// macOS asks before each read (`.ask`); Sill is listed in System Settings.
        case asks
        /// macOS refuses every read (`.alwaysDeny`).
        case denied
    }

    /// `raw`: `NSPasteboard.general.accessBehavior.rawValue` (0 default, 1 ask, 2 always allow,
    /// 3 always deny), nil before macOS 15.4. A value this build does not know counts as asking:
    /// nothing is read in the background.
    public static func macAccess(raw: Int?) -> MacAccess {
        switch raw {
        case nil, 2?: return .allowed
        case 0?: return .notAsked
        case 3?: return .denied
        default: return .asks
        }
    }

    /// Whether the host reads its pasteboard at all: only while macOS allows every read. While it
    /// asks, each read would bring macOS's alert, at every copy, and the read would wait for the
    /// answer; while it denies, a read gets nothing.
    public static func hostLooks(_ access: MacAccess) -> Bool { access == .allowed }

    public enum AccessStep: Equatable, Sendable {
        /// Look as usual.
        case look
        /// macOS allows every read again: the change count as it stands is taken as seen, so what was
        /// copied while it did not is never sent.
        case takeAsSeen
        /// Read nothing, not even the change count.
        case wait
    }

    /// A look's first step, from macOS's answer now and at the look before it (`was`; nil before the
    /// first, when the count was taken as seen if macOS allowed it).
    public static func accessStep(was: MacAccess?, now: MacAccess) -> AccessStep {
        guard hostLooks(now) else { return .wait }
        return was.map(hostLooks) == false ? .takeAsSeen : .look
    }

    /// The host's line when macOS's answer changes while a device shares the clipboard (`was` nil
    /// before the first look): one when copies start staying on the Mac, one when they go again, none
    /// while macOS allows every read from the start, and none for a change that keeps the words.
    public static func accessLine(was: MacAccess?, now: MacAccess) -> String? {
        if was == nil && now == .allowed { return nil }
        let line = Copy.macAccessLine(now)
        return was.map(Copy.macAccessLine) == line ? nil : line
    }

    // MARK: The device

    /// Whether the Mac's list says it takes and sends the clipboard (text, from generation 1).
    public static func hostTakes(_ hostClipboard: Int?) -> Bool { (hostClipboard ?? 0) >= 1 }
    /// Whether it takes and sends images too.
    public static func hostTakesImages(_ hostClipboard: Int?) -> Bool { (hostClipboard ?? 0) >= imageGeneration }

    /// Whether this device offers images (its Paste control takes them, its chip lights for one, a Mac's
    /// is written): its Include Images on (`imagesOn`, off unless turned on) and a Mac that says it takes
    /// them. Share Clipboard is asked beside it, as for text.
    public static func deviceOffersImages(imagesOn: Bool, hostClipboard: Int?) -> Bool {
        imagesOn && hostTakesImages(hostClipboard)
    }

    /// A kind 32 from the Mac, decoded once: the image the device writes to its clipboard, or nil. Only
    /// with Share Clipboard and Include Images on, from a Mac that takes images, a PNG or JPEG within the
    /// cap, told by its size and first bytes (#300's D7: it was encoded again to be measured).
    public static func deviceWritesImage(_ clip: Clipboard?, switchOn: Bool, imagesOn: Bool, hostClipboard: Int?) -> Data? {
        guard switchOn, deviceOffersImages(imagesOn: imagesOn, hostClipboard: hostClipboard), let image = clip?.image,
              image.count <= Clipboard.maxImageBytes, Clipboard.imageType(image) != nil else { return nil }
        return image
    }

    /// An image the system's Paste control gave, as ClipboardImage.fitted made it for this session
    /// (`imageCap(away:)`): to a connected Mac that takes images while Share Clipboard and Include Images
    /// are on; one over the cap (it never is, fitted) is too big.
    public static func deviceSendsImage(_ image: Data, connected: Bool, hostClipboard: Int?, switchOn: Bool,
                                        imagesOn: Bool, away: Bool) -> DeviceSend {
        guard connected, switchOn, deviceOffersImages(imagesOn: imagesOn, hostClipboard: hostClipboard) else { return .nothing }
        guard image.count <= imageCap(away: away), let data = payload(image: image) else { return .tooLong }
        return .send(data)
    }

    public enum Subscription: Equatable, Sendable {
        /// Send `subscription` now.
        case subscribe
        /// Send `stopping` now.
        case stop
        case none
    }

    /// The device's subscription on its connection: subscribe while the Mac takes the clipboard, the
    /// switch is on and this connection has not; stop when it has and the switch went off. A Mac
    /// that stopped saying it (its Share clipboard with devices turned off) forgot every
    /// subscription, so the connection has none, and subscribes again when it says it again.
    /// Include Images (`imagesOn`) is what the subscription says (`subscription(images:)`), and a move of
    /// it subscribes again at once (`subscribedImages`: what the last one said), which the Mac takes as
    /// the subscriber's new word (`subscriberTakesImages`).
    /// Returns what to send and whether the connection is subscribed after it.
    public static func deviceSubscription(hostClipboard: Int?, switchOn: Bool, subscribed: Bool,
                                          imagesOn: Bool = false, subscribedImages: Bool = false)
        -> (send: Subscription, subscribed: Bool) {
        guard hostTakes(hostClipboard) else { return (.none, false) }
        if switchOn && (!subscribed || subscribedImages != imagesOn) { return (.subscribe, true) }
        if !switchOn && subscribed { return (.stop, false) }
        return (.none, subscribed)
    }

    /// What this device sent last, and its clipboard's change count right after.
    public struct Sent: Equatable, Sendable {
        public var text: String
        public var changeCount: Int
        public init(text: String, changeCount: Int) { self.text = text; self.changeCount = changeCount }
    }

    /// A kind 32 from the Mac: the text the device writes to its clipboard, or nil. Only with the
    /// switch on, from a Mac that takes the clipboard, text not empty and within the cap, and never
    /// the text this device sent while its clipboard still holds it (its change count unchanged
    /// since the send: the Mac's echo, which a host of this generation never sends).
    public static func deviceWrites(_ payload: Data, switchOn: Bool, hostClipboard: Int?, lastSent: Sent?,
                                    changeCount: Int) -> String? {
        deviceWrites(Wire.decode(Clipboard.self, from: payload), switchOn: switchOn, hostClipboard: hostClipboard,
                     lastSent: lastSent, changeCount: changeCount)
    }

    /// The same for a kind 32 decoded once (the device decodes the Mac's off its main thread).
    public static func deviceWrites(_ clip: Clipboard?, switchOn: Bool, hostClipboard: Int?, lastSent: Sent?,
                                    changeCount: Int) -> String? {
        guard switchOn, hostTakes(hostClipboard), let clip,
              let text = clip.text, !text.isEmpty, text.utf8.count <= Clipboard.maxTextBytes else { return nil }
        if let lastSent, lastSent.text == text, lastSent.changeCount == changeCount { return nil }
        return text
    }

    /// Whether the clipboard holds what the person copied on this device since Sill's window left the front, which a copy on the
    /// Mac must not replace: a session goes on out of sight (Stay Connected in the Background, the microphone in a call, another
    /// window of Sill in front), and the person is in another app. `left`: the change count as the window left, nil while it is
    /// in front, where the newest copy wins. `wrote`: the count of the Mac's copy Sill last wrote here, which the Mac's
    /// next one replaces as ever. `empty`: nothing is there to lose (iOS took the Mac's copy away, `deviceExpiry` later).
    /// `remote`: Universal Clipboard brought it, most often the Mac's own copy; asked last.
    public static func keepsOwnCopy(left: Int?, changeCount: Int, wrote: Int?, empty: Bool, remote: @autoclosure () -> Bool) -> Bool {
        guard let left, !empty else { return false }
        return changeCount != left && changeCount != wrote && !remote()
    }

    /// Whether iOS took what Sill wrote: every write raises the count. One it did not take is no copy of the Mac's, and
    /// the person's own that is there still is offered to the Mac at the return.
    public static func landed(before: Int, after: Int) -> Bool { after != before }

    /// The marker an app puts on a copy that holds a secret (a password manager's; nspasteboard.org).
    public static let concealedType = "org.nspasteboard.ConcealedType"

    /// Why the chip is offered: what the Paste would send.
    public enum ChipOffer: String, Equatable, Sendable { case text, image }

    /// Why it is not.
    public enum ChipSkip: String, Equatable, Sendable {
        case notSharing = "not sharing with this Mac"
        case dealtWith = "dealt with"
        case firstLook = "the first look, nothing to compare with"
        case restarted = "iOS counts from the start again"
        case remote = "copied on another device (Universal Clipboard)"
        case concealed = "marked as a secret"
        case nothingToSend = "nothing Sill can send"

        /// Whether the clipboard as it is now counts as dealt with from this look on. Not when a switch could
        /// still make it sendable (Share Clipboard, Include Images).
        public var dealsWithIt: Bool {
            switch self {
            case .firstLook, .restarted, .remote, .concealed: return true
            case .notSharing, .dealtWith, .nothingToSend: return false
            }
        }
    }

    public enum ChipLook: Equatable, Sendable {
        case offer(ChipOffer)
        case skip(ChipSkip)
    }

    /// The chip, "Paste on ‹Mac›": only for something the person copied on this device since Sill last
    /// dealt with its clipboard. `handled` is the change count Sill last dealt with (sent, written by Sill
    /// itself, the chip dismissed or seen, or skipped here). Asked when Sill becomes active, and at a
    /// session's start soon after (`looksAtSessionStart`).
    /// - No count to compare with, or one below `handled` (iOS counts from the start again after a restart):
    ///   whether anything is new cannot be told, so nothing is offered and the next copy is.
    /// - But when Sill last put the Mac's copy there and its time is up (`ownGone`), iOS has taken that away, and the
    ///   count can have gone back with it: whatever is there now was put there since, whatever its count.
    /// - What Universal Clipboard brought (`remoteClipboardType`; most often the Mac's own copy) is never
    ///   offered, nor what an app marked as a secret.
    /// - Text, or an image while this device offers images (`deviceOffersImages`); nothing else can be sent.
    /// The pasteboard's kinds (`types`, then `hasStrings`, `hasImages`: none of them asks to paste) are looked
    /// at only for a count that is new.
    public static func chipLook(connected: Bool, hostClipboard: Int?, switchOn: Bool, imagesOn: Bool, changeCount: Int, handled: Int?, ownGone: Bool = false,
                                types: () -> [String], hasStrings: () -> Bool, hasImages: () -> Bool) -> ChipLook {
        guard connected, hostTakes(hostClipboard), switchOn else { return .skip(.notSharing) }
        guard let handled else { return .skip(.firstLook) }
        if !ownGone, changeCount == handled { return .skip(.dealtWith) }
        if !ownGone, changeCount < handled { return .skip(.restarted) }
        let types = types()
        if types.contains(remoteClipboardType) { return .skip(.remote) }
        if types.contains(concealedType) { return .skip(.concealed) }
        if hasStrings() { return .offer(.text) }
        if deviceOffersImages(imagesOn: imagesOn, hostClipboard: hostClipboard), hasImages() { return .offer(.image) }
        return .skip(.nothingToSend)
    }

    /// Whether the Mac's copy that Sill wrote here, the last thing it dealt with, is gone: iOS takes it away at `until`
    /// (`deviceExpiry` after the write). Nil: what Sill last dealt with was something else.
    public static func ownIsGone(until: Double?, now: Double) -> Bool {
        guard let until else { return false }
        return now > until
    }

    /// How long the chip is on screen before its copy counts as seen: Sill left, or the session over, after
    /// that, and the copy is not offered again (before, every return to Sill offered it afresh for 20 s).
    public static let chipSeen = 5.0
    public static func chipWasSeen(shownFor: Double) -> Bool { shownFor >= chipSeen }

    /// The time on screen a chip offered for `changeCount` starts from: what it has spent already when it was
    /// offered for the same copy before (`spent`), so one copy's chip has one `chipLifetime` in all.
    public static func chipStartsAt(changeCount: Int, spent: (changeCount: Int, shownFor: Double)?) -> Double {
        guard let spent, spent.changeCount == changeCount else { return 0 }
        return spent.shownFor
    }

    /// Whether the chip's `chipLifetime` runs now: only while the chip is on screen (nothing open over
    /// the stream, no note in its place), Sill is active, and VoiceOver is off. Hidden, it waits; with
    /// VoiceOver on it stays until Paste or Dismiss. Found in review: it ran out unseen under the tour
    /// or the Settings panel, and in 20 s for someone finding it with VoiceOver, and each time the copy
    /// counted as dealt with.
    public static func chipCounts(onScreen: Bool, active: Bool, voiceOver: Bool) -> Bool {
        onScreen && active && !voiceOver
    }

    /// A session's first list that says the Mac takes the clipboard, at `now`: whether Sill's
    /// activation (`activatedAt`, nil for none yet) owes it the chip's look.
    public static func looksAtSessionStart(activatedAt: Double?, now: Double) -> Bool {
        guard let activatedAt else { return false }
        return now >= activatedAt && now - activatedAt <= activationWindow
    }

    public enum DeviceSend: Equatable, Sendable {
        case send(Data)
        /// The text is longer than the cap: nothing sent, the person told.
        case tooLong
        /// Nothing to send (no text, not connected, the Mac does not take it, the switch off).
        case nothing
    }

    /// What the system's Paste control gave (`strings`, one per item): the first that is not empty
    /// goes, as kind 32, to a connected Mac that takes the clipboard while the switch is on.
    public static func deviceSends(_ strings: [String], connected: Bool, hostClipboard: Int?, switchOn: Bool) -> DeviceSend {
        guard connected, hostTakes(hostClipboard), switchOn, let text = strings.first(where: { !$0.isEmpty }) else { return .nothing }
        guard let data = payload(text: text) else { return .tooLong }
        return .send(data)
    }

    /// A Paste's text counts as sent once the Mac has read it: a ping that goes after it through the
    /// session's one door (StreamClient's SessionLink, so on the same connection and after it, wherever
    /// a move takes what waits) comes back, and the Mac echoes a ping only once it has read all that
    /// came before it on that connection. Its payload is this many random bytes, so no other pong
    /// passes for it: an ordinary ping's is 8 (the time it went), a move's fence ping's 8. Found in
    /// review: "Sent" came as the message was handed over, and a connection already dead (an app switch,
    /// the Mac asleep) lost the text while the copy counted as handled for good.
    public static let receiptLength = 16

    /// How long a Paste waits for that pong before it says the text did not reach the Mac: four times
    /// the worst recent round trip, and at least 4 s, as a settings pick waits; and the message's `bytes`
    /// at `receiptFloorBytesPerSecond` on top (#300's D5: an image's 11 MB of JSON takes more than 4 s on
    /// any uplink slower than 23 Mbit/s, so "Didn’t reach…" came though the image arrived, and Paste on
    /// ‹Mac› Right Away never pressed ⌘V, its receipt late).
    public static func receiptWait(worstRttMs: Int?, bytes: Int = 0) -> Double {
        max(4, 4 * Double(worstRttMs ?? 0) / 1000) + Double(bytes) / receiptFloorBytesPerSecond
    }
    /// The slowest uplink a Paste's receipt allows for: 2 Mbit/s (250,000 bytes a second). 8 MiB of image
    /// (11 MB of JSON) waits 49 s at most, 2 MiB away (2.8 MB) 15 s; a text of a few bytes as before.
    public static let receiptFloorBytesPerSecond = 250_000.0

    /// A Paste this big says "Sending to ‹Mac›…" until its receipt or its time comes (`Copy.sending`), so a
    /// big image's wait is never a silence: more than `sendingNoteBytes` of JSON.
    public static let sendingNoteBytes = 256 * 1024
    public static func showsSending(bytes: Int) -> Bool { bytes > sendingNoteBytes }

    /// Paste right away (2026-10-29; Noah, with the clipboard on his iPad: "still doesn't automatically
    /// Cmd+V"): with this device's switch on (Paste on ‹Mac› Right Away, on unless turned off), a
    /// Paste's receipt also presses ⌘V on the Mac, ⌘'s own key around V (the device's KeyChord.paste),
    /// so the text lands where the Mac's cursor is: in the streamed window's app, which the Mac brings
    /// forward for a key as for any input, or on the Desktop in the app in front. Only on the receipt:
    /// before it the Mac may not have the text yet, and ⌘V would paste what its clipboard held before
    /// (a password copied an hour ago, say). Only for a receipt that came in time (`receiptWait`): one
    /// that comes after "Didn’t reach…" still counts as sent, but a ⌘V seconds after the tap could
    /// land where the person has gone since. Only while something streams: the Mac drops input with
    /// nowhere to land (StreamCoordinator), so the note would promise a paste that never came. Only
    /// while the Mac still shares its clipboard (its last list's `clipboard`): a Mac whose Share
    /// clipboard with devices went off while the text was on its way reads the text and drops it
    /// (HostClipboard), yet echoes the ping after it all the same, so the receipt comes for a text it
    /// never wrote, and ⌘V would paste what its clipboard held before; the list that says it stopped
    /// sharing comes before that receipt whenever the switch went off before the Mac read the ping
    /// (found in review: the switch turned off while a Paste was on its way, and ⌘V went). Never while
    /// the first-run tour shows (`tourShows`, the device's `inputPaused`), which keeps every input from
    /// the Mac. Without all of these, today's Paste: the text on the Mac's clipboard and "Press ⌘V
    /// there".
    public static func pastesOnReceipt(rightAway: Bool, late: Bool, streaming: Bool, hostClipboard: Int?, tourShows: Bool) -> Bool {
        rightAway && !late && streaming && hostTakes(hostClipboard) && !tourShows
    }

    /// The key ⌘V presses: V's HID usage (the keyboard page's 0x19), virtual key 9 on the Mac.
    public static let pasteKey: UInt16 = 0x19

    /// How long after the receipt ⌘V goes. The host writes a device's text to its pasteboard on a
    /// queue of its own (HostClipboard's Board), after it has read the message, while it echoes the
    /// ping that brings the receipt from the network queue at once: a ⌘V right behind the receipt can
    /// reach the Mac before the write has finished and paste the clipboard's old contents
    /// (docs/clipboard-plan.md, "Paste right away": measured on loopback).
    public static let pasteDelay = 0.05

    /// The note a receipt brings, written and spoken: "Pasted on ‹Mac›." when ⌘V went with it
    /// (`pastesOnReceipt`), else today's "Sent to ‹Mac›’s clipboard. Press ⌘V there."
    public static func receiptNote(pasted: Bool, mac: String) -> (text: String, spoken: String) {
        pasted ? (Copy.pasted(mac: mac), Copy.pasted(mac: mac)) : (Copy.sent(mac: mac), Copy.sentSpoken(mac: mac))
    }

    /// Where the chip goes on the stream panel: under the bar at its top trailing corner sideways, and
    /// at its bottom corner while the link's line holds the top; held upright, at the picture's bottom
    /// trailing corner, just above the window bar or row 1 (the bar is under the picture there).
    public enum Corner: Equatable, Sendable { case topTrailing, bottomTrailing }
    public static func chipCorner(landscape: Bool, linkLineShown: Bool) -> Corner {
        landscape && !linkLineShown ? .topTrailing : .bottomTrailing
    }

    // MARK: Words

    public enum Copy {
        /// "256 KB".
        public static var cap: String { String(localized: "\(Clipboard.maxTextBytes / 1024) KB") }

        // The chip.
        public static func chipTitle(mac: String) -> String { String(localized: "Paste on \(mac)") }
        public static var chipSubtitle: String { String(localized: "Then press ⌘V there.") }
        /// The chip's words for VoiceOver, one element; its Paste button and Dismiss are their own. "The
        /// text or image" while this device offers images (`deviceOffersImages`).
        /// (Whole sentences for each, for translation: no "text or image" set into one.)
        public static func chipSpoken(mac: String, device: String, images: Bool = false) -> String {
            images ? String(localized: "Paste on \(mac). Sends the text or image you copied on this \(device) to \(mac)’s clipboard. Then press Command-V there.")
                   : String(localized: "Paste on \(mac). Sends the text you copied on this \(device) to \(mac)’s clipboard. Then press Command-V there.")
        }
        public static var dismiss: String { String(localized: "Dismiss") }
        /// Told to VoiceOver when the chip first shows for a copy (found in review: it came unannounced).
        public static func chipAnnouncement(mac: String) -> String { String(localized: "Paste on \(mac) is available, near the bar.") }
        /// The Paste button's hint, on the chip and in Settings.
        public static func pasteHint(mac: String, device: String, images: Bool = false) -> String {
            images ? String(localized: "Sends the text or image you copied on this \(device) to \(mac)’s clipboard.")
                   : String(localized: "Sends the text you copied on this \(device) to \(mac)’s clipboard.")
        }
        public static func sent(mac: String) -> String { String(localized: "Sent to \(mac)’s clipboard. Press ⌘V there.") }
        public static func sentSpoken(mac: String) -> String { String(localized: "Sent to \(mac)’s clipboard. Press Command-V there.") }
        public static func tooLong(mac: String) -> String { String(localized: "Too long to send: \(mac) takes up to \(cap) of text.") }
        /// An image over the cap after fitting (ClipboardImage.fitted makes every image it reads fit, so
        /// this is a safeguard), at home and away.
        public static func imageTooBig(mac: String, away: Bool = false) -> String {
            away ? String(localized: "Too big to send: \(mac) takes images up to 2 MB away from home.")
                 : String(localized: "Too big to send: \(mac) takes images up to 8 MB.")
        }
        /// The Paste control's image could not be read (#300's D11: it said "Too big to send…").
        public static var imageUnreadable: String { String(localized: "Couldn’t send the image you copied: it couldn’t be read.") }
        /// A big Paste on its way (`showsSending`), until its receipt or "Didn’t reach…".
        public static func sending(mac: String) -> String { String(localized: "Sending to \(mac)…") }
        public static func sendingSpoken(mac: String) -> String { String(localized: "Sending to \(mac).") }
        /// No receipt in time (`receiptWait`): the copy is not counted as dealt with, so the chip offers
        /// it again.
        public static func notSent(mac: String) -> String { String(localized: "Didn’t reach \(mac). Try Paste again.") }

        // Paste right away (`pastesOnReceipt`): with the switch on, the words say where the text goes;
        // with it off, the words above (the chip's subtitle, its spoken label and the Paste button's
        // hint as they were).
        /// The chip's subtitle: under "Paste on ‹Mac›", where it goes. No longer than today's "Then press
        /// ⌘V there.", which the chip holds on a 375 pt iPhone at xLarge text, where "It goes where the
        /// cursor is." was cut short ("It goes where the cur…", found in review; at 393 pt "…the curso…").
        public static func chipSubtitle(rightAway: Bool) -> String { rightAway ? String(localized: "Where the cursor is.") : chipSubtitle }
        /// The chip's words for VoiceOver.
        public static func chipSpoken(mac: String, device: String, rightAway: Bool, images: Bool = false) -> String {
            guard rightAway else { return chipSpoken(mac: mac, device: device, images: images) }
            return images ? String(localized: "Paste on \(mac). Pastes the text or image you copied on this \(device) where \(mac)’s cursor is.")
                          : String(localized: "Paste on \(mac). Pastes the text you copied on this \(device) where \(mac)’s cursor is.")
        }
        /// The Paste button's hint, on the chip and in Settings.
        public static func pasteHint(mac: String, device: String, rightAway: Bool, images: Bool = false) -> String {
            guard rightAway else { return pasteHint(mac: mac, device: device, images: images) }
            return images ? String(localized: "Pastes the text or image you copied on this \(device) where \(mac)’s cursor is.")
                          : String(localized: "Pastes the text you copied on this \(device) where \(mac)’s cursor is.")
        }
        /// A receipt with ⌘V (`receiptNote`), written and spoken alike.
        public static func pasted(mac: String) -> String { String(localized: "Pasted on \(mac).") }

        // The Settings panel's This iPad group.
        public static var switchTitle: String { String(localized: "Share Clipboard") }
        public static func rowTitle(mac: String) -> String { String(localized: "Paste on \(mac)") }
        /// The switch under Share Clipboard, shown while it is on.
        public static func rightAwayTitle(mac: String) -> String { String(localized: "Paste on \(mac) Right Away") }
        /// The group's footnote with that switch: on, where Paste's text goes and what turning the switch
        /// off leaves; off (or Share Clipboard off), the footnote as it was.
        public static func footnote(on: Bool, rightAway: Bool, mac: String, device: String) -> String {
            guard on, rightAway else { return footnote(on: on, mac: mac, device: device) }
            return String(localized: "Text you copy on \(mac) is ready to paste on this \(device). To paste on \(mac), copy text here and tap Paste: it goes where \(mac)’s cursor is. With Paste on \(mac) Right Away off, Paste only puts it on \(mac)’s clipboard.")
        }
        public static func footnote(on: Bool, mac: String, device: String) -> String {
            on ? String(localized: "Text you copy on \(mac) is ready to paste on this \(device). To paste on \(mac), copy text here, tap Paste, then press ⌘V there.")
               : String(localized: "Nothing you copy goes between this \(device) and \(mac) while this is off.")
        }
        /// While it is on, on a session with a Mac this device never paired with (MacTrust): that Mac's copies stay away.
        public static func unpairedFootnote(mac: String, device: String) -> String {
            String(localized: "Pair this \(device) with \(mac) to get what you copy there. To paste on \(mac), copy text here and tap Paste.")
        }
        /// The group's footnote while Include Images shows (`images`: its value; nil while it does not, Share
        /// Clipboard off or a Mac that takes no images): the words above, then what Include Images does.
        public static func footnote(on: Bool, rightAway: Bool, images: Bool?, mac: String, device: String) -> String {
            let words = footnote(on: on, rightAway: rightAway, mac: mac, device: device)
            guard on, let images else { return words }
            return words + gapBetween + imagesNote(on: images, mac: mac, device: device)
        }

        // Include Images: this device's switch under Paste on ‹Mac› Right Away (generation 2), off unless
        // turned on, shown while Share Clipboard is on and the Mac says it takes images.
        public static var imagesTitle: String { String(localized: "Include Images") }
        /// Under the group, after its words: what the switch does on, and what turning it on would.
        public static func imagesNote(on: Bool, mac: String, device: String) -> String {
            on ? String(localized: "Images you copy on \(mac) come to this \(device) too, and Paste can send an image you copied here. A big one is made smaller to fit 8 MB (2 MB away from home) and takes a moment to arrive.")
               : String(localized: "With Include Images on, images you copy on \(mac) come to this \(device) too, and Paste can send an image you copied here.")
        }

        // Sill for Mac's Settings › General, under Share clipboard with devices.
        /// Its footnote ("theirs here" read as if a device's copies came by themselves, so it names Paste;
        /// a password manager's copies go like any other since 2026-10-29, so it no longer excepts them).
        /// Images have their own switch and words under it (`macImagesTitle`).
        public static let macFootnote = String(localized: "Text you copy here can be pasted on a connected iPhone or iPad, and text sent from one with Paste becomes this Mac’s.")
        /// The Mac owner's say on images, under Share clipboard with devices: on unless turned off, so a
        /// device's Include Images is the one opt-in; off, the lists say `clipboard` 1 and no image goes
        /// either way (`hostGeneration`).
        public static var macImagesTitle: String { String(localized: "Include images") }
        public static var macImagesFootnote: String { String(localized: "Images copied here go to iPhones and iPads that take them, up to 8 MB each, or 2 MB away from home (a bigger one is made smaller), and an image a device sends with Paste becomes this Mac’s.") }
        /// Under it while macOS does not allow every read (MacAccess): why what is copied here stays.
        public static func macAccessWarning(_ access: MacAccess) -> String? {
            switch access {
            case .allowed: return nil
            case .notAsked, .asks: return String(localized: "macOS asks before Sill reads the clipboard, so what you copy here stays on this Mac.")
            case .denied: return String(localized: "macOS doesn’t let Sill read the clipboard, so what you copy here stays on this Mac.")
            }
        }
        /// …what to do about it, beside `macAccessButton`.
        public static func macAccessHint(_ access: MacAccess) -> String? {
            switch access {
            case .allowed: return nil
            case .notAsked: return String(localized: "Click Allow in System Settings: macOS asks about Sill once, then Privacy & Security opens, where you set Sill to Allow under Paste from Other Apps. What a device sends with Paste still arrives.")
            case .asks, .denied: return String(localized: "Set Sill to Allow under Paste from Other Apps in Privacy & Security. What a device sends with Paste still arrives.")
            }
        }
        public static let macAccessButton = String(localized: "Allow in System Settings…")
        /// The host's line when macOS's answer changes while a device shares the clipboard (`accessLine`).
        public static func macAccessLine(_ access: MacAccess) -> String {
            switch access {
            case .allowed:
                return "Clipboard: macOS lets Sill read the clipboard again; what is copied on this Mac from now on goes to devices."
            case .notAsked, .asks:
                return "Clipboard: macOS asks before Sill reads the clipboard, so what is copied on this Mac stays here. To send it, allow Sill under Paste from Other Apps in System Settings › Privacy & Security (Sill’s Settings › General has the way there)."
            case .denied:
                return "Clipboard: macOS does not let Sill read the clipboard, so what is copied on this Mac stays here. To send it, allow Sill under Paste from Other Apps in System Settings › Privacy & Security."
            }
        }

        // The host's lines: one when a device subscribes or stops, never one per copy, never what
        // was copied.
        public static func sharesLine(device: String) -> String { "Clipboard: \(device) shares the clipboard." }
        /// The same for a subscription that takes images (`accepts` 2: the device's Include Images on).
        public static func sharesLine(device: String, images: Bool) -> String {
            images ? "Clipboard: \(device) shares the clipboard, images too." : sharesLine(device: device)
        }
        /// A subscriber's Include Images moved (a subscription that says otherwise than its last).
        public static func imagesLine(device: String, images: Bool) -> String {
            "Clipboard: \(device) takes \(images ? "images too" : "no images") now."
        }
        public static func stoppedLine(device: String) -> String { "Clipboard: \(device) stopped sharing the clipboard." }
        /// One line a minute for what was ignored (RefusalSummary's counts).
        public static func ignoredLine(rate: Int, tooLong: Int, undecodable: Int, images: Int = 0) -> String {
            var parts: [String] = []
            if rate > 0 { parts.append("\(rate) from devices sending more than \(perSecond) a second") }
            if tooLong > 0 { parts.append("\(tooLong) longer than \(cap)") }
            if undecodable > 0 { parts.append("\(undecodable) that did not decode") }
            if images > 0 { parts.append("\(images) image\(images == 1 ? "" : "s") while Include images is off") }
            return "Clipboard from devices ignored in a minute: " + (parts.isEmpty ? "none" : parts.joined(separator: ", ")) + "."
        }
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese. By this name, for
/// PrivacyPolicy.swift has a `sentenceGap` the whole package sees, and some checks compile the two together (as in SyncPlanner.swift).
private var gapBetween: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
