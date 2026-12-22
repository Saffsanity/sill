/// Windows as another program listed them, by ID: the first of two that have one. macOS lists the Mac's windows for Sill for
/// Mac, and a Mac lists them for a device; `Dictionary(uniqueKeysWithValues:)` ends the program at the second of two (issue
/// #380's search for what could end Sill as this Mac's displays change; nobody has seen it happen).
///
/// Pure; Tests/checks/catalog-windows.
public enum WindowsByID {
    public static func first<Window>(_ windows: [Window], id: (Window) -> UInt32) -> [UInt32: Window] {
        Dictionary(windows.map { (id($0), $0) }, uniquingKeysWith: { first, _ in first })
    }
}
