// film.js — what is on screen at every moment: the tempo, the camera, the lights, the words.
//
// `makeFilm(facts, words, options)` reads the facts (facts.py) and the words (words.json) and returns the film:
// `state(t)` is what the shader needs for the frame at `t` seconds, `paint(g, layer, t)` draws the type and the
// devices. Nothing here holds a number about the project: every one comes from the facts.
function makeFilm(facts, words, options) {
  options = options || {};
  const fps = 60, F = n => n / fps;
  const names = options.names !== 'off';

  // MARK: Motion
  const clamp = x => Math.min(1, Math.max(0, x));
  const mix = (a, b, p) => a + (b - a) * p;
  const over = (t, a, b) => b <= a ? (t >= b ? 1 : 0) : clamp((t - a) / (b - a));
  const glide = p => { p = clamp(p); return p * p * p * (10 - 15 * p + 6 * p * p); };    // no jolt at either end
  const settle = p => 1 - Math.pow(1 - clamp(p), 3);
  const say = (s, v) => s.replace(/\{(\w+)\}/g, (_, k) => v && v[k] !== undefined ? v[k] : facts[k]);
  const thousands = n => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ',');

  // MARK: The days, and when each one lights
  const days = facts.days, N = days.length, day = d => days[d - 1];
  const first = facts.firstOutside, firstDay = first ? first.day : 0;
  const lastBig = facts.releases.filter(r => /^\d+\.\d+$/.test(r.name)).slice(-1)[0];     // the newest x.y
  const bigDay = lastBig ? lastBig.day : 0;
  const bigPeople = bigDay ? day(bigDay).people : [];
  const STEP = 22;                                                 // frames a day
  const T = { first: 1.0, tune: 7.6 };
  // The crank slows into two days, waits on them, and picks up again.
  const waits = {};
  const wait = (d, before, hold, after) => { if (d < 4 || d > N - 4) return; before.forEach((f, i) => waits[d - before.length + i] = f); waits[d] = hold; after.forEach((f, i) => waits[d + 1 + i] = f); };
  wait(firstDay, [24, 27, 32], 108, [40, 30, 25]);
  wait(bigDay, [26, 32], 60 + 24 * Math.max(3, bigPeople.length), [34, 27]);
  const at = [0, T.tune]; for (let d = 1; d < N; d++) at.push(at[d] + F(waits[d] || STEP));
  T.last = at[N];
  const playing = t => { let d = 0; while (d < N && at[d + 1] <= t + 1e-6) d++; return d; };

  // MARK: The camera
  const X = d => 140 + ((d - 1) % 20) * 83 + 31, Y = d => 216 + Math.floor((d - 1) / 20) * 126 + 44;
  const HOME = { x: 960, y: 540, k: 1 };
  const on = (d, sx, sy, k) => ({ x: X(d) - (sx - 960) / k, y: Y(d) - (sy - 540) / k, k });
  const moves = [];
  const move = (a, b, from, to, d) => moves.push({ a, b, from, to, px: X(d), py: Y(d) });
  const near1 = on(1, 1240, 500, 5.0), near1b = on(1, 1240, 500, 5.25);
  move(0, 4.4, near1, near1b, 1);
  move(4.4, 7.3, near1b, HOME, 1);
  if (firstDay > 6) { const n = on(firstDay, 1290, 500, 4.4); move(at[firstDay - 7], at[firstDay] + 0.05, HOME, n, firstDay); move(at[firstDay + 1] + 0.45, at[firstDay + 1] + 2.75, n, HOME, firstDay); }
  if (bigDay > 40) { const n = on(bigDay, 1330, 560, 3.4); move(at[bigDay - 5], at[bigDay] + 0.05, HOME, n, bigDay); move(at[bigDay + 3], at[bigDay + 3] + 2.6, n, HOME, bigDay); }
  moves.sort((p, q) => p.a - q.a);
  function camera(t) {
    let m = moves[0]; for (const c of moves) if (t >= c.a) m = c;
    const p = m === moves[0] ? glide(0.5 + 0.5 * over(t, m.a - 4, m.b + 1)) * 2 - 1 : glide(over(t, m.a, m.b));
    const k = Math.exp(mix(Math.log(m.from.k), Math.log(m.to.k), clamp(p)));
    const s = c => [(m.px - c.x) * c.k + 960, (m.py - c.y) * c.k + 540], a = s(m.from), b = s(m.to);
    const sx = mix(a[0], b[0], clamp(p)), sy = mix(a[1], b[1], clamp(p));
    const w = 1;                                                    // a slow hand on the camera, always
    const kk = k * (1 + 0.006 * w * Math.sin(t / 4.6 + 0.4));
    return { x: m.px - (sx - 960) / k + w * 5 * Math.sin(t / 3.7 + 0.5) / k, y: m.py - (sy - 540) / k + w * 3 * Math.sin(t / 2.9 + 1.1) / k, k: kk };
  }

  // MARK: The lights
  // The Windowsill icon has a cat on its sill; the day it landed, so does the wall. (A handle in the data, never on screen here.)
  const CAT = 'joannou';
  const brightness = n => n > 0 ? 0.17 + 1.25 * Math.pow(Math.min(n, 300) / 260, 0.46) : 0;
  function strike(dt) { return dt <= 0 ? 0 : (1 - Math.exp(-dt / 0.030)) * (1 + 0.60 * Math.exp(-dt / 0.20)); }
  function lights(t) {
    const out = new Array(N * 8).fill(0);
    for (let d = 1; d <= N; d++) {
      const q = day(d), i = (d - 1) * 8;
      let a = strike(t - at[d]);
      if (d === 1) a = t < at[1] ? strike(t - T.first) : 1 + 0.60 * Math.exp(-(t - at[1]) / 0.20);
      if (!q.happened) { out[i + 3] = settle(over(t, at[d], at[d] + 0.30)); continue; }
      out[i] = brightness(q.commits) * a;
      out[i + 1] = q.people.length ? 1 : 0;
      out[i + 2] = q.releases.length ? 1.0 * strike(t - at[d]) + (d <= relDay ? releasePulse(t) : 0) : 0;
      out[i + 4] = CAT && q.people.includes(CAT) ? 3 : q.people.length ? 2 : 1;
    }
    return out;
  }
  const relDay = Math.min(58, facts.lastDay), relCount = facts.releases.filter(r => r.day <= relDay).length;
  const releasePulse = t => { const dt = t - at[relDay]; return dt <= 0 ? 0 : 0.9 * Math.exp(-dt / 0.7) * (1 - Math.exp(-dt / 0.05)); };

  // MARK: The words
  const FONT = {
    title: { size: 76, weight: 'bold', tracking: -1.9 }, big: { size: 92, weight: 'bold', tracking: -2.3 },
    mid: { size: 64, weight: 'semibold', tracking: -1.0 }, small: { size: 40, weight: 'medium', tracking: -0.3 },
    note: { size: 34, weight: 'medium', tracking: -0.2 }, count: { size: 76, weight: 'bold', tracking: -1.5 },
    date: { size: 40, weight: 'medium', tracking: -0.3 },
  };
  const WHITE = 0xF5F5F7, GREY = 0xA1A1A6, ACCENT = 0x9BB7FF;
  const lines = [];
  const line = (text, font, x, y, a, b, more) => lines.push(Object.assign({ text, font, x, y, a, b, color: WHITE, align: -1 }, more));
  const mid = { align: 0 };
  line(say(words.september, { firstDate: day(1).label }), FONT.big, 128, 500, T.first + 0.45, 4.75);
  line(words.oneWindow, FONT.big, 128, 606, T.first + 1.35, 4.75, { color: GREY });
  line(words.title, FONT.title, 960, 130, 5.9, at[5] - 0.35, mid);
  line(words.legend, FONT.note, 960, 1000, 6.7, at[5] + 1.9, { align: 0, color: GREY });
  if (facts.publicDay) line(say(words.openSource), FONT.title, 960, 130, at[facts.publicDay], at[facts.publicDay] + 2.3, mid);
  if (facts.longestDark) line(words.nothing, FONT.title, 960, 130, Math.max(at[facts.longestDark[0] + 3], at[facts.publicDay || 1] + 2.65), at[facts.longestDark[1] + 1] + 0.25, { align: 0, color: GREY });
  if (first) {
    const a = at[firstDay], b = at[firstDay + 1] + 0.75;
    line(say(words.firstOther, first), FONT.big, 128, 420, a, b);
    words.firstOtherLines.forEach((s, i) => line(s, FONT.mid, 128, 520 + 74 * i, a + 0.45, b));
    line(say(names ? words.firstOtherCredit : words.firstOtherCreditNoName, first), FONT.small, 128, 680, a + 1.0, b, { color: ACCENT });
  }
  line(say(words.releases, { count: relCount, day: relDay }), FONT.title, 960, 130, at[relDay], at[relDay] + 2.9, mid);
  if (bigDay) {
    const a = at[bigDay], b = at[bigDay + 3] + 0.3;
    line(say(words.bigDay, { day: bigDay }), FONT.big, 128, 400, a, b);
    line(say(words.bigRelease, { release: lastBig.name }), FONT.big, 128, 506, a + 0.25, b, { color: ACCENT });
    if (bigPeople.length && names) {
      line(words.bigMerged, FONT.small, 128, 600, a + 0.55, b, { color: GREY });
      bigPeople.forEach((p, i) => line(p, FONT.small, 128, 654 + 50 * i, a + 0.75 + 0.36 * i, b));
    } else if (bigPeople.length) line(say(words.bigMergedNoNames, { count: bigPeople.length }), FONT.small, 128, 600, a + 0.55, b, { color: GREY });
  }
  line(words.hundred, FONT.title, 960, 130, at[N], at[N] + 2.6, mid);

  function type(g, t) {
    for (const l of lines) {
      if (t < l.a || t > l.b + 0.4) continue;
      const i = over(t, l.a, l.a + 0.5), o = 1 - over(t, l.b, l.b + 0.35), a = i * i * (3 - 2 * i) * o * o * (3 - 2 * o);
      g.text(l.text, l.font, l.x, l.y + 9 * (1 - settle(over(t, l.a, l.a + 0.6))), l.color, a, l.align);
    }
  }
  // "Day 58 … November 18", while the whole wall is in view.
  function counter(g, t) {
    const c = camera(t), a = clamp(1 - (c.k - 1.03) / 0.35) * over(t, 6.4, 7.2) * (1 - over(t, at[N] + 2.6, at[N] + 3.0));
    if (a <= 0) return;
    const d = Math.max(1, playing(t));
    g.text('Day', { size: 44, weight: 'medium', tracking: -0.3 }, 140, 1010, GREY, a);
    g.text(String(d), FONT.count, 236, 1010, WHITE, a);
    g.text(day(d).label, FONT.date, 1780, 1010, GREY, a, 1);
  }

  const duration = at[N] + 4;
  return {
    fps, duration, frames: Math.round(duration * fps), focal: 1500, at, T, lines,
    state(t) {
      const c = camera(t);
      return { views: [{ rect: [0, 0, 1920, 1080], radius: 0, scale: 1, x: c.x, y: c.y, k: c.k, ambient: 1, spill: 1, plaster: 0.30 }],
        lights: lights(t), exposure: 1.0, bloom: 0.16, spread: 0.62, grain: 0.012, glow: [960, 540, 900, 0.0], fade: over(t, 0, 0.8), vignette: 0.18 };
    },
    paint(g, layer, t) {
      if (layer !== 'over') return;
      const c = camera(t), shade = clamp((c.k - 1.25) / 1.2);
      if (shade > 0 && t > at[1]) g.rect(0, 0, 1920, 1080).wash(0, 0, 1250, 0, [[0, 0x000000, 0.86 * shade], [0.42, 0x000000, 0.80 * shade], [1, 0x000000, 0]]);
      counter(g, t); type(g, t);
    },
  };
}
