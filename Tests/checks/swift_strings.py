"""Reads Swift source and returns every string literal with what is round it: the call and argument label it stands in, the
declarations it is in, the statement before it. It parses no Swift beyond strings, comments, brackets and #if."""
import re

IDENT = r"[A-Za-z_@#\.][\w\.\?\!]*"
DECL = re.compile(r"\b(?:func|var|let|case|struct|class|enum|extension|init|subscript|protocol|actor)\b\s*`?([A-Za-z_][\w\.]*)?")
ESCAPES = {"n": "\n", "t": "\t", '"': '"', "\\": "\\", "0": "\0", "'": "'", "r": "\r"}
GAP = "\u25E6"     # stands for one interpolation, and for one placeholder of a catalog's key


def lex(src):
    """[(kind, text, position, interpolations)]: kind "str", "code" or "com"."""
    out, i, n, buf, start = [], 0, len(src), [], 0

    def flush():
        nonlocal buf
        if buf:
            out.append(("code", "".join(buf), start, None))
            buf = []

    def interpolation(i):
        depth, s = 1, i
        while i < n and depth:
            c = src[i]
            if c == '"' or (c == "#" and re.match(r'#+"', src[i:i + 6])):
                _, _, i = string(i)
                continue
            depth += (c == "(") - (c == ")")
            i += 1
        return i, src[s:i - 1]

    def string(i):
        hashes = 0
        while src[i] == "#":
            hashes += 1
            i += 1
        multi = src.startswith('"""', i)
        quote = '"""' if multi else '"'
        i += len(quote)
        end, esc = quote + "#" * hashes, "\\" + "#" * hashes
        text, ints = [], []
        while i < n:
            if src.startswith(end, i):
                return "".join(text), ints, i + len(end)
            if src.startswith(esc, i):
                i += len(esc)
                if src[i:i + 1] == "(":
                    i, inner = interpolation(i + 1)
                    ints.append(inner)
                    text.append(GAP)
                elif src.startswith("u{", i):
                    j = src.index("}", i)
                    text.append(chr(int(src[i + 2:j], 16)))
                    i = j + 1
                elif multi and src[i] == "\n":
                    i += 1
                else:
                    text.append(ESCAPES.get(src[i], src[i]))
                    i += 1
                continue
            if not multi and src[i] == "\n":
                return "".join(text), ints, i
            text.append(src[i])
            i += 1
        return "".join(text), ints, i

    while i < n:
        c = src[i]
        if src.startswith("//", i):
            flush()
            j = src.find("\n", i)
            j = n if j < 0 else j
            out.append(("com", src[i:j], i, None))
            i = j
        elif src.startswith("/*", i):
            flush()
            depth, j = 1, i + 2
            while j < n and depth:
                if src.startswith("/*", j):
                    depth, j = depth + 1, j + 2
                elif src.startswith("*/", j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            out.append(("com", src[i:j], i, None))
            i = j
        elif c == '"' or (c == "#" and re.match(r'#+"', src[i:i + 8])):
            flush()
            text, ints, j = string(i)
            out.append(("str", text, i, ints))
            i = j
        else:
            if not buf:
                start = i
            buf.append(c)
            i += 1
    flush()
    return out


def literals(src):
    """Every literal of `src`, in order: dict(line, text, callee, label, calls, decls, stmt, debug). `text` has GAP for
    each interpolation; the literals inside interpolations follow their own."""
    found, stack, recent, debug = [], [], "", []
    line, at = 1, 0
    for kind, text, position, ints in lex(src):
        line += src.count("\n", at, position)
        at = position
        if kind == "com":
            recent += " "
            continue
        if kind == "str":
            top = next((f for f in reversed(stack) if f["k"] in "(["), None) or {}
            here = dict(line=line, callee=top.get("callee", ""), label=top.get("label", ""),
                        calls=[f["callee"] for f in stack if f["k"] == "("][-5:],
                        decls=[f["decl"] for f in stack if f["k"] == "{" and f["decl"]],
                        stmt=re.split(r"[\n;]", recent)[-1].strip()[-200:], debug=any(debug))
            found.append(dict(here, text=text))
            queue = list(ints)
            while queue:
                inner = queue.pop(0)
                code = ""
                for k, t, _, more in lex(inner):
                    if k == "str":
                        found.append(dict(here, text=t, stmt=code.strip()[-200:]))
                        queue += more
                    elif k == "code":
                        code = t
            recent += '""'
            continue
        for m in re.finditer(r"#if[^\n]*|#elseif[^\n]*|#else|#endif|.", text, re.S):
            c = m.group(0)
            if c.startswith("#if"):
                debug.append("DEBUG" in c and "!DEBUG" not in c)
            elif c.startswith("#elseif"):
                if debug:
                    debug[-1] = "DEBUG" in c
            elif c == "#else":
                if debug:
                    debug[-1] = False
            elif c == "#endif":
                if debug:
                    debug.pop()
            else:
                if c in "([":
                    call = re.search("(" + IDENT + r")\s*(?:<[^<>()]*>)?$", recent[-200:].rstrip(" ")) if c == "(" else None
                    stack.append(dict(k=c, callee=call.group(1) if call else "", label="", decl=""))
                elif c == "{":
                    names = DECL.findall(re.split(r"[{}]", recent)[-1])
                    stack.append(dict(k="{", callee="", label="", decl=names[-1] if names else ""))
                elif c in ")]}":
                    while stack and stack.pop()["k"] != {")": "(", "]": "[", "}": "{"}[c]:
                        pass
                elif c == ":" and stack and stack[-1]["k"] == "(":
                    name = re.search(r"([A-Za-z_]\w*)$", recent[-100:])
                    stack[-1]["label"] = name.group(1) if name else ""
                elif c == "," and stack and stack[-1]["k"] == "(":
                    stack[-1]["label"] = ""
                recent += c
                if len(recent) > 4000:
                    recent = recent[-2000:]
                continue
            recent += " "
    return found


PLACEHOLDER = re.compile(r"%(?:(\d+)\$)?(#@\w+@|@|lld|llu|ld|lu|d|u|lf|f|\.\d+l?f|arg)")


def shape(key):
    """A key or a literal with GAP for each placeholder: "%@ of %lld" and "\\(a) of \\(b)" both "◦ of ◦"."""
    return PLACEHOLDER.sub(GAP, key).replace("%%", "%")


def placeholders(text):
    """{argument number: type}, the arguments numbered in order where the text does not number them itself."""
    found, following = {}, 0
    for m in PLACEHOLDER.finditer(text.replace("%%", "\0")):
        if m.group(1):
            number = int(m.group(1))
        else:
            following += 1
            number = following
        found[number] = m.group(2)
    return found
