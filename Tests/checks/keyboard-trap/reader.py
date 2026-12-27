"""Holds the reader (Scripts/keyboard-record.py) against the sample record the check wrote from the rules' own lines: every
refresh's line is read, and the timeline says what the sample holds. usage: reader.py READER SAMPLE"""
import subprocess, sys
reader, sample = sys.argv[1], sys.argv[2]
run = subprocess.run([sys.executable, reader, sample, '--strict'], capture_output=True, text=True)
out = run.stdout
fails = 0


def check(ok, name):
    global fails
    print(('ok   ' if ok else 'FAIL ') + name)
    fails += 0 if ok else 1


check(run.returncode == 0 and 'could not be read' not in out, 'the reader reads every refresh line the rules write (exit %d)' % run.returncode)
check('1 launches' in out and 'the trap was on' in out and '8 refreshes written' in out, 'the launch, its refreshes, and that the trap was on')
check('---- MARK 1: a screenshot, at 22:00:04.000' in out, "the mark, by its number and its time")
check('  -3.000 s  Sill  the Keyboard button: automatic → own' in out, "Sill's own line, three seconds before the mark")
check('  -2.999 s  ASK   the input views reloaded, for the person\'s keyboard' in out and '(uptime' not in out.split('ASK')[1].split('\n')[0],
      'the ask, with the uptime taken out of its words')
check('  -2.930 s  iOS   WillShow: begin 0,0 0×0, end 0,428 951×241, 383 ms' in out, "iOS's report")
check('  -2.929 s  says  keyboard timing: show 1: iOS\'s report came 69.2 ms after the ask' in out, "the console's line")
check('#2    input view: #3c0 8,60 935×567 a1.00, first responder, holds the person\'s keyboard (was: #3c0 8,60 935×567 a1.00, first responder, holds with nothing drawn)' in out,
      'a refresh: what changed, and what it was before')
check('view 2b0/0.0 UIInputSetHostView: 0,0 951×241 a1.00   <-- AT THE TOP OF THE SCREEN' in out, "a view of the keyboard's drawn at the top of the screen is pointed at")
check('view 2b0/0.0 UIInputSetHostView was drawn in the top of the screen for 8 ms' in out, 'and how long, under what is worth a look')
check('count typed: 13 (was: 12)' in out and 'count typed: 14 (was: 13)' in out, 'a key typed shows as a count, before the mark and after it')
check('  -0.800 s  says  duo: hinge flat 177.9°' in out, "the fold's line")
check('  +0.000 s  MARK  MARK 1: a screenshot; the 6 s before it and the 2 s after it are kept' in out, "the mark's own line at zero")
check('keyboard-flash-1798261234-001.mp4' in out and 'clip -' in out, "the mark's video by name, and each refresh's place before its end")
check(out.count('window UIWindow#1a0') == 1, "the mark's whole look says nothing again that the refreshes said already")
print('%d of the reader\'s checks failed' % fails if fails else "the reader's checks passed")
sys.exit(1 if fails else 0)
