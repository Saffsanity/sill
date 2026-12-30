"""Mutants of Sources/StreamProtocol/TLSHello.swift, KeyExchange.swift and ConnectionDetails.swift (the pure half catches them) and
TLSGroupObserver.swift (the live half): each changes the file in one place, is compiled with its half
by build.sh and must make it fail. usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
HELLO = "Sources/StreamProtocol/TLSHello.swift"
OBSERVER = "Sources/StreamProtocol/TLSGroupObserver.swift"
EXCHANGE = "Sources/StreamProtocol/KeyExchange.swift"
DETAILS = "Sources/StreamProtocol/ConnectionDetails.swift"
MUTANTS = [
    # name, file, half, old, new
    ("TH1 the retry's random one bit off", HELLO, "pure", "0xCF, 0x21, 0xAD, 0x74", "0xCF, 0x20, 0xAD, 0x74"),
    ("TH2 any record type taken", HELLO, "pure", "guard bytes[at] == 22 else", "guard bytes[at] != 0 else"),
    ("TH3 any record version taken", HELLO, "pure", "guard bytes[at + 1] == 3 else", "guard bytes[at + 1] != 0 else"),
    ("TH4 records past 2^14", HELLO, "pure", "guard length > 0, length <= 16384 else", "guard length > 0, length <= 65535 else"),
    ("TH5 an empty record taken", HELLO, "pure", "guard length > 0, length <= 16384 else", "guard length >= 0, length <= 16384 else"),
    ("TH6 a message of any size waited for", HELLO, "pure", "if length + 4 > maxBytes { return .invalid", "if length + 4 > Int.max - 4 { return .invalid"),
    ("TH7 the extensions need not end the hello", HELLO, "pure", "guard let n = r.u16(), n == r.left else { return nil }", "guard let n = r.u16(), n <= r.left else { return nil }"),
    ("TH8 the first group dropped", HELLO, "pure", "hello.groups = list", "hello.groups = Array(list.dropFirst())"),
    ("TH9 the shares reversed", HELLO, "pure", "hello.keyShares.append(UInt16(group))", "hello.keyShares.insert(UInt16(group), at: 0)"),
    ("TH10 TLS 1.2 taken for 1.3", HELLO, "pure", "hello.offersTLS13 = list.contains(0x0304)", "hello.offersTLS13 = list.contains(0x0303)"),
    ("TH11 a ServerHello read as a retry", HELLO, "pure", "                    if !retry {", "                    if retry {"),
    ("TH12 the hybrid not post-quantum", HELLO, "pure", "case 0x0200, 0x0201, 0x0202, 0x11EB, 0x11EC, 0x11ED, 0x6399: return true", "case 0x0200, 0x0201, 0x0202, 0x11EB, 0x11ED, 0x6399: return true"),
    ("TH13 the hybrid misnamed", HELLO, "pure", 'case 0x11EC: return "X25519MLKEM768"', 'case 0x11EC: return "X25519Kyber768"'),
    ("TH14 a long session id taken", HELLO, "pure", "guard r.skip(2 + 32), let session = r.u8(), session <= 32,", "guard r.skip(2 + 32), let session = r.u8(), session <= 255,"),
    ("TH15 a finished flight reads on", HELLO, "pure", "            guard !isFinished else { return true }\n", ""),
    ("TH16 an ended connection without a ServerHello still open", HELLO, "pure", "if failure == nil, ended, server == nil {", "if failure == nil, ended, client == nil {"),
    ("TH17 the retry left out of the line", HELLO, "pure", '        if s.isRetry { line += " after a HelloRetryRequest" }\n', ""),
    ("TH18 the group of a ServerHello without a share", HELLO, "pure", "public var group: UInt16? { failure == nil ? server?.group : nil }", "public var group: UInt16? { server?.group ?? (failure == nil ? 0x001D : nil) }"),
    ("TH19 GREASE in the line", HELLO, "pure", "let groups = c.groups.filter { !isGrease($0) }, shares = c.keyShares.filter { !isGrease($0) }", "let groups = c.groups, shares = c.keyShares"),
    ("TH20 GREASE by its low byte alone", HELLO, "pure", "group & 0x0F0F == 0x0A0A && group >> 8 == group & 0xFF", "group & 0x0F0F == 0x0A0A"),
    ("TH21 every group named", HELLO, "pure", "groups.prefix(named).map(name)", "groups.map(name)"),
    ("TH22 the rest not counted", HELLO, "pure", '(groups.count > named ? " and \\(groups.count - named) more" : "")', '""'),
    ("TH23 a line for every connection", HELLO, "pure", "guard at.count < Self.most else { without += 1; return nil }", ""),
    ("TH24 twenty lines and never another", HELLO, "pure", "            at.removeAll { now - $0 >= Self.window }\n", ""),
    ("TH25 those left out not said", HELLO, "pure", "without += 1; return nil", "return nil"),
    ("TH26 said again at each line", HELLO, "pure", "            defer { without = 0 }\n", ""),
    ("TH27 a whole hello is some bytes", HELLO, "pure", "            case .done: return .whole\n", "            case .done: return .some\n"),
    ("TH28 bytes that are no hello are none", HELLO, "pure", "            case .invalid: return .some\n", "            case .invalid: return .none\n"),
    ("TH29 no byte read as some", HELLO, "pure", "return hasBytes ? .some : .none", "return .some"),
    ("TH30 what was said before what was heard", HELLO, "pure", "(heard, said) > (other.heard, other.said)", "(said, heard) > (other.said, other.heard)"),
    ("TO11 how far a connection got not told", OBSERVER, "live", "        box?.mark(reach, framer.remote)\n", ""),
    ("TO12 told only once TLS has a byte", OBSERVER, "live", "        mark(framer)\n        return .ready\n", "        return .ready\n"),
    ("TO13 an address with its interface is another's", OBSERVER, "live", "            case .ipv6(let a): bytes = [UInt8]((a.asIPv4?.rawValue) ?? a.rawValue)", '            case .ipv6(let a): return "\\(a)"'),
    ("TO14 an accepted connection takes the furthest of all", OBSERVER, "live", "            guard dialed else { return nil }\n", ""),
    ("TO15 a dial's last attempt for its furthest", OBSERVER, "live", "{ best, one in best.map { !one.reach.isFurther(than: $0) } ?? false ? best : one.reach }", "{ _, one in one.reach }"),
    ("TO16 reaches kept without end", OBSERVER, "live", "if reached.count > Self.kept {", "if reached.count > 1 << 20 {"),
    ("TO1 the observer above TLS", OBSERVER, "live", "stack.applicationProtocols.insert(options, at: tls + 1)", "stack.applicationProtocols.insert(options, at: tls)"),
    ("TO2 input consumed, not handed up", OBSERVER, "live", "return 0   // nothing consumed: the same bytes go up below", "return buffer.count"),
    ("TO3 output consumed, not written", OBSERVER, "live", "return 0   // nothing consumed: written as it is below", "return buffer?.count ?? 0"),
    ("TO4 no report", OBSERVER, "live", "options[reportKey] = Box(report)", "options[reportKey] = nil"),
    ("TO5 reported before the ServerHello", OBSERVER, "live", "if o.isSettled { send(o, framer) }", "if o.client != nil { send(o, framer) }"),
    ("TO6 a connection's hellos not kept", OBSERVER, "live", "        box?.keep(o, framer.remote)\n", ""),
    ("TO7 an accepted connection takes another's", OBSERVER, "live", "guard dialed, let last = seen.last?.observation,", "guard let last = seen.last?.observation,"),
    ("TO8 attempts that disagree still answer", OBSERVER, "live", "seen.allSatisfy({ KeyExchange($0.observation) == KeyExchange(last) }) else", "!seen.isEmpty else"),
    ("TO9 a port's older connection first", OBSERVER, "live", "            seen.removeAll { $0.remote == name }      // a port used again: the newer connection's\n            seen.append((name, o))", "            seen.insert((name, o), at: 0)"),
    ("TO10 kept without end", OBSERVER, "live", "if seen.count > Self.kept {", "if seen.count > 1 << 20 {"),
    ("KE1 quantum-safe because offered", EXCHANGE, "pure", "quantumSafe = TLSHello.isPostQuantum(g)", "quantumSafe = client.groups.contains(where: TLSHello.isPostQuantum)"),
    ("KE2 offered because chosen", EXCHANGE, "pure", "deviceOffered = client.groups.contains(where: TLSHello.isPostQuantum)", "deviceOffered = TLSHello.isPostQuantum(g)"),
    ("KE3 this Mac blamed whatever it runs", EXCHANGE, "pure", "if ownOld { needs.append(\"macOS", "if true { needs.append(\"macOS"),
    ("KE4 this device blamed whatever it runs", EXCHANGE, "pure", "if !deviceOffered, ownOld {", "if !deviceOffered {"),
    ("KE5 the Mac blamed for a device that offered nothing", EXCHANGE, "pure", "if deviceOffered { needs.append(\"macOS", "if true { needs.append(\"macOS"),
    ("KE6 a classical connection called safe", EXCHANGE, "pure", "guard !quantumSafe else { return Self.safe }", "guard quantumSafe else { return Self.safe }"),
    ("KE7 a quantum-safe connection needs something", EXCHANGE, "pure", "        guard !quantumSafe else { return nil }\n", ""),
    ("KE8 an iPad's system called iOS", EXCHANGE, "pure", 'kind == "iPad" ? "iPadOS" : "iOS"', 'kind == "iPad" ? "iOS" : "iOS"'),
    ("KE9 the name before the model", EXCHANGE, "pure", "(model ?? name).contains", "(name + (model ?? \"\")).contains"),
    ("CD1 the shield for a classical connection", DETAILS, "pure", "mark = !safe ? .lock :", "mark ="),
    ("CD2 the good sentence always", DETAILS, "pure", "said.append(safe ? Self.safeSentence : Self.classicalSentence)", "said.append(Self.safeSentence)"),
    ("CD3 what it needs left out", DETAILS, "pure", '        if let needs = facts.exchange?.needs(side, ownSystem: ownSystem) { said.append("Needs \\(needs).") }\n', ""),
    ("CD4 an identity claimed for a peer that is not paired", DETAILS, "pure", 'case .none: if facts.pairedAt != nil {', 'case .none: if true {'),
    ("CD5 just now for ten minutes", DETAILS, "pure", "timeIntervalSince(since) < 60", "timeIntervalSince(since) < 600"),
    ("CD6 another day's time without its day", DETAILS, "pure", "calendar.isDate(since, inSameDayAs: now) ? clock", "true ? clock"),
    ("CD7 another year's date without its year", DETAILS, "pure", "thisYear ? style : style.year()", "style"),
    ("CD8 the title with what it needs", DETAILS, "pure", "KeyExchange.safe : KeyExchange.classical", "KeyExchange.safe : exchange.line(side, ownSystem: ownSystem)"),
]
caught = 0
for name, rel, half, old, new in MUTANTS:
    path = os.path.join(ROOT, rel)
    src = open(path).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)", flush=True); continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, os.path.basename(rel)); open(mf, "w").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        env = dict(os.environ, TLS_HELLO_ONONE="1")
        b = subprocess.run([os.path.join(HERE, "build.sh"), half, ROOT, exe, mf], capture_output=True, text=True, env=env)
        if not os.path.exists(exe): print(f"{name}: did not compile ({b.stderr.strip()[-200:]})", flush=True); continue
        arg = HERE if half == "pure" else os.path.join(t, "data")
        try:
            r = subprocess.run([exe, arg], capture_output=True, text=True, timeout=300)
            code, lines = r.returncode, r.stdout.splitlines()
        except subprocess.TimeoutExpired:
            code, lines = -1, ["FAIL timed out"]
        failed = [l for l in lines if l.startswith("FAIL")]
        if code != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:110] if failed else f'exit status {code}'})", flush=True)
        else:
            print(f"{name}: NOT CAUGHT", flush=True)
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
