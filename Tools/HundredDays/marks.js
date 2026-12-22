// marks.js — the films' usual close: Sill's icon and the marks beside "where to get it", in vector.
//
// The icon is design/AppIcon.svg's shapes, without its iPad's camera dot (the films draw plain devices). A mark is its
// owner's, so each keeps its owner's form and only ever fades:
// - "Download on the App Store": Apple's own artwork, site/app-store-badge.svg in this repository, read and drawn as is.
// - The GitHub mark: primer/octicons' icons/mark-github-24.svg (MIT, © GitHub Inc.), its path verbatim, in white.
// - The Homebrew logo: Homebrew/brew.sh's assets/img/homebrew.svg (BSD-2-Clause, © Homebrew contributors), its paths,
//   colours, strokes and painting order verbatim.
function makeMarks(badgeSVG) {
  // An SVG path's `d` as moves, lines, curves and closes, in absolute coordinates.
  function parse(d) {
    const out = [], n = /[-+]?(?:\d*\.\d+|\d+\.?)(?:e[-+]?\d+)?/iy, flag = /[01]/y;
    let i = 0, x = 0, y = 0, sx = 0, sy = 0, cx = null, cy = null, qx = null, qy = null, op = '';
    const skip = () => { while (i < d.length && /[\s,]/.test(d[i])) i++; };
    const num = () => { skip(); n.lastIndex = i; const m = n.exec(d); if (!m) throw new Error('path at ' + i); i = n.lastIndex; return +m[0]; };
    const bit = () => { skip(); flag.lastIndex = i; const m = flag.exec(d); i = flag.lastIndex; return +m[0]; };
    const more = () => { skip(); return i < d.length && /[-+.\d]/.test(d[i]); };
    const curve = (a, b, c, e, f, g) => { out.push(['C', a, b, c, e, f, g]); x = f; y = g; };
    while (true) {
      skip(); if (i >= d.length) break;
      if (/[a-z]/i.test(d[i])) op = d[i++]; else if (op === 'M') op = 'L'; else if (op === 'm') op = 'l';
      const r = op >= 'a', X = v => r ? x + v : v, Y = v => r ? y + v : v, o = op.toUpperCase();
      if (o === 'Z') { out.push(['Z']); x = sx; y = sy; cx = qx = null; continue; }
      if (o === 'M') { const a = X(num()), b = Y(num()); out.push(['M', a, b]); x = sx = a; y = sy = b; cx = qx = null; }
      else if (o === 'L') { const a = X(num()), b = Y(num()); out.push(['L', a, b]); x = a; y = b; cx = qx = null; }
      else if (o === 'H') { x = X(num()); out.push(['L', x, y]); cx = qx = null; }
      else if (o === 'V') { y = Y(num()); out.push(['L', x, y]); cx = qx = null; }
      else if (o === 'C') { const v = [X(num()), Y(num()), X(num()), Y(num()), X(num()), Y(num())]; curve(...v); cx = v[2]; cy = v[3]; qx = null; }
      else if (o === 'S') { const a = cx === null ? x : 2 * x - cx, b = cx === null ? y : 2 * y - cy, v = [X(num()), Y(num()), X(num()), Y(num())]; curve(a, b, ...v); cx = v[0]; cy = v[1]; qx = null; }
      else if (o === 'Q' || o === 'T') {
        let a, b; if (o === 'Q') { a = X(num()); b = Y(num()); } else { a = qx === null ? x : 2 * x - qx; b = qx === null ? y : 2 * y - qy; }
        const e = X(num()), f = Y(num()), x0 = x, y0 = y; curve(x0 + 2 / 3 * (a - x0), y0 + 2 / 3 * (b - y0), e + 2 / 3 * (a - e), f + 2 / 3 * (b - f), e, f); qx = a; qy = b; cx = null;
      } else if (o === 'A') {
        let rx = Math.abs(num()), ry = Math.abs(num()); const phi = num() * Math.PI / 180, large = bit(), sweep = bit(), e = X(num()), f = Y(num());
        arc(x, y, rx, ry, phi, large, sweep, e, f).forEach(c => curve(...c)); x = e; y = f; cx = qx = null;
      }
      if (!more() && /[a-z]/i.test(d[i] || '')) continue;
    }
    return out;
  }
  function arc(x1, y1, rx, ry, phi, large, sweep, x2, y2) {
    if (!rx || !ry) return [[x1, y1, x2, y2, x2, y2]];
    const c = Math.cos(phi), s = Math.sin(phi), dx = (x1 - x2) / 2, dy = (y1 - y2) / 2, u = c * dx + s * dy, v = -s * dx + c * dy;
    const l = u * u / (rx * rx) + v * v / (ry * ry); if (l > 1) { rx *= Math.sqrt(l); ry *= Math.sqrt(l); }
    const top = Math.max(0, rx * rx * ry * ry - rx * rx * v * v - ry * ry * u * u), q = (large === sweep ? -1 : 1) * Math.sqrt(top / (rx * rx * v * v + ry * ry * u * u));
    const a = q * rx * v / ry, b = -q * ry * u / rx, cx = c * a - s * b + (x1 + x2) / 2, cy = s * a + c * b + (y1 + y2) / 2;
    const t1 = Math.atan2((v - b) / ry, (u - a) / rx); let dt = Math.atan2((-v - b) / ry, (-u - a) / rx) - t1;
    if (!sweep && dt > 0) dt -= 2 * Math.PI; if (sweep && dt < 0) dt += 2 * Math.PI;
    const n = Math.max(1, Math.ceil(Math.abs(dt) / (Math.PI / 2) - 1e-9)), h = dt / n, k = 4 / 3 * Math.tan(h / 4), out = [];
    const m = (px, py) => [cx + rx * px * c - ry * py * s, cy + rx * px * s + ry * py * c];
    for (let i = 0; i < n; i++) {
      const p = t1 + i * h, r = p + h, A = m(Math.cos(p) - k * Math.sin(p), Math.sin(p) + k * Math.cos(p)), B = m(Math.cos(r) + k * Math.sin(r), Math.sin(r) - k * Math.cos(r)), C = m(Math.cos(r), Math.sin(r));
      out.push([...A, ...B, ...C]);
    }
    return out;
  }
  const trace = (g, segments) => { for (const s of segments) { if (s[0] === 'M') g.moveTo(s[1], s[2]); else if (s[0] === 'L') g.lineTo(s[1], s[2]); else if (s[0] === 'C') g.curveTo(s[1], s[2], s[3], s[4], s[5], s[6]); else g.close(); } return g; };

  const badge = []; let tag; const tags = /<path([^>]*)>/g;
  while ((tag = tags.exec(badgeSVG))) {
    const d = / d="([^"]+)"/.exec(tag[1]), f = /fill:\s*#?([0-9a-f]+)/i.exec(tag[1]);
    let hex = f ? f[1] : '000000'; if (hex.length === 3) hex = hex.replace(/./g, '$&$&');
    if (d) badge.push([parse(d[1]), parseInt(hex, 16)]);
  }
  const BADGE = { w: 119.66407, h: 40 };
  const gitHub = parse('M10.226 17.284c-2.965-.36-5.054-2.493-5.054-5.256 0-1.123.404-2.336 1.078-3.144-.292-.741-.247-2.314.09-2.965.898-.112 2.111.36 2.83 1.01.853-.269 1.752-.404 2.853-.404 1.1 0 1.999.135 2.807.382.696-.629 1.932-1.1 2.83-.988.315.606.36 2.179.067 2.942.72.854 1.101 2 1.101 3.167 0 2.763-2.089 4.852-5.098 5.234.763.494 1.28 1.572 1.28 2.807v2.336c0 .674.561 1.056 1.235.786 4.066-1.55 7.255-5.615 7.255-10.646C23.5 6.188 18.334 1 11.978 1 5.62 1 .5 6.188.5 12.545c0 4.986 3.167 9.12 7.435 10.669.606.225 1.19-.18 1.19-.786V20.63a2.9 2.9 0 0 1-1.078.224c-1.483 0-2.359-.808-2.987-2.313-.247-.607-.517-.966-1.034-1.033-.27-.023-.359-.135-.359-.27 0-.27.45-.471.898-.471.652 0 1.213.404 1.797 1.235.45.651.921.943 1.483.943.561 0 .92-.202 1.437-.719.382-.381.674-.718.944-.943');
  const GITHUB = { x: 0.5, y: 1, w: 23, h: 22.28 };
  const brew = [
    { d: 'm74.54 50.33c.74-23.487-7.172-37.334-29.917-46.481-6.465 22.614 20.225 43.465 29.917 46.481z', fill: 0xD1D3D4, stroke: 0, eo: true },
    { d: 'm136.223 90.134c.74-19.286-4.131-27.07-7.787-32.636-3.709-5.192-12.609-13.352-23.544-13.694-10.341-.324-12.828 5.392-22.368 5.737-1.564-17.372 11.547-26.905 11.547-26.905s-3.585-5.067-6.551-6.305c-4.266 3.791-16.008 16.436-13.291 32.708-8.778-1.678-14.974-6.702-24.195-4.888-12.562 2.472-22.917 10.067-28.819 26.733-5.901 16.667 2.083 36.111 3.819 41.664 1.737 5.558 14.584 29.164 24.653 32.638 10.067 3.475 10.07 1.909 15.452-.173 5.383-2.083 13.54-5.902 25.522-1.561 11.975 4.339 13.537 5.379 21 .519 7.469-4.859 17.188-19.962 19.443-24.303 2.257-4.339 3.473-6.597 4.17-8.853 7.256-3.621.283-3.397.949-20.681z', fill: 0xD1D3D4, stroke: 0, eo: true },
    { d: 'm155.714 231.084a18 18 0 0 0 18.064-17.998c.002-18.273.002-46.51.002-64.833a18 18 0 0 0 -18-18h-14.838a4 4 0 0 1 -4-4v-9.43h-117.03l.295 138.213a4.001 4.001 0 0 0 1.85 3.365c5.212 3.018 21.921 8.75 57.004 8.75 35.825 0 51.839-7.674 56.424-11.139a3.979 3.979 0 0 0 1.438-3.062c.019-3.825.019-12.688.019-17.924a3.999 3.999 0 0 1 4.083-3.999c4.401.062 9.674.071 14.689.057zm-18.772-79.806c0-1.326.527-2.598 1.464-3.536a5.004 5.004 0 0 1 3.536-1.464h12.738c1.326 0 2.598.527 3.536 1.464a5.004 5.004 0 0 1 1.464 3.536v58.185a5.004 5.004 0 0 1 -1.464 3.536 5.004 5.004 0 0 1 -3.536 1.464h-12.738a5.004 5.004 0 0 1 -3.536-1.464 5.004 5.004 0 0 1 -1.464-3.536z', fill: 0xFFFFFF, stroke: 0 },
    { d: 'm31.449 115.663v123.986c0 1.431.764 2.753 2.003 3.467 5.061 2.412 19.743 8.169 45.484 8.169 25.912 0 40.158-6.995 44.928-9.878a3.987 3.987 0 0 0 1.827-3.351c.011-16.441.011-122.393.011-122.393z', fill: 0xFBB040, eo: true },
    { d: 'm35.521.249v112.816', stroke: 0xFFDB96, width: 11.96, cap: 1, at: [1, 0, 0, 0.84931, 9.782, 136.452] },
    { d: 'm98.555 141.106c0-2-1.177-4.388-3.11-5.587a16.734 16.734 0 0 1 -6.942-8.3c-25.591.861-48.949-3.633-60.716-6.806a98.218 98.218 0 0 0 -9.171-2.13c-7.043-1.397-12.396-7.582-12.396-15.018 0-8.185 6.494-14.836 14.608-15.127 1.565-8.657 9.121-15.229 18.229-15.229 10.242 0 18.544 8.304 18.544 18.545 0 2.155-.389 4.218-1.064 6.144l.055.009c2.287-7.153 8.983-12.336 16.896-12.336 7.862 0 14.522 5.122 16.848 12.208a18.673 18.673 0 0 1 -.101-1.947c0-10.652 8.634-19.286 19.284-19.286 8.622 0 15.919 5.659 18.388 13.462l1.681-.438a15.083 15.083 0 0 1 7.432-1.955c8.369 0 15.154 6.785 15.151 15.152 0 7.666-5.691 14.001-13.079 15.012a22.339 22.339 0 0 0 -4.891 1.27c-4.391 1.655-8.881 3.027-13.417 4.159a16.66 16.66 0 0 1 -1.909 6.231 20.723 20.723 0 0 0 -2.38 11.257c-.002.236.007 1.472.007 1.71 0 4.956-4.016 7.972-8.976 7.972a8.971 8.971 0 0 1 -8.971-8.972z', fill: 0xFFFFFF, stroke: 0, cap: 1, eo: true },
  ].map(p => Object.assign(p, { path: parse(p.d) }));
  const BREW = { x: 3.8, y: 0.9, w: 172.4, h: 257.8 };              // its ink: every fill and every stroke's edge

  const place = (g, box, x, y, height, body) => { const k = height / box.h; g.save(); g.shift(x, y); g.zoom(k); g.shift(-(box.x || 0), -(box.y || 0)); body(); g.restore(); };
  return {
    badgeWidth: h => BADGE.w * h / BADGE.h, gitHubWidth: h => GITHUB.w * h / GITHUB.h, brewWidth: h => BREW.w * h / BREW.h,
    badge(g, x, y, h) { place(g, BADGE, x, y, h, () => badge.forEach(([p, c]) => trace(g, p).fill(c))); },
    gitHub(g, x, y, h) { place(g, GITHUB, x, y, h, () => trace(g, gitHub).fill(0xFFFFFF)); },
    brew(g, x, y, h) {
      place(g, BREW, x, y, h, () => brew.forEach(p => {
        g.save(); if (p.at) g.warp(...p.at);
        if (p.fill !== undefined) { trace(g, p.path); p.eo ? g.fillEvenOdd(p.fill) : g.fill(p.fill); }
        if (p.stroke !== undefined) trace(g, p.path).stroke(p.stroke, 1, p.width || 4.79, p.cap || 0);
        g.restore();
      }));
    },
    // Sill's icon, `size` points wide, centred on (x, y).
    icon(g, x, y, size) {
      const k = size / 1024, grey = [[0, 0x7C7E86, 0.98], [1, 0x4C4E56, 0.96]], gloss = a => [[0, 0xFFFFFF, 0.6 * a], [0.4, 0xFFFFFF, 0.1 * a], [1, 0xFFFFFF, 0]];
      g.save(); g.shift(x - size / 2, y - size / 2); g.zoom(k);
      g.smooth(0, 0, 1024, 1024, 229).wash(0, 0, 0, 1024, [[0, 0x1A1A1C], [1, 0x000000]]);
      g.shift(0, 56);
      const shapes = [[372, 672, 280, 40, 20], [480, 630, 64, 50, 0], [176, 176, 672, 456, 60]];
      g.shadow(0, 6, 16, 0x000000, 0.3, () => { shapes.forEach(s => g.round(...s)); g.fill(0x5C5E66); });
      shapes.forEach(s => g.round(...s).wash(s[0], s[1], s[0] + s[2], s[1] + s[3], grey));
      g.round(204, 204, 616, 352, 36).fill(0x07080A, 0.97);
      g.round(176, 176, 672, 456, 60).wash(0, 176, 0, 632, gloss(0.5));
      g.round(177.5, 177.5, 669, 453, 59).stroke(0xFFFFFF, 0.5, 3);
      g.shift(520, 392); g.turn(-5 * Math.PI / 180); g.shift(-520, -392);
      g.shadow(0, 26, 52, 0x000000, 0.5, () => g.round(326, 246, 388, 290, 48).fill(0x000000));
      g.shadow(0, 10, 16, 0x000000, 0.35, () => g.round(316, 240, 408, 300, 48).fill(0x2A2F3A));
      g.round(316, 240, 408, 300, 48).fill(0x2A2F3A); g.round(342, 266, 356, 248, 28).fill(0xF7F8FA);
      g.round(368, 296, 304, 180, 20).fill(0xFFFFFF); g.corners(368, 296, 304, 40, 20, 20, 0, 0).fill(0x9BB7FF);
      [0.7, 0.5, 0.35].forEach((a, i) => g.oval(387 + 22 * i, 309, 14, 14).fill(0xFFFFFF, a));
      [[150, 0.9], [210, 0.55], [110, 0.55]].forEach(([w, a], i) => g.round(394, 362 + 30 * i, w, 14, 7).fill(0x5A5F6B, a));
      g.round(316, 240, 408, 300, 48).wash(0, 240, 0, 540, gloss(0.8));
      g.round(317.5, 241.5, 405, 297, 47).stroke(0xFFFFFF, 0.85, 3);
      g.restore();
    },
  };
}
