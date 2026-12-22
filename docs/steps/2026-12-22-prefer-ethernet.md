**Sill takes the Mac's Ethernet before its Wi-Fi by itself (2026-12-22, branch `prefer-ethernet` from `test-build-071` at 2eb97483).**

Noah, 2026-12-22, on community pull request #561's hidden "Ethernet only" setting: "Sill should prefer Ethernet by itself. Can that
be added? Tiers should be USB > Ethernet > Wi-Fi > Direct > VPN right?"

**What it was.** A Mac on Ethernet and Wi-Fi advertises one Bonjour service on every interface, and its name resolves to the
addresses of all of them. The device compared only its own end (Wired, Wi-Fi, Direct): from its Wi-Fi both of the Mac's addresses
look alike, so a dial of the row took whichever answered first. In Sill.log, all of it: 135 sessions came in on the Mac's Wi-Fi
(`%en0`) and 71 on its Ethernet (`%en13`, a dock's), 93 on the USB cable. A session that came in over the Wi-Fi then has two radio
hops on one channel: device to router, router to Mac.

**What it does.**
- The Mac says it. While its Ethernet and its Wi-Fi are on one network, its Bonjour record carries `e`: the Ethernet's address, its
  link-local address and the home door's port, sealed for the devices paired with it (`EthernetTXT`; `EthernetOffer` decides,
  `EthernetWatch` reads SCDynamicStore). It says it within a second of a cable plugged in or pulled.
- The device dials that place first, for 1 s, then the row as listed (`DiscoveryPolicy.firstDial`: USB, the Mac's Ethernet, this
  device's own Ethernet adapter, the row). One that did not answer is left out of the next connects for ten minutes.
- A running session follows (`pathPlan`): up to the Mac's Ethernet 2 s after it is said, by the hand-over the cable's move has
  (made before the old one breaks); down to its Wi-Fi 1 s after its last answer once the Mac has said that it went, 3 s when no word
  came; from a pulled USB cable straight to the Mac's Ethernet.
- The Mac tells each device which of its links the connection came in on (kind 16's `cameInOn`), so a session that found the
  Ethernet by itself is not moved there, and Stats for Nerds says it: "Wi‑Fi, to the Mac's Ethernet". On the Mac's menu card such a
  device's row ends in "Ethernet" (it said "Wired", which now means the USB cable alone).
