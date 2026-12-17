**Use the phone as the Mac’s default microphone from Desktop (2026-12-17, local follow-up to #415).**

A phone could offer its microphone to the Mac while an app that followed
the default input kept listening to a desk microphone. A Desktop button
now occupies the disabled Aa slot. It stays within reach when the person
picks a window during the call. The usual text size control returns there
when the tap ends. Manual sharing in Settings remains available. A tap
ends on a connection move. The new connection cannot claim the input
without another tap.

The Mac remembers the previous input by UID. It confirms the change to
the requesting window before the button lights. The driver, output and
per-app input settings stay as they were. A tap stops at the end of the
foreground stream. It can restore a microphone that a running call still
uses, so the README explains when to mute the call itself.

The first review found that a permission reply could beat scene activation.
Wait for both. A second window’s Share Microphone switch must not keep
this stream recording after Mic goes off. Pause manual sharing here until
it is enabled again. Keep the default input capability on state updates
when a packet refusal promotes another session. Listen for input changes
and track writes in both directions, including a re-tap during restore.

In a second review, a tap waiting behind a hold or fence could reach
another connection. The loopback check now covers a cancelled tap, a
hold that resumes and two kinds of handoff. The phone ends the tap
before moving. A permission answer deferred during the system alert
now gets used or discarded on the first foreground update. A later
click cannot activate a tap that lost the microphone to another window.

One more case arose when the same link resumed. A lock or loss of
microphone support could prevent the phone sending an end. Cancel a
queued tap whenever its button clears, even if the link stays open.
This failed six of eight cases before the change. All eight passed
afterwards, including the two controls that deliver an uncancelled tap.

The microphone check covers the optional fields, older peers and the
lifetime of a request. The mic-setup check uses simulated inputs to
exercise Core Audio delays, retries and manual overrides. A hardware
trial still needs both updated apps. Check the button with an app that
follows the default, a pinned app, a manual input change, backgrounding,
a lock, a dropped link and a quit. Use a private call.

Local results on December 17. Before the change the wire lost the request.
An inert controller failed nine selection and recovery checks. The Mac
release, iOS Simulator Debug and unsigned iPhone Release builds passed.
After the review, all 104 check groups passed again and the tests caught
all 20 targeted mutants. A receiver test with a dry sink and simulated
input changes checked the reply before a reader, capture demand, off, manual
override, lock, disconnect, a state update during packet handling and quit.
The phone’s control methods also passed with simulated permission callbacks
and two clients. These checks did not install either build or change the
test Mac’s input.
