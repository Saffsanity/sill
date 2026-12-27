**Direct Wireless Connection rests while a device is connected another way (2026-12-23, branch `direct-off` from test-build-071-fixes-2 at 85acd38be).**

Noah, 2026-12-23: "I am worried specifically about the people like me, using Wi-Fi with Direct Connect on and almost never
used, and it is killing Wi-Fi performance." Then: "Or maybe we should just detect that problem and automatically turn off
Direct Connect?" Resting is that: nobody's choice is undone, and the choice costs nothing while a device streams.

## What makes the radio hop

The Bonjour registration that includes peer-to-peer Wi-Fi: the kernel counts it as an AWDL service, and the same service
registered with the flag alone gave the same stalls (docs/steps/2026-09-22-trackpad-stutter.md). A peer-to-peer listener
without a service counts as none. An open connection over awdl0 holds AWDL up too, also after the listener is gone
(docs/steps/2026-09-24-direct-wireless.md). So taking the service off the peer-to-peer interface ends it, unless a device is
connected directly. All of this was measured in September; none of it was measured again here.

## What it does

- `DirectRest` (pure): with the setting on, it rests while a device is connected another way and none directly; it is
  offered with no device connected, and under a direct one, whose own connection holds AWDL up anyway. 2 s before it rests
  (a device that comes and goes moves nothing); 10 s with nobody connected before it is offered again (one that drops and
  comes back finds the listener as it left it). Turned on beside a device on the network, it rests from the start.
- `StreamServer` carries it out with the replacement the setting has used since September: cancel, bind the same port,
  advertise 1.5 s later. Accepted connections do not depend on the listener. Resting disconnects nobody; only the setting
  turned off does, also when it is turned off while it rests. A direct device that the device gate held as it began to rest
  is let in.
- The setting reads on throughout: to devices (kind 16), in Settings, in what is saved. Nothing new on the wire.
- The status menu's subtitle says when it rests. Settings says that it rests, what that keeps a second device from, and what
  it still costs with no device connected.
- `DirectUse` (pure): on for 14 days without a direct connection, Sill for Mac says so once, in the menu and under the
  switch, with Turn Off and Keep On. Nothing turns off by itself. The days start at this version's first launch: nothing was
  noted before. Not an attention item: the menu bar icon does not change.
- The one-time switch-off with its notice (the fallback) was not built.

## The trades

- With no device connected the Mac's Wi-Fi still hops: resting cannot help there without stranding a device that needs it.
  That is what the hint is for.
- A second device that wants the direct path does not find the Mac while another is connected over the network. It finds it
  about 12 s after that one leaves. Its connect screen does not say why: it cannot reach the Mac to know.
- The kernel let go of AWDL about half a minute after its last use in September, so the first seconds of a stream may still
  stutter.
- Each rest and each offer takes the Mac off Bonjour for 1.5 s and a little: a device opening Sill just then sees it a
  moment later. Only with the setting on.

## Verified and not

See the pull request's description, and the handoff's next/direct-off/PROGRESS.md, for what ran and its numbers.
Not measured by an agent: the hop itself (`Scripts/direct-check/hop.py`, which turns this Mac's AWDL on).
