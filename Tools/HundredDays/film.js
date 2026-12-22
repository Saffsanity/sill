// film.js — what is on screen at every moment: the tempo, the camera, the lights, the words.
//
// `makeFilm(facts, words, options)` reads the facts (facts.py) and the words (words.json) and returns the film:
// `state(t)` is what the shader needs for the frame at `t` seconds, `paint(g, layer, t)` draws the devices and the type.
// Nothing here holds a number about the project: every one comes from the facts, and one that is missing there is left
// out of the film. `options.stats` picks how the numbers are shown (windows, apps, keys, none), `options.names` 'off'
// leaves every handle out.
function makeFilm(facts, words, options) {
  options = options || {};
  const D = options.devices, M = options.marks, names = options.names !== 'off', treatment = options.stats || 'windows';
  const fps = 60, F = n => n / fps;

  // MARK: Motion
  const clamp = x => Math.min(1, Math.max(0, x));
  const mix = (a, b, p) => a + (b - a) * p;
  const over = (t, a, b) => b <= a ? (t >= b ? 1 : 0) : clamp((t - a) / (b - a));
  const glide = p => { p = clamp(p); return p * p * p * (10 - 15 * p + 6 * p * p); };    // no jolt at either end
  const ease = p => { p = clamp(p); return p * p * (3 - 2 * p); };
  const settle = p => 1 - Math.pow(1 - clamp(p), 3);
  const say = (s, v) => s.replace(/\{(\w+)\}/g, (_, k) => v && v[k] !== undefined ? v[k] : facts[k]);
  const inWords = n => ['No', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve'][n] || String(n);
  const thousands = n => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ',');

  // MARK: The days, and when each one lights
  const days = facts.days, N = days.length, day = d => days[d - 1];
  const first = facts.firstOutside, firstDay = first ? first.day : 0;
  const lastBig = facts.releases.filter(r => /^\d+\.\d+$/.test(r.name) && r.day <= N - 5).slice(-1)[0];     // the newest x.y
  const bigDay = lastBig ? lastBig.day : 0;
  const bigPeople = bigDay ? day(bigDay).people : [];
  // Whoever asked to be left out keeps their windows and their notes, and is not named.
  const hidden = String(options.without || '').toLowerCase().split(',').map(s => s.trim()).filter(Boolean), shown = list => list.filter(h => !hidden.includes(h.toLowerCase()));
  const credited = shown(options.credits === 'site' ? facts.people.concat(facts.alsoOnSite || []) : facts.people).sort((a, b) => a.toLowerCase() < b.toLowerCase() ? -1 : 1);
  const bigNames = (n => n.length < bigPeople.length && n.length ? n.concat([say(words.andMore, { count: inWords(bigPeople.length - n.length).toLowerCase() })]) : n)(shown(bigPeople)), firstNamed = names && first && shown([first.login]).length > 0;
  const relDay = Math.min(58, facts.lastDay), relCount = facts.releases.filter(r => r.day <= relDay).length;
  // The day the most people's changes landed together, between the first one and that count of releases.
  const manyDay = days.filter(q => q.day > firstDay + 1 && q.day < relDay - 10).reduce((b, q) => q.people.length > (b ? b.people.length : 2) ? q : b, null);
  const STEP = 21;                                                 // frames a day
  const T = { first: 1.0, tune: 7.6 };
  // The crank slows into two days, waits on them, and picks up again.
  const waits = {};
  const wait = (d, before, hold, after) => { if (d < 4 || d > N - 4) return; before.forEach((f, i) => waits[d - before.length + i] = f); waits[d] = hold; after.forEach((f, i) => waits[d + 1 + i] = f); };
  wait(firstDay, [24, 27, 32], 108, [40, 30, 25]);
  wait(bigDay, [26, 32], 60 + 24 * Math.max(3, bigPeople.length), [34, 27]);
  const at = [0, T.tune]; for (let d = 1; d < N; d++) at.push(at[d] + F(waits[d] || STEP));
  const playing = t => { let d = 0; while (d < N && at[d + 1] <= t + 1e-6) d++; return d; };

  // MARK: The numbers, and how a wall of windows spells one
  const DIGITS = { 0: '###|#.#|#.#|#.#|###', 1: '.#.|##.|.#.|.#.|###', 2: '###|..#|###|#..|###', 3: '###|..#|.##|..#|###', 4: '#.#|#.#|###|..#|..#',
    5: '###|#..|###|..#|###', 6: '###|#..|###|#.#|###', 7: '###|..#|..#|..#|..#', 8: '###|#.#|###|#.#|###', 9: '###|#.#|###|..#|###',
    K: '#.#|#.#|##.|#.#|#.#', M: '#...#|##.##|#.#.#|#...#|#...#', '.': '.|.|.|.|#', ',': '.|.|.|.|#', '+': '...|.#.|###|.#.|...', '*': '..#..|#####|.###.|.###.|#...#' };
  function spell(text) {
    const wide = s => [...s].reduce((n, c) => n + DIGITS[c].indexOf('|') + 1, -1);
    if (wide(text) > 20) text = text.replace(/,/g, ''); if (wide(text) > 20) text = text.replace(/[+*]/g, '');
    let x = Math.floor((20 - wide(text)) / 2); const cells = [];
    for (const c of text) {
      const rows = DIGITS[c].split('|');
      rows.forEach((r, y) => [...r].forEach((q, i) => { if (q === '#') cells.push({ col: x + i, row: y, blue: c === '*' || c === '+' }); }));
      x += rows[0].length + 1;
    }
    return cells;
  }
  const P = facts.profile || {}, G = facts.github || {};
  const badge = (symbol, color) => ({ symbol, color });
  const stats = [
    { key: 'stars', value: G.stars && thousands(G.stars), wall: G.stars && String(G.stars), badge: badge('star.fill', 0x9A7414) },
    { key: 'rating', value: P.rating, wall: P.rating && P.rating + '*', badge: badge('heart.fill', 0xA23E5C) },
    { key: 'views', value: P.views, badge: badge('play.fill', 0x216F8B) },
    { key: 'users', value: P.users, badge: badge('iphone', 0x3062C9) },
    { key: 'downloads', value: P.downloads, badge: badge('arrow.down', 0x23804A) },
  ].filter(s => s.value && /^[\d.,KM+]+$/.test(s.value) && treatment !== 'none').map(s => {
    const w = words.stats[s.key], v = { stars: s.value, rating: P.rating, reviews: P.reviews, views: P.views, users: P.users, downloads: P.downloads, value: s.value };
    return Object.assign(s, { cells: spell(s.wall || s.value), caption: say(w.caption, v), title: w.window, trailing: say(words.appsTrailing, v) });
  });

  // MARK: The sections after day 100
  const S = { hundred: at[N] }, STAT = 2.0;
  S.back = S.hundred + 2.2; S.landed = S.back + 3.0; S.free = S.back + 2.2;     // the words wait for the sill to pass their place
  S.stats = S.free + (treatment === 'apps' || treatment === 'keys' ? 3.5 : 2.45); S.statsEnd = S.stats + stats.length * STAT;
  S.track = stats.length ? S.statsEnd + 0.6 : S.stats + 0.3; S.lock = S.track + 2.0;
  S.thanks = S.track + 1.35; S.close = S.thanks + 4.0; S.fade = S.close + 3.7; S.end = S.fade + 1.15;
  const tap = i => S.stats + i * STAT;

  // MARK: The camera in front of the wall
  const X = d => 140 + ((d - 1) % 20) * 83 + 31, Y = d => 216 + Math.floor((d - 1) / 20) * 126 + 44;
  const HOME = { x: 960, y: 540, k: 1 };
  const on = (d, sx, sy, k) => ({ x: X(d) - (sx - 960) / k, y: Y(d) - (sy - 540) / k, k });
  const moves = [];
  const move = (a, b, from, to, d) => moves.push({ a, b, from, to, px: X(d), py: Y(d) });
  const near = on(1, 1240, 500, 5.0), nearer = on(1, 1240, 500, 5.2);
  move(-3, 4.4, near, nearer, 1);
  move(4.4, 7.3, nearer, HOME, 1);
  if (firstDay > 6) { const n = on(firstDay, 1310, 480, 4.3); move(at[firstDay - 7], at[firstDay] + 0.05, HOME, n, firstDay); move(at[firstDay + 1] + 0.45, at[firstDay + 1] + 2.75, n, HOME, firstDay); }
  // Through the long middle, a slow step toward the row being lit, and back.
  if (firstDay && bigDay > relDay + 14) { const n = { x: 960, y: 492, k: 1.05 }; move(at[firstDay + 9], at[relDay - 6], HOME, n, 50); move(at[relDay], at[relDay + 13], n, HOME, 50); }
  if (bigDay > 40) { const n = on(bigDay, 1330, 560, 3.4); move(at[bigDay - 5], at[bigDay] + 0.05, HOME, n, bigDay); move(at[bigDay + 3], at[bigDay + 3] + 2.6, n, HOME, bigDay); }
  moves.sort((p, q) => p.a - q.a);
  function camera(t) {
    let m = moves[0]; for (const c of moves) if (t >= c.a) m = c;
    const p = glide(over(t, m.a, m.b)), k = Math.exp(mix(Math.log(m.from.k), Math.log(m.to.k), p));
    const s = c => [(m.px - c.x) * c.k + 960, (m.py - c.y) * c.k + 540], a = s(m.from), b = s(m.to), sx = mix(a[0], b[0], p), sy = mix(a[1], b[1], p);
    const w = 1 - ease(over(t, S.back - 2.2, S.back));               // a slow hand on the camera, at rest before the iPad
    return { x: m.px - (sx - 960) / k + w * 5 * Math.sin(t / 3.7 + 0.5) / k, y: m.py - (sy - 540) / k + w * 3 * Math.sin(t / 2.9 + 1.1) / k, k: k * (1 + 0.006 * w * Math.sin(t / 4.6 + 0.4)) };
  }

  // MARK: The stage behind it: the iPad on its sill, then the close on the same sill
  // Stage points are the frame's once the iPad has landed. The wall is the content of a window on the Mac on the iPad.
  const PAD = { x: 393.5, y: 69 }, SILL = 847, LOCK = { x: treatment === 'keys' && stats.length ? 3000 : 2000, y: SILL - 666 };
  const DESK = { x: 73, y: 147.7, w: 987, bar: 18.6, h: 573.75 };                             // the Mac's window, in the iPad's points
  const CONTENT = { x: PAD.x + DESK.x, y: PAD.y + DESK.y + DESK.bar, w: DESK.w, h: DESK.w * 9 / 16 };
  const REST = { x: 960, y: 540, z: 1 };
  const shots = [
    { a: S.back, b: S.landed, from: { x: CONTENT.x + CONTENT.w / 2, y: CONTENT.y + CONTENT.h / 2, z: 1920 / CONTENT.w }, to: REST },
    { a: S.track, b: S.lock, from: REST, to: { x: 960 + LOCK.x, y: 540 + LOCK.y, z: 1 } },
  ];
  // The iPhone of the `keys` treatment, further along the sill.
  const CALL = { x: 2460 - 393 * 0.42, y: SILL - (852 + 13) * 0.84, k: 0.84 };
  if (treatment === 'apps' && stats.length) {
    const list = { x: PAD.x + 468, y: PAD.y + 352, z: 1.98 };
    shots.splice(1, 1, { a: S.stats - 1.15, b: S.stats + 0.05, from: REST, to: list }, { a: S.statsEnd - 0.1, b: S.lock, from: list, to: shots[1].to });
  }
  if (treatment === 'keys' && stats.length) {
    const near = { x: 2460 - (1360 - 960) / 2.62, y: CALL.y + 294 * CALL.k, z: 2.62 };
    shots.splice(1, 1, { a: S.stats - 1.5, b: S.stats + 0.2, from: REST, to: near }, { a: S.statsEnd - 0.1, b: S.lock, from: near, to: shots[1].to });
  }
  function stage(t) {
    let m = shots[0]; for (const s of shots) if (t >= s.a) m = s;
    const p = glide(over(t, m.a, m.b)), A = m.from, B = m.to, z = Math.exp(mix(Math.log(A.z), Math.log(B.z), p));
    if (Math.abs(A.z - B.z) < 1e-9) return { x: mix(A.x, B.x, p), y: mix(A.y, B.y, p), z };
    const fx = (A.x * A.z - B.x * B.z) / (A.z - B.z), fy = (A.y * A.z - B.y * B.z) / (A.z - B.z);  // the point that stays put
    return { x: fx - (fx - A.x) * A.z / z, y: fy - (fy - A.y) * A.z / z, z };
  }
  const toFrame = (c, r) => [(r[0] - c.x) * c.z + 960, (r[1] - c.y) * c.z + 540, r[2] * c.z, r[3] * c.z];
  const onPad = r => [PAD.x + r[0], PAD.y + r[1], r[2], r[3]];

  // MARK: The lights
  // The Windowsill icon has a cat on its sill; the day it landed, so does the wall.
  const CAT = 'joannou';
  const brightness = n => n > 0 ? 0.17 + 1.25 * Math.pow(Math.min(n, 300) / 260, 0.46) : 0;
  const strike = dt => dt <= 0 ? 0 : (1 - Math.exp(-dt / 0.030)) * (1 + 0.60 * Math.exp(-dt / 0.20));
  const relPulse = t => { const dt = t - at[relDay]; return dt <= 0 ? 0 : 0.9 * Math.exp(-dt / 0.7) * (1 - Math.exp(-dt / 0.05)); };
  const blank = () => new Array(N * 8).fill(0);
  function wallLights(t) {
    const out = blank();
    for (let d = 1; d <= N; d++) {
      const q = day(d), i = (d - 1) * 8;
      if (!q.happened) { out[i + 3] = settle(over(t, at[d], at[d] + 0.30)); continue; }
      const a = d > 1 ? strike(t - at[d]) : t < at[1] ? strike(t - T.first) : 1 + 0.60 * Math.exp(-(t - at[1]) / 0.20);
      out[i] = brightness(q.commits) * a; out[i + 1] = q.people.length ? 1 : 0;
      out[i + 2] = q.releases.length ? strike(t - at[d]) + (d <= relDay ? relPulse(t) : 0) : 0;
      out[i + 4] = q.people.includes(CAT) ? 3 : q.people.length ? 2 : 1;
    }
    return out;
  }
  const COLUMN = 0.045;                                              // a number lights a column at a time, left to right
  const lit = (i, c) => tap(i) + 0.16 + c.col * COLUMN + c.row * 0.006;
  function numberLights(t) {
    const out = blank();
    stats.forEach((s, i) => {
      const off = i < stats.length - 1 ? 1 - ease(over(t, tap(i + 1), tap(i + 1) + 0.12)) : 1;
      if (off <= 0 || t < tap(i)) return;
      for (const c of s.cells) { const j = (c.row * 20 + c.col) * 8, a = 0.92 * strike(t - lit(i, c)) * off; if (a > out[j]) { out[j] = a; out[j + 1] = c.blue ? 1 : 0; } }
    });
    return out;
  }
  const steady = s => { const out = blank(); for (const c of s.cells) { const j = (c.row * 20 + c.col) * 8; out[j] = 1.15; out[j + 1] = c.blue ? 1 : 0; } return out; };
  const small = stats.map(steady);

  // MARK: The words
  const FONT = {
    title: { size: 76, weight: 'bold', tracking: -1.9 }, big: { size: 92, weight: 'bold', tracking: -2.3 }, mid: { size: 64, weight: 'semibold', tracking: -1.0 },
    under: { size: 64, weight: 'bold', tracking: -1.5 }, small: { size: 40, weight: 'medium', tracking: -0.3 }, note: { size: 34, weight: 'medium', tracking: -0.2 },
    count: { size: 76, weight: 'bold', tracking: -1.5 }, label: { size: 44, weight: 'medium', tracking: -0.3 }, W: { size: 148, weight: 'semibold', tracking: -3.0 },
    T4: { size: 56, weight: 'medium', tracking: -0.8 }, T5: { size: 26, weight: 'regular', tracking: 0 }, T6: { size: 24, weight: 'regular', tracking: 0.1 }, name: { size: 28, weight: 'regular', tracking: 0 },
  };
  const WHITE = 0xF5F5F7, GREY = 0xA1A1A6, DIM = 0x6E6E73, SOFT = 0x8E8E93, ACCENT = 0x9BB7FF;
  const lines = [];                                                  // every line of type: also the captions file and the chapters
  // `on`: 'frame', or 'lock' for a line that belongs to the close and moves with it.
  const line = (text, font, x, y, a, b, more) => lines.push(Object.assign({ text, font, x, y, a, b, color: WHITE, align: -1, on: 'frame', rise: 9, in: 0.5, out: 0.35 }, more));
  const mid = { align: 0 };
  line(say(words.september, { firstDate: day(1).label }), FONT.big, 128, 500, T.first + 0.45, 4.6);
  line(words.oneWindow, FONT.big, 128, 606, T.first + 1.35, 4.6, { color: GREY });
  line(words.title, FONT.title, 960, 112, 5.6, at[5] - 0.35, mid);
  line(words.legend, FONT.note, 960, 166, 6.2, at[5] - 0.35, { align: 0, color: GREY });
  if (facts.publicDay) line(say(words.openSource), FONT.title, 960, 130, at[facts.publicDay], at[facts.publicDay] + 2.3, mid);
  if (facts.longestDark) line(words.nothing, FONT.title, 960, 130, Math.max(at[facts.longestDark[0] + 3], at[facts.publicDay || 1] + 2.65), at[facts.longestDark[1] + 1] + 0.25, { align: 0, color: GREY });
  if (first) {
    const a = at[firstDay], b = at[firstDay + 1] + 0.75;
    line(say(words.firstOther, first), FONT.big, 128, 400, a, b);
    words.firstOtherLines.forEach((s, i) => line(s, FONT.mid, 128, 500 + 74 * i, a + 0.40, b));
    line(say(firstNamed ? words.firstOtherCredit : words.firstOtherCreditNoName, first), FONT.small, 128, 660, a + 0.95, b, { color: ACCENT });
  }
  if (manyDay) line(say(words.more, { day: manyDay.day, Count: inWords(manyDay.people.length) }), FONT.title, 960, 130, at[manyDay.day] + 0.55, at[manyDay.day] + 3.1, mid);
  line(say(words.releases, { count: relCount, day: relDay }), FONT.title, 960, 130, at[relDay], at[relDay] + 2.9, mid);
  if (bigDay) {
    const a = at[bigDay], b = at[bigDay + 3] + 0.3;
    line(say(words.bigDay, { day: bigDay }), FONT.big, 128, 330, a, b);
    line(say(words.bigRelease, { release: lastBig.name }), FONT.big, 128, 436, a + 0.25, b, { color: ACCENT });
    if (bigNames.length && names) {
      line(words.bigMerged, FONT.small, 128, 530, a + 0.60, b, { color: GREY });
      bigNames.forEach((p, i) => line(p, FONT.small, 128, 584 + 50 * i, a + 0.80 + 0.36 * i, b));
    } else if (bigPeople.length) line(say(words.bigMergedNoNames, { count: bigPeople.length }), FONT.small, 128, 530, a + 0.60, b, { color: GREY });
  }
  line(words.hundred, FONT.title, 960, 130, S.hundred, S.back - 0.2, mid);
  {
    const gap = 34, w = words.free.map(s => D ? options.measure(s, FONT.under) : 0), all = w.reduce((p, q) => p + q, 0) + gap * (w.length - 1);
    let x = 960 - all / 2; words.free.forEach((s, i) => { line(s, FONT.under, x, 948, S.free + 0.45 * i, S.free + 2.35, { in: 0.35, out: 0.25 }); x += w[i] + gap; });
    line(words.whatItIs, FONT.note, 960, 1004, S.back + 1.85, S.free + 2.35, { align: 0, color: GREY, out: 0.25 });
  }
  stats.forEach((s, i) => {
    const a = tap(i) + 0.14, b = tap(i) + STAT - 0.12, quick = { in: 0.28, out: 0.20 };
    if (treatment === 'windows') line(s.caption, FONT.under, 960, 948, a, b, Object.assign({ align: 0 }, quick));
    if (treatment === 'keys') {                                       // the number large, the rest of its sentence under it
      line(s.value, { size: 148, weight: 'bold', tracking: -4 }, 128, 520, a, b, quick);
      const rest = s.caption.replace(s.value, '').trim().split(', '); rest.forEach((r, j) => line(j < rest.length - 1 ? r + ',' : r, FONT.mid, 128, 604 + 74 * j, a + 0.08, b, quick));
    }
  });
  // The close, in the last film's places (its lockup's sill at y 666).
  const LOCKED = { on: 'lock', align: 0 };
  line(words.thanks, { size: 72, weight: 'bold', tracking: -1.8 }, 960, 762, S.thanks, S.close - 0.25, LOCKED);
  line(say(words.thanksNumbers, { merged: thousands(facts.merged), outside: facts.outside, people: facts.people.length }), { size: 36, weight: 'medium', tracking: -0.2 }, 960, 824, S.thanks + 0.45, S.close - 0.25, Object.assign({ color: GREY }, LOCKED));
  if (names && credited.length) {
    const f = FONT.name, rows = [], gap = 30, wide = s => options.measure(s, f); let row = [], w = 0;
    const list = credited, total = list.reduce((n, s) => n + wide(s) + gap, 0), want = total / Math.ceil(total / 1180);
    for (const s of list) { if (row.length && w + wide(s) / 2 > want) { rows.push(row); row = []; w = 0; } row.push(s); w += wide(s) + gap; } if (row.length) rows.push(row);
    rows.forEach((r, i) => {
      let x = 960 - (r.reduce((n, s) => n + wide(s) + gap, 0) - gap) / 2;
      r.forEach((s, j) => { line(s, f, x, 888 + 42 * i, S.thanks + 0.85 + 0.12 * i + 0.03 * j, S.close - 0.25, { on: 'lock', color: SOFT, credit: true }); x += wide(s) + gap; });
    });
  }
  line(words.closeLine, FONT.T4, 960, 768, S.close, S.fade, LOCKED);
  const row = (() => {
    const w1 = options.measure(words.appStore, FONT.T5), w2 = options.measure(words.download, FONT.T5), b = M.badgeWidth(44), h = M.gitHubWidth(30), w = M.brewWidth(36);
    let x = 960 - (b + 18 + w1 + 64 + h + 12 + w + 18 + w2) / 2; const r = { badge: x }; r.appStore = x + b + 18; r.gitHub = r.appStore + w1 + 64; r.brew = r.gitHub + h + 12; r.download = r.brew + w + 18; return r;
  })();
  line(words.appStore, FONT.T5, row.appStore, 853, S.close + 0.4, S.fade, { on: 'lock', color: SOFT });
  line(words.download, FONT.T5, row.download, 853, S.close + 0.7, S.fade, { on: 'lock', color: SOFT });
  line(words.contribute, FONT.T5, 960, 896, S.close + 1.0, S.fade, Object.assign({ color: SOFT }, LOCKED));
  words.legal.forEach((s, i) => line(s, FONT.T6, 960, 984 + 30 * i, S.close + 1.3, S.fade, Object.assign({ color: DIM, legal: true }, LOCKED)));

  function type(g, t, where, dx, dy) {
    for (const l of lines) {
      if (l.on !== where || t < l.a || t > l.b + l.out) continue;
      const a = ease(over(t, l.a, l.a + l.in)) * (1 - ease(over(t, l.b, l.b + l.out)));
      g.text(l.text, l.font, l.x + dx, l.y + dy + l.rise * (1 - settle(over(t, l.a, l.a + l.in + 0.1))), l.color, a, l.align);
    }
  }
  // "Day 58 … 4,953 stars … November 18". The day and its date show while the whole wall is in view; the stars stay on.
  const starsAt = t => {
    const list = facts.starsByDay; if (!list) return 0;
    const d = Math.min(playing(t), list.length); if (d < 1) return 0;
    const from = d > 1 ? list[d - 2] : 0, span = d < N ? at[d + 1] - at[d] : 0.4;
    return Math.round(mix(from, list[d - 1], settle(over(t, at[d], at[d] + Math.min(1.5, span * 0.95)))));
  };
  const starDay = facts.starsByDay ? facts.starsByDay.findIndex(v => v > 0) + 1 : 0;
  function counter(g, t) {
    const gone = 1 - ease(over(t, S.back - 0.50, S.back - 0.05));       // all gone before the camera leaves the wall
    const c = camera(t), a = clamp(1 - (c.k - 1.03) / 0.35) * ease(over(t, 6.6, 7.4)) * gone;
    if (a > 0) {
      const d = Math.max(1, playing(t));
      g.text('Day', FONT.label, 140, 1010, GREY, a); g.text(String(d), FONT.count, 236, 1010, WHITE, a); g.text(day(d).label, FONT.small, 1780, 1010, GREY, a, 1);
    }
    if (starDay && t > at[starDay]) {
      const b = ease(over(t, at[starDay], at[starDay] + 0.4)) * gone, n = thousands(starsAt(t)), w = options.measure(n, FONT.count), u = options.measure(words.starsCount, FONT.label), x = 960 - (w + 16 + u) / 2;
      g.text(n, FONT.count, x, 1010, WHITE, b); g.text(words.starsCount, FONT.label, x + w + 16, 1010, GREY, b);
    }
  }

  // MARK: Sill on the iPad
  const picked = t => { let i = -1; stats.forEach((_, j) => { if (t >= tap(j) + 0.03) i = j; }); return i; };
  function screen(t) {
    // Which window streams: −1 the Desktop, else a number's own window.
    const back = stats.length && t >= S.statsEnd + 0.03, i = back ? -1 : picked(t), last = stats.length - 1;
    const since = back ? t - S.statsEnd - 0.03 : i >= 0 ? t - tap(i) - 0.03 : 9;
    const show = treatment === 'keys' ? 0 : back ? 1 - ease(since / 0.18) : i > 0 ? 1 : i === 0 ? ease(since / 0.18) : 0;
    return { i, show, title: stats[back ? last : Math.max(0, i)] };
  }
  const thumbs = (stats.length ? stats : []).map(s => ({ badge: s.badge, draw: (g, x, y, w, h) => { g.rect(x, y, w, h).fill(0x05060A); g.rect(x, y, w, 7).fill(0x2A2C31); [0xFF5F57, 0xFEBC2E, 0x28C840].forEach((c, i) => g.oval(x + 4 + 5.4 * i, y + 2, 3, 3).fill(c)); } }));
  const THUMB = { bar: 7, scale: 0.0592 };
  // The iPhone's strip: after each number from the second on, a finger pulls the next window under it.
  const pull = i => tap(i) + 1.05, SLOT = 92;
  const scroll = t => { let x = 0; for (let i = 1; i < stats.length - 1; i++) x += SLOT * ease(over(t, pull(i), pull(i) + 0.42)); return x; };
  function touches(t) {
    const out = [], add = (when, x, y) => out.push({ when, x, y });
    if (treatment === 'apps' && stats.length) { const r = D.IPAD.apps; add(S.stats - 0.95, r[0] + r[2] / 2, r[1] + r[3] / 2 + 3); }
    if (treatment === 'windows') { stats.forEach((_, i) => { const r = D.IPAD.thumb(i); add(tap(i), r[0] + r[2] / 2 + 6, r[1] + r[3] / 2 + 4); }); if (stats.length) { const r = D.IPAD.desktop; add(S.statsEnd, r[0] + r[2] / 2, r[1] + r[3] / 2 + 3); } }
    if (treatment === 'keys') stats.forEach((_, i) => { const r = D.PHONE.thumb(Math.min(i, 1)); add(tap(i), r[0] + r[2] / 2 + 4, r[1] + 28); });
    return out;
  }
  const pressOf = (t, when) => ease(over(t, when - 0.07, when)) * (1 - ease(over(t, when + 0.04, when + 0.22)));
  function ui(t) {
    const s = screen(t), u = { thumbs, desktop: 1, picked: null, press: null, pressed: 0, apps: 0 };
    if (treatment === 'windows' && s.i >= 0) { u.desktop = 0; u.picked = s.i; }
    if (treatment === 'windows') stats.forEach((_, i) => { const p = pressOf(t, tap(i)); if (p > 0) { u.press = i; u.pressed = p; } });
    if (treatment === 'windows' && stats.length) { const p = pressOf(t, S.statsEnd); if (p > 0) { u.press = 'desktop'; u.pressed = p; } }
    if (treatment === 'apps' && stats.length) {
      const open = S.stats - 0.95;
      u.apps = ease(over(t, open, open + 0.20)) * (1 - ease(over(t, S.statsEnd, S.statsEnd + 0.20))); u.desktop = s.i < 0 ? 1 : 0; u.picked = s.i >= 0 ? s.i : null;
      const p = pressOf(t, open); if (p > 0) { u.press = 'apps'; u.pressed = p; }
      u.rows = stats.map((q, i) => ({ title: q.title, trailing: q.trailing, badge: q.badge, lit: s.i === i ? 1 : 0 }));
    }
    if (treatment === 'keys') {
      // The key row turns over, a cap at a time, from its own names to the number, and back at the end.
      const plain = ['esc', 'tab', 'ctrl', 'opt', 'cmd', 'shift'], i = Math.max(-1, picked(t)), faces = j => j < 0 || j >= stats.length ? plain : (q => { const c = [...q.value, ...(q.key === 'stars' || q.key === 'rating' ? ['★'] : [])], pad = Math.floor((6 - c.length) / 2); return plain.map((_, k) => c[k - pad] || ''); })(stats[j]);
      const now = t >= S.statsEnd ? stats.length : i, when = now < 0 ? -9 : now >= stats.length ? S.statsEnd : tap(now);
      u.caps = plain.map((_, k) => { const p = ease(over(t, when + 0.10 + 0.07 * k, when + 0.34 + 0.07 * k)); const j = p < 0.5 ? now - 1 : now, label = faces(j)[k]; return [label, p, j >= 0 && j < stats.length && label ? 1 : 0]; });
      u.picked = i >= 0 && t < S.statsEnd ? i : null; u.scroll = scroll(t);
      stats.forEach((_, j) => { const p = pressOf(t, tap(j)); if (p > 0) { u.press = j; u.pressed = p; } });
    }
    return u;
  }

  // MARK: Beside the film

  // The words on screen, and the sounds that carry meaning, for the captions file: [from, to, text], one at a time.
  function captions() {
    const c = words.captions, out = [], cue = (a, b, ...text) => out.push([a, b, text.filter(Boolean).join(' ')]);
    cue(T.first, 4.6, c.note, say(words.september, { firstDate: day(1).label }), words.oneWindow);
    cue(5.6, at[5] - 0.05, words.title, words.legend, c.tune);
    const list = [];
    if (facts.publicDay) list.push([at[facts.publicDay], at[facts.publicDay] + 2.3, say(words.openSource)]);
    if (facts.longestDark) list.push([Math.max(at[facts.longestDark[0] + 3], at[facts.publicDay || 1] + 2.65), at[facts.longestDark[1] + 1] + 0.25, words.nothing + ' ' + c.silence]);
    if (first) list.push([at[firstDay], at[firstDay + 1] + 0.75, [say(words.firstOther, first), words.firstOtherLines.join(' '), c.second].join(' ')]);
    if (manyDay) list.push([at[manyDay.day] + 0.55, at[manyDay.day] + 3.1, say(words.more, { day: manyDay.day, Count: inWords(manyDay.people.length) })]);
    list.push([at[relDay], at[relDay] + 2.9, say(words.releases, { count: relCount, day: relDay })]);
    if (bigDay) list.push([at[bigDay], at[bigDay + 3] + 0.3, [say(words.bigDay, { day: bigDay }), say(words.bigRelease, { release: lastBig.name }), !bigPeople.length ? '' : names && bigNames.length ? words.bigMerged + ' ' + bigNames.join(', ') + '.' : say(words.bigMergedNoNames, { count: bigPeople.length })].join(' ')]);
    list.push([S.hundred, S.back - 0.2, words.hundred], [S.back + 0.3, S.free - 0.05, c.far], [S.free, S.free + 2.35, words.free.join(' ') + ' ' + words.whatItIs]);
    stats.forEach((s, i) => list.push([tap(i) + 0.14, tap(i) + STAT - 0.05, s.caption]));
    list.push([S.thanks, S.close - 0.25, [words.thanks, say(words.thanksNumbers, { merged: thousands(facts.merged), outside: facts.outside, people: facts.people.length }), c.chord].join(' ')], [S.close, S.fade, [words.closeLine, words.appStore, words.download + '.', words.contribute].join(' ')]);
    list.sort((p, q) => p[0] - q[0]).forEach((q, i) => cue(q[0], Math.min(q[1], i + 1 < list.length ? list[i + 1][0] - 0.02 : 1e9), q[2])); return out;
  }
  // YouTube wants the first at 0:00 and ten seconds or more in each.
  function chapters() {
    const w = words.chapters, all = [[0, w.start], first && [at[firstDay], say(w.first, first)], bigDay && [at[bigDay], say(w.big, { day: bigDay, release: lastBig.name })], [S.back, w.ipad], [S.track, w.thanks]].filter(Boolean).map(([t, s]) => [Math.floor(t), s]);
    return all.filter((c, i) => (i + 1 < all.length ? all[i + 1][0] : S.end) - c[0] >= 10 || i === 0);
  }
  function description() {
    const clock = t => Math.floor(t / 60) + ':' + String(t % 60).padStart(2, '0'), numbers = stats.map(s => s.caption).join(' ');
    const v = { commits: thousands(facts.commits), merged: thousands(facts.merged), outside: facts.outside, people: facts.people.length, releases: facts.releases.length, numbers, names: names ? credited.join(', ') : 'Everyone who sent a change, an issue or an idea.', chapters: chapters().map(([t, s]) => clock(t) + ' ' + s).join('\n') };
    return words.description.filter(l => l !== '{numbers}' || numbers).map(l => say(l, v)).join('\n') + '\n';
  }
  // Where the light of window `d` is on the frame at `t`: its middle and its size (for the check that follows it).
  function whereIs(d, t) {
    if (t < S.back) { const c = camera(t); return { x: (X(d) - c.x) * c.k + 960, y: (Y(d) - c.y) * c.k + 540, w: 62 * c.k, h: 88 * c.k }; }
    const v = stage(t), q = CONTENT.w / 1920 * v.z; return { x: (CONTENT.x + X(d) * CONTENT.w / 1920 - v.x) * v.z + 960, y: (CONTENT.y + Y(d) * CONTENT.w / 1920 - v.y) * v.z + 540, w: 62 * q, h: 88 * q };
  }
  // Every move of the camera, and a window with dark ones round it to follow: [what, from, to, window].
  const passages = () => [['back to the whole wall', 3.6, 7.4, 1], bigDay && ['in to day ' + bigDay, at[bigDay - 5], at[bigDay] - 0.05, 69], ['out to the iPad', S.back - 0.3, S.landed + 0.2, 4], ['along the sill', S.track - 0.2, S.track + 0.95, 69]].filter(Boolean);
  // The storyboard's moments, for the stills.
  const beats = () => [3.6, 7.2, at[7] + 0.2, at[16], first && at[firstDay] + 1.7, at[relDay] + 1.4, bigDay && at[bigDay] + 2.9, S.hundred + 1.3, S.back + 0.9, S.free + 2.1, stats.length && tap(0) + 1.5, stats.length > 1 && tap(1) + 1.5, S.thanks + 2.6, S.close + 2.8].filter(Boolean).map(t => Math.round(t * 60) / 60);
  // The two thumbnails, each a frame of its own: the finished wall, and the first blue window among warm ones.
  const poster = {
    wall: { view: { x: 960, y: 498, k: 1.10 }, lines: words.thumbnails.wall, size: 372, x: 90, y: 966, shade: [0, 470, 0, 1080, [[0, 0, 0], [0.42, 0, 0.90], [1, 0, 0.97]]] },
    blue: first && { view: on(firstDay, 1420, 500, 6.1), lines: words.thumbnails.blue, size: 220, x: 84, y: 500, shade: [0, 0, 1500, 0, [[0, 0, 0.96], [0.55, 0, 0.84], [1, 0, 0]]] },
  };
  function posterFilm(kind) {
    const q = poster[kind]; if (!q) return null;
    return { fps, focal: 1500, frames: 1, state: () => ({ exposure: 1.12, bloom: 0.22, spread: 0.66, grain: 0.008, glow: [960, 540, 900, 0], fade: 1, vignette: 0.10, lights: (l => { if (kind === 'blue') l[(firstDay - 1) * 8] = 0.95; return l; })(wallLights(S.hundred + 1.5)), views: [Object.assign({ rect: [0, 0, 1920, 1080], radius: 0, scale: 1, at: [960, 540], ambient: 1.15, spill: 1.15, plaster: 0.3, set: 0 }, q.view)] }),
      paint(g, layer) { if (layer !== 'over') return; g.rect(0, 0, 1920, 1080).wash(...q.shade); const f = { size: q.size, weight: 'bold', tracking: -q.size * 0.034 }; q.lines.forEach((s, i) => g.text(s, f, q.x, q.y + i * q.size * 0.98, WHITE, 1)); } };
  }

  return {
    fps, duration: S.end, frames: Math.round(S.end * fps), focal: 1500, at, T, S, lines, stats, tap, lit, STAT, camera, stage, playing, firstDay, bigDay, relDay, manyDay, starDay, captions, chapters, description, beats, whereIs, passages, posterFilm, treatment,
    state(t) {
      const c = camera(t), st = { exposure: 1, bloom: 0.16, spread: 0.62, grain: 0.012, glow: [960, 540, 900, 0], fade: ease(over(t, 0, 0.9)), vignette: 0.18, views: [], lights: wallLights(t) };
      const wall = { x: c.x, y: c.y, k: c.k, ambient: 1, spill: 1, plaster: 0.30, set: 0 };
      if (t < S.back) {
        // The shutter is open for half a frame.
        const a = camera(t - F(0.25)), b = camera(t + F(0.25)), drift = [b.x - a.x, b.y - a.y, Math.log(b.k / a.k)];
        st.views.push(Object.assign({ rect: [0, 0, 1920, 1080], radius: 0, scale: 1, at: [960, 540], drift }, wall)); return st;
      }
      if (t < S.lock) {
        const v = stage(t), s = screen(t), z = v.z;
        const win = toFrame(v, onPad([DESK.x, DESK.y, DESK.w, DESK.h])), inner = toFrame(v, [CONTENT.x, CONTENT.y, CONTENT.w, CONTENT.h]);
        const rim = ease(over(t, S.back, S.back + 0.8));                  // the window's corners round as its edges come into view
        if (s.show < 1) st.views.push(Object.assign({ rect: win, radius: 8 * z * rim, scale: inner[2] / 1920, at: [inner[0] + inner[2] / 2, inner[1] + inner[3] / 2], opacity: 1 - s.show }, wall));
        const p = D.IPAD.picture, BAR = 22;
        if (s.show > 0) { const r = toFrame(v, onPad(p)), aside = treatment === 'apps'; st.views.push({ rect: r, radius: D.IPAD.radius * z, scale: (aside ? 0.31 : 0.612) * z, at: aside ? [r[0] + 676 * z, r[1] + 236 * z] : [r[0] + r[2] / 2, r[1] + (r[3] + BAR * z) / 2 - 2 * z], opacity: s.show, x: 960, y: 512, k: 1, ambient: 1, spill: 1, plaster: 0.30, set: 1 }); }
        if (treatment === 'keys' && stats.length) {
          const q = D.PHONE.picture, r = toFrame(v, [CALL.x + q[0] * CALL.k, CALL.y + q[1] * CALL.k, q[2] * CALL.k, q[3] * CALL.k]);
          st.views.push({ rect: r, radius: D.PHONE.radius * CALL.k * z, scale: 0.213 * CALL.k * z, at: [r[0] + r[2] / 2, r[1] + r[3] / 2 + 6 * CALL.k * z], opacity: 1, x: 960, y: 512, k: 1, ambient: 1, spill: 1, plaster: 0.3, set: 1 });
          thumbs.forEach((_, i) => {
            const b = D.PHONE.thumb(i), x0 = b[0] + 1 - scroll(t), a = Math.max(6, x0), c1 = Math.min(298, x0 + b[2] - 2); if (c1 - a < 1) return;
            const e = toFrame(v, [CALL.x + a * CALL.k, CALL.y + (b[1] + 6) * CALL.k, (c1 - a) * CALL.k, (b[3] - 7) * CALL.k]), mx = toFrame(v, [CALL.x + (x0 + b[2] / 2 + 2) * CALL.k, 0, 0, 0])[0];
            st.views.push({ rect: e, radius: 6.5 * CALL.k * z, scale: 0.0455 * CALL.k * z, at: [mx, e[1] + e[3] / 2], x: 960, y: 512, k: 1, ambient: 0.75, spill: 1, plaster: 0, set: 2 + i }); });
        }
        st.lights = st.lights.concat(numberLights(t)); small.forEach(l => { st.lights = st.lights.concat(l); });
        thumbs.forEach((_, i) => {
          const q = D.IPAD.thumb(i), u = ui(t), sc = 1 - (u.press === i ? 0.04 * u.pressed : 0), w = q[2] * sc, h = (q[3] - THUMB.bar) * sc, cx = q[0] + q[2] / 2, cy = q[1] + q[3] / 2 + THUMB.bar / 2 * sc;
          const r = toFrame(v, onPad([cx - w / 2 + 1, cy - h / 2, w - 2, h - 1]));
          st.views.push({ rect: r, radius: 8.5 * z * sc, scale: THUMB.scale * z * sc, at: [r[0] + r[2] / 2 + 4 * z * sc, r[1] + r[3] / 2 - 1 * z * sc], x: 960, y: 512, k: 1, ambient: 0.75, spill: 1, plaster: 0, set: 2 + i });
        });
      }
      const gone = 1 - ease(over(t, S.fade, S.fade + 0.6));
      const lk = ease(over(t, S.track, S.lock)); st.glow = [mix(960, 960, lk), mix(430, 340, lk), 900, 0.06 * ease(over(t, S.back, S.landed)) * gone];
      return st;
    },
    paint(g, layer, t) {
      if (t < S.back) {
        if (layer !== 'over') return;
        const c = camera(t), shade = clamp((c.k - 1.25) / 1.2);
        if (shade > 0 && t > at[1]) {
          g.rect(0, 0, 1920, 1080).wash(0, 0, 1180, 0, [[0, 0x000000, 0.90 * shade], [0.50, 0x000000, 0.84 * shade], [1, 0x000000, 0]]);
          g.rect(0, 0, 1920, 1080).wash(0, 840, 0, 1080, [[0, 0x000000, 0], [0.7, 0x000000, 0.80 * shade], [1, 0x000000, 0.88 * shade]]);
        }
        counter(g, t); type(g, t, 'frame', 0, 0); return;
      }
      const v = stage(t), z = v.z, s = screen(t), u = ui(t), gone = 1 - ease(over(t, S.fade, S.fade + 0.6));
      const inStage = body => { g.save(); g.shift(960 - v.x * z, 540 - v.y * z); g.zoom(z); body(); g.restore(); };
      const pad = t < S.lock;
      if (layer === 'under') {
        inStage(() => {
          // The sill: the films' thin blue line. It slides along with the camera, from under the iPad to under the name.
          const a = glide(over(t, S.track, S.lock - 0.25)), b = glide(over(t, S.track + 0.15, S.lock)), out = glide(over(t, S.fade + 0.15, S.fade + 0.85));
          let l = mix(180, 700 + LOCK.x, b), r = mix(1740, 1220 + LOCK.x, a); const m = (l + r) / 2; l = mix(l, m, out); r = mix(r, m, out);
          const on = ease(over(t, S.back, S.back + 0.4));
          if (r - l > 1) {
            const ends = al => [[0, ACCENT, 0], [0.2, ACCENT, al], [0.8, ACCENT, al], [1, ACCENT, 0]];
            for (let i = 6; i >= 1; i--) g.rect(l, SILL - 3.4 * i, r - l, 6.8 * i).wash(l, 0, r, 0, ends(0.016 * on));
            g.rect(l, SILL - 1, r - l, 2).wash(l, 0, r, 0, ends(0.55 * on));
          }
          if (pad) { g.save(); g.shift(PAD.x + 566, SILL); g.zoom(1, 0.045); g.halo(0, 0, 640, [[0, 0x000000, 0.75], [0.8, 0x000000, 0.4], [1, 0x000000, 0]]); g.restore(); }
          if (pad) { g.save(); g.shift(PAD.x, PAD.y); D.ipad(g, u, (h, p) => {
            D.wallpaper(h, p[0], p[1], p[2], p[3]); D.menuBar(h, p[0], p[1], p[2], 0.62);
            for (let i = 6; i >= 1; i--) h.smooth(DESK.x - 3 * i, DESK.y + 5 - 2 * i, DESK.w + 6 * i, DESK.h + 5 * i, 8 + 3 * i).fill(0x000000, 0.075);
            if (s.show > 0) h.rect(p[0], p[1], p[2], p[3]).fill(0x000000, s.show);
          }); g.restore(); }
          if (pad && treatment === 'keys' && stats.length) { g.save(); g.shift(CALL.x, CALL.y); g.zoom(CALL.k); D.phone(g, u); g.restore(); }
        });
        return;
      }
      if (pad) inStage(() => {
        g.save(); g.shift(PAD.x, PAD.y);
        g.group(1 - s.show, () => D.titleBar(g, DESK.x, DESK.y, DESK.w, DESK.bar, words.window, 8));
        const p = D.IPAD.picture;
        if (s.title && s.show > 0) g.group(s.show, () => D.titleBar(g, p[0], p[1], p[2], 22, s.title.title, D.IPAD.radius));
        D.ipadFront(g, u, ease(over(t, S.back, S.back + 1.0)));
        if (treatment === 'apps') D.appsList(g, u);
        for (const q of treatment === 'keys' ? [] : touches(t)) { const dt = t - q.when; if (dt > -0.14 && dt < 0.45) D.touch(g, q.x, q.y, 58, ease(over(dt, -0.14, -0.02)) * (1 - ease(over(dt, 0.12, 0.42))), 1.25 - 0.25 * settle(over(dt, -0.14, 0))); }
        g.restore();
        if (treatment === 'keys' && stats.length) { g.save(); g.shift(CALL.x, CALL.y); g.zoom(CALL.k); D.phoneFront(g, u);
          for (const q of touches(t)) { const dt = t - q.when; if (dt > -0.14 && dt < 0.45) D.touch(g, q.x, q.y, 44, ease(over(dt, -0.14, -0.02)) * (1 - ease(over(dt, 0.12, 0.42))), 1.25 - 0.25 * settle(over(dt, -0.14, 0))); }
          for (let i = 1; i < stats.length - 1; i++) { const dt = t - pull(i); if (dt > -0.14 && dt < 0.7) D.touch(g, 150 - SLOT * ease(over(dt, 0, 0.42)), 424, 44, ease(over(dt, -0.14, -0.02)) * (1 - ease(over(dt, 0.42, 0.66)))); }
          g.restore(); }
      });
      type(g, t, 'frame', 0, 0);
      if (t > S.track) {
        const dx = LOCK.x - (v.x - 960), dy = LOCK.y - (v.y - 540), lit = ease(over(t, S.track + 0.5, S.lock - 0.1)) * gone;
        if (dx < 1700) {
          g.group(lit, () => { M.icon(g, 960 + dx, 340 + dy, 300); g.text('Sill', FONT.W, 960 + dx, 650 + dy, WHITE, 1, 0); });
          type(g, t, 'lock', dx, dy);
          const m = ease(over(t, S.close + 0.4, S.close + 0.9)) * gone, n = ease(over(t, S.close + 0.7, S.close + 1.2)) * gone;
          g.group(m, () => M.badge(g, row.badge + dx, 822 + dy, 44)); g.group(n, () => { M.gitHub(g, row.gitHub + dx, 829 + dy, 30); M.brew(g, row.brew + dx, 826 + dy, 36); });
        }
      }
    },
  };
}
