**Pairing again with a Mac keeps the addresses typed for it (2026-12-30, branch `typed-addresses-kept` from main at 68619031).**
A finding of the night's reading of the app (bug-ios-client-2, 3).

**What happened.** Add an Address… puts an address on a saved Mac that the Mac itself cannot name (a port forward, a VPN's), or a
pairing is typed at one. Pairing the same Mac again, by a new code or because the Mac had removed the device, made a new record and
laid it over the old one without them. Away from home the device then had no address that reached the Mac, and nothing said so.

**The cause.** `SavedMacs.adding` carries over what the old record of the same key knew (`homeTLS`, the setup's answer, the kind of
Mac, the VPN addresses the new list lacks) and had no line for `typedAddresses`; both callers make the new record without them. The
rule over `addingTyped` says that they last as long as the record lives, but for Forget and a pairing with another key.

**What changed.** `SavedMacs.keepingTyped`, called by `adding`: the old record's typed addresses, then the one this pairing was typed
with; one destination once; eight at most, the first typed giving way, never the one just used.

**Decisions.**
- An address typed without a port keeps none and goes to the Mac's port, as after a kind 18 that changes the port. `superseding`
  writes the old port down, since there the old port was another key's.
- One that the Mac's own list names too stays among the typed ones, since that list may lose it. The dial goes there once.
- `replacingNewKey` (another key in the old one's place) still drops them, as docs/steps/2026-11-27-typed-address-without-repairing.md
  decided.
- An address lost before this does not come back: the record no longer has it.

**Verified.** `remote-rules` with nine new cases and eight new mutants: numbers in the pull request.

**Not verified.** On a device.
