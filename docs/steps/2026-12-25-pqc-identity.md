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
- A connection a session moves to proves itself anew: the header's line falls back to "Quantum-safe connection" for that moment.
- The mac-trust check's table has kind 66; a proof is shown never to wait for, or go to, another connection than its own.
