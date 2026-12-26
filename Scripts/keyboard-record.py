#!/usr/bin/env python3
"""Reads the keyboard's Debug record (Documents/keyboard-flash.log of a development build of Sill for iPhone and iPad, copied
off the device) and prints each MARK as a timeline a person can read: what Sill asked, what iOS reported, what the console
said, and what each refresh of the screen showed of the keyboard's windows, Sill's rows, the first responder and the input
views, in the seconds a trim keeps round the mark (KeyboardTrapRules, docs/steps/2026-12-26-keyboard-flash-trap.md).

  Scripts/keyboard-record.py FILE                 every mark of the file's last launch, then what is worth a look in it
  Scripts/keyboard-record.py FILE --all           every launch's marks
  Scripts/keyboard-record.py FILE --whole         the last launch whole, mark or no mark
  Scripts/keyboard-record.py FILE --from T --to T between two times of day (HH:MM:SS), mark or no mark
  Scripts/keyboard-record.py FILE --strict        exit 2 if a refresh's line cannot be read (the check's)

Matching a video: iOS's own Screen Recording, running while the record was made, shows the keyboard itself. The record says when
the screen began to be recorded (`recorded`), to the refresh; the timeline prints, for each line, the seconds since then, which
is where that moment is in the video, to within a few frames. A keyboard's rise seen in both then gives the rest: the first
refresh in which its view moved is the video's first frame in which it moves. A mark's own video (keyboard-flash-….mp4) ends at
the uptime its line names; the timeline says how many seconds before its end each line is.

It finds nothing by itself. What it flags is where to look, never a verdict. Works on a record from before the trap too (its
reports and holds; no refreshes). Python 3.9."""
import re
import sys

STAMP = re.compile(r'^(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)\.(\d\d\d) (.*)$')
REPORT = re.compile(r'^report (\w+): begin (\S+)(?: (\S+?))?, end (\S+)(?: (\S+?))?, (\d+) ms(.*)$')
UPTIME = re.compile(r'\(uptime (\d+\.\d+)\)')
PLACE = re.compile(r'(-?[\d.]+),(-?[\d.]+) (-?[\d.]+)×(-?[\d.]+)')
BEFORE, AFTER = 6.0, 2.0
DAYS = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
YEAR = 365 * 86400.0


def seconds(month, day, hour, minute, second, milli):
    return ((DAYS[month - 1] + day - 1) * 24 + hour) * 3600.0 + minute * 60 + second + milli / 1000.0


def since(mark, time):
    delta = time - mark
    if delta > YEAR / 2:
        delta -= YEAR
    if delta < -YEAR / 2:
        delta += YEAR
    return delta


def parse_frame(body):
    """`f <uptime> #<n> | key=value | key gone` -> (uptime, n, [(key, value or None)]), or None."""
    parts = body.split(' | ')
    head = parts[0].split(' ')
    if len(parts) < 2 or len(head) != 3 or head[0] != 'f' or not head[2].startswith('#'):
        return None
    try:
        uptime, number = float(head[1]), int(head[2][1:])
    except ValueError:
        return None
    changes = []
    for part in parts[1:]:
        if '=' in part:
            key, value = part.split('=', 1)
            changes.append((key, value))
        elif part.endswith(' gone'):
            changes.append((part[:-5], None))
        else:
            return None
    return uptime, number, changes


class Line:
    __slots__ = ('at', 'clock', 'body', 'kind', 'frame', 'order')

    def __init__(self, at, clock, body, order):
        self.at, self.clock, self.body, self.order = at, clock, body, order
        self.frame = None
        whole = body.split('  (the whole look')[0]
        if body.startswith('f '):
            self.kind, self.frame = 'frame', parse_frame(whole)
        elif body.startswith('MARK'):
            self.kind = 'mark'
        elif body.startswith('report '):
            self.kind = 'report'
        elif body.startswith('c '):
            self.kind = 'console'
        elif body.startswith('ask: '):
            self.kind = 'ask'
        elif body.startswith('trap: ') or body.startswith('clip: ') or body.startswith('turns: '):
            self.kind = 'trap'
        else:
            self.kind = 'sill'


def read(path):
    """The record as launches: [(header, [Line])], each launch's lines in the order of their times."""
    launches, bad, gaps = [], 0, 0
    with open(path, encoding='utf-8', errors='replace') as file:
        for order, raw in enumerate(file.read().split('\n')):
            if raw.startswith('===='):
                launches.append((raw, []))
                continue
            if raw.startswith('~~~~'):
                gaps += 1
                continue
            found = STAMP.match(raw)
            if not found:
                continue
            if not launches:
                launches.append(('==== (the launch\'s first line was trimmed)', []))
            month, day, hour, minute, second, milli = (int(found.group(i)) for i in range(1, 7))
            line = Line(seconds(month, day, hour, minute, second, milli), raw[6:18], found.group(7), order)
            if line.kind == 'frame' and line.frame is None:
                bad += 1
            launches[-1][1].append(line)
    for _, lines in launches:
        lines.sort(key=lambda line: (line.at, line.order))
    return launches, bad, gaps


def top_of_screen(value, screen_height):
    """A place in the top two fifths of the screen, with a height: where no keyboard belongs."""
    found = PLACE.search(value)
    if not found or not screen_height:
        return False
    y, height = float(found.group(2)), float(found.group(4))
    return height > 20 and y + height / 2 < screen_height * 0.4


def tell(lines, start, end, zero, out, video=None, clip_end=None):
    """Prints the lines between two times as a timeline, seconds from `zero`; returns what is worth a look."""
    look, state, notes = {}, {}, []
    screen_height = None
    last_ask = None
    keyboard_up = False
    dimmed = {}             # row -> when it stopped being whole
    away = None             # when the picture's input view stopped being first responder
    top_since = {}
    for line in lines:
        # The whole launch is replayed so the look is right as the span begins; only the span is printed.
        shown = start <= line.at <= end if start <= end else (line.at >= start or line.at <= end)
        delta = since(zero, line.at)
        when = '%+8.3f s' % delta
        if video is not None:
            when += '  video %7.3f' % since(video, line.at)
        if clip_end is not None and line.frame:
            when += '  clip -%.3f' % max(0.0, clip_end - line.frame[0])
        def say(tag, text):
            if shown:
                out.append('%s  %-5s %s' % (when, tag, text))
        if line.kind == 'frame':
            if line.frame is None:
                say('?', 'a refresh that cannot be read: ' + line.body[:80])
                continue
            uptime, number, changes = line.frame
            whole = '(the whole look' in line.body
            first = True
            for key, value in changes:
                before = state.get(key)
                if value is None:
                    state.pop(key, None)
                else:
                    state[key] = value
                if whole and before == value:
                    continue        # a mark's whole look says again what is so: only what was not known is printed
                tag = '#%d' % number if first else ''
                first = False
                text = '%s: %s' % (key, value if value is not None else 'gone') + (' (was: %s)' % before if before is not None and value is not None else '')
                if key.startswith('window ') and "(Sill's)" in key and value:
                    found = PLACE.search(value)
                    if found:
                        screen_height = float(found.group(4))
                if key.startswith('view ') and value and top_of_screen(value, screen_height):
                    text += '   <-- AT THE TOP OF THE SCREEN'
                    top_since.setdefault(key, line)
                elif key.startswith('view ') and key in top_since:
                    began = top_since.pop(key)
                    if shown:
                        notes.append('%s: %s was drawn in the top of the screen for %.0f ms' % (began.clock, key, since(began.at, line.at) * 1000))
                if key.startswith('row ') and value:
                    opacity = re.search(r' a([\d.]+)', value)
                    whole_row = opacity is not None and float(opacity.group(1)) >= 0.99
                    if not whole_row:
                        dimmed.setdefault(key, line)
                    elif key in dimmed:
                        began = dimmed.pop(key)
                        length = since(began.at, line.at)
                        if length < 1.0 and shown:
                            notes.append('%s: %s was not wholly drawn for %.0f ms, then was again' % (began.clock, key, length * 1000))
                if key == 'first responder' and value:
                    if value != "the picture's input view":
                        away = away or line
                    elif away is not None:
                        length = since(away.at, line.at)
                        if length < 1.5 and shown:
                            notes.append('%s: the first responder was %s for %.0f ms, then the picture\'s input view again' % (away.clock, before, length * 1000))
                        away = None
                if key == 'input view' and before and value and before.split(' ')[0] != value.split(' ')[0] and shown:
                    notes.append('%s: a new input view (%s for %s)' % (line.clock, value.split(' ')[0], before.split(' ')[0]))
                if key == 'picture' and value and 'FAILED' in value and shown:
                    notes.append('%s: the picture\'s layer failed' % line.clock)
                if key == 'a late refresh' and value and not whole and shown:
                    notes.append('%s: a late refresh, %s' % (line.clock, value))
                say(tag, text)
            continue
        if line.kind == 'report':
            found = REPORT.match(line.body)
            if found:
                name, duration = found.group(1), int(found.group(6))
                end_height = 0.0
                if found.group(5):
                    try:
                        end_height = float(found.group(5).split('×')[1])
                    except (IndexError, ValueError):
                        end_height = 0.0
                tall = end_height > 1 and 'Hide' not in name
                if name == 'WillShow' and tall:
                    asked = last_ask is not None and since(last_ask, line.at) <= 0.6
                    if keyboard_up and not asked and duration > 0 and shown:
                        notes.append('%s: iOS showed a keyboard again that was up already, with nothing of Sill\'s asked for in the 0.6 s before' % line.clock)
                if name == 'DidShow' and tall:
                    keyboard_up = True
                if name == 'DidHide':
                    keyboard_up = False
            say('iOS', line.body[7:])
            continue
        if line.kind == 'ask':
            last_ask = line.at
            say('ASK', UPTIME.sub('', line.body[5:]).rstrip())
            continue
        if line.kind == 'mark':
            say('MARK', UPTIME.sub('', line.body).rstrip())
            continue
        if line.kind == 'console':
            body = line.body[2:]
            if ('reload' in body and body.startswith('keyboard: reload')) and shown:
                notes.append('%s: the input views were reloaded to read where the keyboard is' % line.clock)
            if 'the picture was interrupted' in body and shown:
                notes.append('%s: %s' % (line.clock, body[:90]))
            say('says', body)
            continue
        if line.kind == 'sill' and ('→' in line.body or line.body.startswith('swap')):
            last_ask = line.at
        body = UPTIME.sub('', line.body).rstrip()
        say('trap' if line.kind == 'trap' else 'Sill', body[6:] if body.startswith('trap: ') else body)
    return notes


def main(argv):
    if len(argv) < 2 or argv[1] in ('-h', '--help'):
        print(__doc__)
        return 0 if len(argv) > 1 else 2
    path, flags = argv[1], argv[2:]
    launches, bad, gaps = read(path)
    strict = '--strict' in flags

    def time_of(flag):
        if flag not in flags:
            return None
        hour, minute, second = (float(x) for x in flags[flags.index(flag) + 1].split(':'))
        return hour * 3600 + minute * 60 + second

    print('%s: %d launches, %d lines' % (path.split('/')[-1], len(launches), sum(len(lines) for _, lines in launches))
          + (', %d places where a trim took lines' % gaps if gaps else ''))
    if bad:
        print('%d refresh lines could not be read' % bad)
    chosen = launches if '--all' in flags else launches[-1:]
    marks = 0
    for header, lines in chosen:
        if not lines:
            continue
        print()
        print(header)
        refreshes = sum(1 for line in lines if line.kind == 'frame')
        trap = any(line.kind == 'trap' for line in lines)
        print('  %s to %s; %d refreshes written; the trap %s' % (lines[0].clock, lines[-1].clock, refreshes, 'was on' if trap else 'was not on (no Debug Mode, or a build before it)'))
        # When the screen began to be recorded, for a video's own time.
        video = None
        for line in lines:
            if line.frame:
                for key, value in line.frame[2]:
                    if key == 'recorded' and value and value.endswith('is being recorded'):
                        video = line.at
        if video is not None:
            print('  the screen was being recorded from %s on at the latest: "video" is the seconds since' % next(l.clock for l in lines if l.at == video))
        spans = []
        day = lines[-1].at - (lines[-1].at % 86400)
        if '--from' in flags or '--to' in flags:
            spans.append((day + (time_of('--from') or 0), day + (time_of('--to') or 86399.999), day + (time_of('--from') or 0), 'from %s' % flags[flags.index('--from') + 1] if '--from' in flags else 'to', None))
        elif '--whole' in flags:
            spans.append((lines[0].at, lines[-1].at, lines[0].at, 'the whole launch', None))
        else:
            last_mark = None
            for line in lines:
                if line.kind == 'mark':
                    # Two marks' lines for one screenshot (a tree whose recorder marks screenshots too) are one mark.
                    if last_mark is not None and abs(since(last_mark, line.at)) < 0.5:
                        continue
                    last_mark = line.at
                    clip_end = None
                    for other in lines:
                        if other.kind == 'trap' and other.body.startswith('clip: mark ') and 'its video is' in other.body and 0 <= since(line.at, other.at) < 30:
                            found = re.search(r'end at uptime (\d+\.\d+)', other.body)
                            if found:
                                clip_end = float(found.group(1))
                    spans.append((line.at - BEFORE, line.at + AFTER, line.at, UPTIME.sub('', line.body).split(';')[0].rstrip(), clip_end))
        for start, end, zero, title, clip_end in spans:
            marks += 1
            print()
            print('  ---- %s, at %s: seconds from it%s%s ----' % (title, next((l.clock for l in lines if l.at >= zero), '?'),
                                                                 '; "video": seconds into the screen\'s recording' if video is not None else '',
                                                                 '; "clip": seconds before the end of the mark\'s own video' if clip_end is not None else ''))
            out = []
            notes = tell(lines, start, end, zero, out, video, clip_end)
            for text in out:
                print('  ' + text)
            print('  worth a look: ' + ('nothing the reader knows to flag' if not notes else ''))
            for note in notes:
                print('    ' + note)
        if not spans:
            notes = tell(lines, lines[0].at, lines[-1].at, lines[0].at, [])
            print('  no mark in this launch. Worth a look in all of it: ' + ('nothing the reader knows to flag' if not notes else ''))
            for note in notes[:40]:
                print('    ' + note)
    if strict and bad:
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
