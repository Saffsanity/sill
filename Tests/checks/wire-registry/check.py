#!/usr/bin/env python3
"""The wire's registry (Tests/checks/wire-registry/registry.tsv) held against the source: every kind number, every field of
every message, every case of every enum a peer decodes, every generation number and every stored key has ONE line there
with its owner, and the source may have nothing of these that the registry has not, nor the registry anything the source
lost. Python only; reads files, writes nothing.

    python3 Tests/checks/wire-registry/check.py ROOT            judge ROOT's source against ROOT's registry
    python3 Tests/checks/wire-registry/check.py ROOT --lines    print the lines the source would need (to paste, then edit)
    python3 Tests/checks/wire-registry/check.py ROOT --samples  JSON for Tests/checks/wire-floor: the first public build's
                                                                messages with every registered field set, and with its own alone

What it reads of the source (all of it text: nothing is compiled):
  kind     StreamMessageKind's cases, Sources/StreamProtocol/StreamMessage.swift
  field    the stored properties of every Codable type in Sources/StreamProtocol ("Hello.files"), with their Swift types
  case     the cases of every Codable enum there ("StreamSource.window"): a new one fails an older peer's whole message
  number   every static generation, version or current there ("SyncPolicy.current")
  key      what the iPhone and iPad app keeps in UserDefaults: every key it writes (AppStorage, set(_:forKey:), removeObject), read
           through its constants, and every "Sill.x" name in iOSClient
  mackey   the same for Sill for Mac and the host (Sources but StreamProtocol)

The rules are in `judge`, each with the sentence it fails with; `self_test` first proves on samples that the reader finds
what it is for, so a change of Swift's layout that blinds it fails the check instead of passing it.
"""
import os, re, sys

# ---------------------------------------------------------------- reading Swift

def strip_comments(src):
    """`src` without // and /* */ comments; strings and line breaks kept."""
    out, i, n, in_str, block = [], 0, len(src), False, 0
    while i < n:
        c = src[i]
        if block:
            if src.startswith('*/', i): block -= 1; i += 2; continue
            if src.startswith('/*', i): block += 1; i += 2; continue
            if c == '\n': out.append(c)
            i += 1; continue
        if in_str:
            out.append(c)
            if c == '\\' and i + 1 < n: out.append(src[i + 1]); i += 2; continue
            if c == '"' or c == '\n': in_str = False
            i += 1; continue
        if c == '"': in_str = True; out.append(c); i += 1; continue
        if src.startswith('//', i):
            j = src.find('\n', i); i = n if j < 0 else j; continue
        if src.startswith('/*', i): block = 1; i += 2; continue
        out.append(c); i += 1
    return ''.join(out)


STRING = re.compile(r'"(?:[^"\\\n]|\\.)*"')
TYPE = re.compile(r'(?:^|[\s;])(struct|enum|class|actor|extension|protocol)\s+([A-Za-z_][A-Za-z0-9_.]*)\s*(?:<[^>{]*>)?\s*(?::\s*([^{]*?))?(?:\s+where\s+[^{]*)?$')
PROPERTY = re.compile(r'^(?:@[A-Za-z]+(?:\([^)]*\))?\s+)*(?:(?:public|private|fileprivate|internal|package|nonisolated|private\(set\)|fileprivate\(set\)|package\(set\)|public\(set\))\s+)*(var|let)\s+(`?[A-Za-z_][A-Za-z0-9_]*`?)\s*:\s*([^=]+?)\s*(?:=.*)?$', re.S)
STATIC = re.compile(r'^(?:@[A-Za-z]+(?:\([^)]*\))?\s+)*(?:(?:public|private|fileprivate|internal|package|nonisolated)\s+)*static\s+(?:let|var)\s+(.*)$', re.S)
CASE = re.compile(r'^(?:indirect\s+)?case\s+(.*)$', re.S)


class Block:
    """One `{ … }` of a file: the text before it since the last statement (`head`), its own statements with every inner
    block folded to a mark, and the inner blocks."""
    def __init__(self, head):
        self.head, self.text, self.inner = head, [], []


def blocks(code):
    """The file as a tree of blocks; strings never open or close one."""
    masked = STRING.sub(lambda m: '"' + m.group(0)[1:-1].replace('{', '\x01').replace('}', '\x02') + '"', code)
    root = Block('')
    stack = [root]
    start = 0
    for i, ch in enumerate(masked):
        if ch == '{':
            before = masked[start:i]
            # the head is the statement the brace ends: back to the last line that does not continue one
            lines = before.split('\n')
            head = lines[-1]
            k = len(lines) - 2
            while k >= 0 and (head.strip() == '' or lines[k].rstrip().endswith((',', ':', '(')) or head.lstrip().startswith(('where ', ':', ','))):
                head = lines[k] + '\n' + head; k -= 1
            stack[-1].text.append(before)
            b = Block(head.strip())
            stack[-1].inner.append(b)
            stack.append(b)
            start = i + 1
        elif ch == '}':
            stack[-1].text.append(masked[start:i])
            done = stack.pop() if len(stack) > 1 else None
            if done is not None:
                body = ''.join(done.text).lstrip()
                stack[-1].text.append('\x04OBS' if body.startswith(('didSet', 'willSet')) else '\x04')
            start = i + 1
    stack[-1].text.append(masked[start:])
    return root


def statements(block):
    """A block's own statements: its lines, a line that ends in a comma joined to the next; inner blocks are marks."""
    text = ''.join(block.text).replace('\x01', '{').replace('\x02', '}')
    out, cur = [], ''
    for line in text.split('\n'):
        for part in split_top(line, ';'):
            part = part.strip()
            if not part: continue
            cur = (cur + ' ' + part) if cur else part
            if re.sub(r'(\x04OBS|\x04|\s)+$', '', cur).endswith(','): continue
            out.append(cur); cur = ''
    if cur: out.append(cur)
    return out


def split_top(text, sep=','):
    """`text` cut at each `sep` outside brackets and strings."""
    parts, depth, cur, quote = [], 0, '', False
    for ch in text:
        if ch == '"': quote = not quote
        if not quote:
            if ch in '([<': depth += 1
            if ch in ')]>': depth -= 1
            if ch == sep and depth == 0: parts.append(cur); cur = ''; continue
        cur += ch
    parts.append(cur)
    return parts


class Source:
    """What one Swift file declares: its types with what each conforms to, their stored properties, their cases and
    their static constants."""
    def __init__(self):
        self.types = {}      # path -> (keyword, conformance text)
        self.fields = {}     # Type.name -> Swift type
        self.cases = {}      # Enum.case -> raw value or payload ('' for none)
        self.statics = {}    # Type.name -> the literal it is set to (a string's text, or a number as written)

    def read(self, src):
        self._walk(blocks(strip_comments(src)), [])
        return self

    def _walk(self, block, path):
        for b in block.inner:
            m = TYPE.search(b.head.replace('\n', ' '))
            if not m: continue                              # a function's or a closure's body declares no member
            keyword, name, conforms = m.group(1), m.group(2), (m.group(3) or '')
            here = path + name.split('.')
            dotted = '.'.join(here)
            old = self.types.get(dotted)
            self.types[dotted] = (old[0] if old and keyword == 'extension' else keyword, ((old[1] + ', ') if old else '') + conforms)
            for s in statements(b):
                self._statement(s, dotted, self.types[dotted][0])
            self._walk(b, here)

    def _statement(self, s, dotted, keyword):
        observed = s.endswith('\x04OBS')
        computed = s.endswith('\x04') and not observed
        bare = s.replace('\x04OBS', '').replace('\x04', '').strip()
        if '\x04' in s and not (observed or computed):
            return                                          # a block in the middle: a function, an initializer
        m = STATIC.match(bare)
        if m:
            if computed: return
            for part in split_top(m.group(1)):
                pm = re.match(r'\s*([A-Za-z_][A-Za-z0-9_]*)\s*(?::\s*[^=]+?)?\s*=\s*(.+?)\s*$', part, re.S)
                if not pm: continue
                value = pm.group(2)
                sm = STRING.fullmatch(value)
                if sm and '\\(' not in value: self.statics[dotted + '.' + pm.group(1)] = value[1:-1]
                elif re.fullmatch(r'-?[0-9][0-9_]*', value): self.statics[dotted + '.' + pm.group(1)] = value.replace('_', '')
            return
        if bare.startswith(('func ', 'init', 'subscript', 'typealias ', 'import ', 'deinit')) or ' func ' in bare.split('(')[0]:
            return
        m = CASE.match(bare)
        if m and keyword == 'enum':
            for part in split_top(m.group(1)):
                pm = re.match(r'\s*(`?[A-Za-z_][A-Za-z0-9_]*`?)\s*(\(.*\))?\s*(?:=\s*(.+?))?\s*$', part, re.S)
                if pm: self.cases[dotted + '.' + pm.group(1).strip('`')] = (pm.group(3) or pm.group(2) or '').strip()
            return
        if computed: return
        m = PROPERTY.match(bare)
        if m and keyword in ('struct', 'class', 'actor'):
            rest = bare[m.start(2):]                        # "a: Int, b: String = x": each its own
            for part in split_top(rest):
                pm = re.match(r'\s*(`?[A-Za-z_][A-Za-z0-9_]*`?)\s*:\s*([^=]+?)\s*(?:=.*)?$', part, re.S)
                if pm: self.fields[dotted + '.' + pm.group(1).strip('`')] = re.sub(r'\s+', ' ', pm.group(2).strip())


def swift_files(root, *folders):
    out = []
    for folder in folders:
        for base, dirs, files in os.walk(os.path.join(root, folder)):
            dirs.sort()
            for f in sorted(files):
                if f.endswith('.swift'): out.append(os.path.relpath(os.path.join(base, f), root))
    return out


def read_tree(root):
    """Every Swift file of the two apps and the wire: path -> text."""
    return {p: open(os.path.join(root, p), encoding='utf-8', errors='replace').read() for p in swift_files(root, 'Sources', 'iOSClient')}


CODABLE = re.compile(r'\b(Codable|Decodable|Encodable)\b')
NUMBER_NAME = re.compile(r'generation|version|current', re.I)
SILL_NAME = re.compile(r'"(Sill\.[A-Za-z0-9_.\-]*[A-Za-z0-9_.])"')
KEY_ARG = r'("(?:[^"\\\n]|\\.)*"|[A-Za-z_][A-Za-z0-9_.]*)'
WRITES = [re.compile(r'@AppStorage\(\s*' + KEY_ARG + r'\s*[,)]'),
          re.compile(r'\.(?:set|removeObject)\s*\((?:[^()\n]|\((?:[^()\n]|\([^()\n]*\))*\))*?forKey:\s*' + KEY_ARG + r'\s*\)')]


def facts(tree):
    """What `tree` (path -> text) puts on the wire and keeps: dictionaries by registry section."""
    parsed = {p: Source().read(t) for p, t in tree.items()}
    proto = {p: s for p, s in parsed.items() if p.startswith('Sources/StreamProtocol/')}
    types = {}
    for s in proto.values():
        for name, (keyword, conforms) in s.types.items():
            old = types.get(name)
            types[name] = (old[0] if old and keyword == 'extension' else keyword, ((old[1] + ', ') if old else '') + conforms)
    codable = {name for name, (_, conforms) in types.items() if CODABLE.search(conforms)}
    out = {'kind': {}, 'field': {}, 'case': {}, 'number': {}, 'key': {}, 'mackey': {}}
    out['raw enums'] = sorted(n for n in codable if types[n][0] == 'enum' and re.search(r'\b(String|Int|UInt8|UInt16|UInt32|Int32)\b', types[n][1]))
    for s in proto.values():
        for k, v in s.cases.items():
            enum = k.rsplit('.', 1)[0]
            if enum == 'StreamMessageKind' and v.isdigit(): out['kind'][v] = k.rsplit('.', 1)[1]
            elif enum in codable: out['case'][k] = v
        for k, v in s.fields.items():
            if k.rsplit('.', 1)[0] in codable: out['field'][k] = v
        for k, v in s.statics.items():
            if NUMBER_NAME.search(k.rsplit('.', 1)[1]) and re.fullmatch(r'-?[0-9]+', v): out['number'][k] = v
    # Stored keys: every name the apps write under, read through their constants.
    constants = {}
    for p, s in parsed.items():
        for k, v in s.statics.items(): constants.setdefault(k, set()).add(v)
    def resolve(arg, own):
        if arg.startswith('"'): return [arg[1:-1]] if '\\(' not in arg else []
        name = arg[5:] if arg.startswith('Self.') else arg
        if '.' not in name:                                 # a constant of the type the line stands in: by this file's own
            found = {v for k, v in own.statics.items() if k.rsplit('.', 1)[1] == name}
            return sorted(found)
        found = set()
        for k, vs in constants.items():
            if k == name or k.endswith('.' + name): found |= vs
        return sorted(found)
    for p, text in tree.items():
        if p.startswith('Sources/StreamProtocol/'): continue
        side = 'key' if p.startswith('iOSClient/') else 'mackey'
        code = strip_comments(text)
        for m in SILL_NAME.finditer(code): out[side].setdefault(m.group(1), set()).add(p)
        for pattern in WRITES:
            for m in pattern.finditer(code):
                for key in resolve(m.group(1), parsed[p]):
                    if key and ' ' not in key: out[side].setdefault(key, set()).add(p)
    for side in ('key', 'mackey'):
        out[side] = {k: ', '.join(sorted({os.path.basename(x) for x in v})) for k, v in out[side].items()}
    return out


# ---------------------------------------------------------------- the registry

SECTIONS = ('kind', 'held', 'field', 'case', 'number', 'key', 'mackey')
ORDER = ['0.3.0', '0.3.1', '0.4.0', '0.5.1', '0.6.0', '0.6.1', '0.6.2', '0.7.0', 'main', 'claimed']
STATES = ORDER + ['held', 'never']


class Line:
    def __init__(self, n, cells):
        self.n = n
        self.what, self.name, self.what_is, self.since, self.owner, self.older = (cells + [''] * 6)[:6]


def parse_registry(text):
    """The registry's lines, and what is wrong with its shape."""
    lines, wrong = [], []
    for n, raw in enumerate(text.split('\n'), 1):
        if not raw.strip() or raw.startswith('#'): continue
        cells = [c.strip() for c in raw.split('\t')]
        if len(cells) != 6:
            wrong.append(f'line {n}: {len(cells)} cells, not six (what, name, is, since, owner, older peer), a tab between them')
            continue
        line = Line(n, cells)
        if line.what not in SECTIONS: wrong.append(f'line {n}: "{line.what}" is no section ({", ".join(SECTIONS)})')
        elif line.since not in STATES: wrong.append(f'line {n}: "{line.since}" is no release and no state ({", ".join(STATES)})')
        elif not line.name or not line.owner: wrong.append(f'line {n}: a name and an owner, both')
        else: lines.append(line)
    return lines, wrong


def read_registry(path):
    return parse_registry(open(path, encoding='utf-8').read())


def verdict(tree, registry_text):
    """Everything wrong with `tree` (path -> text) against the registry's text: what the check prints, as a list."""
    lines, shape = parse_registry(registry_text)
    return shape + judge(lines, facts(tree))


def judge(lines, found):
    """Every way the source and the registry disagree, each as the sentence a person reads."""
    bad = []
    by = {}
    for l in lines:
        section = 'kind' if l.what == 'held' else l.what
        if (section, l.name) in by:
            bad.append(f'line {l.n}: {section} {l.name} is taken already, on line {by[(section, l.name)].n}, by {by[(section, l.name)].owner}: '
                       f'a number or a name has one owner')
        else:
            by[(section, l.name)] = l
    # Kinds: one number, one name, for good.
    names = {}
    for l in lines:
        if l.what == 'kind':
            if not re.fullmatch(r'[0-9]+', l.name) or not 0 <= int(l.name) <= 255: bad.append(f'line {l.n}: kind {l.name} is no number of one byte')
            if l.what_is in names: bad.append(f'line {l.n}: the name {l.what_is} is kind {names[l.what_is]}\'s already')
            names[l.what_is] = l.name
    for number, name in sorted(found['kind'].items(), key=lambda x: int(x[0])):
        l = by.get(('kind', number))
        if l is None:
            bad.append(f'kind {number} ({name}) is a case in StreamMessage.swift and has no line here: claim the number in '
                       f'registry.tsv first (kind, {number}, {name}, main, its owner, who is sent it)')
        elif l.what == 'held' or l.since in ('held', 'never'):
            bad.append(f'kind {number} ({name}) is a case in StreamMessage.swift, but line {l.n} keeps the number for {l.owner}: take another')
        elif l.what_is != name:
            bad.append(f'kind {number} is {name} in StreamMessage.swift and {l.what_is} on line {l.n} ({l.owner}): a number is never reused '
                       f'or renamed')
    for l in lines:
        if l.what == 'kind' and l.since not in ('claimed', 'held', 'never') and l.name not in found['kind']:
            bad.append(f'line {l.n}: kind {l.name} ({l.what_is}, since {l.since}) is no case in StreamMessage.swift any more: a kind that was '
                       f'ever on main stays, or its line says never')
    # Fields, cases, numbers.
    born = {}
    for l in lines:
        if l.what in ('field', 'case') and l.since in ORDER:
            owner_type = l.name.rsplit('.', 1)[0]
            born[(l.what, owner_type)] = min(born.get((l.what, owner_type), len(ORDER)), ORDER.index(l.since))
    words = {'field': ('field', 'a field is never renamed or retyped'), 'case': ('case', 'a case keeps its name and what it carries'),
             'number': ('number', 'a generation changes here first, with who reads the old one')}
    for section in ('field', 'case', 'number'):
        for name, value in sorted(found[section].items()):
            l = by.get((section, name))
            if l is None:
                bad.append(f'{section} {name} ({value or "no payload"}) is in the source and has no line here: add '
                           f'({section}, {name}, {value}, main, its owner, what an older peer does with it)')
            elif l.since == 'never':
                bad.append(f'{section} {name} is in the source, but line {l.n} says the name is never used again')
            elif l.what_is != value:
                bad.append(f'{section} {name} is `{value}` in the source and `{l.what_is}` on line {l.n}: {words[section][1]}')
        for l in lines:
            if l.what == section and l.since not in ('claimed', 'never') and l.name not in found[section]:
                bad.append(f'line {l.n}: {section} {l.name} (since {l.since}) is gone from the source: {words[section][1]}; if it never '
                           f'shipped and is taken back, its line says never')
    for l in lines:
        if l.since not in ORDER: continue
        owner_type = l.name.rsplit('.', 1)[0]
        late = ORDER.index(l.since) > born.get((l.what, owner_type), len(ORDER))
        if l.what == 'field' and late and not l.what_is.endswith('?'):
            bad.append(f'line {l.n}: field {l.name} came after its message did and is not optional (`{l.what_is}`): an older peer that '
                       f'leaves it out would fail the whole message')
        if l.what == 'case' and late and not l.older.startswith('gated: '):
            bad.append(f'line {l.n}: case {l.name} came after its enum did: an older peer cannot decode it, so its last cell says '
                       f'"gated: " and the field a peer says before it is sent one')
        if l.what == 'kind' and ORDER.index(l.since) > 0 and not re.match(r'(gated: |skipped|answer)', l.older):
            bad.append(f'line {l.n}: kind {l.name} came after the first public build: its last cell says who is sent it ("gated: " and the '
                       f'field a peer says, "answer" for one sent only in answer, or "skipped" where every older peer skips it unharmed)')
    # Stored keys.
    for section, app in (('key', 'Sill for iPhone and iPad'), ('mackey', 'Sill for Mac')):
        for name, where in sorted(found[section].items()):
            l = by.get((section, name))
            if l is None:
                bad.append(f'{section} {name} is written or named in {where} and has no line here: add ({section}, {name}, what it holds, '
                           f'main, its owner, what a build before it does)')
            elif l.since == 'never':
                bad.append(f'{section} {name} is used in {where}, but line {l.n} says the name is never used again')
        for l in lines:
            if l.what == section and l.since not in ('claimed', 'never') and l.name not in found[section]:
                bad.append(f'line {l.n}: {section} {l.name} (since {l.since}) is no longer written or named in {app}: what people set under '
                           f'it would be lost; if it is given up on purpose, its line says never')
    return bad


def lines_for(found, lines):
    """The lines the source would need and the registry lacks, to paste and then edit."""
    have = {('kind' if l.what == 'held' else l.what, l.name) for l in lines}
    out = []
    for section in ('kind', 'field', 'case', 'number', 'key', 'mackey'):
        for name, value in sorted(found[section].items(), key=lambda x: (int(x[0]) if section == 'kind' else 0, x[0])):
            if (section, name) not in have:
                out.append('\t'.join([section, name, value, 'main', 'OWNER', 'skipped' if section in ('field', 'kind') else '']))
    return out


# ---------------------------------------------------------------- samples for the first public build's readers

FLOOR_MESSAGES = ['Hello', 'WindowList', 'AppInfo', 'LaunchApp', 'WindowCommand', 'Viewport', 'ClientStats', 'HostSettingsState',
                  'HostSettingsChange', 'MacInfo', 'SignedMacInfo', 'PairRequest', 'PairResult', 'Goodbye']
SCALARS = {'Int': 1, 'Int32': 1, 'Int64': 1, 'UInt8': 1, 'UInt16': 1, 'UInt32': 1, 'UInt64': 1, 'Double': 1.5, 'Float': 1.5, 'CGFloat': 1.5,
           'Bool': True, 'String': 's', 'Data': 'AA=='}


def samples(lines, found):
    """For Tests/checks/wire-floor: each message the first public build had, once with every registered field set (`full`: what
    this build and the claimed work can say at most) and once with the fields of 0.3.0 alone (`floor`), and the cases of the
    enums it decoded. Values by type; a type the maker does not know stops it, which fails that check."""
    fields, cases = {}, {}
    for l in lines:
        if l.since == 'never': continue
        if l.what == 'field': fields.setdefault(l.name.rsplit('.', 1)[0], []).append(l)
        if l.what == 'case': cases.setdefault(l.name.rsplit('.', 1)[0], []).append(l)
    raw = set(found['raw enums'])

    def value(swift, inside, floor):
        t = swift.strip()
        if t.endswith('?'): t = t[:-1].strip()
        if t in SCALARS: return SCALARS[t]
        if t.startswith('[') and t.endswith(']'):
            parts = split_top(t[1:-1], ':')
            return {'s': value(parts[1], inside, floor)} if len(parts) == 2 else [value(t[1:-1], inside, floor)]
        name = next((n for n in (inside + '.' + t, t) if n in fields or n in cases), None)
        if name is None: raise SystemExit(f'wire-registry: the sample maker does not know the type `{swift}` (in {inside}): teach it in check.py')
        if name in fields: return whole(name, floor)
        plain = [l for l in cases[name] if not l.what_is.startswith('(') and (not floor or l.since == '0.3.0')]
        if not plain: raise SystemExit(f'wire-registry: the sample maker finds no case without a payload in {name}')
        word = plain[0].name.rsplit('.', 1)[1]
        if name in raw:
            return plain[0].what_is.strip('"') if plain[0].what_is.startswith('"') else word
        return {word: {}}

    def whole(name, floor):
        return {l.name.rsplit('.', 1)[1]: value(l.what_is, name, floor) for l in fields.get(name, []) if not floor or l.since == '0.3.0'}

    out = {'types': {}, 'cases': {}}
    for name in FLOOR_MESSAGES:
        out['types'][name] = {'full': whole(name, False), 'floor': whole(name, True),
                              'fields': sorted(l.name.rsplit('.', 1)[1] for l in fields.get(name, []) if l.since != 'claimed')}
    for enum, ls in cases.items():
        out['cases'][enum] = {l.name.rsplit('.', 1)[1]: {'since': l.since, 'older': l.older, 'is': l.what_is} for l in ls}
    return out


# ---------------------------------------------------------------- the reader proves itself

SAMPLE = '''
public enum StreamMessageKind: UInt8 {
    case hello = 23          // device → host: JSON Hello { not a block }
    case later = 67
    case unknown = 255
}
public struct Hello: Codable, Sendable {
    /// A comment with a brace { and a "string".
    public var appVersion: String?
    public var `protocol`: Int?
    public var note: String = "{ no block }"
    public var watched: Int? { didSet { changed() } }
    public var shown: String { "computed" }
    public static let generation = 2, current = 3
    public static let key = "Sill.sample",
        other = "sampleOther"
    public init(appVersion: String? = nil) { self.appVersion = appVersion }
    public struct Inner: Codable { public var x: Int; public var y: [String: Double]? }
    enum Word: String, Codable { case one, two = "zwei" }
}
struct Local { var notOnTheWire: Int }
public enum Source: Codable { case none; case window(UInt32) }
extension Late: Codable {}
struct Late { var z: Bool? }
'''
SAMPLE_APP = '''
struct Panel {
    @AppStorage(Hello.key) private var on = false
    @AppStorage("Sill.literal") private var other = false
    static let mine = "Sill.mine"
    func f() { UserDefaults.standard.set(true, forKey: Self.mine); d.removeObject(forKey: Hello.other); d.set(x, forKey: "plain") }
    let name = "Sill.named"
    func g() { _ = UserDefaults.standard.bool(forKey: "SillOnlyRead") }
}
'''


def self_test():
    found = facts({'Sources/StreamProtocol/Sample.swift': SAMPLE, 'iOSClient/Panel.swift': SAMPLE_APP})
    want = {
        'kind': {'23': 'hello', '67': 'later', '255': 'unknown'},
        'field': {'Hello.appVersion': 'String?', 'Hello.protocol': 'Int?', 'Hello.note': 'String', 'Hello.watched': 'Int?',
                  'Hello.Inner.x': 'Int', 'Hello.Inner.y': '[String: Double]?', 'Late.z': 'Bool?'},
        'case': {'Hello.Word.one': '', 'Hello.Word.two': '"zwei"', 'Source.none': '', 'Source.window': '(UInt32)'},
        'number': {'Hello.generation': '2', 'Hello.current': '3'},
        'key': {'Sill.sample': 'Panel.swift', 'Sill.literal': 'Panel.swift', 'Sill.mine': 'Panel.swift', 'sampleOther': 'Panel.swift',
                'plain': 'Panel.swift', 'Sill.named': 'Panel.swift'},
        'mackey': {},
    }
    wrong = [f'the reader on its sample, {section}: found {found[section]}, not {want[section]}' for section in want if found[section] != want[section]]
    def says(lines, found, word):
        return any(word in b for b in judge([Line(i + 1, l.split('|')) for i, l in enumerate(lines)], found))
    one = {'kind': {'1': 'frame'}, 'field': {'A.b': 'Int?'}, 'case': {}, 'number': {}, 'key': {'Sill.k': 'x'}, 'mackey': {}}
    good = ['kind|1|frame|0.3.0|main|floor', 'field|A.a|Int|0.3.0|main|floor', 'field|A.b|Int?|main|x|skipped', 'key|Sill.k|a switch|main|x|']
    ok = dict(one); ok['field'] = {'A.a': 'Int', 'A.b': 'Int?'}
    proofs = [
        (judge([Line(i + 1, l.split('|')) for i, l in enumerate(good)], ok) == [], 'a registry that matches passes'),
        (says(good[1:], ok, 'has no line here'), 'a kind with no line'),
        (says(['kind|1|other|0.3.0|main|floor'] + good[1:], ok, 'never reused'), 'a kind renamed'),
        (says(good + ['kind|2|frame2|main|x|skipped'], ok, 'no case in StreamMessage.swift any more'), 'a kind gone from the source'),
        (says(good + ['held|1|-|held|#9|'], ok, 'taken already'), 'a number taken twice'),
        (says(['held|1|-|held|#9|'] + good[1:], ok, 'keeps the number'), 'a held number made a case'),
        (says(good[:2] + ['field|A.b|Int|main|x|skipped'] + good[3:], dict(ok, field={'A.a': 'Int', 'A.b': 'Int'}), 'not optional'), 'a required field added later'),
        (says(good[:2] + ['field|A.b|String?|main|x|skipped'] + good[3:], ok, 'never renamed or retyped'), 'a field retyped'),
        (says(good, dict(ok, field={'A.a': 'Int'}), 'gone from the source'), 'a field removed'),
        (says(good, dict(ok, key={'Sill.k': 'x', 'Sill.new': 'y'}), 'has no line here'), 'a stored key with no line'),
        (says(good, dict(ok, key={}), 'would be lost'), 'a stored key removed'),
        (says(good + ['kind|9|later|main|x|'], dict(ok, kind={'1': 'frame', '9': 'later'}), 'who is sent it'), 'a later kind that does not say who is sent it'),
        (says(['kind|1|frame|0.3.0|main|floor', 'case|E.a||0.3.0|main|floor', 'case|E.b||main|x|skipped'], dict(one, field={}, key={}, case={'E.a': '', 'E.b': ''}), 'gated: '), 'a later case with no gate'),
    ]
    wrong += [f'the rules on their samples: {what} is not judged as it must be' for okay, what in proofs if not okay]
    return wrong


def main(argv):
    root = os.path.abspath(argv[1]) if len(argv) > 1 else os.getcwd()
    registry = os.path.join(root, 'Tests/checks/wire-registry/registry.tsv')
    wrong = self_test()
    if wrong:
        print('\n'.join('FAIL ' + w for w in wrong)); print('wire-registry: its own reader failed; nothing was judged'); return 1
    found = facts(read_tree(root))
    lines, shape = read_registry(registry)
    if '--lines' in argv:
        print('\n'.join(lines_for(found, lines))); return 0
    if '--samples' in argv:
        import json
        print(json.dumps(samples(lines, found), indent=1, sort_keys=True)); return 0
    bad = shape + judge(lines, found)
    for b in bad: print('FAIL ' + b)
    counts = ', '.join(f'{len(found[s])} {s}s' for s in ('kind', 'field', 'case', 'number', 'key', 'mackey'))
    claimed = sum(1 for l in lines if l.since == 'claimed')
    print(f'wire-registry: {len(lines)} lines ({claimed} claimed by work not on main yet) against {counts}: '
          + (f'{len(bad)} FAILED' if bad else 'all agree'))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
