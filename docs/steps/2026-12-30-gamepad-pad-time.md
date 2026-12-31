**The gamepad check's limit on finding the trackpad holds on a slow core: counted in instructions, not milliseconds (2026-12-30, branch `gamepad-pad-time` from main at 6861903).**

The `gamepad` check held "the pad found in under 5 ms", by the thread's own running, the best of three. That failed with nothing wrong:

- on GitHub's Mac, twice on 2026-12-30, in two runs that began within seven seconds of each other: 5.73 and 5.75 ms (runs 52763238015 and
  52763257951, each green in another run of the same commit);
- on this Mac, in a whole run of the checks while it was on battery at a load of 11;
- and every time when the check is put on the efficiency cores: `taskpolicy -b .build/checks/gamepad/check` reads 6.6 to 13.2 ms. That is the cause:
  a thread's own running takes three to six times as long on a slower core, for the same work. 2.2 to 2.3 ms on a performance core here.

**What changed (the check alone, no app code):** the limit is in the processor's count of instructions (`proc_pid_rusage`, `ri_instructions`), the fewest of
three tries. Measured: 40.9 million at the most, the same to three digits on performance and efficiency cores, in five runs. The limit is 90 million,
which is what 5 ms was on the Mac it was set on (2.2 ms and 40.9 million). Where a machine counts no instructions (it reads 0: a virtual machine may),
the limit is 20 ms of the thread's own running. The check's line says both numbers.

- **A fault for it:** "every control kept away from a hundred times over": the same pad, found with 15 times the instructions (633 million). No rule but
  this one can tell. Before, the list had no fault for the limit at all.
- **Decision:** instructions, not a looser limit in milliseconds. 20 or 30 ms everywhere would have let a search four times as slow pass on a fast core.
- **Verified here:** the check as usual and under `taskpolicy -b` (all 4,172,159 pass, both); the new fault caught; `repo-rules`.
- **Not known:** whether GitHub's Macs count instructions. If they do, the count there may differ by a few percent with another compiler; the limit has
  2.2 times the room. If they do not, the 20 ms rule holds there (5.7 ms was the most seen). This branch's own run on GitHub shows which.
- **Seen on the way, not changed:** the search itself takes 2.2 ms on a performance core and up to 13 ms on an efficiency core. It runs only when the
  controls change, but it is worth a look for a quicker search.
