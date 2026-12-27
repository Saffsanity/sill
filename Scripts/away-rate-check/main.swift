import Foundation

// TEST ONLY (live.py): the rate this device's own rule asks for, printed for a gate's test client to send in its viewport.
//   rate SCREEN low|full home|address|vpn|internet on|off
// Compiled with iOSClient's StreamFrameRate.swift and RemoteRoute.swift and StreamProtocol's StreamRate.swift and
// HostSettings.swift: the app's files as they are.
let a = CommandLine.arguments
guard a.count == 5, let screen = Int(a[1]) else { print("usage: rate SCREEN low|full home|address|vpn|internet on|off"); exit(2) }
let routes: [String: RemoteRoute?] = ["home": .some(nil), "address": .address, "vpn": .vpn("Tailscale"), "internet": .internet]
guard let route = routes[a[3]] else { exit(2) }
print(StreamFrameRate.wanted(screenMaximum: screen, lowPowerMode: a[2] == "low", route: route, highFrameRateAway: a[4] == "on"))
