"""Each change must compile and make the inbox check fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module

F = "iOSClient/ShareHandoff.swift"
M = [
    ("copy instead of publishing by move", F, "moveItem(at: draft.folder, to: target)", "copyItem(at: draft.folder, to: target)"),
    ("newest first", F, "}.sorted()", "}.sorted(by: >)"),
    ("never sweep", F, "> 3600", "> 7200"),
    ("sweep fresh drafts", F, "> 3600", "> -30"),
    ("claim twice", F, "moveItem(at: batch.folder, to: destination)", "copyItem(at: batch.folder, to: destination)"),
    ("manifest unbounded", F, "<= 256 * 1024", "<= 512 * 1024"),
    ("ignore changed size", F, "== file.bytes else", ">= 0 else"),
    ("parent paths accepted", F, '!url.pathComponents.contains("..")', 'true'),
    ("outbox link followed", F, '        try Self.checkDirectory(outbox)\n', ''),
    ("old offer still visible", F, "var isPending: Bool { fm.fileExists(atPath: folder.path) }", "var isPending: Bool { true }"),
    ("no NFC", F, ".precomposedStringWithCanonicalMapping", ""),
    ("hidden names", F, 'CharacterSet(charactersIn: ".")', 'CharacterSet(charactersIn: "")'),
    ("control characters kept", F, "case .control, .format,", "case .format,"),
    ("manifest name available", F, "key != manifest && ", ""),
    ("case sensitive collisions", F, "let key = candidate.lowercased()", "let key = candidate"),
    ("cut through extension", F, "200 - suffix.utf8.count - ext.utf8.count", "200 - suffix.utf8.count"),
    ("one file too many", F, "count < maxFiles", "count <= maxFiles"),
    ("no total limit", F, "bytes <= maxBytes - total", "bytes <= maxBytes"),
    ("queue grows forever", F, "maxBatches = 32", "maxBatches = 33"),
    ("remote file URL", F, 'url.host == nil || url.host == "" || url.host == "localhost",', ""),
]
sys.exit(0 if module.mutate("share-handoff", M, sys.argv[1]) else 1)
