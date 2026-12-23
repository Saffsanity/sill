**The battery audit's free wins: silence is not sent, a muted device gets no sound, the picture stops soon after you leave Sill, and small regular work that nobody sees is gone (2026-12-23, branch `battery-wins` from `test-build-071-fixes-2` at 85acd38be).**

Noah, 2026-12-23: "We want to optimize for battery life with our codebase", and "Don't overthink latency and battery, let's make
choices in the moment" / "Just need to consider both". The audit (the handoff's next/battery-audit/AUDIT.md) lists six wastes, A1 to
A6; each is a commit of its own here, so any one can be dropped. Its section B, the choices, is not touched.

## The wins

- **A1, silence is not sent** (docs/audio-plan.md, "Silence is not sent").
- **A2, a muted device gets no sound** (docs/audio-plan.md, "A muted device gets none"): it tells the Mac (kind 65), which sends it none
  and encodes none while nobody hears it.
