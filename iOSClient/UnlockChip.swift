import SwiftUI
import Security
import LocalAuthentication
import StreamProtocol

/// The Mac's password, kept in this device's Keychain per saved Mac behind Face ID, Touch ID or Optic ID alone
/// (`.biometryCurrentSet`), and read only after the person taps Unlock and passes the check
/// (docs/unlock-biometric-plan.md). Never the passcode: the item's access control has no passcode in it, so the
/// system itself never releases the password for one, and its sheet has no "Enter Passcode" button; adding or removing
/// a face or a finger makes the item unreadable, and it is deleted and asked for again. This device only
/// (`WhenPasscodeSetThisDeviceOnly`, not synchronizable): the item never syncs, leaves it, or comes back from a backup
/// on another device.
enum UnlockPasswordStore {
    enum Failure: Error, Equatable {
        case notValid
        case keychain(OSStatus)
        case canceled
        case missing
        case changed
        case lockedOut
    }

    /// Whether this device can keep a password behind biometry, and with which, for the views, which read it at every
    /// redraw (once a second and more at a locked Mac): asked of the system once and kept (UnlockPolicy.Kept) until it may
    /// have changed: Sill back in front (Face ID set up, turned off or locked out meanwhile) and a check of Sill's own
    /// (`read`). Main thread.
    static func availability() -> UnlockPolicy.Availability {
        _ = cameBack
        return kept.get(askAvailability)
    }
    private static var kept = UnlockPolicy.Kept<UnlockPolicy.Availability>()
    private static let cameBack = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                                                         object: nil, queue: .main) { _ in
        UnlockPasswordStore.lookAgain()
    }
    /// The next `availability` asks the system again. Main thread.
    static func lookAgain() { kept.lookAgain() }

    /// The same, asked of the system now. Any thread.
    static func askAvailability() -> UnlockPolicy.Availability {
        let context = LAContext()
        var error: NSError?
        let ok = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        let method: UnlockPolicy.Method?
        switch context.biometryType {
        case .faceID: method = .faceID
        case .touchID: method = .touchID
        case .opticID: method = .opticID
        default: method = nil
        }
        if ok, let method { return .ready(method) }
        switch (error as? LAError)?.code {
        case .passcodeNotSet?: return .noPasscode
        case .biometryNotEnrolled?: return method.map { .notEnrolled($0) } ?? .none
        case .biometryLockout?: return method.map { .lockedOut($0) } ?? .none
        default: return .none
        }
    }

    /// The faces or fingerprints set up now, as the system names their state (nil when it won't say): kept with the
    /// password, so a change is known before any sheet comes up (UnlockPolicy.biometryChanged).
    static func biometryState() -> Data? {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { return nil }
        if #available(iOS 18.0, *) { return context.domainState.biometry.stateHash }
        return context.evaluatedPolicyDomainState
    }

    private static func base(_ macID: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: UnlockPolicy.service, kSecAttrAccount: macID,
         kSecAttrSynchronizable: kCFBooleanFalse as Any]
    }

    /// The items an earlier build of #506 kept behind `.userPresence` (the passcode allowed): deleted, never read.
    /// A delete needs no check and shows nothing.
    static func removeOld() {
        for service in UnlockPolicy.oldServices {
            SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service] as CFDictionary)
        }
    }

    /// The attributes of this Mac's item (never its password), with no interaction allowed: never a sheet.
    private static func attributes(macID: String) -> [String: Any]? {
        let context = LAContext()
        context.interactionNotAllowed = true
        var query = base(macID)
        query[kSecReturnAttributes] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        query[kSecUseAuthenticationContext] = context
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecInteractionNotAllowed { return [:] }   // there, though its attributes are held back
        guard status == errSecSuccess else { return nil }
        return out as? [String: Any] ?? [:]
    }

    /// Whether a password is kept for this Mac.
    static func isSaved(macID: String) -> Bool { attributes(macID: macID) != nil }

    /// Whether the faces or fingerprints changed since this Mac's password was kept; when they did, it is deleted.
    static func droppedForChange(macID: String) -> Bool {
        guard let attributes = attributes(macID: macID) else { return false }
        let kept = attributes[kSecAttrGeneric as String] as? Data
        guard UnlockPolicy.biometryChanged(kept: kept, now: biometryState()) else { return false }
        remove(macID: macID)
        return true
    }

    static func save(_ password: String, macID: String) throws {
        guard UnlockPolicy.isValid(password) else { throw Failure.notValid }
        guard case .ready = askAvailability() else { throw Failure.keychain(errSecNotAvailable) }
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                                                           .biometryCurrentSet, &error) else {
            throw Failure.keychain(errSecParam)
        }
        SecItemDelete(base(macID) as CFDictionary)
        var item = base(macID)
        item[kSecAttrAccessControl] = access
        if let state = biometryState() { item[kSecAttrGeneric] = state }
        item[kSecValueData] = Data(password.utf8)
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure.keychain(status) }
    }

    static func remove(macID: String) {
        SecItemDelete(base(macID) as CFDictionary)
    }

    /// The Mac IDs a password is kept for. Attributes only, with no interaction allowed: never a sheet. Nil when the
    /// Keychain won't say (then nothing is removed on its word).
    static func savedMacIDs() -> Set<String>? {
        let context = LAContext()
        context.interactionNotAllowed = true
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: UnlockPolicy.service,
                                      kSecReturnAttributes: true, kSecMatchLimit: kSecMatchLimitAll,
                                      kSecUseAuthenticationContext: context]
        var out: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &out) {
        case errSecSuccess:
            guard let items = out as? [[String: Any]] else { return nil }
            return Set(items.compactMap { $0[kSecAttrAccount as String] as? String })
        case errSecItemNotFound:
            return []
        default:
            return nil
        }
    }

    /// Removes the password of every Mac no longer saved (UnlockPolicy.orphans), and every item an earlier build kept
    /// behind the passcode. Called wherever the saved Macs are stored, and at the launch's first look.
    static func keepOnly(savedMacs: Set<String>) {
        removeOld()
        guard let kept = savedMacIDs() else { return }
        for macID in UnlockPolicy.orphans(kept: kept, saved: savedMacs) { remove(macID: macID) }
    }

    /// The password, after the system's biometric check. Off the main thread (the read waits for the person); the
    /// completion runs on the main thread. The sheet's fallback button is hidden (`localizedFallbackTitle` empty) and
    /// the item's access control allows biometry alone, so there is no way to the passcode from here.
    static func read(macID: String, reason: String, completion: @escaping (Result<String, Failure>) -> Void) {
        if droppedForChange(macID: macID) { completion(.failure(.changed)); return }
        if case .lockedOut = askAvailability() { lookAgain(); completion(.failure(.lockedOut)); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let context = LAContext()
            context.localizedReason = reason
            context.localizedFallbackTitle = ""
            var query = base(macID)
            query[kSecReturnData] = true
            query[kSecMatchLimit] = kSecMatchLimitOne
            query[kSecUseAuthenticationContext] = context
            var out: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &out)
            let result: Result<String, Failure>
            switch status {
            case errSecSuccess:
                if let data = out as? Data, let text = String(data: data, encoding: .utf8) {
                    result = .success(text)
                } else {
                    result = .failure(.missing)
                }
            case errSecUserCanceled:
                result = .failure(.canceled)
            case errSecAuthFailed:
                // Too many faces or fingers not matched: biometry is locked out now, or the set changed.
                if case .lockedOut = askAvailability() { result = .failure(.lockedOut) } else { result = .failure(.canceled) }
            case errSecItemNotFound:
                result = .failure(.missing)
            default:
                result = .failure(.keychain(status))
            }
            out = nil
            DispatchQueue.main.async {
                lookAgain()         // the check may have locked Face ID out
                completion(result)
            }
        }
    }
}

/// What the unlock button remembers across the stream screen's life: whether a password is kept for the Mac in
/// front, whether this device can read it, what was typed when and a note. One per stream screen. No way to put the
/// button away (Noah, 2026-12-20: its X removed): it shows for as long as the Mac is locked and it has something to offer.
@MainActor
final class UnlockModel: ObservableObject {
    @Published private(set) var saved = false
    @Published private(set) var availability: UnlockPolicy.Availability = .none
    @Published private(set) var phase: UnlockPolicy.Phase = .idle
    @Published private(set) var note: String?
    /// The dialog that asks for the password again (Enter Password, after a typing left the Mac locked).
    @Published var askingAgain = false
    /// Bumped when the retry wait ends, so the button looks again.
    @Published private(set) var tick = 0
    private var busy = false

    func refresh(macID: String?) {
        UnlockPasswordStore.lookAgain()
        availability = UnlockPasswordStore.availability()
        saved = macID.map { UnlockPasswordStore.isSaved(macID: $0) } ?? false
    }

    /// The Mac's screen reads unlocked (or off console): the next lock starts afresh.
    func screenChanged(locked: Bool) {
        phase = UnlockPolicy.phaseAfterUnlock(phase, screenLocked: locked)
        if !locked { note = nil; askingAgain = false }
    }

    /// A new password was kept from the button's own dialog: the next tap types it.
    func savedAgain(macID: String) {
        phase = .idle
        note = nil
        refresh(macID: macID)
    }

    /// Whether the session is with the Mac `macID`'s password is kept for: the one this device paired with, by the key its
    /// own connection showed (StreamClient.provenMacID, MacTrust), never by its word.
    static func verified(_ client: StreamClient, macID: String?) -> Bool { macID != nil && client.provenMacID == macID }

    /// What the button offers now, if anything: UnlockPolicy.offer. StreamScreen asks
    /// too, since the button takes the chips' place while it offers.
    func offer(client: StreamClient) -> UnlockPolicy.Offer? {
        _ = tick
        return UnlockPolicy.offer(screenLocked: client.lockWhy == .screenLocked,
                                  sessionPaired: client.settings.host?.sessionPaired,
                                  verified: Self.verified(client, macID: client.session?.macID),
                                  hostTypes: UnlockPolicy.hostTypes(client.hostUnlockTyping),
                                  saved: saved, availability: availability, phase: phase,
                                  now: ProcessInfo.processInfo.systemUptime,
                                  follows: UnlockPolicy.hostFollows(client.hostUnlockTyping))
    }

    /// The Mac's answer to kind 51 (StreamClient.unlockAnswer): typed, the button waits before "still locked"; a
    /// refusal, its note at once. An answer to another request changes nothing.
    func answered(_ answer: UnlockAnswer?, mac: String) {
        guard let answer else { return }
        let before = phase
        // The Mac's word after a typing (a Mac of `unlockTyping` 2): still locked only when its own witnesses say so.
        if let follow = answer.knownFollow {
            phase = UnlockPolicy.phase(after: phase, macSays: follow == .stillLocked ? .stillLocked : .unlocking,
                                       now: ProcessInfo.processInfo.systemUptime)
            if case .macUnlocking = phase, phase != before { bump(after: UnlockPolicy.followWait) }
            return
        }
        phase = UnlockPolicy.phase(after: phase, answer: answer.token, result: answer.result,
                                   now: ProcessInfo.processInfo.systemUptime)
        guard phase != before else { return }
        note = UnlockPolicy.Copy.refusal(answer.result, mac: mac)
        if case .typed = phase { bump(after: UnlockPolicy.retryAfter); bump(after: UnlockPolicy.followWait) }
    }

    private func bump(after seconds: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.1) { [weak self] in self?.tick += 1 }
    }

    /// The person tapped Unlock (never anything else: a glance must not unlock a Mac): the check, then the password
    /// sent once, for the Mac to type. Asked again once the check has passed.
    func unlock(client: StreamClient, macID: String, mac: String) {
        guard !busy else { return }
        busy = true
        note = nil
        let method = availability.method ?? .faceID
        UnlockPasswordStore.read(macID: macID, reason: UnlockPolicy.Copy.reason(mac: mac)) { [weak self, weak client] result in
            guard let self else { return }
            self.busy = false
            switch result {
            case .failure(.canceled):
                return
            case .failure(.changed):
                self.saved = false
                self.note = UnlockPolicy.Copy.changed(method: method)
            case .failure(.lockedOut):
                self.refresh(macID: macID)
            case .failure(.missing):
                self.saved = false
                self.note = UnlockPolicy.Copy.gone
            case .failure:
                self.note = UnlockPolicy.Copy.couldNotRead
            case .success(let password):
                // Sent, never typed from here: the Mac types it only if its own lock screen is up at that moment
                // (UnlockTyping), and answers. Asked again here as well, since the check can take a while: this must
                // still be the Mac whose password it is.
                guard let client,
                      UnlockPolicy.mayType(screenLocked: client.lockWhy == .screenLocked,
                                           sessionPaired: client.settings.host?.sessionPaired,
                                           verified: Self.verified(client, macID: macID),
                                           hostTypes: UnlockPolicy.hostTypes(client.hostUnlockTyping)) else { return }
                let token = client.sendUnlock(password: password)
                self.phase = .waiting(token: token, at: ProcessInfo.processInfo.systemUptime)
                DispatchQueue.main.asyncAfter(deadline: .now() + UnlockPolicy.answerWait) { [weak self] in
                    guard let self else { return }
                    let next = UnlockPolicy.phase(timedOut: self.phase, now: ProcessInfo.processInfo.systemUptime)
                    guard next != self.phase else { return }
                    self.phase = next
                    self.note = UnlockPolicy.Copy.noAnswer(mac: mac)
                }
            }
        }
    }
}

/// What the unlock model follows on the stream screen whether or not the button shows: the Mac's lock, the session's
/// Mac, the Settings panel closing (a password kept or removed there), Sill coming back to the front (Face ID set up
/// meanwhile) and the Mac's answers to kind 51.
struct UnlockFollows: ViewModifier {
    @ObservedObject var client: StreamClient
    let model: UnlockModel
    let settingsOpen: Bool
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: client.lockWhy, initial: true) { _, why in
                model.screenChanged(locked: why == .screenLocked)
                model.refresh(macID: client.session?.macID)
            }
            .onChange(of: client.session?.macID) { _, macID in model.refresh(macID: macID) }
            .onChange(of: settingsOpen) { _, open in if !open { model.refresh(macID: client.session?.macID) } }
            .onChange(of: scenePhase) { _, phase in if phase == .active { model.refresh(macID: client.session?.macID) } }
            .onChange(of: client.unlockAnswer) { _, answer in model.answered(answer, mac: client.macName) }
    }
}

/// The Unlock button over the stream at a locked Mac whose password this device keeps: it comes up by itself, at the
/// top middle of the picture (the lock screen's password field and the key row are lower down), big enough to see and
/// to tap. Face ID starts only from its tap. "Still locked" after a typing that left the Mac locked: Enter Password
/// (the dialog again) or Try Again, never again by itself. Placed and hidden by StreamScreen.
struct UnlockButton: View {
    @ObservedObject var client: StreamClient
    @ObservedObject var model: UnlockModel

    private var macID: String? { client.session?.macID }
    private var offer: UnlockPolicy.Offer? { model.offer(client: client) }

    var body: some View {
        ZStack {
            if let offer { card(offer).transition(.opacity.combined(with: .scale(scale: 0.96)).lettingGo) }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .animation(.easeOut(duration: 0.2), value: offer)
        .unlockPasswordDialog(isPresented: $model.askingAgain, client: client) {
            if let macID { model.savedAgain(macID: macID) }
        }
    }

    private func card(_ offer: UnlockPolicy.Offer) -> some View {
        let mac = client.macName
        let method = model.availability.method ?? .faceID
        return VStack(spacing: 8) {
            switch offer {
            case .unlock:
                Button(action: unlock) {
                    Label(UnlockPolicy.Copy.button(method: method), systemImage: Self.symbol(method))
                        .font(.headline)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(Palette.accent)
                .accessibilityHint(UnlockPolicy.Copy.spoken(offer: offer, mac: mac, method: method))
            case .stillLocked:
                Text(UnlockPolicy.Copy.stillLockedTitle(mac: mac))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.text)
                HStack(spacing: 10) {
                    Button(UnlockPolicy.Copy.enterAgain) { model.askingAgain = true }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.accent)
                    Button(UnlockPolicy.Copy.tryAgain, action: unlock)
                        .buttonStyle(.bordered)
                }
                .buttonBorderShape(.capsule)
                .font(.subheadline.weight(.semibold))
                .controlSize(.large)
            case .lockedOut:
                Label(UnlockPolicy.Copy.lockedOut(mac: mac, method: method), systemImage: Self.symbol(method))
                    .font(.subheadline)
                    .foregroundStyle(Palette.text)
            }
            if let note = model.note ?? (offer == .stillLocked ? UnlockPolicy.Copy.stillLockedNote : nil) {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(offer == .stillLocked && model.note == nil ? Palette.muted : Color.orange)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, offer == .unlock && model.note == nil ? 6 : 16)
        .padding(.vertical, offer == .unlock && model.note == nil ? 6 : 12)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Palette.bar))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 16, x: 0, y: 8)
        // Stats for Nerds keeps off the button (docs/stats-plan.md, "Wiring for the drafts").
        .statsKeepOff()
        .accessibilityElement(children: .contain)
    }

    private func unlock() {
        guard let macID else { return }
        model.unlock(client: client, macID: macID, mac: client.macName)
    }

    static func symbol(_ method: UnlockPolicy.Method) -> String {
        switch method {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        }
    }
}

/// The one-time dialog: the Mac's password in a masked field, kept behind biometry when saved. Shown when the switch
/// is turned on, by Change Password… and by the button's Enter Password, never otherwise. The field is cleared as the
/// dialog closes, whatever closed it.
struct UnlockPasswordDialog: ViewModifier {
    @Binding var isPresented: Bool
    @ObservedObject var client: StreamClient
    let saved: () -> Void
    @State private var password = ""
    @State private var problem: String?

    func body(content: Content) -> some View {
        let mac = client.macName
        let method = UnlockPasswordStore.availability().method ?? .faceID
        content
            .alert(UnlockPolicy.Copy.alertTitle(mac: mac), isPresented: $isPresented) {
                SecureField(UnlockPolicy.Copy.fieldTitle, text: $password)
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button(UnlockPolicy.Copy.save) { save() }
                Button(UnlockPolicy.Copy.cancel, role: .cancel) { password = ""; problem = nil }
            } message: {
                Text(problem ?? UnlockPolicy.Copy.alertMessage(mac: mac, method: method, device: StreamClient.deviceWord))
            }
            .onChange(of: isPresented) { _, shown in if !shown { password = "" } }
    }

    private func save() {
        guard let macID = client.session?.macID else { password = ""; return }
        let typed = password
        password = ""
        do {
            try UnlockPasswordStore.save(typed, macID: macID)
            problem = nil
            saved()
        } catch UnlockPasswordStore.Failure.notValid {
            problem = UnlockPolicy.Copy.notValid
            DispatchQueue.main.async { isPresented = true }
        } catch {
            problem = UnlockPolicy.Copy.couldNotSave
            DispatchQueue.main.async { isPresented = true }
        }
    }
}

extension View {
    func unlockPasswordDialog(isPresented: Binding<Bool>, client: StreamClient, saved: @escaping () -> Void) -> some View {
        modifier(UnlockPasswordDialog(isPresented: isPresented, client: client, saved: saved))
    }
}

/// Settings › This iPhone (or iPad): "Unlock ‹Mac› with Face ID", a switch, off until a password is kept for this Mac.
/// Turned on, the dialog asks for the password once; turned off, the password is deleted; Change Password… asks again.
/// Shown by the panel only for a saved Mac on a session the Mac says is paired. A device with no Face ID or Touch ID
/// set up shows the switch off and dimmed, with the reason under it (the panel's footnote).
struct UnlockPasswordRow: View {
    @ObservedObject var client: StreamClient
    let macID: String
    let mac: String
    let availability: UnlockPolicy.Availability
    @State private var saved = false
    @State private var asking = false

    var body: some View {
        let method = availability.method ?? .faceID
        let ready: Bool = { if case .ready = availability { return true }; return false }()
        VStack(spacing: 0) {
            Toggle(isOn: Binding(get: { saved || asking }, set: { on in
                if on { asking = true } else { UnlockPasswordStore.remove(macID: macID); saved = false; told() }
            })) {
                RowName(UnlockPolicy.Copy.rowTitle(mac: mac, method: method))
                    .foregroundStyle(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .disabled(!ready && !saved)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 14)
            if saved, ready {
                Divider().padding(.leading, 14)
                Button(UnlockPolicy.Copy.changePassword) { asking = true }
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 14)
            }
        }
        .onAppear { saved = UnlockPasswordStore.isSaved(macID: macID) }
        .onReceive(NotificationCenter.default.publisher(for: Self.changed)) { _ in saved = UnlockPasswordStore.isSaved(macID: macID) }
        .unlockPasswordDialog(isPresented: $asking, client: client) { saved = true; told() }
    }

    /// The row can be in its menu and in Favorites at once: either tells the other.
    private static let changed = Notification.Name("SillUnlockPasswordRow")
    private func told() { NotificationCenter.default.post(name: Self.changed, object: nil) }
}
