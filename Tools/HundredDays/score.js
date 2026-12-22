// score.js — the sound of "100 days": a music box whose pins are the project's own history.
//
//   jsc score.js -- facts.json words.json out.wav out.txt [windows|apps|keys|none] [names on|off]
//   (jsc is macOS's: /System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc)
//
// No samples, no library, nothing downloaded: every sound is made here, from sums of decaying sine waves and filtered
// noise. The times come from film.js, so what lights and what rings are the same moment.
//
// The tune, in plain words:
// - A day is a beat. The busier the day, the higher and louder its note, on five notes: A, B, C♯, E, F♯. Very busy days
//   play two or three notes inside their beat. A day with nothing on it is silent.
// - Under it, every row of the wall goes round the four chords the other films use: A, F♯ minor, D, E, five days each. (Over
//   E, the A steps down to G♯, which leads the ear back to the start of the next row.) A quiet left hand marks the chord,
//   on lit days only.
// - Every person whose change landed that day has one note, an octave higher, on glass. One person, one note; six people,
//   six notes falling.
// - A release rolls a low chord.
// - Left to right on the wall is left to right in the ears.
// - A number spelled in windows plays itself: each lit window is a pin, its row the note, its column the time.
// - It ends on the chord every film ends on.
load('film.js'); load('devices.js');

const [factsFile, wordsFile, outFile, reportFile, treatment, namesMode] = arguments;
const facts = JSON.parse(readFile(factsFile)), words = JSON.parse(readFile(wordsFile));
const stub = { badgeWidth: () => 1, gitHubWidth: () => 1, brewWidth: () => 1 };
const film = makeFilm(facts, words, { stats: treatment || 'windows', names: namesMode === 'off' ? 'off' : 'on', devices: makeDevices(), marks: stub, measure: s => s.length * 14 });
const SR = 48000, LENGTH = Math.round(film.duration * SR), TWO = 2 * Math.PI;
const hz = m => 440 * Math.pow(2, (m - 69) / 12), dB = x => Math.pow(10, x / 20), clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const NAMES = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'], named = m => NAMES[m % 12] + (Math.floor(m / 12) - 1);
let seed = 20260922; const chance = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };

// MARK: - The composition

const LADDER = [69, 71, 73, 76, 78, 81, 83, 85, 88, 90, 93, 95, 97];                        // A4 … on A, B, C♯, E, F♯
const CHORDS = [
  { name: 'A add9', low: [45, 52, 57, 61, 64], hand: [57, 64, 61], home: 81 },
  { name: 'F♯ minor', low: [42, 49, 54, 57, 61], hand: [54, 61, 57], home: 78 },
  { name: 'D major 7', low: [38, 45, 50, 54, 57], hand: [50, 57, 54], home: 78 },
  { name: 'E 6/9', low: [40, 47, 52, 56, 59], hand: [52, 59, 56], home: 76 },
];
const LAST = [45, 52, 57, 59, 61, 64, 69];                                                  // the films' last chord
const chordOf = d => d === film.at.length - 1 ? 0 : Math.floor(((d - 1) % 20) / 5);
const on = (step, chord) => { const m = LADDER[clamp(step, 0, LADDER.length - 1)]; return chord === 3 && m % 12 === 9 ? m - 1 : m; };
const stepOf = n => Math.round(clamp(Math.log2(n) / Math.log2(260), 0, 1) * 9);
const panOf = d => -0.55 + 1.1 * ((d - 1) % 20) / 19;

const events = [];
const add = (t, voice, midi, v, pan, why, more) => events.push(Object.assign({ t, voice, midi, v, pan: pan || 0, why }, more));
const roll = (t, notes, v, gap, why, voice) => notes.forEach((m, i) => add(t + gap * i, voice || 'low', m, v * (1 - 0.05 * i), -0.25 + 0.5 * i / Math.max(1, notes.length - 1), why));

const BEAT = 22 / 60, at = film.at, S = film.S, tune = [];
const firstLit = facts.days[0];
add(film.T.first, 'tine', on(stepOf(firstLit.commits), 0), 0.78, 0.12, 'day 1, alone, ringing on', { ring: 3.4 });
roll(film.T.first + 4.9, [45, 52, 57, 64], 0.30, 0.09, 'the whole wall comes into view');
let hand = 0, group = -1;
for (const q of facts.days) {
  const d = q.day, t = at[d], c = chordOf(d), g = Math.floor((d - 1) / 5), pan = panOf(d);
  if (g !== group) { group = g; hand = 0; }
  if (!q.happened) { add(t, 'tick', 60, 0.5, pan, 'day ' + d + ', still to come'); continue; }
  if (q.commits > 0) {
    const p = stepOf(q.commits), v = 0.34 + 0.62 * p / 9;
    add(t, 'tine', on(p, c), v, pan, 'day ' + d + ', ' + q.commits + ' commits'); tune.push([d, on(p, c), v]);
    if (q.commits >= 120) { add(t + BEAT / 3, 'tine', on(p - 2, c), v * 0.50, pan, 'day ' + d + ', busy'); add(t + BEAT * 2 / 3, 'tine', on(p - 4, c), v * 0.42, pan, 'day ' + d + ', busy'); }
    else if (q.commits >= 40) add(t + BEAT / 2, 'tine', on(p - 2, c), v * 0.46, pan, 'day ' + d + ', busy');
    if (hand % 2 === 0) add(t, 'low', CHORDS[c].hand[(hand / 2) % 3], 0.30, -0.12, 'left hand, ' + CHORDS[c].name);
    hand++;
  }
  if (q.people.length) {
    const p = stepOf(Math.max(1, q.commits)), k = q.people.length;
    if (d === film.bigDay) q.people.forEach((_, i) => add(t + 0.80 + 0.36 * i, 'glass', on(p - 2 + i, c) + 12, 0.62, -0.35 + 0.7 * i / Math.max(1, k - 1), 'one of ' + k + ' people, day ' + d));
    else q.people.forEach((_, i) => add(t + (k > 1 ? 0.075 * i : 0), 'glass', on(p - i, c) + 12, (k > 1 ? 0.50 : 0.66) * (1 - 0.05 * i), clamp(pan + 0.18 * i, -0.8, 0.8), 'one of ' + k + (k > 1 ? ' people' : ' person') + ', day ' + d));
  }
  if (q.releases.length) roll(t, d === film.bigDay ? CHORDS[c].low.concat([CHORDS[c].low[4] + 5]) : CHORDS[c].low, d === film.bigDay ? 0.62 : 0.48, 0.028, 'release ' + q.releases.join(' and '));
  if (d === film.relDay) facts.releases.filter(r => r.day <= d).forEach((r, i) => add(t + 0.10 + 0.05 * i, 'low', [52, 56, 59, 64, 66, 68, 71, 76][i % 8], 0.26, -0.4 + 0.12 * i, 'one of the releases so far'));
}
// Day 100: home, and held.
roll(S.hundred, [45, 52, 57, 61, 64, 69, 73], 0.52, 0.034, '100 days'); add(S.hundred + 0.26, 'tine', 93, 0.50, 0.15, '100 days');
// Back to the iPad: the first week once more, small and far away. Then three plain statements, on D, E and A.
tune.filter(q => q[0] <= 7).forEach((q, i) => add(S.back + 0.30 + BEAT * i, 'far', q[1], 0.55 + 0.3 * q[2], 0, 'the first week again, from the iPad'));
[[50, 57, 66, 78], [52, 59, 68, 83], [57, 64, 73, 85]].forEach((c, i) => { roll(S.free + 0.45 * i, c.slice(0, 3), 0.40, 0.022, 'no account, no servers, no subscription'); add(S.free + 0.45 * i, 'tine', c[3], 0.40, -0.2 + 0.2 * i, 'no account, no servers, no subscription'); });
// The numbers.
const ROWS = [88, 85, 83, 81, 78];
film.stats.forEach((s, i) => {
  const c = i === film.stats.length - 1 ? 0 : i % 4, k = CHORDS[c], t = film.tap(i);
  add(t, 'touch', 86, 0.8, 0, 'a tap'); roll(t + 0.02, [k.low[0], k.low[1], k.low[3]], 0.40, 0.02, s.caption);
  s.cells.forEach(q => add(film.lit(i, q), 'tine', c === 3 && ROWS[q.row] === 81 ? 80 : ROWS[q.row], 0.17, -0.6 + 1.2 * q.col / 19, 'a lit window of ' + s.value));
  const end = Math.max(...s.cells.map(q => film.lit(i, q)));
  add(end + 0.09, 'glass', k.home + 12, 0.40, 0.2, s.caption);
});
if (film.stats.length) { if (film.treatment === 'windows') add(S.statsEnd, 'touch', 86, 0.8, 0.1, 'a tap'); roll(S.statsEnd + 0.02, CHORDS[2].low, 0.42, 0.026, 'the wall again'); }
// The other treatments' own touches: the Apps button; the key row turning over, a cap at a time.
if (film.treatment === 'apps' && film.stats.length) add(S.stats - 0.95, 'touch', 86, 0.8, -0.3, 'a tap');
if (film.treatment === 'keys') film.stats.concat([0]).forEach((_, i) => { for (let k = 0; k < 6; k++) add((i < film.stats.length ? film.tap(i) : S.statsEnd) + 0.22 + 0.07 * k, 'tick', 60, 0.85, -0.3 + 0.12 * k, 'a key turns over'); });
roll(S.track + 0.45, CHORDS[3].low, 0.36, 0.05, 'along the sill');
// Thanks: the films' last chord, slowly; then a small note for every name.
roll(S.thanks, LAST, 0.62, 0.070, 'thank you, on the last chord of every film'); add(S.thanks + 0.56, 'tine', 81, 0.55, 0.1, 'thank you');
film.lines.filter(l => l.credit).forEach((l, i) => add(l.a, 'glass', [93, 90, 88, 85, 83, 81][i % 6], 0.13, -0.6 + 1.2 * (l.x - 460) / 1000, 'a name'));
[[76, 0], [81, 0.18], [85, 0.36]].forEach(([m, dt], i) => add(S.close + dt, 'tine', m, 0.40 - 0.04 * i, -0.15 + 0.15 * i, 'come build it'));
roll(S.close + 0.36, [57, 64], 0.30, 0.03, 'come build it');
add(S.fade + 0.10, 'tine', on(stepOf(firstLit.commits), 0), 0.34, 0.12, 'the first note, last');
events.sort((a, b) => a.t - b.t);

// MARK: - The voices

const L = new Float64Array(LENGTH), R = new Float64Array(LENGTH), send = [new Float64Array(LENGTH), new Float64Array(LENGTH)], far = new Float64Array(LENGTH);
// One decaying sine: from `t`, at `f`, `a` loud, down 60 dB in `t60` seconds, fading in over `rise` seconds.
function sine(out, t, f, a, t60, rise, phase) {
  if (f > 19000 || a <= 0) return;
  const from = Math.round(t * SR), n = Math.min(LENGTH - from, Math.ceil(t60 * 1.45 * SR)); if (n <= 0) return;
  const w = TWO * f / SR, c = Math.cos(w), s = Math.sin(w), decay = Math.pow(10, -3 / (t60 * SR)), up = Math.max(1, Math.round(rise * SR));
  let x = Math.cos(phase || 0), y = Math.sin(phase || 0), e = a;
  for (let i = 0; i < n; i++) {
    const v = y * e * (i < up ? 0.5 - 0.5 * Math.cos(Math.PI * i / up) : 1), j = from + i;
    for (let k = 0; k < out.length; k += 2) out[k][j] += v * out[k + 1];
    const q = x * c - y * s; y = y * c + x * s; x = q; e *= decay;
  }
}
// A breath of noise through a band: the pin letting go of the tooth, a fingertip on glass.
function puff(out, t, f, q, a, t60) {
  const from = Math.round(t * SR), n = Math.min(LENGTH - from, Math.ceil(t60 * 1.5 * SR)), w = TWO * f / SR, al = Math.sin(w) / (2 * q), a0 = 1 + al, b0 = al / a0, a1 = -2 * Math.cos(w) / a0, a2 = (1 - al) / a0;
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0, e = a; const decay = Math.pow(10, -3 / (t60 * SR));
  for (let i = 0; i < n; i++) { const x = (chance() * 2 - 1) * e, y = b0 * (x - x2) - a1 * y1 - a2 * y2; x2 = x1; x1 = x; y2 = y1; y1 = y; for (let k = 0; k < out.length; k += 2) out[k][from + i] += y * out[k + 1]; e *= decay; }
}
const spread = (pan, gain, wet) => { const a = (clamp(pan, -1, 1) + 1) * Math.PI / 4, l = Math.cos(a) * gain, r = Math.sin(a) * gain; return [L, l, R, r, send[0], l * wet, send[1], r * wet]; };
const VOICES = {
  // A tooth of a steel comb: nearly a pure note, with the stiff bar's high partials gone in a blink and the wooden box under it.
  tine(e) {
    const f = hz(e.midi) * Math.pow(2, (chance() - 0.5) * 3 / 1200), long = 3.3 * Math.pow(440 / f, 0.55) * (e.ring || 1), b = Math.pow(e.v, 1.2), out = spread(e.pan, 0.150 * e.v, 0.30), p = chance() * 6;
    sine(out, e.t, f, 1.00, long, 0.0012, 0); sine(out, e.t, f * 1.0009, 0.26, long * 0.75, 0.0012, p);
    sine(out, e.t, f * 2.001, 0.080, long * 0.42, 0.001, p); sine(out, e.t, f * 3.006, 0.026, long * 0.25, 0.001, p);
    sine(out, e.t, f * 6.27, 0.120 * b, 0.13, 0.0006, p); sine(out, e.t, f * 17.55, 0.030 * b, 0.030, 0.0003, p);
    sine(out, e.t, 236, 0.055, 0.075, 0.001, 0); sine(out, e.t, 418, 0.034, 0.055, 0.001, 0);
    puff(out, e.t, 4200, 0.9, 0.10 * b, 0.010);
  },
  // The long teeth: softer, longer.
  low(e) {
    // The lowest are held back, a third of a decibel a semitone under A3, or they would boom under everything.
    const f = hz(e.midi), long = 4.3 * Math.pow(220 / f, 0.34), out = spread(e.pan, 0.150 * e.v * dB(Math.min(0, (e.midi - 57) * 0.38)), 0.34), p = chance() * 6;
    sine(out, e.t, f, 1.00, long, 0.0030, 0); sine(out, e.t, f * 1.0012, 0.32, long * 0.7, 0.003, p); sine(out, e.t, f * 2.002, 0.17, long * 0.45, 0.002, p);
    sine(out, e.t, f * 3.01, 0.050, long * 0.25, 0.002, p); sine(out, e.t, f * 6.27, 0.045, 0.16, 0.001, p); sine(out, e.t, 180, 0.05, 0.09, 0.002, 0);
  },
  // The other people's instrument: struck glass, two hairs apart, with a slow shimmer.
  glass(e) {
    const f = hz(e.midi), long = 2.7 * Math.pow(1000 / f, 0.35), out = spread(e.pan, 0.098 * e.v, 0.62), p = chance() * 6;
    sine(out, e.t, f * 0.9988, 0.60, long, 0.0045, 0); sine(out, e.t, f * 1.0012, 0.55, long, 0.0045, p); sine(out, e.t, f * 2.0, 0.05, long * 0.4, 0.003, p);
    sine(out, e.t, f * 2.756, 0.100, 0.42, 0.002, p); sine(out, e.t, f * 5.404, 0.030, 0.10, 0.001, p);
  },
  // The iPad's own small speaker (the band it leaves is cut below).
  far(e) {
    const f = hz(e.midi), long = 1.5 * Math.pow(440 / f, 0.4), out = [far, 0.16 * e.v], p = chance() * 6;
    sine(out, e.t, f, 1, long, 0.001, 0); sine(out, e.t, f * 2.001, 0.10, long * 0.4, 0.001, p); sine(out, e.t, f * 6.27, 0.10, 0.09, 0.0006, p);
  },
  // A tooth with no pin: a day that has not happened.
  tick(e) { const out = spread(e.pan, 0.05 * e.v, 0.25); puff(out, e.t, 2100, 1.4, 0.9, 0.018); sine(out, e.t, 520, 0.22, 0.045, 0.001, 0); },
  // A fingertip on the iPad: the films' touch.
  touch(e) { const out = spread(e.pan, 0.09 * e.v, 0.10); sine(out, e.t, 1180, 0.30, 0.030, 0.0008, 0); sine(out, e.t, 190, 0.55, 0.055, 0.0015, 0); puff(out, e.t, 3000, 0.8, 0.35, 0.008); },
};
events.forEach(e => { if (e.t * SR < LENGTH) VOICES[e.voice](e); });

// The iPad's speaker: nothing under 480 Hz, little over 3.6 kHz, and quiet.
function biquad(x, type, f, q) {
  const w = TWO * f / SR, c = Math.cos(w), al = Math.sin(w) / (2 * q), a0 = 1 + al, b = type === 'low' ? [(1 - c) / 2, 1 - c, (1 - c) / 2] : [(1 + c) / 2, -(1 + c), (1 + c) / 2];
  const b0 = b[0] / a0, b1 = b[1] / a0, b2 = b[2] / a0, a1 = -2 * c / a0, a2 = (1 - al) / a0; let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < x.length; i++) { const v = x[i], y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2; x2 = x1; x1 = v; y2 = y1; y1 = y; x[i] = y; }
  return x;
}
biquad(biquad(far, 'high', 480, 0.7), 'low', 3600, 0.8);
for (let i = 0; i < LENGTH; i++) { const v = far[i] * 0.95; L[i] += v * 0.72; R[i] += v * 0.72; send[0][i] += v * 0.10; send[1][i] += v * 0.10; }

// The room: eight feedback delays, each a little duller every time round, 1.9 s to nothing.
(function room() {
  const D = [1433, 1601, 1867, 2053, 2251, 2399, 2617, 2801], lines = D.map(n => new Float64Array(n)), lp = new Float64Array(8), gain = D.map(n => Math.pow(10, -3 * n / (1.9 * SR))), at = new Int32Array(8);
  const pre = Math.round(0.013 * SR), ap = [[new Float64Array(347), 0], [new Float64Array(113), 0], [new Float64Array(389), 0], [new Float64Array(131), 0]];
  const pass = (a, x) => { const [b, i] = a, y = b[i] - 0.6 * x; b[i] = x + 0.6 * y; a[1] = (i + 1) % b.length; return y; };
  let hl = 0, hr = 0, pl = 0, pr = 0; const HP = Math.exp(-TWO * 170 / SR), wet = 0.55, out = new Float64Array(8);
  for (let i = 0; i < LENGTH; i++) {
    const inL = i >= pre ? pass(ap[1], pass(ap[0], send[0][i - pre])) : 0, inR = i >= pre ? pass(ap[3], pass(ap[2], send[1][i - pre])) : 0;
    let sum = 0; for (let k = 0; k < 8; k++) { out[k] = lines[k][at[k]]; lp[k] += 0.62 * (out[k] - lp[k]); sum += lp[k]; }
    for (let k = 0; k < 8; k++) { lines[k][at[k]] = (lp[k] - sum / 4) * gain[k] + (k % 2 ? inR : inL) * 0.5; at[k] = (at[k] + 1) % D[k]; }
    const l = out[0] + out[2] - out[4] + out[6], r = out[1] - out[3] + out[5] + out[7];
    hl = HP * (hl + l - pl); pl = l; hr = HP * (hr + r - pr); pr = r; L[i] += hl * wet; R[i] += hr * wet;
  }
})();

// The quiet: the air of a room at night, always there, so silence sounds like a place.
(function quiet() {
  for (const out of [L, R]) {
    let b0 = 0, b1 = 0, b2 = 0; const x = new Float64Array(LENGTH);
    for (let i = 0; i < LENGTH; i++) { const w = chance() * 2 - 1; b0 = 0.99765 * b0 + w * 0.0990460; b1 = 0.96300 * b1 + w * 0.2965164; b2 = 0.57000 * b2 + w * 1.0526913; x[i] = b0 + b1 + b2 + w * 0.1848; }
    biquad(biquad(x, 'low', 620, 0.6), 'high', 55, 0.7); let e = 0; for (let i = 0; i < LENGTH; i += 7) e += x[i] * x[i]; const g = dB(-57) / Math.sqrt(e / (LENGTH / 7));
    for (let i = 0; i < LENGTH; i++) { const t = i / SR; out[i] += x[i] * g * (1 + 0.16 * Math.sin(t * 0.61 + (out === L ? 0 : 1.7))) * clamp(t / 1.2, 0, 1) * clamp((S.end - 0.25 - t) / 1.0, 0, 1); }
  }
})();

// MARK: - Does it clash?

// Two notes a semitone apart, close together and both loud, are what makes a tune made of data hard to listen to. Every
// 20 ms: the notes still sounding (within 20 dB of the loudest), and whether two of them are 1 semitone apart.
const clash = (() => {
  const life = e => (e.voice === 'low' ? 4.3 * Math.pow(220 / hz(e.midi), 0.34) : e.voice === 'glass' ? 2.7 * Math.pow(1000 / hz(e.midi), 0.35) : 3.3 * Math.pow(440 / hz(e.midi), 0.55)) * (e.ring || 1);
  const notes = events.filter(e => ['tine', 'low', 'glass'].includes(e.voice)).map(e => ({ t: e.t, m: e.midi, v: 20 * Math.log10(e.v), d: 60 / life(e) })); let bad = 0, all = 0; const where = [];
  for (let t = 0; t < film.duration; t += 0.02) {
    const now = notes.filter(n => n.t <= t && t - n.t < 6).map(n => [n.m, n.v - n.d * (t - n.t)]); if (!now.length) continue; const top = Math.max(...now.map(n => n[1])), loud = now.filter(n => n[1] > top - 20 && n[1] > -40); all++;
    let hit = null; for (const a of loud) for (const b of loud) if (b[0] - a[0] === 1) hit = [a[0], b[0]]; if (hit) { bad++; if (!where.length || t - where[where.length - 1][1] > 0.1) where.push([t, t, hit]); else where[where.length - 1][1] = t; }
  }
  return { share: bad / Math.max(1, all), where };
})();

// MARK: - The level, and what was made

function loudness(l, r) {
  // ITU-R BS.1770: K-weighting, 400 ms blocks every 100 ms, two gates.
  const k = x => { const y = Float64Array.from(x), f = (b0, b1, b2, a1, a2) => { let x1 = 0, x2 = 0, y1 = 0, y2 = 0; for (let i = 0; i < y.length; i++) { const v = y[i], o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2; x2 = x1; x1 = v; y2 = y1; y1 = o; y[i] = o; } };
    f(1.53512485958697, -2.69169618940638, 1.19839281085285, -1.69065929318241, 0.73248077421585); f(1, -2, 1, -1.99004745483398, 0.99007225036621); return y; };
  const a = k(l), b = k(r), hop = SR / 10, blocks = [], sq = []; for (let i = 0; i + hop <= a.length; i += hop) { let e = 0; for (let j = i; j < i + hop; j++) e += a[j] * a[j] + b[j] * b[j]; sq.push(e / hop); }
  for (let i = 0; i + 4 <= sq.length; i++) blocks.push((sq[i] + sq[i + 1] + sq[i + 2] + sq[i + 3]) / 4);
  const lu = e => -0.691 + 10 * Math.log10(Math.max(e, 1e-12)), mean = v => v.reduce((p, q) => p + q, 0) / Math.max(1, v.length);
  const one = blocks.filter(e => lu(e) > -70), two = one.filter(e => lu(e) > lu(mean(one)) - 10);
  const short = []; for (let i = 0; i + 30 <= sq.length; i += 10) short.push(lu(mean(sq.slice(i, i + 30))));
  return { integrated: lu(mean(two)), short, momentary: Math.max(...blocks.map(lu)) };
}
const TARGET = -18, CEILING = dB(-2);
let g = dB(TARGET - loudness(L, R).integrated), held = 0;
for (let round = 0; round < 3; round++) {                               // the limiter takes a little back, so look again
  const l = L.map(v => v * g), r = R.map(v => v * g), look = Math.round(0.004 * SR), back = Math.exp(-1 / (0.18 * SR));
  const need = new Float64Array(LENGTH); for (let i = 0; i < LENGTH; i++) { const p = Math.max(Math.abs(l[i]), Math.abs(r[i])); need[i] = p > CEILING ? CEILING / p : 1; }
  const hold = new Float64Array(LENGTH).fill(1); for (let i = 0; i < LENGTH; i++) if (need[i] < 1) for (let j = Math.max(0, i - look); j <= i; j++) { const q = need[i] + (1 - need[i]) * (i - j) / look; if (q < hold[j]) hold[j] = q; }
  let e = 1; held = 1; for (let i = 0; i < LENGTH; i++) { e = Math.min(hold[i], 1 - (1 - e) * back); held = Math.min(held, e); l[i] *= e; r[i] *= e; }
  const m = loudness(l, r); if (round === 2 || Math.abs(m.integrated - TARGET) < 0.1) { L.set(l); R.set(r); break; } g *= dB(TARGET - m.integrated);
}
const tail = Math.round(0.25 * SR); for (let i = 0; i < tail; i++) { const e = 0.5 - 0.5 * Math.cos(Math.PI * i / tail); L[LENGTH - 1 - i] *= e; R[LENGTH - 1 - i] *= e; }
for (let i = 0; i < Math.round(0.03 * SR); i++) { L[LENGTH - 1 - i] = 0; R[LENGTH - 1 - i] = 0; }

const wav = new ArrayBuffer(58 + LENGTH * 8), v = new DataView(wav), put = (o, s) => [...s].forEach((c, i) => v.setUint8(o + i, c.charCodeAt(0)));
put(0, 'RIFF'); v.setUint32(4, 50 + LENGTH * 8, true); put(8, 'WAVEfmt '); v.setUint32(16, 18, true); v.setUint16(20, 3, true); v.setUint16(22, 2, true); v.setUint32(24, SR, true); v.setUint32(28, SR * 8, true); v.setUint16(32, 8, true); v.setUint16(34, 32, true); v.setUint16(36, 0, true);
put(38, 'fact'); v.setUint32(42, 4, true); v.setUint32(46, LENGTH, true); put(50, 'data'); v.setUint32(54, LENGTH * 8, true);
for (let i = 0; i < LENGTH; i++) { v.setFloat32(58 + i * 8, L[i], true); v.setFloat32(62 + i * 8, R[i], true); }
writeFile(outFile, new Uint8Array(wav));

let peak = 0, energy = 0; for (let i = 0; i < LENGTH; i++) { peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i])); energy += L[i] * L[i] + R[i] * R[i]; }
const m = loudness(L, R), report = [];
report.push('The sound of "100 days": ' + film.duration.toFixed(2) + ' s, ' + events.length + ' notes and touches, all made by score.js from facts.json.', '');
report.push('Loudness ' + m.integrated.toFixed(1) + ' LUFS (YouTube turns down anything over -14 and leaves this alone), highest moment ' + m.momentary.toFixed(1) + ' LUFS, peak ' + (20 * Math.log10(peak)).toFixed(1) + ' dBFS, RMS ' + (10 * Math.log10(energy / LENGTH / 2)).toFixed(1) + ' dBFS, most the limiter took ' + (20 * Math.log10(held)).toFixed(1) + ' dB.');
report.push('Two loud notes a semitone apart: ' + (100 * clash.share).toFixed(1) + ' % of the time' + (clash.where.length ? ' (' + clash.where.map(w => named(w[2][0]) + '–' + named(w[2][1]) + ' at ' + w[0].toFixed(1) + ' s for ' + (w[1] - w[0]).toFixed(1) + ' s').join(', ') + ')' : '') + '.');
report.push('', 'Loudness over 3 s, each second (LUFS): ' + m.short.map(x => x.toFixed(0)).join(' '), '', 'Every note: time, voice, note, how hard (0 to 1), why', '');
events.forEach(e => report.push([e.t.toFixed(3).padStart(7), e.voice.padEnd(5), (e.voice === 'tick' || e.voice === 'touch' ? '-' : named(e.midi)).padEnd(4), e.v.toFixed(2), e.why].join('  ')));
writeFile(reportFile, report.join('\n') + '\n');
print('score: ' + film.duration.toFixed(2) + ' s, ' + events.length + ' notes, ' + m.integrated.toFixed(1) + ' LUFS, peak ' + (20 * Math.log10(peak)).toFixed(1) + ' dBFS');
