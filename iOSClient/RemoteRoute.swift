/// A remote session's way in, from the winning address and the path it took.
enum RemoteRoute: Equatable {
    /// The path went through a tunnel: the VPN's service name when the address carried one.
    case vpn(String?)
    /// An internet-kind address (a port forward).
    case internet
    /// Anything else: an address reached directly (the tests' 127.0.0.1, a LAN address).
    case address

    /// Through a VPN or over the internet this device asks for at most 60 fps (docs/remote-bundle-plan.md §7.6)
    /// unless its High Frame Rate Away is on (`StreamFrameRate.wanted`): half the data of a 120 fps stream, on the
    /// link that is usually the slow part. By address (a LAN address, the tests' loopback) runs as at home.
    var capsFrameRateByDefault: Bool { self != .address }

    /// "through Tailscale", "through your VPN", "over the internet", "by address".
    var phrase: String {
        switch self {
        case .vpn(let name?): return String(localized: "through \(name)")
        case .vpn(nil): return String(localized: "through your VPN")
        case .internet: return String(localized: "over the internet")
        case .address: return String(localized: "by address")
        }
    }

    /// What `SavedMac.lastRoute` keeps: "Tailscale", "your VPN", "the internet", "by address".
    var saved: String {
        switch self {
        case .vpn(let name?): return name
        case .vpn(nil): return "your VPN"
        case .internet: return "the internet"
        case .address: return "by address"
        }
    }
}
