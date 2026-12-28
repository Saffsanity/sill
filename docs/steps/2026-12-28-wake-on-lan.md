**Wake Mac: a sleeping Mac on the same network, woken from a saved Mac's row (2026-12-28, branch `wake-on-lan` from main at 9dc74e8).**
Asked for in issue #265 (closed by the person who asked, who then kept the Mac awake instead). Made on a fork on 2026-12-08 and
moved here on its own.

**What it does.** A saved Mac's menu on the connect screen has Wake Mac once its adapter's address is known, and Set Up (then
Edit) Wake-on-LAN…, where a person types the hardware address and the local IP themselves. Wake Mac sends one magic packet, looks
for up to 20 s for the Mac to answer on this network with the key this device paired with, and says so. It opens nothing: the
person taps the Mac to connect.

**How.**
- The host puts `wakeOnLANAddress` in the first window list to a paired device that came in on the adapter's own network
  (`StreamServer.wakeAddress`, `InterfaceSnapshot.wakeInterface` and `wakeAddress`). Never in a broadcast, over Remote Access or
  from a synthetic host.
- The device keeps it on the Mac's record with the connection's address and port (`SavedWakeOnLAN`), only from the Mac whose key
  is the record's. Typed values stand in for the learned pair, both or neither.
- The packet goes to the Mac's last address alone, UDP port 9, bound to the one Wi-Fi or Ethernet interface whose network holds
  that address. iOS gives broadcast only to an app with Apple's multicast entitlement, which Sill does not have.
- The look afterwards is a `HomeDialer` with `wakeProbe`: a TLS handshake pinned to the Mac's key, closed at once.

**Words.** Its 16 sentences are in `iOSClient/Localizable.xcstrings` (`Scripts/sync-strings.sh`), in English alone: no translation is
made up here.

**Compatibility.** Additive: one optional field, skipped by an older device; docs/COMPATIBILITY.md and its line in
`Tests/checks/wire-registry/registry.tsv`. No new kind.

**Verified (one Mac).** `swift build -c release`; the iOS app in Debug and Release for the Simulator; 238 of the 240 pure checks.
`device-files` and `device-keys` fail on this Mac, with the same lines on main (9dc74e8) without this branch. New in the checks: the
address, the packet, who it may go to and what a record keeps (`home-records`), which adapter is told (`origin`), the field
(`protocol`); the mutants of `origin` (23, four of them new) and `home-records` (39, nine of them new) are all caught.
`wire-registry` catches 24 of its 25, here and on main alike: the one left takes kind 67 for a free number, which main now uses.

**On devices.** On the fork, with the same code, the person who wrote this woke a sleeping Mac with it from an iPad, and from an
Android device with the fork's Android app (which is not in this branch). The iPad learned the address and IP by itself.

**Not verified.** This branch's own build on a device: the code is the fork's, on a newer main. The packet goes to one address, so it
needs the network to still know where the sleeping Mac is, and the Mac needs Wake for network access on.

**For Noah.** A new feature outside the current milestone: it needs your yes. It adds two rows to a saved Mac's menu.
