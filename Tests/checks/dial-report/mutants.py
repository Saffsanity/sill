"""DialReport.swift's mutants (issue #525): each must compile and make dial-report/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "iOSClient/DialReport.swift"
TELLS = "case .refused, .vpnOff, .nameNotFound, .localNetwork, .notSill, .noAnswer: return true\n        case .wrongMac, .revoked, .remoteOff, .busy, .noAddress: return false"
OVER = 'if way.cellular { over = "over cellular" } else if way.wifi { over = "over Wi\\u{2011}Fi" } else if way.wired { over = "over a wired network" } else { return nil }'
M = [
    ("a refusal says no way", F, TELLS, TELLS.replace("case .refused, .vpnOff", "case .vpnOff").replace("case .wrongMac,", "case .refused, .wrongMac,")),
    ("another key says a way", F, TELLS, TELLS.replace("case .refused,", "case .wrongMac, .refused,").replace("case .wrongMac, .revoked", "case .revoked")),
    ("the line of the first address", F, "attempts.first(where: { $0.candidate == candidate }) ?? attempts.last", "attempts.first"),
    ("the line of the last address", F, "attempts.first(where: { $0.candidate == candidate }) ?? attempts.last", "attempts.last"),
    ("no line for an address it never tried", F, "attempts.first(where: { $0.candidate == candidate }) ?? attempts.last", "attempts.first(where: { $0.candidate == candidate })"),
    ("a closed way says nothing", F, "if let closed = way.closed { return Self.words(closed, device: device) }\n", "if way.closed != nil { return nil }\n"),
    ("a line for a way without words", F, "guard let how = Self.words(way, to: told.candidate) else { return nil }", 'let how = Self.words(way, to: told.candidate) ?? "somehow"'),
    ("the line names the kind, not the address", F, 'return "Sill tried \\(told.candidate.display) \\(how)."', 'return "Sill tried \\(Self.kind(told.candidate)) \\(how)."'),
    ("a tunnel over cellular is cellular", F, 'if way.tunnel { return "through your VPN" }', 'if way.tunnel, !way.cellular { return "through your VPN" }'),
    ("the tunnel not seen", F, 'if way.tunnel { return "through your VPN" }\n', ""),
    ("not through your VPN never said (0.7.0's silence)", F, 'return isVPN(candidate) ? "\\(over), not through your VPN" : over', "return over"),
    ("not through your VPN said of every address", F, 'return isVPN(candidate) ? "\\(over), not through your VPN" : over', 'return "\\(over), not through your VPN"'),
    ("Wi-Fi before cellular", F, OVER, 'if way.wifi { over = "over Wi\\u{2011}Fi" } else if way.cellular { over = "over cellular" } else if way.wired { over = "over a wired network" } else { return nil }'),
    ("a wired way without words", F, OVER, 'if way.cellular { over = "over cellular" } else if way.wifi { over = "over Wi\\u{2011}Fi" } else { return nil }'),
    ("only Tailscale is a VPN", F, "c.kind == MacAddress.vpn || RemoteDialPolicy.isVPNAddress(c.host)\n", "RemoteDialPolicy.isVPNAddress(c.host)\n"),
    ("the address in the report", F, "\\(i + 1). \\(Self.kind(a.candidate)):", "\\(i + 1). \\(a.candidate.display):"),
    ("the VPN's own name in the report", F, 'whose = "VPN" }', "whose = c.via }"),
    ("the goodbye's words in the report", F, 'case .goodbye: return "the Mac said goodbye"', 'case .goodbye(let why): return "the Mac said \\(why)"'),
    ("addresses numbered from 0", F, '"\\(i + 1). ', '"\\(i). '),
    ("whole seconds", F, 'String(format: "%.1f", max(0, a.seconds))', 'String(format: "%.0f", max(0, a.seconds))'),
    ("nothing tried goes unsaid", F, 'if attempts.isEmpty { lines.append("No address tried") }\n', ""),
    ("the tunnels left out", F, 'tunnels.isEmpty ? "none seen"', 'true ? "none seen"'),
    ("a port of its own left out", F, '(c.port == 7455 ? "" : ", its own port")', '""'),
    ("typed here left out", F, 'c.typed ? ", typed here" : c.remembered', "c.remembered"),
    ("IPv6 for IPv4", F, '(c.isIPv6 ? "IPv6" : "IPv4")', '(c.isIPv6 ? "IPv4" : "IPv6")'),
    ("a name is an address", F, 'c.isName ? "name" :', 'false ? "name" :'),
    ("the interfaces' names left out", F, 'return (words(way, to: a.candidate) ?? "over another kind of network") + names', 'return words(way, to: a.candidate) ?? "over another kind of network"'),
    ("a connection that worked has no end", F, 'if a.connected { return "connected" }\n', ""),
    ("one let go gave no answer", F, 'guard let end = a.end else { return "let go" }', 'guard let end = a.end else { return "no answer" }'),
    ("a reset is a refusal", F, "case ECONNREFUSED: return", "case ECONNREFUSED, ECONNRESET: return"),
    ("the winner that failed still connected", F, "            next.attempts[i].connected = false\n", ""),
    ("the winner that failed without its end", F, "            next.attempts[i].end = end\n", ""),
    ("every address ends as the winner did", F, "for i in next.attempts.indices where next.attempts[i].connected {", "for i in next.attempts.indices {"),
    ("iOS's own utun counts as a VPN", F, "if !linkLocal, !out.contains(name)", "if !out.contains(name)"),
    ("a link-local IPv4 counts", F, "address[0] == 169 && address[1] == 254 : true", "false : true"),
    ("every interface is a tunnel", F, 'where name.hasPrefix("utun") || name.hasPrefix("ppp")', 'where !name.isEmpty'),
    ("ppp left out", F, 'where name.hasPrefix("utun") || name.hasPrefix("ppp")', 'where name.hasPrefix("utun")'),
    ("a tunnel named twice", F, "if !linkLocal, !out.contains(name)", "if !linkLocal"),
    ("cellular off read as no network", F, "case .cellularOff: return \"Cellular data is off for Sill in this \\(device)’s Settings.\"", "case .cellularOff: return \"This \\(device) had no network.\""),
    ("a connection that worked reads as none", F, 'static func result(connected phrase: String) -> String { "Connected \\(phrase)" }', 'static func result(connected phrase: String) -> String { "Not connected \\(phrase)" }'),
]
sys.exit(0 if module.mutate("dial-report", M, sys.argv[1]) else 1)
