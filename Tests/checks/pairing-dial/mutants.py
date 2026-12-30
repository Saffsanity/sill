"""The mutants of a pairing's dial (RemoteConnector.swift): each must compile and make pairing-dial/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
C, P = "iOSClient/RemoteConnector.swift", "iOSClient/RemoteDialPolicy.swift"
LIMIT = "guard let self, let attempt, !self.finished, !attempt.ended else { return }\n                self.end(attempt, .timeout)"
M = [
    ("no limit for an attempt (0.8.0's)", C, LIMIT, "guard let self, let attempt, !self.finished, !attempt.ended else { return }"),
    ("the limit ends the whole pairing", C, LIMIT, LIMIT.replace("self.end(attempt, .timeout)", "self.outOfTime()")),
    ("the limit closes a connection that is ready", C, LIMIT, LIMIT.replace(", !self.finished, !attempt.ended", "")),
    ("an address out of time said to be something else", C, LIMIT, LIMIT.replace(".timeout", ".notSill")),
    ("a pairing's addresses a second apart, as a session's", C, "if !sequential {\n            let item = DispatchWorkItem { [weak self] in self?.startNext() }",
     "if attempts.count > 0 {\n            let item = DispatchWorkItem { [weak self] in self?.startNext() }"),
    ("the limit a minute", P, "static let pairingAttempt = 12.0", "static let pairingAttempt = 60.0"),
]
sys.exit(0 if module.mutate("pairing-dial", M, sys.argv[1]) else 1)
