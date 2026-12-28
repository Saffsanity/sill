"""Finds, in Swift source, the places where a mutant can be a switch chosen as the program runs (mutants_once.py): the body of
a function, an initializer, a subscript or a computed property, a stored property's first value, a parameter's default.
It reads tokens, brackets and declarations, no more; what it does not know it leaves out, and a place it got wrong does
not compile or does not match (see `same_region`), so its mutant goes the old way."""
import collections, re

Token = collections.namedtuple("Token", "kind text start end newline")        # newline: one stands between it and the token before
Region = collections.namedtuple("Region", "kind start end value")     # kind body, first or default; value: a body that gives a value
OPS = "/=-+!*%<>&|^~?"
TYPES = {"struct", "class", "enum", "extension", "actor", "protocol"}
DECLS = {"func", "var", "let", "init", "subscript", "deinit", "case", "typealias", "import", "associatedtype"} | TYPES
ACCESSORS = {"get", "set", "willSet", "didSet", "_read", "_modify"}
STATEMENTS = {"return", "let", "var", "guard", "if", "switch", "for", "while", "repeat", "do", "defer", "func", "throw", "break",
              "continue", "fallthrough", "struct", "class", "enum", "typealias", "fatalError", "preconditionFailure", "#if", "@"}


class Unreadable(Exception):
    """Source this does not follow: an open string, brackets that do not pair."""


def string_end(src, i):
    """The end of the string that begins at i (at its #s or its quotes)."""
    hashes = 0
    while src[i] == "#":
        hashes += 1; i += 1
    quote = '"""' if src.startswith('"""', i) else '"'
    i += len(quote)
    close, escape = quote + "#" * hashes, "\\" + "#" * hashes
    while i < len(src):
        if src.startswith(close, i):
            return i + len(close)
        if src.startswith(escape, i):
            i += len(escape)
            if src[i:i + 1] == "(":
                depth = 0
                while i < len(src):
                    if src[i] == '"' or re.match(r'#+"', src[i:i + 8]):
                        i = string_end(src, i); continue
                    depth += (src[i] == "(") - (src[i] == ")")
                    i += 1
                    if depth == 0:
                        break
            else:
                i += 1
            continue
        if quote == '"' and src[i] == "\n":
            raise Unreadable("a string left open")
        i += 1
    raise Unreadable("a string left open")


def tokens(src):
    out, i, n, newline = [], 0, len(src), False
    word = re.compile(r"[#@]?[^\W\d]\w*|\$\d+|`[^`\n]+`|@")
    number = re.compile(r"0[xob][0-9a-fA-F_.pP]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][-+]?\d+)?")
    while i < n:
        c = src[i]
        if c.isspace():
            newline |= c == "\n"; i += 1; continue
        if src.startswith("//", i):
            j = src.find("\n", i); i = n if j < 0 else j; continue
        if src.startswith("/*", i):
            depth, i = 1, i + 2
            while depth:
                a, b = src.find("/*", i), src.find("*/", i)
                if b < 0: raise Unreadable("a comment left open")
                if 0 <= a < b: depth, i = depth + 1, a + 2
                else: depth, i = depth - 1, b + 2
            continue
        start = i
        if c == '"' or re.match(r'#+"', src[i:i + 8]):
            kind, i = "string", string_end(src, i)
        elif src.startswith("#/", i):
            raise Unreadable("a regular expression")
        elif (m := word.match(src, i)):
            kind, i = "word", m.end()
        elif (m := number.match(src, i)):
            kind, i = "number", m.end()
        elif c in OPS or src.startswith("..", i):
            kind = "op"
            while i < n and (src[i] in OPS or src.startswith("..", i) or (src[i] == "." and src[i - 1] == ".")) \
                    and not (i > start and (src.startswith("//", i) or src.startswith("/*", i))): i += 1
        else:
            kind, i = "mark", i + 1
        out.append(Token(kind, src[start:i], start, i, newline))
        newline = False
    return out


def pairs(ts):
    """Where each bracket's other one is, both ways."""
    out, stack = {}, []
    for i, t in enumerate(ts):
        if t.kind != "mark": continue
        if t.text in "([{": stack.append(i)
        elif t.text in ")]}":
            if not stack or ts[stack[-1]].text + t.text not in ("()", "[]", "{}"):
                raise Unreadable("brackets that do not pair")
            j = stack.pop(); out[i], out[j] = j, i
    if stack: raise Unreadable("a bracket left open")
    return out


def binary(src, t):
    """An operator with a space on both sides, or on neither."""
    return t.kind == "op" and src[t.start - 1:t.start].isspace() == src[t.end:t.end + 1].isspace()


def goes_on(src, before, t):
    """Whether the token t, on a line of its own, goes on with the expression that `before` ends."""
    if before.text in (",", "=", ":", ".", "->", "in", "try", "await", "as", "is") or binary(src, before): return True
    return t.text in (".", ":", "as", "is", "?") or t.text.startswith("?.") or binary(src, t)


class Reader:
    def __init__(self, src):
        self.src, self.ts = src, tokens(src)
        self.pair, self.regions, self.kinds = pairs(self.ts), [], {}
        self.read()

    def at(self, i): return self.ts[i].text if 0 <= i < len(self.ts) else ""

    def add(self, kind, first, last, value=False):
        """A region from the token `first` to before the token `last` (a body: between two braces, spaces and all)."""
        if kind == "body": start, end = self.ts[first].end, self.ts[last].start
        elif last > first: start, end = self.ts[first].start, self.ts[last - 1].end
        else: return
        self.regions.append(Region(kind, start, end, value))

    def read(self):
        stack, i = [], 0            # the kinds of the braces around: type, protocol, code
        while i < len(self.ts):
            t, before = self.ts[i], self.at(i - 1)
            if t.text == "{": stack.append(self.kinds.get(i, "code"))
            elif t.text == "}": stack.pop()
            elif t.kind == "word" and before != ".":
                place = stack[-1] if stack else "file"
                if t.text in TYPES and not (t.text == "class" and (self.at(i + 1) in DECLS or before == ":" or self.at(i + 1) in "{,")) \
                        and self.ts[i + 1].kind == "word":
                    j = self.brace(i + 1)
                    if j: self.kinds[j] = "protocol" if t.text == "protocol" else "type"
                elif place != "protocol" and (t.text in ("func", "subscript") or t.text == "init" and place == "type"):
                    self.function(i, t.text)
                elif t.text == "deinit" and place == "type" and self.at(i + 1) == "{":
                    self.add("body", i + 1, self.pair[i + 1])
                elif t.text in ("var", "let") and (place == "type" or place == "file" and before not in ("if", "guard", "while", "case", ",", "for")) \
                        and not self.inside_round(i):
                    self.property(i + 1)
            i += 1

    def inside_round(self, i):
        """Whether the token stands in ( ) or [ ] nearer than any brace."""
        while i > 0:
            i -= 1
            if self.at(i) in (")", "]", "}"): i = self.pair[i]
            elif self.at(i) in ("(", "["): return True
            elif self.at(i) == "{": return False
        return False

    def brace(self, i):
        """The next { outside round and square brackets, before anything that ends the declaration."""
        while i < len(self.ts):
            x = self.at(i)
            if x == "{": return i
            if x in ("(", "["): i = self.pair[i]
            elif x in ("}", ";") or (self.ts[i].kind == "word" and x in DECLS - {"class"}): return None
            i += 1

    def function(self, i, word):
        j = i + 1
        while j < len(self.ts) and self.at(j) != "(":
            if self.at(j) in ("{", "}"): return
            j += 1
        if j >= len(self.ts): return
        close = self.pair[j]
        k = j + 1
        while k < close:                                    # the parameters' defaults
            if self.at(k) in ("(", "[", "{"): k = self.pair[k]
            elif self.at(k) == "=" and self.ts[k].kind == "op":
                e = k + 1
                while e < close and self.at(e) != ",":
                    e = self.pair[e] + 1 if self.at(e) in ("(", "[", "{") else e + 1
                self.add("default", k + 1, e); k = e
            k += 1
        b = self.brace(close + 1)
        if b is None: return
        said = [self.at(x) for x in range(close + 1, b)]
        value = "->" in said and said[said.index("->") + 1:] not in (["Void"], ["(", ")"])
        if word == "subscript" and self.accessors(b): return
        self.add("body", b, self.pair[b], value)

    def accessors(self, b):
        """A property's or a subscript's { get … set … }: each one's body. False when the brace opens a body itself."""
        end, i = self.pair[b], b + 1
        while self.at(i).startswith("@") or self.at(i) in ("mutating", "nonmutating"): i += 1
        if self.at(i) not in ACCESSORS or self.at(i + 1) not in ("{", "(", "async", "throws", "}") + tuple(ACCESSORS): return False
        self.kinds[b], i = "accessors", b + 1
        while i < end:
            if self.at(i) in ACCESSORS:
                word = self.at(i)
                while i < end and self.at(i) != "{" and self.at(i + 1) not in ACCESSORS: i += 1
                if self.at(i) == "{":
                    self.add("body", i, self.pair[i], word == "get"); i = self.pair[i]
            i += 1
        return True

    def property(self, i):
        while i < len(self.ts):                             # each of `let a = 1, b = 2`
            i = self.pair[i] + 1 if self.at(i) == "(" else i + 1
            if self.at(i) == ":":
                i, angles = i + 1, 0
                while i < len(self.ts):
                    t = self.ts[i]
                    if t.text in ("=", "{", "}", ";", ")") or angles <= 0 and (t.text == "," or t.newline and not goes_on(self.src, self.ts[i - 1], t)): break
                    if t.kind == "op" and t.text != "->": angles += t.text.count("<") - t.text.count(">")
                    i = self.pair[i] + 1 if t.text in ("(", "[") else i + 1
            if self.at(i) == "{":
                if not self.accessors(i): self.add("body", i, self.pair[i], True)
                return
            if self.at(i) != "=": return
            first = i = i + 1
            while i < len(self.ts):
                t = self.ts[i]
                if t.text in (",", ";", "}", ")") or i > first and t.newline and not goes_on(self.src, self.ts[i - 1], t): break
                if t.text == "{" and self.at(i + 1) in ("willSet", "didSet"):
                    self.accessors(i); break
                i = self.pair[i] + 1 if t.text in ("(", "[", "{") else i + 1
            self.add("first", first, i)
            if self.at(i) != ",": return
            i += 1


def regions(src):
    """Every place in src that can hold a switch, the outer before the inner."""
    return sorted(Reader(src).regions, key=lambda r: (r.start, -r.end))


def single_expression(text):
    """Whether a body is one expression, which Swift gives back without `return`."""
    ts = tokens(text)
    if not ts or ts[0].text in STATEMENTS or ts[0].text.startswith("@"): return False
    pair, i = pairs(ts), 0
    while i < len(ts):
        t = ts[i]
        if t.text == ";" or t.text == "=" or t.kind == "op" and t.text in ("+=", "-=", "*=", "/=", "|=", "&=", "^=") \
                or i and t.newline and not goes_on(text, ts[i - 1], t): return False
        i = pair[i] + 1 if t.text in ("(", "[", "{") else i + 1
    return True


def same_region(mutated, region, end):
    """Whether the mutated source has the same place, now ending at `end`: a mutant that closes a brace, opens one or
    makes a declaration of what was an expression does not."""
    try:
        return any(r.kind == region.kind and r.start == region.start and r.end == end and r.value == region.value for r in regions(mutated))
    except (Unreadable, IndexError, KeyError):
        return False
