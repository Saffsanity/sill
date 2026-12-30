"""Mutants of iOSClient/AaButton.swift (Hide Aa When It Can’t Be Used, and the text size Aa keeps): each changes one place, is
compiled with the check as one module (../module.py) and must make it fail; and of StreamScreen.swift's lines that use it, which
the check reads as text. usage: mutants.py ROOT"""
import contextlib, io, os, re, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import module

A = "iOSClient/AaButton.swift"
M = [
    ("off by default", A, "static let defaultOn = true", "static let defaultOn = false"),
    ("another key", A, 'static let key = "Sill.hideAaUnusable"', 'static let key = "Sill.hideAa"'),
    ("no wait", A, "static let hold: TimeInterval = 1", "static let hold: TimeInterval = 0"),
    ("the switch off hides it", A, "guard hides, !rulerOpen else { return true }", "guard !rulerOpen else { return true }"),
    ("an open ruler goes with it", A, "guard hides, !rulerOpen else { return true }", "guard hides else { return true }"),
    ("hidden while it works", A, "        case .usable: return true\n        case .nothing: return held", "        case .usable: return held\n        case .nothing: return held"),
    ("nothing streams: never held", A, "case .nothing: return held", "case .nothing: return false"),
    ("nothing streams: always there", A, "case .nothing: return held", "case .nothing: return true"),
    ("held over the Desktop", A, "        case .nothing: return held\n        case .unusable: return false", "        case .nothing: return held\n        case .unusable: return held"),
    ("held by nothing", A, "case .nothing: return was", "case .nothing: return true"),
    ("let go as nothing streams", A, "case .nothing: return was", "case .nothing: return false"),
    ("held after the Desktop", A, "        case .nothing: return was\n        case .unusable: return false", "        case .nothing: return was\n        case .unusable: return was"),
    ("never held", A, "        case .usable: return true\n        case .nothing: return was", "        case .usable: return was\n        case .nothing: return was"),
    ("the Desktop as nothing", A, "streaming == .none ? .nothing : .unusable", "streaming == .none ? .unusable : .nothing"),
    ("selectable ignored", A, "self = selectable ? .usable : streaming", "self = streaming != .none ? .usable : streaming"),
    ("a straight apostrophe", A, 'title = String(localized: "Hide Aa When It Can’t Be Used")', 'title = "Hide Aa When It Can\'t Be Used"'),
    ("the line loses its way back", A, " and comes back with your next window.", "."),
    ("the line without what off does", A, " With it off, it just dims.", ""),
    # The text size kept (issue #788).
    ("the text size under another key", A, 'static let key = "Sill.textSize"', 'static let key = "Sill.textScale"'),
    ("the text size never read", A, "{ scale(stored: store.object(forKey: key)) }", "{ nil }"),
    ("the text size never kept", A, "store.set(kept, forKey: key)", "_ = kept"),
    ("Off never kept", A, "store.removeObject(forKey: key)", "_ = store"),
    ("1× on the virtual display kept as a scale", A, "scale == 1 && !offersOff ? nil : scale", "scale"),
    ("1× in place taken for Off", A, "scale == 1 && !offersOff ? nil : scale", "scale == 1 ? nil : scale"),
    ("nothing kept on the virtual display", A, "scale == 1 && !offersOff ? nil : scale", "!offersOff ? nil : scale"),
    ("a launch argument not read", A, "stored as? Double ?? (stored as? String).flatMap({ Double($0) })", "stored as? Double"),
    ("any number taken", A, ", (least...most).contains(value) else { return nil }", ", least < most else { return nil }"),
    ("a number between Aa's own taken as it is", A, "return TextScale.snap(value, offered: false)", "return value"),
]

# The stream screen's own lines, read as text: the check built from the sources reads each mutant in place of the file.
S = [
    ("the stream screen starts at Off", "textScale: Double? = KeptTextSize.load()", "textScale: Double? = nil"),
    ("the DEBUG build's starts at Off", "State(initialValue: textScale ?? KeptTextSize.load())", "State(initialValue: textScale)"),
    ("what Aa is set to is not kept", "client.noteAction(); keepTextSize(scale) }", "client.noteAction() }"),
    ("kept as if the ruler always had Off", "KeptTextSize.keep(scale, offersOff: client.textScaleOffersOff)", "KeptTextSize.keep(scale, offersOff: true)"),
]


def wiring(root):
    text, caught = open(os.path.join(root, "iOSClient/StreamScreen.swift"), encoding="utf-8").read(), 0
    with tempfile.TemporaryDirectory() as t:
        exe, copy = os.path.join(t, "check"), os.path.join(t, "StreamScreen.swift")
        ok, log = module.build("aa-button", root, exe)
        if not ok:
            raise SystemExit("the check does not compile: " + log[:400])
        os.environ["SILL_CHECK_SOURCES"] = t
        for name, old, new in [("", "", "")] + S:
            if name and text.count(old) != 1:
                print(f"NOT APPLIED {name}: pattern found {text.count(old)} times", flush=True)
                continue
            open(copy, "w", encoding="utf-8").write(text.replace(old, new) if name else text)
            code, _ = module.run(exe)
            if not name:
                if code:
                    raise SystemExit("the check fails unchanged")
                continue
            caught += code != 0
            print(f"{'caught' if code else 'MISSED'} {name}", flush=True)
        del os.environ["SILL_CHECK_SOURCES"]
    return caught


class Tee(io.StringIO):
    def write(self, s):
        sys.__stdout__.write(s if "mutants caught" not in s else "")
        sys.__stdout__.flush()
        return super().write(s)


wired = wiring(sys.argv[1])
with contextlib.redirect_stdout(Tee()) as said:
    module.mutate("aa-button", M, sys.argv[1])
ruled = int(re.search(r"(\d+) of \d+ mutants caught", said.getvalue()).group(1))
print(f"\n{ruled + wired} of {len(M) + len(S)} mutants caught")
sys.exit(0 if ruled + wired == len(M) + len(S) else 1)
