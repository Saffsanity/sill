**Post-quantum cryptography, step 3: a post-quantum identity beside P-256, on the Mac and on each device (2026-12-25, branch `pqc-identity` from `pqc-show`, stacked on it and on `pqc-measure`).**
Noah, 2026-12-25: "One agent thing that I do want you to work on tonight is adding post-quantum cryptography past the first stage that we got to." docs/post-quantum-plan.md, step 3, has the design and what the work settled; its section 6's suggestions are taken as defaults for him to confirm.

- What it is for: a quantum computer could one day compute a P-256 private key from its public key and pass for this Mac or a paired
  device. A second key, ML-DSA-65, is pinned now, while P-256 can still vouch for it. Both have to hold; P-256 still admits alone.
- Pieces: `QuantumIdentity` (the rules, kind 66) and `QuantumKeys` (the key) in StreamProtocol; `RemoteTLS.exporter`; `QuantumDesk` and
  the store's `quantum-key` item on the Mac; `DeviceQuantumIdentity` and `StreamClient+QuantumIdentity` on the device; `quantumPin` in
  both records; `pqIdentity` in the hello and the window list.
- Nobody pairs again: the first session in which both sides are new enough enrolls each side's key.
- The device's side of a race: the Mac's proof can come before the device's main thread has said which Mac the connection is, so MacTrust
  hears kind 66 from any Mac and the judgement is made on the main thread, where an unpaired Mac's changes nothing.
- A connection a session moves to proves itself anew: the header's line falls back to "Quantum-safe connection" for that moment, and
  the card says that the newer key is not proved on this connection yet (`Standing.waiting`: the other side says it proves one).
- The look and the words Noah chose on 2026-12-25 (docs/steps/2026-12-25-pqc-show.md): with the identity the shield is filled, the
  mark's seven points are joined and the card draws the other side's edge; "didn’t show its newer key this time" for a missing proof.
  What a person is told moved from `QuantumIdentity.lines` to `ConnectionDetails`, which both apps draw.
- The mac-trust check's table has kind 66; a proof is shown never to wait for, or go to, another connection than its own.
- Every version against every version (2026-12-25, `Scripts/identity-check/matrix.py`): Sill for Mac 0.4.0 (the first to pair at home), 0.6.1,
  0.7.0, main and this branch, with devices of 0.3.0, 0.4.0, 0.6.1, 0.7.0, main and this branch (`device.swift` with each version's own
  StreamProtocol); then what happens over time (one side updated, both, either going back and coming forward again, a key lost on
  either side, removed and paired again), a side whose system has no hybrid, and the remote door. 0.4.0's SillHost looks at the
  windows on the screen, so its test copy has those two calls taken out.
- Its first run (2026-12-26, 00:11, df8174238): 39 of 42 ok, and all three FAILs were the script's. It took `device-0.3.0.commit`, the note
  beside a program, for a program, which ended the versions and M26; M21 read the pin of the twin of the same name (M19). `live.py`: 16 of 16.
- A proof is judged by the connection it came on (`StreamClient.handle(_:_:from:)`): it read the session's connection a second time, which a
  move could have changed in between, and the old connection's proof held against the new one's secret would have ended the session.
- **Pairing again may make a new key** (Noah, 2026-12-26, yes to the question about a stored newer key that can no
  longer be used). docs/post-quantum-plan.md, "A lost key", has the rule. What the work found: a sealed key the Enclave cannot use still
  opens, so the key is tried with a signature each time it is read (7 to 12 ms, once a launch); before, such a key was logged as "read" and
  proved nothing. A key that is gone used to be made again at the next connection, which had every other side end its session; now the note
  keeps a connection from it. Away from home "Tap it to pair again" was no use, since a tap there only connects: the words send the person to the Mac.
- The dial-report check did not compile on this branch alone: SavedMacs.swift, which it compiles, names `QuantumIdentity` now. Its
  module.txt has that file and the three it needs (ConnectionDetails, KeyExchange, TLSHello).

Added 2026-12-26 10:20 (the unattended queue, on fdb29b7dc): the matrix, 79 of 80; the one not ok, M26 (a device of every version at once), was the test's: six
connections from 127.0.0.1 in one instant, and the home door lets two of one address wait for admission (`DoorPolicy.placesPerSource`), as it
should. They come half a second apart now.
