**Keep Sill Microphone playing when its output changes (2026-12-16, Mac follow-up to #415 at 5e218f42).**

On macOS 27.3, selecting the hidden feed can itself cause an audio configuration
change. Sill tore down the engine, briefly told the phone the microphone was
unavailable and asked it to record again. The Duo started seven recordings in
about 1.3 seconds. The Mac then refused the microphone for a minute.

Check that the notification belongs to the current engine and that the output
matches the live feed. Leave a running player alone. If the engine stopped, clear
the player's buffers, resume on the same feed and reset the receiver's timeline.
Resuming the engine alone left the microphone silent even as packets arrived.
Keep the original reset path if the route is lost or the restart fails. The
recording limit, driver, wire format and iOS app are unchanged by this patch.

**Hardware check.** A MacBook Pro running macOS 27.3 and an iPhone Duo on iOS 27.3,
both running development builds of 0.7.1. With Share Microphone on and Sill in
front, opening the virtual input reproduced the failure. After the fix, two
separate starts produced a signal even when the Mac logged an engine stop.
With Sill Microphone selected as the Mac input, the last run sent 982 messages
and placed 9,820 audio packets over about 99 seconds with one recording start.
The tester reported a successful spoken request through a voice app. The phone
stopped capturing when the listener stopped. No audio was saved by the meter.

**On direct Wi-Fi.** With USB unplugged, the first connection used a VPN tunnel.
On reconnect, the Mac's active Sill socket and the return route both used Wi-Fi.
Core Audio stopped the engine during setup. The virtual microphone then delivered
a signal in all 60 one-second meter readings. The Mac accepted 599 messages, placed
5,982 audio packets and counted eight late, with one recording start. The tester
confirmed that the voice app followed the spoken request and responded. Voice was muted
and the original Mac input restored afterward.

**Over Tailscale.** With USB unplugged, the Mac routed the session through its VPN
interface. The connected peer matched Tailscale's direct peer throughout the checks.
The virtual input had a signal in all 60 one-second meter readings. The Mac accepted
629 messages and placed 6,276 audio packets, with one recording start and no late
packets reported. The tester confirmed the Tailscale connection worked during the
voice test. The Mac could not verify the phone's underlying network. Voice was
muted and the previous Mac input restored.

**Checks.** The original reset behavior failed both same-feed cases. The release
build and mic-setup, mic-host, mic-plugin, microphone, audio-playout and repo-rules
passed. The setup check caught 32 of 32 mutants. The hardware run used the
phone's auto-lock patch as well. All 104 pure checks passed in three batches.
Repeated failed engine starts, driver removal mid-call and an hour-long call
remain untested.

A later 15-minute Tailscale run used a signal meter, with no spoken commands.
The Mac accepted 9,000 messages and placed 89,749 audio packets. It counted 67
late packets in five one-second reports. No new recording format or connection
was needed. The late count measures missed playback deadlines, not IP packet loss.
