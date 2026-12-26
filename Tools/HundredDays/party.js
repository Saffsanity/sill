// party.js — New Year's Eve on the sill: a Champagne bottle, a party popper, and confetti made of small lit windows, which
// come together as the next year's number.
//
// Everything is drawn here, in the film's own colours; no emoji's artwork is used. Where a piece is at `t` is a formula, not
// a simulation, so any frame can be drawn alone, the music can ask when a window lands, and the check for things that pop
// can ask where the pieces are.
//
// `o`: { pop: when the cork goes, tease: when the windows start to gather, fade: when it all goes out, sill: the sill's
// height in the frame, cells: the lit windows that spell the year, [{ col, row }], strokes: null, or the parts of the year that
// turn blue once it stands, [{ t: when, has: cell => is it one of them }] }.
function makeParty(o) {
  const { pop, tease, fade, sill, cells, strokes } = o, crack = pop + 0.34;          // the cork, then the popper
  const clamp = x => Math.min(1, Math.max(0, x)), over = (t, a, b) => clamp((t - a) / (b - a)), mix = (a, b, p) => a + (b - a) * p;
  const ease = p => { p = clamp(p); return p * p * (3 - 2 * p); }, glide = p => { p = clamp(p); return p * p * p * (10 - 15 * p + 6 * p * p); };
  // A light dying away, all the way to nothing: cut off at a hundredth, the popper's mouth went dark in one frame.
  const dying = (dt, slow, end) => Math.max(0, Math.exp(-dt / slow) - end) / (1 - end);
  let seed = 20261231; const chance = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; }, between = (a, b) => a + (b - a) * chance();

  // MARK: Where they stand
  const LEAN = 40 * Math.PI / 180, POPPER = { x: 150, y: sill - 4, long: 318, wide: 88 }, BOTTLE = { x: 1716, y: sill, high: 408 };
  const MOUTH = { x: POPPER.x + Math.sin(LEAN) * POPPER.long, y: POPPER.y - Math.cos(LEAN) * POPPER.long };
  // A knock, dying away: the bottle rocks when its cork goes, the popper kicks back.
  const knock = (t, from, much, beat, die) => t <= from ? 0 : much * Math.sin((t - from) * beat) * Math.exp(-(t - from) / die);

  // MARK: The confetti
  // Thrown with drag: fast for a moment, then drifting down at a walk, swaying and tumbling.
  const pieces = [];
  for (let i = 0; i < 210; i++) {
    const far = chance(), up = LEAN + (i % 3 ? between(-0.62, 0.66) : between(0.10, 0.86)), fast = 700 + 2950 * Math.pow(chance(), 0.75), drag = between(2.0, 2.9), kind = chance(), across = between(-0.8, 0.8);
    pieces.push({ t: crack + between(0, 0.07), x: MOUTH.x + Math.cos(LEAN) * POPPER.wide * across, y: MOUTH.y + Math.sin(LEAN) * POPPER.wide * across, vx: Math.sin(up) * fast, vy: -Math.cos(up) * fast, drag, fall: between(105, 185) * (0.75 + 0.5 * far),
      wind: between(-22, 22), sway: between(8, 30), beat: between(1.1, 2.4) * 2 * Math.PI, phase: between(0, 6.28), w: 13 + 20 * Math.pow(far, 1.6), turn: between(0, 6.28), spin: between(-3.4, 3.4), flip: between(0, 6.28), tumble: between(3, 8),
      look: kind < 0.30 ? 'warm' : kind < 0.62 ? 'amber' : kind < 0.80 ? 'blue' : kind < 0.93 ? 'deep' : 'white', far });
  }
  pieces.sort((a, b) => a.w - b.w);                                         // the small ones behind
  function loose(p, t) {
    const s = t - p.t, e = (1 - Math.exp(-p.drag * s)) / p.drag, soft = 1 - Math.exp(-s * 1.6);
    return { x: p.x + p.wind * s + (p.vx - p.wind) * e + p.sway * soft * Math.sin(p.beat * s + p.phase), y: p.y + p.fall * s + (p.vy - p.fall) * e, turn: p.turn + p.spin * s, squeeze: Math.cos(p.flip + p.tumble * s), w: p.w };
  }
  // The year. The nearest windows across the frame take its places, a column at a time from the left.
  const PITCH = { x: 56, y: 78 }, PANE = { w: 41, h: 58 }, wide = Math.max(...cells.map(c => c.col)) + 1, TOP = 196, spots = cells.map(c => ({ c, x: 960 + (c.col - (wide - 1) / 2) * PITCH.x, y: TOP + c.row * PITCH.y + PANE.h / 2 })).sort((a, b) => a.c.col - b.c.col || a.c.row - b.c.row);
  pieces.map(p => ({ p, at: loose(p, tease) })).filter(q => q.at.x > 90 && q.at.x < 1830 && q.at.y > -260 && q.at.y < sill - 60).sort((a, b) => b.p.w - a.p.w).slice(0, spots.length)
    .sort((a, b) => a.at.x - b.at.x).forEach((q, i) => { const s = spots[i], from = tease + 0.05 + 0.036 * s.c.col + 0.012 * s.c.row; q.p.goes = { x: s.x, y: s.y, from, to: from + 1.15, cell: s.c, turn: Math.round(loose(q.p, from + 1.15).turn / Math.PI) * Math.PI }; });
  const lands = pieces.filter(p => p.goes).map(p => ({ t: p.goes.to - 0.16, col: p.goes.cell.col, row: p.goes.cell.row })).sort((a, b) => a.t - b.t);
  // What a window of the year is lit with at `t`: [[look, how much], …], adding up to one. As it was thrown; or, with strokes,
  // amber once it lands, and blue, from the top down, when its stroke's turn comes.
  function lamps(p, t) {
    if (!strokes || !p.goes) return [[p.look, 1]];
    const mine = strokes.find(s => s.has(p.goes.cell)), from = mine ? mine.t - 0.06 + 0.03 * p.goes.cell.row : 0, blue = mine ? glide(over(t, from, from + 0.36)) : 0, amber = glide(over(t, tease + 0.9, tease + 1.7));
    return (blue > 0 ? [['amber', 1 - blue], ['blue', blue]] : p.look === 'amber' ? [['amber', 1]] : [[p.look, 1 - amber], ['amber', amber]]).filter(l => l[1] > 0);
  }
  // The windows that keep their amber step back a little after the last stroke.
  const back = (p, t) => { if (!strokes || !p.goes || strokes.some(s => s.has(p.goes.cell))) return 1; const from = strokes[strokes.length - 1].t + 0.15; return 1 - 0.45 * glide(over(t, from, from + 0.6)); };
  function piece(p, t) {
    if (t < p.t) return null;
    const q = loose(p, t); q.a = ease(over(t, p.t, p.t + 0.03)); q.glow = 1; q.look = p.look;
    if (!p.goes) { q.a *= 1 - ease(over(t, tease + 0.1 * p.far, tease + 0.9 + 0.7 * p.far)); if (q.y > sill + 40) q.a = 0; }
    else if (t > p.goes.from) {
      const m = glide(over(t, p.goes.from, p.goes.to)), dt = t - p.goes.to + 0.16;
      q.x = mix(q.x, p.goes.x, m); q.y = mix(q.y, p.goes.y, m); q.turn = mix(q.turn, p.goes.turn, ease(m)); q.squeeze = mix(q.squeeze, 1, ease(m)); q.w = mix(q.w, PANE.w, m);
      q.glow = 1 + (dt > 0 ? 0.9 * Math.exp(-dt / 0.22) * (1 - Math.exp(-dt / 0.03)) : 0); q.settled = m;
    }
    return q.a > 0.004 ? q : null;
  }

  // MARK: The cork: up out of the frame, down again on the sill, and two small hops
  const CORK = (() => {
    const G = 2350, from = { x: BOTTLE.x - 6, y: BOTTLE.y - BOTTLE.high - 18 }, rest = sill - 21, legs = []; let t = pop, x = from.x, y = from.y, vx = -590, vy = -1880, turn = 0;
    for (const [keep, spin] of [[0.40, -13.2], [0.34, -7], [0, -4]]) {
      const s = (-vy + Math.sqrt(vy * vy + 2 * G * (rest - y))) / G; legs.push({ t, to: t + s, x, y, vx, vy, turn, spin });
      const down = vy + G * s; x += vx * s; y = rest; turn += spin * s; t += s; vy = -down * keep; vx *= 0.52;
    }
    // It comes to lie on its side, on the edge of its head and the end of its stem: the last hop turns by what is left to that.
    const last = legs[2], lying = 1.293, flat = Math.round((last.turn + last.spin * (last.to - last.t) - lying) / (2 * Math.PI)) * 2 * Math.PI + lying; last.spin = (flat - last.turn) / (last.to - last.t);
    return { G, legs, rest: { x, y: rest, turn: flat }, taps: legs.map(l => l.to) };
  })();
  function cork(t) {
    if (t <= pop) return null;
    for (const l of CORK.legs) if (t < l.to) { const s = t - l.t; return { x: l.x + l.vx * s, y: l.y + l.vy * s + CORK.G * s * s / 2, turn: l.turn + l.spin * s }; }
    return CORK.rest;
  }
  // The foam: a spray that lasts most of a second, and what runs down the neck.
  const drops = []; for (let i = 0; i < 95; i++) { const e = 0.75 * Math.pow(chance(), 1.7), f = 1 - 0.62 * e / 0.75, a = between(-0.34, 0.24); drops.push({ t: pop + e, vx: Math.sin(a) * between(420, 1250) * f, vy: -Math.cos(a) * between(520, 1420) * f, r: between(2.2, 8.5), life: between(0.45, 1.0) }); }
  const froth = [[-25, 5, 12], [25, 6, 11], [-13, 8, 14], [12, 8, 14], [0, 6, 15], [-20, -7, 12], [19, -8, 13], [-7, -13, 15], [9, -15, 14], [-1, -25, 12], [-13, -20, 9], [16, -20, 8], [-31, 10, 8], [31, 11, 7], [3, -34, 7]];
  // The popper's paper streamers: each follows its own head through the air, in curls.
  const ribbons = []; for (let i = 0; i < 6; i++) { const up = LEAN + [-0.44, -0.16, 0.08, 0.30, 0.52, 0.74][i], fast = [1500, 2250, 1900, 2700, 2300, 1700][i]; ribbons.push({ t: crack, x: MOUTH.x, y: MOUTH.y, vx: Math.sin(up) * fast, vy: -Math.cos(up) * fast, drag: 2.5, fall: 118 + 12 * i, wind: 12 * (i % 2 ? 1 : -1), sway: 0, beat: 1, phase: 0, w: 1, turn: 0, spin: 0, flip: 0, tumble: 0, curl: between(11, 17), long: 0.62, color: [0x9BB7FF, 0xFFC48A, 0xF5F5F7, 0xE79A4C, 0x7E9BEA, 0xFFD9A8][i] }); }

  // MARK: Drawing

  // A lit window, 62 × 88 as on the wall, in the middle of its picture, with the light it throws.
  const LOOKS = { warm: [0xFFF0D6, 0xF8C988, 0xFFC48A], amber: [0xFFD79E, 0xDC9348, 0xF0A050], blue: [0xE6EEFF, 0x9DB6FA, 0x9BB7FF], deep: [0xBFD0FF, 0x6B89E2, 0x7E9BEA], white: [0xFFFFFF, 0xEDF1FB, 0xDCE5FF] }, MARGIN = 46;
  function pane(g, look) {
    const [hot, cool, glow] = LOOKS[look], cx = 31 + MARGIN, cy = 44 + MARGIN;
    g.save(); g.shift(cx, cy); g.zoom(1, 1.22); g.halo(0, 0, 74, [[0, glow, 0.62], [0.34, glow, 0.36], [0.62, glow, 0.12], [1, glow, 0]]); g.restore();
    g.save(); g.shift(MARGIN, MARGIN); g.round(0, 0, 62, 88, 6).fill(0x1A1C24);
    const bar = 37; [[3.5, 3.5, 25.8, bar - 5.2], [32.7, 3.5, 25.8, bar - 5.2], [3.5, bar + 1.7, 25.8, 84.5 - bar - 1.7], [32.7, bar + 1.7, 25.8, 84.5 - bar - 1.7]].forEach(r => { g.save(); g.round(...r, 1.6).clip(); g.rect(...r).fill(cool); g.halo(31, 48, 52, [[0, hot, 1], [0.55, hot, 0.70], [1, hot, 0]]); g.restore(); });
    g.restore();
  }
  function setDown(g, q, more) {
    const k = q.w / 62, size = { w: (62 + 2 * MARGIN) * k, h: (88 + 2 * MARGIN) * k };
    g.sprite('pane-' + q.look, 62 + 2 * MARGIN, 88 + 2 * MARGIN, c => pane(c, q.look), q.x, q.y, Object.assign({ w: size.w * Math.max(0.07, Math.abs(q.squeeze)), h: size.h, turn: q.turn, a: q.a }, more));
  }
  function confetti(g, t, still) {
    for (const p of pieces) {
      const q = piece(p, t); if (!q || q.x < -80 || q.x > 2000 || q.y < -90) continue;
      // The first, fast moments are smeared as a shutter open for half a frame would: many faint ones along the way.
      const b = piece(p, t - 1 / 120), far = b ? Math.hypot(q.x - b.x, q.y - b.y) : 0, n = far > 4.5 ? Math.min(24, Math.ceil(far / 1.6)) : 1;
      const lit = lamps(p, t); q.a *= back(p, t); q.look = lit[0][0];
      // Between two colours, both, each with its share, added up on a sheet of its own, which then goes down as one window does: no
      // dip half way, nothing of the first left behind the second, and the light of the windows beside it stays behind the pane.
      if (lit.length > 1 && n < 2) g.sheet(() => lit.forEach(([look, much]) => setDown(g, Object.assign({}, q, { look, a: q.a * much }), { add: true })));
      else if (lit.length > 1) for (const [look, much] of lit) for (let i = 0; i < n; i++) { const m = i / (n - 1); setDown(g, Object.assign({}, q, { look, x: mix(b.x, q.x, m), y: mix(b.y, q.y, m), a: q.a * much / n }), { add: true }); }
      else if (n < 2) setDown(g, q); else for (let i = 0; i < n; i++) { const m = i / (n - 1); setDown(g, Object.assign({}, q, { x: mix(b.x, q.x, m), y: mix(b.y, q.y, m), a: q.a / n }), { add: true }); }
      if (q.glow > (strokes ? 1.002 : 1.02)) setDown(g, Object.assign({}, q, { look: 'white', a: Math.min(1, (q.glow - 1) * 0.62) }), { add: true });
    }
  }
  function streamers(g, t) {
    for (const r of ribbons) {
      const s = t - r.t; if (s <= 0) continue; const a = 1 - ease(over(t, tease - 0.2, tease + 0.7)); if (a <= 0) continue;
      const n = 46, dots = []; for (let i = 0; i <= n; i++) { const u = i / n, back = t - r.long * u * Math.min(1, s / 0.5); if (back < r.t) break; const q = loose(r, back), way = u * 5.2 * 2 * Math.PI - s * 3.1, grow = Math.min(1, s / 0.45) * Math.min(1, u * 6 + 0.25); dots.push([q.x + r.curl * grow * Math.sin(way), q.y + r.curl * 0.55 * grow * Math.cos(way)]); }
      if (dots.length > 2) g.group(a * 0.95, () => { g.line(dots).stroke(r.color, 1, 4.6, 1); });
    }
  }
  const foil = [[0, 0x6E4519], [0.16, 0xC98A3E], [0.30, 0xFFE3B2], [0.46, 0xE9AE60], [0.74, 0xB87634], [1, 0x63400F]], glass = [[0, 0x081A15], [0.10, 0x1C4B3D], [0.19, 0x4E8F78], [0.27, 0x1F5242], [0.60, 0x12352B], [0.88, 0x26594A], [1, 0x071713]];
  function outlineOfBottle(g) {
    g.moveTo(-60, 0); g.curveTo(-64, 0, -67, -4, -67, -10); g.lineTo(-67, -196); g.curveTo(-67, -252, -24, -262, -22, -318); g.lineTo(-21, -392); g.lineTo(21, -392); g.lineTo(22, -318); g.curveTo(24, -262, 67, -252, 67, -196); g.lineTo(67, -10); g.curveTo(67, -4, 64, 0, 60, 0); g.close();
  }
  function drawCork(g, x, y, turn, k) {
    g.save(); g.shift(x, y); g.turn(turn); g.zoom(k || 1);
    g.moveTo(-15, 22); g.lineTo(-15, 2); g.curveTo(-25, 0, -27, -8, -24, -14); g.curveTo(-20, -23, 20, -23, 24, -14); g.curveTo(27, -8, 25, 0, 15, 2); g.lineTo(15, 22); g.curveTo(8, 26, -8, 26, -15, 22); g.close();
    g.wash(-26, 0, 26, 0, [[0, 0x8A5E30], [0.3, 0xF0CB96], [0.6, 0xD3A469], [1, 0x7C5227]]);
    [[-7, 9, 2.0], [5, 14, 1.6], [9, 4, 1.3], [-10, 18, 1.4], [0, -9, 1.7], [12, -11, 1.3], [-13, -8, 1.3]].forEach(d => g.oval(d[0] - d[2], d[1] - d[2], 2 * d[2], 2 * d[2]).fill(0x7C5227, 0.75));
    g.restore();
  }
  function bottle(g, t) {
    g.save(); g.shift(BOTTLE.x, BOTTLE.y); g.turn(knock(t, pop, 0.050, 15, 0.42));
    outlineOfBottle(g); g.wash(-67, 0, 67, 0, glass);
    g.save(); outlineOfBottle(g); g.clip(); g.rect(-67, -34, 134, 34).wash(0, -34, 0, 0, [[0, 0x000000, 0], [1, 0x000000, 0.45]]);
    // The label, round the glass: Sill's window on it.
    g.moveTo(-67, -158); g.curveTo(-30, -148, 30, -148, 67, -158); g.lineTo(67, -52); g.curveTo(30, -42, -30, -42, -67, -52); g.close(); g.wash(-67, 0, 67, 0, [[0, 0x8C7C66], [0.2, 0xF3E7D0], [0.45, 0xEBDCC0], [0.8, 0xC2AE8D], [1, 0x7B6B55]]);
    [-151, -58].forEach(y => { g.moveTo(-67, y); g.curveTo(-30, y + 10, 30, y + 10, 67, y); g.stroke(0xB87634, 0.9, 2.4); });
    g.round(-21, -132, 42, 58, 5).fill(0x20242E); [[-17.6, -128.6, 15.8, 20], [1.8, -128.6, 15.8, 20], [-17.6, -105.2, 15.8, 27.8], [1.8, -105.2, 15.8, 27.8]].forEach(r => g.round(...r, 1.2).wash(0, -128, 0, -78, [[0, 0xF2BD78], [0.6, 0xFFE0B0], [1, 0xE9A75C]]));
    g.rect(-29, -72, 58, 5).fill(0x7E9BEA);
    // The foil, cut in points.
    g.moveTo(-40, -262); g.lineTo(-40, -400); g.lineTo(40, -400); g.lineTo(40, -262); for (let i = 0; i < 6; i++) { g.lineTo(40 - 13.3 * i - 6.7, -286); g.lineTo(40 - 13.3 * (i + 1), -262); } g.close(); g.wash(-26, 0, 26, 0, foil);
    g.restore();
    g.round(-27, -BOTTLE.high, 54, 17, 5).wash(-27, 0, 27, 0, foil); g.rect(-22, -372, 44, 3).fill(0x63400F, 0.5);
    outlineOfBottle(g); g.stroke(0x9BB7FF, 0.20, 1.6);
    if (t <= pop) drawCork(g, 0, -BOTTLE.high - 20, 0);
    else {
      const run = ease(over(t, pop + 0.15, pop + 2.2)), up = ease(over(t, pop, pop + 0.20)) * (1 + 0.22 * Math.exp(-Math.max(0, t - pop - 0.2) / 0.5)), low = 1 - 0.30 * ease(over(t, pop + 1.2, pop + 3.6)), top = -BOTTLE.high + 2;
      // What runs down keeps to the glass: beside the neck, thin, with a drop at its end.
      [[-24.5, 96, 5.5], [-16, 58, 5], [21, 74, 5.5], [9, 34, 5]].forEach(([x, far, r]) => { const y = top + far * run, w = r * 0.72; g.moveTo(x - w, top); g.lineTo(x - w, y - r); g.curveTo(x - r * 1.5, y + r, x + r * 1.5, y + r, x + w, y - r); g.lineTo(x + w, top); g.close(); g.fill(0xF6EAD6, Math.min(1, up)); });
      [[0xE3D5BE, 1.0, 0, 2.5], [0xFFF8EC, 0.90, -1.5, -1.5]].forEach(([c, k, dx, dy]) => froth.forEach(f => { const r = f[2] * up * low * k; g.oval(f[0] * (0.7 + 0.3 * low) + dx - r, top + f[1] * low + dy - r, 2 * r, 2 * r).fill(c); }));
    }
    g.restore();
  }
  function foam(g, t) {
    for (const d of drops) { const s = t - d.t; if (s <= 0 || s >= d.life) continue; const a = 1 - ease(over(s, d.life * 0.55, d.life)), x = BOTTLE.x - 2 + d.vx * s, y = BOTTLE.y - BOTTLE.high - 4 + d.vy * s + 950 * s * s, r = d.r * (0.75 + 0.5 * s); if (y < sill - 4) g.oval(x - r, y - r, 2 * r, 2 * r).fill(0xFFF3DF, 0.92 * a); }
  }
  function popper(g, t) {
    const back = 13 * Math.exp(-Math.max(0, t - crack) / 0.16) * (t > crack ? 1 : 0), L = POPPER.long, W = POPPER.wide;
    g.save(); g.shift(POPPER.x, POPPER.y); g.turn(LEAN + knock(t, crack, -0.055, 17, 0.30)); g.shift(0, back * 0.4);
    const cone = () => { g.moveTo(-7, -2); g.lineTo(-W, -L); g.curveTo(-W * 0.6, -L + 34, W * 0.6, -L + 34, W, -L); g.lineTo(7, -2); g.curveTo(5, 5, -5, 5, -7, -2); g.close(); };
    // Inside, behind the rim: dark, and lit while it goes off.
    const lit = t > crack ? dying(t - crack, 0.30, 0.01) : 0; g.save(); g.shift(0, -L); g.oval(-W, -25, 2 * W, 50).fill(0x2A1A0E); if (lit > 0) g.oval(-W * 0.9, -21, 1.8 * W, 42).fill(0xFFE6C0, lit); g.restore();
    cone(); g.wash(-W, 0, W, 0, [[0, 0xA8662A], [0.22, 0xFFD9A2], [0.48, 0xF0AC5C], [0.80, 0xC27A35], [1, 0x7E4C1C]]);
    g.save(); cone(); g.clip();
    [[-L * 0.98, 0x5D7BD2], [-L * 0.66, 0xF5F5F7], [-L * 0.37, 0x5D7BD2]].forEach(([y, c]) => { g.moveTo(-120, y + 62); g.lineTo(120, y - 30); g.lineTo(120, y + 6); g.lineTo(-120, y + 98); g.close(); g.fill(c, c === 0xF5F5F7 ? 0.80 : 0.92); });
    g.rect(-W, -L - 10, 2 * W, L + 20).wash(-W, 0, W, 0, [[0, 0x000000, 0.34], [0.24, 0x000000, 0], [0.55, 0x000000, 0.06], [1, 0x000000, 0.46]]); g.restore();
    // The rim's near edge.
    g.moveTo(-W, -L); g.curveTo(-W * 0.6, -L + 34, W * 0.6, -L + 34, W, -L); g.stroke(0xFFE9C8, 0.95, 5, 1);
    g.save(); g.shift(0, -L); g.zoom(1, 0.28); g.oval(-W, -W, 2 * W, 2 * W); g.restore(); g.stroke(0xE9AE60, 0.9, 3.4);
    g.restore();
  }
  // Behind everything: the light of it, on the night. Then what stands on the sill.
  function under(g, t) {
    const flash = t > crack ? dying(t - crack, 0.38, 0.004) * (1 - Math.exp(-(t - crack) / 0.02)) : 0, warm = ease(over(t, crack, crack + 0.8)) * (1 - 0.35 * ease(over(t, tease, tease + 1)));
    if (warm > 0) g.halo(960, 470, 1050, [[0, 0xFFC48A, 0.040 * warm], [0.5, 0xFFC48A, 0.018 * warm], [1, 0xFFC48A, 0]]);
    if (flash > 0) g.halo(MOUTH.x + 30, MOUTH.y - 30, 560, [[0, 0xFFE6C0, 0.62 * flash], [0.3, 0xFFC48A, 0.26 * flash], [1, 0xFFC48A, 0]]);
    [[BOTTLE.x, 108], [POPPER.x + 6, 40]].forEach(([x, w]) => { g.save(); g.shift(x, sill + 1); g.zoom(1, 0.07); g.halo(0, 0, w, [[0, 0x000000, 0.9], [0.6, 0x000000, 0.6], [1, 0x000000, 0]]); g.restore(); });
  }
  function props(g, t) {
    bottle(g, t); foam(g, t); popper(g, t); const c = cork(t); if (c) drawCork(g, c.x, c.y, c.turn);
  }

  // Everything that flies at `t`, with room for its light: [x, y, radius], in the frame's points. The cork, pale and quick on
  // the night, has more: the filter that shrinks the frame for the check rings two cells ahead of it. A window of the year flies
  // until it has landed and its flash is dying; from then on it stands, and the check watches it like everything else.
  const flying = t => { if (t < pop || t > fade + 1) return []; const out = pieces.filter(p => !p.goes || t < p.goes.to + 0.05).map(p => piece(p, t)).filter(Boolean).map(q => [q.x, q.y, q.w * 1.9]), c = cork(t); if (c && t < CORK.taps[2] + 0.1) out.push([c.x, c.y, 80]);
    drops.forEach(d => { const s = t - d.t; if (s > 0 && s < d.life) out.push([BOTTLE.x + d.vx * s, BOTTLE.y - BOTTLE.high + d.vy * s + 950 * s * s, 16]); }); ribbons.forEach(r => { if (t > r.t && t < tease + 0.7) for (let u = 0; u <= 1; u += 0.1) { const b = t - r.long * u; if (b > r.t) { const q = loose(r, b); out.push([q.x, q.y, 34]); } } }); return out; };
  return { crack, lands, taps: CORK.taps, pieces, piece, cork, flying, under, props, confetti, streamers, pane, setDown, LOOKS, MARGIN, spots, PANE };
}
