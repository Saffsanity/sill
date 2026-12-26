// looks.js — the thumbnails for the publishing kit, drawn with the film's own wall, digits, gifts and type, from the facts of the
// day. `gifts-large`, `gifts` and `heart`; the fourth is film.js's posterFilm. The heart is the one thing here the film does not have.
function makeLook(name, k) {
  const { X, Y, days, wallLights, blank, spell, S, GIFTS } = k, WHITE = 0xF5F5F7;
  const base = v => ({ exposure: v.exposure, bloom: v.bloom, spread: 0.66, grain: 0.006, glow: [960, 540, 900, 0], fade: 1, vignette: 0.08, lights: v.lights,
    views: [Object.assign({ rect: [0, 0, 1920, 1080], radius: 0, scale: 1, at: [960, 540], ambient: 1.2, spill: 1.5, plaster: 0.3, set: 0 }, v.view)] });
  const film = (state, paint) => ({ fps: 60, focal: 1500, frames: 1, state: () => state, paint(g, layer) { if (layer === 'over') paint(g); } });
  const big = (g, s, size, x, y) => g.shadow(0, 4, size * 0.16, 0x000000, 0.75, () => g.text(s, { size, weight: 'bold', tracking: -size * 0.03 }, x, y, WHITE, 1, -1));

  // Windows other people lit, close, with a gift on each sill in the colour it has on the whole wall; everybody else's are turned
  // down. `gifts-large` is days 94 to 96, three blue windows side by side; `gifts` is days 35 to 39.
  if (name === 'gifts' || name === 'gifts-large') {
    const large = name === 'gifts-large', a = large ? 94 : 35, b = large ? 96 : 39, blue = d => days[d - 1].happened && days[d - 1].people.length;
    if (large && !(blue(94) && blue(95) && blue(96))) throw new Error('days 94 to 96 are not all blue any more');
    const v = { x: (X(a) + X(b)) / 2, y: Y(a) + (large ? 27.4 : 47), k: large ? 7.25 : 4.35 }, l = wallLights(S.hundred + 1.5).slice();
    for (let d = 1; d <= days.length; d++) { const j = (d - 1) * 8; l[j] = days[d - 1].people.length ? Math.max(0.75, l[j]) : l[j] * 0.55; }
    const given = days.filter(q => q.people.length && q.happened).map((q, i) => ({ d: q.day, c: GIFTS[i % 3] })).filter(q => q.d >= a && q.d <= b);
    return film(base({ lights: l, view: Object.assign({}, v, { ambient: 0.8, spill: 1.2 }), exposure: large ? 1.22 : 1.08, bloom: 0.20 }), g => {
      g.rect(0, 0, 1920, 1080).wash(0, large ? 725 : 660, 0, large ? 850 : 800, [[0, 0x000000, 0], [1, 0x000000, 0.96]]);
      given.forEach(q => k.gift(g, (X(q.d) + 5 - v.x) * v.k + 960, (Y(q.d) + 47 - v.y) * v.k + 540, 40 * v.k, q.c));
      big(g, 'Thank you.', large ? 262 : 276, 84, large ? 990 : 960);
    });
  }
  // The wall spells 100 and a heart, in the numbers' own digits; the heart is in the blue of other people's windows.
  if (name === 'heart') {
    const l = blank(), HEART = ['.##.##.', '#######', '.#####.', '..###..', '...#...'], put = (c, r, blue, b) => { const j = (r * 20 + c) * 8; l[j] = b; l[j + 1] = blue; }, from = Math.min(...spell('100').map(q => q.col));
    spell('100').forEach(q => put(q.col - from, q.row, 0, 1.05)); HEART.forEach((r, y) => [...r].forEach((q, i) => { if (q === '#') put(12 + i, y, 1, 1.15); }));
    return film(base({ lights: l, view: { x: 918, y: 624, k: 1.13 }, exposure: 1.4, bloom: 0.28 }), g => {
      g.rect(0, 0, 1920, 1080).wash(0, 745, 0, 860, [[0, 0x000000, 0], [1, 0x000000, 0.95]]);
      big(g, 'days, thanks to you.', 157, 78, 960);
    });
  }
  throw new Error('no look ' + name);
}
