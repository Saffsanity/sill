"""Mutants of Sill Camera's look at who feeds it (Sources/CameraFeed/CameraFeedLook.swift, CameraFeedPass.swift): each must
compile and make camera-look/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
L = "Sources/CameraFeed/CameraFeedLook.swift"
P = "Sources/CameraFeed/CameraFeedPass.swift"
M = [
    # The code that runs, asked by its token.
    ("the file at its path taken for the code that runs", L, "        s.process = running(token.bytes, wanted)\n",
     "        s.process = s.path.flatMap(CameraFeedPolicy.bundlePath(of:)).map { file($0, wanted) }\n"),
    ("asked by its pid alone", L, "[kSecGuestAttributeAudit: token as CFData]", "[kSecGuestAttributePid: NSNumber(value: pid(of: token) ?? 0)]"),
    ("any code that runs will do", L, "        return SecCodeCheckValidity(code, [], wanted)\n", "        return SecCodeCheckValidity(code, [], nil)\n"),
    ("no life known: the one its pid has now stands in", L, "        let named = CameraFeedPolicy.named(", "        let connected = connected ?? version(of: pid)\n        let named = CameraFeedPolicy.named("),
    ("an empty token taken for another's", L, "empty: connection.map(empty) ?? false", "empty: false"),
    ("any token taken for an empty one", L, "token.allSatisfy { $0 == 0 }", "token.contains { $0 == 0 }"),
    ("no token said to be an empty one", L, "pid: connection.flatMap(self.pid(of:))", "pid: connection.flatMap(self.pid(of:)) ?? 0"),
    ("its own token asked with the life it connected in", L, "bytes = connection ?? Data()", "bytes = token(pid: pid, version: connected ?? 0)"),
    ("its life since it connected asked by the empty token", L, "bytes = token(pid: pid, version: connected ?? 0)", "bytes = connection ?? Data()"),
    ("a life known never said to be", L, "lifeKnown: connected != nil", "lifeKnown: false"),
    ("the file never looked at", L, "        if s.process != 0, let path = s.path", "        if s.process == 1, let path = s.path"),
    ("the file looked at in Sill's folder alone", L, "CameraFeedPolicy.fileLookable(path, in: folder)", "CameraFeedPolicy.fileLookable(path)"),
    ("any file will do", L, "        return SecStaticCodeCheckValidity(code, [], wanted)\n", "        return SecStaticCodeCheckValidity(code, [], nil)\n"),
    ("Sill's own requirement never used", L, "text ?? team.flatMap(CameraFeedPolicy.requirement(team:))", "text ?? team.map { _ in \"identifier \\\"check.sill.genuine\\\"\" }"),
    # Tokens.
    ("the version read four bytes early", L, "fromByteOffset: 32", "fromByteOffset: 28"),
    ("the pid in the wrong word", L, "        words[5] = pid\n", "        words[4] = pid\n"),
    ("the version left out", L, "        words[7] = version\n", ""),
    ("a token of any length", L, "        guard token.count == 32 else { return nil }\n", "        guard token.count >= n * 4 + 4 else { return nil }\n"),
    # The pass.
    ("the look without the pass", L, "        let taken = pass.map(CameraFeedPass.take)\n", "        let taken = Optional<String>.none.map(CameraFeedPass.take)\n"),
    ("the pass kept after the look", L, "        defer { if let handle = taken?.handle { CameraFeedPass.giveBack(handle) } }\n", ""),
    ("the pass's answer not kept", L, "        s.pass = taken.map { $0.handle == nil ? .refused($0.errno) : .taken } ?? CameraFeedPolicy.Pass.none\n", "        s.pass = .taken\n"),
    ("any pass said to open the folder", P, "        guard opened >= 0 else { return false }\n", "        guard opened >= 0 else { return true }\n"),
    ("the pass kept after its trial", P, "        defer { giveBack(handle) }\n", ""),
    ("a pass that takes said to open", P, "        let opened = open(folder, O_RDONLY | O_DIRECTORY | O_CLOEXEC)\n", "        let opened = open(\"/usr\", O_RDONLY | O_DIRECTORY | O_CLOEXEC)\n"),
    ("a pass made for every folder", P, "issue(CameraFeedPolicy.passClass, folder, 0)", "issue(CameraFeedPolicy.passClass, \"/\", 0)"),
]
sys.exit(0 if module.mutate("camera-look", M, sys.argv[1]) else 1)
