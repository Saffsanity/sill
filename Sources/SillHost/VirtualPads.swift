import Foundation
import IOKit
import IOKit.hid
import Security
import StreamProtocol

/// The game controllers this Mac shows games for devices' controllers (docs/game-controller-plan.md §7.1): one
/// virtual HID device per player, made with IOHIDUserDevice (IOKit, macOS 10.15), on PadHub's queue.
///
/// What macOS allows, read from the macOS 27 SDK on 2026-12-15: `IOHIDUserDeviceCreateWithProperties` "creates a
/// virtual IOHIDDevice in the kernel", and "the entitlement com.apple.developer.hid.virtual.device is required to
/// validate the source of the device" (IOKit/hidsystem/IOHIDUserDevice.h). CoreHID's `HIDVirtualDevice` (macOS 15)
/// is the same device behind an actor. The Game Controller framework on the Mac has no way to make a controller
/// other apps see (`GCVirtualController` is not in the macOS SDK). So a controller is made only by a build whose
/// signature carries that entitlement, which Apple grants on request; every other build says it can't
/// (`Mode.unable`), and its devices' controllers are refused `notReady`.
///
/// The seam: a synthetic test host never makes a device. Under SILL_TEST_PADS=log it prints each report as hex
/// (`Mode.log`), which is how the gates prove a state arrives intact and in time; under SILL_TEST_PADS=cannot it is a
/// build that can't. Only a host that is not synthetic (Sill.app) ever calls IOHIDUserDeviceCreateWithProperties, and
/// only when its own signature carries the entitlement.
///
/// Threading: every call on PadHub's queue (`sill.pad`), which is also each device's dispatch queue.
/// Whether this process may make a game controller (VirtualPads): its own signature carries Apple's HID Virtual
/// Device entitlement. Sill.app's Settings read it; no device is made to find out.
package enum PadEntitlement {
    package static func present() -> Bool { VirtualPads.entitled() }
}

final class VirtualPads {
    enum Mode: Equatable {
        /// Real devices: Sill.app, signed with the entitlement.
        case real
        /// TEST ONLY: no device; each report printed (SILL_TEST_PADS=log on a synthetic host).
        case log
        /// This build cannot make a controller.
        case unable
    }

    static let entitlement = "com.apple.developer.hid.virtual.device"

    let mode: Mode
    private let queue: DispatchQueue
    private var devices: [Int: IOHIDUserDevice] = [:]
    /// Which controller each player's is, settled as it is made (PadIdentity: the defaults key, a synthetic host's always
    /// the Xbox one).
    private var identities: [Int: PadIdentity] = [:]
    /// What the defaults key asked for as each player's was made: what `outdated` goes by, since Sill's own choice may end as either of two.
    private var choices: [Int: PadChoice] = [:]
    /// Each player's last state and when it went, and its packets' counter (PadIdentity.reports).
    private var sent: [Int: (state: PadState, at: Double, count: UInt8)] = [:]

    init(mode: Mode, queue: DispatchQueue) {
        self.mode = mode
        self.queue = queue
    }

    var canMake: Bool { mode != .unable }

    /// Whether this process's own signature carries the entitlement (SecTask, Security's public API). No device is
    /// made to find out.
    static func entitled() -> Bool {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, entitlement as CFString, nil) else { return false }
        return (value as? Bool) == true
    }

    /// The mode for a host: a synthetic host only ever logs or can't (`testPads`); any other makes real devices when
    /// entitled.
    static func mode(synthetic: Bool, testPads: String?) -> Mode {
        if synthetic { return testPads == "log" || testPads == "off" ? .log : .unable }
        return entitled() ? .real : .unable
    }

    /// Which controller player `number`'s is.
    func identity(_ number: Int) -> PadIdentity { identities[number] ?? .xbox }

    /// Player `number`'s controller made. Nil when made, else why not (an IOReturn's words, for the log).
    func make(_ number: Int) -> String? {
        switch mode {
        case .unable: return "no entitlement"
        case .log:
            let i = identity(number)
            print("Test pads: player \(number) made (\(PadIdentity.product), \(String(format: "%04x:%04x", i.vendorID, i.productID)), \(i.descriptor.count)-byte descriptor)")
            return nil
        case .real:
            guard devices[number] == nil else { return nil }
            let choice = Self.wanted()
            var identity = choice.first
            var made = Self.create(identity, number)
            if made != nil, let other = choice.instead(connection: made?.connection) {
                print(PadCopy.insteadLine(player: number, connection: made?.connection, form: other))
                // Let go before the other is made, so that no reader has two: it has no queue yet, so there is nothing to cancel.
                made = nil
                identity = other
                made = Self.create(identity, number)
            }
            guard let (device, connection) = made else { return "IOHIDUserDeviceCreateWithProperties returned nothing" }
            IOHIDUserDeviceSetDispatchQueue(device, queue)
            // A game that rumbles an Xbox controller sends it reports. Taken and dropped: this generation has no rumble, and a
            // report refused would have some games ask again and again.
            IOHIDUserDeviceRegisterSetReportBlock(device) { _, _, _, _ in kIOReturnSuccess }
            // What a reader asks the controller for as it opens it (PadIdentity.feature), said once each in the log: Steam opened it.
            var asked: Set<UInt32> = []
            IOHIDUserDeviceRegisterGetReportBlock(device) { type, id, buffer, length in
                let answer = type == kIOHIDReportTypeFeature ? identity.feature(id, number: number) : nil
                if asked.insert(id).inserted {
                    print("Controllers: player \(number)’s was asked for report \(String(format: "0x%02x", id)); \(answer == nil ? "it has none" : "answered").")
                }
                guard let answer, length.pointee >= answer.count else { return kIOReturnUnsupported }
                for (i, b) in answer.enumerated() { buffer[i] = b }
                length.pointee = answer.count
                return kIOReturnSuccess
            }
            // The header: release the device only once it is cancelled and its cancel handler has run. The handler
            // holds it until then.
            IOHIDUserDeviceSetCancelHandler(device) { withExtendedLifetime(device) {} }
            IOHIDUserDeviceActivate(device)
            devices[number] = device
            identities[number] = identity
            choices[number] = choice
            print("Controllers: player \(number)’s is \(PadIdentity.product) (\(identity.rawValue), \(String(format: "%04x:%04x", identity.vendorID, identity.productID)), connection \(connection ?? "not said")).")
            report(number, .neutral(slot: 0))
            return nil
        }
    }

    /// A controller of `identity`, not yet on a queue and nothing sent, and what macOS calls its connection. macOS has it from here on,
    /// so where it is to be asked for the connection again, that is at once, before a reader looks.
    private static func create(_ identity: PadIdentity, _ number: Int) -> (device: IOHIDUserDevice, connection: String?)? {
        let properties: [String: Any] = [
            kIOHIDReportDescriptorKey: Data(identity.descriptor),
            kIOHIDVendorIDKey: identity.vendorID,
            kIOHIDProductIDKey: identity.productID,
            kIOHIDVersionNumberKey: identity.version,
            kIOHIDProductKey: PadIdentity.product,
            kIOHIDManufacturerKey: PadIdentity.manufacturer,
            kIOHIDTransportKey: identity.transport,
            kIOHIDSerialNumberKey: identity.serial(number),
        ]
        guard let device = IOHIDUserDeviceCreateWithProperties(kCFAllocatorDefault, properties as CFDictionary, 0) else { return nil }
        if identity.asksAgain { _ = IOHIDUserDeviceSetProperty(device, kIOHIDTransportKey as CFString, identity.transport as CFString) }
        return (device, IOHIDUserDeviceCopyProperty(device, kIOHIDTransportKey as CFString) as? String)
    }

    /// What player `number`'s controller reads now.
    func report(_ number: Int, _ state: PadState) {
        guard mode != .unable else { return }
        let now = ProcessInfo.processInfo.systemUptime, before = sent[number]
        var count = before?.count ?? 0
        let all = identity(number).reports(for: state, last: before?.state ?? .neutral(slot: state.slot),
                                           quiet: now - (before?.at ?? -.infinity) >= XboxCableReports.quiet, count: &count)
        sent[number] = (state, now, count)
        if mode == .log {
            for bytes in all { print(String(format: "Test pads: player %d report %@ at %.3f", number, PadReports.hex(bytes), Date().timeIntervalSince1970)) }
            return
        }
        guard let device = devices[number] else { LostInputs.count(.padNoDevice); return }
        for bytes in all {
            let result = bytes.withUnsafeBufferPointer { b in
                IOHIDUserDeviceHandleReportWithTimeStamp(device, mach_absolute_time(), b.baseAddress!, b.count)
            }
            if result != kIOReturnSuccess { LostInputs.count(.padReportFailed) }
        }
    }

    /// What the defaults key asks for now.
    private static func wanted() -> PadChoice { PadChoice(setting: UserDefaults.standard.string(forKey: PadIdentity.key)) }

    /// The players whose controller was made for another word of the defaults key than it says now: PadHub makes each again.
    func outdated() -> [Int] {
        guard mode == .real, !choices.isEmpty else { return [] }
        let now = Self.wanted()
        return choices.filter { $0.value != now }.map(\.key).sorted()
    }

    /// Player `number`'s controller removed: games see it disconnect.
    func remove(_ number: Int) {
        switch mode {
        case .unable: return
        case .log:
            sent[number] = nil
            print("Test pads: player \(number) removed")
        case .real:
            guard let device = devices.removeValue(forKey: number) else { return }
            identities[number] = nil
            choices[number] = nil
            sent[number] = nil
            IOHIDUserDeviceCancel(device)
        }
    }

    func removeAll() { for n in devices.keys.sorted() { remove(n) } }
}
