import UIKit

// Sill's Live Activities, this window's side (docs/live-activities-plan.md): LiveActivities says which there are, which the
// person wants and what each lets go on; this carries it out for the session. Main thread.
extension StreamClient {
    /// The switch and the ticks as they are now.
    static var liveActivities: LiveActivities.Choice { LiveActivities.choice { UserDefaults.standard.object(forKey: $0) } }

    /// The kinds this device has.
    static let liveActivityKinds = LiveActivities.kinds(system: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                                                        onMac: ProcessInfo.processInfo.isiOSAppOnMac)

    static func wantsLiveActivity(_ kind: LiveActivities.Kind) -> Bool {
        liveActivityKinds.contains(kind) && liveActivities.wants(kind)
    }

    /// The person moved the switch or a tick: what is no longer wanted stops going on.
    func liveActivitiesChosen() {
        LiveActivityKeeper.shared.look()
        if !Self.wantsLiveActivity(.files), !continuedFiles.idle { continuedFiles.end(success: true) }     // the transfer itself goes on
        noteAction()
    }

    // MARK: Files on their way

    /// The transfers that run, as their card tells them. A transfer the Mac offers counts once it is taken. Photos still on
    /// their way out of the library (`localSerial`) have no name yet, only what the library suggests.
    private var liveTransfers: [LiveActivities.Transfer] {
        var all: [LiveActivities.Transfer] = []
        if let s = fileOut, !s.isOver {
            all.append(.init(out: true, files: s.names.count, name: s.serial == OutgoingFiles.localSerial ? nil : s.names.first,
                             moved: s.acked, total: s.total, waits: DeviceFilesCopy.detail(s, mac: macName)))
        }
        if let s = fileIn, case .receiving = s.phase {
            all.append(.init(out: false, files: s.names.count, name: s.names.first, moved: s.written, total: s.total, byPerson: s.asked || fileInAccepted == s.serial))
        }
        return all
    }

    /// After each word of a transfer: iOS is asked once to let it go on, told how far it is, and told when it is over.
    func carryFiles() {
        let transfers = liveTransfers
        guard let words = LiveActivities.words(transfers, mac: macName) else {
            continuedAskedFor = nil
            continuedFiles.end(success: !filesEndedBadly)
            return
        }
        if continuedFiles.idle {
            let these = "\(fileOut?.serial ?? -1) \(fileIn?.serial ?? -1)"
            guard continuedAskedFor != these,
                  LiveActivities.asks(wanted: Self.wantsLiveActivity(.files), transfers: transfers, inBackground: appInBackground) else { return }
            continuedAskedFor = these
            continuedFiles.ask(words)
        } else {
            continuedFiles.tell(words)
        }
    }

    private var filesEndedBadly: Bool {
        if case .stopped? = fileOut?.phase { return true }
        if case .stopped? = fileIn?.phase { return true }
        return false
    }

    /// Stopped on the card, by the person or by iOS: as the chip's Cancel. Nothing says which of the two it was, but that a person
    /// stops none while Sill is in front.
    func continuedFilesStopped() {
        guard LiveActivities.stopsWithTask(LiveActivityKeeper.place) else {
            continuedAskedFor = nil         // asked again with its next word: the Mac answered, the photos are out
            #if DEBUG
            print("files: iOS ended its task with Sill in front; the transfer goes on")
            #endif
            return
        }
        deviceFiles.stop(.cancelled, tellPeer: true)
    }

    // MARK: What was kept for the return

    /// A transfer's end waits on the chip until Sill is seen again, its moment beginning then; and so does what needs the
    /// device unlocked.
    func filesSeenAgain() {
        if let s = fileOut, s.isOver { holdFileOutResult(s) }
        if let s = fileIn, s.isOver { holdFileInResult(s.serial) }
        guard photosSaveOwed else { return }
        photosSaveOwed = false
        if let s = fileIn, case .done = s.phase, Self.photosAutoSaveOn { saveToPhotos(removing: true) }
    }

    /// Also called on returning from the background. A collapsed chip keeps its original deadline.
    func holdFileOutResult(_ out: OutgoingFiles) {
        fileOutExpiry?.cancel()
        fileOutExpiry = nil
        let lifetime: Double
        if filePathCopied?.serial == out.serial {
            lifetime = DeviceFilesCopy.copiedFlashLifetime
        } else if filePathCollapsedSerial == out.serial {
            lifetime = DeviceFilesCopy.plainResultRemaining(out, now: ProcessInfo.processInfo.systemUptime)
        } else {
            let copyable = copyButtonShown(out)
            if copyable && HostSettingsPanel.voiceOverRunning { return }
            lifetime = DeviceFilesCopy.resultLifetime(copyable: copyable)
        }
        guard lifetime > 0 else { clearFileResult(); return }
        let serial = out.serial
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.appInBackground, self.fileOut?.serial == serial, self.fileOut?.isOver == true else { return }
            self.clearFileResult()
        }
        fileOutExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + lifetime, execute: work)
    }

    func holdFileInResult(_ serial: Int) {
        fileInExpiry?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.appInBackground, !self.filesUp, self.fileIn?.serial == serial, self.fileIn?.isOver == true else { return }
            self.fileIn = nil
            self.photosResult = nil
        }
        fileInExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + DeviceFilesCopy.incomingResultLifetime, execute: work)
    }

    // MARK: What keeps the session

    /// Something with a card keeps Sill running with its session, away from the screen.
    var liveKeeps: Bool {
        LiveActivities.keepsSession(filesCarried: continuedFiles.carries, microphone: liveMicrophone, goesOn: LiveActivityKeeper.shared.goesOn(self))
    }

    // MARK: Your microphone

    /// This window's microphone, as its card tells it.
    var liveMicrophone: LiveActivities.Microphone {
        LiveActivities.microphone(shared: sharesMicrophone, listens: connected && lockWhy == nil && micState?.wanted == true, runs: micRuns,
                                  call: micHold.told(starting: micRecording && !micRuns) == .call)
    }

    /// The card that lets this window's microphone go on came or went (`on`): the microphone follows, once a change.
    func liveCardChanged(_ on: Bool) {
        guard on != liveCard else { return }
        liveCard = on
        microphoneUpdate()
    }

    /// The Mac's sound goes on with this window's microphone, away from the screen (LiveActivities.hearsMac): played here, and
    /// asked of the Mac, which was told that nobody hears it. After each look at the card.
    func liveSoundChanged() {
        let on = LiveActivities.hearsMac(microphone: liveMicrophone, goesOn: LiveActivityKeeper.shared.goesOn(self))
        guard on != liveSound else { return }
        liveSound = on
        sound.setInCall(on)
        updateTakes()
        #if DEBUG
        print("live: the Mac's sound \(on ? "goes on with the microphone" : "stops as Sill is left")")
        #endif
    }

    // MARK: The way back

    /// Away from the screen this session has iOS's 30 seconds and no more (LiveActivities.Window.waits).
    var liveWaits: Bool { Self.keepInBackgroundOn && !liveKeeps && !pictureInPictureState.active }

    /// The kind of Mac this session is with, for its picture (MacIcon).
    var liveMacKind: String? { session?.macID.flatMap { savedMac($0)?.kind } }
}
