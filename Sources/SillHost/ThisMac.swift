import Foundation
import IOKit
import StreamProtocol
import UniformTypeIdentifiers

/// What this Mac is, for the devices to draw it by (MacKind, kind 18): read once, from macOS's own records. No permission
/// is asked for, and nothing of it names this Mac among others: no serial number, no identifier of its own.
enum ThisMac {
    /// "macmini", "macbookpro" and so on; nil when macOS does not say.
    static let kind: String? = kind(model: StreamCoordinator.macModel, productName: productName)

    /// The kind of a model, asked of macOS's own table of Apple's devices first (MacKind.said).
    static func kind(model: String?, productName: String?) -> String? {
        let type = model.flatMap { UTType(tag: $0, tagClass: UTTagClass(rawValue: "com.apple.device-model-code"), conformingTo: nil) }
        return MacKind.said(conforms: { name in
            guard let type, let family = UTType(name) else { return false }
            return type.conforms(to: family)
        }, productName: productName, model: model)
    }

    /// "MacBook Pro (14-inch, 2023)": the firmware's own name for the product, on Apple silicon.
    private static var productName: String? {
        let product = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        guard product != 0 else { return nil }
        defer { IOObjectRelease(product) }
        guard let data = IORegistryEntryCreateCFProperty(product, "product-name" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Data else { return nil }
        return String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
    }
}
