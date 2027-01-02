# `share-handoff`

**Checks:** The iOS share sheet’s inbox on disk. Only complete batches appear, oldest first. Tests cover stale staging, one claim or discard, invalid manifests, unsafe providers, byte and count limits, duplicate names, NFC and seeded filename fuzzing. Replay with `SILL_CHECK_SEED=<seed>`.

**Compiles:** `iOSClient/ShareHandoff.swift` and `main.swift` with Foundation alone, through `../module.py`.
