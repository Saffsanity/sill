// film.js — what is on screen at every moment: the tempo, the camera, the lights, the words.
//
// `makeFilm(facts, words, options)` reads the facts (facts.py) and the words (words.json) and returns the film:
// `state(t)` is what the shader needs for the frame at `t` seconds, `paint(g, layer, t)` draws the devices and the type.
// Nothing here holds a number about the project: every one comes from the facts, and one that is missing there is left
// out of the film. `options.stats` picks how the numbers are shown (windows, apps, keys, none), `options.days` how a day
// goes by (glow, frame, light), `options.names` 'off' leaves every handle and every sponsor out, `options.ending` picks the
// last seconds: 'blue' (three strokes of the year's own windows turn blue) or 'plain' (the year alone, as in the fourth cut).
function makeFilm(facts, words, options) {
  options = options || {};
  const D = options.devices, M = options.marks, names = options.names !== 'off', treatment = options.stats || 'windows';
  const fps = 60, F = n => n / fps, WAY = Math.max(0, ['glow', 'frame', 'light'].indexOf(options.days || 'glow'));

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
  const place = n => n + (n % 100 > 10 && n % 100 < 14 ? 'th' : ['th', 'st', 'nd', 'rd'][n % 10] || 'th');       // 1st, 2nd, 7th

  // MARK: The days, and when each one lights
  const days = facts.days, N = days.length, day = d => days[d - 1], released = v => facts.releases.find(r => r.version === v) || null;
  const first = facts.firstOutside, firstDay = first ? first.day : 0, publicDay = facts.publicDay || 0, quiet = facts.longestDark;
  const lastBig = facts.releases.filter(r => /^\d+\.\d+$/.test(r.name) && r.day <= N - 5).slice(-1)[0];     // the newest x.y
  const bigDay = lastBig ? lastBig.day : 0;
  const bigPeople = bigDay ? day(bigDay).people : [];
  const withVideo = released(facts.filmRelease), videoDay = withVideo ? withVideo.day : 0;        // the release the first video went with
  const shipped = facts.releases.find(r => (r.outside || []).length), shipDay = shipped ? shipped.day : 0;     // the first with other people's work in it
  const bugs = facts.bugs, bugDay = bugs ? bugs.day : 0;
  // Whoever asked to be left out keeps their windows and their notes, and is not named.
  const hidden = String(options.without || '').toLowerCase().split(',').map(s => s.trim()).filter(Boolean), shown = list => list.filter(h => !hidden.includes(h.toLowerCase()));
  const credited = shown(options.credits === 'site' ? facts.people.concat(facts.alsoOnSite || []) : facts.people).sort((a, b) => a.toLowerCase() < b.toLowerCase() ? -1 : 1);
  const supporters = facts.supporters, sponsors = supporters ? supporters.names.filter(n => !hidden.includes(n.name.toLowerCase()) && !hidden.includes(String(n.login).toLowerCase())).map(n => n.name) : [];
  const andMore = n => say(words.andMore, { count: inWords(n).toLowerCase() });
  const bigNames = (n => n.length < bigPeople.length && n.length ? n.concat([andMore(bigPeople.length - n.length)]) : n)(shown(bigPeople)), firstNamed = names && first && shown([first.login]).length > 0;
  // The day the most people's changes landed together, after the first one.
  const manyDay = days.filter(q => q.day > firstDay + 1 && q.day < (shipDay || 48)).reduce((b, q) => q.people.length > (b ? b.people.length : 2) ? q : b, null);
  const manyLine = manyDay ? say(words.more, { day: manyDay.day, Count: inWords(manyDay.people.length) }) : '';
  const manyNames = manyDay && names ? (n => n.length && n.length < manyDay.people.length ? n.concat([andMore(manyDay.people.length - n.length)]) : n)(shown(manyDay.people)) : [];

  // The names at the top: from the first one on, everybody whose change landed is named as the window lights. Days close
  // together (two apart, or before the row has been read) share a row, laid out whole before anybody is in it, so no name ever
  // moves: it comes up with its window, and brightens again with each later one. (The first day, the day of many and the big one have places of their own.)
  const STEP = 21, BEAT = STEP / fps;                                  // a day, in frames and in seconds: the tune's beat
  const own = [firstDay, manyDay ? manyDay.day : 0, bigDay], runs = [];
  if (names) for (const q of days) {
    const who = q.day > firstDay && !own.includes(q.day) ? shown(q.people) : []; if (!who.length) continue;
    const last = runs[runs.length - 1], unread = last ? 0.9 + last.who.reduce((n, p) => n + p.name.length, 0) / 19 : 0, run = last && (q.day - last.to <= 2 || (q.day - last.from) * BEAT < unread) && !own.some(d => d > last.to && d < q.day) ? last : (runs.push({ from: q.day, to: q.day, who: [] }), runs[runs.length - 1]); run.to = q.day;
    for (const name of who) { const seen = run.who.find(p => p.name === name); if (seen) seen.days.push(q.day); else run.who.push({ name, days: [q.day] }); }
  }
  const arriving = d => runs.reduce((n, r) => n + r.who.filter(p => p.days[0] === d).length, 0);

  // The crank, as in the first cut (Noah: "I prefer the old pace, it sounded better"). A day is 21 frames, always: it slows into
  // two days, waits on them and picks up again, and nothing else ever bends it. The words fit the tune, never the tune the words.
  // The opening (Noah: "The opening pause takes a little too long", and his line at 0:04): the first note as the picture is up, the
  // line on its chord at 4.0, and the tune six beats after that.
  const T = { fade: 0.6, first: 0.6, title: 4.0, tune: 4.0 + 6 * BEAT }, gap = new Array(N + 1).fill(STEP);
  const wait = (d, before, hold, after) => { if (d < 4 || d > N - 4) return; before.forEach((f, i) => gap[d - before.length + i] = f); gap[d] = hold; after.forEach((f, i) => gap[d + 1 + i] = f); };
  wait(firstDay, [24, 27, 32], 108, [40, 30, 25]);
  wait(bigDay, [26, 32], 60 + 24 * Math.max(3, bigPeople.length), [34, 27]);
  const at = [0, T.tune]; for (let d = 1; d < N; d++) at.push(at[d] + F(gap[d]));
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
  const S = { hundred: at[N] };
  // "100 days." waits until the new names of the last stretch have been read.
  const met = {}; let readBy = 0; own.filter(Boolean).forEach(d => day(d).people.forEach(p => met[p] = true));
  runs.forEach(r => r.who.forEach(p => { if (r.from > bigDay && !met[p.name]) readBy = Math.max(readBy, at[p.days[0]] + 0.1) + p.name.length / 19; met[p.name] = true; }));
  S.back = Math.max(S.hundred + 2.2, readBy + 1.0); S.landed = S.back + 3.0; S.free = S.back + 2.2;     // the words wait for the sill to pass their place
  S.stats = S.free + (treatment === 'apps' || treatment === 'keys' ? 5.6 : stats.length > 2 ? 11 * BEAT : 5.0);     // what Sill is and the three statements leave together, so both are read before the numbers
  const STAT = treatment === 'windows' ? 2.0 : 2.2, tap = i => S.stats + i * STAT, leaves = i => tap(i + 1); S.statsEnd = tap(stats.length);
  // Along the sill: to the thanks, where each half of the sentence comes with its own people; to the name; to New Year's Eve.
  // From the thanks on everything is counted in the tune's own beats, a day each.
  const listed = [names && credited.length > 0, names && sponsors.length > 0], count = n => n * BEAT;
  S.track = stats.length ? S.statsEnd + 0.6 : S.stats + 0.3; S.lock = S.track + 2.0; S.thanks = S.track + 1.35;
  S.list = S.thanks + count(3); S.sponsors = S.thanks + count(listed[0] ? 16 : 10); S.leave = S.sponsors + count(listed[1] ? 15 : supporters ? 11 : 1);
  S.close = S.leave + count(3); S.go = S.close + count(9); S.pop = S.go + count(5); S.tease = S.pop + count(15);
  // Nothing before S.tease knows which ending this is, so the two share every piece of the picture up to it.
  const year = new Date(facts.days[N - 1].date + 'T12:00:00Z').getUTCFullYear() + 1, ending = options.ending === 'plain' || year !== 2027 ? 'plain' : 'blue';
  S.fade = S.tease + count(ending === 'plain' ? 9 : 16); S.end = S.fade + 1.2;

  // MARK: The camera in front of the wall
  const X = d => 140 + ((d - 1) % 20) * 83 + 31, Y = d => 216 + Math.floor((d - 1) / 20) * 126 + 44;
  const HOME = { x: 960, y: 490, k: 1 };                             // the wall sits a little low: the top of the frame is for words
  const on = (d, sx, sy, k) => ({ x: X(d) - (sx - 960) / k, y: Y(d) - (sy - 540) / k, k });
  const moves = [];
  const move = (a, b, from, to, d) => moves.push({ a, b, from, to, px: X(d), py: Y(d) });
  const near = on(1, 1240, 500, 5.0), nearer = on(1, 1240, 500, 5.2);
  move(-3, T.title - 1.2, near, nearer, 1);
  move(T.title - 1.2, T.title + 1.7, nearer, HOME, 1);
  if (firstDay > 6) { const n = on(firstDay, 1310, 480, 4.3); move(at[firstDay] - 2.25, at[firstDay] + 0.05, HOME, n, firstDay); move(at[firstDay + 1] + 0.45, at[firstDay + 1] + 2.75, n, HOME, firstDay); }
  // Through the long middle, a slow step toward the row being lit, and back.
  if (firstDay && bugDay > firstDay + 16 && bigDay > bugDay + 14) { const n = { x: 960, y: 479, k: 1.05 }; move(at[firstDay + 9], at[bugDay - 6], HOME, n, 50); move(at[bugDay], at[bugDay + 13], n, HOME, 50); }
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
  const PAD = { x: 393.5, y: 69 }, SILL = 847, ALONG = treatment === 'keys' && stats.length ? 3000 : 2000;
  // Where the camera stops along the sill: how high the sill is in the frame there, and from where to where it shines.
  const stop = (x, sill, l, r) => ({ x: 960 + x, y: 540 + SILL - sill, z: 1, l: x + l, r: x + r });
  const STOPS = [stop(0, SILL, 180, 1740), stop(ALONG, 948, 300, 1620), stop(ALONG + 1900, 666, 700, 1220), stop(ALONG + 3800, 900, 60, 1860)], [REST, THANKS, LOCK, EVE] = STOPS;
  const DESK = { x: 73, y: 147.7, w: 987, bar: 18.6, h: 573.75 };                             // the Mac's window, in the iPad's points
  const CONTENT = { x: PAD.x + DESK.x, y: PAD.y + DESK.y + DESK.bar, w: DESK.w, h: DESK.w * 9 / 16 };
  const shots = [
    { a: S.back, b: S.landed, from: { x: CONTENT.x + CONTENT.w / 2, y: CONTENT.y + CONTENT.h / 2, z: 1920 / CONTENT.w }, to: REST },
    { a: S.track, b: S.lock, from: REST, to: THANKS }, { a: S.leave, b: S.leave + 1.9, from: THANKS, to: LOCK }, { a: S.go, b: S.go + 1.9, from: LOCK, to: EVE },
  ];
  // The iPhone of the `keys` treatment, further along the sill.
  const CALL = { x: 2460 - 393 * 0.42, y: SILL - (852 + 13) * 0.84, k: 0.84 };
  if (treatment === 'apps' && stats.length) {
    const list = { x: PAD.x + 468, y: PAD.y + 352, z: 1.98 };
    shots.splice(1, 1, { a: S.stats - 1.15, b: S.stats + 0.05, from: REST, to: list }, { a: S.statsEnd - 0.1, b: S.lock, from: list, to: THANKS });
  }
  if (treatment === 'keys' && stats.length) {
    const near = { x: 2460 - (1360 - 960) / 2.62, y: CALL.y + 294 * CALL.k, z: 2.62 };
    shots.splice(1, 1, { a: S.stats - 1.5, b: S.stats + 0.2, from: REST, to: near }, { a: S.statsEnd - 0.1, b: S.lock, from: near, to: THANKS });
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
  const relPulse = t => { const dt = t - at[bugDay]; return !bugDay || dt <= 0 ? 0 : 0.9 * Math.exp(-dt / 0.7) * (1 - Math.exp(-dt / 0.05)); };
  // Every day takes its turn, built or not: a faint white light comes up in its window as the day arrives, and goes. Then the
  // window is as bright as that day's work, or dark. (`frame` and `light` are the two other ways it was tried.)
  const LEVEL = [0.25, 0.20, 0.30][WAY], BEFORE = 0.13, LINGER = [0.22, 0.26, 0.20][WAY];
  function passing(t, d) {
    const a = d > 1 ? at[d] : t < at[1] - 1 ? T.first : at[1], dt = t - a, long = F(gap[d] || STEP);
    if (dt < -BEFORE || dt > 2.6) return [0, 0];
    if (WAY === 2) { const u = dt / Math.min(long, 0.6); return [LEVEL * ease(over(u, -0.45, 0.10)) * Math.exp(-Math.max(0, u - 0.75) / 0.35), 1.15 * u - 0.05]; }
    return [LEVEL * (dt < 0 ? ease(1 + dt / BEFORE) : Math.exp(-Math.pow(dt / (LINGER * 1.35), 1.25))), 0.5];
  }
  const blank = () => new Array(N * 8).fill(0);
  function wallLights(t) {
    const out = blank();
    for (let d = 1; d <= N; d++) {
      const q = day(d), i = (d - 1) * 8, begun = d === 1 || t >= at[d] - BEFORE;
      out[i + 6] = begun ? (d === 1 ? 0 : 1 - ease(over(t, at[d] - BEFORE, at[d] + 0.1))) : 1;       // its frame is fainter while its day is still ahead
      if (!q.happened) { out[i + 3] = settle(over(t, at[d], at[d] + 0.30)); continue; }
      const a = d > 1 ? strike(t - at[d]) : t < at[1] ? strike(t - T.first) : 1 + 0.60 * Math.exp(-(t - at[1]) / 0.20);
      out[i] = brightness(q.commits) * a; out[i + 1] = q.people.length ? 1 : 0;
      out[i + 2] = q.releases.length ? strike(t - at[d]) + (d <= bugDay ? relPulse(t) : 0) : 0;
      out[i + 4] = q.people.includes(CAT) ? 3 : q.people.length ? 2 : 1;
      [out[i + 5], out[i + 7]] = passing(t, d);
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
    title: { size: 72, weight: 'bold', tracking: -1.8 }, second: { size: 50, weight: 'medium', tracking: -0.5 }, big: { size: 92, weight: 'bold', tracking: -2.3 }, mid: { size: 64, weight: 'semibold', tracking: -1.0 },
    under: { size: 64, weight: 'bold', tracking: -1.5 }, small: { size: 40, weight: 'medium', tracking: -0.3 }, note: { size: 34, weight: 'medium', tracking: -0.2 }, who: { size: 40, weight: 'semibold', tracking: -0.4 },
    count: { size: 76, weight: 'bold', tracking: -1.5 }, label: { size: 44, weight: 'medium', tracking: -0.3 }, W: { size: 148, weight: 'semibold', tracking: -3.0 },
    T4: { size: 56, weight: 'medium', tracking: -0.8 }, T5: { size: 26, weight: 'regular', tracking: 0 }, T6: { size: 24, weight: 'regular', tracking: 0.1 }, numbers: { size: 46, weight: 'medium', tracking: -0.4 },
  };
  const WHITE = 0xF5F5F7, GREY = 0xA1A1A6, DIM = 0x6E6E73, SOFT = 0x8E8E93, ACCENT = 0x9BB7FF, LAMP = 0xFFC48A;
  const width = (s, f) => options.measure(s, f), lines = [];         // every line of type: also the captions file and the chapters
  // `on`: 'frame', or the stop along the sill a line belongs to and moves with. `kind`: what the reading check makes of it.
  // `cue`: the note or the picture it comes with. It starts a tenth before that and is up two tenths after, so it is seen with its
  // cue; begun on the cue and half a second long, as it was, every line looked late (Noah). One with an `in` of its own starts on its cue.
  const LEAD = 0.10, IN = 0.30, GAP = 0.33 + LEAD;                     // GAP: how long before the next line's cue a line starts to leave
  const line = (text, font, x, y, cue, b, more) => { const l = Object.assign({ text, font, x, y, cue, b, color: WHITE, align: -1, on: 'frame', rise: 9, out: 0.35 }, more); if (l.in === undefined) { l.in = IN; l.a = cue - LEAD; } else l.a = cue; lines.push(l); return l; };
  const mid = { align: 0 };
  // The least a name may be: 30 points of the frame are 11 on an iPhone held sideways (393 points high shows 1,080), the smallest
  // type Apple's guidelines allow there. What does not fit at that is written down here, and `words` stops the film for it.
  const LEAST = 30, crowded = [];
  // The top of the frame, over the whole wall: the names' row, and under it a sentence, on one line or two.
  const ROW = 66, ONE = 174, UPPER = 152, LOWER = 215;
  const sentence = (a, b, text, second, color, veiled) => {
    line(text, FONT.title, 960, second ? UPPER : ONE, a, b, { align: 0, color: color || WHITE, veiled }); if (second) line(second, FONT.second, 960, LOWER, a + 0.30, b, { align: 0, color: GREY, veiled });
  };
  {
    // The film comes up out of black, as the first cut did, and the first thing in it has its words.
    const date = day(1).label.replace(/\d+$/, n => place(+n)), there = { in: 0, rise: 0 };
    line(say(words.firstDate, { date }), { size: 80, weight: 'bold', tracking: -2.0 }, 128, 500, 0, T.title - 1.0, there); line(words.firstLine, FONT.mid, 128, 590, 0, T.title - 1.0, Object.assign({ color: GREY }, there));
  }
  sentence(T.title, at[publicDay || 5] - GAP, words.title);
  // Each sentence comes with its day and stays as long as the next one lets it: the tune does not wait.
  const openLine = say(facts.publicRelease ? words.openSourceRelease : words.openSource);
  const quietAt = quiet ? Math.max(at[quiet[0] + 1] + 0.1, publicDay ? at[publicDay] + 0.55 + openLine.length / 19 : 0) : 0, videoAt = videoDay ? at[videoDay] : 0;
  if (publicDay) sentence(at[publicDay], quiet ? quietAt - GAP : at[publicDay] + 3.1, openLine);
  if (quiet && facts.releases.some(r => r.day < quiet[0])) sentence(quietAt, (videoDay ? videoAt : at[quiet[1] + 1] + 0.5) - GAP, words.quiet);
  // It is still up while the camera goes in to the first community change, over a wall darkened for it (`veil`).
  const videoEnd = videoDay ? Math.min(videoAt + 3.85, firstDay > videoDay ? at[firstDay] + 1.2 : 1e9) : 0;
  if (videoDay) sentence(videoAt, videoEnd, say(words.video[0]), words.video[1], null, true);
  const manyAt = manyDay ? at[manyDay.day] : 1e9, manyEnd = manyDay ? Math.min(manyAt + Math.max(2.4, 0.9 + (manyLine + manyNames.join('')).length / 19), (shipDay ? at[shipDay] : 1e9) - GAP) : 0;
  const firstEnd = first ? Math.min(at[firstDay + 1] + 1.35, manyAt - 0.22 - LEAD) : 0;      // the camera is on its way back, still close
  if (first) {
    const a = at[firstDay], b = firstEnd;
    line(say(words.firstOther, first), FONT.big, 128, 400, a, b);
    words.firstOtherLines.forEach((s, i) => line(s, FONT.mid, 128, 500 + 74 * i, a + 0.30, b));
    line(say(firstNamed ? words.firstOtherCredit : words.firstOtherCreditNoName, first), FONT.small, 128, 660, a + 0.65, b, { color: ACCENT });
  }
  // Names side by side, in as many rows as they need: [{ name, x (its left edge), row }]. With `exactly`, in that many: each row
  // takes its share of what is still to place, so what one row leaves over never makes a row more.
  function rows(list, font, gap, most, extra, exactly) {
    const w = list.map(s => width(s, font) + (extra || 0)), total = w.reduce((p, q) => p + q + gap, 0), out = []; let want = total / (exactly || Math.ceil(total / most)), row = 0, x = 0, left = total;
    list.forEach((s, i) => { if (x > 0 && x + w[i] / 2 > want && row + 1 < (exactly || 1e9)) { row++; left -= x; x = 0; if (exactly) want = left / (exactly - row); } out.push({ name: s, x, row, w: w[i] }); x += w[i] + gap; });
    for (let r = 0; r <= row; r++) { const all = out.filter(q => q.row === r), last = all[all.length - 1], long = last.x + last.w; all.forEach(q => { q.x += 960 - long / 2 + (extra || 0); }); }
    out.rows = row + 1; return out;
  }
  if (manyDay) {
    const a = manyAt, b = manyEnd, who = manyNames;
    line(manyLine, FONT.title, 960, who.length ? UPPER : ONE, a, b, { align: 0, veiled: true });      // the camera is still on its way back
    if (who.length) rows(who, FONT.who, 44, 1640).forEach((q, i) => line(q.name, FONT.who, q.x, LOWER + 52 * q.row, a + 0.075 * i, b, { color: ACCENT, kind: 'name', veiled: true }));
  }
  let lower = 0;                                                      // how far "100 days." goes down under three rows of names
  // The names, as their windows light. `lit`: every later moment one of theirs lands.
  runs.forEach((r, i) => {
    // One row, no wider than the wall; only a very long one gets a second.
    let font = FONT.who, list = rows(r.who.map(p => p.name), font, font.size, 1e6); for (let z = 39; z >= 34 && list.reduce((n, q) => n + q.w + font.size, -font.size) > 1650; z--) { font = { size: z, weight: 'semibold', tracking: -0.01 * z }; list = rows(r.who.map(p => p.name), font, z, 1e6); }
    // Then two, as large as they fit; a third only when two are too long at the least size, and "100 days." makes room for it.
    const widest = () => Math.max(...[0, 1, 2].map(k => list.reduce((n, q) => q.row === k ? n + q.w + font.size : n, -font.size)));
    for (const [z, n] of [[34, 2], [33, 2], [32, 2], [31, 2], [LEAST, 2], [LEAST, 3]]) { if (widest() <= 1700) break; font = { size: z, weight: 'semibold', tracking: -0.01 * z }; list = rows(r.who.map(p => p.name), font, z, 0, 0, n); }
    if (widest() > 1700) crowded.push('the names of days ' + r.from + ' to ' + r.to + ', in three rows at the top');
    const height = j => list.rows > 2 ? 44 + 38 * list[j].row : list.rows > 1 ? 50 + 42 * list[j].row : ROW; if (list.rows > 2 && i === runs.length - 1) lower = 24;
    const next = runs[i + 1] ? at[runs[i + 1].from] - 0.4 : 1e9, chars = r.who.reduce((n, p) => n + p.name.length, 0);
    const stays = bigDay > r.to ? at[bigDay] - 1.6 : S.back - 0.5, b = Math.min(Math.max(at[r.to] + 1.7, at[r.from] + 1.2 + chars / 17), next, stays);
    r.who.forEach((p, j) => line(p.name, font, list[j].x, height(j), at[p.days[0]] + 0.05 * r.who.filter(q => q.days[0] === p.days[0]).indexOf(p), b, { color: ACCENT, kind: 'name', top: true, lit: p.days.map(d => at[d]), in: 0.22 }));
  });
  const shipEnd = Math.min(at[shipDay] + 4.6, (bugDay > shipDay ? at[bugDay] : 1e9) - GAP);
  if (shipDay) sentence(at[shipDay], shipEnd, say(words.shipped, { release: shipped.version, count: shipped.outside.length }));
  if (bugDay) sentence(at[bugDay], at[bugDay] + 4.3, say(words.bugs[0], { day: bugDay, nth: place(bugs.nth) }), say(words.bugs[1], { over: thousands(bugs.over) }));
  const bigNameAt = i => at[bigDay] + 0.80 + 0.36 * i;
  if (bigDay) {
    const a = at[bigDay], b = at[bigDay + 3] + 0.3;
    line(say(words.bigDay, { day: bigDay }), FONT.big, 128, 330, a, b);
    line(say(words.bigRelease, { release: lastBig.name }), FONT.big, 128, 436, a + 0.25, b, { color: ACCENT });
    if (bigNames.length && names) {
      line(words.bigMerged, FONT.small, 128, 530, a + 0.60, b, { color: GREY });
      bigNames.forEach((p, i) => line(p, FONT.small, 128, 584 + 50 * i, bigNameAt(i), b, { color: ACCENT, kind: 'name' }));
    } else if (bigPeople.length) line(say(words.bigMergedNoNames, { count: bigPeople.length }), FONT.small, 128, 530, a + 0.60, b, { color: GREY });
  }
  line(words.hundred, FONT.title, 960, ONE + lower, S.hundred, S.back - 0.2, mid);
  {
    const space = 34, w = words.free.map(s => width(s, FONT.under)), all = w.reduce((p, q) => p + q, 0) + space * (w.length - 1), b = S.stats - 0.25;
    let x = 960 - all / 2; words.free.forEach((s, i) => { line(s, FONT.under, x, 944, S.free + 0.45 * i, b, { out: 0.25 }); x += w[i] + space; });
    // What Sill is leaves with them (Noah), at the same moment and in the same move, and the numbers have the place to themselves.
    line(words.whatItIs, FONT.small, 960, 1006, S.back + 1.75, b, { align: 0, color: GREY, out: 0.25, kind: 'standing' });
  }
  stats.forEach((s, i) => {
    const a = tap(i), b = leaves(i) - 0.18, quick = { in: 0.20, out: 0.18 };
    if (treatment === 'windows') line(s.caption, FONT.under, 960, 948, a, b, Object.assign({ align: 0 }, quick));
    if (treatment === 'keys') {                                       // the number large, the rest of its sentence under it
      line(s.value, { size: 148, weight: 'bold', tracking: -4 }, 128, 520, a, b, quick);
      const rest = s.caption.replace(s.value, '').trim().split(', '); rest.forEach((r, j) => line(j < rest.length - 1 ? r + ',' : r, FONT.mid, 128, 604 + 74 * j, a + 0.08, b, quick));
    }
  });
  // The thanks: the first half of the sentence with the people it counts, then the other half with its own. Everybody has a
  // window, blue for a change, warm for a tip.
  {
    const on = { on: 'thanks', align: 0 }, end = S.leave + 0.1, v = { merged: thousands(facts.merged), outside: facts.outside, people: facts.people.length, supporters: supporters ? thousands(supporters.total) : 0 };
    line(words.thanks, { size: 88, weight: 'bold', tracking: -2.2 }, 960, 164, S.thanks, end, on);
    (supporters ? words.thanksNumbers : words.thanksNumbersAlone).forEach((s, i) => line(say(s, v), FONT.numbers, 960, 248 + 62 * i, i ? S.sponsors + 0.1 : S.thanks + 0.3, end, on));
    const card = (list, more, a, b, look) => {
      // As large as the space takes, 1,700 points wide, in the middle of what is left over the sill.
      let size = 56, font, all, pitch; const everyone = more ? list.concat([more]) : list;
      // A row takes a name that half fits, so one can come out wider than asked: none may come nearer than 78 points to the frame's edge.
      const widest = () => { const r = []; all.forEach(q => r[q.row] = (r[q.row] || 0) + q.w + size * 0.95); return Math.max(...r) - size * 0.95; };
      const fits = () => all.rows * pitch <= 520 && widest() <= 1920 - 2 * 78;
      do { size -= 2; font = { size, weight: 'medium', tracking: -size * 0.008 }; all = rows(everyone, font, size * 0.95, 1700, size * 0.86); pitch = Math.min(size * 2.0, 88); } while (!fits() && size > LEAST);
      if (!fits()) crowded.push(list.length + (look === 'blue' ? ' contributors' : ' sponsors') + ' in the thanks');
      const top = (look === 'warm' ? 634 : 596) - (all.rows - 1) * pitch / 2 + size * 0.35, step = Math.min(0.055, 1.6 / all.length);
      all.forEach((q, i) => line(q.name, font, q.x, top + q.row * pitch, a + step * i, b, { on: 'thanks', color: q.name === more ? SOFT : WHITE, kind: 'credit', look: q.name === more ? null : look, in: 0.3, out: 0.45, rise: 5 }));
    };
    if (listed[0]) card(credited, facts.people.length > credited.length ? andMore(facts.people.length - credited.length) : null, S.list, S.sponsors - 0.15, 'blue');
    if (listed[1]) card(sponsors, supporters.total > sponsors.length ? say(words.andMore, { count: thousands(supporters.total - sponsors.length) }) : null, S.sponsors + 0.45, end, 'warm');
  }
  // The close, in the last film's places (its lockup's sill at y 666).
  const LOCKED = { on: 'lock', align: 0 }, closeEnd = S.go + 0.15;
  line(words.closeLine, FONT.T4, 960, 768, S.close, closeEnd, LOCKED);
  const row = (() => {
    const w1 = width(words.appStore, FONT.T5), w2 = width(words.download, FONT.T5), b = M.badgeWidth(44), h = M.gitHubWidth(30), w = M.brewWidth(36);
    let x = 960 - (b + 18 + w1 + 64 + h + 12 + w + 18 + w2) / 2; const r = { badge: x }; r.appStore = x + b + 18; r.gitHub = r.appStore + w1 + 64; r.brew = r.gitHub + h + 12; r.download = r.brew + w + 18; return r;
  })();
  const small5 = { color: SOFT, kind: 'card' };
  line(words.appStore, FONT.T5, row.appStore, 853, S.close + 0.3, closeEnd, Object.assign({ on: 'lock' }, small5));
  line(words.download, FONT.T5, row.download, 853, S.close + 0.5, closeEnd, Object.assign({ on: 'lock' }, small5));
  line(words.contribute, FONT.T5, 960, 896, S.close + 0.7, closeEnd, Object.assign({}, LOCKED, small5));
  words.legal.forEach((s, i) => line(s, FONT.T6, 960, 984 + 30 * i, S.close + 0.9, closeEnd, Object.assign({}, LOCKED, { color: DIM, kind: 'card', legal: true })));
  // New Year's Eve, then next year.
  const EVEN = { on: 'eve', align: 0 };
  line(words.newYear[0], { size: 88, weight: 'bold', tracking: -2.2 }, 960, 392, S.pop + 0.55, S.tease - 0.1, Object.assign({ over: true }, EVEN));
  line(words.newYear[1], { size: 60, weight: 'semibold', tracking: -1.0 }, 960, 482, S.pop + 0.85, S.tease - 0.1, Object.assign({ over: true }, EVEN));
  const lastLine = ending === 'plain' ? say(words.tease, { year }) : words.soon; line(lastLine, FONT.title, 960, 742, S.tease + 0.75, S.fade, EVEN);
  // The blue ending. The year lands and turns amber; then three strokes of it, one after another a beat and a half apart, turn
  // blue: the right side of the 0, a slash through the second 2, the stem of the 7. (`cell` is a window of the year: { col, row }.)
  // After the third the others step back a little, and it stays for four beats.
  const strokes = ending === 'plain' ? null : [c => c.col === 6, c => c.col === [10, 10, 9, 8, 8][c.row], c => c.col === 14].map((has, i) => ({ t: S.tease + count(7 + 1.5 * i), has }));
  const party = options.party ? options.party({ pop: S.pop, tease: S.tease, fade: S.fade, sill: 900, strokes, cells: (c => { const from = Math.min(...c.map(q => q.col)); return c.map(q => ({ col: q.col - from, row: q.row })); })(spell(String(year))) }) : null;

  // How much of the whole wall is in view, for what belongs to it: gone while the camera is close, and before it leaves.
  const whole = t => clamp(1 - (camera(t).k - 1.06) / 0.30) * (1 - ease(over(t, S.back - 0.50, S.back - 0.05)));
  const LOOK = { blue: ['blue', 'deep', 'blue', 'blue', 'deep'], warm: ['warm', 'amber', 'warm', 'amber', 'amber'] };
  function type(g, t, where, dx, dy) {
    lines.forEach((l, n) => {
      if (l.on !== where || t < l.a || t > l.b + l.out) return;
      const a = ease(over(t, l.a, l.a + l.in)) * (1 - ease(over(t, l.b, l.b + l.out))) * (l.top ? whole(t) : 1), x = l.x + dx, y = l.y + dy + l.rise * (1 - settle(over(t, l.a, l.a + l.in + 0.1)));
      if (l.look && party) {                                           // a small window beside the name, lit as it comes
        const z = l.font.size, look = LOOK[l.look][(n * 7 + l.text.length) % 5], spot = { look, x: x - z * 0.55, y: y - z * 0.36, w: z * 0.60, squeeze: 1, turn: 0, a }, dt = t - l.a;
        party.setDown(g, spot); if (dt < 0.8) party.setDown(g, Object.assign({}, spot, { look: 'white', a: a * 0.6 * Math.exp(-dt / 0.18) }), { add: true });
      }
      if (l.lit) {                                                     // bright as the window lights, then the windows' blue
        const flare = l.lit.reduce((m, at) => t >= at ? Math.max(m, Math.exp(-(t - at) / 0.42)) : m, 0);
        g.text(l.text, l.font, x, y, l.color, a * 0.86, l.align); if (flare > 0.02) g.text(l.text, l.font, x, y, WHITE, a * flare, l.align); return;
      }
      if (l.over) g.shadow(0, 0, 26, 0x000000, 0.95 * a, () => { g.text(l.text, l.font, x, y, l.color, a, l.align); g.text(l.text, l.font, x, y, l.color, a, l.align); });
      g.text(l.text, l.font, x, y, l.color, a, l.align);
    });
  }
  // "Day 58 … 4,953 stars … November 18". The day and its date show while the whole wall is in view; the stars stay on.
  const starsAt = t => {
    const list = facts.starsByDay; if (!list) return 0;
    const d = Math.min(playing(t), list.length); if (d < 1) return 0;
    const from = d > 1 ? list[d - 2] : 0, span = d < N ? at[d + 1] - at[d] : 0.4;
    return Math.round(mix(from, list[d - 1], settle(over(t, at[d], at[d] + Math.min(1.5, span * 0.95)))));
  };
  const starDay = facts.starsByDay ? facts.starsByDay.findIndex(v => v > 0) + 1 : 0;
  // [text, font, x, align, colour, how much]: the day and its date with the whole wall, the stars always; all gone before the camera leaves.
  function counted(t) {
    const out = [], gone = 1 - ease(over(t, S.back - 0.50, S.back - 0.05)), a = clamp(1 - (camera(t).k - 1.03) / 0.35) * ease(over(t, T.tune - 1.0, T.tune - 0.2)) * gone, d = Math.max(1, playing(t));
    if (a > 0) out.push(['Day', FONT.label, 140, -1, GREY, a], [String(d), FONT.count, 236, -1, WHITE, a], [day(d).label, FONT.small, 1780, 1, GREY, a]);
    if (starDay && t > at[starDay]) {
      const b = ease(over(t, at[starDay], at[starDay] + 0.4)) * gone, n = thousands(starsAt(t)), w = width(n, FONT.count), x = 960 - (w + 16 + width(words.starsCount, FONT.label)) / 2;
      out.push([n, FONT.count, x, -1, WHITE, b], [words.starsCount, FONT.label, x + w + 16, -1, GREY, b]);
    }
    return out;
  }
  const counter = (g, t) => counted(t).forEach(c => g.text(c[0], c[1], c[2], 1010, c[4], c[5], c[3]));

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

  // The words on screen, and the sounds that carry meaning, for the captions file: [from, to, text, the same in fewer words], one
  // at a time. The publishing kit says the fewer words where the tune leaves no time to read the whole; the .vtt has the whole.
  function captions() {
    const c = words.captions, list = [], cue = (a, b, ...text) => list.push([a, b, text.filter(Boolean).join(' ')]), brief = (key, w) => { list[list.length - 1].brief = say(c.brief[key], w || {}); }, v = { merged: thousands(facts.merged), outside: facts.outside, people: facts.people.length, supporters: supporters ? thousands(supporters.total) : 0 };
    // Everything a line says, from the line itself, so the two can never differ: the lines that come up together, as one.
    const said = test => { const all = lines.filter(test), who = all.filter(l => l.kind === 'name').map(l => l.text).join(', '); return all.filter(l => l.kind !== 'name').map(l => l.text).concat(who ? [who + '.'] : []).join(' '); }, up = (a, b, test, ...more) => cue(a, b, said(test), ...more);
    const near = (l, a, d) => l.on === 'frame' && !l.top && l.cue >= a - 0.01 && l.cue < a + d;
    cue(0, T.title - 1.0, said(l => near(l, 0, 0.1)), c.note); up(T.title, at[publicDay || 5] - 0.33, l => near(l, T.title, 1), c.tune); brief('tune', { title: words.title });
    if (publicDay) up(at[publicDay], quietAt ? quietAt - 0.05 : at[publicDay] + 3.1, l => near(l, at[publicDay], 0.5));
    if (quietAt) up(quietAt, videoDay ? videoAt - 0.05 : quietAt + 2.5, l => near(l, quietAt, 0.1), c.quiet);
    if (videoDay) { up(videoAt, videoEnd, l => near(l, videoAt, 0.5)); brief('video', { release: facts.filmRelease }); }
    if (first) { up(at[firstDay], firstEnd, l => near(l, at[firstDay], 0.8), c.second); brief('first', first); }
    if (manyDay) { up(manyAt, manyEnd, l => near(l, manyAt, 1.2)); list[list.length - 1].brief = lines.filter(l => near(l, manyAt, 1.2) && l.kind !== 'name').map(l => l.text).join(' '); }
    runs.forEach(r => { const mine = lines.filter(l => l.top && r.who.some(p => l.lit[0] === at[p.days[0]] && l.text === p.name)); if (mine.length) { cue(Math.min(...mine.map(l => l.a)), mine[0].b, mine.map(l => l.text).join(', ') + '.'); brief('names', { count: mine.length }); list[list.length - 1].names = true; } });
    if (shipDay) up(at[shipDay], shipEnd, l => near(l, at[shipDay], 0.5));
    if (bugDay) up(at[bugDay], at[bugDay] + 4.3, l => near(l, at[bugDay], 0.5));
    if (bigDay) cue(at[bigDay], at[bigDay + 3] + 0.3, say(words.bigDay, { day: bigDay }), say(words.bigRelease, { release: lastBig.name }), !bigPeople.length ? '' : names && bigNames.length ? words.bigMerged + ' ' + bigNames.join(', ') + '.' : say(words.bigMergedNoNames, { count: bigPeople.length }));
    cue(S.hundred, S.back - 0.2, words.hundred); cue(S.back + 0.3, S.free - 0.05, c.far); brief('far'); cue(S.free, S.stats - 0.25, words.free.join(' '), words.whatItIs); list[list.length - 1].brief = words.free.join(' ');
    stats.forEach((s, i) => cue(tap(i), leaves(i) - 0.05, s.caption));
    const [half, other] = supporters ? words.thanksNumbers : words.thanksNumbersAlone;
    cue(S.thanks, S.list + 1.4, words.thanks, say(half, v), c.chord); brief('thanks', v); if (listed[0]) { cue(S.list + 1.4, S.sponsors - 0.05, credited.join(', ') + '.'); brief('listed', { count: credited.length }); }
    if (other) { cue(S.sponsors + 0.1, S.sponsors + (listed[1] ? 2.4 : 3.6), say(other, v)); brief('supporters', v); } if (listed[1]) { cue(S.sponsors + 2.4, S.leave, sponsors.join(', ') + (supporters.total > sponsors.length ? ', ' + say(words.andMore, { count: thousands(supporters.total - sponsors.length) }) : '') + '.'); brief(supporters.total > sponsors.length ? 'listedAndMore' : 'listed', { count: sponsors.length, more: thousands(supporters.total - sponsors.length) }); }
    cue(S.close, S.go, words.closeLine, words.appStore, words.download + '.', words.contribute); list[list.length - 1].brief = words.closeLine + ' ' + words.contribute; cue(S.pop, S.pop + 0.5, c.pop); cue(S.pop + 0.55, S.tease - 0.1, words.newYear.join(' ')); cue(S.tease + 0.7, S.fade + 0.3, lastLine, strokes ? c.lastBlue : c.last);
    // One at a time, each cut short by the next, none too short to see. Names that come up under a sentence go with it.
    list.sort((p, q) => p[0] - q[0]);
    for (const n of list.filter(q => q.names)) { const host = list.find(q => !q.names && q[0] <= n[0] && q[1] > n[0] + 0.4); if (host) { host.who = (host.who || []).concat(n[2].replace(/\.$/, '').split(', ')).filter((w, i, all) => all.indexOf(w) === i); host[1] = Math.max(host[1], n[1]); list.splice(list.indexOf(n), 1); } }
    return list.map((q, i) => [q[0], Math.min(q[1], i + 1 < list.length ? list[i + 1][0] - 0.02 : 1e9), q[2] + (q.who ? '\n' + q.who.join(', ') + '.' : ''), q.brief || (q.who ? q[2] : undefined)]).filter(q => q[1] - q[0] > 0.3);
  }
  // YouTube wants the first at 0:00 and ten seconds or more in each.
  function chapters() {
    const w = words.chapters, all = [[0, w.start], first && [at[firstDay], say(w.first, first)], shipDay && [at[shipDay], say(w.shipped, { day: shipDay, release: shipped.name })], bigDay && [at[bigDay], say(w.big, { day: bigDay, release: lastBig.name })], [S.back + 1, w.ipad], [S.track, w.thanks], [S.go, w.party]].filter(Boolean).map(([t, s]) => [Math.floor(t), s]);
    return all.filter((c, i) => (i + 1 < all.length ? all[i + 1][0] : S.end) - c[0] >= 10 || i === 0);
  }
  // The film's facts as the description names them, and the description's own lines, not filled in yet.
  const plainLines = () => { const v = values(); return words.description.filter(l => (l !== '{numbers}' || v.numbers) && (!/\{(sponsors|supporters)\}/.test(l) || v.sponsors)); };
  function values() {
    const clock = t => Math.floor(t / 60) + ':' + String(t % 60).padStart(2, '0'), numbers = stats.map(s => s.caption).join(' ');
    return { commits: thousands(facts.commits), merged: thousands(facts.merged), outside: facts.outside, people: facts.people.length, releases: facts.releases.length, numbers, names: names ? credited.join(', ') : 'Everyone who sent a change, an issue or an idea.', supporters: supporters ? thousands(supporters.total) : '', sponsors: names && sponsors.length ? sponsors.join(', ') + (supporters.total > sponsors.length ? ', ' + say(words.andMore, { count: thousands(supporters.total - sponsors.length) }) : '') : '', chapters: chapters().map(([t, s]) => clock(t) + ' ' + s).join('\n') };
  }
  const description = () => { const v = values(); return plainLines().map(l => say(l, v)).join('\n') + '\n'; };
  // Can it be read? Somebody who reads everything in the order it comes, at `speed` characters a second (19: subtitles for
  // adults allow 20), and never starts a line before it can be seen: when are they done with each line, and is it still
  // there? Up to the thanks the tune sets the time, not the words, so there they read at `quick`. A name is read once, the
  // first time. A line that stands under others is read in the time those leave. The two lists of the thanks are looked
  // through, not read, so they only have to stay; the close's small print is the films' usual card.
  function reading(speed, quick) {
    const out = [], known = {}, pace = l => l.a < S.track ? quick || speed : speed; let free = 0;
    lines.filter(l => !['card', 'credit', 'standing'].includes(l.kind)).sort((p, q) => p.a - q.a).forEach(l => {
      if (l.kind === 'name' && known[l.text]) return; known[l.text] = true;
      const from = Math.max(free, l.a + 0.35 * l.in); free = from + l.text.length / pace(l);
      out.push({ text: l.text, up: l.a, from, done: free, gone: l.b, spare: l.b - free });
    });
    lines.filter(l => l.kind === 'standing').forEach(l => { const busy = out.filter(q => q.up < l.b && q.gone > l.a).reduce((n, q) => n + q.text.length / pace(l), 0), done = l.a + 0.35 * l.in + busy + l.text.length / pace(l); out.push({ text: l.text, up: l.a, from: l.a, done, gone: l.b, spare: l.b - done }); });
    const lists = [['the contributors', S.list, S.sponsors - 0.05], ['the sponsors', S.sponsors + 0.2, S.leave + 0.1]].map(([head, a, b]) => { const all = lines.filter(l => l.kind === 'credit' && l.a >= a && l.a < b); return all.length ? { head, count: all.length, whole: all[0].b - Math.max(...all.map(l => l.a + l.in)), first: all[0].b - all[0].a } : null; }).filter(Boolean);
    return { lines: out, lists };
  }
  // Every piece of type on the frame at `t`, as [text, left, top, right, bottom]: two may never touch.
  function boxes(t) {
    const v = stage(t), out = [], put = (s, f, x, y, align, veiled) => { const w = width(s, f), x0 = align === 0 ? x - w / 2 : align === 1 ? x - w : x; out.push([s, x0, y - 0.74 * f.size, x0 + w, y + (/[gjpqy,_()Qß]/.test(s) ? 0.21 : 0.01) * f.size, veiled]); }, at0 = { frame: [0, 0], thanks: [THANKS.x - v.x, THANKS.y - v.y], lock: [LOCK.x - v.x, LOCK.y - v.y], eve: [EVE.x - v.x, EVE.y - v.y] };
    for (const l of lines) { const a = ease(over(t, l.a, l.a + l.in)) * (1 - ease(over(t, l.b, l.b + l.out))) * (l.top ? whole(t) : 1); if (t >= l.a && t <= l.b + l.out && a > 0.03) put(l.text, l.font, l.x + at0[l.on][0], l.y + at0[l.on][1], l.align, l.veiled); }
    if (t < S.back) counted(t).forEach(c => { if (c[5] > 0.03) put(c[0], c[1], c[2], 1010, c[3]); });
    return out.filter(b => b[3] > 0 && b[1] < 1920);
  }
  // How high the wall reaches on the frame while the camera is in front of it: words at the top stay clear of it.
  const wallTop = t => (213 - camera(t).y) * camera(t).k + 540;
  // Where the light of window `d` is on the frame at `t`: its middle and its size (for the check that follows it). Once the
  // camera is past the iPad, 'icon' is the lit window in Sill's icon, and 'year' one of the year's windows, once they stand.
  function whereIs(d, t) {
    const v = stage(t);
    if (d === 'year') { const s = party.spots[party.spots.length - 3]; return { x: EVE.x - v.x + s.x, y: EVE.y - v.y + s.y, w: party.PANE.w, h: party.PANE.h }; }      // the middle of the 7's stem
    if (d === 'icon') return { x: LOCK.x - v.x + 962, y: LOCK.y - v.y + 321, w: 120, h: 88 };
    if (t < S.back) { const c = camera(t); return { x: (X(d) - c.x) * c.k + 960, y: (Y(d) - c.y) * c.k + 540, w: 62 * c.k, h: 88 * c.k }; }
    const q = CONTENT.w / 1920, at = [CONTENT.x + (X(d) + 960 - HOME.x) * q, CONTENT.y + (Y(d) + 540 - HOME.y) * q]; return { x: (at[0] - v.x) * v.z + 960, y: (at[1] - v.y) * v.z + 540, w: 62 * q * v.z, h: 88 * q * v.z };
  }
  // Every move of the camera, and a light with dark round it to follow: [what, from, to, window].
  const passages = () => [['back to the whole wall', T.title - 1.8, T.title + 1.9, 1], bigDay && ['in to day ' + bigDay, at[bigDay - 5], at[bigDay] - 0.05, 69], ['out to the iPad', S.back - 0.3, S.landed + 0.2, 4], ['along the sill', S.track - 0.2, S.track + 0.95, 69],
    ['on to the name', S.leave + 1.15, S.leave + 2.0, 'icon'], ['on to the last night', S.go - 0.1, S.go + 0.8, 'icon'], party && ['the year, standing', S.tease + 2.05, S.fade - 0.05, 'year']].filter(Boolean);
  // The film's moments, for the stills.
  const beats = () => [T.first + 0.2, 2.6, at[4] + 0.2, at[publicDay || 5] + 1.6, quiet && at[quiet[1] - 1] + 0.02, videoDay && at[videoDay] + 0.9, first && at[firstDay] + 2.0, manyDay && at[manyDay.day] + 2.4, runs.length && at[runs[0].to] + 0.12, shipDay && at[shipDay] + 1.6, bugDay && at[bugDay] + 1.8, bigDay && at[bigDay] + 2.9, S.hundred + 1.3, S.back + 0.9,
    S.free + 2.6, stats.length && tap(0) + 1.4, stats.length > 1 && tap(1) + 1.5, S.sponsors - 0.6, S.leave - 0.5, S.close + 2.4, S.pop + 1.9, S.tease - 0.6, strokes && strokes[0].t - 0.2, S.fade - 0.5].filter(t => t || t === 0).map(t => Math.round(t * 60) / 60);
  // The thumbnail: the finished wall from a little nearer, and a gift on the sill of every window somebody else lit.
  const GIFTS = [[0xD9382F, 0xA32620], [0x239A5A, 0x176B3E], [0xE2B345, 0xB08428]], card = words.thumbnail, NEARER = { x: 960, y: 498, k: 1.10 };
  function gift(g, x, y, w, [face, side]) {                          // standing at (x, y), `w` wide
    g.save(); g.shift(x, y); g.zoom(w / 40);
    g.save(); g.zoom(1, 0.16); g.halo(0, 0, 30, [[0, 0x000000, 0.85], [0.6, 0x000000, 0.45], [1, 0x000000, 0]]); g.restore();
    g.round(-18, -25, 36, 25, 2).wash(-18, 0, 18, 0, [[0, face], [0.6, face], [1, side]]); g.rect(-18, -25, 36, 3).fill(0x000000, 0.22);
    g.round(-20, -32, 40, 9, 2).wash(-20, 0, 20, 0, [[0, face], [0.7, face], [1, side]]);
    g.rect(-3.2, -32, 6.4, 32).fill(0xF7F4EC); g.rect(-18, -15, 36, 5).fill(0xF7F4EC);
    [-1, 1].forEach(s => { g.moveTo(0, -32); g.curveTo(s * 4, -45, s * 17, -46, s * 15, -37); g.curveTo(s * 14, -32, s * 6, -31, 0, -32); g.close(); g.fill(0xF7F4EC); });
    g.oval(-3.4, -36, 6.8, 5.6).fill(0xDED8C8); g.restore();
  }
  function posterFilm() {
    const v = NEARER, given = days.filter(q => q.people.length && q.happened).map(q => [(X(q.day) + 5 - v.x) * v.k + 960, (Y(q.day) + 47 - v.y) * v.k + 540]).filter(p => p[1] < 620);
    return { fps, focal: 1500, frames: 1, state: () => ({ exposure: 1.12, bloom: 0.22, spread: 0.66, grain: 0.008, glow: [960, 540, 900, 0], fade: 1, vignette: 0.10, lights: wallLights(S.hundred + 1.5), views: [Object.assign({ rect: [0, 0, 1920, 1080], radius: 0, scale: 1, at: [960, 540], ambient: 1.15, spill: 1.15, plaster: 0.3, set: 0 }, v)] }),
      paint(g, layer) {
        if (layer !== 'over') return;
        g.rect(0, 0, 1920, 1080).wash(0, 540, 0, 652, [[0, 0x000000, 0], [0.55, 0x000000, 0.22], [1, 0x000000, 0.97]]); given.forEach((p, i) => gift(g, p[0], p[1], 44, GIFTS[i % 3]));
        card.lines.forEach((s, i) => g.text(s, { size: 156, weight: 'bold', tracking: -4.7 }, 84, 784 + 150 * i, WHITE, 1)); g.text(card.under, { size: 66, weight: 'semibold', tracking: -1.0 }, 90, 1022, 0xFFCC80, 1);
      } };
  }

  return {
    fps, BEAT, duration: S.end, frames: Math.round(S.end * fps), focal: 1500, at, T, S, lines, stats, tap, lit, leaves, camera, stage, playing, firstDay, bigDay, bugDay, shipDay, videoDay, publicDay, quiet, manyDay, runs, starDay, party, whole, credited, sponsors, ending, strokes, crowded, LEAST, bigNameAt, reading, boxes, wallTop, captions, chapters, description, values, plainLines, drawing: { X, Y, days, wallLights, blank, spell, gift, GIFTS, S }, beats, whereIs, passages, posterFilm, treatment,
    state(t) {
      const c = camera(t), st = { exposure: 1, bloom: 0.16, spread: 0.62, grain: 0.012, glow: [960, 540, 900, 0], fade: ease(over(t, 0, T.fade)), vignette: 0.18, views: [], lights: wallLights(t) };
      const wall = { x: c.x, y: c.y, k: c.k, ambient: 1, spill: 1, plaster: 0.30, set: 0, way: WAY };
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
      const high = [[S.track, S.lock, 500], [S.leave, S.leave + 1.9, 340], [S.go, S.go + 1.9, 470]].reduce((y, m) => mix(y, m[2], ease(over(t, m[0], m[1]))), 430);
      st.glow = [960, high, 900, 0.06 * ease(over(t, S.back, S.landed)) * gone];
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
        const veil = lines.filter(l => l.veiled && t > l.a && t < l.b + l.out).reduce((m, l) => Math.max(m, ease(over(t, l.a, l.a + l.in)) * (1 - ease(over(t, l.b, l.b + l.out)))), 0) * clamp((c.k - 1.02) / 0.35);
        if (veil > 0) g.rect(0, 0, 1920, 360).wash(0, 0, 0, 360, [[0, 0x000000, 0.90 * veil], [0.62, 0x000000, 0.86 * veil], [1, 0x000000, 0]]);
        counter(g, t); type(g, t, 'frame', 0, 0); return;
      }
      const v = stage(t), z = v.z, s = screen(t), u = ui(t), gone = 1 - ease(over(t, S.fade, S.fade + 0.6));
      const inStage = body => { g.save(); g.shift(960 - v.x * z, 540 - v.y * z); g.zoom(z); body(); g.restore(); };
      const pad = t < S.lock;
      const desktop = (h, p) => { D.wallpaper(h, p[0], p[1], p[2], p[3]); D.menuBar(h, p[0], p[1], p[2], 0.62); };
      if (layer === 'under') {
        if (t > S.go && party) { g.save(); g.shift(EVE.x - v.x, EVE.y - v.y); g.group(gone, () => party.under(g, t)); g.restore(); }
        inStage(() => {
          // The sill: the films' thin blue line. It slides along with the camera, from under one thing to under the next.
          const out = glide(over(t, S.fade + 0.15, S.fade + 0.85)), on = ease(over(t, S.back, S.back + 0.4));
          let l = REST.l, r = REST.r; [[S.track, S.lock, THANKS], [S.leave, S.leave + 1.9, LOCK], [S.go, S.go + 1.9, EVE]].forEach(([a, b, to]) => { r = mix(r, to.r, glide(over(t, a, b - 0.25))); l = mix(l, to.l, glide(over(t, a + 0.15, b))); });
          const m = (l + r) / 2; l = mix(l, m, out); r = mix(r, m, out);
          if (r - l > 1) {
            const ends = al => [[0, ACCENT, 0], [0.2, ACCENT, al], [0.8, ACCENT, al], [1, ACCENT, 0]];
            for (let i = 6; i >= 1; i--) g.rect(l, SILL - 3.4 * i, r - l, 6.8 * i).wash(l, 0, r, 0, ends(0.016 * on));
            g.rect(l, SILL - 1, r - l, 2).wash(l, 0, r, 0, ends(0.55 * on));
          }
          if (pad) { g.save(); g.shift(PAD.x + 566, SILL); g.zoom(1, 0.045); g.halo(0, 0, 640, [[0, 0x000000, 0.75], [0.8, 0x000000, 0.4], [1, 0x000000, 0]]); g.restore(); }
          if (pad) { g.save(); g.shift(PAD.x, PAD.y); D.ipad(g, u, (h, p) => {
            desktop(h, p);
            for (let i = 6; i >= 1; i--) h.smooth(DESK.x - 3 * i, DESK.y + 5 - 2 * i, DESK.w + 6 * i, DESK.h + 5 * i, 8 + 3 * i).fill(0x000000, 0.075);
            // The number's window dissolves in over the desktop by itself (its view's opacity); dimming the desktop as well made the
            // picture dip dark half way. Black comes under it only at the very end, for the pixels its rounded edge half covers.
            if (s.show > 0) h.rect(p[0], p[1], p[2], p[3]).fill(0x000000, Math.pow(s.show, 8));
          }); g.restore(); }
          if (pad && treatment === 'keys' && stats.length) { g.save(); g.shift(CALL.x, CALL.y); g.zoom(CALL.k); D.phone(g, u); g.restore(); }
        });
        return;
      }
      if (pad) inStage(() => {
        g.save(); g.shift(PAD.x, PAD.y);
        g.group(1 - s.show, () => D.titleBar(g, DESK.x, DESK.y, DESK.w, DESK.bar, words.window, 8));
        const p = D.IPAD.picture;
        // Where its title bar goes the desktop is drawn once more, whole, for the bar to dissolve over: the view has covered it in part already.
        if (s.show > 0 && s.show < 1) { g.save(); g.smooth(p[0], p[1], p[2], p[3], D.IPAD.radius).clip(); g.rect(p[0], p[1], p[2], 22).clip(); desktop(g, p); g.restore(); }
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
      // What stands further along the sill, each at its own stop: (dx, dy) is how far that stop is from the camera.
      const from = q => [q.x - v.x, q.y - v.y], near = d => Math.abs(d[0]) < 1900;
      if (t > S.track) { const d = from(THANKS); if (near(d)) type(g, t, 'thanks', d[0], d[1]); }
      if (t > S.leave) {
        const d = from(LOCK), lit = ease(over(t, S.leave + 0.4, S.leave + 1.6)) * gone;
        if (near(d)) {
          g.group(lit, () => { M.icon(g, 960 + d[0], 340 + d[1], 300); g.text('Sill', FONT.W, 960 + d[0], 650 + d[1], WHITE, 1, 0); });
          type(g, t, 'lock', d[0], d[1]);
          const out = 1 - ease(over(t, S.go + 0.15, S.go + 0.5)), m = ease(over(t, S.close + 0.3 - LEAD, S.close + 0.3 - LEAD + IN)) * out, n = ease(over(t, S.close + 0.5 - LEAD, S.close + 0.5 - LEAD + IN)) * out;
          g.group(m, () => M.badge(g, row.badge + d[0], 822 + d[1], 44)); g.group(n, () => { M.gitHub(g, row.gitHub + d[0], 829 + d[1], 30); M.brew(g, row.brew + d[0], 826 + d[1], 36); });
        }
      }
      if (t > S.go && party) {
        const d = from(EVE); if (!near(d)) return;
        g.group(gone, () => {
          g.save(); g.shift(d[0], d[1]); party.streamers(g, t); party.props(g, t); party.confetti(g, t);
          // The words stay easy to read while it rains windows behind them.
          const a = ease(over(t, S.pop + 0.5, S.pop + 1.0)) * (1 - ease(over(t, S.tease - 0.1, S.tease + 0.3))); if (a > 0) { g.save(); g.shift(960, 420); g.zoom(1, 0.24); g.halo(0, 0, 790, [[0, 0x000000, 0.34 * a], [0.6, 0x000000, 0.24 * a], [1, 0x000000, 0]]); g.restore(); }
          g.restore();
        });
        type(g, t, 'eve', d[0], d[1]);
      }
    },
  };
}
