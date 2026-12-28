import Foundation

/// The symbol that stands for an iPhone or an iPad wherever Sill shows one, on the device and on the Mac (Noah, 2026-12-27: "Make sure
/// you look at all of the other device types and ensure that they are accurate as well."): Apple's own for that device's front, so an
/// iPhone SE has its Home button, an iPhone 14 its notch, and an iPhone Duo is one.
///
/// From the model identifier, which every description of a device carries ("iPhone (iPhone19,4)", "iPad16,2 simulator"), never from a
/// name. A model of later years, or none, is Apple's plain iPhone or iPad. Pure: Tests/checks/names.
public enum DeviceSymbol {
    public enum Front: Equatable, Sendable { case homeButton, notch, island, duo, padHomeButton, pad }

    /// The front of a model, by the first identifier in `text`; nil for one not known here.
    public static func front(_ text: String?) -> Front? {
        guard let text, let match = text.firstMatch(of: #/(iPhone|iPad)([0-9]{1,3}),([0-9]{1,3})/#),
              let major = Int(match.2), let minor = Int(match.3) else { return nil }
        if match.1 == "iPad" {
            // The 6th to the 9th generation, the 10.5-inch and the second 12.9-inch Pro; the 5th mini and the 3rd Air among the 11s.
            switch major {
            case ...7, 11, 12: return .padHomeButton
            case 8, 13...17: return .pad
            default: return nil
            }
        }
        switch (major, minor) {
        case (19, 4): return .duo
        case (...10, _), (12, 8), (14, 6): return .homeButton
        // The iPhone 14 and 14 Plus, then the 16e and the 17e.
        case (11...14, _), (17, 5), (18, 5): return .notch
        case (15...17, _), (18, 1...4), (19, 2...3): return .island
        default: return nil
        }
    }

    /// The symbol's name. `word`, what the device calls itself, decides for a model not known here. `open`: the iPhone Duo open,
    /// turned on its side. The Duo has a symbol of its own from iOS and macOS 27.2 on.
    public static func name(model: String?, word: String, open: Bool = false) -> String {
        switch front(model ?? word) {
        case .homeButton: return "iphone.gen1"
        case .notch: return "iphone.gen2"
        case .island: return "iphone.gen3"
        case .duo:
            if #available(iOS 27.2, macOS 27.2, *) { return open ? "iphone.duo.open.portrait" : "iphone.duo" }
            return "iphone"
        case .padHomeButton: return "ipad.gen1"
        case .pad: return "ipad.gen2"
        case nil: return (model ?? word).localizedCaseInsensitiveContains("iphone") ? "iphone" : "ipad"
        }
    }
}
