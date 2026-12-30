**A Mac with two IPv6 addresses tells its devices both (2026-12-30, branch `ipv6-every-address` from main at 68619031).** Part of
issue #511.

**What the person met.** Their router did not say its internet address, so away from home the iPhone had the Mac's IPv6
address alone. They opened the port for IPv6 on the router too, and it did not help: the router lets an opening be made for a
device's name only, the Mac had two steady IPv6 addresses, and the opening went, they think, to the other one.

**The cause, in the code.** `AddressList.stableGlobalV6` returned the first steady global IPv6 address macOS lists and no
other, and the pane showed that one. So the devices were told one of the two, and nothing on either side said there was
another.

**What changed.**
- `AddressList.steadyGlobalV6`: every steady global IPv6 address of the primary network (else of the first that has one), as macOS lists them, three
  at most (`maxGlobalV6`). Temporary, deprecated and home-only ones are left out as before, and none is told without "Allow connections
  from the internet". The first is the one told until now, so nothing moves in the order a device dials them
  (`RemoteDialPolicy.order`, unchanged: a second apart, each with its own 10 seconds).
- Settings › Remote Access › Internet: the IPv6 row shows each with its own Copy. No new words; VoiceOver's name for each Copy
  has the address in it when there are two.
- The wire is as it was: one more entry in kind 18's list, which has always been a list, so older devices dial it too. A QR code
  holds five addresses, IPv6 last, as before.

**Decisions.** Three at most, not every one: each address costs a device a second of its dial when none before it answers, and a
Mac has one or two in each prefix its network has. The order is macOS's, not a guess at which one the router means.

**Not changed, and why.** A router that says nothing still leaves the Mac without its IPv4 address: Sill asks no server on the
internet (#700's decision), and since #700 the Mac's row and the iPhone's message both ask the person for it. The name
field that took no typing is #589's, on main: boxed, saved whenever it is left.

**Verified.** `Tests/checks/addresses` with five new cases. Its mutants: see the pull request.

**Not verified.** A router with an opening by name, and a Mac with two such addresses: neither is here. The pane's new state is
`pane-remote-twov6` among the previews.
