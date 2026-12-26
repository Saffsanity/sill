**Where the router's address goes when the router didn't say it: the Mac's Address name row asks for it, and the device says why an IPv6 address may not answer (2026-12-25, branch `router-address-words` from main at 6f4f3c6).**
The second half of issue #511. Its first half, a field that looked like a label and saved only at Return, is #589's.

**What the person met.** A router that speaks none of the three ways Sill asks a router for its internet address. Settings ›
Remote Access said "Your router didn’t say. You’ll find the address in its settings." and stopped there. The Mac then had
only its own IPv6 address to tell its devices, so an iPhone away from home dialed that alone; most routers let nothing in
from outside to such an address, and the port forward the person had made, on the router's IPv4 address, was never
dialed. The iPhone said "didn’t answer at 2a0a:…", with the advice for a changed address. They got in by writing their
address into Sill's settings with `defaults write`: the Address name field takes an address (`AddressParser`), and nothing
on either side said so.

**What changed, words only.**
- **The Mac** (`AddressNameEdit.needed`, `title`, `help`; pure, `Tests/checks/address-name`): while the router did not say its
  address (`HostStatus.Router.noAnswer`) and no name is saved, the row under it is titled "Address name", without
  "(optional)", and says: "Your router didn’t say its internet address, so your devices can’t learn it. Enter it here as the
  router’s settings show it, or the router’s dynamic DNS name. Add :port if the router forwards a different outside port."
  In every other case the row is as it was. The router's own row keeps its sentence.
- **The device** (`RemoteCopy.dialFailure`, `onlyIPv6`; `Tests/checks/remote-rules`): a dial that got no answer at an IPv6
  address, and had no other way in from the internet (no name, no IPv4 address, among the Mac's list and the typed
  addresses), says: "‹Mac› didn’t answer at ‹address›. Most routers let nothing in to an address like this. In Sill’s
  Settings on the Mac, enter your home’s internet address as the address name, then connect at home once. If your
  provider shares that address among homes, use a VPN instead." With another
  way in beside it, at an IPv4 address, at a name, over a VPN and for every other failure the words are as before.

**Decisions.** No new row, switch or control. The address is not looked up from outside (a service on the internet would
have to be asked, and Sill asks none). The device goes by every address the dial had, not by the one that failed alone: a
Mac that lists its IPv6 address before its router's would otherwise be told to enter what it already has.

**Verified (2026-12-25, with a device connected to this Mac, so no check was compiled to run here):** each of the four
changed sources type-checks (`tc.sh`, `tc-ios.sh` as Debug and Release); every mutant pattern of `address-name` (29) is
found once, and the 146 older patterns of `remote-rules` are found as often as on main; the eight new ones once.

**Not verified:** the checks themselves and their mutants (CI runs the checks; the mutants wait for a quiet Mac:
`Tests/checks/address-name/run.sh --mutants`, and of `remote-rules` the eight named "V6"). The pane with the longer words
was not looked at: a preview needs a build of SillMenuBar. No router of the kind in the report is here.

**An independent review (2026-12-26).** The device's sentence was also said to a home whose provider shares one address among many
(the Mac's own Settings then say "a port forward can’t reach this Mac. Use a VPN"), and to one behind two routers: the Mac gives a
device its router's address only when it is a plain internet one (`RemoteAccess.swift`, `routerIPv4`). There, entering the address
does not help. The device cannot tell the cases apart, so the sentence names the VPN as well. A new mutant holds it.
