"""A sweep's report: one page a person reads in two minutes (index.html beside its pictures), and a picture per screen with
every device side by side. sweep.py writes both; Tests/checks/harness-sweep checks the counts and that nothing is left out."""
import html
import os

MEANS = {
    "not there": "The app was gone when its photo was taken",
    "empty": "Nothing on the screen",
    "cut": "Words cut short with …",
    "off the edge": "Something reaches past the side of the screen",
    "under the camera": "A control under the camera or the Dynamic Island",
    "under the home bar": "A control under the home indicator",
    "in the fold": "A control in the iPhone Duo's fold",
    "overlap": "Two controls over each other",
    "small": "A control under 44 points",
    "English": "English words where the language has its own",
}
ORDER = list(MEANS)
STYLE = """
:root{color-scheme:light dark;--bg:#f4f4f2;--card:#fff;--ink:#1c1c1a;--dim:#6b6b66;--line:#dcdcd6;--hot:#c2410c;--box:#e11d48}
@media(prefers-color-scheme:dark){:root{--bg:#191918;--card:#242423;--ink:#ecece6;--dim:#9b9b93;--line:#3a3a37;--hot:#fb923c;--box:#fb7185}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.45 -apple-system,system-ui,sans-serif}
main{max-width:1500px;margin:0 auto;padding:28px 20px 80px}h1{font-size:26px;margin:0 0 4px}h2{font-size:20px;margin:40px 0 10px}
h3{font-size:16px;margin:26px 0 8px}p{margin:6px 0;max-width:80ch}.dim{color:var(--dim);font-weight:400}a{color:inherit}
.tiles{display:flex;flex-wrap:wrap;gap:10px;margin:18px 0}.tile{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:10px 16px}
.tile b{display:block;font-size:22px;font-variant-numeric:tabular-nums}.tile.hot b{color:var(--hot)}
.row{display:flex;gap:14px;overflow-x:auto;padding:4px 0 12px;align-items:flex-end}figure{margin:0;flex:none}
.shot{position:relative;display:block;line-height:0}.shot img{height:var(--h,380px);width:auto;border:1px solid var(--line);border-radius:8px;background:#000}
.change figure{flex:0 1 auto;max-width:32.5%}.change .shot img{height:auto;max-height:420px;max-width:100%}
figcaption{font-size:12px;line-height:1.35;color:var(--dim);margin-top:5px;max-width:320px}figcaption b{color:var(--ink);font-weight:600}
.tag{color:var(--hot);font-weight:600}.box{position:absolute;border:2px solid var(--box);border-radius:3px;pointer-events:none}
body:not(.boxes) .box{display:none}details{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:8px 14px;margin:8px 0}
summary{cursor:pointer}li{margin:3px 0;overflow-wrap:anywhere}nav{position:sticky;top:0;background:var(--bg);padding:10px 0;z-index:2;display:flex;flex-wrap:wrap;gap:14px;border-bottom:1px solid var(--line)}
select,input{font:inherit}
"""
SCRIPT = """
const on=document.getElementById('device'),box=document.getElementById('boxes');
on.onchange=()=>{document.querySelectorAll('#screens figure').forEach(f=>f.hidden=!!on.value&&f.dataset.device!==on.value);
document.querySelectorAll('#screens section').forEach(s=>s.hidden=![...s.querySelectorAll('figure')].some(f=>!f.hidden))};
box.onchange=()=>document.body.classList.toggle('boxes',box.checked);
"""


def esc(s):
    return html.escape(str(s), quote=True)


def sheets(run, results, out, p):
    """sheets/SCREEN.png: that screen on every device and pose, as it is without another setting, size or language."""
    by = {}
    for x in run["photos"]:
        if x["name"] in results and not results[x["name"]].get("error") and not (x["set"] or x["text"] or x["language"] or x["look"] == "light"):
            by.setdefault(x["screen"], []).append(os.path.join(out, "pictures", f"{x['name']}.png"))
    tool = p.swift_tool("contactsheet") if by else None
    for screen, pictures in by.items():
        to = os.path.join(out, "sheets", f"{screen}.png")
        if not os.path.exists(to) or os.path.getmtime(to) < max(map(os.path.getmtime, pictures)):
            p.run([tool, to, f"{screen}, {run['commit'][:9]}", *pictures])


def variant(x):
    return ", ".join(v for v in (x["set"], x["text"] and f"text {x['text']}", x["language"], x["look"] if x["look"] == "light" else None) if v)


def shot(x, folder, findings=()):
    boxes = "".join(
        '<i class="box" style="left:{:.2f}%;top:{:.2f}%;width:{:.2f}%;height:{:.2f}%" title="{}"></i>'.format(
            100 * f["frame"][0] / x["size"][0], 100 * f["frame"][1] / x["size"][1], 100 * f["frame"][2] / x["size"][0],
            100 * f["frame"][3] / x["size"][1], esc(f"{f['rule']}: {f['about']}"))
        for f in findings if f.get("frame"))
    path = f"{folder}/{esc(x['name'])}.png"
    return f'<a class="shot" href="{path}"><img loading="lazy" src="{path}" alt="{esc(x["name"])}">{boxes}</a>'


def write(run, results, total, out):
    photos = [x for x in run["photos"] if x["name"] in results]
    by_name = {x["name"]: x for x in photos}
    devices = {k: d["name"] for k, d in run["devices"].items()}
    label = lambda x: f"<b>{esc(devices[x['device']])}</b> {esc(x['pose'])}" + (f"<br>{esc(variant(x))}" if variant(x) else "")
    fresh, page = sum(map(len, total["fresh"].values())), []
    add = page.append
    add(f"<h1>Sill's screens: {esc(run['sweep'])} sweep</h1><p class=dim>{esc(run['commit'][:12])}, “{esc(run['subject'])}”, {esc(run['when'])}</p>")
    tile = lambda n, what, hot=False: f'<div class="tile{" hot" if hot else ""}"><b>{n}</b>{what}</div>'
    if total["compared"]:
        add('<div class=tiles>' + tile(f"{len(total['changed'])} of {total['compared']}", "changed since the baseline", total["changed"]))
    else:
        add('<div class=tiles>' + tile("no baseline", "nothing to compare with yet (--accept makes one)"))
    add(tile(fresh, "things look wrong and are new", fresh) + tile(total["standing"], "were there before")
        + tile(f"{total['taken']} of {total['asked']}", "photos taken", total["taken"] != total["asked"]) + "</div>")
    if total["compared"] and total["new"]:
        add(f"<p>{len(total['new'])} photos have nothing in the baseline yet.</p>")
    for why, names in run["left"].items():
        add(f"<p class=dim>Left out, {esc(why)}: {esc(', '.join(names))}.</p>")
    failed = [n for n in results if results[n].get("error")]
    if failed:
        add("<p class=tag>Not read: " + "; ".join(f"{esc(n)} ({esc(results[n]['error'])})" for n in failed) + "</p>")

    unread = [n for n in results if results[n].get("unread")]
    if unread:
        add(f"<p class=tag>The words of {len(unread)} photos could not be read, so nothing cut short is said of them: {esc(', '.join(unread[:6]))}</p>")

    if total["changed"]:
        add(f"<h2 id=changed>Changed: {len(total['changed'])} of {total['compared']}</h2><p class=dim>Before, now, and what is different in red.</p>")
        for name in sorted(total["changed"], key=lambda n: -(results[n].get("changedPixels") or 0) / (results[n].get("pixels") or 1)):
            x, r = by_name[name], results[name]
            said = (f"{100 * r['changedPixels'] / r['pixels']:.2f} % of the picture" if r.get("changedPixels") else "another size: taken on another simulator")
            add(f"<h3>{esc(x['screen'])} · {label(x).replace('<br>', ' · ')} <span class=dim>{said}</span></h3><div class='row change'>"
                f"<figure>{shot(x, 'before')}<figcaption>before</figcaption></figure><figure>{shot(x, 'pictures')}<figcaption>now</figcaption></figure>"
                + (f"<figure>{shot(x, 'differences')}<figcaption>different</figcaption></figure>" if r.get("changedPixels") else "") + "</div>")

    if total["fresh"]:
        add("<h2 id=wrong>Looks wrong, and is new</h2><p class=dim>Found by rule, so some are meant that way: a line “known” in sweep.matrix keeps one quiet, --accept all of them.</p>")
        for rule in ORDER:
            about = {}
            for name, found in total["fresh"].items():
                for f in found:
                    if f["rule"] == rule:
                        about.setdefault(f["about"], []).append((name, f))
            if not about:
                continue
            count = sum(map(len, about.values()))
            add(f"<details{' open' if count <= 30 else ''}><summary><b>{MEANS[rule]}</b> ({count})</summary><ul>")
            for text, where in sorted(about.items(), key=lambda a: -len(a[1])):
                size = f", {where[0][1]['frame'][2]:.0f}×{where[0][1]['frame'][3]:.0f}" if where[0][1].get("frame") else ""
                add(f"<li>{esc(text)}<span class=dim>{size}: " + ", ".join(f'<a href="#{esc(n)}">{esc(n)}</a>' for n, _ in where[:8])
                    + (f" and {len(where) - 8} more" if len(where) > 8 else "") + "</span></li>")
            add("</ul></details>")

    options = "".join(f'<option value="{esc(k)}">{esc(v)}</option>' for k, v in devices.items() if any(x["device"] == k for x in photos))
    add(f"<h2>Every screen</h2><nav><label>Device <select id=device><option value=''>all</option>{options}</select></label>"
        "<label><input type=checkbox id=boxes> show where something looks wrong</label></nav><div id=screens>")
    for screen in dict.fromkeys(x["screen"] for x in photos):
        one = f' <a class=dim href="sheets/{esc(screen)}.png">in one picture</a>' if os.path.exists(os.path.join(out, "sheets", f"{screen}.png")) else ""
        add(f'<section><h3 id="screen-{esc(screen)}">{esc(screen)}{one}</h3><div class=row>')
        for x in (x for x in photos if x["screen"] == screen and not results[x["name"]].get("error")):
            bad = [f for f in results[x["name"]]["findings"] if not f.get("known")]
            tags = (["changed"] if x["name"] in total["changed"] else []) + ([f"{len(bad)} to look at"] if bad else [])
            add(f'<figure id="{esc(x["name"])}" data-device="{esc(x["device"])}">{shot(x, "pictures", bad)}<figcaption>{label(x)}'
                + (f" <span class=tag>{', '.join(tags)}</span>" if tags else "") + "</figcaption></figure>")
        add("</div></section>")
    add("</div>")
    text = ("<!DOCTYPE html><html lang=en><meta charset=utf-8><meta name=viewport content='width=device-width,initial-scale=1'>"
            f"<title>Sill's screens, {esc(run['commit'][:9])}</title><meta name='claude:search' content='A report of an app&#39;s screens photographed on every device: what changed, what looks wrong, and every screen side by side.'><style>{STYLE}</style><main>{''.join(page)}</main><script>{SCRIPT}</script></html>")
    open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(text)
