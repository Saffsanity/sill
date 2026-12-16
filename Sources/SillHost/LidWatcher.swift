import Foundation
import IOKit
import IOKit.pwr_mgt

/// The lid's opening and closing as macOS tells it (LidLock; PR #533's second part): IOPMrootDomain's interest
/// notification `kIOPMMessageClamshellStateChange`, public IOKit, on the main queue. A closed lid's own screen can stay
/// online and active (Noah's try of 2026-12-15: "2 online, 2 active" after the unlock), so opening or closing the lid
/// may change no display at all and macOS's display reconfiguration callback never fires: Sill's display then stayed
/// after the lid opened until a window was picked (21:49:55 to 21:50:14). The coordinator's catalog poll also compares
/// the lid every 2 s while a device is connected, in case this never fires. Made once, kept for the process's life, as
/// the reconfiguration callback is.
final class LidWatcher {
    /// `iokit_family_msg(sub_iokit_powermanagement, 0x100)`: IOPM.h's kIOPMMessageClamshellStateChange, a C macro
    /// Swift does not import.
    static let clamshellStateChange: UInt32 = 0xE003_4100

    private let changed: () -> Void
    private var port: IONotificationPortRef?
    private var notification: io_object_t = 0

    /// Nil when IOPMrootDomain or its notification cannot be had (the poll still looks).
    init?(_ changed: @escaping () -> Void) {
        self.changed = changed
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return nil }
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()      // lives as long as the process (see above)
        let result = IOServiceAddInterestNotification(port, root, kIOGeneralInterest, { context, _, message, _ in
            guard message == LidWatcher.clamshellStateChange, let context else { return }
            Unmanaged<LidWatcher>.fromOpaque(context).takeUnretainedValue().changed()
        }, context, &notification)
        guard result == KERN_SUCCESS else {
            IONotificationPortDestroy(port)
            return nil
        }
        self.port = port
    }
}

/// This Mac held awake while Sill makes its display at a closing with no real screen left (LidLock.keepsPicture), from
/// its creation until it is let go (at most LidLock.awakeCap): IOKit's `kIOPMAssertNetworkClientActive` ("Callers should
/// take this assertion when they have remote clients connected and active"; it "keeps the system awake in dark or full
/// wake, as long as the system is on AC power", IOPMLib.h). Apple says nothing of a closed lid for it, so it may not hold
/// against Clamshell Sleep: the display made at once is what is sure. Nil when macOS refuses it.
final class LidAwake {
    private let id: IOPMAssertionID

    init?(reason: String) {
        var made: IOPMAssertionID = 0
        // IOPMLib.h's kIOPMAssertNetworkClientActive, a CFSTR macro: its string.
        guard IOPMAssertionCreateWithName("NetworkClientActive" as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                          reason as CFString, &made) == kIOReturnSuccess else { return nil }
        id = made
    }

    deinit { IOPMAssertionRelease(id) }
}
