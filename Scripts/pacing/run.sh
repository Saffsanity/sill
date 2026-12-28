#!/bin/bash
# The pacing harness (docs/remote-bundle-plan.md §3 and §11, H3): the host's pacing away from home
# and at home (HomePacing), base against new, with no encoder, no Screen Recording and no device.
# Each case runs a host, a shaped path and a device (or several), all on loopback:
#   - the host (main.swift, built by build.sh): StreamServer.swift as it is at BASE (base) and in
#     the working tree (new), serving a remote session over RemoteTLS's TLS 1.3 parameters (home: a
#     home client over plain TCP), fed fake frames of the case's sizes (a keyframe when asked for
#     and every 4 s);
#   - bottleneck.py: a downlink of R Mbit/s behind a Q-byte queue, D ms of round trip (or, for the
#     remote door's slow-link cases, Scripts/sillrelay.py: R Mbit/s read from the host through a
#     64 KB buffer, D ms of round trip, a blackhole after S s);
#   - device.py: the iPad's reader, pings, stats and liveness (--liveness-bytes: MessageReader's);
#     several at once for a case that names them (run.py's DEVICES), or one behind each of two relays.
# Then summarize.py's table: every run, and each case's base and new side by side with the new
# build's gate. Its exit status is the number of runs that could not run, plus one if a gate
# failed. A run starts only while the load average is under 20 (it waits up to 20 minutes), and one
# that ends with the load at 20 or more is run again (twice at most): the host, the relay and the
# device share the Mac's cores with whatever else runs, and a busy Mac makes a stalled path of any
# link. Each run's load at its start and end is in the matrix's load.txt.
#
#   Scripts/pacing/run.sh                  the gate cases once each (about 18 minutes)
#   Scripts/pacing/run.sh --full           the plan's H3 matrix and H4: every case, real24, kf25m32
#                                          and bigkf8 three times each (about 40 minutes)
#   Scripts/pacing/run.sh --cases real24,dip [--repeat 3]
#   Scripts/pacing/run.sh --base 8b0d418   compare with another commit (default origin/main)
#   Scripts/pacing/run.sh --sound --cases real24,kf25m32,restartkf,stillend
#                                          the working tree without the Mac's sound (as "base") against
#                                          the same with it (as "new": the host's and device.py's --audio;
#                                          docs/audio-plan.md H6), so the gates judge the run with sound
#   Scripts/pacing/run.sh --home           every case at home (the four gates below and the rest of
#                                          docs/steps/2026-11-29-home-pacing.md's, about 30 minutes)
#   Scripts/pacing/run.sh --icons          the picture before the icons (issue #427, CatalogHold): the
#                                          icons… cases below, about 20 minutes
#   Scripts/pacing/run.sh --weak           a weak link at home (0.5, 1 and 2 Mbit/s, with and without 2 % loss): when the
#                                          first picture comes and whether the Mac drops the device (12 runs, about 10 minutes)
#   Scripts/pacing/run.sh --below-low      streams of 0.5, 0.75 and 1 Mbit/s on links of 1 and 2, at home and away: the first
#                                          picture and how far behind; and the 0.75 (Very Low) with the sound
#                                          on, and on a link of 50 (30 runs, about 20 minutes)
#   Scripts/pacing/run.sh --list           the cases and their arguments
#   Scripts/pacing/run.sh --max-seconds 53 every case at most 53 s, so no host runs a minute (run.py gives
#                                          it 6 s more); gates that count a minute count what ran
#   Scripts/pacing/summarize.py DIR        the table again, from a finished matrix
# Everything goes to .build/pacing (git-ignored): the two packages, the device's key, and each
# matrix's runs in .build/pacing/runs/<date-time>/.
#
# The cases (host arguments -- relay arguments -- device arguments; frame sizes in bytes):
#   real24   1.5 MB keyframes, 30 KB deltas, 24 Mbit/s, 70 ms: the 2026-09-25 hotspot loop at
#            Retina scale (base 39.5 fps and 13 drops a minute; new about 60 fps and none)
#   kf25m32  2.5 MB keyframes, 20 KB deltas, 32 Mbit/s (46 % load): base 1.4 fps, new about 60
#   bigkf8   1.5 MB keyframes, 8 KB deltas, 8 Mbit/s (85 % load): bistable, recorded
#   slowkfB  1.6 MB keyframes on 2 Mbit/s with MessageReader's liveness: no loss, 55 fps or more
#            after the first keyframe
#   ext120   Extreme at 120 fps: 2 MB keyframes, 312.5 KB deltas through 600 Mbit/s: never a drop
#   dip      Low's sizes, 8 Mbit/s with 0.5 from 20 s to 32 s behind a 1 MB queue: no loss, the
#            frame age back at 45 ms within 10 s of the dip's end
#   relay2   the remote door's slow link (the plan's H4; the remote plan's H14): sillrelay.py at
#            2 Mbit/s and +150 ms for 90 s, a stream the size of the synthetic host's (100 KB
#            keyframes, 2 KB deltas): no loss or eviction, a frame in every 5 s, keyframes a minute
#            no more than its base run's
#   blackhole  the same path going dead both ways 5 s into the connection (the remote plan's H15):
#            the host drops the device for its silence about 13 s after it connected (5 + 8)
#   stillend Pro · Retina-sized frames bigger than a 16 Mbit/s hotspot (60 KB deltas, so frames are
#            dropped all along) with the window going still for 8 s three times: the device comes
#            to show the last frame before each still spell (or that frame encoded again) within
#            5 s, not the picture from before a drop until the window next changes
#   restartkf  2.5 MB keyframes, 4 KB deltas on 32 Mbit/s (kf25m32's link), the stream restarting
#            0.1 s after a keyframe three times (a pick, a rotation or a settings change while a
#            keyframe is still being taken): the new stream's deltas follow its keyframe, nothing
#            dropped
#   The link's own cases (docs/remote-bundle-plan.md §6, H11; the new build's Link lines):
#   linkstill  slowkfB's sizes and liveness, the window still for 10 s from 31 s, while its second
#            keyframe is still crossing: never behind or stalled after the first keyframe
#   linkdead   Low's sizes on 8 Mbit/s, the path dead both ways from 20 s: stalled within 8 s (the
#            loopback path's buffers first take 0.7–1 MB)
#   linkdown   the same, the downlink alone at 0 from 20 s (the device's pings still arrive): behind
#            within 3 s of the end of the host's first second withholding frames, never stalled
#   linkrestart  over8's stream on its 8 Mbit/s link, restarting twice at the same quality (a window
#            picked, a rotation: --restart-at): behind within 5 s of the first keyframe and never
#            fine after it, reset included, since a restart that keeps the quality keeps the
#            judgement (the review of 2026-09-27: clearing it there made the device's line go and
#            come back, spoken again, a few seconds later)
#   and the link's gates on real24 (never behind), over8 (behind within 5 s, carried within 20 % of
#   8 Mbit/s, Low suggested for Pro), dip (behind within 3 s of the end of the host's first second
#   withholding frames, which waits for the dip's 1 MB queue to fill; fine within 10 s of its end),
#   slowkfB (never behind or stalled after the first keyframe) and home (never behind)
#   At home (docs/steps/2026-11-24-home-backlog.md and 2026-11-29-home-pacing.md; issues #359 and
#   #442: a home client that reads slower than the stream, and one whose link carries the stream but
#   takes a Retina keyframe slowly; every run's host memory is sampled, NAME.rss.txt, and stops at
#   400 MB), in the default set:
#   homeslow  Balanced-sized frames (100 KB keyframes, 25 KB deltas at 60 fps) on a 6 Mbit/s home
#            link, the path dead both ways from 35 s: the frame age settles and the host's memory
#            stays flat (main: both grow, half the frames keyframes), then one "dropping" line
#   homefive  the same with five connections from one device (DEVICES=5, the iPad app on a Mac with
#            five windows), the path dead from 22 s: each settles, the stream stays deltas
#   homecable Pro · Retina-sized frames (1.5 MB keyframes, 83 KB deltas) on a 400 Mbit/s cable:
#            nothing dropped, the same as base
#   homestall Balanced-sized frames (250 KB keyframes, 31 KB deltas) on a 50 Mbit/s Wi-Fi that stalls
#            for 1.5 s at 12 s: the frame age back at 45 ms within 5 s (main: the storm the stall
#            starts, a keyframe every other frame, outlives it)
#   and with --home (or --full) the rest, named as the comparison of #432 and #443 named them
#   (sill-handoff/next/home-backlog/compare-443; their gates are summarize.py's):
#   r359at4, r359at6, r359at9  issue #359's stream (a 1710x1106 Desktop at 15 Mbit/s: 250 KB keyframes,
#            31 KB deltas) through 4, 6 and 9 Mbit/s: bounded, the host's memory flat
#   r359five6  five connections of it, each on its own 6 Mbit/s
#   h442k25at20low, h442k15at30mid, h442k25at40mid  issue #442's case: the connect burst (190 icons)
#            then 2.5 MB keyframes with Low's 8 KB deltas on 20 Mbit/s, 1.5 MB and 31 KB on 30, 2.5 MB
#            and 31 KB on 40: a link that carries the stream but takes a Retina keyframe slowly
#   h442k05at20mid, h442k05at40low, h442pause30mid, h442pause20low  the same with smaller keyframes,
#            and with the link paused 0.3 s and 1 s
#   h442fps120at40  1.5 MB keyframes and 15.6 KB deltas at 120 fps on 40 Mbit/s
#   good300fps60, good300fps120, loopfps60, loopfps120  good links (300 Mbit/s; unshaped loopback),
#            Retina keyframes at 60 and 120 fps: no worse than base, nothing new named
#   gpause300, gpause50, gpause300x120, gpause600x120  pauses of 0.1-0.3 s on good links at 60 and
#            120 fps (only the 120 fps ones overflow the loopback's own buffers)
#   two6and300, two6and300ret  two devices, each behind its own relay: one on 6 Mbit/s, one on 300
#            (Balanced and Retina sizes): the one that keeps up gets no more keyframes than the
#            encoder's own (one every 4 s), the slow one stays bounded
#   snd6, snd20, sndstill6  the Mac's sound on (the host's and the device's --audio) on 6 Mbit/s, on
#            20 Mbit/s with 1.5 MB keyframes and two 0.5 s pauses, and with the window still: the
#            sound skipped (aud.drop) stays near none
#   still6     the window still for 8 s twice right after losses on 6 Mbit/s: the last frame shown
#   restart6   the stream restarting three times on 6 Mbit/s with a backlog queued
#   The picture before the icons (issues #427 and #484, CatalogHold; with --icons or --full), away through
#   sillrelay.py, which hides 64 KB from the host's TCP, and 380 ms of round trip: 119 icons and 11
#   thumbnails every 6 s, as the issue measured them:
#   icons03, icons1, icons4  Low's sizes (150 KB keyframes, 8 KB deltas at 60 fps) and the sound on 0.3,
#            1 and 4 Mbit/s: the first picture's time (27, 9 and 3 s in the issue)
#   iconsfit03, iconsfit1  a stream that just fits: 0.25 Mbit/s at 15 fps on 0.3 Mbit/s, and 0.5 Mbit/s at
#            30 fps with the sound on 1: how far the picture trails while the icons come
#   iconspick1  icons1 with nothing streaming until 1.5 s after the device connected (--pick-after): the
#            device asks for the Desktop on its first window list
#   iconsstill1  icons1's link with nothing streaming at all: the icons of a device that only lists windows
#   iconsfit03d, iconsfit1d, iconsstill1d  the same three on a path whose TCP ends at the device, as a VPN's
#            does (bottleneck.py --tell: the harness's own ends at the relay, which hides its queue)
#   iconsgood  Balanced's sizes on a good link away (40 Mbit/s, 40 ms, --tell): the icons come as fast as the
#            link takes them once the picture is there
#   A weak link (2026-12-28), with --weak and --below-low, this tree alone (no base, no gate: summarize.py's weak table
#   records them). No relay: the server's own TestLink (the host's --link) is the link, since a relay's loopback sockets
#   take 0.3-1 MB from the host at once, 5-16 s of a 0.5 Mbit/s link, and the rules under test go by what was taken:
#   weakW05 weakW1 weakW2  a window at Balanced (250 KB keyframes, 31 KB deltas at 60 fps) on 0.5, 1 and 2 Mbit/s, 40 ms
#   weakR05 weakR1 weakR2  the same at Pro · Retina (1.5 MB and 83 KB); each with an l at the end: 2 % lost, 10 ms jitter
#   weakH050at1 …  streams of 0.5, 0.75 and 1 Mbit/s in all (30 fps; keyframes of 56, 75 and 90 KB every 4 s) at home on 1 and
#            2 Mbit/s, with an l the same loss; weakA… the same away (TLS, the remote door's rules)
#   --full adds ext60 (Extreme at 60 fps, 400 Mbit/s), fastbig (150 KB deltas on 100 Mbit/s),
#   low, switch (Pro-sized to Low-sized at 30 s), over8 (a stream bigger than the link), slowkf
#   (the old device's liveness: whole messages), home (a home client, plain TCP: unchanged),
#   homeext (Extreme at 120 fps at home, 2 MB keyframes and 312.5 KB deltas, on 600 Mbit/s), the
#   home cases and the icons… cases above.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="$root/.build/pacing"
base=origin/main full=0 repeat=1 only="" list=0 sound=0 cap=0 homeonly=0 iconsonly=0 weakonly=""
while [ $# -gt 0 ]; do
    case "$1" in
        --base) base="$2"; shift 2 ;;
        --full) full=1; shift ;;
        --repeat) repeat="$2"; shift 2 ;;
        --cases) only="$2"; shift 2 ;;
        --list) list=1; shift ;;
        --sound) sound=1; shift ;;
        --home) homeonly=1; shift ;;
        --icons) iconsonly=1; shift ;;
        --weak) weakonly=drop; shift ;;
        --below-low) weakonly=rate; shift ;;
        --max-seconds) cap="$2"; shift 2 ;;
        -h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
        *) echo "usage: Scripts/pacing/run.sh [--full | --home | --icons | --weak | --below-low] [--cases a,b] [--repeat N] [--base REF] [--sound] [--max-seconds S] [--list]" >&2; exit 2 ;;
    esac
done

# name|seconds|repeats in --full|DOOR|RELAY|host args -- relay args [-- relay B args] -- device args
# (DOOR: the host's door run.py waits for; RELAY: bottleneck.py or Scripts/sillrelay.py; a relay B
# puts a second device behind a relay of its own)
cases=(
  "real24|45|3|Remote|bottleneck|--kf 1500000 --delta 30000 -- --rate-mbps 24 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "kf25m32|40|3|Remote|bottleneck|--kf 2500000 --delta 20000 -- --rate-mbps 32 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "bigkf8|45|3|Remote|bottleneck|--kf 1500000 --delta 8000 -- --rate-mbps 8 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "slowkfB|50|1|Remote|bottleneck|--kf 1600000 --delta 1000 --gop 30 --icons 20 -- --rate-mbps 2 --delay-ms 70 --queue-bytes 262144 -- --reconnect --liveness-bytes"
  "ext120|25|1|Remote|bottleneck|--kf 2000000 --delta 312500 --fps 120 -- --rate-mbps 600 --delay-ms 6 --queue-bytes 262144 -- --reconnect"
  "dip|60|1|Remote|bottleneck|--kf 150000 --delta 8000 -- --rate-mbps 8 --delay-ms 70 --queue-bytes 1048576 --rate-at 20:0.5,32:8 -- --reconnect"
  "relay2|90|1|Remote|sillrelay|--kf 100000 --delta 2000 -- --rate-mbps 2 --delay-ms 150 -- --reconnect --liveness-bytes"
  "blackhole|30|1|Remote|sillrelay|--kf 100000 --delta 2000 -- --rate-mbps 2 --delay-ms 150 --blackhole-after 5 -- --reconnect --liveness-bytes"
  "stillend|55|1|Remote|bottleneck|--kf 1500000 --delta 60000 --still-at 12:8,27:8,42:8 -- --rate-mbps 16 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "restartkf|40|1|Remote|bottleneck|--kf 2500000 --delta 4000 --restart-at 10:0.1,20:0.1,30:0.1 -- --rate-mbps 32 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "linkstill|55|1|Remote|bottleneck|--kf 1600000 --delta 1000 --gop 30 --icons 20 --still-at 31:10 -- --rate-mbps 2 --delay-ms 70 --queue-bytes 262144 -- --reconnect --liveness-bytes"
  "linkdead|35|1|Remote|bottleneck|--kf 150000 --delta 8000 -- --rate-mbps 8 --delay-ms 70 --queue-bytes 262144 --blackhole-at 20 -- --reconnect --liveness-bytes"
  "linkdown|35|1|Remote|bottleneck|--kf 150000 --delta 8000 -- --rate-mbps 8 --delay-ms 70 --queue-bytes 262144 --rate-at 20:0 -- --reconnect --liveness-bytes"
  "linkrestart|45|1|Remote|bottleneck|--kf 1500000 --delta 60000 --bitrate 40000000 --restart-at 20:0.1,30:0.1 -- --rate-mbps 8 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "homeslow|45|1|Home|bottleneck|--kf 100000 --delta 25000 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 --blackhole-at 35 -- --plain --reconnect"
  "homefive|30|1|Home|bottleneck|--kf 100000 --delta 25000 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 --blackhole-at 22 -- --plain --reconnect"
  "homecable|30|1|Home|bottleneck|--kf 1500000 --delta 83000 --home -- --rate-mbps 400 --delay-ms 2 --queue-bytes 262144 -- --plain"
  "homestall|30|1|Home|bottleneck|--kf 250000 --delta 31000 --home -- --rate-mbps 50 --delay-ms 5 --queue-bytes 262144 --rate-at 12:0,13.5:50 -- --plain --reconnect"
)
# At home, with --home or --full (the comparison of #432 and #443, sill-handoff/next/home-backlog/compare-443).
home_cases=(
  "r359at4|45|1|Home|bottleneck|--kf 250000 --delta 31000 --home -- --rate-mbps 4 --delay-ms 10 --queue-bytes 262144 -- --plain --reconnect"
  "r359at6|45|1|Home|bottleneck|--kf 250000 --delta 31000 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 -- --plain --reconnect"
  "r359at9|45|1|Home|bottleneck|--kf 250000 --delta 31000 --home -- --rate-mbps 9 --delay-ms 10 --queue-bytes 262144 -- --plain --reconnect"
  "r359five6|40|1|Home|bottleneck|--kf 250000 --delta 31000 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 -- --plain --reconnect"
  "h442k25at20low|40|1|Home|bottleneck|--kf 2500000 --delta 8000 --icons 190 --home -- --rate-mbps 20 --delay-ms 5 --queue-bytes 262144 -- --plain --reconnect"
  "h442k05at20mid|40|1|Home|bottleneck|--kf 500000 --delta 31000 --icons 190 --home -- --rate-mbps 20 --delay-ms 5 --queue-bytes 262144 -- --plain --reconnect"
  "h442k15at30mid|40|1|Home|bottleneck|--kf 1500000 --delta 31000 --icons 190 --home -- --rate-mbps 30 --delay-ms 5 --queue-bytes 262144 -- --plain --reconnect"
  "h442k05at40low|40|1|Home|bottleneck|--kf 500000 --delta 8000 --icons 190 --home -- --rate-mbps 40 --delay-ms 5 --queue-bytes 262144 -- --plain --reconnect"
  "h442k25at40mid|40|1|Home|bottleneck|--kf 2500000 --delta 31000 --icons 190 --home -- --rate-mbps 40 --delay-ms 5 --queue-bytes 262144 -- --plain --reconnect"
  "h442pause30mid|45|1|Home|bottleneck|--kf 1500000 --delta 31000 --icons 190 --home -- --rate-mbps 30 --delay-ms 5 --queue-bytes 262144 --rate-at 15:0,15.3:30,30:0,31:30 -- --plain --reconnect"
  "h442pause20low|45|1|Home|bottleneck|--kf 500000 --delta 8000 --icons 190 --home -- --rate-mbps 20 --delay-ms 5 --queue-bytes 262144 --rate-at 15:0,15.3:20,30:0,31:20 -- --plain --reconnect"
  "h442fps120at40|40|1|Home|bottleneck|--kf 1500000 --delta 15600 --fps 120 --icons 190 --home -- --rate-mbps 40 --delay-ms 5 --queue-bytes 262144 -- --plain --reconnect"
  "good300fps60|40|1|Home|bottleneck|--kf 1500000 --delta 83000 --home -- --rate-mbps 300 --delay-ms 4 --queue-bytes 262144 -- --plain"
  "good300fps120|40|1|Home|bottleneck|--kf 2000000 --delta 156000 --fps 120 --home -- --rate-mbps 300 --delay-ms 4 --queue-bytes 262144 -- --plain"
  "loopfps60|40|1|Home|bottleneck|--kf 1500000 --delta 83000 --home -- --rate-mbps 10000 --delay-ms 0 --queue-bytes 262144 -- --plain"
  "loopfps120|40|1|Home|bottleneck|--kf 2000000 --delta 312500 --fps 120 --home -- --rate-mbps 10000 --delay-ms 0 --queue-bytes 262144 -- --plain"
  "gpause300|48|1|Home|bottleneck|--kf 1500000 --delta 83000 --home -- --rate-mbps 300 --delay-ms 4 --queue-bytes 262144 --rate-at 10:0,10.1:300,20:0,20.2:300,30:0,30.3:300,40:0,40.15:300 -- --plain --reconnect"
  "gpause50|48|1|Home|bottleneck|--kf 250000 --delta 31000 --home -- --rate-mbps 50 --delay-ms 5 --queue-bytes 262144 --rate-at 10:0,10.1:50,20:0,20.2:50,30:0,30.3:50,40:0,40.15:50 -- --plain --reconnect"
  "gpause300x120|48|1|Home|bottleneck|--kf 2000000 --delta 156000 --fps 120 --home -- --rate-mbps 300 --delay-ms 4 --queue-bytes 262144 --rate-at 10:0,10.1:300,20:0,20.2:300,30:0,30.3:300,40:0,40.15:300 -- --plain --reconnect"
  "gpause600x120|48|1|Home|bottleneck|--kf 2000000 --delta 312500 --fps 120 --home -- --rate-mbps 600 --delay-ms 2 --queue-bytes 262144 --rate-at 10:0,10.1:600,20:0,20.2:600,30:0,30.3:600,40:0,40.15:600 -- --plain --reconnect"
  "two6and300|45|1|Home|bottleneck|--kf 250000 --delta 31000 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 -- --rate-mbps 300 --delay-ms 4 --queue-bytes 262144 -- --plain --reconnect"
  "two6and300ret|45|1|Home|bottleneck|--kf 1500000 --delta 83000 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 -- --rate-mbps 300 --delay-ms 4 --queue-bytes 262144 -- --plain --reconnect"
  "snd6|45|1|Home|bottleneck|--audio --kf 250000 --delta 31000 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 -- --plain --reconnect --audio"
  "snd20|45|1|Home|bottleneck|--audio --kf 1500000 --delta 31000 --home -- --rate-mbps 20 --delay-ms 5 --queue-bytes 262144 --rate-at 15:0,15.5:20,30:0,30.5:20 -- --plain --reconnect --audio"
  "still6|45|1|Home|bottleneck|--kf 250000 --delta 31000 --still-at 15:8,30:8 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 -- --plain --reconnect"
  "sndstill6|45|1|Home|bottleneck|--audio --kf 250000 --delta 31000 --still-at 15:8,30:8 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 -- --plain --reconnect --audio"
  "restart6|40|1|Home|bottleneck|--kf 250000 --delta 31000 --restart-at 10:0.1,20:0.1,30:0.1 --home -- --rate-mbps 6 --delay-ms 10 --queue-bytes 262144 -- --plain --reconnect"
)
full_cases=(
  "ext60|25|1|Remote|bottleneck|--kf 2000000 --delta 312500 --fps 60 -- --rate-mbps 400 --delay-ms 6 --queue-bytes 262144 -- --reconnect"
  "fastbig|40|1|Remote|bottleneck|--kf 1500000 --delta 150000 -- --rate-mbps 100 --delay-ms 20 --queue-bytes 1048576 -- --reconnect"
  "low|40|1|Remote|bottleneck|--kf 150000 --delta 8000 -- --rate-mbps 8 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "switch|50|1|Remote|bottleneck|--kf 1500000 --delta 30000 --sizes-at 30:150000:8000 -- --rate-mbps 24 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "over8|45|1|Remote|bottleneck|--kf 1500000 --delta 60000 --bitrate 40000000 -- --rate-mbps 8 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "slowkf|50|1|Remote|bottleneck|--kf 1600000 --delta 1000 --gop 30 --icons 20 -- --rate-mbps 2 --delay-ms 70 --queue-bytes 262144 -- --reconnect"
  "home|30|1|Home|bottleneck|--kf 150000 --delta 8000 --home -- --rate-mbps 20 --delay-ms 10 --queue-bytes 262144 -- --plain"
  "homeext|25|1|Home|bottleneck|--kf 2000000 --delta 312500 --fps 120 --home -- --rate-mbps 600 --delay-ms 2 --queue-bytes 262144 -- --plain"
)
# The picture before the icons (issues #427 and #484), with --icons or --full.
icons_cases=(
  "icons03|53|1|Remote|sillrelay|--audio --kf 150000 --delta 8000 -- --rate-mbps 0.3 --delay-ms 380 -- --reconnect --liveness-bytes --audio"
  "icons1|45|1|Remote|sillrelay|--audio --kf 150000 --delta 8000 -- --rate-mbps 1 --delay-ms 380 -- --reconnect --liveness-bytes --audio"
  "icons4|45|1|Remote|sillrelay|--audio --kf 150000 --delta 8000 -- --rate-mbps 4 --delay-ms 380 -- --reconnect --liveness-bytes --audio"
  "iconsfit03|53|1|Remote|sillrelay|--kf 30000 --delta 1500 --fps 15 -- --rate-mbps 0.3 --delay-ms 380 -- --reconnect --liveness-bytes"
  "iconsfit1|45|1|Remote|sillrelay|--audio --kf 40000 --delta 2000 --fps 30 -- --rate-mbps 1 --delay-ms 380 -- --reconnect --liveness-bytes --audio"
  "iconspick1|45|1|Remote|sillrelay|--audio --kf 150000 --delta 8000 --pick-after 1.5 -- --rate-mbps 1 --delay-ms 380 -- --reconnect --liveness-bytes --audio"
  "iconsstill1|45|1|Remote|sillrelay|--pick-after 600 -- --rate-mbps 1 --delay-ms 380 -- --reconnect --liveness-bytes"
  "iconsfit03d|53|1|Remote|bottleneck|--kf 30000 --delta 1500 --fps 15 -- --rate-mbps 0.3 --delay-ms 380 --queue-bytes 8000000 --tell -- --reconnect --liveness-bytes"
  "iconsfit1d|45|1|Remote|bottleneck|--audio --kf 40000 --delta 2000 --fps 30 -- --rate-mbps 1 --delay-ms 380 --queue-bytes 8000000 --tell -- --reconnect --liveness-bytes --audio"
  "iconsstill1d|45|1|Remote|bottleneck|--pick-after 600 -- --rate-mbps 1 --delay-ms 380 --queue-bytes 8000000 --tell -- --reconnect --liveness-bytes"
  "iconsgood|30|1|Remote|bottleneck|--kf 500000 --delta 30000 -- --rate-mbps 40 --delay-ms 40 --queue-bytes 8000000 --tell -- --reconnect --liveness-bytes"
)
# A weak link, with --weak (weak_cases) and --below-low (low_cases): the server's own TestLink, the new build alone.
weak_cases=() low_cases=()
for lossy in "" l; do
    path="delay=40"; [ -n "$lossy" ] && path="delay=40,jitter=10,loss=2"
    for size in "W|--kf 250000 --delta 31000" "R|--kf 1500000 --delta 83000"; do
        for rate in "05|0.5" "1|1" "2|2"; do
            weak_cases+=("weak${size%%|*}${rate%%|*}$lossy|40|1|Home|none|${size#*|} --home --link down=${rate#*|},$path -- -- --plain --reconnect --liveness-bytes")
        done
    done
    # A keyframe every 4 s and 119 deltas that make the rate up: 250, 375 and 500 KB in those 4 s.
    for size in "050|--kf 56000 --delta 1630" "075|--kf 75000 --delta 2521" "100|--kf 90000 --delta 3445"; do
        for rate in 1 2; do
            low_cases+=("weakH${size%%|*}at$rate$lossy|30|1|Home|none|${size#*|} --fps 30 --home --link down=$rate,$path -- -- --plain --reconnect --liveness-bytes")
            low_cases+=("weakA${size%%|*}at$rate$lossy|30|1|Remote|none|${size#*|} --fps 30 --link down=$rate,$path -- -- --reconnect --liveness-bytes")
        done
    done
done
# Very Low (docs/steps/2026-12-28-very-low.md): its stream with the Mac's sound on, and on a link with room to spare.
for rate in 1 2; do
    low_cases+=("weakH075at${rate}snd|30|1|Home|none|--audio --kf 75000 --delta 2521 --fps 30 --home --link down=$rate,delay=40 -- -- --plain --reconnect --liveness-bytes --audio")
    low_cases+=("weakA075at${rate}snd|30|1|Remote|none|--audio --kf 75000 --delta 2521 --fps 30 --link down=$rate,delay=40 -- -- --reconnect --liveness-bytes --audio")
done
low_cases+=("weakH075at50|30|1|Home|none|--kf 75000 --delta 2521 --fps 30 --home --link down=50,delay=5 -- -- --plain --reconnect --liveness-bytes")
low_cases+=("weakA075at50|30|1|Remote|none|--kf 75000 --delta 2521 --fps 30 --link down=50,delay=5 -- -- --reconnect --liveness-bytes")
# How many devices a case runs at once behind its one relay (run.py's DEVICES); one unless named here.
devices_for() { case "$1" in homefive|r359five6) echo 5 ;; *) echo 1 ;; esac; }
all=("${cases[@]}" "${home_cases[@]}" "${icons_cases[@]}" "${full_cases[@]}" "${weak_cases[@]}" "${low_cases[@]}")
if [ "$list" = 1 ]; then
    for c in "${all[@]}"; do IFS='|' read -r name secs reps door relay rest <<< "$c"; printf '%-9s %3s s  %-6s %-10s %s\n' "$name" "$secs" "$door" "$relay" "$rest"; done
    exit 0
fi
selected=()
if [ -n "$only" ]; then
    IFS=',' read -r -a wanted <<< "$only"
    for w in "${wanted[@]}"; do
        hit=""
        for c in "${all[@]}"; do [ "${c%%|*}" = "$w" ] && hit="$c"; done
        [ -n "$hit" ] || { echo "run.sh: no case '$w' (--list)" >&2; exit 2; }
        selected+=("$hit")
    done
elif [ "$weakonly" = drop ]; then
    selected=("${weak_cases[@]}")
elif [ "$weakonly" = rate ]; then
    selected=("${low_cases[@]}")
elif [ "$full" = 1 ]; then
    selected=("${cases[@]}" "${home_cases[@]}" "${icons_cases[@]}" "${full_cases[@]}")
elif [ "$iconsonly" = 1 ]; then
    selected=("${icons_cases[@]}")
elif [ "$homeonly" = 1 ]; then
    for c in "${all[@]}"; do IFS='|' read -r _ _ _ door _ <<< "$c"; [ "$door" = Home ] && [[ "$c" != weak* ]] && selected+=("$c"); done
else
    selected=("${cases[@]}")
fi

# Weak cases alone need no base.
sides="new"
for c in "${selected[@]}"; do [[ "$c" == weak* ]] || sides="base new"; done
if [ "$sides" = new ]; then "$here/build.sh" --new-only || exit 1; else "$here/build.sh" "$base" || exit 1; fi

runs="$out/runs/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$runs"
export PACING_OUT="$out" PACING_RUNS="$runs"
{
    echo "Pacing harness, $(date '+%Y-%m-%d %H:%M')"
    [ "$sides" = new ] || echo "base: $base = $(git -C "$root" rev-parse --short "$base"), StreamServer.swift md5 $(md5 -q "$out/base/Sources/Harness/StreamServer.swift")"
    dirty=""; git -C "$root" diff --quiet HEAD -- Sources/SillHost Sources/StreamProtocol Scripts/pacing || dirty=" with uncommitted changes"
    echo "new:  the working tree at $(git -C "$root" rev-parse --short HEAD)$dirty, StreamServer.swift md5 $(md5 -q "$out/new/Sources/Harness/StreamServer.swift")"
    if [ "$sound" = 1 ]; then echo "--sound: both runs are new's build; base's without the Mac's sound, new's with it (--audio on the host and the device)"; fi
} > "$runs/matrix.txt"

load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
busy() { [ "$(load1 | cut -d. -f1)" -ge 20 ]; }
# Waits (up to 20 minutes) for the load to fall under 20; false if it did not.
calm() {
    local waited=0
    while busy; do
        [ "$waited" -ge 1200 ] && return 1
        sleep 20; waited=$((waited + 20))
    done
}
missed=0
trap 'exit 130' INT TERM
for c in "${selected[@]}"; do
    IFS='|' read -r name secs reps door relay rest <<< "$c"
    if [ "$cap" -gt 0 ] && [ "$secs" -gt "$cap" ]; then secs="$cap"; fi
    n="$repeat"; if [ "$full" = 1 ] && [ -z "$only" ]; then n="$reps"; fi
    read -r -a argv <<< "$rest"
    for i in $(seq 1 "$n"); do
        for side in $sides; do
            [ "$side" = base ] && [[ "$name" == weak* ]] && continue      # its base has no TestLink
            run="$name-$i-$side"
            build="$side" args=("${argv[@]}")
            # --sound: new's build both times; the sound on the host (its args come first) and the device (last).
            if [ "$sound" = 1 ]; then build=new; [ "$side" = new ] && args=(--audio "${argv[@]}" --audio); fi
            for try in 1 2 3; do
                if ! calm; then
                    echo "$(date +%T) skipped $run: load $(load1)" | tee -a "$runs/load.txt"
                    missed=$((missed + 1)); break
                fi
                start="$(load1)"
                echo "$(date +%T) $run (${secs} s, load $start)" | tee -a "$runs/load.txt"
                if ! DOOR="$door" RELAY="$relay" DEVICES="$(devices_for "$name")" RSS_STOP_MB=400 \
                     python3 "$here/run.py" "$run" "$build" "$secs" "${args[@]}" > "$runs/$run.run.txt" 2>&1; then
                    echo "    $run did not run: $(tail -n 1 "$runs/$run.run.txt")" | tee -a "$runs/load.txt"
                    missed=$((missed + 1)); break
                fi
                if busy && [ "$try" -lt 3 ]; then
                    echo "    $run ended with the load at $(load1): again" | tee -a "$runs/load.txt"
                    continue
                fi
                echo "    $run ended with the load at $(load1)" >> "$runs/load.txt"
                break
            done
        done
    done
done
echo
python3 "$here/summarize.py" "$runs"
status=$?
echo
echo "The runs: $runs"
exit $((missed + (status != 0)))
