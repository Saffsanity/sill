**Post-quantum cryptography, step 1: Sill finds out, and logs, which key exchange each connection's TLS used (2026-12-20, branch `pqc-measure` from main at 43765e5).**
Noah, 2026-12-20: "Have an agent work on the post-quantum cryptography". The plan
(docs/post-quantum-plan.md, written 2026-12-15 and brought into the repository here) has five
questions for him that are not answered, so this branch builds only its step 1, which needs none of
them: no status line, no switch, no new identity, no update key, no words in the apps, no wire change.

## What it adds

- `Sources/StreamProtocol/TLSHello.swift`: the two TLS 1.3 hellos read in plain (groups offered, key
  shares sent, the group chosen, a HelloRetryRequest, sizes; GREASE named and left out of the line).
  Pure; `Tests/checks/tls-hello` (pure and live halves, 25 mutants).
- `Sources/StreamProtocol/TLSGroupObserver.swift`: a framer right below TLS that copies each direction
  until its hello has passed, then steps aside. On the Mac: both doors' listeners
  (`Door.observeKeyExchange`, from StreamServer's home listener and RemoteServer's), one line per
  connection, "Home door: key exchange X25519MLKEM768 (0x11EC, post-quantum hybrid); offered …;
  ClientHello 1471 B, ServerHello 1210 B (address)". On the device: every TLS connection
  (`DeviceTLS.observe`, from `DeviceTLS.home` and RemoteConnector), "home: key exchange …" or
  "remote: key exchange …". It never refuses or changes anything.
- `Scripts/tls-check/` (TEST ONLY): the gate (relay, RemoteTLS client, openssl client, CryptoKit
  timings) against one synthetic loopback host; docs/BUILD-AND-RUN.md has the command.

## What was found (the numbers are in the plan's step 1 and section 5)

- macOS 27.2.1's TLS with Sill's own options already negotiates X25519MLKEM768, at once, with an
  X25519 share beside it; a classical client still connects classically. The hybrid's cost on loopback
  is not measurable on the server (2.82 against 2.83 ms) and about 0.06 ms on the client.
- A framer can sit below TLS (uncertainty 3): the "require" switch of step 4 can exist.
- The ClientHello is 1,471–1,476 B on the wire, so it always takes two TCP segments off loopback.
- The loopback handshake is 7 ms now, not the 12–20 ms of 2026-09-24.

## Verified

`swift build -c release`; `Tests/checks/tls-hello` (pure and live) and its mutants; the gate
(9 of 9 verdicts, 140 connections); run-all; the iOS app for the simulator in Debug and Release
(see the pull request for the counts).

## Not verified, for Noah

iOS's own TLS (the simulator harness refuses to dial a host), real routes (Wi-Fi, Direct Wireless, the
cable, Tailscale, a forwarded port) and older OSes. His Mac's log shows each device's line: the steps
are in the pull request.
