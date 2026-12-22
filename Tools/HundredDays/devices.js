// devices.js — the devices and Sill's own interface on them, drawn in the app's points.
//
// Everything here is what released Sill 0.7.0 has on screen, with its own numbers: the bar and its buttons (BarMetrics
// .regular, BarButton), the window thumbnails with their badges and halo (WindowStrip, WindowThumbnail), the Apps list
// (AppDrawer, DrawerRow), and an iPhone's upright layout (PhonePortraitLayout: the picture, the buttons, the thumbnails, the
// key row, the trackpad with its hint). The colours are StreamScreen.swift's Palette. The bezels are the
// films': plain, with no camera and no sensor.
//
// A `ui` says what is on: { desktop: is the Desktop button lit, picked: the lit thumbnail or null, apps: the Apps list's
// opening 0…1, thumbs: [{ draw(g, x, y, w, h), badge }], press and pressed: what a finger holds down … }.
function makeDevices() {
  const P = { bar: 0x16181C, control: 0x23262C, open: 0x2C3550, accent: 0x9BB7FF, text: 0xEEF0F3, label: 0xC4C9D1, muted: 0xA4ABB5, pad: 0x101215 };
  const body = 0x0C0D10, rim = [[0, 0x6A6E76], [1, 0x1C1E22]];
  const LABEL = { size: 11, weight: 'medium', tracking: 0 }, ROW = { size: 15, weight: 'regular', tracking: 0 }, SMALL = { size: 13, weight: 'regular', tracking: 0 };
  const HEAD = { size: 13, weight: 'medium', tracking: 0 }, CAP = { size: 14, weight: 'medium', tracking: 0 };

  // MARK: Glass

  // A plain slab with a rim and a gloss; `inside` draws the screen in points, clipped to its corners.
  function slab(g, w, h, bezel, inner, inside) {
    const outer = inner + bezel;
    g.smooth(-bezel, -bezel, w + 2 * bezel, h + 2 * bezel, outer).fill(body);
    g.save(); g.smooth(0, 0, w, h, inner).clip(); g.rect(0, 0, w, h).fill(0x000000); inside(); g.restore();
  }
  function edge(g, w, h, bezel, inner) {
    const outer = inner + bezel;
    g.save(); g.smooth(-bezel, -bezel, w + 2 * bezel, h + 2 * bezel, outer); g.smooth(-bezel + 1.5, -bezel + 1.5, w + 2 * bezel - 3, h + 2 * bezel - 3, outer - 1.5).clipEvenOdd();
    g.rect(-bezel, -bezel, w + 2 * bezel, h + 2 * bezel).wash(-bezel, -bezel, w + bezel, h + bezel, rim); g.restore();
  }

  // MARK: The bar

  function button(g, x, y, w, h, r, on, pressed, content) {
    g.save();
    if (pressed) { g.shift(x + w / 2, y + h / 2); g.zoom(1 - 0.05 * pressed); g.shift(-x - w / 2, -y - h / 2); }
    g.smooth(x, y, w, h, r).fill(on ? P.open : P.control); content(on ? P.accent : P.text, on ? P.accent : P.label);
    g.restore();
  }
  const icons = { Apps: ['magnifyingglass', 24.6, 51], Keyboard: ['keyboard', 24.6, 50], Desktop: ['display', 24.4, 52], Settings: ['gearshape', 24.8, 52.4], Menus: ['filemenu.and.selection', 24.5, 51] };
  function iconButton(g, name, x, y, on, pressed, label) {
    const [symbol, cy, base] = icons[name];
    button(g, x, y, 66, 66, 16, on, pressed, (ink, soft) => { g.symbol(symbol, 22, 'regular', x + 33, y + cy, ink, 1); g.text(label || name, LABEL, x + 33, y + base, soft, 1, 0); });
  }
  // A window's thumbnail in two parts, because the shader draws the wall in between: the card and its halo, then the edge
  // and the app's badge, whose bar-coloured ring cuts through them.
  function squeeze(g, x, y, w, h, pressed) { if (pressed) { g.shift(x + w / 2, y + h / 2); g.zoom(1 - 0.04 * pressed); g.shift(-x - w / 2, -y - h / 2); } }
  function thumbnail(g, thumb, x, y, w, h, r, picked, pressed) {
    g.save(); squeeze(g, x, y, w, h, pressed);
    g.save(); g.smooth(x, y, w, h, r).clip(); g.rect(x, y, w, h).fill(0x07080C); thumb.draw(g, x, y, w, h); g.restore();
    if (picked > 0) g.smooth(x - 4, y - 4, w + 8, h + 8, r + 4).stroke(P.accent, picked, 2);
    g.restore();
  }
  function thumbnailFront(g, thumb, x, y, w, h, r, badge, pressed, ring) {
    g.save(); squeeze(g, x, y, w, h, pressed);
    g.smooth(x + 0.5, y + 0.5, w - 1, h - 1, r - 0.5).stroke(0xFFFFFF, 0.12, 1);
    const c = Math.round(badge * 0.29), bx = x - 6, by = y + h + 6 - badge;
    g.smooth(bx - 2, by - 2, badge + 4, badge + 4, c + 2).fill(ring === undefined ? P.bar : ring);
    g.smooth(bx, by, badge, badge, c).fill(thumb.badge.color); g.symbol(thumb.badge.symbol, badge * 0.5, 'semibold', bx + badge / 2, by + badge / 2, thumb.badge.ink || 0xFFFFFF, 1);
    g.restore();
  }

  // MARK: iPad on its side (iPad mini, 1133 × 744 points)

  const IPAD = { w: 1133, h: 744, bezel: 33, inner: 27, picture: [8.5, 118.5, 1116, 617], radius: 12, thumb: i => [108 + 120 * i, 34, 104, 66], desktop: [967, 34, 66, 66], apps: [22, 34, 66, 66], list: [22, 126, 380, 610] };
  // `picture(g)` draws what the Mac shows, in the screen's points; the wall itself is the shader's.
  function ipad(g, ui, picture) {
    slab(g, IPAD.w, IPAD.h, IPAD.bezel, IPAD.inner, () => {
      g.rect(0, 0, IPAD.w, 110).fill(P.bar);
      iconButton(g, 'Apps', 22, 34, ui.apps > 0.5, ui.press === 'apps' ? ui.pressed : 0);
      ui.thumbs.forEach((t, i) => { const r = IPAD.thumb(i); thumbnail(g, t, r[0], r[1], r[2], r[3], 10, ui.picked === i ? 1 : 0, ui.press === i ? ui.pressed : 0); });
      button(g, 811, 34, 66, 66, 16, false, 0, (ink, soft) => { g.text('Aa', { size: 22, weight: 'semibold', tracking: 0 }, 844, 66.4, ink, 1, 0); g.text('1×', LABEL, 844, 84, soft, 1, 0); });
      iconButton(g, 'Keyboard', 889, 34, false, 0);
      iconButton(g, 'Desktop', 967, 34, ui.desktop > 0.5, ui.press === 'desktop' ? ui.pressed : 0);
      iconButton(g, 'Settings', 1045, 34, false, 0);
      const p = IPAD.picture;
      g.save(); g.smooth(p[0], p[1], p[2], p[3], IPAD.radius).clip(); picture(g, p); g.restore();
    });
  }
  // `gloss`, 0 to 1: the glass's sheen, which the film brings in as it leaves the wall.
  function ipadFront(g, ui, gloss) {
    const p = IPAD.picture;
    ui.thumbs.forEach((t, i) => { const r = IPAD.thumb(i); thumbnailFront(g, t, r[0], r[1], r[2], r[3], 10, 24, ui.press === i ? ui.pressed : 0); });
    g.smooth(p[0] + 0.5, p[1] + 0.5, p[2] - 1, p[3] - 1, IPAD.radius - 0.5).stroke(0xFFFFFF, 0.10, 1);
    g.save(); g.smooth(0, 0, IPAD.w, IPAD.h, IPAD.inner).clip(); g.rect(0, 0, IPAD.w, IPAD.h).wash(0, 0, IPAD.w / 3, IPAD.h / 3, [[0, 0xFFFFFF, 0.05 * gloss], [1, 0xFFFFFF, 0]]); g.restore();
    edge(g, IPAD.w, IPAD.h, IPAD.bezel, IPAD.inner);
  }

  // MARK: The Apps list (AppDrawer), over the picture

  function appsList(g, ui) {
    const a = ui.apps; if (a <= 0.001) return;
    const [x, y, w, h] = IPAD.list;
    g.group(a, () => {
      g.save(); g.shift(0, -10 * (1 - a));
      for (let i = 5; i >= 1; i--) g.smooth(x - i * 5, y + 14 - i * 4, w + i * 10, h + i * 9, 20 + i * 5).fill(0x000000, 0.09);
      g.smooth(x, y, w, h, 20).fill(P.bar); g.smooth(x + 0.5, y + 0.5, w - 1, h - 1, 19.5).stroke(0xFFFFFF, 0.10, 1);
      let top = y + 14;
      g.smooth(x + 14, top, w - 28, 48, 12).fill(P.control);
      g.symbol('magnifyingglass', 18, 'regular', x + 14 + 14 + 10, top + 24, P.muted, 1);
      if (ui.search) { g.text(ui.search, ROW, x + 62, top + 29, P.text, 1); if (ui.caret) { const e = g.measure(ui.search, ROW).width; g.rect(x + 62 + e + 1, top + 15, 1.6, 18).fill(P.accent); } }
      else g.text('Search apps on Mac mini', ROW, x + 62, top + 29, P.muted, 1);
      top += 48 + 6;
      g.text('Open now', HEAD, x + 24, top + 22, P.muted, 1); top += 32;
      ui.rows.forEach((r, i) => {
        const yy = top + i * 56;
        if (r.lit > 0.01) g.smooth(x + 14, yy, w - 28, 50, 10).fill(P.control, r.lit);
        g.smooth(x + 24, yy + 9, 32, 32, 9).fill(r.badge.color); g.symbol(r.badge.symbol, 16, 'semibold', x + 40, yy + 25, r.badge.ink || 0xFFFFFF, 1);
        g.text(r.title, ROW, x + 68, yy + 30.4, P.text, 1); g.text(r.trailing, SMALL, x + w - 24, yy + 29.6, P.muted, 1, 1);
      });
      g.restore();
    });
  }

  // MARK: iPhone held upright (PhonePortraitLayout at 393 × 852 points)

  const PHONE = { w: 393, h: 852, bezel: 13, inner: 48, picture: [8, 67, 377, 235], radius: 14, strip: 398, keys: 464, pad: 518, thumb: i => [14 + 92 * i, 398, 80, 50] };
  // `ui.caps`: six caps' [label, how far it has turned over 0…1, lit 0…1].
  function phone(g, ui) {
    slab(g, PHONE.w, PHONE.h, PHONE.bezel, PHONE.inner, () => {
      const p = PHONE.picture; g.smooth(p[0], p[1], p[2], p[3], PHONE.radius).fill(0x05060A);
      const bw = (365 - 32) / 5;
      ['Apps', 'Aa', 'Keyboard', 'Desktop', 'Settings'].forEach((n, i) => {
        const x = 14 + i * (bw + 8), y = 326;
        button(g, x, y, bw, 50, 14, false, 0, (ink, soft) => {
          if (n === 'Aa') { g.text('Aa', { size: 18, weight: 'semibold', tracking: 0 }, x + bw / 2, y + 23.6, ink, 1, 0); g.text('1×', LABEL, x + bw / 2, y + 42, soft, 1, 0); }
          else { g.symbol(icons[n][0], 20, 'regular', x + bw / 2, y + 17.4, ink, 1); g.text(n, LABEL, x + bw / 2, y + 42, soft, 1, 0); }
        });
      });
      g.save(); g.rect(6, 388, 292, 72).clip();
      ui.thumbs.forEach((t, i) => { const r = PHONE.thumb(i); thumbnail(g, t, r[0] - ui.scroll, r[1], r[2], r[3], 8, ui.picked === i ? 1 : 0, ui.press === i ? ui.pressed : 0); });
      g.restore();
      button(g, 14 + 4 * (bw + 8), 398, bw, 50, 14, false, 0, (ink, soft) => { const x = 14 + 4 * (bw + 8) + bw / 2; g.symbol('filemenu.and.selection', 20, 'regular', x, 415.4, ink, 1); g.text('Menus', LABEL, x, 440, soft, 1, 0); });
      const cw = (365 - 40) / 6;
      ui.caps.forEach(([label, turn, lit], i) => {
        const x = 14 + i * (cw + 8), y = PHONE.keys, half = Math.abs(1 - 2 * turn), f = label.length > 1 ? { size: 15, weight: 'medium', tracking: 0 } : { size: 23, weight: 'bold', tracking: 0 };
        g.save(); g.shift(x + cw / 2, y + 22); g.zoom(1, Math.max(0.04, half));
        g.smooth(-cw / 2, -22, cw, 44, 12).fill(P.control); if (lit > 0) g.smooth(-cw / 2, -22, cw, 44, 12).fill(P.open, lit);
        if (label === '★') g.symbol('star.fill', 17, 'semibold', 0, 0, P.accent, 1); else if (label) g.text(label, f, 0, f.size === 15 ? 5.2 : 8.2, lit > 0.5 ? P.accent : P.text, 1, 0);
        g.restore();
      });
      const h = PHONE.h - 16 - PHONE.pad; g.save(); g.smooth(14, PHONE.pad, 365, h, 22).clip(); g.rect(14, PHONE.pad, 365, h).fill(P.pad);
      for (let y = 9; y < h; y += 18) for (let x = 9; x < 365; x += 18) g.oval(14 + x - 1, PHONE.pad + y - 1, 2, 2);
      g.fill(0xFFFFFF, 0.07);
      g.text('Drag to move the pointer. Tap to click, two fingers', SMALL, 196.5, PHONE.pad + h - 36.5, P.muted, 1, 0); g.text('to scroll.', SMALL, 196.5, PHONE.pad + h - 21, P.muted, 1, 0);
      g.restore(); g.smooth(14.5, PHONE.pad + 0.5, 364, h - 1, 21.5).stroke(0xFFFFFF, 0.08, 1);
    });
  }
  function phoneFront(g, ui) {
    const p = PHONE.picture;
    g.save(); g.rect(0, 380, 298, 80).clip();
    ui.thumbs.forEach((t, i) => { const r = PHONE.thumb(i); thumbnailFront(g, t, r[0] - ui.scroll, r[1], r[2], r[3], 8, 22, ui.press === i ? ui.pressed : 0, 0x000000); });
    g.rect(262, 380, 40, 82).wash(262, 0, 298, 0, [[0, 0x000000, 0], [1, 0x000000, 1]]);       // the strip fades out before Menus
    g.restore();
    g.smooth(p[0] + 0.5, p[1] + 0.5, p[2] - 1, p[3] - 1, PHONE.radius - 0.5).stroke(0xFFFFFF, 0.10, 1);
    edge(g, PHONE.w, PHONE.h, PHONE.bezel, PHONE.inner);
  }

  // MARK: A finger, as in the other films: a disc and a ring

  function touch(g, x, y, d, a, s) {
    if (a <= 0) return;
    g.group(a, () => { const r = d / 2 * (s || 1); g.oval(x - r, y - r, 2 * r, 2 * r).fill(0xFFFFFF, 0.20); g.oval(x - r + 1, y - r + 1, 2 * r - 2, 2 * r - 2).stroke(0xFFFFFF, 0.55, 2); g.oval(x - r - 0.5, y - r - 0.5, 2 * r + 1, 2 * r + 1).stroke(0x000000, 0.25, 1); });
  }

  // MARK: What the Mac shows: a desktop with a window on it, or one window alone

  const lights = [0xFF5F57, 0xFEBC2E, 0x28C840];
  function titleBar(g, x, y, w, h, title, r) {
    const k = h / 30;
    g.corners(x, y, w, h, r, r, 0, 0).fill(0x2A2C31); g.rect(x, y + h - 0.8 * k, w, 0.8 * k).fill(0x000000, 0.45);
    lights.forEach((c, i) => g.oval(x + (13 + 20 * i) * k, y + 9 * k, 12 * k, 12 * k).fill(c));
    g.text(title, { size: 13, weight: 'semibold', tracking: 0 }, 0, 0, 0xD9DBE0, 0);
    g.save(); g.shift(x + w / 2, y + 19.6 * k); g.zoom(k); g.text(title, { size: 13, weight: 'semibold', tracking: 0 }, 0, 0, 0xD9DBE0, 1, 0); g.restore();
  }
  function wallpaper(g, x, y, w, h) { g.rect(x, y, w, h).wash(x, y, x + w, y + h, [[0, 0x35456F], [1, 0x1A2138]]); }
  function menuBar(g, x, y, w, k, clock) {
    g.rect(x, y, w, 24 * k).fill(0x000000, 0.30);
    g.save(); g.shift(x, y); g.zoom(k);
    ['Finder', 'File', 'Edit', 'View', 'Go', 'Window', 'Help'].reduce((at, s, i) => { const f = { size: 13, weight: i ? 'regular' : 'semibold', tracking: 0 }; g.text(s, f, at, 16.6, 0xFFFFFF, 0.92); return at + g.measure(s, f).width + 21; }, 18);
    if (clock) g.text(clock, { size: 13, weight: 'regular', tracking: 0 }, w / k - 14, 16.6, 0xFFFFFF, 0.92, 1);
    g.restore();
  }

  return { P, IPAD, PHONE, ipad, ipadFront, appsList, phone, phoneFront, slab, edge, touch, titleBar, wallpaper, menuBar };
}
