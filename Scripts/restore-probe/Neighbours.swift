import ApplicationServices
import CoreGraphics

// TEST ONLY. The calls WindowSizer.swift makes into WindowCatalog.swift and AppWindows.swift, for the two harnesses
// that compile it without the catalog and all it brings (Scripts/restore-probe/run.sh, and Scripts/menu-check/build.sh's
// `close`). The first two answer as the catalog's own do; no harness here has a window in the Dock.
enum WindowCatalog {
    static func onlineDisplayIDs() -> [UInt32] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    static func role(of id: CGDirectDisplayID, madeByStage: Bool) -> DesktopDisplays.Role {
        DesktopDisplays.role(vendor: CGDisplayVendorNumber(id), product: CGDisplayModelNumber(id), madeByStage: madeByStage)
    }
}

extension WindowSizer {
    nonisolated static func minimizedWindows(of app: AXUIElement) -> [AXUIElement] { [] }
    nonisolated static func isInDock(_ id: CGWindowID) -> Bool { false }
}
