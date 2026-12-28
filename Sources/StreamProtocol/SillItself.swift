/// Sill for Mac's own name among a Mac's apps, for both sides: a device never offers it as an app to open, and a Mac never opens
/// or moves it because a device asked (OwnApp in the host). Sill is what sends the picture: its windows are left out of it, so
/// there is nothing of Sill's a device could be shown.
public enum SillItself {
    /// Sill.app's bundle ID, the same since the first public build. The widgets' extension has a copy (QuickOpen).
    public static let bundleID = "me.saffer.sill.mac"

    /// Launch Services takes a bundle ID in either case, so this does.
    public static func isIt(_ bundleID: String) -> Bool { bundleID.lowercased() == Self.bundleID }
}
