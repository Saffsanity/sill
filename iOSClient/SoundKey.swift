import Foundation

/// Sound in the key row, right after shift, beside Mic, Camera and Flip (PhoneKeyRow.Toggle.sound; Noah, 2026-12-27: "Can we
/// add a sound icon to the menu bar?", then "For the sound key, your pick of C. I think we should go with C."): a tap mutes this
/// device alone (`StreamClient.soundMuted`), press and hold opens a menu with that and with Send Audio, the Mac's switch for every
/// connected device (`HostSettingsChange.sendAudio`). Settings has the same two, and the key and the switches always agree.
///
/// Blue while this device plays the Mac's sound; grey with a slash while it is muted, or while Send Audio is off; orange while
/// Send Audio is on and the Mac says why no sound comes (kind 16's `audioNote`). There a tap opens Settings at Send Audio, where
/// the reason is, and never asks the Mac again by itself: a start of the sound that macOS leaves unanswered can hold up the
/// picture too (issue #706), so another try is the person's own choice, Send Audio off and on.
///
/// Nothing here is new on the wire: Send Audio goes as Settings sends it (kind 17), and every device hears of it in kind 16. A
/// Mac too old to have sound says nothing of Send Audio, and there is no key.
///
/// Pure: checked by Tests/checks/sound-key. ShareKeys reads and taps it, KeyRow draws it.
enum SoundKey {
    /// Sound Key, this device's switch (Settings › Bar and Keys › Keys): the key itself, on unless turned off. It turns
    /// no sound on or off. Never sent.
    static let switchKey = "Sill.soundKey"
    static let defaultOn = true

    /// What the key says.
    enum State: Equatable, CaseIterable {
        /// This device plays the Mac's sound.
        case on
        /// Send Audio is on, and this device is muted: by the key, in Settings, or as its headphones came out.
        case muted
        /// Send Audio is off: no device hears the Mac.
        case off
        /// Send Audio is on, and the Mac says why no sound comes.
        case failed
    }

    /// The key's state, nil for no key: `sendAudio` is the Mac's Send Audio, nil from a Mac without sound. Off for every device
    /// comes before this device's own mute, and that before the Mac's `note`, which is nothing to a person who wants no sound.
    static func state(sendAudio: Bool?, muted: Bool, note: String?) -> State? {
        guard let sendAudio else { return nil }
        if !sendAudio { return .off }
        if muted { return .muted }
        return note == nil ? .on : .failed
    }

    /// What a tap does.
    enum Tap: Equatable {
        /// This device muted, or not.
        case mute, unmute
        /// Send Audio on for every device, and this one not muted, so that one tap always brings the sound.
        case turnOn
        /// Settings at Send Audio.
        case openSettings
    }

    static func tap(_ state: State) -> Tap {
        switch state {
        case .on: return .mute
        case .muted: return .unmute
        case .off: return .turnOn
        case .failed: return .openSettings
        }
    }

    /// How it is drawn: lit as a latched modifier is, grey, or orange.
    enum Look: Equatable { case lit, plain, warning }

    static func look(_ state: State) -> Look {
        switch state {
        case .on: return .lit
        case .muted, .off: return .plain
        case .failed: return .warning
        }
    }

    static func symbol(_ state: State) -> String {
        switch state {
        case .on: return "speaker.wave.2.fill"
        case .muted, .off: return "speaker.slash"
        case .failed: return "speaker.badge.exclamationmark"
        }
    }

    /// The menu's symbols: Mute's, then Send Audio's.
    static let muteSymbol = "speaker.slash", sendSymbol = "speaker.wave.2"

    /// Whether the line that the sound is off for every device shows here (`Copy.offForAll`): Send Audio went from on to off on
    /// this connection (`before` is nil at its first word), and this device did not ask for it (`asked`: its own pick waits for
    /// its answer). Who did is not known: another device, or the Mac itself.
    static func tellsOff(before: Bool?, after: Bool?, asked: Bool) -> Bool {
        before == true && after == false && !asked
    }

    /// How long that line shows.
    static let noticeSeconds: Double = 4

    enum Copy {
        /// The switch in Settings, and the line under it.
        static let title = String(localized: "Sound Key")
        static func footnote(device: String) -> String {
            String(localized: "Tap Sound to mute just this \(device). Hold it to turn Send Audio on or off for every device.")
        }
        /// The word on the key.
        static func word(_ state: State) -> String { state == .muted ? String(localized: "Muted") : String(localized: "Sound") }
        /// The menu: this device's, then the Mac's.
        static func mute(device: String) -> String { String(localized: "Mute This \(device)") }
        static let send = String(localized: "Send Audio")
        static let sendUnder = String(localized: "On every connected device")
        /// On the other devices, over the picture.
        static let offForAll = String(localized: "Sound is off for every device")

        /// VoiceOver: the key's name, its state, and its action for Send Audio.
        static func label(mac: String) -> String { String(localized: "Sound from \(mac)") }
        /// `note`: the Mac's own sentence, said whole, since other things than macOS's silence can keep the sound away.
        static func spoken(_ state: State, note: String?, device: String) -> String {
            switch state {
            case .on: return String(localized: "On")
            case .muted: return String(localized: "Muted on this \(device)")
            case .off: return String(localized: "Off for every device")
            case .failed: return String(localized: "No sound.") + sentenceGap + (note ?? "")
            }
        }
        static func sendAction(on: Bool) -> String {
            on ? String(localized: "Turn off Send Audio for every device") : String(localized: "Turn on Send Audio for every device")
        }
    }
}

/// Between two sentences joined into one: a space in English; nothing in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
