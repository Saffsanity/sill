**A Virtual Desktop made anew for Color counts its own time as the main display, and a failed run of its check can be played again (2026-12-29, branch `vd-life-seed` from main at 4bb0e6e).**
`virtual-desktop` failed on GitHub twice in one night (runs 52440668824 and 52447600846, second attempt), each time in one of its
5,000 random sessions: "given back only when due", the main display since that very look. Its numbers were new at each run, so
neither could be played again.

The check first. It says its seed, first and last, and takes one: `SILL_CHECK_SEED=<seed>` is the same run,
and `SILL_CHECK_SESSION=<n>` prints every look of that session. Each session has numbers of its own from the seed.

The cause is the code's, in `VirtualDesktopLife.made`. macOS sometimes makes Sill's display the main one; Sill gives that place back
to the Mac's own screen once it has been so for 2 s, and never again in that display's life after macOS did not take it. When Color
changes and cannot change in place, another display takes the old one's place (a swap, #670), and `made` clears what was counted of the
old one, but not since when it was the main display. A removal and a make have a look with no display between them, which cleared it; a
swap has none. So: macOS kept the old display as the main one, a swap, and the new display is found the main one at the very next look:
its place was given back at once, not after 2 s. Played on main's code: seed 11000, session 4021 (main since 6.4 s, the swap at 9.2 s,
given back at 9.5 s; now at 11.7 s).

What a person would have seen: nothing they could tell. The main place goes back to the Mac's screen up to 2 s sooner, which is
where it goes anyway. In Sill it is rarer still than in the check: right after a swap the coordinator asks `handsBackAtMake`, twice, and a
display that came up as the main one is given back there, which clears the time. It takes macOS making it the main one
in the moment between that and the next look.

Changed: one line in `made`, and the same in the check's frozen copy of the rule before 2026-12-24, which got the swap on 12-25 with the
same fault. A written case and a mutant ("the next display inherits the main place's start").

How often, on main's code: 23 in 4000 runs of the 5,000 sessions, about 1 in 170. GitHub had 2 failures in one night's few runs, more than that
explains; both have the replayed one's rule and signature, and no other cause was found.

Also found: two of the counts that show the sessions did each thing could fall short by chance: "held, in place 0 times, under 1" in 1 run
of 400, "held, HDR waiting" 55 (under 60) once and 62 at the least in 400. HDR is now turned on or off three times as often in
those sessions: in 4,000 runs the least was 6 and 435, and every other count stayed clear of its floor too. The old code then fails 62 of
4,000 runs, so the sessions also find such a fault sooner. (Seed 11000's session is another one since.)

Verified: with the fix 0 of 4,000 runs of the sessions fail and 30 of 30 of the whole check pass; all 149 mutants of VirtualDesktopLife
caught (the other 483, whose files are unchanged, not run: each pattern still found once); repo-rules.

Not verified: a run on GitHub; the swap on a real Mac (nothing here made a display).
