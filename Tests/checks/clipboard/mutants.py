"""Mutants of the clipboard's wire and rules (docs/clipboard-plan.md): each copies Sources/StreamProtocol,
changes ClipboardPolicy.swift, Clipboard.swift, StreamMessage.swift or Switcher.swift in one place, compiles
it with the check (main.swift) and expects the check to fail. usage: mutants.py WORKTREE"""
import os, shutil, subprocess, sys, tempfile
WT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
P = "ClipboardPolicy.swift"
APP = "iOSClient/StreamClient+Clipboard.swift"      # read by rules.py, never compiled here
MUTANTS = [
    # The wire.
    ("kind 32 as 33", "StreamMessage.swift", "case clipboard = 32", "case clipboard = 33"),
    ("the list's clipboard never stored", "Switcher.swift", "self.clipboard = clipboard\n", "self.clipboard = nil\n"),
    ("clipboard 1 by default", "Switcher.swift", "gestures: Int? = nil, clipboard: Int? = nil,", "gestures: Int? = nil, clipboard: Int? = 1,"),
    ("stop false by default (a subscription is no longer {})", "Clipboard.swift", "image: Data? = nil, stop: Bool? = nil, accepts: Int? = nil) {", "image: Data? = nil, stop: Bool? = false, accepts: Int? = nil) {"),
    ("a 512 KB cap", "Clipboard.swift", "public static let maxTextBytes = 256 * 1024", "public static let maxTextBytes = 512 * 1024"),
    ("generation 1 (no images)", P, "public static let generation = 2", "public static let generation = 1"),
    ("the JSON cap the device's 4 MiB", P, "public static let maxPayload = StreamMessage.maxClientPayload", "public static let maxPayload = StreamMessage.maxOtherHostPayload"),
    ("empty text sent", P, "guard !text.isEmpty, text.utf8.count <= Clipboard.maxTextBytes else { return nil }\n        let data",
     "guard text.utf8.count <= Clipboard.maxTextBytes else { return nil }\n        let data"),
    ("the cap in characters, not bytes", P, "guard !text.isEmpty, text.utf8.count <= Clipboard.maxTextBytes else { return nil }\n        let data",
     "guard !text.isEmpty, text.count <= Clipboard.maxTextBytes else { return nil }\n        let data"),
    ("the JSON's size never checked", P, "guard !data.isEmpty, data.count <= maxPayload else { return nil }", "guard !data.isEmpty else { return nil }"),
    ("the subscription says stop", P, "Wire.encode(images ? Clipboard(accepts: imageGeneration) : Clipboard())", "Wire.encode(images ? Clipboard(stop: true, accepts: imageGeneration) : Clipboard())"),
    ("stopping says nothing", P, "public static var stopping: Data { Wire.encode(Clipboard(stop: true)) }", "public static var stopping: Data { Wire.encode(Clipboard()) }"),
    # The host.
    ("its own change count not its own", P, "if let own = ownChangeCount, own == changeCount { return .skip(.own) }\n", ""),
    ("an empty pasteboard decided at once", P, "types.isEmpty && now - firstLook < settleWindow", "false && now - firstLook < settleWindow"),
    ("the settle window's end inside it", P, "types.isEmpty && now - firstLook < settleWindow", "types.isEmpty && now - firstLook <= settleWindow"),
    ("Universal Clipboard's copies sent", P, "        if types.contains(remoteClipboardType) { return .skip(.remote) }\n        if types.contains(ownType)", "        if types.contains(ownType)"),
    ("the text read before the markers", P,
     "        if types.contains(remoteClipboardType) { return .skip(.remote) }\n        if types.contains(ownType), ownMarker() == launchID { return .skip(.own) }\n        guard let text = text() else {\n",
     "        let read = text()\n        if types.contains(remoteClipboardType) { return .skip(.remote) }\n        if types.contains(ownType), ownMarker() == launchID { return .skip(.own) }\n        guard let text = read else {\n"),
    ("any launch's marker is its own", P, "if types.contains(ownType), ownMarker() == launchID { return .skip(.own) }", "if types.contains(ownType), ownMarker() != nil { return .skip(.own) }"),
    ("its marker read without its type", P, "if types.contains(ownType), ownMarker() == launchID { return .skip(.own) }", "if ownMarker() == launchID { return .skip(.own) }"),
    # macOS's paste privacy (the review's finding: the host read whatever macOS said).
    ("macOS's default (not asked yet) read as allowed", P, "case 0?: return .notAsked", "case 0?: return .allowed"),
    ("macOS's deny read as allowed", P, "case 3?: return .denied", "case 3?: return .allowed"),
    ("an answer this build does not know read as allowed", P, "        default: return .asks\n        }\n    }\n\n    /// Whether the host reads",
     "        default: return .allowed\n        }\n    }\n\n    /// Whether the host reads"),
    ("before macOS 15.4 read as asking", P, "case nil, 2?: return .allowed", "case 2?: return .allowed"),
    ("the host reads while macOS asks", P, "public static func hostLooks(_ access: MacAccess) -> Bool { access == .allowed }",
     "public static func hostLooks(_ access: MacAccess) -> Bool { access != .denied }"),
    ("what was copied while macOS asked sent once it allows", P, "return was.map(hostLooks) == false ? .takeAsSeen : .look", "return .look"),
    ("the first look takes the count again", P, "return was.map(hostLooks) == false ? .takeAsSeen : .look",
     "return was.map(hostLooks) != true ? .takeAsSeen : .look"),
    ("a line at every change of macOS's answer", P, "return was.map(Copy.macAccessLine) == line ? nil : line", "return was == now ? nil : line"),
    ("a line while macOS allows from the start", P, "        if was == nil && now == .allowed { return nil }\n", ""),
    ("Settings warns while every read is allowed", P, '            case .allowed: return nil\n            case .notAsked, .asks: return String(localized: "macOS asks before Sill reads the clipboard, so what you copy here stays on this Mac.")', '            case .allowed: return ""\n            case .notAsked, .asks: return String(localized: "macOS asks before Sill reads the clipboard, so what you copy here stays on this Mac.")'),
    ("empty Mac text called too long", P, "        guard !text.isEmpty else { return .skip(.empty) }\n", ""),
    ("a device's stop ignored", P, "        if clip.stop == true { return .stop }\n", ""),
    ("stop false read as stop", P, "if clip.stop == true { return .stop }", "if clip.stop != nil { return .stop }"),
    ("a device's empty text sets", P, "        guard let text = clip.text, !text.isEmpty else {\n            guard let image", "        guard let text = clip.text else {\n            guard let image"),
    ("a device's text over the cap taken", P, "        guard text.utf8.count <= Clipboard.maxTextBytes else { return .refuse(.tooLong) }\n", ""),
    ("undecodable read as a subscription", P, "guard let clip else { return .refuse(.undecodable) }", "guard let clip else { return .subscribe }"),
    ("a device's text back to it too", P, "subscribers.filter { $0 != sender }", "subscribers"),
    ("every kind 32 counted against the rate (the review's finding: a stop lost to it)", P,
     "guard countsAgainstRate(ask) else { return (ask, arrivals) }", "guard true else { return (ask, arrivals) }"),
    ("a stop counted against the rate", P, "case .stop, .refuse: return false", "case .stop: return true\n        case .refuse: return false"),
    ("a refusal counted against the rate", P, "case .stop, .refuse: return false", "case .stop: return false\n        case .refuse: return true"),
    ("past the rate taken anyway", P, "return (admitted.taken ? ask : .refuse(.rate), admitted.kept)", "return (ask, admitted.kept)"),
    ("a refusal by the rate forgets the second", P, "return (admitted.taken ? ask : .refuse(.rate), admitted.kept)",
     "return admitted.taken ? (ask, admitted.kept) : (.refuse(.rate), [])"),
    ("five a second", P, "guard recent.count < perSecond else { return (false, recent) }", "guard recent.count <= perSecond else { return (false, recent) }"),
    ("a two-second window", P, "let recent = arrivals.filter { now - $0 < 1 }", "let recent = arrivals.filter { now - $0 < 2 }"),
    # The device.
    ("generation 0 taken", P, "public static func hostTakes(_ hostClipboard: Int?) -> Bool { (hostClipboard ?? 0) >= 1 }",
     "public static func hostTakes(_ hostClipboard: Int?) -> Bool { hostClipboard != nil }"),
    ("the subscription kept when the Mac forgot it", P, "guard hostTakes(hostClipboard) else { return (.none, false) }", "guard hostTakes(hostClipboard) else { return (.none, subscribed) }"),
    ("never a stop", P, "        if !switchOn && subscribed { return (.stop, false) }\n", ""),
    ("a second subscription", P, "if switchOn && (!subscribed || subscribedImages != imagesOn) { return (.subscribe, true) }", "if switchOn { return (.subscribe, true) }"),
    ("written with the switch off", P, "guard switchOn, hostTakes(hostClipboard), let clip,", "guard hostTakes(hostClipboard), let clip,"),
    ("the echo written again", P, "        if let lastSent, lastSent.text == text, lastSent.changeCount == changeCount { return nil }\n", ""),
    ("the echo judged by its text alone", P, "if let lastSent, lastSent.text == text, lastSent.changeCount == changeCount { return nil }",
     "if let lastSent, lastSent.text == text { return nil }"),
    ("the chip while not connected", P, "guard connected, hostTakes(hostClipboard), switchOn else { return .skip(.notSharing) }", "guard hostTakes(hostClipboard), switchOn else { return .skip(.notSharing) }"),
    ("the chip for a Mac that shares nothing", P, "guard connected, hostTakes(hostClipboard), switchOn else { return .skip(.notSharing) }", "guard connected, switchOn else { return .skip(.notSharing) }"),
    ("the chip with the switch off", P, "guard connected, hostTakes(hostClipboard), switchOn else { return .skip(.notSharing) }", "guard connected, hostTakes(hostClipboard) else { return .skip(.notSharing) }"),
    ("the chip at the first look, for an old copy", P, "guard let handled else { return .skip(.firstLook) }", "let handled = handled ?? -1"),
    ("the chip for what was dealt with", P, "        if !ownGone, changeCount == handled { return .skip(.dealtWith) }\n", ""),
    ("the chip for an old copy once iOS counts from the start again", P, "        if !ownGone, changeCount < handled { return .skip(.restarted) }\n", ""),
    ("the chip for the Mac's own copy, back through Universal Clipboard", P, "        if types.contains(remoteClipboardType) { return .skip(.remote) }\n        if types.contains(concealedType)", "        if types.contains(concealedType)"),
    ("the chip for a secret", P, "        if types.contains(concealedType) { return .skip(.concealed) }\n", ""),
    ("the secret's type another", P, 'public static let concealedType = "org.nspasteboard.ConcealedType"', 'public static let concealedType = "org.nspasteboard.TransientType"'),
    ("the chip without text", P, "if hasStrings() { return .offer(.text) }", "_ = hasStrings(); return .offer(.text)"),
    ("the kinds looked at before the count", P, "        guard let handled else { return .skip(.firstLook) }\n        if !ownGone, changeCount == handled { return .skip(.dealtWith) }",
     "        guard let handled else { return .skip(.firstLook) }\n        _ = types()\n        if !ownGone, changeCount == handled { return .skip(.dealtWith) }"),
    ("a restarted count never compared with again", P, "case .firstLook, .restarted, .remote, .concealed: return true", "case .restarted: return false\n            case .firstLook, .remote, .concealed: return true"),
    ("the first look compared with nothing for good", P, "case .firstLook, .restarted, .remote, .concealed: return true", "case .firstLook: return false\n            case .restarted, .remote, .concealed: return true"),
    ("an image dealt with while Include Images is off", P, "case .notSharing, .dealtWith, .nothingToSend: return false", "case .nothingToSend: return true\n            case .notSharing, .dealtWith: return false"),
    ("a copy missed once the Mac's own is gone: the count below", P, "if !ownGone, changeCount < handled", "if changeCount < handled"),
    ("a copy missed once the Mac's own is gone: the same count", P, "if !ownGone, changeCount == handled", "if changeCount == handled"),
    ("the Mac's copy gone before its time", P, "        return now > until\n", "        return now > until - 60\n"),
    ("the Mac's copy never gone", P, "        return now > until\n", "        return false\n"),
    ("gone when Sill last dealt with something else", P, "guard let until else { return false }", "guard let until else { return true }"),
    ("a chip never counted as seen", P, "{ shownFor >= chipSeen }", "{ false }"),
    ("a chip seen at once", P, "{ shownFor >= chipSeen }", "{ shownFor >= 0 }"),
    ("20 s afresh at every return", P, "guard let spent, spent.changeCount == changeCount else { return 0 }\n        return spent.shownFor", "return 0"),
    ("a new copy's chip shortened by the last one's", P, "guard let spent, spent.changeCount == changeCount else { return 0 }", "guard let spent else { return 0 }"),
    ("the look's window open at its end", P, "return now >= activatedAt && now - activatedAt <= activationWindow", "return now >= activatedAt && now - activatedAt < activationWindow"),
    ("the look before the activation", P, "return now >= activatedAt && now - activatedAt <= activationWindow", "return now - activatedAt <= activationWindow"),
    ("a 30 s window", P, "public static let activationWindow = 15.0", "public static let activationWindow = 30.0"),
    ("Paste sends the last string", P, "let text = strings.first(where: { !$0.isEmpty }) else { return .nothing }", "let text = strings.last(where: { !$0.isEmpty }) else { return .nothing }"),
    ("too long said as nothing", P, "guard let data = payload(text: text) else { return .tooLong }", "guard let data = payload(text: text) else { return .nothing }"),
    ("the chip's time runs while it is hidden", P, "        onScreen && active && !voiceOver\n", "        active && !voiceOver\n"),
    ("the chip's time runs while Sill is not active", P, "        onScreen && active && !voiceOver\n", "        onScreen && !voiceOver\n"),
    ("the chip's time runs under VoiceOver", P, "        onScreen && active && !voiceOver\n", "        onScreen && active\n"),
    ("a receipt's payload the length of a ping's", P, "public static let receiptLength = 16", "public static let receiptLength = 8"),
    ("a receipt waited for without its floor", P, "max(4, 4 * Double(worstRttMs ?? 0) / 1000) + Double(bytes)", "4 * Double(worstRttMs ?? 0) / 1000 + Double(bytes)"),
    ("a receipt waited for twice the round trip", P, "max(4, 4 * Double(worstRttMs ?? 0) / 1000) + Double(bytes)", "max(4, 2 * Double(worstRttMs ?? 0) / 1000) + Double(bytes)"),
    # Paste right away (2026-10-29): ⌘V after a Paste's receipt.
    ("⌘V with the switch off", P, "        rightAway && !late && streaming && hostTakes(hostClipboard) && !tourShows\n", "        !late && streaming && hostTakes(hostClipboard) && !tourShows\n"),
    ("⌘V for a late receipt", P, "        rightAway && !late && streaming && hostTakes(hostClipboard) && !tourShows\n", "        rightAway && streaming && hostTakes(hostClipboard) && !tourShows\n"),
    ("⌘V with nothing streaming (the Mac drops it)", P, "        rightAway && !late && streaming && hostTakes(hostClipboard) && !tourShows\n", "        rightAway && !late && hostTakes(hostClipboard) && !tourShows\n"),
    ("⌘V while the Mac no longer shares its clipboard (the review: its switch went off while the text was on its way)", P, "        rightAway && !late && streaming && hostTakes(hostClipboard) && !tourShows\n",
     "        rightAway && !late && streaming && !tourShows\n"),
    ("⌘V while the tour shows (the review: the device's condition alone, unchecked)", P, "        rightAway && !late && streaming && hostTakes(hostClipboard) && !tourShows\n",
     "        rightAway && !late && streaming && hostTakes(hostClipboard)\n"),
    ("⌘V on every receipt", P, "        rightAway && !late && streaming && hostTakes(hostClipboard) && !tourShows\n", "        true\n"),
    ("the paste key C", P, "public static let pasteKey: UInt16 = 0x19", "public static let pasteKey: UInt16 = 0x06"),
    ("⌘V right behind the receipt (the race with the Mac's write)", P, "public static let pasteDelay = 0.05", "public static let pasteDelay = 0.0"),
    ("⌘V a second after the receipt", P, "public static let pasteDelay = 0.05", "public static let pasteDelay = 1.0"),
    ("Pasted said without ⌘V", P, "pasted ? (Copy.pasted(mac: mac), Copy.pasted(mac: mac))", "true ? (Copy.pasted(mac: mac), Copy.pasted(mac: mac))"),
    ("Sent said after ⌘V", P, "pasted ? (Copy.pasted(mac: mac), Copy.pasted(mac: mac))", "!pasted ? (Copy.pasted(mac: mac), Copy.pasted(mac: mac))"),
    ("the chip's subtitle with the switch on still says ⌘V", P, 'rightAway ? String(localized: "Where the cursor is.") : chipSubtitle }', 'rightAway ? chipSubtitle : chipSubtitle }'),
    ("the chip's subtitle with the switch off changed", P, 'rightAway ? String(localized: "Where the cursor is.") : chipSubtitle }', 'rightAway ? String(localized: "Where the cursor is.") : String(localized: "Where the cursor is.") }'),
    ("the chip's subtitle the pull request's longer words (cut short on a 375 pt iPhone at xLarge)", P,
     'rightAway ? String(localized: "Where the cursor is.") : chipSubtitle }', 'rightAway ? String(localized: "It goes where the cursor is.") : chipSubtitle }'),
    ("the spoken label with the switch off says paste right away", P,
     'guard rightAway else { return chipSpoken(mac: mac, device: device, images: images) }', 'guard true else { return chipSpoken(mac: mac, device: device, images: images) }'),
    ("the spoken label ignores the switch", P,
     'guard rightAway else { return chipSpoken(mac: mac, device: device, images: images) }', 'guard false else { return chipSpoken(mac: mac, device: device, images: images) }'),
    ("the hint ignores the switch", P,
     'guard rightAway else { return pasteHint(mac: mac, device: device, images: images) }', 'guard false else { return pasteHint(mac: mac, device: device, images: images) }'),
    ("the note after ⌘V without its full stop", P, 'public static func pasted(mac: String) -> String { String(localized: "Pasted on \\(mac).") }', 'public static func pasted(mac: String) -> String { String(localized: "Pasted on \\(mac)") }'),
    ("the switch's title without the Mac", P, 'public static func rightAwayTitle(mac: String) -> String { String(localized: "Paste on \\(mac) Right Away") }', 'public static func rightAwayTitle(mac: String) -> String { String(localized: "Paste Right Away") }'),
    ("the footnote ignores the switch", P, "            guard on, rightAway else { return footnote(on: on, mac: mac, device: device) }\n",
     "            guard on, rightAway, false else { return footnote(on: on, mac: mac, device: device) }\n"),
    ("the footnote with Share Clipboard off says paste right away", P, "            guard on, rightAway else { return footnote(on: on, mac: mac, device: device) }\n",
     "            guard rightAway else { return footnote(on: on, mac: mac, device: device) }\n"),
    ("a straight apostrophe in the footnote", P, "copy text here and tap Paste: it goes where \\(mac)’s cursor is.", "copy text here and tap Paste: it goes where \\(mac)'s cursor is."),
    ("the chip under the link's line", P, "landscape && !linkLineShown ? .topTrailing : .bottomTrailing", "landscape ? .topTrailing : .bottomTrailing"),
    ("the cap in thousands", P, 'public static var cap: String { String(localized: "\\(Clipboard.maxTextBytes / 1024) KB") }', 'public static var cap: String { "\\(Clipboard.maxTextBytes / 1000) KB" }'),
    ("the Mac's footnote excepts a password manager's copies again", P,
     "text sent from one with Paste becomes this Mac’s.\"", "text sent from one with Paste becomes this Mac’s. Copies a password manager marks as concealed stay on this Mac.\""),
    ("the subtitle without the key", P, 'public static var chipSubtitle: String { String(localized: "Then press ⌘V there.") }', 'public static var chipSubtitle: String { String(localized: "Then paste there.") }'),
    # Images (generation 2).
    ("I1 an image to every subscriber", P, "subscribers.filter { $0.id != sender && $0.images && bytes <= imageCap(away: $0.away) }",
     "subscribers.filter { $0.id != sender && bytes <= imageCap(away: $0.away) }"),
    ("I2 no image cap from a device", P, "            guard image.count <= Clipboard.maxImageBytes else { return .refuse(.tooLong) }\n", ""),
    ("I3 any bytes taken as an image", P, "return Clipboard.imageType(image) == nil ? .refuse(.undecodable) : .setImage(image)", "return .setImage(image)"),
    ("I4 a copy of files sent as its icon", P, "guard let image, !types.contains(fileURLType), let picture = image()", "guard let image, let picture = image()"),
    ("I5 images to a host of generation 1", P, "{ (hostClipboard ?? 0) >= imageGeneration }", "{ (hostClipboard ?? 0) >= 1 }"),
    ("I6 {} keeps taking images (Include Images turned off never heard)", P, "        return pastes ? (was ?? false) : false\n", "        return was ?? false\n"),
    ("I7 a Mac's image written with the switch off", P, "        guard switchOn, deviceOffersImages(imagesOn: imagesOn, hostClipboard: hostClipboard), let image = clip?.image,",
     "        guard deviceOffersImages(imagesOn: imagesOn, hostClipboard: hostClipboard), let image = clip?.image,"),
    ("I8 an image's payload past the cap", P, "        guard image.count <= Clipboard.maxImageBytes, Clipboard.imageType(image) != nil else { return nil }", "        guard Clipboard.imageType(image) != nil else { return nil }"),
    ("I9 a PNG within the cap re-encoded", "ClipboardImage.swift", "        if data.count <= max, Clipboard.imageType(data) != nil { return data }\n", ""),
    ("I10 a JPEG past the cap kept", "ClipboardImage.swift", "            if jpeg.count <= max { return jpeg }", "            return jpeg"),
    ("I11 every kind may be 12 MiB from a device", "StreamMessage.swift", "kind == .clipboard && clipboardImages ? maxClipboardPayload : maxClientPayload", "maxClipboardPayload"),
    ("D10 any connection's kind 32 may be 12 MiB (#300's)", "StreamMessage.swift", "kind == .clipboard && clipboardImages ? maxClipboardPayload : maxClientPayload",
     "kind == .clipboard ? maxClipboardPayload : maxClientPayload"),
    ("I12 a frame capped as kind 32", "StreamMessage.swift", "        case .frame: return maxFramePayload\n", ""),
    # #300 finished: the defects' rules, the switches, the image path, the words.
    ("D1 a Paste sets what a subscriber takes from its own accepts (#300's rule)", P, "        return pastes ? (was ?? false) : false\n", "        return false\n"),
    ("D1 a message's accepts ignored", P, "        if let accepts = clip.accepts { return accepts >= imageGeneration }\n", ""),
    ("D1 accepts 1 takes images", P, "if let accepts = clip.accepts { return accepts >= imageGeneration }", "if let accepts = clip.accepts { return accepts >= 1 }"),
    ("D1 empty text counted a Paste", P, "let pastes = (clip.text.map { !$0.isEmpty } ?? false) || clip.image != nil", "let pastes = clip.text != nil || clip.image != nil"),
    ("generation 2 while Include images is off", P, "        return images ? imageGeneration : 1\n", "        return imageGeneration\n"),
    ("Share clipboard off says 1", P, "        guard shareClipboard else { return nil }\n", "        guard shareClipboard else { return 1 }\n"),
    ("the subscription takes images with Include Images off", P, "Wire.encode(images ? Clipboard(accepts: imageGeneration) : Clipboard())", "Wire.encode(Clipboard(accepts: imageGeneration))"),
    ("a device's image over 2 MiB forwarded away", P, "$0.images && bytes <= imageCap(away: $0.away) }", "$0.images }"),
    ("the caps swapped", P, "away ? awayImageBytes : Clipboard.maxImageBytes", "away ? Clipboard.maxImageBytes : awayImageBytes"),
    ("8 MiB away", P, "public static let awayImageBytes = 2 << 20", "public static let awayImageBytes = 8 << 20"),
    ("a copied image never sent", P, "            return .sendImage(picture)\n", "            return .skip(.noText)\n"),
    ("an empty image sent", P, "let picture = image(), !picture.isEmpty else { return .skip(.noText) }", "let picture = image() else { return .skip(.noText) }"),
    ("a device's image taken with Include images off", P, "        if case .setImage = ask, !imagesOn { ask = .refuse(.images) }\n", ""),
    ("an image refused for a text too", P, "        if case .setImage = ask, !imagesOn { ask = .refuse(.images) }\n", "        if !imagesOn { ask = .refuse(.images) }\n"),
    ("D4 an image behind the picture's backlog", P, "        pendingBytes <= imageIdleBytes && keyframesInFlight == 0\n", "        keyframesInFlight == 0\n"),
    ("D4 an image ahead of a keyframe crossing", P, "        pendingBytes <= imageIdleBytes && keyframesInFlight == 0\n", "        pendingBytes <= imageIdleBytes\n"),
    ("D4 idle at 256 KiB", P, "public static let imageIdleBytes = 64 * 1024", "public static let imageIdleBytes = 256 * 1024"),
    ("D4 silence drops a device right after it connects", P, "        connectedFor >= imageSilence && silentFor > imageSilence\n", "        silentFor > imageSilence\n"),
    ("D4 silence drops at 8 s exactly", P, "        connectedFor >= imageSilence && silentFor > imageSilence\n", "        connectedFor >= imageSilence && silentFor >= imageSilence\n"),
    ("D4 a stalled image never dropped", P, "        busyFor > imageSilence + Double(bytes) / receiptFloorBytesPerSecond\n", "        false\n"),
    ("D4 a stalled image's bytes not counted", P, "        busyFor > imageSilence + Double(bytes) / receiptFloorBytesPerSecond\n", "        busyFor > imageSilence\n"),
    ("images offered with Include Images off (#300's)", P, "        imagesOn && hostTakesImages(hostClipboard)\n", "        hostTakesImages(hostClipboard)\n"),
    ("a pasted image over the away cap sent away", P, "guard image.count <= imageCap(away: away), let data = payload(image: image)", "guard let data = payload(image: image)"),
    ("D7 a Mac's image over 8 MiB written", P, "              image.count <= Clipboard.maxImageBytes, Clipboard.imageType(image) != nil else { return nil }",
     "              Clipboard.imageType(image) != nil else { return nil }"),
    ("Include Images moved without a new subscription", P, "if switchOn && (!subscribed || subscribedImages != imagesOn) { return (.subscribe, true) }",
     "if switchOn && !subscribed { return (.subscribe, true) }"),
    ("the chip for an image whatever Include Images says", P, "if deviceOffersImages(imagesOn: imagesOn, hostClipboard: hostClipboard), hasImages() { return .offer(.image) }",
     "if hasImages() { return .offer(.image) }"),
    ("D5 a receipt's wait blind to its bytes (#300's)", P, "max(4, 4 * Double(worstRttMs ?? 0) / 1000) + Double(bytes) / receiptFloorBytesPerSecond",
     "max(4, 4 * Double(worstRttMs ?? 0) / 1000)"),
    ("D5 a floor of 20 Mbit/s", P, "public static let receiptFloorBytesPerSecond = 250_000.0", "public static let receiptFloorBytesPerSecond = 2_500_000.0"),
    ("Sending… for a text", P, "public static func showsSending(bytes: Int) -> Bool { bytes > sendingNoteBytes }", "public static func showsSending(bytes: Int) -> Bool { bytes >= 0 }"),
    ("Sending… at 256 KiB exactly", P, "public static func showsSending(bytes: Int) -> Bool { bytes > sendingNoteBytes }", "public static func showsSending(bytes: Int) -> Bool { bytes >= sendingNoteBytes }"),
    ("D6 the orientation ignored (#300's)", "ClipboardImage.swift", "kCGImageSourceCreateThumbnailWithTransform: true,", "kCGImageSourceCreateThumbnailWithTransform: false,"),
    # ImageIO's JPEG encoder (macOS 27) lays transparency on white by itself, so leaving `flattened` out
    # changes nothing here: #300's black came from its own scaling context, filled with nothing. The fill's
    # colour is what this pins.
    ("D9 black under a JPEG (#300's)", "ClipboardImage.swift", "ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))",
     "ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))"),
    ("D9 a photograph tried as PNG first (#300's)", "ClipboardImage.swift", "if !isPhotograph(type), type != \"public.png\"", "if type != \"public.png\""),
    ("D9 HEIC not a photograph", "ClipboardImage.swift", '["public.jpeg", "public.heic", "public.heif"]', '["public.jpeg", "public.heif"]'),
    ("the words: no images in the chip's spoken label", P, '            images ? String(localized: "Paste on \\(mac). Sends the text or image you copied', '            false ? String(localized: "Paste on \\(mac). Sends the text or image you copied'),
    ("the words: Include Images' note with Share Clipboard off", P, "            guard on, let images else { return words }\n", "            guard let images else { return words }\n"),
    ("the words: the switch's title", P, 'public static var imagesTitle: String { String(localized: "Include Images") }', 'public static var imagesTitle: String { String(localized: "Images") }'),
    ("the words: the note on says it off", P, 'on ? String(localized: "Images you copy on \\(mac) come', 'false ? String(localized: "Images you copy on \\(mac) come'),
    ("the words: no away cap in the note", P, "made smaller to fit 8 MB (2 MB away from home) and", "made smaller to fit 8 MB and"),
    ("the words: too big away says 8 MB", P, 'away ? String(localized: "Too big to send: \\(mac) takes images up to 2 MB away from home.")', 'false ? String(localized: "Too big to send: \\(mac) takes images up to 2 MB away from home.")'),
    ("the words: an unreadable image called too big (#300's D11)", P, 'public static var imageUnreadable: String { String(localized: "Couldn’t send the image you copied: it couldn’t be read.") }', 'public static var imageUnreadable: String { String(localized: "Too big to send.") }'),
    ("the words: Sending without its ellipsis", P, 'public static func sending(mac: String) -> String { String(localized: "Sending to \\(mac)…") }', 'public static func sending(mac: String) -> String { String(localized: "Sending to \\(mac).") }'),
    ("the words: the Mac's switch named as the device's", P, 'public static var macImagesTitle: String { String(localized: "Include images") }', 'public static var macImagesTitle: String { String(localized: "Include Images") }'),
    ("the words: the Mac's images footnote without the away cap", P, "up to 8 MB each, or 2 MB away from home (a bigger one", "up to 8 MB each (a bigger one"),
    ("the words: a device's text alone still arrives (#300's D11)", P, "Paste from Other Apps in Privacy & Security. What a device sends with Paste still arrives.",
     "Paste from Other Apps in Privacy & Security. Text a device sends with Paste still arrives."),
    ("the words: the subscription's line never says images", P, 'images ? "Clipboard: \\(device) shares the clipboard, images too." : sharesLine(device: device)',
     'sharesLine(device: device)'),
    ("the words: images' moves unsaid", P, '"Clipboard: \\(device) takes \\(images ? "images too" : "no images") now."', '"Clipboard: \\(device) takes images too now."'),
    # The device's own copy while Sill's window is not in front.
    ("the person's own copy replaced", P, "return changeCount != left && changeCount != wrote && !remote()", "return false"),
    ("the Mac's next copy never written", P, "return changeCount != left && changeCount != wrote && !remote()", "return changeCount != left && !remote()"),
    ("no copy of the Mac's written away from the front", P, "return changeCount != left && changeCount != wrote && !remote()", "return changeCount != wrote && !remote()"),
    ("Universal Clipboard's taken for the person's", P, "return changeCount != left && changeCount != wrote && !remote()", "return changeCount != left && changeCount != wrote"),
    ("a clipboard emptied by iOS kept", P, "guard let left, !empty else { return false }", "guard let left else { return false }"),
    ("a count that began again is no copy", P, "return changeCount != left && changeCount != wrote && !remote()", "return changeCount > left && changeCount != wrote && !remote()"),
    ("every write taken", P, "Bool { after != before }", "Bool { true }"),
    ("asked in front too", APP, "left: sceneInFront ? nil : clipboardAtLeaving", "left: clipboardAtLeaving"),
    ("a refused write noted as the Mac's", APP, "            return\n        }\n        Self.keepClipboardHandled(", "        }\n        Self.keepClipboardHandled("),
    ("another window's leaving counts", APP, "        guard displayView.window?.windowScene === scene else { return }\n", ""),
    ("the window's leaving never heard", APP, "            self?.clipboardLeavesFront(note.object as? UIScene)\n", ""),
    ("the words: images refused uncounted", P, '        if images > 0 { parts.append(', '        if false { parts.append('),
]
caught = 0
for name, file, old, new in MUTANTS:
    if file == APP:
        text = open(os.path.join(WT, APP), encoding="utf-8").read()
        if text.count(old) != 1:
            print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)"); continue
        with tempfile.TemporaryDirectory() as t:
            os.makedirs(os.path.join(t, "iOSClient"))
            open(os.path.join(t, APP), "w", encoding="utf-8").write(text.replace(old, new, 1))
            r = subprocess.run([sys.executable, os.path.join(HERE, "rules.py"), t], capture_output=True, text=True, timeout=60)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        caught += r.returncode != 0
        print(f"{name}: " + (f"caught ({failed[0][:100] if failed else r.returncode})" if r.returncode else "NOT CAUGHT"))
        continue
    with tempfile.TemporaryDirectory() as t:
        src = os.path.join(t, "StreamProtocol"); shutil.copytree(os.path.join(WT, "Sources/StreamProtocol"), src)
        path = os.path.join(src, file); text = open(path).read()
        if text.count(old) != 1:
            print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)"); continue
        open(path, "w").write(text.replace(old, new, 1))
        files = [os.path.join(src, f) for f in sorted(os.listdir(src)) if f.endswith(".swift")]
        exe = os.path.join(t, "check")
        c = subprocess.run(["swiftc", "-O", *files, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile\n{c.stderr[:400]}"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=300)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:100] if failed else f'exit status {r.returncode}'})")
        else:
            print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
