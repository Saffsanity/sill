import Foundation
import StreamProtocol

/// Which controller the Mac says it has when it makes one of a device's (docs/game-controller-plan.md §3b, §3c).
///
/// Noah, 2026-12-23: "Yes, identify as an Xbox controller (called Sill controller)". So it is an Xbox Wireless
/// Controller of the Series X|S as it is over Bluetooth: its vendor and product, its version, its report descriptor and
/// its reports (`XboxReports`), all of the one controller, because what knows the identity reads the bytes that
/// controller sends without looking at what the descriptor says. Only the name is Sill's own.
///
/// macOS shows the connection of every controller an app makes as "Virtual", whatever it was made with (measured
/// 2026-12-24, macOS 27.3.1). macOS's own reader does not mind; Steam, and every game on the same library (SDL 3), takes an
/// Xbox controller whose connection is not Bluetooth for one on a cable, waits for the cable's packets and reads nothing
/// of `xbox` (§3c). Asked once more when the controller exists, macOS does call it Bluetooth (Noah's Mac, 2026-12-25), and
/// Steam reads it. So `xboxbluetooth` is what Sill makes, with `xboxboth` where macOS does not (`PadChoice`). Any one of them can be
/// tried by hand (the Mac looks at the key once a second and makes the controllers again when it changed):
/// `defaults write me.saffer.sill.mac SillControllerIdentity <one of these>`.
///
/// - `xbox`: that controller, macOS never asked again: Steam reads nothing of it.
/// - `xboxboth`: the same controller, each state sent both ways: as over Bluetooth, which macOS reads, and as on a cable,
///   which Steam reads; each passes over the other's (`XboxCableReports`).
/// - `xboxbluetooth`: `xbox`, with macOS asked once more, right after the controller exists, to call its connection
///   Bluetooth. What macOS then calls it is in the log's line.
/// - `playstation`: a DualShock 4 as it is on a cable (`DualShockReports`), which both read by its size, not its
///   connection. Games draw PlayStation's button symbols.
/// - `plain`: the controller of Sill's own (PadReports) the Mac made until 2026-12-23.
package enum PadIdentity: String, CaseIterable {
    case xbox, xboxboth, xboxbluetooth, playstation, plain

    package static let key = "SillControllerIdentity"
    /// Noah's words. macOS's Game Controller framework, System Settings and browsers show it; a launcher or a game that goes
    /// by a list of its own says that list's name for the vendor and product instead.
    package static let product = "Sill controller"
    package static let manufacturer = "Sill"

    /// The controller it is, however it is sent.
    private enum Kind { case xbox, dualShock, plain }
    private var kind: Kind {
        switch self {
        case .xbox, .xboxboth, .xboxbluetooth: .xbox
        case .playstation: .dualShock
        case .plain: .plain
        }
    }

    package var vendorID: Int { switch kind { case .xbox: 0x045E; case .dualShock: 0x054C; case .plain: PadReports.vendorID } }
    package var productID: Int { switch kind { case .xbox: 0x0B13; case .dualShock: 0x09CC; case .plain: PadReports.productID } }
    /// The Xbox controller's firmware 5.23: one of the versions that game libraries' lists have a map of buttons for. The
    /// DualShock 4's own.
    package var version: Int { switch kind { case .xbox: 0x0517; case .dualShock: 0x0100; case .plain: PadReports.version } }
    /// The connection asked of macOS as the controller is made, which shows "Virtual" for all of them until `asksAgain`. An Xbox controller of
    /// this product has Bluetooth's alone, and macOS's reader turns "USB" away; a DualShock 4 with these reports is on a cable.
    package var transport: String { switch kind { case .xbox: "Bluetooth Low Energy"; case .dualShock: "USB"; case .plain: PadReports.transport } }
    /// Whether macOS is asked for `transport` once more when the controller exists (VirtualPads).
    package var asksAgain: Bool { self == .xboxbluetooth }
    package var descriptor: [UInt8] {
        switch self {
        case .xbox, .xboxbluetooth: XboxReports.descriptor
        case .xboxboth: XboxCableReports.descriptor
        case .playstation: DualShockReports.descriptor
        case .plain: PadReports.descriptor
        }
    }
    /// Player `number`'s serial number. Steam keeps a DualShock 4 by it, and takes only an address as one.
    package func serial(_ number: Int) -> String {
        self == .playstation ? DualShockReports.address(number).map { String(format: "%02x", $0) }.joined(separator: ":") : "Sill-\(number)"
    }

    /// The reports that say `state`, in the order they go to macOS. `last`: the state before it; `quiet`: nothing was sent for
    /// `XboxCableReports.quiet`; `count`: this controller's own counter, one up for each packet that carries one.
    package func reports(for state: PadState, last: PadState, quiet: Bool, count: inout UInt8) -> [[UInt8]] {
        switch self {
        case .xbox, .xboxbluetooth: return [XboxReports.report(for: state)]
        case .xboxboth: return XboxCableReports.both(for: state, last: last, quiet: quiet, count: &count)
        case .playstation:
            count &+= 1
            return [DualShockReports.report(for: state, count: count)]
        case .plain: return [PadReports.report(for: state)]
        }
    }

    /// What the controller answers when a reader asks it for feature report `id`; nil: it has none of that number.
    package func feature(_ id: UInt32, number: Int) -> [UInt8]? {
        self == .playstation ? DualShockReports.feature(id, number: number) : nil
    }

    /// The D-pad as the report has it, for the log.
    package func hat(_ held: PadButtons) -> UInt8 { kind == .xbox ? XboxReports.hat(held) : PadReports.hat(held) }

    /// Where `button` is on the report, for the log; nil for one this controller does not have.
    package func place(_ button: PadButtons) -> String? {
        if kind == .xbox, button == .share { return "Record" }
        let order = switch kind { case .xbox: XboxReports.buttonOrder; case .dualShock: DualShockReports.buttonOrder; case .plain: PadReports.buttonOrder }
        return order.firstIndex(of: button).map { "button \($0 + 1)" }
    }
}

/// Which controller the defaults key asks for (`PadIdentity.key`): the one it names, obeyed as it is; or, with no key or a
/// word it does not know, Sill's own choice, which has a net under it.
///
/// Sill's choice (Noah, 2026-12-25, of `xboxbluetooth`: "Totally worked inside Slay the Spire. I assume that's the solution we're going to go
/// with then?") rests on macOS taking the connection when it is asked again, which one Mac and one version of macOS have shown. Where the
/// connection read back is still not Bluetooth, Steam would read nothing again, so the controller is made as `xboxboth`, which Steam
/// reads whatever the connection is called. The two have different descriptors, so it is another controller, not the same one
/// sending something else: VirtualPads lets the first go before it has sent a report, and makes the other.
package enum PadChoice: Equatable {
    case sills
    case named(PadIdentity)

    package init(setting: String?) { self = setting.flatMap(PadIdentity.init(rawValue:)).map(PadChoice.named) ?? .sills }

    /// The controller made first.
    package var first: PadIdentity {
        switch self { case .sills: .xboxbluetooth; case .named(let i): i }
    }

    /// The controller to make in its place, `connection` being what macOS calls the first one's, read back after the asking
    /// (nil: it says nothing); nil: the first one stays. Bluetooth is what Steam's library takes for it: a name that begins so.
    package func instead(connection: String?) -> PadIdentity? {
        guard self == .sills, connection?.hasPrefix("Bluetooth") != true else { return nil }
        return .xboxboth
    }
}

/// The Xbox Wireless Controller's own report over Bluetooth (045E:0B13, firmware 5): report 1, 17 bytes with its ID.
///
/// | Byte  | Field                                                                                                 |
/// |-------|-------------------------------------------------------------------------------------------------------|
/// | 0     | report ID 1                                                                                           |
/// | 1–8   | the left stick's x and y, the right stick's: 16 bits, little endian, 0…65535, 32768 at rest, y down     |
/// | 9–12  | the left trigger, the right: 10 bits each in two bytes, 0…1023                                          |
/// | 13    | the D-pad, 1 up, clockwise to 8, 0 for none                                                            |
/// | 14–15 | buttons 1–15 (`buttonOrder`): A, B, –, X, Y, –, LB, RB, –, –, View, Menu, Xbox, L3, R3                     |
/// | 16    | Share                                                                                                 |
///
/// Checked by Tests/checks/gamepad-host against readers written out from what each really does: macOS's own
/// (XboxOneHIDServicePlugin, 27.3), the common game library's, a browser's, and a reader with a map by place.
/// What that controller has no place for (paddles, a touchpad, Mute) is not sent.
package enum XboxReports {
    package static let reportLength = 17

    /// Button 1 first; nil: a place that controller never presses.
    package static let buttonOrder: [PadButtons?] = [
        .south, .east, nil, .west, .north, nil, .leftShoulder, .rightShoulder, nil, nil, .view, .menu, .home, .leftStick, .rightStick,
    ]

    /// The controller's own descriptor, 283 bytes, as its owners have published it (the xpadneo project's docs/descriptors/xbxs.md).
    package static let descriptor: [UInt8] = [
        0x05, 0x01, 0x09, 0x05, 0xA1, 0x01, 0x85, 0x01,                          // Generic Desktop, Game Pad; report 1
        0x09, 0x01, 0xA1, 0x00, 0x09, 0x30, 0x09, 0x31,                          //   the left stick: X, Y
        0x15, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00, 0x95, 0x02, 0x75, 0x10, 0x81, 0x02, 0xC0,      // 0…65535, 2 of 16 bits
        0x09, 0x01, 0xA1, 0x00, 0x09, 0x32, 0x09, 0x35,                          //   the right stick: Z, Rz
        0x15, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00, 0x95, 0x02, 0x75, 0x10, 0x81, 0x02, 0xC0,
        0x05, 0x02, 0x09, 0xC5, 0x15, 0x00, 0x26, 0xFF, 0x03, 0x95, 0x01, 0x75, 0x0A, 0x81, 0x02,      // LT: Brake, 0…1023, 10 bits
        0x15, 0x00, 0x25, 0x00, 0x75, 0x06, 0x95, 0x01, 0x81, 0x03,              //   6 bits of padding
        0x05, 0x02, 0x09, 0xC4, 0x15, 0x00, 0x26, 0xFF, 0x03, 0x95, 0x01, 0x75, 0x0A, 0x81, 0x02,      // RT: Accelerator
        0x15, 0x00, 0x25, 0x00, 0x75, 0x06, 0x95, 0x01, 0x81, 0x03,
        0x05, 0x01, 0x09, 0x39, 0x15, 0x01, 0x25, 0x08, 0x35, 0x00, 0x46, 0x3B, 0x01, 0x66, 0x14, 0x00,      // the hat, 1…8, degrees
        0x75, 0x04, 0x95, 0x01, 0x81, 0x42,
        0x75, 0x04, 0x95, 0x01, 0x15, 0x00, 0x25, 0x00, 0x35, 0x00, 0x45, 0x00, 0x65, 0x00, 0x81, 0x03,
        0x05, 0x09, 0x19, 0x01, 0x29, 0x0F, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x0F, 0x81, 0x02,      // buttons 1–15
        0x15, 0x00, 0x25, 0x00, 0x75, 0x01, 0x95, 0x01, 0x81, 0x03,
        0x05, 0x0C, 0x0A, 0xB2, 0x00, 0x15, 0x00, 0x25, 0x01, 0x95, 0x01, 0x75, 0x01, 0x81, 0x02,      // Share: Consumer, Record
        0x15, 0x00, 0x25, 0x00, 0x75, 0x07, 0x95, 0x01, 0x81, 0x03,
        0x05, 0x0F, 0x09, 0x21, 0x85, 0x03, 0xA1, 0x02,                          // report 3, out: the rumble (taken and dropped)
        0x09, 0x97, 0x15, 0x00, 0x25, 0x01, 0x75, 0x04, 0x95, 0x01, 0x91, 0x02,
        0x15, 0x00, 0x25, 0x00, 0x75, 0x04, 0x95, 0x01, 0x91, 0x03,
        0x09, 0x70, 0x15, 0x00, 0x25, 0x64, 0x75, 0x08, 0x95, 0x04, 0x91, 0x02,
        0x09, 0x50, 0x66, 0x01, 0x10, 0x55, 0x0E, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
        0x09, 0xA7, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
        0x65, 0x00, 0x55, 0x00, 0x09, 0x7C, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
        0xC0, 0xC0,
    ]

    /// The D-pad: 1 up, clockwise to 8 up-left, 0 for none.
    package static func hat(_ held: PadButtons) -> UInt8 {
        let h = PadReports.hat(held)
        return h == 8 ? 0 : h + 1
    }

    package static func report(for state: PadState) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: reportLength)
        r[0] = 1
        func put16(_ v: UInt16, at i: Int) { r[i] = UInt8(v & 0xFF); r[i + 1] = UInt8(v >> 8) }
        // All the way is all the way on both sides: −32767 and below is 0, 32767 is 65535, and rest is 32768.
        func stick(_ v: Int16) -> UInt16 { v <= -32767 ? 0 : UInt16(Int(v) + 32768) }
        // HID's y grows downwards; the wire's upwards.
        func down(_ v: Int16) -> Int16 { -max(-32767, v) }
        put16(stick(state.lx), at: 1)
        put16(stick(down(state.ly)), at: 3)
        put16(stick(state.rx), at: 5)
        put16(stick(down(state.ry)), at: 7)
        put16(state.lt >> 6, at: 9)
        put16(state.rt >> 6, at: 11)
        r[13] = hat(state.held)
        for (i, b) in buttonOrder.enumerated() { if let b, state.held.contains(b) { r[14 + i / 8] |= 1 << UInt8(i % 8) } }
        r[16] = state.held.contains(.share) ? 1 : 0
        return r
    }
}

/// The Xbox controller's states as it sends them on a cable, beside its Bluetooth reports in one controller (`xboxboth`).
///
/// Which way a reader takes: macOS's (XboxOneHIDServicePlugin, 27.3) looks at reports 1, 2 and 4 alone and drops every other.
/// Steam's library (SDL 3, SDL_hidapi_xboxone.c, HIDAPI_DriverXboxOne_UpdateDevice) goes by the connection: "Virtual" is no
/// Bluetooth, so it reads every report as cable packets (HIDAPI_GIP_ProcessData): a command, its options, a counter,
/// a length, then what it says. So the state goes to it as the packet 0x20, the Xbox button as 0x07.
///
/// It reads the Bluetooth report as a packet too: command 1, the left stick's x as the options and the counter, the y as the
/// length, and what is left over as more packets. So those two values move to the nearest that make it one packet for something plugged
/// into the controller, which it passes over whole (`passedOver`, `coversReport`): 0.3 % of the stick's way from its middle and
/// 0.7 % at its very end at the most, inside every game's dead zone and past every game's "all the way".
///
/// | Packet 0x20 | Field                                                                                       |
/// |-------------|---------------------------------------------------------------------------------------------|
/// | 0–3         | 0x20, options 0, the counter (never 0), the length 18                                        |
/// | 4           | Menu 0x04, View 0x08, A 0x10, B 0x20, X 0x40, Y 0x80                                          |
/// | 5           | up 0x01, down 0x02, left 0x04, right 0x08, LB 0x10, RB 0x20, L3 0x40, R3 0x80                  |
/// | 6–9         | the left trigger, the right: 0…1023 in two bytes, little endian                              |
/// | 10–17       | the left stick's x and y, the right stick's: 16 bits signed, little endian, y up               |
/// | 18          | Share                                                                                       |
package enum XboxCableReports {
    package static let stateLength = 22
    /// Some versions of the library pass over the first state after they open the controller, so after this long without one
    /// the state before goes first, and a press is never the one lost. Nothing is sent while nothing changes.
    package static let quiet = 0.25

    /// The Bluetooth descriptor, and in the same collection the two packets as reports of bytes with no meaning given.
    package static let descriptor: [UInt8] = Array(XboxReports.descriptor.dropLast()) + [
        0x06, 0x00, 0xFF, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08,              // Vendor-defined, bytes
        0x85, 0x20, 0x09, 0x20, 0x95, 0x15, 0x81, 0x02,                          //   report 0x20: 21 after its ID
        0x85, 0x07, 0x09, 0x07, 0x95, 0x05, 0x81, 0x02,                          //   report 7: 5
        0xC0,
    ]

    /// The low byte of the left stick's x as a packet's options: for something plugged into the controller (the low four bits), and
    /// no part of a long packet (0x80, 0x40) nor one to answer (0x10).
    static func passedOver(_ low: UInt8) -> Bool { low & 0x0F != 0 && low & 0xD0 == 0 }
    /// The low byte of the left stick's y as a packet's length, in one byte, past the report's end: nothing is left over.
    static func coversReport(_ low: UInt8) -> Bool { low < 0x80 && Int(low) + 4 >= XboxReports.reportLength }

    /// The value nearest to `v` whose low byte `fits`.
    static func nearest(_ v: UInt16, _ fits: (UInt8) -> Bool) -> UInt16 {
        for d in 0...256 {
            for n in [Int(v) - d, Int(v) + d] where (0...65535).contains(n) && fits(UInt8(n & 0xFF)) { return UInt16(n) }
        }
        return v
    }

    /// The Bluetooth report, its left stick moved so that a reader of cable packets passes over it.
    package static func bluetooth(for state: PadState) -> [UInt8] {
        var r = XboxReports.report(for: state)
        for (i, fits) in [(1, passedOver), (3, coversReport)] as [(Int, (UInt8) -> Bool)] {
            let v = nearest(UInt16(r[i]) | UInt16(r[i + 1]) << 8, fits)
            r[i] = UInt8(v & 0xFF); r[i + 1] = UInt8(v >> 8)
        }
        return r
    }

    /// The state as a cable's packet.
    package static func cable(for state: PadState, count: UInt8) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: stateLength)
        r[0] = 0x20; r[2] = count; r[3] = UInt8(stateLength - 4)
        let hat = PadReports.hat(state.held)
        for (b, bit) in [(PadButtons.menu, 0x04), (.view, 0x08), (.south, 0x10), (.east, 0x20), (.west, 0x40), (.north, 0x80)] as [(PadButtons, UInt8)]
            where state.held.contains(b) { r[4] |= bit }
        for (ways, bit) in [([7, 0, 1], 0x01), ([3, 4, 5], 0x02), ([5, 6, 7], 0x04), ([1, 2, 3], 0x08)] as [([UInt8], UInt8)]
            where ways.contains(hat) { r[5] |= bit }
        for (b, bit) in [(PadButtons.leftShoulder, 0x10), (.rightShoulder, 0x20), (.leftStick, 0x40), (.rightStick, 0x80)] as [(PadButtons, UInt8)]
            where state.held.contains(b) { r[5] |= bit }
        func put16(_ v: UInt16, at i: Int) { r[i] = UInt8(v & 0xFF); r[i + 1] = UInt8(v >> 8) }
        func stick(_ v: Int16) -> UInt16 { UInt16(bitPattern: max(-32767, v)) }
        put16(state.lt >> 6, at: 6)
        put16(state.rt >> 6, at: 8)
        put16(stick(state.lx), at: 10)
        put16(stick(state.ly), at: 12)
        put16(stick(state.rx), at: 14)
        put16(stick(state.ry), at: 16)
        r[18] = state.held.contains(.share) ? 1 : 0
        return r
    }

    /// The Xbox button as a cable's packet.
    package static func home(_ down: Bool, count: UInt8) -> [UInt8] { [0x07, 0x20, count, 2, down ? 1 : 0, 0x5B] }

    /// All that says `state`: the Bluetooth report, the cable's packet (after `quiet`, the one before again first), and the Xbox
    /// button's own packet when it changed.
    package static func both(for state: PadState, last: PadState, quiet: Bool, count: inout UInt8) -> [[UInt8]] {
        func next() -> UInt8 { count = count == 255 ? 1 : count + 1; return count }
        var out = [bluetooth(for: state)]
        if quiet { out.append(cable(for: last, count: next())) }
        out.append(cable(for: state, count: next()))
        let down = state.held.contains(.home)
        if down != last.held.contains(.home) { out.append(home(down, count: next())) }
        return out
    }
}

/// A DualShock 4 (054C:09CC) as it is on a cable: report 1, 64 bytes with its ID.
///
/// Both readers take it whatever its connection is called: macOS's (DualShock4HIDServicePlugin, 27.3) reads report 1 when it
/// is 64 bytes long and the connection is not "Bluetooth"; Steam's library (SDL 3, SDL_hidapi_ps4.c) takes any connection that is not
/// Bluetooth for the cable, whose report this is.
///
/// | Byte  | Field                                                                                               |
/// |-------|-----------------------------------------------------------------------------------------------------|
/// | 0     | report ID 1                                                                                         |
/// | 1–4   | the left stick's x and y, the right stick's: 0…255, 128 at rest, y down                               |
/// | 5     | the D-pad, 0 up, clockwise to 7, 8 for none; Square 0x10, Cross 0x20, Circle 0x40, Triangle 0x80       |
/// | 6     | L1, R1, L2, R2, Share, Options, L3, R3, from 0x01 up                                                  |
/// | 7     | PS 0x01, the touchpad's click 0x02, a counter in the other six bits                                   |
/// | 8–9   | L2, R2: 0…255                                                                                       |
/// | 13–24 | its turning and its weight: held still, lying flat                                                  |
/// | 30    | the battery: on a cable, full                                                                       |
/// | 33–42 | one touch message, no finger on the pad                                                             |
package enum DualShockReports {
    package static let reportLength = 64

    /// The buttons' order in the descriptor: Square, Cross, Circle, Triangle, L1, R1, L2, R2, Share, Options, L3, R3, PS, the
    /// touchpad. A button of the wire goes to the one in the same place on the controller; L2 and R2 follow the triggers. Share, which this
    /// controller has where an Xbox one has View, is View's; the wire's Share has no place.
    package static let buttonOrder: [PadButtons?] = [
        .west, .south, .east, .north, .leftShoulder, .rightShoulder, nil, nil, .view, .menu, .leftStick, .rightStick, .home, .touchpad,
    ]

    package static let descriptor: [UInt8] = [
        0x05, 0x01, 0x09, 0x05, 0xA1, 0x01, 0x85, 0x01,                          // Generic Desktop, Game Pad; report 1
        0x09, 0x30, 0x09, 0x31, 0x09, 0x32, 0x09, 0x35,                          //   X, Y, Z, Rz: the sticks
        0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x04, 0x81, 0x02,
        0x09, 0x39, 0x15, 0x00, 0x25, 0x07, 0x35, 0x00, 0x46, 0x3B, 0x01, 0x65, 0x14, 0x75, 0x04, 0x95, 0x01, 0x81, 0x42,      // the hat
        0x65, 0x00, 0x45, 0x00,                                                  //   its degrees its own alone
        0x05, 0x09, 0x19, 0x01, 0x29, 0x0E, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x0E, 0x81, 0x02,      // buttons 1–14
        0x06, 0x00, 0xFF, 0x09, 0x20, 0x75, 0x06, 0x95, 0x01, 0x25, 0x7F, 0x81, 0x02,      // the counter
        0x05, 0x01, 0x09, 0x33, 0x09, 0x34, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x02, 0x81, 0x02,      // Rx, Ry: the triggers
        0x06, 0x00, 0xFF, 0x09, 0x21, 0x95, 0x36, 0x81, 0x02,                    //   54 bytes: motion, battery, touch
        0x85, 0x05, 0x09, 0x22, 0x95, 0x1F, 0x91, 0x02,                          // report 5, out: rumble and light (taken and dropped)
        0x85, 0x02, 0x09, 0x24, 0x95, 0x24, 0xB1, 0x02,                          // feature 2: how its motion sensors are set
        0x85, 0x12, 0x09, 0x25, 0x95, 0x0F, 0xB1, 0x02,                          // feature 0x12: its address
        0xC0,
    ]

    package static func report(for state: PadState, count: UInt8) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: reportLength)
        r[0] = 1
        // −32767…32767 as 0…255, its middle 128 for y too, which HID has growing downwards.
        func stick(_ v: Int) -> UInt8 { UInt8(((max(-32767, min(32767, v)) + 32767) * 255 + 32767) / 65534) }
        r[1] = stick(Int(state.lx)); r[2] = stick(-Int(state.ly))
        r[3] = stick(Int(state.rx)); r[4] = stick(-Int(state.ry))
        r[5] = PadReports.hat(state.held)
        r[8] = UInt8(state.lt >> 8); r[9] = UInt8(state.rt >> 8)
        var bits: UInt16 = 0
        for (i, b) in buttonOrder.enumerated() { if let b, state.held.contains(b) { bits |= 1 << UInt16(i) } }
        // A real one presses L2 and R2 with the first of their way; a reader takes pressed at 0 for all the way.
        if r[8] > 0 { bits |= 1 << 6 }
        if r[9] > 0 { bits |= 1 << 7 }
        r[5] |= UInt8(bits & 0x0F) << 4
        r[6] = UInt8((bits >> 4) & 0xFF)
        r[7] = UInt8(bits >> 12) | count << 2
        r[22] = 0x20                                                             // 1 g upwards: 8192 of the sensor's
        r[30] = 0x1B
        r[33] = 1; r[35] = 0x80; r[39] = 0x80
        return r
    }

    /// Player `number`'s address, which stands for its serial number: one of those anybody may make up.
    package static func address(_ number: Int) -> [UInt8] { [0x02, 0x53, 0x69, 0x6C, 0x6C, UInt8(truncatingIfNeeded: number)] }

    package static func feature(_ id: UInt32, number: Int) -> [UInt8]? {
        switch id {
        case 0x02:
            // No drift; 540 degrees a second is 8640 each way, 1 g is 8192: the sensors a reader expects, exact.
            let values: [Int16] = [0, 0, 0, 8640, -8640, 8640, -8640, 8640, -8640, 540, 540, 8192, -8192, 8192, -8192, 8192, -8192, 0]
            return [0x02] + values.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8(truncatingIfNeeded: $0 >> 8)] }
        case 0x12:
            return [0x12] + address(number).reversed() + [0x08, 0x25, 0x00] + [UInt8](repeating: 0, count: 6)
        default: return nil
        }
    }
}
