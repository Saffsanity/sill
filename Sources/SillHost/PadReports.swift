import Foundation
import StreamProtocol

/// The game controller the Mac makes of a device's (docs/game-controller-plan.md §7.1): who it says it is, its HID
/// report descriptor, and the input report for each state. Pure; checked against a small descriptor reader of the
/// check's own (Tests/checks/pad-reports), so every report fits its descriptor and reads back as the state it came
/// from. VirtualPads hands these to IOHIDUserDevice.
///
/// Generation 1 is one identity, a plain HID game pad written from the HID Usage Tables (Generic Desktop, Game Pad),
/// under pid.codes' test vendor and product, never another company's IDs: which identity the most readers take
/// (game launchers, browsers, Apple's Game Controller framework) is the plan's E2, measured on a Mac that carries the
/// entitlement, and decision 4 is Noah's. Input only: rumble is generation 2.
///
/// Report 1, 17 bytes with its ID:
///
/// | Byte  | Field                                                                                            |
/// |-------|--------------------------------------------------------------------------------------------------|
/// | 0     | report ID 1                                                                                      |
/// | 1–3   | buttons 1–18 (`buttonOrder`), then 6 bits of padding                                             |
/// | 4     | the D-pad as a hat switch, 0 up, clockwise to 7, 8 (outside its range) for none; 4 bits padding  |
/// | 5–12  | X, Y (the left stick), Rx, Ry (the right), signed 16-bit little endian, −32767…32767, y down     |
/// | 13–16 | Z (the left trigger), Rz (the right), 16-bit little endian, 0…65535                              |
package enum PadReports {
    /// The identity: pid.codes (vendor 0x1209), its test product 0x0001 (decision 4 replaces it).
    package static let vendorID = 0x1209
    package static let productID = 0x0001
    package static let product = "Sill Controller"
    package static let manufacturer = "Sill"
    package static let transport = "Virtual"
    package static let reportID: UInt8 = 1
    package static let reportLength = 17

    /// The buttons in their order on the report (button 1 first). The D-pad is the hat, not buttons.
    package static let buttonOrder: [PadButtons] = [
        .south, .east, .west, .north, .leftShoulder, .rightShoulder, .leftStick, .rightStick,
        .menu, .view, .home, .share, .paddle1, .paddle2, .paddle3, .paddle4, .touchpad, .mute,
    ]

    /// The report descriptor (HID 1.11's short items).
    package static let descriptor: [UInt8] = [
        0x05, 0x01,                    // Usage Page (Generic Desktop)
        0x09, 0x05,                    // Usage (Game Pad)
        0xA1, 0x01,                    // Collection (Application)
        0x85, reportID,                //   Report ID (1)
        // Buttons 1–18, then 6 bits of padding
        0x05, 0x09,                    //   Usage Page (Button)
        0x19, 0x01,                    //   Usage Minimum (1)
        0x29, 0x12,                    //   Usage Maximum (18)
        0x15, 0x00,                    //   Logical Minimum (0)
        0x25, 0x01,                    //   Logical Maximum (1)
        0x75, 0x01,                    //   Report Size (1)
        0x95, 0x12,                    //   Report Count (18)
        0x81, 0x02,                    //   Input (Data, Variable, Absolute)
        0x75, 0x06,                    //   Report Size (6)
        0x95, 0x01,                    //   Report Count (1)
        0x81, 0x03,                    //   Input (Constant)
        // The hat, then 4 bits of padding
        0x05, 0x01,                    //   Usage Page (Generic Desktop)
        0x09, 0x39,                    //   Usage (Hat Switch)
        0x15, 0x00,                    //   Logical Minimum (0)
        0x25, 0x07,                    //   Logical Maximum (7)
        0x35, 0x00,                    //   Physical Minimum (0)
        0x46, 0x3B, 0x01,              //   Physical Maximum (315)
        0x65, 0x14,                    //   Unit (Degrees)
        0x75, 0x04,                    //   Report Size (4)
        0x95, 0x01,                    //   Report Count (1)
        0x81, 0x42,                    //   Input (Data, Variable, Absolute, Null State)
        0x65, 0x00,                    //   Unit (None)
        0x75, 0x04,                    //   Report Size (4)
        0x95, 0x01,                    //   Report Count (1)
        0x81, 0x03,                    //   Input (Constant)
        // The sticks
        0x09, 0x30,                    //   Usage (X)
        0x09, 0x31,                    //   Usage (Y)
        0x09, 0x33,                    //   Usage (Rx)
        0x09, 0x34,                    //   Usage (Ry)
        0x16, 0x01, 0x80,              //   Logical Minimum (−32767)
        0x26, 0xFF, 0x7F,              //   Logical Maximum (32767)
        0x75, 0x10,                    //   Report Size (16)
        0x95, 0x04,                    //   Report Count (4)
        0x81, 0x02,                    //   Input (Data, Variable, Absolute)
        // The triggers
        0x09, 0x32,                    //   Usage (Z)
        0x09, 0x35,                    //   Usage (Rz)
        0x15, 0x00,                    //   Logical Minimum (0)
        0x27, 0xFF, 0xFF, 0x00, 0x00,  //   Logical Maximum (65535)
        0x75, 0x10,                    //   Report Size (16)
        0x95, 0x02,                    //   Report Count (2)
        0x81, 0x02,                    //   Input (Data, Variable, Absolute)
        0xC0,                          // End Collection
    ]

    /// The hat's value for the D-pad: 0 up, clockwise to 7 up-left, 8 for none. Two opposite directions cancel.
    package static func hat(_ held: PadButtons) -> UInt8 {
        let up = held.contains(.up) && !held.contains(.down), down = held.contains(.down) && !held.contains(.up)
        let left = held.contains(.left) && !held.contains(.right), right = held.contains(.right) && !held.contains(.left)
        switch (up, right, down, left) {
        case (true, false, false, false): return 0
        case (true, true, false, false): return 1
        case (false, true, false, false): return 2
        case (false, true, true, false): return 3
        case (false, false, true, false): return 4
        case (false, false, true, true): return 5
        case (false, false, false, true): return 6
        case (true, false, false, true): return 7
        default: return 8
        }
    }

    /// The input report for `state`: what the game's controller reads. `tapped` is not in it (the policy turned
    /// taps into reports of their own).
    package static func report(for state: PadState) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: reportLength)
        r[0] = reportID
        var bits: UInt32 = 0
        for (i, b) in buttonOrder.enumerated() where state.held.contains(b) { bits |= 1 << UInt32(i) }
        r[1] = UInt8(bits & 0xFF); r[2] = UInt8((bits >> 8) & 0xFF); r[3] = UInt8((bits >> 16) & 0x03)
        r[4] = hat(state.held)
        func put16(_ v: UInt16, at i: Int) { r[i] = UInt8(v & 0xFF); r[i + 1] = UInt8(v >> 8) }
        // HID's y grows downwards; the wire's upwards.
        func signed(_ v: Int16) -> UInt16 { UInt16(bitPattern: max(-32767, v)) }
        func flipped(_ v: Int16) -> UInt16 { UInt16(bitPattern: -max(-32767, v)) }
        put16(signed(state.lx), at: 5)
        put16(flipped(state.ly), at: 7)
        put16(signed(state.rx), at: 9)
        put16(flipped(state.ry), at: 11)
        put16(state.lt, at: 13)
        put16(state.rt, at: 15)
        return r
    }

    /// TEST ONLY: a report as one line of hex (SILL_TEST_PADS=log).
    package static func hex(_ report: [UInt8]) -> String { report.map { String(format: "%02x", $0) }.joined() }
}
