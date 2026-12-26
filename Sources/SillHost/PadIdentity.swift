import Foundation
import StreamProtocol

/// Which controller the Mac says it has when it makes one of a device's (docs/game-controller-plan.md §3b).
///
/// Noah, 2026-12-23: "Yes, identify as an Xbox controller (called Sill controller)". So it is `xbox`, an Xbox Wireless
/// Controller of the Series X|S as it is over Bluetooth: its vendor and product, its version, its report descriptor and
/// its reports (`XboxReports`), all of the one controller, because what knows the identity reads the bytes that
/// controller sends without looking at what the descriptor says. Only the name is Sill's own.
///
/// `plain` is the controller of Sill's own (PadReports) the Mac made until then, kept to compare:
/// `defaults write me.saffer.sill.mac SillControllerIdentity plain`, read as a controller is made.
package enum PadIdentity: String, CaseIterable {
    case xbox, plain

    package static let key = "SillControllerIdentity"
    /// Noah's words. macOS's Game Controller framework, System Settings and browsers show it; a launcher or a game that goes
    /// by a list of its own says that list's name for the vendor and product instead.
    package static let product = "Sill controller"
    package static let manufacturer = "Sill"

    /// What the defaults key says; anything but `plain` is the Xbox controller.
    package init(setting: String?) { self = setting == "plain" ? .plain : .xbox }

    package var vendorID: Int { self == .xbox ? 0x045E : PadReports.vendorID }
    package var productID: Int { self == .xbox ? 0x0B13 : PadReports.productID }
    /// The Xbox controller's firmware 5.23: one of the versions that game libraries' lists have a map of buttons for.
    package var version: Int { self == .xbox ? 0x0517 : PadReports.version }
    /// How macOS names this controller's connection. It has to be Bluetooth's: this product has no other, macOS's reader for
    /// it turns "USB" away, and game libraries take a controller of this product whose transport is not Bluetooth for
    /// one on a cable, which speaks another protocol, and would find no button in its reports.
    package var transport: String { self == .xbox ? "Bluetooth Low Energy" : PadReports.transport }
    package var descriptor: [UInt8] { self == .xbox ? XboxReports.descriptor : PadReports.descriptor }

    package func report(for state: PadState) -> [UInt8] {
        self == .xbox ? XboxReports.report(for: state) : PadReports.report(for: state)
    }

    /// The D-pad as the report has it, for the log.
    package func hat(_ held: PadButtons) -> UInt8 { self == .xbox ? XboxReports.hat(held) : PadReports.hat(held) }

    /// Where `button` is on the report, for the log; nil for one this controller does not have.
    package func place(_ button: PadButtons) -> String? {
        if self == .xbox, button == .share { return "Record" }
        let order = self == .xbox ? XboxReports.buttonOrder : PadReports.buttonOrder
        return order.firstIndex(of: button).map { "button \($0 + 1)" }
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
/// Checked by Tests/checks/gamepad-host against four readers written out from what each really does: macOS's own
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
