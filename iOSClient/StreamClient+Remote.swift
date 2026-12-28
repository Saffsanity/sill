import Foundation
import Network
import CryptoKit
import UIKit
import StreamProtocol

// Remote access on the device (docs/remote-access-plan.md §7): pairing, saved Macs, remote dials,
// the session gate (a remote session is connected at its first window list), kinds 18, 20 and 22,
// the reconnect order after a loss, and sill://pair links. Main thread unless a function says
// otherwise; the stored state lives in StreamClient.swift.

/// Pairing as the Add a Mac card and the overlay show it.
enum PairingPhase: Equatable {
    case idle
    /// "Pairing with Mac mini…", "Pairing with 100.101.102.103…".
    case working(String)
    /// Shown inline, under the field it belongs to.
    case failed(PairingProblem)
    /// The Mac is saved ("Paired with Mac mini."); a session follows, except from the overlay.
    case paired(String)
}

/// Why a pairing did not happen, in the words of §7.8.
enum PairingProblem: Equatable {
    enum Field { case address, code, card }

    case address
    case zone
    case codeLength
    case codeTypo
    case wrongCode(triesLeft: Int)
    case notPairing(String)
    case stopped(String)
    case expired
    case proofFailed(String)
    case nothingAnswered(String)
    case notSill(String)
    case localNetwork(String)
    case notALink
    case noKey(String)
    /// At home (docs/home-pairing-plan.md §7.7, DiscoveryPolicy.homeRefusal): the Mac stopped its
    /// window after five wrong codes; the code expired; the code no longer works (the Mac's Cancel,
    /// or another device used it); the Mac could not prove it knows the code; the row did not
    /// answer the proof.
    case homeStopped(String)
    case homeExpired(String)
    case homeClosed(String)
    case homeProofFailed(String)
    case homeNoAnswer(String)
    /// Pair This iPad… over a stream at home, where there is no row to tap: the Mac could not prove
    /// it knows the code; nothing answered the pairing connection.
    case proofFailedOverStream(String)
    case noAnswerOverStream(String)
    /// The Mac refused for a reason this build does not know, and said why in its own words
    /// (PairResult.unknownReasonMessage): shown as they are.
    case macSaid(String)

    var field: Field {
        switch self {
        case .address, .zone, .nothingAnswered, .notSill, .localNetwork: return .address
        case .codeLength, .codeTypo, .wrongCode, .expired, .stopped, .homeStopped, .homeExpired, .homeClosed: return .code
        case .notPairing, .proofFailed, .notALink, .noKey, .homeProofFailed, .homeNoAnswer, .proofFailedOverStream, .noAnswerOverStream,
             .macSaid:
            return .card
        }
    }

    var text: String {
        switch self {
        case .address: return String(localized: "That doesn’t look like an address. Try 100.101.102.103 or mac.example.net.")
        case .zone: return String(localized: "Remove the part after %: it only works on this network.")
        case .codeLength: return String(localized: "A code has 12 digits.")
        case .codeTypo: return String(localized: "That code has a typo. Check it against your Mac.")
        case .wrongCode(let left):
            // A no-break space keeps the count with its word when the line wraps ("4 / tries left").
            return left == 1 ? String(localized: "That code didn’t work. Check the code on your Mac. 1\u{00A0}try left.")
                             : String(localized: "That code didn’t work. Check the code on your Mac. \(left)\u{00A0}tries left.")
        case .notPairing(let mac): return String(localized: "\(mac) isn’t pairing right now. On your Mac, choose Pair iPhone or iPad… first.")
        case .stopped(let mac):
            return String(localized: "\(mac) stopped pairing after too many wrong codes. Choose Pair iPhone or iPad… on your Mac for a new code.")
        case .expired: return String(localized: "This code expired. Choose Pair iPhone or iPad… on your Mac for a new one.")
        case .proofFailed(let host):
            return String(localized: "Pairing didn’t finish: the Mac at \(host) couldn’t show it knows the code. Pair from the same network as your Mac, or scan the code instead.")
        case .nothingAnswered(let host): return String(localized: "Nothing answered at \(host). Check the address, and that Sill is open on your Mac.")
        case .notSill(let host): return String(localized: "Something answered at \(host), but it isn’t Sill, or its Sill is too old to pair.")
        case .localNetwork(let host): return String(localized: "To reach \(host), allow Local Network for Sill in Settings.")
        case .notALink: return String(localized: "That’s not a Sill code.")
        case .noKey(let reason): return String(localized: "This \(StreamClient.deviceWord) couldn’t make its key (\(reason)).")
        case .homeStopped(let mac): return DiscoveryPolicy.HomeCopy.stopped(mac: mac)
        case .homeExpired(let mac): return DiscoveryPolicy.HomeCopy.expired(mac: mac)
        case .homeClosed(let mac): return DiscoveryPolicy.HomeCopy.closed(mac: mac)
        case .homeProofFailed(let mac): return DiscoveryPolicy.HomeCopy.proofFailed(mac: mac)
        case .homeNoAnswer(let mac): return DiscoveryPolicy.HomeCopy.noAnswer(mac: mac)
        case .proofFailedOverStream(let mac): return DiscoveryPolicy.HomeCopy.proofFailedOverStream(mac: mac)
        case .noAnswerOverStream(let mac): return DiscoveryPolicy.HomeCopy.noAnswerOverStream(mac: mac)
        case .macSaid(let words): return words
        }
    }
}

/// Why an address typed onto a saved Mac's record was not added (AddressCard shows it under the
/// field, in §7.8's words; StreamClient.addTypedAddress says which).
enum AddressProblem: Equatable {
    case address
    case zone
    /// Link-local, zone-scoped or (in Release) loopback: never saved.
    case notKeepable
    /// The record already dials that destination.
    case alreadyDialed(String)
    /// The record already has `SavedMacs.typedCap` typed addresses.
    case full(String)
    /// No record with that Mac ID (Forgotten while the card was up).
    case missing(String)

    var text: String {
        switch self {
        case .address: return String(localized: "That doesn’t look like an address. Try 100.101.102.103 or mac.example.net.")
        case .zone: return String(localized: "Remove the part after %: it only works on this network.")
        case .notKeepable: return String(localized: "That address only works on the network it came from. Try one your VPN or the internet reaches.")
        case .alreadyDialed(let mac): return String(localized: "\(mac) already tries that address.")
        case .full(let mac): return String(localized: "\(mac) already has \(SavedMacs.typedCap) addresses you typed.")
        case .missing(let mac): return String(localized: "\(mac) was forgotten. Pair with it again to add an address.")
        }
    }
}

extension StreamClient {
    /// "iPhone" or "iPad", for copy about this device.
    static var deviceWord: String { UIDevice.current.userInterfaceIdiom == .phone ? "iPhone" : "iPad" }

    /// DEBUG builds keep 127.0.0.1 for the simulator's tests against a host on this Mac.
    static var keepsLoopback: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    // MARK: Saved Macs

    func savedMac(_ macID: String) -> SavedMac? { savedMacs.first { $0.macID == macID } }

    /// The symbol for the Mac a row or tile of the connect screen stands for (MacIcon): its saved Mac's kind, and no
    /// particular Mac's for one this device has not paired with, which has not said.
    func macSymbol(_ mac: FoundMac) -> String {
        MacIcon.symbol(ConnectionList.tileMac(macID: mac.macID, savedByName: mac.savedByName).flatMap { savedMac($0) }?.kind)
    }

    /// The symbol for the Mac this session is with: as it says itself, else as its saved record has it.
    var sessionMacSymbol: String {
        MacIcon.symbol(MacKind.clean(macInfo?.kind) ?? session?.macID.flatMap { savedMac($0) }?.kind)
    }

    /// The Mac said which adapter this device reached it at (the window list's `wakeOnLANAddress`): kept on its record with
    /// the address and port of this connection, for Wake Mac. Only from the paired Mac itself, its key checked.
    func learnWakeAddress(_ value: String, from connection: NWConnection) {
        guard let session, let id = session.macID, let hardware = WakeOnLAN.hardwareAddress(value),
              let index = savedMacs.firstIndex(where: { $0.macID == id }) else { return }
        switch session.route {
        case .network:
            guard case .saved(let pin) = session.home, pin == savedMacs[index].fingerprintData else { return }
        case .remote(.address):
            break // The remote dial is already pinned to this saved Mac.
        default:
            return
        }
        var settings = savedMacs[index].wakeOnLAN ?? SavedWakeOnLAN()
        let endpoint = connection.currentPath?.remoteEndpoint ?? connection.endpoint
        let numericEndpoint = WakeOnLAN.peerIP(endpoint) != nil ? endpoint : connection.endpoint
        var port: UInt16?
        if case .hostPort(_, let observedPort) = numericEndpoint { port = observedPort.rawValue }
        settings.learn(hardware, host: WakeOnLAN.peerIP(numericEndpoint), port: port)
        guard settings != savedMacs[index].wakeOnLAN else { return }
        savedMacs[index].wakeOnLAN = settings
        persistSavedMacs()
    }

    /// The address a person typed for Wake Mac, in place of the learned one; nil for both goes back to the learned one.
    func setWakeAddress(_ hardware: String?, host: String?, for macID: String) {
        guard (hardware == nil) == (host == nil) else { return }
        guard let index = savedMacs.firstIndex(where: { $0.macID == macID }) else { return }
        var settings = savedMacs[index].wakeOnLAN ?? SavedWakeOnLAN()
        settings.manualMAC = hardware
        settings.manualHost = host
        savedMacs[index].wakeOnLAN = settings == SavedWakeOnLAN() ? nil : settings
        persistSavedMacs()
    }

    /// Wake Mac on a saved Mac: the packet, then for up to 20 s a look at whether the Mac answers on this network with the key
    /// this device paired with. It says so under the list and opens nothing: the person taps the Mac to connect.
    func wakeMac(_ macID: String) {
        wakeConfirmation?.cancel()
        guard let mac = savedMac(macID), mac.revoked != true, mac.newKey != true,
              let settings = mac.wakeOnLAN else { return }
        guard let target = settings.target else {
            status = String(localized: "Enter the MAC address and local IP of the same adapter, or use automatic detection.")
            return
        }
        guard let pin = mac.fingerprintData, let identity = DeviceIdentity.existing() else {
            status = String(localized: "Pair this \(Self.deviceWord) with the Mac again to check whether it wakes.")
            return
        }
        let name = displayName(macID)
        let device = Self.deviceWord
        let pending = String(localized: "Waiting for \(name) to respond…")
        status = pending
        wakeConfirmation = Task { @MainActor [weak self] in
            let error = await Task.detached(priority: .userInitiated) { () -> String? in
                do {
                    try WakeOnLAN.send(hardware: target.hardware, host: target.host)
                    return nil
                } catch WakeOnLAN.Failure.notOnLink {
                    return String(localized: "Check that this \(device) and \(name) are on the same local network.")
                } catch {
                    return String(localized: "Sill couldn’t send the wake packet. Check Local Network access and try again.")
                }
            }.value
            guard let self, !Task.isCancelled, status == pending, !connected else { return }
            if let error { status = error; return }

            let clock = ContinuousClock()
            let deadline = clock.now + .seconds(20)
            while clock.now < deadline {
                var endpoints: [NWEndpoint] = []
                if let rawPort = settings.learnedPort, let port = NWEndpoint.Port(rawValue: rawPort) {
                    endpoints.append(.hostPort(host: NWEndpoint.Host(target.host), port: port))
                }
                endpoints += macs.filter { $0.route == .network && $0.macID == macID }.compactMap(\.endpoint)
                for endpoint in endpoints {
                    guard !Task.isCancelled, status == pending, !connected else { return }
                    guard clock.now < deadline else { break }
                    let answered = await self.confirmWake(at: endpoint, pin: pin, identity: identity)
                    guard !Task.isCancelled, status == pending, !connected else { return }
                    if answered {
                        status = String(localized: "\(name) is reachable. Tap to connect.")
                        return
                    }
                }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, status == pending, !connected else { return }
            }
            status = String(localized: "\(name) didn’t respond to the wake request.")
        }
    }

    /// Whether the Mac with the pinned key answers at `endpoint`, over Wi-Fi or Ethernet: a TLS handshake, closed at once.
    private func confirmWake(at endpoint: NWEndpoint, pin: Data, identity: RemoteIdentity) async -> Bool {
        await withCheckedContinuation { continuation in
            let dialer = HomeDialer(targets: [.init(endpoint: endpoint, label: "Wake-on-LAN check")],
                                   pin: pin, identity: identity, queue: queue, wakeProbe: true)
            // Keep the dialer alive until one of its callbacks runs.
            dialer.onWinner = { winner in
                let path = winner.connection.currentPath
                let local = path?.usesInterfaceType(.wifi) == true || path?.usesInterfaceType(.wiredEthernet) == true
                winner.connection.cancel()
                dialer.onWinner = nil
                dialer.onFailed = nil
                continuation.resume(returning: local && winner.fingerprint == pin)
            }
            dialer.onFailed = { _ in
                dialer.onWinner = nil
                dialer.onFailed = nil
                continuation.resume(returning: false)
            }
            dialer.start()
        }
    }

    /// An address typed onto a saved Mac's record (Add an Address… on its row): appended to its
    /// typed addresses without a code or a pairing, and dialed after the Mac's own list
    /// (RemoteDialPolicy.order reads `allAddresses`). Every dial stays pinned to the record's key,
    /// so a wrong address or another machine there only fails to connect. Nil: added (the DEBUG
    /// console says so); else why it was not.
    func addTypedAddress(_ text: String, for macID: String) -> AddressProblem? {
        let parsed: ParsedAddress
        switch AddressParser.parse(text) {
        case .success(let a): parsed = a
        case .failure(.zone): return .zone
        case .failure: return .address
        }
        let name = savedMac(macID) == nil ? String(localized: "This Mac") : displayName(macID)     // as its row and the card name it
        switch SavedMacs.addingTyped(RemoteDialPolicy.address(for: parsed), to: macID, in: savedMacs,
                                     allowLoopback: Self.keepsLoopback, now: Date().timeIntervalSince1970) {
        case .added(let list):
            savedMacs = list
            // The layout harness's mock: in memory only. The record it holds is made up, and writing
            // it would replace this device's own saved Macs (and prune their pictures and groups).
            #if DEBUG
            if !mockDiscovery { persistSavedMacs() }
            #else
            persistSavedMacs()
            #endif
            #if DEBUG
            print("remote: typed address added to \(name) (\(macID)): \(parsed.text)")
            #endif
            return nil
        case .alreadyDialed: return .alreadyDialed(name)
        case .full: return .full(name)
        case .notKeepable: return .notKeepable
        case .missing: return .missing(name)
        }
    }

    /// A typed address taken back out (Remove, on the Add an Address card), so a typo costs nothing
    /// but the tap: SavedMacs.removingTyped drops it by destination, and a list left empty goes, so
    /// the record reads as one that never had a typed address. The harness's mock keeps it in
    /// memory, as with `addTypedAddress`.
    func removeTypedAddress(_ address: MacAddress, for macID: String) {
        let list = SavedMacs.removingTyped(address, from: macID, in: savedMacs)
        guard list != savedMacs else { return }
        savedMacs = list
        #if DEBUG
        if !mockDiscovery { persistSavedMacs() }
        #else
        persistSavedMacs()
        #endif
        #if DEBUG
        print("remote: typed address removed from \(savedMac(macID)?.name ?? macID) (\(macID)): \(address.host)\(address.port.map { ":\($0)" } ?? "")")
        #endif
    }

    /// "Mac mini", or "Mac mini (2)" for the second of that name; this device's own name for it (Rename…) in its
    /// place when it has one (MacTitles.titles).
    func displayName(_ macID: String) -> String {
        MacTitles.titles(savedMacs.map { ($0.macID, $0.name, $0.pairedAt) }, nicknames: macNicknames)[macID]
            ?? savedMac(macID)?.name ?? "Mac"
    }

    /// The saved Mac's own name as it gives it (kind 20, then kind 18), never a nickname: the Rename… alert's.
    func ownName(_ macID: String) -> String { savedMac(macID)?.name ?? "Mac" }

    /// Rename… saved (an empty name: the Mac's own name again). Only this device's: never sent.
    func setNickname(_ name: String?, for macID: String) {
        storeNicknames(MacTitles.setting(name, for: macID, in: macNicknames))
    }

    private func storeNicknames(_ next: [String: String]) {
        guard next != macNicknames else { return }
        macNicknames = next
        if !macNicknamesSeeded { SavedLists.nicknames.store(next, from: self) }
        retitleSession()
        publishIconMenu()
    }

    /// Writes the list, except in a DEBUG run seeded with `-Sill.savedMacs` (for that run alone), and
    /// shows it.
    func persistSavedMacs() {
        storeSavedMacs()
        recomputeMacs()
        updateDiscovery()
    }

    /// This window opens (`init`): its copies of the lists every window of Sill shares (SavedLists), as stored, but for those
    /// a launch argument seeded for this run; and from here on what another window stores, as it stores it.
    func joinSavedLists() {
        if !savedMacsSeeded { savedMacs = SavedLists.macs.join(self) { [weak self] in self?.takeSavedMacs($0) } }
        if !macGroupsSeeded { macGroups = SavedLists.groups.join(self) { [weak self] in self?.macGroups = $0 } }
        if !macNicknamesSeeded {
            macNicknames = SavedLists.nicknames.join(self) { [weak self] in
                self?.macNicknames = $0
                self?.retitleSession()
            }
        }
        favoriteApps = SavedLists.favorites.join(self) { [weak self] in self?.favoriteApps = $0 }
        directWirelessMacs = SavedLists.directWireless.join(self) { [weak self] in self?.directWirelessMacs = $0 }
    }

    /// Another window stored the saved Macs (paired, forgot, learned something of one): this window's copy from here on, its
    /// rows a moment later, since the other window may be in the middle of its own. A Mac forgotten there is not waited for
    /// or dialed again here, and its picture goes.
    private func takeSavedMacs(_ list: [SavedMac]) {
        let had = Set(savedMacs.map(\.macID)), kept = Set(list.map(\.macID))
        savedMacs = list
        for macID in had.subtracting(kept) { macPreviews.removeValue(forKey: macID) }
        if let id = reconnect?.macID, had.contains(id), !kept.contains(id) {
            reconnect = nil
            if !connected, connection == nil { status = Self.lookingOnNetwork }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.browsing else { return }
            self.recomputeMacs()
            self.updateDiscovery()
        }
    }

    /// Writes the list only (`recomputeMacs` itself writes what it learns of a Mac's door), and every other window has it.
    func storeSavedMacs() {
        if !savedMacsSeeded { SavedLists.macs.store(savedMacs, from: self) }
        pruneSavedPreviews()
        guard !savedMacsSeeded else { return }
        let kept = Set(savedMacs.map(\.macID))
        for macID in macGroups.keys where !kept.contains(macID) { setGroup(nil, for: macID) }
        storeNicknames(MacTitles.pruned(macNicknames, saved: kept))
        UnlockPasswordStore.keepOnly(savedMacs: kept)       // a Mac no longer saved keeps no password
        publishQuickOpenShelf()
        publishIconMenu()
    }

    /// Forget: the record only. The Mac lists this device until it is removed there, and the
    /// status line says so.
    func forget(_ macID: String) {
        let name = savedMac(macID) != nil ? displayName(macID) : (macs.first { $0.macID == macID }?.name ?? String(localized: "the Mac"))
        if reconnect?.macID == macID { reconnect = nil }
        savedMacs.removeAll { $0.macID == macID }
        savedSightings.since[macID] = nil
        savedSightings.leftAt[macID] = nil
        setGroup(nil, for: macID)
        setNickname(nil, for: macID)
        storeFavorites(FavoriteApps.moving(from: macID, to: nil, in: favoriteApps))
        removePreview(for: macID)
        UnlockPasswordStore.remove(macID: macID)            // its password for the lock screen goes too
        persistSavedMacs()
        status = String(localized: "Forgot \(name). It still lists this \(Self.deviceWord) until you remove it in Sill’s Settings on the Mac.")
    }

    // MARK: Connection groups and preview pictures (ConnectionList)

    func setGroup(_ group: String?, for macID: String) {
        storeGroups(ConnectionList.settingGroup(group, for: macID, in: macGroups))
    }

    /// A record retired for a newer one of the same Mac (SavedMacs.superseding, a re-pairing that
    /// replaced a record whose Mac has a new key) gives its group to that one; before the list is
    /// stored, which drops the groups of records no longer saved.
    func carryGroup(from old: String, to new: String) {
        storeGroups(ConnectionList.carryingGroup(from: old, to: new, in: macGroups))
        storeNicknames(MacTitles.carrying(from: old, to: new, in: macNicknames))
        storeFavorites(FavoriteApps.moving(from: old, to: new, in: favoriteApps))
    }

    private func storeGroups(_ next: [String: String]) {
        guard next != macGroups else { return }
        macGroups = next
        if !macGroupsSeeded { SavedLists.groups.store(next, from: self) }
    }

    /// The connect screen's arrangement (`Sill.connectionStyle`, which ConnectScreen's switch and a saved
    /// Mac's menu set; tiles while nothing is stored, ConnectionList.defaultStyle): pictures are taken
    /// only with tiles (ConnectionList.takesPreview), and shown only with tiles (`syncPreviews`).
    var connectionStyle: ConnectionList.Style {
        ConnectionList.storedStyle(UserDefaults.standard.string(forKey: ConnectionList.styleKey))
    }

    /// Caches: never in a backup, and iOS may empty it, which costs a tile its picture until the next
    /// session ends.
    private static var previewsDirectory: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("SillPreviews", isDirectory: true)
    }

    /// At launch, and whenever the connect screen's style may have changed (its switch, a saved Mac's
    /// menu, another Sill window: ConnectScreen): with tiles each saved Mac's kept picture shows, read
    /// from its file; with the list none shows and every file stays, so switching back to tiles shows them
    /// at once (ConnectionList.previewPlan). The files of Macs no longer saved go either way. Nothing when
    /// `style` is the one the shown pictures already follow, so a connect screen that comes back keeps
    /// pictures that landed meanwhile (and the harness's mock keeps its own).
    func syncPreviews(to style: ConnectionList.Style) {
        guard style != previewStyle else { return }
        previewStyle = style
        let dir = Self.previewsDirectory
        let files = dir.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        let plan = ConnectionList.previewPlan(style: style, files: files, savedMacIDs: Set(savedMacs.map(\.macID)))
        if !savedMacsSeeded, let dir {
            for stale in plan.delete { try? FileManager.default.removeItem(at: dir.appendingPathComponent(stale)) }
        }
        var shown: [String: UIImage] = [:]
        if let dir {
            for macID in plan.show {
                guard let name = ConnectionList.previewFileName(for: macID),
                      let data = try? Data(contentsOf: dir.appendingPathComponent(name)),
                      let image = UIImage(data: data) else { continue }
                shown[macID] = image
            }
        }
        if !(shown.isEmpty && macPreviews.isEmpty) { macPreviews = shown }
        #if DEBUG
        print("tiles: \(style): \(shown.count) picture\(shown.count == 1 ? "" : "s") shown, \(files.filter { $0.hasSuffix(".jpg") }.count - plan.delete.count) kept"
              + (plan.delete.isEmpty ? "" : ", \(plan.delete.count) of Macs no longer saved deleted"))
        #endif
    }

    /// A session's end with tiles on, once its last keyframe is decoded (`tearDown`, `takePreview`): the
    /// tile shows it at once (`macPreviews`, published, so a connect screen already showing picks it
    /// up) and its JPEG is written. The file has complete protection: unreadable while the device is
    /// locked. Sill reads it only at launch and when tiles come back, and writes it only for a session
    /// that ended in a window in front, a second at most later, so all happen while the device is unlocked.
    func savePreview(_ image: UIImage, for macID: String) {
        guard let name = ConnectionList.previewFileName(for: macID) else { return }
        macPreviews[macID] = image
        guard !savedMacsSeeded, let dir = Self.previewsDirectory,
              let data = image.jpegData(compressionQuality: 0.72) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.complete])
        let file = dir.appendingPathComponent(name)
        try? data.write(to: file, options: [.atomic, .completeFileProtection])
        #if DEBUG
        let protection = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.protectionKey] as? FileProtectionType
        print("tiles: kept the picture of \(macID), \(data.count / 1024) KB, protection \(protection?.rawValue ?? "not reported")")
        #endif
    }

    func removePreview(for macID: String) {
        macPreviews.removeValue(forKey: macID)
        guard let dir = Self.previewsDirectory, let name = ConnectionList.previewFileName(for: macID) else { return }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
    }

    func pruneSavedPreviews() {
        let kept = Set(savedMacs.map(\.macID))
        if macPreviews.keys.contains(where: { !kept.contains($0) }) { macPreviews = macPreviews.filter { kept.contains($0.key) } }
        guard !savedMacsSeeded, let dir = Self.previewsDirectory,
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for stale in ConnectionList.stalePreviewFiles(in: files, keepingMacIDs: kept) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(stale))
        }
    }

    /// The card's Cancel while a pairing dial runs: it stops, nothing is saved. The home card's too:
    /// the ask, or the proof at the home door, stops, and the card folds (`homeAsk`).
    func cancelPairing() {
        pairingAttempt += 1          // a "busy" retry still waiting stays cancelled
        pairingDial?.cancel()
        pairingDial = nil
        cancelHomeAsk()
        // Only a change publishes: Cancel's shortcut runs inside a view update, where a needless
        // publish draws SwiftUI's "Publishing changes from within view updates" warning.
        if pairing != .idle { pairing = .idle }
    }

    /// At launch: saved Macs without this device's key (a restore from a backup: the key is
    /// ThisDeviceOnly) are useless, and cleared, but only when the Keychain says the key is not
    /// there (DeviceIdentity.knownMissing). DEBUG: `-SillForgetMacs 1` clears them and the key;
    /// `-SillForgetHomeTLS 1` clears what this device learned of their home doors (`homeTLS`), so it
    /// dials an older Sill.app plainly again (docs/home-pairing-plan.md §3.4); `-SillPairURL`,
    /// `-SillPairCode` with `-SillPairAddress`, and `-SillDialSaved 1` start a pairing or a remote
    /// dial as Add a Mac… and a Remote row would, without the link's confirmation: `-SillPairURL`
    /// pairs at the link's own addresses only, where a confirmed link tries the home rows first
    /// (`confirmPendingLink`); `-SillDialSaved remotely` dials the first saved Mac as Connect
    /// Remotely does (a session that never moves home).
    func startRemote() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "SillForgetMacs") {
            savedMacs = []
            DeviceIdentity.forget()
            persistSavedMacs()
            print("remote: saved Macs and the device key forgotten")
        }
        if UserDefaults.standard.bool(forKey: "SillSpoilQuantumKey") { DeviceQuantumIdentity.spoil() }
        if UserDefaults.standard.bool(forKey: "SillForgetHomeTLS") {
            savedMacs = SavedMacs.forgettingHomeTLS(savedMacs)
            persistSavedMacs()
            print("home: homeTLS forgotten on every saved Mac")
        }
        #endif
        if !savedMacs.isEmpty, DeviceIdentity.knownMissing() {
            savedMacs = []
            persistSavedMacs()
        }
        publishQuickOpenShelf()     // for a device that paired before there was one
        publishIconMenu()
        #if DEBUG
        let d = UserDefaults.standard
        if let url = d.string(forKey: "SillPairURL") {
            if case .success(let link) = PairLink.parse(url) { pair(link: link, overlay: false) } else { pairing = .failed(.notALink) }
        } else if let code = d.string(forKey: "SillPairCode"), let address = d.string(forKey: "SillPairAddress") {
            pairTyped(code: code, address: address, overlay: false)
        } else if d.string(forKey: "SillDialSaved") == "remotely", let first = savedMacs.first {
            // As Connect Remotely dials it: a session that never moves home (S5).
            dialSaved(first.macID, why: .connectRemotely)
        } else if d.bool(forKey: "SillDialSaved"), let first = savedMacs.first {
            dialSaved(first.macID, why: .launchArgument)
        }
        #endif
    }

    // MARK: This device's path

    /// Watches the device's path, to tell "the Mac blinked" from "this device left home" after a
    /// loss (DiscoveryPolicy.remoteDialDue).
    func startPathMonitor() {
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            LastCloseKeeper.shared.network(path)
            let signature = Self.signature(of: path)
            DispatchQueue.main.async {
                guard let self, signature != self.pathSignature else { return }
                self.pathSignature = signature
                if self.reconnect != nil { self.reconnectIfListed() }
            }
        }
        monitor.start(queue: queue)
        pathMonitor = monitor
    }

    static func signature(of path: NWPath) -> String {
        let interfaces = path.availableInterfaces.map { "\($0.name):\($0.type)" }.sorted().joined(separator: ",")
        return "\(path.status)|\(interfaces)|\(path.isExpensive)"
    }

    /// This device's IPv4 networks (address and prefix), for the dial order's "a subnet this device
    /// shares".
    static func localIPv4Networks() -> [(address: [UInt8], prefix: Int)] {
        var out: [(address: [UInt8], prefix: Int)] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = entry.pointee
            guard let addr = i.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET), let mask = i.ifa_netmask,
                  i.ifa_flags & UInt32(IFF_UP) != 0, i.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            let a = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            let m = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            let bytes = withUnsafeBytes(of: a) { Array($0) }
            out.append((bytes, UInt32(bigEndian: m).nonzeroBitCount))
        }
        return out
    }

    // MARK: Remote dials

    /// Dials a saved Mac at its saved addresses (§7.5). A tap on its Remote row, Connect Remotely
    /// on its network row, the session after a pairing, the automatic reconnect, `-SillDialSaved`.
    func dialSaved(_ macID: String, why: DialReason) {
        guard let mac = savedMac(macID), let pin = mac.fingerprintData else { return }
        let name = displayName(macID)
        guard let identity = DeviceIdentity.existing() else {
            status = String(localized: "This \(Self.deviceWord) has no key for \(name). Pair it again.")
            return
        }
        cancelRemoteDial()
        dialNote = nil
        if let old = connection, !connected {      // a home connection still coming up
            connection = nil
            old.cancel()
        }
        hostName = name
        status = why == .automatic ? String(localized: "Reconnecting to \(name) remotely…") : String(localized: "Connecting to \(name) remotely…")
        LastCloseKeeper.shared.dials(true)
        // The Mac's own list first, then the addresses typed on this device, then the VPN addresses
        // an earlier list of its had (its VPN was off while this device connected at home:
        // SavedMac.rememberedAddresses). Only the Mac's list speaks for the Mac: a handshake with
        // another key at a typed or remembered address proves nothing, and counts for nothing.
        let candidates = RemoteDialPolicy.order(mac.addresses, typed: mac.typedAddresses ?? [],
                                                remembered: SavedMacs.remembered(mac, now: Date().timeIntervalSince1970),
                                                remotePort: mac.remotePort, lastWorked: mac.lastWorked,
                                                localIPv4: Self.localIPv4Networks())
        #if DEBUG
        print("remote: dialing \(name) (\(macID)) \(why): \(candidates.map { "\($0.key)\($0.remembered ? " (remembered)" : $0.typed ? " (typed)" : "")" })")
        #endif
        // A Mac set up again (a new key) that this device paired again: at an address that names
        // one machine, its newer record's key may answer for this one, and a handshake completed
        // with it retires this record (RemoteDialPolicy.successors, SavedMacs.superseding).
        var successors: [String: [Data]] = [:]
        for c in candidates {
            let keys = RemoteDialPolicy.successors(of: mac, at: c, in: savedMacs, allowLoopback: Self.keepsLoopback)
                .compactMap(\.fingerprintData)
            if !keys.isEmpty { successors[c.key] = keys }
        }
        let connector = RemoteConnector(candidates: candidates, mode: .session(pin: pin), identity: identity, queue: queue,
                                        successors: successors)
        remoteDial = connector
        connector.onWinner = { [weak self, weak connector] winner in
            DispatchQueue.main.async {
                guard let self, let connector, self.remoteDial === connector else { winner.connection.cancel(); return }
                self.remoteDial = nil
                var macID = macID
                if winner.fingerprint != pin,
                   let newer = self.savedMacs.first(where: { $0.fingerprintData == winner.fingerprint && $0.macID != macID }),
                   RemoteDialPolicy.successors(of: mac, at: winner.candidate, in: self.savedMacs,
                                               allowLoopback: Self.keepsLoopback).contains(where: { $0.macID == newer.macID }) {
                    #if DEBUG
                    print("remote: \(winner.candidate.key) answered with the key of \(newer.macID), saved after \(macID): \(macID) superseded")
                    #endif
                    self.savedMacs = SavedMacs.superseding(old: macID, by: newer.macID, proof: winner.candidate.key, in: self.savedMacs)
                    if self.savedMac(macID) == nil { self.carryGroup(from: macID, to: newer.macID) }
                    self.persistSavedMacs()
                    if self.reconnect?.macID == macID { self.reconnect?.macID = newer.macID }
                    macID = newer.macID
                    self.hostName = self.displayName(macID)
                    self.status = why == .automatic ? String(localized: "Reconnecting to \(self.hostName) remotely…") : String(localized: "Connecting to \(self.hostName) remotely…")
                } else if winner.fingerprint != pin {
                    winner.connection.cancel()           // cannot happen: the verify block took no other key
                    self.remoteDialFailed(macID: macID, why: why, failure: .wrongMac, candidate: winner.candidate, report: winner.report)
                    return
                }
                self.remoteWinner(winner, macID: macID, why: why)
            }
        }
        connector.onFailed = { [weak self, weak connector] failed in
            DispatchQueue.main.async {
                guard let self, let connector, self.remoteDial === connector else { return }
                self.remoteDial = nil
                self.remoteDialFailed(macID: macID, why: why, failure: failed.failure, candidate: failed.candidate, report: failed.report)
            }
        }
        connector.start()
    }

    #if DEBUG
    /// `-SillRemoteRoute vpn|internet`: a remote session to a test host on loopback counts as one
    /// through Tailscale or over the internet, so the simulator can check the 60 fps request and
    /// the slow-link callout (S8).
    static var testRoute: RemoteRoute? {
        switch UserDefaults.standard.string(forKey: "SillRemoteRoute") {
        case "vpn": return .vpn("Tailscale")
        case "internet": return .internet
        default: return nil
        }
    }
    #else
    static var testRoute: RemoteRoute? { nil }
    #endif

    func cancelRemoteDial() {
        remoteDial?.cancel()
        remoteDial = nil
    }

    /// The first attempt to reach `.ready`: the session connection, not yet `connected`: with TLS
    /// 1.3 the device is ready before the Mac has judged its key, so its first window list decides.
    private func remoteWinner(_ w: RemoteConnector.Winner, macID: String, why: DialReason) {
        // Through a tunnel: the address's VPN service name when it has one ("Tailscale"), else "your
        // VPN" (a LAN address reached through a VPN into the home network, an unnamed tunnel).
        let c0 = w.candidate
        let service = c0.kind == MacAddress.vpn && !c0.via.isEmpty && !c0.via.hasPrefix("VPN (") ? c0.via : nil
        let route: RemoteRoute = Self.testRoute ?? (w.usedTunnel ? .vpn(service) : (c0.kind == MacAddress.internet ? .internet : .address))
        #if DEBUG
        print("remote: \(w.candidate.key) is ready (\(route.phrase)); waiting for the window list")
        #endif
        let c = w.connection
        adopt(c, session: Session(route: .remote(route), macID: macID, bonjourName: nil, candidate: w.candidate, why: why), key: w.fingerprint)
        let deadline = DispatchWorkItem { [weak self] in
            guard let self, self.connection === c, !self.connected else { return }
            self.connectionLost(c, end: .noWindowList)
            c.cancel()
        }
        firstListDeadline = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + RemoteDialPolicy.firstListDeadline, execute: deadline)
        session?.dial = w.report      // which way it went: for Settings, and for the words should it still fail (#525)
    }

    /// A remote session's first window list: now it is connected (the Mac admitted this device).
    func remoteSessionReady() {
        guard let s = session, case .remote(let r) = s.route, !connected else { return }
        firstListDeadline?.cancel()
        firstListDeadline = nil
        afterPairingWatch?.cancel()
        afterPairingWatch = nil
        // The automatic reconnect's remote dial goes on with the last session's tour decision.
        sessionConnected(reconnected: s.why == .automatic)
        reconnect = nil
        cancelHomeAsk(idleStatus: false)      // as at home (markConnected): no ask is left for the connect screen
        connected = true
        remoteRoute = r
        askedNearby = false
        sessionClock.began(at: Date())
        status = String(localized: "Connected to \(hostName)")
        if case .paired = pairing { pairing = .idle }
        resetLiveness()
        if let id = s.macID, let i = savedMacs.firstIndex(where: { $0.macID == id }) {
            savedMacs[i].lastWorked = s.candidate?.key ?? savedMacs[i].lastWorked
            savedMacs[i].lastConnectedAt = Date()
            savedMacs[i].lastRoute = r.saved
            persistSavedMacs()
        }
        #if DEBUG
        print("remote: connected to \(hostName) \(r.phrase)")
        #endif
        updateDiscovery()
    }

    /// Every attempt failed, or the winner failed before its window list. An automatic dial tries
    /// again (2, 4, 8, then every 10 s) unless the Mac answered for good; anything else says why.
    /// `report`: every address the dial tried and the way each went, for the line under those words (`noteDial`, #525).
    func remoteDialFailed(macID: String, why: DialReason, failure: RemoteDialPolicy.Failure, candidate: RemoteDialPolicy.Candidate?,
                          report: DialReport) {
        LastCloseKeeper.shared.dials(false)
        let name = displayName(macID)
        // Every address the dial had, the remembered ones too: a VPN off on the Mac while this device
        // connected at home is still named ("…or Tailscale may be off on the Mac").
        let vpn = savedMac(macID).flatMap { RemoteCopy.vpnName($0.allAddresses + SavedMacs.remembered($0, now: Date().timeIntervalSince1970)) }
        // The Mac's own list and the typed addresses: with no way in from the internet but IPv6, the words say what to do (#511).
        let onlyIPv6 = savedMac(macID).map { RemoteCopy.onlyIPv6($0.allAddresses) } ?? false
        let words = RemoteCopy.dialFailure(failure, mac: name, candidate: candidate, vpnName: vpn, device: Self.deviceWord, onlyIPv6: onlyIPv6)
        #if DEBUG
        print("remote: dial of \(name) failed: \(failure)\(candidate.map { " (\($0.key)\($0.remembered ? ", remembered" : ""))" } ?? ""): “\(words)”")
        #endif
        switch why {
        case .automatic:
            guard var r = reconnect, r.macID == macID else { return }
            switch failure {
            case .revoked, .wrongMac, .remoteOff:
                r.remoteAllowed = false          // the Mac answered for good; its rows still count
                status = words
            case .noAddress:
                r.remoteAllowed = false          // nothing to dial; the line says it waits for the Mac's row
            default:
                r.remoteFailures += 1
                r.nextRemoteAt = ProcessInfo.processInfo.systemUptime + DiscoveryPolicy.remoteRetryDelay(afterFailures: r.remoteFailures)
                r.lastDial = Reconnect.Dial(failure: failure, candidate: candidate, report: report)
                status = String(localized: "Reconnecting to \(name) remotely…")
            }
            reconnect = r
            reconnectIfListed()
        case .afterPairing:
            afterPairingWatch?.cancel()
            afterPairingWatch = nil
            pairing = .idle
            status = failure == .remoteOff ? words : String(localized: "\(name) is saved. Tap it to connect.")
        case .tap, .connectRemotely, .launchArgument:
            status = words
            noteDial(failure: failure, candidate: candidate, report: report)
        }
        discoveryChanged()
    }

    /// The line under the status line that is there now: which way the dial behind it went, with its whole report for
    /// Copy (DialReport, issue #525). None where the way says nothing. Main thread.
    private func noteDial(failure: RemoteDialPolicy.Failure, candidate: RemoteDialPolicy.Candidate?, report: DialReport) {
        guard let line = report.line(failure: failure, candidate: candidate, device: Self.deviceWord) else { return }
        dialNote = DialNote(status: status, line: line,
                            copied: report.copied(result: DialReport.result(failure), about: Self.aboutThisApp, at: Date()))
        #if DEBUG
        print("remote: “\(line)”")
        #endif
    }

    /// This session's own report, for the Settings panel's "Connected through ‹VPN›."; nil at home. Main thread.
    func copiedDial(_ route: RemoteRoute) -> String? {
        session?.dial.map { $0.copied(result: DialReport.result(connected: route.phrase), about: Self.aboutThisApp, at: Date()) }
    }

    /// This app and device as DialReport names them: never the device's name.
    static var aboutThisApp: DialReport.About {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?", build = info?["CFBundleVersion"] as? String ?? "?"
        return DialReport.About(device: deviceWord, version: "\(version) (\(build))", model: ClientStatsReporter.deviceName,
                                system: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
    }

    /// The connection ended (StreamClient.connectionLost). The Mac's own words first: a notice
    /// (GoodbyePolicy: a reason this build does not know) ends any session, a remote dial's winner
    /// before its window list included, with those words and a reconnect only when the Mac asks for
    /// one. Otherwise a remote dial whose winner never delivered its window list failed as a dial;
    /// a session that ran goes back to the connect screen with the words its end deserves, and a
    /// reconnect: the network row, the Direct row, then (a saved Mac) its saved addresses (§7.4).
    func sessionEnded(error: NWError?, end: RemoteDialPolicy.End?) {
        let s = session
        let watched = active
        let goodbye = self.goodbye
        LastCloseKeeper.shared.ended(goodbye.map { "the Mac said \($0.reason)" } ?? end.map { "\($0)" } ?? error.map { "\($0)" })
        let ready = firstListDeadline != nil     // set at `.ready` over TLS, gone with the first window list
        firstListDeadline?.cancel()
        firstListDeadline = nil
        let saved = s?.macID.flatMap { savedMac($0) }
        let name = saved.map { displayName($0.macID) } ?? hostName
        if let goodbye, GoodbyePolicy.isNotice(goodbye) {
            endWithNotice(goodbye, session: s, saved: saved, name: name)
            return
        }
        if let s, s.route.isRemote, !connected, let id = s.macID {
            let how: RemoteDialPolicy.End = end ?? goodbye.map { .goodbye($0.reason) } ?? error.map { e in
                if case .tls(let st) = e { return .tlsAfterReady(st) }
                return RemoteConnector.end(of: e)
            } ?? .posix(ECONNRESET)
            let failure = s.candidate.flatMap { RemoteDialPolicy.classify(how, candidate: $0, usedTunnel: nil) } ?? .noAnswer
            tearDown(status: status, restartSearch: false)
            remoteDialFailed(macID: id, why: s.why ?? .tap, failure: failure, candidate: s.candidate,
                             report: (s.dial ?? DialReport()).endingConnected(how))
            return
        }
        // At home over TLS: removed, pairing now required, or another key as the saved Mac
        // (StreamClient+Home). Every other end goes on below.
        if homeSessionEnded(s, error: error, goodbye: goodbye?.reason) { return }
        // Perhaps removed all the same, the Mac's refusal lost in a reset: asked beside the reconnect below.
        askWhyReset(s, error: error, goodbye: goodbye?.reason, ready: ready)
        // The automatic reconnect's own dial of a row ended before it connected, without a goodbye
        // (it waited 5 s, failed, or brought no window list): one dial of the listing that did not
        // connect, not a session's end. The reconnect keeps what it was (its loss, its remote dials'
        // timing, its count of dials and its line) and looks again when DiscoveryPolicy.redialRow
        // says (issue #69). Before, it began afresh: "‹Mac› disconnected…", a new loss, and a dial at
        // once, every 5 s for good to a row whose dial only waits.
        if !connected, goodbye == nil, reconnect != nil, let s, !s.route.isRemote {
            #if DEBUG
            print("reconnect: the dial of \(hostName) did not connect (\(error.map { "\($0)" } ?? end.map { "\($0)" } ?? "closed"))")
            #endif
            tearDown(status: status, restartSearch: false)
            reconnectIfListed()
            return
        }
        let outcome = GoodbyePolicy.outcome(goodbye, mac: name, device: Self.deviceWord, saved: saved != nil)
        if goodbye?.reason == Goodbye.removed, let mac = saved,
           DiscoveryPolicy.removalRevokes(remote: s?.route.isRemote == true, trust: s?.home, savedKey: mac.fingerprintData),
           let next = SavedMacs.revoking(mac.macID, in: savedMacs) {
            // One trust list on the Mac: removed away is removed at home too. The row reads Not
            // paired, and a tap asks (docs/home-pairing-plan.md §7.6). Only a remote session's
            // goodbye gets here with a key (a TLS one at home ends in homeSessionEnded), and a
            // plain session's revokes nothing: it has no key, so anyone could have sent it.
            savedMacs = next
            persistSavedMacs()
        }
        tearDown(status: outcome.text)
        reconnect = outcome.reconnect ? lostReconnect(session: s, saved: saved, name: name, remoteAllowed: outcome.remoteAllowed,
                                                      afterQuit: goodbye?.reason == Goodbye.quit) : nil
        watchedAtLoss = outcome.reconnect && watched != .none ? watched : nil
        updateDiscovery()
        if outcome.reconnect {
            scheduleReconnectRetry()
            reconnectIfListed()
        }
    }

    /// Picture in Picture ended with Sill in the background (PictureInPicturePolicy.endsSession, #379), the
    /// time iOS gave the session in the background ran out (StreamClient's `backgroundGrace`), or this window
    /// has been out of sight for WindowSessionPolicy.hiddenGrace while Sill ran on (StreamClient+Window, #359): the
    /// session ends now, its connection closed from this side, so the Mac stops capturing for this device at
    /// once and reads nothing as a slow link. The connect screen says what a loss says, and the automatic
    /// reconnect is held until this window is back (`reconnectAtReturn`), then starts as for a loss seen then: as
    /// after a stay in the background that iOS suspended, whose loss is only seen on the return. Started now,
    /// a remote dial could connect in the background (its dials do not wait for the foreground, as a row's
    /// do), and its 120 s could run out while the device is locked. From StreamClient's
    /// `endSessionIfAway`. Main thread.
    func endSessionInBackground() {
        guard connected, let c = connection else { return }
        let s = session
        let saved = s?.macID.flatMap { savedMac($0) }
        let name = saved.map { displayName($0.macID) } ?? hostName
        let outcome = GoodbyePolicy.outcome(nil, mac: name, device: Self.deviceWord, saved: saved != nil)
        let watched = active
        #if DEBUG
        print("background: the session ends out of sight; its reconnect waits until this window is seen again")
        #endif
        LastCloseKeeper.shared.ended("its time in the background was over")
        connection = nil        // its close, which its state handler reports, is a stale callback from here
        c.cancel()
        cancelRemoteDial()
        tearDown(status: outcome.text)
        reconnect = nil
        reconnectAtReturn = lostReconnect(session: s, saved: saved, name: name, remoteAllowed: outcome.remoteAllowed)
        watchedAtLoss = watched != .none ? watched : nil
        updateDiscovery()
    }

    /// A session ended by a notice (GoodbyePolicy): the Mac's words as the status line, spoken like
    /// every ended session's line (ConnectScreen), and no reconnect unless the Mac asked for one:
    /// nothing dials that Mac again until the person taps its row. A remote session refused before
    /// its first window list never left the connect screen, so its Remote rows stay (the search is
    /// not restarted), and an after-pairing dial's watch ends with its card going idle; the remote
    /// dial's failure rules, which would say "isn’t accepting remote connections" and redial, are
    /// not asked.
    private func endWithNotice(_ goodbye: Goodbye, session s: Session?, saved: SavedMac?, name: String) {
        let outcome = GoodbyePolicy.outcome(goodbye, mac: name, device: Self.deviceWord, saved: saved != nil)
        tearDown(status: outcome.text, restartSearch: connected)
        notice = Notice(storeLink: outcome.storeLink)
        if s?.why == .afterPairing {
            afterPairingWatch?.cancel()
            afterPairingWatch = nil
            pairing = .idle
        }
        reconnect = outcome.reconnect ? lostReconnect(session: s, saved: saved, name: name, remoteAllowed: outcome.remoteAllowed) : nil
        #if DEBUG
        print("session: the Mac said goodbye (\(goodbye.reason.isEmpty ? "unreadable" : goodbye.reason)): “\(outcome.text)”; \(outcome.reconnect ? "reconnecting" : "not reconnecting")")
        #endif
        discoveryChanged()
        if outcome.reconnect { scheduleReconnectRetry() }
    }

    /// The automatic reconnect after a session with this Mac ended on its own (§7.4). `afterQuit`:
    /// the session ended with goodbye `quit`, so the Mac's row that is going is left alone for
    /// DiscoveryPolicy.quitWait (`reconnectIfListed`); never for a notice. An open door's session
    /// leaves the key it saw, which the reconnect's dials pin (DiscoveryPolicy.reconnectKey); one that
    /// saw none (a tap's dial that ended before its handshake) the key the last session under its
    /// name saw (`openKeys`, the review of #255).
    private func lostReconnect(session s: Session?, saved: SavedMac?, name: String, remoteAllowed: Bool,
                               afterQuit: Bool = false) -> Reconnect {
        let bonjour = s?.bonjourName ?? saved?.bonjourName
        let earlier = bonjour.flatMap { openKeys[$0] }
        let openKey = DiscoveryPolicy.reconnectKey(lost: s?.home, earlier: earlier)
        #if DEBUG
        if openKey != nil, DiscoveryPolicy.reconnectKey(lost: s?.home) == nil {
            print("reconnect: the dial of \(name) saw no key; the reconnect pins the key the last session under its name saw")
        }
        #endif
        return Reconnect(macID: saved?.macID, bonjourName: bonjour, name: name,
                         lostAt: ProcessInfo.processInfo.systemUptime, pathAtLoss: pathSignature,
                         remoteAllowed: remoteAllowed,
                         rememberedDirect: bonjour.map { directWirelessMacs.contains($0) } ?? false,
                         afterQuit: afterQuit, openKey: openKey)
    }

    /// The automatic reconnect's look, at every browser change, path change and due time
    /// (§7.4): the Mac's network row at once (over its cable first when it says "Wired": `dial`);
    /// its Direct row only once that has stayed Direct for `directWait` and the network last listed
    /// the Mac `networkGrace` ago or more (DiscoveryPolicy.reconnectRow: its row blinks off while its
    /// listener is replaced, and a Mac back at home can show on awdl0 first); then, for a saved
    /// Mac, a remote dial when DiscoveryPolicy.remoteDialDue says so, again after 2, 4, 8, then
    /// every 10 s, and none 120 s after the loss. A row that appears while an automatic remote dial
    /// has no window list yet takes over from it; an established remote session is never moved.
    /// Unsaved Macs keep the old rule, by exact Bonjour name: two Macs can share a computer name
    /// ("MacBook Pro" and "MacBook Pro (2)"), and stripping the suffix would rejoin the wrong one.
    /// Never while a move is under way (`moveUnderWay`): a session at home whose connection went is
    /// carried on by one (StreamClient.rescue) and stays connected until it takes over, or until it
    /// fails and the session's end brings the reconnect here. After goodbye `quit`, a row listed
    /// since before the loss is the registration that is going (it outlives the goodbye by about a
    /// second): it is left alone for DiscoveryPolicy.quitWait, and the words "‹Mac› quit Sill…"
    /// stay meanwhile; the row listed again (Sill is back), or still listed after that, is taken as
    /// above.
    @discardableResult
    func reconnectIfListed() -> Bool {
        reconnectCheck?.cancel()
        reconnectCheck = nil
        guard !connected, !moveUnderWay, var r = reconnect else { return false }
        // A window nobody can see dials nothing by itself (WindowSessionPolicy.dials, #359), unless its picture is in
        // Picture in Picture; seen again, it looks at once (StreamClient+Window's `windowSeen`).
        guard WindowSessionPolicy.dials(windowPlace, pictureInPicture: pictureInPictureState.active) else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        let dialingAutomatically = remoteDial != nil || session?.why == .automatic
        guard connection == nil || dialingAutomatically else { return false }
        func matches(_ m: FoundMac) -> Bool {
            // A row whose key was another's when the reconnect took it by name: never again (§7.6).
            if pinRefusedRows.contains(m.id) { return false }
            // By its tag; else by name, never a row whose tag names another Mac (DiscoveryPolicy.rowMac).
            return DiscoveryPolicy.reconnectMatches(savedID: r.macID, bonjourName: r.bonjourName, rowMacID: m.macID,
                                                    rowName: m.name, rowCarriesTag: m.carriesTag)
        }
        let network = macs.first { $0.route == .network && matches($0) }
        let direct = macs.first { $0.route == .direct && matches($0) }
        // The network's sightings are by the name it lists: the Direct row's, else the name last
        // used with the Mac.
        let listedName = direct?.name ?? r.bonjourName
        let choice = DiscoveryPolicy.reconnectRow(network: network, networkSince: network.flatMap { sightings.since[$0.name] },
                                                  direct: direct, directSince: direct.flatMap { directSince[$0.name] },
                                                  networkLeftAt: listedName.flatMap { sightings.leftAt[$0] },
                                                  quitAt: r.afterQuit ? r.lostAt : nil, now: now)
        if let mac = choice.take, mac.endpoint != nil {
            // The row's door decides whether the reconnect dials it at all (DiscoveryPolicy.homeDial,
            // never an ask): a Mac that removed this device, or an unsaved one that requires
            // pairing, waits for a tap, and one whose Sill is too old for this build is not dialed.
            // An unsaved one on an open door is dialed pinned to the key its lost session saw
            // (DiscoveryPolicy.reconnectTrust): another key ends the reconnect (homeSessionEnded); a
            // plain door after that session is not dialed (a DEBUG build's), and the reconnect looks on.
            let id = mac.macID ?? r.macID
            let decision = homeDecision(mac, macID: id, tap: false)
            if DiscoveryPolicy.reconnectTrust(decision, savedPin: id.flatMap { savedMac($0)?.fingerprintData }, seen: r.openKey) != nil {
                // When (issue #69): the first dial of a listing at once, then 5, 10, 20 and every 30 s
                // while its dials do not connect (a Mac a sleep proxy answers for, one stopped), 12 at
                // most, in the foreground only (DiscoveryPolicy.redialRow). A listing seen afresh
                // starts again: the Mac's record renewed is the best sign it is back.
                let listing = mac.direct ? directSince[mac.name] : sightings.since[mac.name]
                if r.rowListing != listing {
                    r.rowListing = listing
                    r.rowDials = 0
                    r.lastRowDialAt = nil
                }
                let line = DiscoveryPolicy.reconnectLine(mac: r.name, failed: r.rowDials, direct: mac.direct)
                let due = DiscoveryPolicy.redialRow(failed: r.rowDials, lastDialAt: r.lastRowDialAt, foreground: appInForeground, now: now)
                guard due.dial else {
                    // Listed, and not dialled now: the line for the dials so far ("…may be asleep…",
                    // "Stopped trying…"), and the next look. No remote dial while a row lists the Mac.
                    reconnect = r
                    if status != line { status = line }
                    #if DEBUG
                    let note = "\(r.rowDials) \(due.recheckAt ?? -1) \(appInForeground)"
                    if lastRedialNote != note {
                        lastRedialNote = note
                        let next = due.recheckAt.map { String(format: "the next in %.1f s", $0 - now) }
                            ?? (appInForeground ? "no more of this listing" : "the next once back in the foreground")
                        print("reconnect: \(mac.name) is listed; \(r.rowDials) dial\(r.rowDials == 1 ? "" : "s") of it did not connect; \(next)")
                    }
                    #endif
                    if let at = due.recheckAt {
                        let work = DispatchWorkItem { [weak self] in self?.reconnectIfListed() }
                        reconnectCheck = work
                        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
                    }
                    return false
                }
                if dialingAutomatically, let c = connection { connection = nil; c.cancel(); tearDown(status: status, restartSearch: false) }
                cancelRemoteDial()
                r.rowDials += 1
                r.lastRowDialAt = now
                reconnect = r        // kept until the row's connection is ready (a TLS one's: its first window list)
                #if DEBUG
                lastRedialNote = nil
                let pinnedToSeen = decision == .anyKey && r.openKey != nil
                print("reconnect: dialing \(mac.name) (dial \(r.rowDials) of this listing)"
                      + (pinnedToSeen ? ", pinned to the key its last session saw" : ""))
                #endif
                // False only when a TLS dial finds no key and none can be made: the status says why.
                guard dial(mac, macID: id, tap: false, seen: r.openKey) else { return false }
                status = line
                return true
            }
            if decision == .updateSill { status = DiscoveryPolicy.updateSillStatus(mac: mac.name) }
            #if DEBUG
            // A plain door under the name after a session that saw a key over TLS: never dialed by the
            // reconnect (DiscoveryPolicy.reconnectTrust, the review of #255), which looks on; a tap dials it.
            if decision == .plain, r.openKey != nil, lastRedialNote != "plain \(mac.name)" {
                lastRedialNote = "plain \(mac.name)"
                print("reconnect: \(mac.name) is a plain door now, and its last session saw a key over TLS: not dialed (a tap dials it)")
            }
            #endif
            // A row that waits for a tap (an unsaved Mac that now asks devices to pair, a saved one
            // that removed this device): the reconnect never asks, so it ends here, with the words
            // a goodbye would have brought, rather than "…reconnects when it's back" for ever.
            let savedRow = id.flatMap { savedMac($0) }
            if let end = DiscoveryPolicy.reconnectEnd(decision, saved: savedRow != nil, newKey: savedRow?.newKey == true) {
                reconnect = nil
                if dialingAutomatically, let c = connection { connection = nil; c.cancel(); tearDown(status: status, restartSearch: false) }
                cancelRemoteDial()
                switch end {
                case .removed: status = DiscoveryPolicy.HomeCopy.removed(mac: r.name, device: Self.deviceWord)
                case .newKey: status = DiscoveryPolicy.HomeCopy.newKey(mac: r.name, device: Self.deviceWord)
                case .pairingRequired: status = DiscoveryPolicy.HomeCopy.pairingRequired(mac: r.name, device: Self.deviceWord)
                }
                #if DEBUG
                print("reconnect: \(mac.name) waits for a tap (\(end)); the reconnect ends")
                #endif
                return false
            }
        }
        var wake = choice.recheckAt
        // Only a Mac this device has an address of: one paired at home with its Remote Access off waits for its row.
        if let id = r.macID, r.remoteAllowed, let mac = savedMac(id), !dialingAutomatically,
           SavedMacs.hasAddress(mac, now: Date().timeIntervalSince1970) {
            if now >= r.lostAt + DiscoveryPolicy.redialWindow {
                r.remoteAllowed = false
                reconnect = r
                status = String(localized: "Stopped trying to reach \(r.name). Tap it to try again.")
                if let last = r.lastDial { noteDial(failure: last.failure, candidate: last.candidate, report: last.report) }
            } else {
                let due = DiscoveryPolicy.remoteDialDue(listed: network != nil || direct != nil, lostAt: r.lostAt,
                                                        networkLeftAt: savedSightings.leftAt[id], rememberedDirect: r.rememberedDirect,
                                                        pathChangedSinceLoss: pathSignature != r.pathAtLoss, now: now)
                if due.dial, now >= r.nextRemoteAt {
                    dialSaved(id, why: .automatic)
                    return true
                }
                let next = due.dial ? r.nextRemoteAt : due.recheckAt
                wake = [wake, next, r.lostAt + DiscoveryPolicy.redialWindow].compactMap { $0 }.min()
            }
        }
        if let at = wake {
            let work = DispatchWorkItem { [weak self] in self?.reconnectIfListed() }
            reconnectCheck = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, at - now), execute: work)
        }
        return false
    }

    /// A tap on a saved Mac's network row menu: Connect Remotely, a remote dial at home, to test
    /// the VPN path.
    func connectRemotely(_ macID: String) {
        endQuickOpen()
        reconnect = nil
        dialSaved(macID, why: .connectRemotely)
    }

    // MARK: Kind 18

    /// Who this connection's Mac is. Signed by the key this connection showed in its handshake
    /// (`connectionKey`, DiscoveryPolicy.macInfoNamesSession) and matching a saved pin, it
    /// refreshes that Mac (name, port, addresses, only when newer) and names the session's Mac;
    /// otherwise (unsigned, signed by another key, or on a plain connection, which has none) it is
    /// shown in the panel's Away from home group and never saved: a Mac's kind 18 replayed on
    /// another Mac's connection names nothing, renames nothing, and makes nothing "Paired".
    /// `bonjourName`: the name this connection was made to, nil for an address and through the remote door.
    func receiveMacInfo(_ signed: SignedMacInfo, bonjourName: String?, connectionKey: Data?) {
        if macInfoAt == nil { macInfoAt = Date() }
        guard let (info, fingerprint) = signed.verified(),
              DiscoveryPolicy.macInfoNamesSession(signer: fingerprint, connectionKey: connectionKey) else {
            macInfo = signed.unverifiedInfo()
            macInfoVerified = nil
            macInfoSaved = false
            return
        }
        macInfo = info
        macInfoVerified = (info, fingerprint)
        guard let i = savedMacs.firstIndex(where: { $0.macID == info.macID && $0.fingerprintData == fingerprint }) else {
            macInfoSaved = false
            return
        }
        macInfoSaved = true
        let named = session?.macID == nil       // a session no row had named: this Mac is the one in use from now on
        session?.macID = info.macID
        // A remote session's newest verified kind 18: the move home's must be at least as new as it
        // was when the move started (DiscoveryPolicy.HomeMoveInfo). The first one lets the move home
        // start (a Mac the network lists already moves 2 s after).
        if session?.route.isRemote == true {
            let first = homeInfo.latest == nil
            homeInfo.remote(info.issuedAt)
            if first { moveHomeIfListed() }
        }
        // A list that lacks a VPN address the last one had keeps it remembered (SavedMacs.remembering).
        var mac = SavedMacs.refreshed(savedMacs[i], info: info, fingerprint: fingerprint, allowLoopback: Self.keepsLoopback,
                                      now: Date().timeIntervalSince1970) ?? savedMacs[i]
        // The Bonjour name of a network or Direct connection to it: how a host without the tag is
        // still recognised.
        if let bonjourName { mac.bonjourName = bonjourName }
        if named { mac.lastConnectedAt = Date() }
        #if DEBUG
        if mac.rememberedAddresses != savedMacs[i].rememberedAddresses {
            let now = Date().timeIntervalSince1970
            let kept = (mac.rememberedAddresses ?? []).map { "\($0.address.host) (\($0.address.via), last listed \(Int(now - $0.listedAt)) s ago)" }
            print("remote: \(displayName(mac.macID)) lists \(mac.addresses.map(\.host)); VPN addresses remembered: \(kept.isEmpty ? "none" : kept.joined(separator: ", "))")
        }
        #endif
        if mac != savedMacs[i] {
            savedMacs[i] = mac
            persistSavedMacs()
        }
    }

    // MARK: Pairing

    /// "Pair This iPad…": asks the Mac this device is connected to at home to show its code. Over a
    /// session at home that speaks TLS, by the ask on a pairing connection of its own, whose answer
    /// the overlay then says (StreamClient+Home's `askOverStream`); over a plain one, kind 21, for
    /// which a plain door always opens a window. `mac`: what the overlay calls the Mac.
    func requestPairingCode(mac: String? = nil) {
        if let t = sessionPairingTarget {
            askOverStream(t, mac: mac ?? (macName.isEmpty ? hostName : macName))
            return
        }
        send(.pairingWanted, payload: Data())
    }

    /// The overlay's typed path: the address of this connection's Mac, from its kind 18, preferring
    /// a LAN address in a subnet this device shares (it is at home), with the Mac's remote port.
    func overlayAddress() -> String? {
        guard let info = macInfo, !info.addresses.isEmpty else { return nil }
        let order = RemoteDialPolicy.order(info.addresses, remotePort: info.remotePort, lastWorked: nil,
                                           localIPv4: Self.localIPv4Networks())
        let local = Self.localIPv4Networks()
        let shared = order.first { c in
            RemoteDialPolicy.IPv4.parse(c.host).map { a in local.contains { RemoteDialPolicy.IPv4.sameNetwork(a, $0.address, prefix: $0.prefix) } } ?? false
        }
        guard let pick = shared ?? order.first else { return nil }
        return ParsedAddress(host: pick.host, port: pick.port, kind: pick.isIPv6 ? .ipv6 : (pick.isName ? .name : .ipv4)).text
    }

    /// A sill://pair link from outside the app: shown for confirmation, never acted on by itself (a
    /// poster or a message could otherwise add a look-alike "Mac" that collects keystrokes).
    func handleOpenURL(_ url: URL) {
        // A file another app opened in Sill (its share sheet's Sill, Open In): to the Mac, once the person
        // says so (StreamClient+Files).
        if url.isFileURL { fileShared(url); return }
        guard url.scheme?.lowercased() == "sill" else { return }
        if QuickOpen.isLink(url) { quickOpen(link: url); return }
        switch PairLink.parse(url.absoluteString) {
        case .success(let link):
            pendingLink = link
            #if DEBUG
            print("remote: a link to pair with \(link.name) is waiting for the confirmation")
            #endif
        case .failure:
            pairing = .failed(.notALink)
        }
    }

    /// Confirmed: to the row the ask reached when it names that key, else the home rows pinned to
    /// its key, then its addresses, as before (StreamClient+Home's `pairLinkAtHome`).
    func confirmPendingLink() {
        guard let link = pendingLink else { return }
        pendingLink = nil
        pairLinkAtHome(link, overlay: connected, scanned: false)
    }

    func cancelPendingLink() { pendingLink = nil }

    /// The typed path: the address and the code as typed, checked here first (a typo never uses up
    /// one of the Mac's five tries, and nothing is sent).
    func pairTyped(code codeText: String, address addressText: String, overlay: Bool) {
        let address: ParsedAddress
        switch AddressParser.parse(addressText) {
        case .success(let a): address = a
        case .failure(.pairingLink):
            if case .success(let link) = PairLink.parse(addressText) { pair(link: link, overlay: overlay) } else { pairing = .failed(.notALink) }
            return
        case .failure(.zone): pairing = .failed(.zone); return
        case .failure: pairing = .failed(.address); return
        }
        switch PairingCode.check(codeText) {
        case .failure(.length): pairing = .failed(.codeLength)
        case .failure(.typo): pairing = .failed(.codeTypo)
        case .success(let code): pair(code: code, address: address, overlay: overlay)
        }
    }

    /// A code the scanner read, in the card or the overlay, found or tapped: a pairing starts only
    /// when RemoteDialPolicy.scanStartsPairing says so (never over one that runs; after a failure,
    /// the same code only from a tap).
    func scanned(_ link: PairLink, tapped: Bool, overlay: Bool) {
        var busy = false, failed = false
        switch pairing {
        case .working, .paired: busy = true
        case .failed: failed = true
        case .idle: break
        }
        guard RemoteDialPolicy.scanStartsPairing(busy: busy, failed: failed, secret: link.secret,
                                                 lastScanned: lastScannedSecret, tapped: tapped) else { return }
        // The home card's scanner, and Pair This iPad…'s over a session at home that speaks TLS: the
        // code goes to the home door (the row the ask reached, else the home rows pinned to its key),
        // never through kind 18's addresses. Add a Mac… pairs from afar, as before.
        if homeAsk?.phase == .shown || (overlay && sessionPairingTarget != nil) {
            pairLinkAtHome(link, overlay: overlay, scanned: true)
            return
        }
        pair(link: link, overlay: overlay, scanned: true)
    }

    /// After a failed scan, the scanner's caption says a tap on the code tries again.
    var scanRetryNeedsTap: Bool {
        if case .failed = pairing { return lastScannedSecret != nil }
        return false
    }

    /// The QR path: the link's addresses one at a time, pinned to its key.
    func pair(link: PairLink, overlay: Bool, scanned: Bool = false) {
        let addresses = link.addresses.map(RemoteDialPolicy.address(for:))
        let candidates = RemoteDialPolicy.order(addresses, remotePort: link.port, lastWorked: nil, localIPv4: Self.localIPv4Networks())
        startPairing(candidates: candidates, pin: link.fingerprint, key: { _ in PairingProof.qrKey(secret: link.secret) },
                     method: PairRequest.qr, macName: link.name, port: link.port, addresses: addresses, typed: nil,
                     overlay: overlay, scannedSecret: scanned ? link.secret : nil, busyRetried: false)
    }

    /// The typed path: one address, any P-256 key, bound into the proof with K from the code.
    func pair(code: String, address: ParsedAddress, overlay: Bool) {
        let a = RemoteDialPolicy.address(for: address)
        let port = address.port ?? HostConfigDefaults.remotePort
        let candidates = [RemoteDialPolicy.Candidate(host: a.host, port: port, kind: a.kind, via: a.via)]
        startPairing(candidates: candidates, pin: nil, key: { fp in PairingProof.codeKey(code: code, macFingerprint: fp) },
                     method: PairRequest.code, macName: nil, port: port, addresses: [], typed: a,
                     overlay: overlay, scannedSecret: nil, busyRetried: false)
    }

    // swiftlint-free by hand: the steps of one pairing, kept together. `scannedSecret`: the code's
    // secret when the scanner started it (see `scanned`), nil for a typed code or a confirmed link.
    private func startPairing(candidates: [RemoteDialPolicy.Candidate], pin: Data?, key: @escaping (Data) -> SymmetricKey?,
                              method: String, macName: String?, port: Int, addresses: [MacAddress], typed: MacAddress?,
                              overlay: Bool, scannedSecret: Data?, busyRetried: Bool) {
        lastScannedSecret = scannedSecret
        pairingAttempt += 1
        let attempt = pairingAttempt
        let identity: RemoteIdentity
        do { identity = try DeviceIdentity.loadOrCreate() } catch {
            pairing = .failed(.noKey("\(error)"))
            return
        }
        pairingDial?.cancel()
        let shown = macName ?? candidates.first?.display ?? String(localized: "your Mac")
        pairing = .working(String(localized: "Pairing with \(shown)…"))
        #if DEBUG
        print("remote: pairing with \(shown) (\(method)) at \(candidates.map(\.key))")
        #endif
        let connector = RemoteConnector(candidates: candidates, mode: .pairing(pin: pin), identity: identity, queue: queue)
        pairingDial = connector
        let retry: (Double) -> Void = { [weak self] after in
            DispatchQueue.main.asyncAfter(deadline: .now() + after) {
                guard let self, self.pairingAttempt == attempt else { return }   // cancelled, or another pairing began
                self.startPairing(candidates: candidates, pin: pin, key: key, method: method, macName: macName, port: port,
                                  addresses: addresses, typed: typed, overlay: overlay, scannedSecret: scannedSecret, busyRetried: true)
            }
        }
        // On `queue`: the exchange runs there; its outcome hops to the main thread.
        connector.onWinner = { [weak self, weak connector] w in
            guard let self, let connector else { w.connection.cancel(); return }
            self.exchange(w, identity: identity, method: method, key: key) { outcome in
                DispatchQueue.main.async {
                    guard self.pairingDial === connector else { return }
                    self.pairingDial = nil
                    switch outcome {
                    case .saved(let result, let keyUsed):
                        self.paired(result, key: keyUsed, winner: w, identity: identity, method: method, linkName: macName, port: port,
                                    addresses: addresses, typed: typed, overlay: overlay)
                    case .refused(let r):
                        if r.reason == PairResult.busy, !busyRetried {
                            retry(max(0.2, min(r.retryAfter ?? 1, 10)))      // once, silently
                            return
                        }
                        self.pairing = .failed(Self.problem(for: r, mac: macName ?? w.candidate.display))
                    case .notPairing:
                        self.pairing = .failed(.notPairing(macName ?? String(localized: "The Mac at \(w.candidate.display)")))
                    case .noProof:
                        self.pairing = .failed(.proofFailed(w.candidate.display))
                    }
                }
            }
        }
        connector.onFailed = { [weak self, weak connector] failed in
            DispatchQueue.main.async {
                guard let self, let connector, self.pairingDial === connector else { return }
                self.pairingDial = nil
                let host = failed.candidate?.display ?? shown
                switch failed.failure {
                case .refused, .revoked:
                    // Nothing listening (Remote Access off and no pairing window), or a door that
                    // turned the pairing away in its handshake.
                    self.pairing = .failed(.notPairing(macName ?? String(localized: "The Mac at \(host)")))
                case .notSill, .wrongMac: self.pairing = .failed(.notSill(host))
                case .localNetwork: self.pairing = .failed(.localNetwork(host))
                default: self.pairing = .failed(.nothingAnswered(host))
                }
            }
        }
        connector.start()
    }

    private enum ExchangeOutcome {
        case saved(PairResult, SymmetricKey)
        case refused(PairResult)
        case notPairing
        case noProof
    }

    /// One pairing connection's exchange, on `queue`: kind 19 with proof_D, kind 20 back within 15 s,
    /// proof_M checked against the key and both fingerprints from this TLS session. Closes it.
    private func exchange(_ w: RemoteConnector.Winner, identity: RemoteIdentity, method: String,
                          key makeKey: @escaping (Data) -> SymmetricKey?, done: @escaping (ExchangeOutcome) -> Void) {
        let c = w.connection
        let fpMac = w.fingerprint, fpDevice = identity.fingerprint
        var finished = false
        let queue = self.queue
        func finish(_ outcome: ExchangeOutcome) {
            guard !finished else { return }
            finished = true
            c.cancel()
            done(outcome)
        }
        c.stateUpdateHandler = { state in
            if case .failed(let e) = state { queue.async { finish(RemoteDialPolicy.isPeerRefusal(e) ? .notPairing : .noProof) } }
        }
        queue.asyncAfter(deadline: .now() + RemoteDialPolicy.pairingReplyDeadline) { finish(.noProof) }
        // K from the code takes a PBKDF2 of 600,000 rounds: off the network queue, which may be
        // carrying a home session's frames at the same time (the overlay).
        DispatchQueue.global(qos: .userInitiated).async {
            guard let key = makeKey(fpMac) else { queue.async { finish(.noProof) }; return }
            queue.async {
                guard !finished else { return }
                let proof = PairingProof.deviceProof(key: key, deviceFingerprint: fpDevice, macFingerprint: fpMac)
                let request = PairRequest(method: method, proof: Base64URL.encode(proof), name: ClientStatsReporter.plainDeviceName,
                                          model: ClientStatsReporter.hardwareIdentifier)
                let message = StreamMessage(kind: .pairRequest, timestamp: Date().timeIntervalSince1970, isKeyframe: false,
                                            payload: Wire.encode(request))
                c.send(content: message.serialized(), completion: .contentProcessed { _ in })
                c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { data, _, _, error in
                    guard let data, let header = StreamMessage.parseHeader(data), header.kind == .pairResult,
                          header.payloadLength > 0, header.payloadLength <= StreamMessage.maxPairingPayload else {
                        finish(error.map { RemoteDialPolicy.isPeerRefusal($0) } == true ? .notPairing : .noProof)
                        return
                    }
                    c.receive(minimumIncompleteLength: header.payloadLength, maximumLength: header.payloadLength) { data, _, _, error in
                        guard let data, let result = Wire.decode(PairResult.self, from: data) else {
                            finish(error.map { RemoteDialPolicy.isPeerRefusal($0) } == true ? .notPairing : .noProof)
                            return
                        }
                        guard result.ok else { finish(.refused(result)); return }
                        // Nothing is saved unless the Mac proved it knows the same key, for the
                        // keys of this very session, and names itself by that key.
                        guard let proofM = result.proof.flatMap(Base64URL.decode),
                              PairingProof.isValidMacProof(proofM, key: key, macFingerprint: fpMac, deviceFingerprint: fpDevice),
                              result.macID == MacID.make(fingerprint: fpMac),
                              result.recognitionKey.flatMap(Base64URL.decode)?.count == 32 else {
                            finish(.noProof)
                            return
                        }
                        finish(.saved(result, key))
                    }
                }
            }
        }
    }

    /// A refused pairing's words, as the remote path says them; also Pair This iPad…'s over a
    /// stream at home (StreamClient+Home's `homeProblem`), which has no row to tap.
    static func problem(for r: PairResult, mac: String) -> PairingProblem {
        // A reason this build does not know, with the Mac's own words for it: those, not a guess.
        if let words = r.unknownReasonMessage { return .macSaid(words) }
        switch r.reason {
        case PairResult.code?: return .wrongCode(triesLeft: max(0, r.triesLeft ?? 0))
        case PairResult.expired?: return .expired
        case PairResult.stopped?: return .stopped(mac)
        case PairResult.busy?: return .notPairing(mac)
        default: return .notPairing(mac)       // "closed", or a reason this build does not know
        }
    }

    /// Kind 20 ok and proof_M checked: the Mac is saved, then a session is dialed (except from the
    /// overlay, where the home session simply goes on).
    private func paired(_ r: PairResult, key: SymmetricKey, winner w: RemoteConnector.Winner, identity: RemoteIdentity, method: String,
                        linkName: String?, port: Int, addresses: [MacAddress], typed: MacAddress?, overlay: Bool) {
        guard let macID = r.macID, let recognition = r.recognitionKey else { return }
        let name = SafeText.label(r.name ?? linkName ?? "Mac").isEmpty ? "Mac" : SafeText.label(r.name ?? linkName ?? "Mac")
        var mac = SavedMac(macID: macID, fingerprint: Base64URL.encode(w.fingerprint), name: name, recognitionKey: recognition,
                           remotePort: port, addresses: SavedMacs.filtered(addresses, allowLoopback: Self.keepsLoopback),
                           typedAddresses: typed.map { SavedMacs.filtered([$0], allowLoopback: Self.keepsLoopback) },
                           infoIssuedAt: 0, bonjourName: nil, lastWorked: w.candidate.key, pairedAt: Date(), method: method,
                           lastConnectedAt: nil, lastRoute: nil)
        // Paired over a session at home (the overlay): that session's Mac is the one just paired
        // only when its kind 18 is signed by the key just paired. Then the session is with a saved
        // Mac, the record learns its Bonjour name, and it takes that kind 18's addresses: the typed
        // path knew only the address it dialed, and the Mac sends no new kind 18 for a pairing.
        // Another Mac's code or link, paired over this stream, is saved as the card saves it:
        // naming this session after that Mac made its end read as that Mac's, and the reconnect
        // went to that Mac.
        var sameMac = false
        if overlay, let s = session, !s.route.isRemote, let v = macInfoVerified, v.fingerprint == w.fingerprint, v.info.macID == macID {
            sameMac = true
            mac.bonjourName = s.bonjourName
            mac = SavedMacs.refreshed(mac, info: v.info, fingerprint: v.fingerprint, allowLoopback: Self.keepsLoopback,
                                      now: Date().timeIntervalSince1970) ?? mac
            session?.macID = macID
        }
        savedMacs = SavedMacs.adding(mac, to: savedMacs)
        persistSavedMacs()
        quantumPaired()
        pairing = .paired(displayName(macID))
        #if DEBUG
        print("remote: paired with \(name) (\(macID)), proof_M checked, pin saved\(overlay ? (sameMac ? "; this session's Mac" : "; not this session's Mac") : "")")
        #endif
        if overlay {
            if sameMac { macInfoSaved = true }
            return
        }
        dialSaved(macID, why: .afterPairing)
        let watch = DispatchWorkItem { [weak self] in
            guard let self, !self.connected else { return }
            self.cancelRemoteDial()
            if let c = self.connection { self.connection = nil; c.cancel(); self.tearDown(status: self.status, restartSearch: false) }
            self.pairing = .idle
            self.status = String(localized: "\(self.displayName(macID)) is saved. Tap it to connect.")
            self.discoveryChanged()
        }
        afterPairingWatch?.cancel()
        afterPairingWatch = watch
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: watch)
    }
}

/// The remote port devices assume when a typed address has none (the host's HostConfig is not
/// visible here).
enum HostConfigDefaults {
    static let remotePort = 7455
}

extension RemoteDialPolicy {
    /// The Mac turned this device's key away in the handshake: -9825 (it does not know the key)
    /// or -9829 (no certificate). On a pairing connection it means no pairing window is open.
    static func isPeerRefusal(_ error: NWError) -> Bool {
        if case .tls(let s) = error { return s == -9825 || s == -9829 }
        return false
    }
}

/// The lists of this device that Sill's windows each hold a copy of, and the one place that reads and writes them
/// (StoredList), under the keys and in the forms they have always had.
enum SavedLists {
    static let macs = StoredList<[SavedMac]>(
        read: { SavedMacs.decode(UserDefaults.standard.string(forKey: SavedMacs.defaultsKey)) },
        write: { UserDefaults.standard.set(SavedMacs.encode($0), forKey: SavedMacs.defaultsKey) })
    static let groups = StoredList<[String: String]>(
        read: { ConnectionList.decodeGroups(UserDefaults.standard.string(forKey: ConnectionList.groupsKey)) },
        write: { UserDefaults.standard.set(ConnectionList.encodeGroups($0), forKey: ConnectionList.groupsKey) })
    static let nicknames = StoredList<[String: String]>(
        read: { MacTitles.decode(UserDefaults.standard.string(forKey: MacTitles.nicknamesKey)) },
        write: { UserDefaults.standard.set(MacTitles.encode($0), forKey: MacTitles.nicknamesKey) })
    static let favorites = StoredList<[String: [String]]>(
        read: { FavoriteApps.decode(UserDefaults.standard.dictionary(forKey: FavoriteApps.key)) },
        write: { UserDefaults.standard.set($0, forKey: FavoriteApps.key) })
    static let directWireless = StoredList<[String]>(
        read: { UserDefaults.standard.stringArray(forKey: StreamClient.directWirelessMacsKey) ?? [] },
        write: { UserDefaults.standard.set($0, forKey: StreamClient.directWirelessMacsKey) })
}
