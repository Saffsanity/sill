// host.js — runs the film: osascript -l JavaScript host.js <command> …   (README.md has the commands)
//
// macOS's own script host drives Core Graphics, Metal and AVFoundation, so there is nothing to build and nothing to
// install. film.js says what a frame is, wall.metal draws the wall and finishes the pixels, and this file is the hands:
// a drawing vocabulary over Core Graphics (`Canvas`), the GPU passes (`Stage`), and the stills.
ObjC.import('Foundation'); ObjC.import('AppKit'); ObjC.import('CoreGraphics'); ObjC.import('CoreText');
ObjC.import('Metal'); ObjC.import('ImageIO'); ObjC.import('IOSurface'); ObjC.import('CoreImage'); ObjC.import('CoreVideo'); ObjC.import('CoreMedia'); ObjC.import('AVFoundation');
ObjC.bindFunction('MTLCreateSystemDefaultDevice', ['id', []]);
ObjC.bindFunction('CFRelease', ['void', ['void *']]);
ObjC.bindFunction('proc_listallpids', ['int', ['void *', 'int']]); ObjC.bindFunction('proc_name', ['int', ['int', 'void *', 'unsigned int']]); ObjC.bindFunction('proc_pid_rusage', ['int', ['int', 'int', 'void *']]);
// setFragmentBuffer:offset:atIndex: by its own name: the bridge takes the short form for setFragmentBufferOffset:atIndex:.
ObjC.bindFunction('objc_msgSend', ['void', ['id', 'selector', 'id', 'unsigned long', 'unsigned long']]);

const HERE = (() => {
  const a = $.NSProcessInfo.processInfo.arguments;
  for (let i = 0; i < a.count; i++) { const s = ObjC.unwrap(a.objectAtIndex(i)); if (/host\.js$/.test(s)) return ObjC.unwrap($(s).stringByDeletingLastPathComponent.stringByStandardizingPath) || '.'; }
  return '.';
})();
const read = p => { const s = $.NSString.stringWithContentsOfFileEncodingError($(p), 4, $()); if (s.isNil()) throw new Error('cannot read ' + p); return s.js; };
const say = s => { $.NSFileHandle.fileHandleWithStandardOutput.writeData($(s + '\n').dataUsingEncoding(4)); };
const exists = p => $.NSFileManager.defaultManager.fileExistsAtPath($(p));
const mkdirs = p => $.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError($(p), true, $(), $());
const load = (file, name) => new Function(read(HERE + '/' + file) + '\n;return ' + name + ';')();

// MARK: - Drawing

const rgb = $.CGColorSpaceCreateWithName($.kCGColorSpaceSRGB);
const parts = hex => [((hex >> 16) & 255) / 255, ((hex >> 8) & 255) / 255, (hex & 255) / 255];
// iOS's continuous corner: three cubics reaching 1.52866 × the radius along each edge.
const CORNER = [[0, 1.08849323, 0.02215976, 0.86840701, 0.07491100, 0.63149376], [0.16905899, 0.37282391, 0.37282392, 0.16905899, 0.63149379, 0.07491100],
  [0.86840701, 0.02215976, 1.08849323, 0, 1.52866483, 0]];
const WEIGHTS = { regular: 0, medium: 0.23, semibold: 0.3, bold: 0.4, heavy: 0.56 };

const shapes = {};
// A line of type as one outline (baseline at y 0, y up): the system font at its own optical size, each edge grown as
// Core Graphics' font smoothing grows the text it draws itself, as in the other films (0.32 pt a side from 34 pt up).
function shape(text, size, weight, tracking, mono) {
  const key = [text, size, weight, tracking, mono ? 1 : 0].join('\u0001');
  if (shapes[key]) return shapes[key];
  const w = WEIGHTS[weight];
  const font = mono ? $.NSFont.monospacedDigitSystemFontOfSizeWeight(size, w) : $.NSFont.systemFontOfSizeWeight(size, w);
  const storage = $.NSTextStorage.alloc.init; storage.mutableString.setString($(text));
  const all = $.NSMakeRange(0, storage.length);
  storage.addAttributeValueRange($.NSFontAttributeName, font, all);
  storage.addAttributeValueRange($('CTTracking'), $(tracking), all);
  const manager = $.NSLayoutManager.alloc.init, box = $.NSTextContainer.alloc.initWithSize($.NSMakeSize(1e6, 1e5));
  box.lineFragmentPadding = 0;
  manager.addTextContainer(box); storage.addLayoutManager(manager);
  manager.ensureLayoutForTextContainer(box);
  const glyphs = [], n = manager.numberOfGlyphs;
  let width = 0, left = 1e9, right = -1e9, top = -1e9, bottom = 1e9;
  for (let i = 0; i < n; i++) {
    const at = manager.locationForGlyphAtIndex(i), glyph = manager.CGGlyphAtIndex(i);
    const used = storage.attributeAtIndexEffectiveRange($.NSFontAttributeName, manager.characterIndexForGlyphAtIndex(i), null);
    width = Math.max(width, at.x + used.advancementForCGGlyph(glyph).width);
    const outline = $.CTFontCreatePathForGlyph(used, glyph, null), ink = $.CGPathGetBoundingBox(outline);
    if (!(ink.size.width > 0)) continue;                                // a space
    glyphs.push({ outline, x: at.x });
    left = Math.min(left, at.x + ink.origin.x); right = Math.max(right, at.x + ink.origin.x + ink.size.width);
    bottom = Math.min(bottom, ink.origin.y); top = Math.max(top, ink.origin.y + ink.size.height);
  }
  const grow = 0.64 * Math.min(1, Math.max(0, (size - 4) / 30));        // the stroke's width: half of it on each side
  const half = grow / 2;
  return shapes[key] = { glyphs, grow, width, left: left - half, right: right + half, top: top + half, bottom: bottom - half };
}

const pictures = {};
function symbol(name, points, weight, hex) {
  const key = [name, points, weight, hex].join('|');
  if (pictures[key]) return pictures[key];
  const plain = $.NSImage.imageWithSystemSymbolNameAccessibilityDescription($(name), $());
  if (plain.isNil()) throw new Error('no symbol ' + name);
  const c = parts(hex), color = $.NSColor.colorWithSRGBRedGreenBlueAlpha(c[0], c[1], c[2], 1);
  let how = $.NSImageSymbolConfiguration.configurationWithPointSizeWeight(points, WEIGHTS[weight] || 0);
  how = how.configurationByApplyingConfiguration($.NSImageSymbolConfiguration.configurationWithPaletteColors($([color, color.colorWithAlphaComponent(0.35)])));
  const img = plain.imageWithSymbolConfiguration(how), size = img.size, k = 12;
  const w = Math.ceil(size.width * k), h = Math.ceil(size.height * k);
  const ctx = $.CGBitmapContextCreate(null, w, h, 8, 0, rgb, 1);
  $.NSGraphicsContext.saveGraphicsState;
  $.NSGraphicsContext.setCurrentContext($.NSGraphicsContext.graphicsContextWithCGContextFlipped(ctx, false));
  img.drawInRect($.NSMakeRect(0, 0, w, h));
  $.NSGraphicsContext.restoreGraphicsState;
  return pictures[key] = { image: $.CGBitmapContextCreateImage(ctx), width: size.width, height: size.height };
}
function picture(file) {
  if (pictures[file]) return pictures[file];
  const src = $.CGImageSourceCreateWithURL($.NSURL.fileURLWithPath($(file)), $());
  const image = $.CGImageSourceCreateImageAtIndex(src, 0, $());
  return pictures[file] = { image, width: $.CGImageGetWidth(image), height: $.CGImageGetHeight(image) };
}

class Canvas {
  constructor(pointer, width, height, scale) {
    this.ctx = $.CGBitmapContextCreate(pointer, width, height, 8, width * 4, rgb, 1);
    this.width = width; this.height = height; this.k = scale; this.used = true;
    $.CGContextSetInterpolationQuality(this.ctx, 3);
    $.CGContextTranslateCTM(this.ctx, 0, height); $.CGContextScaleCTM(this.ctx, scale, -scale);
  }
  // AppKit drawing into this canvas.
  cocoa(body) {
    this.ns = this.ns || $.NSGraphicsContext.graphicsContextWithCGContextFlipped(this.ctx, false);
    $.NSGraphicsContext.saveGraphicsState; $.NSGraphicsContext.setCurrentContext(this.ns); body(); $.NSGraphicsContext.restoreGraphicsState;
  }
  begin() {
    if (this.used) $.CGContextClearRect(this.ctx, $.CGRectMake(0, 0, this.width / this.k, this.height / this.k));
    this.used = false; $.CGContextSaveGState(this.ctx);
  }
  end() { $.CGContextRestoreGState(this.ctx); }
  save() { $.CGContextSaveGState(this.ctx); }
  restore() { $.CGContextRestoreGState(this.ctx); }
  shift(x, y) { $.CGContextTranslateCTM(this.ctx, x, y); }
  zoom(s, sy) { $.CGContextScaleCTM(this.ctx, s, sy === undefined ? s : sy); }
  turn(radians) { $.CGContextRotateCTM(this.ctx, radians); }
  warp(a, b, c, d, x, y) { $.CGContextConcatCTM(this.ctx, $.CGAffineTransformMake(a, b, c, d, x, y)); }
  alpha(a) { $.CGContextSetAlpha(this.ctx, a); }
  group(a, body) { if (a <= 0.0005) return; if (a >= 0.9995) { body(); return; } this.save(); this.alpha(a); $.CGContextBeginTransparencyLayer(this.ctx, $()); body(); $.CGContextEndTransparencyLayer(this.ctx); this.restore(); }
  sheet(body) { this.save(); $.CGContextBeginTransparencyLayer(this.ctx, $()); body(); $.CGContextEndTransparencyLayer(this.ctx); this.restore(); }       // drawn by itself, then set down
  rect(x, y, w, h) { $.CGContextAddRect(this.ctx, $.CGRectMake(x, y, w, h)); return this; }
  oval(x, y, w, h) { $.CGContextAddEllipseInRect(this.ctx, $.CGRectMake(x, y, w, h)); return this; }
  round(x, y, w, h, r) { const q = Math.min(r, w / 2, h / 2); $.CGContextAddPath(this.ctx, $.CGPathCreateWithRoundedRect($.CGRectMake(x, y, w, h), q, q, null)); return this; }
  corners(x, y, w, h, tl, tr, br, bl) {
    const c = this.ctx; $.CGContextMoveToPoint(c, x + tl, y);
    $.CGContextAddArcToPoint(c, x + w, y, x + w, y + h, tr); $.CGContextAddArcToPoint(c, x + w, y + h, x, y + h, br);
    $.CGContextAddArcToPoint(c, x, y + h, x, y, bl); $.CGContextAddArcToPoint(c, x, y, x + w, y, tl); $.CGContextClosePath(c); return this;
  }
  smooth(x, y, w, h, radius) {
    const c = this.ctx, r = Math.max(0, Math.min(radius, Math.min(w, h) / 2 / 1.52866483)), reach = 1.52866483 * r;
    const corner = (cx, cy, ex, ey, fx, fy) => {     // from the edge coming in (along −f) to the edge going out (along e)
      const at = (u, v) => [cx + r * (u * ex + v * fx), cy + r * (u * ey + v * fy)];
      for (const s of CORNER) { const a = at(s[0], s[1]), b = at(s[2], s[3]), d = at(s[4], s[5]); $.CGContextAddCurveToPoint(c, a[0], a[1], b[0], b[1], d[0], d[1]); }
    };
    $.CGContextMoveToPoint(c, x + reach, y); $.CGContextAddLineToPoint(c, x + w - reach, y); corner(x + w, y, 0, 1, -1, 0);
    $.CGContextAddLineToPoint(c, x + w, y + h - reach); corner(x + w, y + h, -1, 0, 0, -1);
    $.CGContextAddLineToPoint(c, x + reach, y + h); corner(x, y + h, 0, -1, 1, 0);
    $.CGContextAddLineToPoint(c, x, y + reach); corner(x, y, 1, 0, 0, 1);
    $.CGContextClosePath(c); return this;
  }
  line(points, closed) { points.forEach((p, i) => i ? $.CGContextAddLineToPoint(this.ctx, p[0], p[1]) : $.CGContextMoveToPoint(this.ctx, p[0], p[1])); if (closed) $.CGContextClosePath(this.ctx); return this; }
  moveTo(x, y) { $.CGContextMoveToPoint(this.ctx, x, y); }
  lineTo(x, y) { $.CGContextAddLineToPoint(this.ctx, x, y); }
  curveTo(a, b, c, d, x, y) { $.CGContextAddCurveToPoint(this.ctx, a, b, c, d, x, y); }
  close() { $.CGContextClosePath(this.ctx); }
  // `body` drawn with a soft shadow (offset and blur in the current units).
  shadow(dx, dy, blur, hex, a, body) {
    const m = $.CGContextGetCTM(this.ctx), k = Math.hypot(m.a, m.b), c = parts(hex);
    this.save(); $.CGContextSetShadowWithColor(this.ctx, $.CGSizeMake(dx * k, -dy * k), blur * k, $.CGColorCreateSRGB(c[0], c[1], c[2], a)); body(); this.restore();
  }
  outline(cgPath) { $.CGContextAddPath(this.ctx, cgPath); return this; }
  clip() { $.CGContextClip(this.ctx); }
  clipEvenOdd() { $.CGContextEOClip(this.ctx); }
  fill(hex, a) { this.used = true; const c = parts(hex); $.CGContextSetRGBFillColor(this.ctx, c[0], c[1], c[2], a === undefined ? 1 : a); $.CGContextFillPath(this.ctx); }
  fillEvenOdd(hex, a) { this.used = true; const c = parts(hex); $.CGContextSetRGBFillColor(this.ctx, c[0], c[1], c[2], a === undefined ? 1 : a); $.CGContextEOFillPath(this.ctx); }
  stroke(hex, a, width, cap) { this.used = true; const c = parts(hex); $.CGContextSetRGBStrokeColor(this.ctx, c[0], c[1], c[2], a); $.CGContextSetLineWidth(this.ctx, width); $.CGContextSetLineCap(this.ctx, cap === undefined ? 0 : cap); $.CGContextSetLineJoin(this.ctx, 1); $.CGContextStrokePath(this.ctx); }
  // The current path filled with a straight gradient from (x0, y0) to (x1, y1); stops [[place, hex, alpha], …].
  wash(x0, y0, x1, y1, stops) { this.used = true; this.save(); this.clip(); const g = blend(stops); this.cocoa(() => g.drawFromPointToPointOptions($.NSMakePoint(x0, y0), $.NSMakePoint(x1, y1), 3)); this.restore(); }
  halo(x, y, radius, stops) { this.used = true; const g = blend(stops); this.cocoa(() => g.drawFromCenterRadiusToCenterRadiusOptions($.NSMakePoint(x, y), 0, $.NSMakePoint(x, y), radius, 0)); }
  // Type: `x` is its left edge, its centre or its right edge (`align` −1, 0, 1); it is drawn exactly there.
  text(s, font, x, baseline, hex, a, align) {
    if (a !== undefined && a <= 0.0005) return;
    this.used = true;
    const sh = shape(s, font.size, font.weight, font.tracking || 0, font.mono);
    const left = align === 0 ? x - sh.width / 2 : align === 1 ? x - sh.width : x;
    this.group(a === undefined ? 1 : a, () => {
      const c = parts(hex), x = this.ctx;
      this.save(); this.shift(left, baseline); this.zoom(1, -1);
      let from = 0;
      for (const q of sh.glyphs) { $.CGContextTranslateCTM(x, q.x - from, 0); from = q.x; $.CGContextAddPath(x, q.outline); }
      $.CGContextSetRGBFillColor(x, c[0], c[1], c[2], 1); $.CGContextSetRGBStrokeColor(x, c[0], c[1], c[2], 1);
      $.CGContextSetLineWidth(x, sh.grow); $.CGContextSetLineJoin(x, 1); $.CGContextDrawPath(x, 3 /* fill and stroke */);
      this.restore();
    });
  }
  measure(s, font) { return shape(s, font.size, font.weight, font.tracking || 0, font.mono); }
  symbol(name, points, weight, cx, cy, hex, a) {
    this.used = true; const p = symbol(name, points, weight, hex);
    this.save(); if (a !== undefined) this.alpha(a); this.shift(cx, cy); this.zoom(1, -1);
    $.CGContextDrawImage(this.ctx, $.CGRectMake(-p.width / 2, -p.height / 2, p.width, p.height), p.image); this.restore();
  }
  // A small drawing kept as a picture. `draw` is given a canvas of its own, w × h points; the picture is set down with its
  // middle at (x, y), as wide and high as asked, turned, and added to what is there when it is one of many (o: w, h, turn, a, add).
  sprite(key, w, h, draw, x, y, o) {
    let p = pictures['sprite ' + key];
    if (!p) { const c = new Canvas(null, Math.ceil(w * 3), Math.ceil(h * 3), 3); c.begin(); draw(c); c.end(); p = pictures['sprite ' + key] = { image: $.CGBitmapContextCreateImage(c.ctx) }; }
    this.used = true; this.save(); if (o.a !== undefined) this.alpha(Math.min(1, Math.max(0, o.a))); if (o.add) $.CGContextSetBlendMode(this.ctx, 27 /* plus lighter */);
    this.shift(x, y); this.turn(o.turn || 0); this.zoom(1, -1); $.CGContextDrawImage(this.ctx, $.CGRectMake(-o.w / 2, -o.h / 2, o.w, o.h), p.image); this.restore();
  }
  picture(file, x, y, w, h, a) {
    this.used = true; const p = picture(file);
    this.save(); if (a !== undefined) this.alpha(a); this.shift(x, y + h); this.zoom(1, -1); $.CGContextDrawImage(this.ctx, $.CGRectMake(0, 0, w, h), p.image); this.restore();
  }
}
const blends = {};
// A gradient from stops [[place, hex, alpha], …]: AppKit's own takes evenly spaced colours without a C array, so the stops
// are read at 33 even places.
function blend(stops) {
  const key = JSON.stringify(stops);
  if (blends[key]) return blends[key];
  const list = $.NSMutableArray.array, q = stops.map(x => [x[0], ...parts(x[1]), x[2] === undefined ? 1 : x[2]]);
  for (let i = 0; i <= 32; i++) {
    const at = i / 32; let j = 0; while (j < q.length - 2 && at > q[j + 1][0]) j++;
    const a = q[j], b = q[j + 1], u = Math.min(1, Math.max(0, (at - a[0]) / Math.max(1e-6, b[0] - a[0]))), m = n => a[n] + (b[n] - a[n]) * u;
    list.addObject($.NSColor.colorWithSRGBRedGreenBlueAlpha(m(1), m(2), m(3), m(4)));
  }
  return blends[key] = $.NSGradient.alloc.initWithColors(list);
}

// MARK: - Bytes

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
function bytes(typed) {
  const u = new Uint8Array(typed.buffer, typed.byteOffset, typed.byteLength), out = [];
  for (let i = 0; i < u.length; i += 3) {
    const a = u[i], b = i + 1 < u.length ? u[i + 1] : 0, c = i + 2 < u.length ? u[i + 2] : 0;
    out.push(B64[a >> 2] + B64[((a & 3) << 4) | (b >> 4)] + (i + 1 < u.length ? B64[((b & 15) << 2) | (c >> 6)] : '=') + (i + 2 < u.length ? B64[c & 63] : '='));
  }
  return $.NSData.alloc.initWithBase64EncodedStringOptions($(out.join('')), 0);
}

// MARK: - The GPU

const BGR10 = 94;                                                    // MTLPixelFormat.bgr10a2Unorm, which is 'l10r' to Core Video

// The HDR grade: `--hdr-rest`, the light the busiest day stands at on the finished wall (its brightest part, in nits), and `--hdr-peak`, the
// light no channel of any pixel passes, a flash's included. As they are, the film is the one it was. A brighter one is a trial of the film's own
// scripts, until ReelRenderer has an HDR path. The two numbers in `MORE` are measured on drawn frames: what the day would rest at unbent, and what
// each unit of MORE adds. The bend begins where the busiest day rests (its reddest channel is 1.11 times its light), so only flashes are bent.
// `--hdr-spread` shares the light out between the quietest day and the busiest by what the eye tells apart (wall.metal, `shared`): 1 is an equal step for
// each doubling of a day's commits. RED and GLASS are measured: how far a warm lamp's red stands over its light, and what the brightest part of the busiest
// day's window shows of its lamp, at rest and (STRUCK, its red) as it lights. `--hdr-grade distinct` is one name for the three numbers Noah asked for.
const GRADES = { distinct: { 'hdr-rest': 1000, 'hdr-peak': 2000, 'hdr-spread': 1 } }, EMBER = 40, RED = 1.11, GLASS = 0.951, STRUCK = 0.985;
const graded = o => {
  if (o['hdr-grade']) { if (!GRADES[o['hdr-grade']]) throw new Error('--hdr-grade is one of: ' + Object.keys(GRADES).join(', ')); o = Object.assign({}, GRADES[o['hdr-grade']], o); }
  if (o['hdr-spread']) {
    const rest = +(o['hdr-rest'] || 643), peak = +(o['hdr-peak'] || 1000), spread = +o['hdr-spread'];
    if (!(spread > 0 && rest >= 203 && peak <= 10000 && peak >= rest * RED)) throw new Error('--hdr-spread is over 0 (1: equal steps), --hdr-rest 203 or more, and --hdr-peak ' + Math.ceil(rest * RED) + ' or more with it');
    return { rest, peak, spread, set: '#define PEAK_NITS ' + peak.toFixed(1) + '\n#define SPREAD ' + spread.toFixed(4) + '\n#define EMBER ' + EMBER.toFixed(2) + '\n#define RESTS ' + (rest / GLASS).toFixed(2) + '\n#define FLASH ' + (peak * STRUCK).toFixed(2) + '\n' };
  }
  const rest = +(o['hdr-rest'] || 643), peak = +(o['hdr-peak'] || 1000); if (rest === 643 && peak === 1000) return { rest, peak, set: '' };
  const knee = rest * 1.11; if (!(rest >= 643 && peak <= 10000 && peak >= knee * 1.02)) throw new Error('--hdr-rest is 643 or more, and --hdr-peak ' + Math.ceil(rest * 1.11 * 1.02) + ' or more with it: a warm light\'s red is brighter than the light');
  return { rest, peak, set: '#define PEAK_NITS ' + peak.toFixed(1) + '\n#define KNEE ' + (knee / 203).toFixed(4) + '\n#define MORE ' + ((rest - UNBENT) / EACH).toFixed(4) + '\n' };
};
const UNBENT = 666, EACH = 1018;

class Stage {
  // `hdr`: ten bits a channel, BT.2020 and PQ, with the days' lamps as bright as they are (wall.metal, `beyond`).
  constructor(scale, samples, target, hdr) {
    this.hdr = !!hdr; if (hdr) target = BGR10;
    this.k = scale; this.w = 1920 * scale; this.h = 1080 * scale; this.samples = samples;
    this.dev = $.MTLCreateSystemDefaultDevice(); this.queue = this.dev.newCommandQueue;
    const err = Ref(), lib = this.dev.newLibraryWithSourceOptionsError($((hdr ? hdr.set : '') + read(HERE + '/wall.metal')), $(), err);
    if (lib.isNil()) throw new Error(ObjC.unwrap(err[0].localizedDescription));
    const F16 = 115, RGBA8 = 70, sheet = lib.newFunctionWithName($('sheet'));
    this.pipe = {};
    for (const [n, format] of [[hdr ? 'wallHDR' : 'wall', F16], ['down', F16], ['up', F16], [hdr ? 'finishHDR' : 'finish', target || RGBA8]]) {
      const e = Ref(), d = $.MTLRenderPipelineDescriptor.alloc.init;
      d.vertexFunction = sheet; d.fragmentFunction = lib.newFunctionWithName($(n)); d.colorAttachments.objectAtIndexedSubscript(0).pixelFormat = format; if (n === 'wallHDR') d.colorAttachments.objectAtIndexedSubscript(1).pixelFormat = F16;
      const p = this.dev.newRenderPipelineStateWithDescriptorError(d, e);
      if (p.isNil()) throw new Error(n + ': ' + ObjC.unwrap(e[0].localizedDescription));
      this.pipe[n] = p;
    }
    this.wallTex = this.texture(this.w, this.h, F16); if (hdr) this.moreTex = this.texture(this.w, this.h, F16);
    this.chain = []; this.back = [];
    for (let i = 1; i <= 6 + Math.round(Math.log2(scale)); i++) { const w = this.w >> i, h = this.h >> i; this.chain.push(this.texture(w, h, F16)); this.back.push(this.texture(w, h, F16)); }
    this.under = this.layer(RGBA8); this.over = this.layer(RGBA8); this.out = this.layer(hdr ? BGR10 : RGBA8);
    this.g = { under: new Canvas(this.under.buffer.contents, this.w, this.h, scale), over: new Canvas(this.over.buffer.contents, this.w, this.h, scale) };
  }
  texture(w, h, format) {
    const d = $.MTLTextureDescriptor.texture2DDescriptorWithPixelFormatWidthHeightMipmapped(format, w, h, false);
    d.usage = 5 /* read, target */; d.storageMode = 2; return this.dev.newTextureWithDescriptor(d);
  }
  layer(format) {
    const buffer = this.dev.newBufferWithLengthOptions(this.w * this.h * 4, 0);
    const d = $.MTLTextureDescriptor.texture2DDescriptorWithPixelFormatWidthHeightMipmapped(format, this.w, this.h, false);
    d.usage = 5; d.storageMode = 0;
    return { buffer, texture: buffer.newTextureWithDescriptorOffsetBytesPerRow(d, 0, this.w * 4) };
  }
  // A film frame's own memory as a render target.
  surface(s) {
    const d = $.MTLTextureDescriptor.texture2DDescriptorWithPixelFormatWidthHeightMipmapped(this.hdr ? BGR10 : 80, this.w, this.h, false);
    d.usage = 5; d.storageMode = 0; return this.dev.newTextureWithDescriptorIosurfacePlane(d, s, 0);
  }
  data(floats) { const d = bytes(new Float32Array(floats)); return this.dev.newBufferWithBytesLengthOptions(d.bytes, d.length, 0); }
  pass(commands, name, to, textures, buffers) {
    const d = $.MTLRenderPassDescriptor.renderPassDescriptor;
    [].concat(to).forEach((t, i) => { const a = d.colorAttachments.objectAtIndexedSubscript(i); a.texture = t; a.loadAction = 0; a.storeAction = 1; });
    const e = commands.renderCommandEncoderWithDescriptor(d); e.setRenderPipelineState(this.pipe[name]);
    textures.forEach((t, i) => e.setFragmentTextureAtIndex(t, i));
    buffers.forEach((b, i) => $.objc_msgSend(e, 'setFragmentBuffer:offset:atIndex:', b, 0, i));
    e.drawPrimitivesVertexStartVertexCount(3, 0, 3); e.endEncoding;
  }
  // One frame of the film into `this.out` (or `target`, a texture of the same size).
  draw(film, index, target) {
    const t = index / film.fps, s = film.state(t);
    for (const name of ['under', 'over']) { const g = this.g[name]; g.begin(); film.paint(g, name, t); g.end(); }
    const frame = this.data([this.w, this.h, this.k, this.samples, index % 4096, s.exposure, s.bloom, s.grain, s.glow[0], s.glow[1], s.glow[2], s.glow[3], s.fade, s.vignette, s.views.length, t]);
    const views = []; for (const v of s.views) views.push(...v.rect, v.radius, v.scale, v.opacity === undefined ? 1 : v.opacity, v.set || 0, v.x, v.y, v.k, v.focal || film.focal, v.ambient, v.spill, v.way || 0, v.plaster, v.at[0], v.at[1], 0, 0, ...(v.drift || [0, 0, 0]), 0);
    if (!views.length) for (let i = 0; i < 24; i++) views.push(0);
    const vb = this.data(views), lb = this.data(s.lights);
    const c = this.queue.commandBuffer;
    if (this.hdr) this.pass(c, 'wallHDR', [this.wallTex, this.moreTex], [], [frame, vb, lb]); else this.pass(c, 'wall', this.wallTex, [], [frame, vb, lb]);
    const size = t => this.data([+t.width, +t.height]);
    let from = this.wallTex;
    this.chain.forEach(to => { this.pass(c, 'down', to, [from], [size(to)]); from = to; });
    const n = this.chain.length, keep = this.data([s.spread]);
    for (let i = n - 2; i >= 0; i--) this.pass(c, 'up', this.back[i], [i === n - 2 ? this.chain[n - 1] : this.back[i + 1], this.chain[i]], [size(this.back[i]), keep]);
    const layers = [this.wallTex, this.back[0], this.under.texture, this.over.texture]; this.pass(c, this.hdr ? 'finishHDR' : 'finish', target || this.out.texture, this.hdr ? layers.concat(this.moreTex) : layers, [frame]);
    c.commit; c.waitUntilCompleted;
    if (+c.status !== 4) throw new Error('GPU: status ' + c.status + ' ' + (c.error.isNil() ? '' : ObjC.unwrap(c.error.description)));
  }
  png(file) {
    const ctx = $.CGBitmapContextCreate(this.out.buffer.contents, this.w, this.h, 8, this.w * 4, rgb, 5 /* noneSkipLast */);
    const image = $.CGBitmapContextCreateImage(ctx), url = $.NSURL.fileURLWithPath($(file));
    const dest = $.CGImageDestinationCreateWithURL(url, $('public.png'), 1, $());
    $.CGImageDestinationAddImage(dest, image, $());
    if (!$.CGImageDestinationFinalize(dest)) throw new Error('cannot write ' + file);
  }
}

// MARK: - Film files

// AVFoundation's classes, by name (the bridge does not list them).
const AV = name => { if (!AV.loaded) { $.NSBundle.bundleWithPath('/System/Library/Frameworks/AVFoundation.framework').load; AV.loaded = true; } const c = $.NSClassFromString(name); if (!c) throw new Error('no class ' + name); return c; };
const pause = () => $.NSThread.sleepForTimeInterval(0.002);
const fail = (what, w) => { throw new Error(what + ': ' + (w && w.error && !w.error.isNil() ? ObjC.unwrap(w.error.localizedDescription) + ' ' + ObjC.unwrap(w.error.description).slice(0, 300) : 'status ' + (w ? w.status : '?'))); };
const COLOUR = { ColorPrimaries: 'ITU_R_709_2', TransferFunction: 'ITU_R_709_2', YCbCrMatrix: 'ITU_R_709_2' };
const BGRA = 1111970369, L10R = 1815162994, X420 = 2016686640, HALF = 1380411457;
// HDR: BT.2020 primaries and matrix, the PQ curve. PQ says how many nits a pixel is, so the type stands at 203 on every screen that
// can; HLG would leave it to the screen. (README.md has the reasons and where they are written.)
const COLOUR_HDR = { ColorPrimaries: 'ITU_R_2020', TransferFunction: 'SMPTE_ST_2084_PQ', YCbCrMatrix: 'ITU_R_2020' };
// What an HDR10 file says of itself, big-endian as in HEVC's own messages: the screen it is meant for (P3's green, blue and red and D65
// in steps of 0.00002; the grade's highest light and 0.005 nits in steps of 0.0001), and the brightest pixel and brightest whole frame, in nits.
const MASTER = peak => { const v = new DataView(new ArrayBuffer(24)); [13250, 34500, 7500, 3000, 34000, 16000, 15635, 16450].forEach((x, i) => v.setUint16(2 * i, x)); v.setUint32(16, peak * 10000); v.setUint32(20, 50); return bytes(new Uint8Array(v.buffer)); };
const LIGHT = (most, frame) => { const v = new DataView(new ArrayBuffer(4)); v.setUint16(0, most); v.setUint16(2, frame); return bytes(new Uint8Array(v.buffer)); };

// Apple's software encoders, always: Sill streams on the Mac's one hardware encoder. H.264 (4K at 60 needs level 5.2); for HDR,
// `light` = [brightest pixel, brightest frame], ten-bit HEVC.
class Writer {
  constructor(file, w, h, megabits, light, peak) {
    this.hdr = !!light;
    const url = $.NSURL.fileURLWithPath($(file)); $.NSFileManager.defaultManager.removeItemAtURLError(url, $());
    this.writer = AV('AVAssetWriter').assetWriterWithURLFileTypeError(url, $('public.mpeg-4'), $());
    this.input = AV('AVAssetWriterInput').assetWriterInputWithMediaTypeOutputSettings($('vide'), $(light ? {
      AVVideoCodecKey: 'hvc1', AVVideoWidthKey: w, AVVideoHeightKey: h, AVVideoColorPropertiesKey: COLOUR_HDR,
      AVVideoCompressionPropertiesKey: { AverageBitRate: Math.round(megabits * 1e6), ProfileLevel: 'HEVC_Main10_AutoLevel', MaxKeyFrameInterval: 120, ExpectedFrameRate: 60, AllowFrameReordering: false, MasteringDisplayColorVolume: MASTER(peak), ContentLightLevelInfo: LIGHT(...light) },
      AVVideoEncoderSpecificationKey: { EncoderID: 'com.apple.videotoolbox.videoencoder.hevc.vcp', EnableHardwareAcceleratedVideoEncoder: false },
    } : {
      AVVideoCodecKey: 'avc1', AVVideoWidthKey: w, AVVideoHeightKey: h, AVVideoColorPropertiesKey: COLOUR,
      AVVideoCompressionPropertiesKey: { AverageBitRate: Math.round(megabits * 1e6), ProfileLevel: h > 1080 ? 'H264_High_5_2' : 'H264_High_4_2', H264EntropyMode: 'CABAC', MaxKeyFrameInterval: 120, ExpectedFrameRate: 60, AllowFrameReordering: false },
      AVVideoEncoderSpecificationKey: { EncoderID: 'com.apple.videotoolbox.videoencoder.h264', EnableHardwareAcceleratedVideoEncoder: false },
    }));
    this.input.expectsMediaDataInRealTime = false;
    this.adaptor = AV('AVAssetWriterInputPixelBufferAdaptor').assetWriterInputPixelBufferAdaptorWithAssetWriterInputSourcePixelBufferAttributes(this.input, $({ PixelFormatType: light ? L10R : BGRA, Width: w, Height: h, IOSurfaceProperties: {}, MetalCompatibility: true }));
    this.writer.addInput(this.input);
    if (!this.writer.startWriting) fail('cannot start writing ' + file, this.writer);
    this.writer.startSessionAtSourceTime($.CMTimeMake(0, 60)); this.count = 0;
  }
  // One frame: `body` is given a buffer to draw into.
  append(body) {
    while (!this.input.isReadyForMoreMediaData) { if (+this.writer.status !== 1) fail('the writer stopped', this.writer); pause(); }
    const ref = Ref(), st = $.CVPixelBufferPoolCreatePixelBuffer(null, this.adaptor.pixelBufferPool, ref);
    if (st !== 0) throw new Error('no pixel buffer: ' + st);
    if (this.hdr) for (const [k, v] of [['ColorPrimaries', 'ColorPrimaries'], ['TransferFunction', 'TransferFunction'], ['YCbCrMatrix', 'YCbCrMatrix']]) $.CVBufferSetAttachment(ref[0], $('CVImageBuffer' + k), $(COLOUR_HDR[v]), 1);
    body(ref[0]);
    if (!this.adaptor.appendPixelBufferWithPresentationTime(ref[0], $.CMTimeMake(this.count, 60))) fail('frame ' + this.count, this.writer);
    $.CVPixelBufferRelease(ref[0]); this.count++;
  }
  close() { this.input.markAsFinished; if (!this.writer.finishWriting) fail('cannot finish', this.writer); }
}

const asset = file => AV('AVURLAsset').URLAssetWithURLOptions($.NSURL.fileURLWithPath($(file)), $({ AVURLAssetPreferPreciseDurationAndTimingKey: true }));
const track = (a, kind) => { const t = a.tracksWithMediaType($(kind)); return +t.count ? t.objectAtIndex(0) : null; };
const seconds = t => +$.CMTimeGetSeconds(t);
// The samples of a track, one after another: a function that returns the next, [sample, seconds], or null. A sample is good until the
// next one is asked for: the bridge never gives back what a `copy…` call hands it, so it is done here. (Left alone, every decoded frame
// of a film stayed in the decoder, 24 MB each in HDR at 4K: 88 GB of a 99-second film, and the disk full of swap.)
function samples(a, t, settings, range) {
  const reader = AV('AVAssetReader').assetReaderWithAssetError(a, $()), out = AV('AVAssetReaderTrackOutput').assetReaderTrackOutputWithTrackOutputSettings(t, settings ? $(settings) : $());
  out.alwaysCopiesSampleData = false; if (range) reader.timeRange = range; reader.addOutput(out); if (!reader.startReading) fail('cannot read', reader);
  let held = null; const done = () => { if (held) $.CFRelease(held); held = null; };
  return () => {
    while (true) {
      done(); const b = out.copyNextSampleBuffer, at = seconds($.CMSampleBufferGetPresentationTimeStamp(b));
      if (isNaN(at)) { if (+reader.status === 1) continue; if (+reader.status !== 2) fail('reading stopped', reader); return null; }
      held = b; if (+$.CMSampleBufferGetNumSamples(b) > 0) return [b, at];
    }
  };
}
// Pieces of film, one after another as they are, with the sound under them; the index first, so it plays while it loads.
function join(pieces, sound, file, title, from) {
  const whole = AV('AVMutableComposition').composition, t = whole.addMutableTrackWithMediaTypePreferredTrackID($('vide'), 0); let at = $.CMTimeMake(0, 60);
  for (const p of pieces) { const a = asset(p), v = track(a, 'vide'); if (!v) throw new Error('no picture in ' + p); if (!t.insertTimeRangeOfTrackAtTimeError($.CMTimeRangeMake($.CMTimeMake(0, 60), a.duration), v, at, $())) throw new Error('cannot join ' + p); at = $.CMTimeAdd(at, a.duration); }
  const url = $.NSURL.fileURLWithPath($(file)); $.NSFileManager.defaultManager.removeItemAtURLError(url, $());
  const w = AV('AVAssetWriter').assetWriterWithURLFileTypeError(url, $('public.mpeg-4'), $()); w.shouldOptimizeForNetworkUse = true;
  if (title) { const m = AV('AVMutableMetadataItem').metadataItem; m.identifier = $('comn/title'); m.value = $(title); w.metadata = $([m]); }
  const v = AV('AVAssetWriterInput').assetWriterInputWithMediaTypeOutputSettingsSourceFormatHint($('vide'), $(), t.formatDescriptions.objectAtIndex(0)); v.expectsMediaDataInRealTime = false; w.addInput(v);
  const heard = asset(sound), s = AV('AVAssetWriterInput').assetWriterInputWithMediaTypeOutputSettings($('soun'), $({ AVFormatIDKey: 1633772320, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256000 })); s.expectsMediaDataInRealTime = false; w.addInput(s);
  if (!w.startWriting) fail('cannot start ' + file, w); w.startSessionAtSourceTime($.CMTimeMake(0, 60));
  const nextV = samples(whole, t, null), nextS = samples(heard, track(heard, 'soun'), { AVFormatIDKey: 1819304813, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false }, from ? $.CMTimeRangeMake($.CMTimeMake(Math.round(from * 48000), 48000), at) : null);
  let a = nextV(), b = nextS(), frames = 0;
  while (a || b) {
    let moved = false;
    if (a && v.isReadyForMoreMediaData) { if (!v.appendSampleBuffer(a[0])) fail('picture ' + frames, w); frames++; a = nextV(); if (!a) v.markAsFinished; moved = true; }
    if (b && s.isReadyForMoreMediaData) { if (!s.appendSampleBuffer(b[0])) fail('sound', w); b = nextS(); if (!b) s.markAsFinished; moved = true; }
    if (!moved) { if (+w.status !== 1) fail('the writer stopped', w); pause(); }
  }
  w.endSessionAtSourceTime(at); if (!w.finishWriting) fail('cannot finish', w); tidy(file); return frames;
}
// The writer's own temporary copy, which it can leave beside the file.
function tidy(file) {
  const m = $.NSFileManager.defaultManager, dir = $(file).stringByDeletingLastPathComponent, name = ObjC.unwrap($(file).lastPathComponent), list = ObjC.deepUnwrap(m.contentsOfDirectoryAtPathError(dir, $())) || [];
  list.filter(f => f.startsWith(name + '.sb-')).forEach(f => m.removeItemAtPathError(dir.stringByAppendingPathComponent($(f)), $()));
}
const size = f => +$.NSFileManager.defaultManager.attributesOfItemAtPathError($(f), $()).objectForKey('NSFileSize').js;
function save(image, file, quality) {
  const url = $.NSURL.fileURLWithPath($(file)), jpg = /jpe?g$/.test(file), d = $.CGImageDestinationCreateWithURL(url, $(jpg ? 'public.jpeg' : 'public.png'), 1, $());
  $.CGImageDestinationAddImage(d, image, jpg ? $({ kCGImageDestinationLossyCompressionQuality: quality || 0.92 }) : $()); if (!$.CGImageDestinationFinalize(d)) throw new Error('cannot write ' + file);
}
// Frames of a finished film, as it plays.
function grab(file, times, each) {
  const g = AV('AVAssetImageGenerator').assetImageGeneratorWithAsset(asset(file)), zero = $.CMTimeMake(0, 600); g.requestedTimeToleranceBefore = zero; g.requestedTimeToleranceAfter = zero;
  for (const t of times) { const e = Ref(), im = g.copyCGImageAtTimeActualTimeError($.CMTimeMake(Math.round(t * 600), 600), null, e); each(im, t); }
}

// MARK: - Looking at frames, for the checks

// Core Image without a colour space: a picture's code values as they are, never converted.
const plainly = () => plainly.context || (plainly.context = $.CIContext.contextWithOptions($({ working_color_space: $.NSNull.null, output_color_space: $.NSNull.null }))), asItIs = () => $({ CIImageColorSpace: $.NSNull.null });
// Bytes the other way round: `n` bytes of an NSMutableData.
function unpack(data, n) {
  const s = ObjC.unwrap(data.base64EncodedStringWithOptions(0)), raw = new Uint8Array(n); let w = 0;
  for (let i = 0; i < s.length && w < n; i += 4) { const x = (B64.indexOf(s[i]) << 18) | (B64.indexOf(s[i + 1]) << 12) | ((B64.indexOf(s[i + 2]) & 63) << 6) | (B64.indexOf(s[i + 3]) & 63); raw[w++] = (x >> 16) & 255; if (w < n) raw[w++] = (x >> 8) & 255; if (w < n) raw[w++] = x & 255; }
  return raw;
}
// What a track says its pictures are: { ColorPrimaries, TransferFunction, YCbCrMatrix, codec, bits, … }.
function described(t) { const d = t.formatDescriptions.objectAtIndex(0), all = ObjC.castRefToObject($.CMFormatDescriptionGetExtensions(d)), get = k => { const v = all.objectForKey($(k)); return v.isNil() ? null : v; }; return { get, transfer: (v => v ? v.js : null)(get('CVImageBufferTransferFunction')), primaries: (v => v ? v.js : null)(get('CVImageBufferColorPrimaries')), matrix: (v => v ? v.js : null)(get('CVImageBufferYCbCrMatrix')) }; }
const inHDR = (file, o) => file === 'drawn' ? !!o.hdr : described(track(asset(file), 'vide')).transfer === 'SMPTE_ST_2084_PQ';
// HDR frames turned into the levels an ordinary picture would have (white 1, a bright window over 2), so that one check, with its one
// limit, serves both; or, `what` 1, into the light itself. (wall.metal, `seenAs`)
class Reading {
  constructor(name, w, h) {
    this.dev = $.MTLCreateSystemDefaultDevice(); this.queue = this.dev.newCommandQueue; this.w = w; this.h = h; this.name = name;
    const lib = this.dev.newLibraryWithSourceOptionsError($(read(HERE + '/wall.metal')), $(), $()), d = $.MTLRenderPipelineDescriptor.alloc.init; d.vertexFunction = lib.newFunctionWithName($('sheet')); d.fragmentFunction = lib.newFunctionWithName($(name)); d.colorAttachments.objectAtIndexedSubscript(0).pixelFormat = 115;
    this.pipe = { [name]: this.dev.newRenderPipelineStateWithDescriptorError(d, $()) };
    const ref = Ref(); if ($.CVPixelBufferCreate(null, w, h, HALF, $({ IOSurfaceProperties: {}, MetalCompatibility: true }), ref) !== 0) throw new Error('no pixel buffer');
    this.buffer = ref[0]; this.target = this.plane(this.buffer, 0, 115, w, h);
  }
  plane(buffer, i, format, w, h) { const d = $.MTLTextureDescriptor.texture2DDescriptorWithPixelFormatWidthHeightMipmapped(format, w, h, false); d.usage = 5; d.storageMode = 0; return this.dev.newTextureWithDescriptorIosurfacePlane(d, $.CVPixelBufferGetIOSurface(buffer), i); }
  data(floats) { return Stage.prototype.data.call(this, floats); }
  picture(textures, what) {
    const c = this.queue.commandBuffer; Stage.prototype.pass.call(this, c, this.name, this.target, textures, [this.data([what || 0])]); c.commit; c.waitUntilCompleted; if (+c.status !== 4) throw new Error('GPU: status ' + c.status);
    return $.CIImage.imageWithCVPixelBufferOptions(this.buffer, asItIs());
  }
}
// What a process holds, in GB, as Activity Monitor counts it (its physical footprint, compressed and swapped pages too).
function holds(pid) { const m = $.NSMutableData.dataWithLength(256); return $.proc_pid_rusage(pid, 0, m.mutableBytes) === 0 ? Number(new DataView(unpack(m, 96).buffer).getBigUint64(72, true)) / 1073741824 : 0; }
// Apple's decoder runs in a process of its own, one for each program that decodes: all there are now.
function decoders() {
  const m = $.NSMutableData.dataWithLength(65536), n = $.proc_listallpids(m.mutableBytes, 65536), all = new Int32Array(unpack(m, 4 * n).buffer), out = [];
  for (const pid of all) { const s = $.NSMutableData.dataWithLength(64); if ($.proc_name(pid, s.mutableBytes, 64) > 0 && /^VTDecoderXPC/.test(String.fromCharCode(...unpack(s, 16)))) out.push(pid); } return out;
}
// Every 60th frame read from a file: a check that has come to hold too much stops with a sentence, instead of filling the disk with swap.
// `--most-memory` GB (8), this process and its decoder together; `--least-disk` MiB free (14000).
// `open` starts the reading, so that the decoder it brings up is told from those that were there.
function watched(open, o) {
  const before = watched.before || (watched.before = decoders()), next = open(), most = +(o['most-memory'] || 8), least = +(o['least-disk'] || 14000); let n = 0;
  return () => {
    if (++n % 60 === 0) {
      const all = holds($.NSProcessInfo.processInfo.processIdentifier) + decoders().filter(p => !before.includes(p)).reduce((s, p) => s + holds(p), 0), free = +$.NSFileManager.defaultManager.attributesOfFileSystemForPathError($('/'), $()).objectForKey($('NSFileSystemFreeSize')).js / 1048576;
      watched.peak = Math.max(watched.peak || 0, all); const why = all > most ? 'it holds ' + all.toFixed(1) + ' GB of memory with its decoder, and ' + most + ' is the most it may' : free < least ? 'only ' + free.toFixed(0) + ' MiB of the disk are free, and ' + least + ' is the least' : null;
      if (why) throw new Error('this check stopped itself after ' + n + ' frames, so the rest was not looked at: ' + why);
    }
    return next();
  };
}
// The film's frames from `first` on, `count` of them, one after another as pictures for Core Image: out of a finished file (whose
// first frame is the film's frame --start; each picture is good until the next one is asked for), or, when the file is called `drawn`, as they are drawn now, before anything is encoded.
function frames(file, film, o, first, count, what) {
  const hdr = inHDR(file, o);
  if (file === 'drawn') {
    const stage = frames.stage || (frames.stage = new Stage(+(o.scale || 1), +(o.samples || 16), 80, hdr && graded(o))), ref = Ref();
    if (!frames.buffer) { if ($.CVPixelBufferCreate(null, stage.w, stage.h, hdr ? L10R : BGRA, $({ IOSurfaceProperties: {}, MetalCompatibility: true }), ref) !== 0) throw new Error('no pixel buffer'); frames.buffer = ref[0]; frames.target = stage.surface($.CVPixelBufferGetIOSurface(ref[0])); if (hdr) frames.reading = new Reading('readDrawn', stage.w, stage.h); }
    let i = first; return () => { if (i >= first + count) return null; stage.draw(film, i, frames.target); i += frames.every || 1; return hdr ? frames.reading.picture([frames.reading.plane(frames.buffer, 0, BGR10, stage.w, stage.h)], what) : $.CIImage.imageWithCVPixelBufferOptions(frames.buffer, asItIs()); };
  }
  const a = asset(file), start = +(o.start || 0), t = track(a, 'vide'), next = watched(() => samples(a, t, hdr ? { PixelFormatType: X420, IOSurfaceProperties: {}, MetalCompatibility: true } : { PixelFormatType: BGRA }, $.CMTimeRangeMake($.CMTimeMake(first - start, 60), $.CMTimeMake(count, 60))), o);
  if (hdr) { const w = +t.naturalSize.width, h = +t.naturalSize.height, r = new Reading('readFile', w, h); return () => { const q = next(); if (!q) return null; const b = $.CMSampleBufferGetImageBuffer(q[0]); return r.picture([r.plane(b, 0, 20, w, h), r.plane(b, 1, 60, w / 2, h / 2)], what); }; }
  return () => { const q = next(); return q ? $.CIImage.imageWithCVPixelBufferOptions($.CMSampleBufferGetImageBuffer(q[0]), asItIs()) : null; };
}
// How large they are, and which of the film's frames there are: [pixels to a point, first, how many].
function extent(file, film, o) {
  const start = +(o.start || 0); if (file === 'drawn') return [+(o.scale || 1), start, Math.min(film.frames, +(o.to || film.frames)) - start];
  const a = asset(file); return [track(a, 'vide').naturalSize.width / 1920, start, Math.round(seconds(a.duration) * 60)];
}
// The average colour of a part of a picture (left, top, width, height in the frame's points), red, green and blue, 0 to 1.
function average(im, k, x, y, w, h) {
  const q = $.CIFilter.filterWithName($('CIAreaAverage')), m = $.NSMutableData.dataWithLength(16), high = im.extent.size.height;
  q.setValueForKey(im, $('inputImage')); q.setValueForKey($.CIVector.vectorWithCGRect($.CGRectMake(x * k, high - (y + h) * k, w * k, h * k)), $('inputExtent'));
  plainly().renderToBitmapRowBytesBoundsFormatColorSpace(q.valueForKey($('outputImage')), m.mutableBytes, 16, $.CGRectMake(0, 0, 1, 1), $.kCIFormatRGBAf, null); return Array.from(new Float32Array(unpack(m, 16).buffer)).slice(0, 3);
}
// The year, just before it goes out: every one of its windows is lit, and with the blue ending the ones that are blue are the strokes' own.
function yearIsRight(file, film, o) {
  const [k, start, long] = extent(file, film, o), i = Math.round((film.S.fade - 0.2) * 60); if (i < start || i >= start + long) return null;
  const im = frames(file, film, o, i, 1)(), P = film.party, w = P.PANE.w * 0.8, h = P.PANE.h * 0.8; let blue = 0; const bad = [];
  for (const s of P.spots) { const [r, g, b] = average(im, k, s.x - w / 2, s.y - h / 2, w, h), want = film.strokes ? film.strokes.some(q => q.has(s.c)) : null; if (b > r) blue++; if (Math.max(r, g, b) < 0.25 || (want !== null && want !== (b > r))) bad.push('column ' + s.c.col + ', row ' + s.c.row); }
  if (bad.length) throw new Error('the year is not as it should be at ' + (i / 60).toFixed(2) + ' s: ' + bad.join('; ')); return '  the year: ' + P.spots.length + ' windows lit' + (film.strokes ? ', ' + blue + ' of them blue, in ' + film.strokes.length + ' strokes' : '');
}

// MARK: - Commands

function options(argv) {
  const o = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    const m = /^--([a-z0-9-]+)(?:=(.*))?$/.exec(argv[i]);
    if (!m) o._.push(argv[i]); else o[m[1]] = m[2] !== undefined ? m[2] : (i + 1 < argv.length && !/^--/.test(argv[i + 1]) ? argv[++i] : true);
  }
  return o;
}
const facts = o => JSON.parse(read(o.facts));
function makeFilm(o) {
  const facts = JSON.parse(read(o.facts)), words = JSON.parse(read(o.words || HERE + '/words.json'));
  return load('film.js', 'makeFilm')(facts, words, { stats: o.stats, days: o.days, names: o.names, credits: o.credits, without: o.without, ending: o.ending, party: load('party.js', 'makeParty'), measure: (s, f) => shape(s, f.size, f.weight, f.tracking || 0, f.mono).width, devices: load('devices.js', 'makeDevices')(), marks: load('marks.js', 'makeMarks')(read(exists(HERE + '/app-store-badge.svg') ? HERE + '/app-store-badge.svg' : HERE + '/../../site/app-store-badge.svg')) });
}

function run(argv) {
  const o = options(argv), command = o._.shift();
  if (command === 'stills') {                       // stills <dir> <seconds>… --facts f.json [--scale 2] [--samples 16]
    const film = makeFilm(o), stage = new Stage(+(o.scale || 1), +(o.samples || 16)), dir = o._.shift();
    mkdirs(dir);
    for (const t of o._) {
      const t0 = Date.now(), i = Math.round(+t * film.fps); stage.draw(film, i); const ms = Date.now() - t0;
      const file = dir + '/' + (o.prefix || 'still') + '-' + (+t).toFixed(2).padStart(6, '0') + '.png'; stage.png(file); say(file + '  ' + ms + ' ms');
    }
    return;
  }
  if (command === 'render') {                       // render <file.mp4> --from <frame> --to <frame> --facts f.json [--scale 2] [--samples 16] [--rate 68] [--hdr] [--light 1000,120] [--hdr-rest 643] [--hdr-peak 1000] [--hdr-spread 1] [--hdr-grade distinct]
    const film = makeFilm(o), scale = +(o.scale || 1), stage = new Stage(scale, +(o.samples || 16), 80 /* BGRA8 */, o.hdr && graded(o)), file = o._.shift();
    // Two hundred windows in the air take more to encode than a dark wall, and so do fifty names that come and go together:
    // the pieces with confetti, and those with the thanks, get a larger share. (At the small copy's plain rate the names left in steps.)
    const from = +(o.from || 0), to = Math.min(film.frames, +(o.to || film.frames)), lively = to / 60 > film.S.pop && from / 60 < film.S.tease + 1.5, crowded = to / 60 > film.S.list && from / 60 < film.S.leave + 1.5, w = o.hdr ? new Writer(file, stage.w, stage.h, +(o.rate || (scale > 1 ? 66 : 20)) * (lively ? 1.28 : crowded ? 1.15 : 1), String(o.light || graded(o).peak + ',200').split(',').map(Number), graded(o).peak) : new Writer(file, stage.w, stage.h, +(o.rate || (scale > 1 ? 68 : 24)) * (lively ? (scale > 1 ? 1.4 : 2.6) : crowded ? (scale > 1 ? 1.2 : 2.6) : 1)), t0 = Date.now(), targets = {};
    for (let i = from; i < to; i++) {
      w.append(buffer => { const s = $.CVPixelBufferGetIOSurface(buffer), id = $.IOSurfaceGetID(s); stage.draw(film, i, targets[id] || (targets[id] = stage.surface(s))); });
      if ((i - from + 1) % 60 === 0) say('  ' + (i + 1) + '/' + to + '  ' + ((i - from + 1) / (Date.now() - t0) * 1000).toFixed(1) + ' fps');
    }
    w.close(); say('render: frames ' + from + ' to ' + to + ' in ' + ((Date.now() - t0) / 1000).toFixed(1) + ' s, ' + Object.keys(targets).length + ' buffers, ' + file); return;
  }
  if (command === 'join') {                         // join <out.mp4> <sound.wav> <piece.mp4>… [--title "…"] [--sound-from <seconds>]
    const file = o._.shift(), sound = o._.shift(), t0 = Date.now(), n = join(o._, sound, file, o.title, +(o['sound-from'] || 0)); say('join: ' + n + ' frames, ' + (size(file) / 1e6).toFixed(1) + ' MB in ' + ((Date.now() - t0) / 1000).toFixed(1) + ' s, ' + file); return;
  }
  if (command === 'grab') {                         // grab <film.mp4> <dir> <seconds>… : stills out of the finished file
    const film = o._.shift(), dir = o._.shift(); mkdirs(dir); grab(film, o._.map(Number), (im, t) => { const f = dir + '/' + (o.prefix || 'film') + '-' + t.toFixed(2).padStart(6, '0') + '.' + (o.type || 'png'); save(im, f); say(f); }); return;
  }
  if (command === 'verify') {                       // verify <film.mp4> --facts f.json [--start <a clip's first frame> --to <its last>] : what the file really holds
    const f = o._.shift(), a = asset(f), v = track(a, 'vide'), s = track(a, 'soun'), film = makeFilm(o), d = v.naturalSize, long = Math.min(film.frames, +(o.to || film.frames)) - +(o.start || 0), bad = [];
    let n = 0, last = null, step = [9, 0], keys = 0; const next = samples(a, v, null); let q; while ((q = next())) { if (last !== null) { step[0] = Math.min(step[0], q[1] - last); step[1] = Math.max(step[1], q[1] - last); } last = q[1]; n++; }
    say('  ' + f.split('/').pop() + ': ' + d.width + ' × ' + d.height + ', ' + n + ' frames, ' + seconds(a.duration).toFixed(3) + ' s, ' + (+v.nominalFrameRate).toFixed(2) + ' a second, ' + (v.estimatedDataRate / 1e6).toFixed(1) + ' Mbit/s, ' + (size(f) / 1e6).toFixed(1) + ' MB, step ' + step.map(x => x.toFixed(5)).join(' to ') + ' s' + (s ? ', sound ' + (s.estimatedDataRate / 1000).toFixed(0) + ' kbit/s' : ', NO SOUND'));
    if (inHDR(f, o)) { const q = described(v), names = ['MasteringDisplayColorVolume', 'ContentLightLevelInfo'].map(k => q.get(k)); say('  HDR: ' + q.primaries + ', ' + q.transfer + ', ' + q.matrix + (names[0] ? ', made for a screen of ' + (u => ((u[16] << 24 | u[17] << 16 | u[18] << 8 | u[19]) / 10000))(unpack(names[0], 24)) + ' nits' : '') + (names[1] ? ', brightest pixel and frame ' + (u => (u[0] << 8 | u[1]) + ' and ' + (u[2] << 8 | u[3]) + ' nits')(unpack(names[1], 4)) : '')); if (q.primaries !== 'ITU_R_2020' || q.matrix !== 'ITU_R_2020') bad.push('not BT.2020'); if (!names[0] || !names[1]) bad.push('no HDR10 metadata'); }
    if (n !== long) bad.push('expected ' + long + ' frames'); if (step[1] - step[0] > 0.0002) bad.push('uneven frames'); if (!s) bad.push('no sound'); if (Math.abs(seconds(a.duration) - long / 60) > 0.05) bad.push('expected ' + (long / 60).toFixed(3) + ' s');
    if (bad.length) throw new Error('verify: ' + bad.join('; ')); const year = film.party && yearIsRight(f, film, o); if (year) say(year); say('  verify: passed (the ' + film.ending + ' ending)'); return;
  }
  if (command === 'year') { say(yearIsRight(o._.shift(), makeFilm(o), o)); return; }   // year <film.mp4|drawn> --facts f.json : the year's windows, just before they go out
  if (command === 'compare') {                      // compare <film.mp4> <seconds>… --facts f.json [--scale 2] [--start <film's first frame>] : decoded against drawn again, level for level
    const f = o._.shift(), film = makeFilm(o), q = Object.assign({}, o, { hdr: inHDR(f, o) }); let worst = 99;
    for (const at of o._.map(Number)) {
      const i = Math.round(at * 60), seen = frames(f, film, o, i, 1)(), drawn = frames('drawn', film, q, i, 1)();
      const use = (n, a) => { const q = $.CIFilter.filterWithName($(n)); for (const k in a) q.setValueForKey(a[k], $(k)); return q.valueForKey($('outputImage')); };
      const d = use('CIDifferenceBlendMode', { inputImage: seen, inputBackgroundImage: drawn }), read = im => { const m = $.NSMutableData.dataWithLength(16); plainly().renderToBitmapRowBytesBoundsFormatColorSpace(im, m.mutableBytes, 16, $.CGRectMake(0, 0, 1, 1), $.kCIFormatRGBAf, null); return new Float32Array(unpack(m, 16).buffer); };
      const box = $.CIVector.vectorWithCGRect(seen.extent), mean = read(use('CIAreaAverage', { inputImage: d, inputExtent: box })), sq = read(use('CIAreaAverage', { inputImage: use('CIMultiplyBlendMode', { inputImage: d, inputBackgroundImage: d }), inputExtent: box })), top = read(use('CIAreaMaximum', { inputImage: d, inputExtent: box }));
      const db = -10 * Math.log10(Math.max(1e-12, (sq[0] + sq[1] + sq[2]) / 3)); worst = Math.min(worst, db);
      say('  ' + at.toFixed(2) + ' s: ' + db.toFixed(1) + ' dB, off by ' + ((mean[0] + mean[1] + mean[2]) / 3 * 255).toFixed(2) + ' levels on average, ' + (Math.max(top[0], top[1], top[2]) * 255).toFixed(0) + ' at most');
    }
    say('  compare: worst ' + worst.toFixed(1) + ' dB'); return;
  }
  if (command === 'grade') { const g = graded(o); say(g.rest + ' ' + g.peak + ' ' + (g.spread || '')); return; }   // grade --hdr-grade distinct : its three numbers
  if (command === 'light') {                        // light [film.mp4] --facts f.json [--every 6] [--scale 0.5] [--start …] [--all] : how bright the HDR film gets, drawn (or every frame of a file): its brightest pixel and brightest whole frame, in nits, by the largest channel as the metadata counts them, and the brightest pixel's light
    const f = o._.shift() || 'drawn', film = makeFilm(o), [, from, long] = extent(f, film, o), to = from + long; frames.every = f === 'drawn' ? +(o.every || 6) : 1; let most = [0, 0], full = [0, 0], light = [0, 0], i = from, im;
    const next = frames(f, film, Object.assign({ scale: 0.5 }, o, { hdr: true }), from, to - from, 1);
    while ((im = next())) { const q = n => { const f = $.CIFilter.filterWithName($(n)), m = $.NSMutableData.dataWithLength(16); f.setValueForKey(im, $('inputImage')); f.setValueForKey($.CIVector.vectorWithCGRect(im.extent), $('inputExtent')); plainly().renderToBitmapRowBytesBoundsFormatColorSpace(f.valueForKey($('outputImage')), m.mutableBytes, 16, $.CGRectMake(0, 0, 1, 1), $.kCIFormatRGBAf, null); return Array.from(new Float32Array(unpack(m, 16).buffer)).map(x => x * 203); }, [a, y] = q('CIAreaMaximum'), [b] = q('CIAreaAverage'); if (y > light[0]) light = [y, i]; if (a > most[0]) most = [a, i]; if (b > full[0]) full = [b, i]; if (o.all) say((i / 60).toFixed(2) + ' ' + a.toFixed(0) + ' ' + b.toFixed(2)); i += frames.every; }
    say('  brightest pixel ' + most[0].toFixed(0) + ' nits at ' + (most[1] / 60).toFixed(2) + ' s (the brightest light ' + light[0].toFixed(0) + ' at ' + (light[1] / 60).toFixed(2) + ' s), brightest whole frame ' + full[0].toFixed(1) + ' nits at ' + (full[1] / 60).toFixed(2) + ' s'); say(Math.ceil(most[0]) + ',' + Math.ceil(full[0])); return;
  }
  if (command === 'nits') {                         // nits <film.mp4|drawn> <seconds> <day>… --facts f.json [--start …] : the light of a day's window, and of the type, in nits (an ordinary file's as an Apple screen shows it, white at 203)
    const f = o._.shift(), film = makeFilm(o), at = +o._.shift(), i = Math.round(at * 60), [k] = extent(f, film, o), im = frames(f, film, o, i, 1)(), high = im.extent.size.height;
    const read = (x, y, w, h) => { const W = Math.round(w * k), H = Math.round(h * k), m = $.NSMutableData.dataWithLength(W * H * 16); plainly().renderToBitmapRowBytesBoundsFormatColorSpace(im, m.mutableBytes, W * 16, $.CGRectMake(Math.round(x * k), high - Math.round(y * k) - H, W, H), $.kCIFormatRGBAf, null); const a = new Float32Array(unpack(m, W * H * 16).buffer), out = []; for (let i = 0; i < W * H; i++) { const c = [0, 1, 2].map(j => Math.pow(Math.max(0, a[4 * i + j]), 1.961)); out.push(203 * (0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2])); } return out.sort((p, q) => p - q); };
    const line = (what, v) => say('  ' + what + ': brightest ' + v[Math.floor(v.length * 0.995)].toFixed(0) + ' nits, average ' + (v.reduce((p, q) => p + q, 0) / v.length).toFixed(0));
    say('  ' + f.split('/').pop() + (inHDR(f, o) ? ', HDR' : ', ordinary') + ', at ' + at.toFixed(2) + ' s');
    for (const d of o._.map(Number)) { const p = film.whereIs(d, i / 60), q = facts(o).days[d - 1]; line('day ' + d + ', ' + q.commits + ' commits', read(p.x - p.w * 0.45, p.y - p.h * 0.45, p.w * 0.9, p.h * 0.9)); }
    for (const b of film.boxes(i / 60).filter(b => /^(100 days\.|More coming|[\d,]+)/.test(b[0])).slice(0, 3)) line('the type “' + b[0] + '”', read(b[1], b[2], b[3] - b[1], b[4] - b[2]));
    line('the wall, between two windows', read(...(p => [p.x + p.w * 0.60, p.y - 2 * p.h / 88, p.w * 0.14, 4 * p.h / 88])(film.whereIs(20 * 4 + 8, i / 60)))); return;
  }
  if (command === 'motion') {                       // motion <film.mp4> --facts f.json [--start <a clip's first frame>] : a window's light followed through every move, against the camera's own path
    const f = o._.shift(), film = makeFilm(o), [k, start, long] = extent(f, film, o), size = { width: 1920 * k, height: 1080 * k }, plain = plainly(); let bad = 0, seen = 0;
    const line = (image, box, name, n, flat) => {
      const q = $.CIFilter.filterWithName($(name)); q.setValueForKey(image, $('inputImage')); q.setValueForKey($.CIVector.vectorWithCGRect(box), $('inputExtent')); const out = q.valueForKey($('outputImage')), m = $.NSMutableData.dataWithLength(n * 16), e = out.extent;
      plain.renderToBitmapRowBytesBoundsFormatColorSpace(out, m.mutableBytes, flat ? n * 16 : 16, flat ? $.CGRectMake(e.origin.x, e.origin.y, n, 1) : $.CGRectMake(e.origin.x, e.origin.y, 1, n), $.kCIFormatRGBAf, null);
      const a = new Float32Array(unpack(m, n * 16).buffer), r = []; for (let i = 0; i < n; i++) r.push(a[i * 4] * 0.2126 + a[i * 4 + 1] * 0.7152 + a[i * 4 + 2] * 0.0722); return r;
    };
    const middle = r => { const low = Math.max(r[0], r[r.length - 1]); let s = 0, m = 0; r.forEach((x, i) => { const q = Math.max(0, x - low); s += q; m += q * (i + 0.5); }); return m / s; };
    for (const [what, a, b, d] of film.passages()) {
      const i0 = Math.round(a * 60), i1 = Math.round(b * 60); if (i0 < start || i1 > start + long) { if (!start && !o.start) throw new Error('the film ends before ' + what); continue; }
      const next = frames(f, film, o, i0, i1 - i0), off = []; seen++; let fast = 0, before = null, kept = 0;
      for (let i = i0; i < i1; i++) {
        const im = next(), p = film.whereIs(d, i / 60); if (before) fast = Math.max(fast, Math.hypot(p.x - before.x, p.y - before.y)); before = p;
        const hw = p.w * 0.66 * k, hh = p.h * 0.62 * k, x0 = Math.round(p.x * k - hw), y0 = Math.round(p.y * k - hh), w = Math.round(2 * hw), h = Math.round(2 * hh);
        if (x0 < 0 || y0 < 0 || x0 + w > size.width || y0 + h > size.height) { off.push(null); continue; }
        const box = $.CGRectMake(x0, size.height - y0 - h, w, h);
        // The middle of its light, as a part of the window's own size, so that what the depth adds is a slow curve.
        off.push([(x0 + middle(line(im, box, 'CIColumnAverage', w, true))) / k - p.x, p.w]); kept++;
      }
      // What is left after taking out that slow curve (a parabola through each frame's neighbours): the unevenness an eye would see.
      let worst = 0, when = 0, sum = 0, n = 0; for (let i = 3; i < off.length - 3; i++) { const w = off.slice(i - 3, i + 4); if (w.some(q => q === null)) continue; const c = w[3][0] - (-2 * w[0][0] + 3 * w[1][0] + 6 * w[2][0] + 7 * w[3][0] + 6 * w[4][0] + 3 * w[5][0] - 2 * w[6][0]) / 21; sum += c * c; n++; if (Math.abs(c) > worst) { worst = Math.abs(c); when = (i0 + i) / 60; } }
      const ok = n > 20 && worst < 0.25; if (!ok) bad++; say('  ' + what + ': ' + kept + ' frames, up to ' + fast.toFixed(1) + ' points a frame; uneven by ' + Math.sqrt(sum / Math.max(1, n)).toFixed(3) + ' points on average, ' + worst.toFixed(3) + ' at most (at ' + when.toFixed(2) + ' s)' + (ok ? '' : '  FAILED'));
    }
    if (bad) throw new Error('motion: ' + bad + ' uneven'); say('  motion: passed, ' + seen + ' passages'); return;
  }
  if (command === 'pops') {                         // pops <film.mp4> --facts f.json [--start <a clip's first frame>] [--from <frame>] [--to <frame>] : anything that comes or goes in a single frame, and no note, tap or flying piece explains
    // Every frame shrunk to 48 x 27 cells; a cell that jumps far more than in the frames either side of it. Only where the
    // camera is nearly still (a moving edge crosses cells), and not under the counters, whose digits are meant to change.
    // Confetti is meant to burst: from the cork to the end, the film is asked where every flying piece is (party.flying), and
    // only the cells those pieces cover, in that frame or the ones beside it, are let off. All the others still count.
    const f = o._.shift(), film = makeFilm(o), [k, begins, lasts] = extent(f, film, o), start = Math.max(begins, +(o.from || 0)), long = Math.min(begins + lasts, +(o.to || Infinity)) - start, next = frames(f, film, o, start, long), W = 48, H = 27, rows = [], see = k > 1 || f === 'drawn' ? 2.2 : 6, plain = plainly(), hdr = inHDR(f, o); let im;
    while ((im = next())) {
      const c = $.CIFilter.filterWithName('CILanczosScaleTransform'), m = $.NSMutableData.dataWithLength(W * H * (hdr ? 16 : 4));
      c.setValueForKey(im.imageByClampingToExtent, $('inputImage')); c.setValueForKey($(1 / (40 * k)), $('inputScale')); c.setValueForKey($(1), $('inputAspectRatio'));
      plain.renderToBitmapRowBytesBoundsFormatColorSpace(c.valueForKey($('outputImage')), m.mutableBytes, W * (hdr ? 16 : 4), $.CGRectMake(0, 0, W, H), hdr ? $.kCIFormatRGBAf : $.kCIFormatRGBA8, null);
      const raw = hdr ? new Float32Array(unpack(m, W * H * 16).buffer).map(x => x * 255) : unpack(m, W * H * 4), light = []; for (let i = 0; i < W * H; i++) light.push(raw[i * 4] * 0.2126 + raw[i * 4 + 1] * 0.7152 + raw[i * 4 + 2] * 0.0722); rows.push(light);
    }
    const S = film.S, P = film.party, meant = [film.T.first, ...film.at.slice(1), S.statsEnd, ...film.stats.map((_, i) => film.tap(i)), P.crack]; film.stats.forEach((s, i) => s.cells.forEach(c => meant.push(film.lit(i, c))));
    const spots = t => t < S.back ? (c => [[40, 260], [1880, 260], [960, 780]].map(p => [(p[0] - c.x) * c.k + 960, (p[1] - c.y) * c.k + 540]))(film.camera(t)) : (c => [[400, 100], [1500, 100], [960, 840]].map(p => [(p[0] - c.x) * c.z + 960, (p[1] - c.y) * c.z + 540]))(film.stage(t));
    const flown = t => { const out = {}; if (t < S.pop - 0.05) return out; for (const s of [-2, -1, 0, 1]) P.flying(t + s / 60).forEach(([x, y, r]) => { r += 24;                              // the shrinking filter sees a little past a cell
      for (let j = Math.floor((y - r) / 40); j <= (y + r) / 40; j++) for (let i = Math.floor((x - r) / 40); i <= (x + r) / 40; i++) out[j * W + i] = true; }); return out; };
    const odd = []; let looked = 0, let_off = 0;
    for (let i = 2; i < rows.length - 2; i++) {
      const t = (i + start) / 60, wall = t < S.back; if (t > S.fade || meant.some(e => t - e > -0.03 && t - e < 0.09)) continue;
      const A = spots(t - 1 / 60), B = spots(t); if (wall === (t - 1 / 60 < S.back) && Math.max(...A.map((p, j) => Math.hypot(p[0] - B[j][0], p[1] - B[j][1]))) > 1.2) continue;
      const off = flown(t); let worst = 0, at = 0;
      for (let c = 0; c < W * H; c++) { if (wall && Math.floor(c / W) * 40 + 20 > 930) { if (t < S.back - 0.02) continue; } if (off[c]) { let_off++; continue; } looked++; const d = Math.abs(rows[i][c] - rows[i - 1][c]) - 1.6 * Math.max(Math.abs(rows[i - 1][c] - rows[i - 2][c]), Math.abs(rows[i + 1][c] - rows[i][c])); /* a step is seen as a share of the light it is in: past an ordinary window's, an HDR one is let off in proportion */ const seenAs = hdr ? d / Math.max(1, rows[i][c] / 170) : d; if (seenAs > worst) { worst = seenAs; at = c; } }
      if (worst > see) odd.push('  a jump of ' + worst.toFixed(0) + ' levels at ' + t.toFixed(3) + ' s, near ' + ((at % W) * 40 + 20) + ', ' + (Math.floor(at / W) * 40 + 20));
    }
    odd.slice(0, 20).forEach(say); if (odd.length) throw new Error('pops: ' + odd.length + ' unexplained'); say('  pops: none in ' + rows.length + ' frames (' + (100 * let_off / (looked + let_off)).toFixed(1) + ' % of the cells looked at were let off, all under flying confetti)'); return;
  }
  if (command === 'sheet') {                        // sheet <out.png|jpg> <columns> <tile width> <picture>… : pictures side by side, to look at
    const file = o._.shift(), cols = +o._.shift(), tw = +o._.shift(), th = Math.round(tw * 9 / 16), rows = Math.ceil(o._.length / cols), W = cols * tw + (cols + 1) * 8, H = rows * (th + 22) + (rows + 1) * 8;
    const c = $.CGBitmapContextCreate(null, W, H, 8, 0, rgb, 1), g = new Canvas(null, 8, 8, 1); g.ctx = c; $.CGContextSetInterpolationQuality(c, 3); $.CGContextTranslateCTM(c, 0, H); $.CGContextScaleCTM(c, 1, -1);
    g.rect(0, 0, W, H).fill(0x202024); o._.forEach((f, i) => { const x = 8 + (i % cols) * (tw + 8), y = 8 + Math.floor(i / cols) * (th + 30); g.text(f.replace(/^.*\//, '').replace(/\.[a-z]+$/, ''), { size: 13, weight: 'medium', tracking: 0 }, x + 2, y + 14, 0xF5F5F7, 1); g.picture(f, x, y + 20, tw, th); });
    save($.CGBitmapContextCreateImage(c), file); say(file + ' ' + W + ' × ' + H); return;
  }
  if (command === 'beside') {                       // beside <dir> <name> --facts f.json [--only thumbnail|captions] : the thumbnail, the captions, the description and the title
    const dir = o._.shift(), name = o._.shift(), film = makeFilm(o), words = JSON.parse(read(o.words || HERE + '/words.json')), stage = new Stage(2, 16); mkdirs(dir);
    if (o.only !== 'captions') {
      const png = dir + '/' + name + '-thumbnail.png'; stage.draw(film.posterFilm(), 0); stage.png(png);
      const c = $.CGBitmapContextCreate(null, 1280, 720, 8, 0, rgb, 5); $.CGContextSetInterpolationQuality(c, 3); $.CGContextDrawImage(c, $.CGRectMake(0, 0, 1280, 720), picture(png).image); save($.CGBitmapContextCreateImage(c), png.replace('.png', '.jpg'), 0.93);
    }
    if (o.only === 'thumbnail') return;
    const stamp = t => { const ms = Math.round(t * 1000), p = (n, w) => String(n).padStart(w, '0'); return p(Math.floor(ms / 3600000), 2) + ':' + p(Math.floor(ms / 60000) % 60, 2) + ':' + p(Math.floor(ms / 1000) % 60, 2) + '.' + p(ms % 1000, 3); };
    const write = (f, s) => { if (!$(s).writeToFileAtomicallyEncodingError($(f), true, 4, $())) throw new Error('cannot write ' + f); say(f); };
    write(dir + '/' + name + '.vtt', 'WEBVTT\n\nNOTE ' + words['title-of-the-film'] + ': the words on screen, and the sounds that carry meaning (the film has no voice). Made by host.js from film.js.\n\n' + film.captions().map(([a, b, s], i) => (i + 1) + '\n' + stamp(a) + ' --> ' + stamp(b) + '\n' + s + '\n').join('\n'));
    if (o.only === 'captions') return;
    write(dir + '/' + name + '-description.txt', film.description()); write(dir + '/' + name + '-title.txt', words['title-of-the-film'] + '\n'); return;
  }
  if (command === 'kit') {                          // kit <dir> --facts f.json [--only words] : what ReelRenderer's publishing kit is made from: kit.json, and the thumbnails in 4K
    const dir = o._.shift(), film = makeFilm(o), words = JSON.parse(read(o.words || HERE + '/words.json')), k = words.kit; mkdirs(dir);
    if (o.only !== 'words') { const stage = new Stage(2, 16); for (const t of k.thumbnails) { stage.draw(t.look === 'poster' ? film.posterFilm() : load('looks.js', 'makeLook')(t.look, film.drawing), 0); stage.png(dir + '/' + t.id + '.png'); } }
    const facts = film.values(); delete facts.chapters; Object.keys(facts).forEach(n => { facts[n] = String(facts[n]); });
    const kit = { name: 'Sill-100-days', seconds: film.duration, facts, thumbnails: k.thumbnails.map(t => ({ id: t.id, about: t.about, picture: t.id + '.png' })), titles: k.titles, test: k.test, description: film.plainLines(), language: 'English',
      captions: film.captions().map(([from, to, text, short]) => ({ from, to, text, short })), chapters: film.chapters().map(([at, title]) => ({ at, title })), comment: k.comment };
    if (!$(JSON.stringify(kit, null, 1)).writeToFileAtomicallyEncodingError($(dir + '/kit.json'), true, 4, $())) throw new Error('cannot write ' + dir + '/kit.json'); say(dir + '/kit.json'); return;
  }
  if (command === 'words') {                        // words --facts f.json [--speed 19] [--quick 25] : is every line up long enough to read, and does no type touch other type or the wall, is every name large enough?
    // While the tune plays the words get what time it leaves: the check finds how quick a reader that asks for, and `quick` is the most it may ask.
    const film = makeFilm(o), speed = +(o.speed || 19), most = +(o.quick || 25), bad = [], hits = {}; let quick = speed; while (quick < most && film.reading(speed, quick).lines.some(l => l.up < film.S.track && l.spare <= -0.05)) quick = Math.min(most, quick + 0.1);
    const r = film.reading(speed, quick), hard = quick > speed ? film.reading(speed).lines.filter(l => l.up < film.S.track && l.spare <= -0.05) : [];
    r.lines.forEach(l => { const ok = l.spare > -0.05; if (!ok) bad.push('"' + l.text + '" is gone ' + (-l.spare).toFixed(2) + ' s too soon'); if (o.all || !ok) say('  ' + (ok ? ' ' : '!') + ' ' + l.up.toFixed(2).padStart(6) + ' to ' + l.gone.toFixed(2).padStart(6) + ' s, read by ' + l.done.toFixed(2).padStart(6) + ', ' + (l.spare >= 0 ? '+' : '') + l.spare.toFixed(2) + '  ' + l.text); });
    film.crowded.forEach(s => bad.push(s + ': they no longer fit at ' + film.LEAST + ' points, the smallest that can be read on an iPhone')); const least = k => Math.min(...film.lines.filter(l => l.kind === k).map(l => l.font.size));
    if (r.lists.length) say('  names: ' + least('name') + ' points at the least as they light, ' + least('credit') + ' in the thanks (' + film.LEAST + ' is the least that can be read)');
    r.lists.forEach(l => { say('  ' + l.head + ': ' + l.count + ' names, the first up for ' + l.first.toFixed(1) + ' s, all of them together for ' + l.whole.toFixed(1) + ' s'); if (l.whole < 2) bad.push(l.head + ' are all up for only ' + l.whole.toFixed(1) + ' s'); });
    film.lines.filter(l => l.kind === 'credit').forEach(l => { if (l.x - l.font.size * 0.86 < 76 || l.x + shape(l.text, l.font.size, l.font.weight, l.font.tracking).width > 1844) bad.push('"' + l.text + '" is too near the edge in the thanks'); });
    for (let i = 0; i < film.frames; i += 3) {
      const t = i / 60, b = film.boxes(t); for (let p = 0; p < b.length; p++) for (let q = p + 1; q < b.length; q++) if (b[p][1] < b[q][3] && b[q][1] < b[p][3] && b[p][2] < b[q][4] && b[q][2] < b[p][4]) { const k = b[p][0] + '” and “' + b[q][0]; hits[k] = hits[k] || t; }
      b.forEach(x => { if (x[1] < 24 || x[3] > 1896 || x[2] < 20 || x[4] > 1060) { if (t < film.S.track) { const k = x[0] + '” and “the edge of the frame'; hits[k] = hits[k] || t; } } if (t < film.S.back && !x[5] && x[4] < 260 && x[4] > film.wallTop(t) - 2) { const k = x[0] + '” and “the wall'; hits[k] = hits[k] || t; } });
    }
    Object.keys(hits).forEach(k => bad.push('“' + k + '” touch at ' + hits[k].toFixed(2) + ' s')); bad.forEach(b => say('  ' + b));
    if (bad.length) throw new Error('words: ' + bad.length + ' to mend'); say('  words: ' + r.lines.length + ' lines, each read to its end at ' + speed + ' characters a second' + (quick > speed ? ', up to the thanks at ' + quick.toFixed(1) + ' (at ' + speed + ', ' + hard.length + ' of them would go too soon: from ' + Math.min(...hard.map(l => l.up)).toFixed(1) + ' to ' + Math.max(...hard.map(l => l.gone)).toFixed(1) + ' s)' : '') + ' (the tightest by ' + Math.min(...r.lines.map(l => l.spare)).toFixed(2) + ' s); no type touches other type, the wall or the edge'); return;
  }
  if (command === 'beats') { say(makeFilm(o).beats().map(t => t.toFixed(4)).join(' ')); return; }
  if (command === 'about') { const film = makeFilm(o); say(JSON.stringify({ frames: film.frames, duration: film.duration, stats: film.stats.map(s => s.key), sections: film.S })); return; }
  throw new Error('unknown command ' + command + ' (README.md)');
}
