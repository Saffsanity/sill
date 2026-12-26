import StreamProtocol

/// A device's own line in this Mac's log (ClientStats.note): what happened on the iPhone or iPad that the Mac cannot see and a
/// person can send, such as why Full Screen hid nothing (issue #472). A paired device's alone, one clean line of at most
/// `limit` characters, and nothing here acts on it.
///
/// Pure; Tests/checks/device-note.
enum DeviceNote {
    static let limit = 200

    /// The line; nil for no note, for one with nothing to read in it, and from a device that is not paired. `device`: its
    /// name as the log has it.
    static func line(_ note: String?, device: String, paired: Bool) -> String? {
        guard paired, let note else { return nil }
        let text = SafeText.label(note, limit: limit)
        return text.isEmpty ? nil : "client \(device) says: \(text)"
    }
}
