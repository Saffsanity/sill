import Foundation
import StreamProtocol

/// F1 to F12 on Sill's own keys, with the icons an Apple keyboard has on them (issue #297: "Each key shows the icon from the
/// Mac keyboard … so it's clear what it does").
///
/// A tap does what the icon shows, as the key does on the Mac's own keyboard: brightness, Mission Control, Spotlight,
/// dictation, Do Not Disturb, the media keys, the volume (`SpecialKey`, one press, with what is latched). A finger held on
/// the cap for `FunctionCaps.holdSeconds` presses the F key itself, down until the finger lifts, so the Mac repeats it as it
/// repeats any held key. Standard Function Keys (`standardKey`, off unless turned on: the Mac's own "Use F1, F2, etc. keys as
/// standard function keys") turns the two around, for apps that use F1 to F12. A Mac that does not say it takes the icons'
/// presses (`WindowList.specialKeys`: before 0.7.1, or locked) gets the plain F key, down from the touch to the release, as
/// escape's cap has it.
///
/// Pure: Foundation, StreamProtocol and KeyChords.swift only, checked with swiftc (Tests/checks/function-keys).
enum FunctionKey: Int, CaseIterable, Hashable {
    case f1 = 1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12

    /// Its cap's second line: "F5".
    var name: String { "F\(rawValue)" }
    /// The F key itself: USB HID usages 0x3A to 0x45.
    var usage: UInt16 { 0x39 + UInt16(rawValue) }

    /// What its icon shows, as Apple's keyboards have had it since 2021 (a Mac14,9's own FnFunctionUsageMap).
    var special: SpecialKey {
        switch self {
        case .f1: return .brightnessDown
        case .f2: return .brightnessUp
        case .f3: return .missionControl
        case .f4: return .spotlight
        case .f5: return .dictation
        case .f6: return .doNotDisturb
        case .f7: return .rewind
        case .f8: return .playPause
        case .f9: return .fastForward
        case .f10: return .mute
        case .f11: return .volumeDown
        case .f12: return .volumeUp
        }
    }

    /// The icon, an SF Symbol.
    var symbol: String {
        switch self {
        case .f1: return "sun.min"
        case .f2: return "sun.max"
        case .f3: return "rectangle.3.group"
        case .f4: return "magnifyingglass"
        case .f5: return "mic"
        case .f6: return "moon"
        case .f7: return "backward"
        case .f8: return "playpause"
        case .f9: return "forward"
        case .f10: return "speaker.slash"
        case .f11: return "speaker.wave.1"
        case .f12: return "speaker.wave.3"
        }
    }

    /// What the icon does, in words: VoiceOver's.
    var action: String {
        switch self {
        case .f1: return String(localized: "Brightness down")
        case .f2: return String(localized: "Brightness up")
        case .f3: return String(localized: "Mission Control")
        case .f4: return String(localized: "Spotlight")
        case .f5: return String(localized: "Dictation on the Mac")
        case .f6: return String(localized: "Do Not Disturb")
        case .f7: return String(localized: "Rewind")
        case .f8: return String(localized: "Play or pause")
        case .f9: return String(localized: "Fast forward")
        case .f10: return String(localized: "Mute (function key)", defaultValue: "Mute", comment: "What F10 does, for VoiceOver, beside Volume down and Volume up")
        case .f11: return String(localized: "Volume down")
        case .f12: return String(localized: "Volume up")
        }
    }

    /// Standard Function Keys, this device's switch (Settings › Keyboard and Dictation › Keys, under Function Keys): off
    /// unless turned on, never sent.
    static let standardKey = "Sill.standardFunctionKeys"
    static let standardDefault = false

    /// The two things a cap can press.
    enum Press: Equatable { case icon, key }

    /// What a tap presses, and what a hold does, nil where there is no second thing: a Mac that does not take the icons'
    /// presses has only the F key, held as long as the finger is.
    static func presses(macTakes: Bool, standard: Bool) -> (tap: Press, hold: Press?) {
        guard macTakes else { return (.key, nil) }
        return standard ? (.key, .icon) : (.icon, .key)
    }

    /// The words of the caps for VoiceOver: what a tap presses first, the other as the cap's own action.
    func label(tap: Press) -> String { tap == .icon ? "\(action), \(name)" : "\(name), \(action)" }
    /// The accessibility action for what a hold presses: "Press F5", or "Press Dictation on the Mac".
    func otherAction(_ hold: Press) -> String { "Press " + (hold == .key ? name : action) }
}

/// The function caps under fingers, for a Mac that takes the icons' presses: a tap sends its press as the finger lifts, a
/// finger still on the cap after `holdSeconds` the other one, at once: the F key goes down then and comes up as the finger
/// leaves, an icon is pressed once. Each cap on its own, as each finger is; what is latched rides the press and is spent by
/// it, as by any key's (`KeyChord`). An action with no touch (VoiceOver, Switch Control, Voice Control, a keyboard), and one
/// where the caps do not hold (the accessibility text sizes, whose long press is a look), is the tap.
struct FunctionCaps {
    /// How long a finger stays on a cap before it is a hold: iOS's own long press, and long enough for an unhurried tap.
    static let holdSeconds = 0.5

    /// A finger's press on a cap whose action has not come: which touch it is (the hold's timer names it), when the finger
    /// left (nil while it is on it), and whether it was a hold.
    private struct Touch { var id: Int; var endedAt: Double?; var held: Bool }
    private var touches: [FunctionKey: Touch] = [:]
    private var lastID = 0
    /// The F keys a hold has down on the Mac, each with the modifiers it went down with.
    private(set) var down: [FunctionKey: KeyModifiers] = [:]

    /// One press of `press` with `latched`, down and up.
    static func press(_ key: FunctionKey, _ press: FunctionKey.Press, latched: KeyModifiers) -> [InputEvent] {
        switch press {
        case .key: return KeyChord.press(key.usage, with: latched)
        case .icon:
            return KeyChord.modifiersDown(latched) + [.specialKey(name: key.special.rawValue, modifiers: latched.rawValue)]
                + KeyChord.modifiersUp(latched)
        }
    }

    /// A finger landed on `key`'s cap: the touch its hold's timer, started now, is for.
    mutating func touchDown(_ key: FunctionKey) -> Int {
        lastID += 1
        touches[key] = Touch(id: lastID, endedAt: nil, held: false)
        return lastID
    }

    /// The timer for touch `id` on `key`'s cap is up: what goes to the Mac for the hold, or nil when that finger has left the
    /// cap (or it held already).
    mutating func holdElapsed(_ key: FunctionKey, touch id: Int, press: FunctionKey.Press, latched: KeyModifiers) -> [InputEvent]? {
        guard var touch = touches[key], touch.id == id, touch.endedAt == nil, !touch.held else { return nil }
        touch.held = true
        touches[key] = touch
        guard press == .key else { return Self.press(key, press, latched: latched) }
        down[key] = latched
        return KeyChord.down(key.usage, with: latched)
    }

    /// The finger left `key`'s cap at `time` (systemUptime): lifted, slid off (the row slides), or cancelled. The up of the F
    /// key its hold had down.
    mutating func touchUp(_ key: FunctionKey, at time: Double) -> [InputEvent] {
        if touches[key]?.endedAt == nil { touches[key]?.endedAt = time }
        return letGo(key)
    }

    /// `key`'s cap's action at `time`: a tap's press, or nothing after a hold, whose own action its Button sends as the finger
    /// lifts, just before or just after the press ends (within `HeldCap.actionWindow`), with the up of a key still down.
    mutating func activated(_ key: FunctionKey, press: FunctionKey.Press, latched: KeyModifiers, at time: Double) -> [InputEvent] {
        if let touch = touches.removeValue(forKey: key), touch.held, time - (touch.endedAt ?? time) <= HeldCap.actionWindow {
            return letGo(key)
        }
        return Self.press(key, press, latched: latched)
    }

    /// The row left the screen, or hid under another: no hold goes on, and every F key held comes up.
    mutating func releaseAll() -> [InputEvent] {
        touches = [:]
        return down.keys.sorted { $0.rawValue < $1.rawValue }.flatMap { letGo($0) }
    }

    /// Whether what a cap sent used what is latched: anything but the ups after a hold.
    static func spendsLatch(_ events: [InputEvent]) -> Bool {
        events.contains {
            switch $0 {
            case .specialKey, .key(_, true, _): return true
            default: return false
            }
        }
    }

    private mutating func letGo(_ key: FunctionKey) -> [InputEvent] {
        guard let modifiers = down.removeValue(forKey: key) else { return [] }
        return KeyChord.up(key.usage, with: modifiers)
    }
}

extension FunctionKey {
    /// The words of Settings › Keyboard and Dictation › Keys.
    enum Copy {
        static let title = String(localized: "Function Keys")
        static let standardTitle = String(localized: "Standard Function Keys")
        /// Under the switch, or both: what it adds, and, once it is on, what a tap and a hold do with this Mac.
        static func footnote(on: Bool, macTakes: Bool, standard: Bool, mac: String) -> String {
            let adds = String(localized: "Adds F1 to F12 to the key row, with a Mac keyboard’s icons. Swipe the row to reach them.")
            guard on else { return adds }
            guard macTakes else { return adds + sentenceGap + String(localized: "They press the plain F keys until you update Sill on \(mac).") }
            return adds + (standard ? sentenceGap + String(localized: "A tap presses the F key itself. Touch and hold for what the icon shows.")
                                    : sentenceGap + String(localized: "A tap does what the icon shows. Touch and hold for the F key itself."))
        }
    }
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
