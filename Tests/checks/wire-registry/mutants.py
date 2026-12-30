#!/usr/bin/env python3
"""One change each to the source or to the registry, in memory; each must fail the check with the sentence it is for.
    python3 Tests/checks/wire-registry/mutants.py ROOT
The last line counts them ("N of M mutants caught"), which is what run_mutants in ../common.sh reads."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import check

REGISTRY = 'Tests/checks/wire-registry/registry.tsv'
KINDS = 'Sources/StreamProtocol/StreamMessage.swift'
HELLO = 'Sources/StreamProtocol/Compatibility.swift'
SOURCE = 'Sources/StreamProtocol/Switcher.swift'
STATS = 'iOSClient/StatsForNerds.swift'
MAC = 'Sources/SillMenuBar/HostSettings.swift'
T = '\t'

# (what it does, the sentence the check must say, [(file, old, new), …]); `old` is found exactly once in its file. A registry
# line is named by its first cells, tab between them, and `LINE:` before them means the whole line that begins so.
MUTANTS = [
    ('a new kind takes a number that is held for other work', 'keeps the number for',
     [(KINDS, '    case unknown = 255', '    case extra = 60\n    case unknown = 255')]),
    ('a new kind takes a number kept for the mutants', 'keeps the number for',
     [(KINDS, '    case unknown = 255', '    case extra = 250\n    case unknown = 255')]),
    ('a kind renamed', 'a number is never reused or renamed', [(KINDS, 'case gesture = 28', 'case gestures = 28')]),
    ('a second kind takes a number main has', 'is taken already', [(REGISTRY, 'LINE:kind\t23\thello\t', 'ADD:kind\t23\thelloAgain\tmain\tsomebody\tskipped')]),
    ('a claim of a number that is held', 'is taken already', [(REGISTRY, 'LINE:held\t60\t', 'ADD:kind\t60\tsomething\tclaimed\tsomebody\tskipped')]),
    ('a kind\'s line taken out', 'kind 23 (hello) is a case in StreamMessage.swift and has no line here', [(REGISTRY, 'LINE:kind\t23\thello\t', '')]),
    ('a later kind that does not say who is sent it', 'its last cell says who is sent it', [(REGISTRY, 'LINE:kind\t28\tgesture\t', 'kind\t28\tgesture\t0.4.0\tmain\t')]),
    ('a field retyped', 'a field is never renamed or retyped', [(HELLO, 'public var appIcon: String?', 'public var appIcon: Int?')]),
    ('a field renamed', 'field Hello.appIcon (since', [(HELLO, 'public var appIcon: String?', 'public var icon: String?')]),
    ('a field added without a line', 'field Hello.extra (Int?) is in the source and has no line here',
     [(HELLO, 'public var appIcon: String?', 'public var appIcon: String?\n    public var extra: Int?')]),
    ('a required field added to a message that shipped', 'came after its message did and is not optional',
     [(HELLO, 'public var appIcon: String?', 'public var appIcon: String?\n    public var extra: Int'),
      (REGISTRY, 'LINE:field\tHello.appIcon\t', 'ADD:field\tHello.extra\tInt\tmain\tsomebody\tskipped')]),
    ('a field\'s line retyped in the registry alone', 'a field is never renamed or retyped',
     [(REGISTRY, 'field\tHello.files\tInt?\t', 'field\tHello.files\tString?\t')]),
    ('two lines for one field', 'is taken already', [(REGISTRY, 'LINE:field\tHello.files\t', 'ADD:field\tHello.files\tInt?\tclaimed\tsomebody\tskipped')]),
    ('a new case in an enum a peer decodes, without a line', 'case StreamSource.display ((UInt32)) is in the source and has no line here',
     [(SOURCE, '    case window(UInt32)   //', '    case display(UInt32)\n    case window(UInt32)   //')]),
    ('a new case with a line and no gate', 'came after its enum did',
     [(SOURCE, '    case window(UInt32)   //', '    case display(UInt32)\n    case window(UInt32)   //'),
      (REGISTRY, 'LINE:case\tStreamSource.window\t', 'ADD:case\tStreamSource.display\t(UInt32)\tmain\tsomebody\tskipped')]),
    ('a case that changed what it carries', 'a case keeps its name and what it carries', [(SOURCE, '    case window(UInt32)   //', '    case window(UInt64)   //')]),
    ('a late case\'s gate taken out', 'came after its enum did', [(REGISTRY, 'LINE:case\tInputEvent.magnify\t', 'REPLACE-LAST-CELL:skipped')]),
    ('the protocol number raised in the source alone', 'a generation changes here first', [(HELLO, 'public static let current = 1', 'public static let current = 2')]),
    ('a stored key of the device renamed', 'key statsForNerds (since', [(STATS, 'static let key = "statsForNerds"', 'static let key = "statsForNerdsNow"')]),
    ('a stored key of the device added without a line', 'key Sill.extra is written or named in',
     [(STATS, 'static let key = "statsForNerds"', 'static let key = "statsForNerds"\n    static let extra = "Sill.extra"')]),
    ('a stored key of the Mac renamed', 'mackey hdr (since', [(MAC, 'static let hdr = "hdr"', 'static let hdr = "color"')]),
    ('a line with a cell too few', 'cells, not six', [(REGISTRY, 'LINE:kind\t13\ttick\t', 'kind\t13\ttick\t0.3.0\tmain')]),
    ('a release that is none', 'is no release and no state', [(REGISTRY, 'LINE:kind\t13\ttick\t', 'kind\t13\ttick\tsoon\tmain\tfloor')]),
]


def unclaimed_kind_mutants(registry):
    # Even an unshipped claim or a held number changes the diagnostic. Both
    # edits need a number with no line in this particular registry.
    lines, _ = check.parse_registry(registry)
    taken = {int(line.name) for line in lines if line.what in ('kind', 'held')}
    free = next((n for n in range(250) if n not in taken), None)
    if free is None:
        raise SystemExit('mutants: no unclaimed kind below 250 for the missing-line checks')
    return [
        ('a new kind takes a number without a line', f'kind {free} (extra) is a case in StreamMessage.swift and has no line here',
         [(KINDS, '    case unknown = 255', f'    case extra = {free}\n    case unknown = 255')]),
        ('a kind renumbered', 'is no case in StreamMessage.swift any more', [(KINDS, 'case tick = 13', f'case tick = {free}')]),
    ]


def edit(text, old, new, where):
    """`text` with the one edit; a registry line is addressed by how it begins."""
    if old.startswith('LINE:'):
        begins = old[5:]
        lines = text.split('\n')
        hits = [i for i, l in enumerate(lines) if l.startswith(begins)]
        if len(hits) != 1: raise SystemExit(f'mutants: {len(hits)} lines of {where} begin {begins!r}, not one')
        i = hits[0]
        if new.startswith('ADD:'): lines.insert(i + 1, new[4:])
        elif new.startswith('REPLACE-LAST-CELL:'): lines[i] = T.join(lines[i].split(T)[:-1] + [new[len('REPLACE-LAST-CELL:'):]])
        elif new == '': del lines[i]
        else: lines[i] = new
        return '\n'.join(lines)
    if text.count(old) != 1: raise SystemExit(f'mutants: {old!r} is in {where} {text.count(old)} times, not once')
    return text.replace(old, new)


def main(root):
    tree = check.read_tree(root)
    registry = open(os.path.join(root, REGISTRY), encoding='utf-8').read()
    clean = check.self_test() + check.verdict(tree, registry)
    if clean:
        print('the check fails before any mutant:'); print('\n'.join(clean[:10])); print('0 of 0 mutants caught'); return 1
    mutants = unclaimed_kind_mutants(registry) + MUTANTS
    caught = 0
    for what, sentence, edits in mutants:
        t, r = dict(tree), registry
        for path, old, new in edits:
            if path == REGISTRY: r = edit(r, old, new, path)
            else: t[path] = edit(t[path], old, new, path)
        said = check.verdict(t, r)
        ok = any(sentence in s for s in said)
        caught += ok
        print(f'{"caught" if ok else "NOT CAUGHT"}: {what}' + ('' if ok else f' (it said: {said[:2] or "nothing"})'))
    print(f'{caught} of {len(mutants)} mutants caught')
    return 0 if caught == len(mutants) else 1


if __name__ == '__main__':
    sys.exit(main(os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.getcwd()))
