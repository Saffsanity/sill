"""Mutants of QuantumIdentity.swift, ConnectionDetails.swift's identity, QuantumKeys.swift and RemoteTLS.swift's exporter: each changes the file in one place, is
compiled with the check by build.sh and must make it fail. usage: mutants.py ROOT [--patterns]   (--patterns: only that each still applies, nothing compiled)"""
import os, subprocess, sys, tempfile
ROOT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
RULES = "Sources/StreamProtocol/QuantumIdentity.swift"
DETAILS = "Sources/StreamProtocol/ConnectionDetails.swift"
KEYS = "Sources/StreamProtocol/QuantumKeys.swift"
TLS = "Sources/StreamProtocol/RemoteTLS.swift"
MUTANTS = [
    # name, file, old, new
    ("QI1 the connection's secret not signed", RULES, "+ exporter + own + peer", "+ own + peer"),
    ("QI2 the role not signed", RULES, "Data(context.utf8) + Data(role.rawValue.utf8) + exporter", "Data(context.utf8) + exporter"),
    ("QI3 the peer not signed", RULES, "+ exporter + own + peer", "+ exporter + own + own"),
    ("QI4 the sender's own key not signed", RULES, "+ exporter + own + peer", "+ exporter + peer + peer"),
    ("QI5 a short secret taken", RULES, "guard exporter.count == exporterBytes, own.count == 32, peer.count == 32 else", "guard own.count == 32, peer.count == 32 else"),
    ("QI6 the exporter's label", RULES, '"EXPORTER-sill-pq-identity-v1"', '"EXPORTER-sill-pq-identity-v2"'),
    ("QI7 an older system's 0 taken for yes", RULES, "(said ?? 0) >= generation", "(said ?? -1) >= 0"),
    ("QI8 a later form called wrong", RULES, "return p.alg == nil && v == 1 ? .bad : .later }", "return .bad }"),
    ("QI9 a key of any size", RULES, "key.count == keyBytes,", "!key.isEmpty,"),
    ("QI10 a signature of any size", RULES, "signature.count == signatureBytes else", "!signature.isEmpty else"),
    ("QI11 no cap", RULES, "guard payload.count <= maxPayload, let p", "guard let p"),
    ("QI12 a wrong signature taken", RULES, "return verify(key, signature, message) ? .good(fingerprint(ofKey: key)) : .bad", "_ = verify(key, signature, message); return .good(fingerprint(ofKey: key))"),
    ("QI13 a connection without a secret called wrong", RULES, "peer: readerP256) else { return .unreadable }", "peer: readerP256) else { return .bad }"),
    ("QI14 the proof read with the reader's keys about", RULES, "own: signerP256, peer: readerP256)", "own: readerP256, peer: signerP256)"),
    ("QI15 a peer that is not paired enrolls", RULES, "        guard paired else { return .ignored }\n", ""),
    ("QI16 another key's proof enrolls over the pin", RULES, "return key == pin ? .proved : .refuse", "return key == pin ? .proved : .enroll(key)"),
    ("QI17 a wrong proof let through with a pin", RULES, "case .bad: return pin == nil ? .ignored : .refuse", "case .bad: return .ignored"),
    ("QI18 a wrong proof refuses without a pin", RULES, "case .bad: return pin == nil ? .ignored : .refuse", "case .bad: return .refuse"),
    ("QI19 a later form refused", RULES, "case .unreadable: return .ignored", "case .unreadable: return pin == nil ? .ignored : .refuse"),
    ("QI20 a proof taken out goes unsaid", RULES, "return graceOver && pin != nil ? .missing : takes ? .waiting : .none", "return .none"),
    ("QI21 an older peer called missing", RULES, "return graceOver && pin != nil ? .missing : takes ? .waiting : .none", "return graceOver ? .missing : takes ? .waiting : .none"),
    ("QI22 missing before the wait is over", RULES, "return graceOver && pin != nil ? .missing : takes ? .waiting : .none", "return pin != nil ? .missing : takes ? .waiting : .none"),
    ("QI23 a short pin", RULES, "flatMap { $0.count == 32 ? $0 : nil }", "flatMap { $0.isEmpty ? nil : $0 }"),
    ("QI26 a peer that proves one and has not is taken for one without", RULES, "takes ? .waiting : .none", ".none"),
    ("QI24 a classical connection called safe", DETAILS, "mark = !safe ? .lock : standing", "mark = standing"),
    ("QI25 the line names the wrong side", DETAILS, 'missing = standing == .missing ? "\\(other) didn', 'missing = standing == .missing ? "\\(me) didn'),
    ("CD9 the missing key left out of the lines", DETAILS, "            more = missing\n", "            more = nil\n"),
    ("CD10 a missing key with hellos not read goes unsaid", DETAILS, "guard let missing else { return nil }", "guard let missing, facts.exchange != nil else { return nil }"),
    ("CD11 a proof still to come called an older Sill", DETAILS, "case .waiting where mark == .safe: said.append(\"\\(other) hasn\\u{2019}t proved its newer key on this connection yet.\")", "case .waiting where mark == .safe: said.append(\"The Sill on \\(peer) has no newer key of its own yet.\")"),
    ("CD12 an identity said beside a classical connection", DETAILS, "case .proved where mark == .both:", "case .proved:"),
    ("CD13 the row says proved before it is", DETAILS, '"Not proved yet"', '"ML-DSA-65, proved"'),
    ("CD14 the missing key's row says pairing", DETAILS, '"Newer key not shown"', '"From pairing"'),
    ("QK1 a new key over one that cannot be read", KEYS, '        } catch { return .unusable("\\(error)") }\n        guard let stored = make', '        } catch {}\n        guard let stored = make'),
    ("QK2 a key used that was not given back", KEYS, "guard try read() == stored else", "guard try read() == stored || true else"),
    ("QK3 a key used that could not be kept", KEYS, "            try write(stored)\n", "            try? write(stored); return .signer(signer(stored)!, made: true)\n"),
    ("QK4 a damaged key replaced", KEYS, "            if let stored = try read() {\n                guard let signer = signer(stored) else { return .unusable(\"the stored key can\\u{2019}t be used\") }\n                return .signer(signer, made: false)\n",
     "            if let stored = try read(), let signer = signer(stored) {\n                return .signer(signer, made: false)\n"),
    ("QK5 every signature holds", KEYS, "return k.isValidSignature(signature, for: message)", "_ = k; return true"),
    ("TX1 the secret of no connection in particular", TLS, "        let data = Data(secret as DispatchData)\n", "        var data = Data(secret as DispatchData); data = Data(repeating: 7, count: data.count)\n"),
    ("TX2 one label for every use", TLS, "strlen($0), $0, length)", "4, $0, length)"),
]
caught = 0
for name, rel, old, new in MUTANTS:
    src = open(os.path.join(ROOT, rel)).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)", flush=True); continue
    if "--patterns" in sys.argv: caught += 1; continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, os.path.basename(rel)); open(mf, "w").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        b = subprocess.run([os.path.join(HERE, "build.sh"), ROOT, exe, mf], capture_output=True, text=True)
        if not os.path.exists(exe): print(f"{name}: did not compile ({b.stderr.strip()[-200:]})", flush=True); continue
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=300)
            code, lines = r.returncode, r.stdout.splitlines()
        except subprocess.TimeoutExpired:
            code, lines = -1, ["FAIL timed out"]
        failed = [l for l in lines if l.startswith("FAIL")]
        if code != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:110] if failed else f'exit status {code}'})", flush=True)
        else:
            print(f"{name}: NOT CAUGHT", flush=True)
print(f"{'patterns found' if '--patterns' in sys.argv else 'mutants caught'}: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
