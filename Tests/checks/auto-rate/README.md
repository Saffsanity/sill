# `auto-rate`

**Checks:** Automatic Frame Rate's rule (docs/auto-frame-rate-plan.md): the steps from each rate (120, 60, 40, 30; from 80 only 40; 60 and 30 on a 60 Hz screen; never under 30), what a bad second is, down after 6 of 8 or 9 of 20 to half, up one step after 15 to 30 good seconds, a try that goes back and doubles the wait to 4 minutes, a wrong reading, a still picture, a device's clock that is wrong, a restart, another display, limit or quality, the log's lines; the plan's ten-minute tables; its 79 measured runs (`runs.txt`: pictures sent, kept back and the usual one's age and round trip, each second); Noah's own log played back (`log.txt`: its 106 short seconds of 52,045, one step down in all); and second by second the rule's model in Python (`model.py`, written first) on 400 made-up connections

**Compiles:** `Sources/SillHost/AutoFrameRate.swift` with `LinkJudge.swift` and StreamProtocol's `HostSettings.swift` (`build.sh`)
