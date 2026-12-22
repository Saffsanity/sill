import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
p = "Sources/SillHost/TextFocusPolicy.swift"
mutants = [
    ("other app leaks", p, "guard belongsToSource else", "guard true else"),
    ("settable alone", p, "valueSettable && axEditable == true", "valueSettable"),
    ("editable alone", p, "valueSettable && axEditable == true", "axEditable == true"),
    ("read-only text role editable", p, "let takesText = axEditable != false && (valueSettable || axEditable == true)", "let takesText = true"),
    ("AXEditable false ignored", p, "let takesText = axEditable != false && ", "let takesText = "),
    ("secure ignored", p, 'subrole == "AXSecureTextField"', 'subrole == "never-secure"'),
    ("old device opted in", p, "(hello.textFocus ?? 0)", "(hello.textFocus ?? 1)"),
    ("future opt-in refused", p, ">= TextFocus.generation", "== TextFocus.generation"),
    ("debounce too short", p, "let delay = 0.120", "let delay = 0.100"),
    ("repeated states sent", p, "guard value != lastSent,", "guard true,"),
    ("candidate does not restart", p, "candidate = value; since = now", "candidate = value; since = 0"),
]
sys.exit(0 if module.mutate("text-focus", mutants, sys.argv[1]) else 1)
