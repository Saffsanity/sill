// host.js — runs the film: osascript -l JavaScript host.js <command> …   (README.md has the commands)
//
// macOS's own script host drives Core Graphics, Metal and AVFoundation, so there is nothing to build and nothing to
// install. film.js says what a frame is, wall.metal draws the wall and finishes the pixels, and this file is the hands:
// a drawing vocabulary over Core Graphics (`Canvas`), the GPU passes (`Stage`), and the stills.
ObjC.import('Foundation'); ObjC.import('AppKit'); ObjC.import('CoreGraphics'); ObjC.import('CoreText');
ObjC.import('Metal'); ObjC.import('ImageIO'); ObjC.import('CoreVideo'); ObjC.import('CoreMedia'); ObjC.import('AVFoundation');
ObjC.bindFunction('MTLCreateSystemDefaultDevice', ['id', []]);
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

class Stage {
  constructor(scale, samples, target) {
    this.k = scale; this.w = 1920 * scale; this.h = 1080 * scale; this.samples = samples;
    this.dev = $.MTLCreateSystemDefaultDevice(); this.queue = this.dev.newCommandQueue;
    const err = Ref(), lib = this.dev.newLibraryWithSourceOptionsError($(read(HERE + '/wall.metal')), $(), err);
    if (lib.isNil()) throw new Error(ObjC.unwrap(err[0].localizedDescription));
    const F16 = 115, RGBA8 = 70, sheet = lib.newFunctionWithName($('sheet'));
    this.pipe = {};
    for (const [n, format] of [['wall', F16], ['down', F16], ['up', F16], ['finish', target || RGBA8]]) {
      const e = Ref(), d = $.MTLRenderPipelineDescriptor.alloc.init;
      d.vertexFunction = sheet; d.fragmentFunction = lib.newFunctionWithName($(n)); d.colorAttachments.objectAtIndexedSubscript(0).pixelFormat = format;
      const p = this.dev.newRenderPipelineStateWithDescriptorError(d, e);
      if (p.isNil()) throw new Error(n + ': ' + ObjC.unwrap(e[0].localizedDescription));
      this.pipe[n] = p;
    }
    this.wallTex = this.texture(this.w, this.h, F16);
    this.chain = []; this.back = [];
    for (let i = 1; i <= 6 + Math.round(Math.log2(scale)); i++) { const w = this.w >> i, h = this.h >> i; this.chain.push(this.texture(w, h, F16)); this.back.push(this.texture(w, h, F16)); }
    this.under = this.layer(RGBA8); this.over = this.layer(RGBA8); this.out = this.layer(RGBA8);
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
  data(floats) { const d = bytes(new Float32Array(floats)); return this.dev.newBufferWithBytesLengthOptions(d.bytes, d.length, 0); }
  pass(commands, name, to, textures, buffers) {
    const d = $.MTLRenderPassDescriptor.renderPassDescriptor, a = d.colorAttachments.objectAtIndexedSubscript(0);
    a.texture = to; a.loadAction = 0; a.storeAction = 1;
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
    const views = []; for (const v of s.views) views.push(...v.rect, v.radius, v.scale, v.opacity === undefined ? 1 : v.opacity, v.set || 0, v.x, v.y, v.k, v.focal || film.focal, v.ambient, v.spill, 0, v.plaster, v.at[0], v.at[1], 0, 0);
    if (!views.length) for (let i = 0; i < 20; i++) views.push(0);
    const vb = this.data(views), lb = this.data(s.lights);
    const c = this.queue.commandBuffer;
    this.pass(c, 'wall', this.wallTex, [], [frame, vb, lb]);
    const size = t => this.data([+t.width, +t.height]);
    let from = this.wallTex;
    this.chain.forEach(to => { this.pass(c, 'down', to, [from], [size(to)]); from = to; });
    const n = this.chain.length, keep = this.data([s.spread]);
    for (let i = n - 2; i >= 0; i--) this.pass(c, 'up', this.back[i], [i === n - 2 ? this.chain[n - 1] : this.back[i + 1], this.chain[i]], [size(this.back[i]), keep]);
    this.pass(c, 'finish', target || this.out.texture, [this.wallTex, this.back[0], this.under.texture, this.over.texture], [frame]);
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

// MARK: - Commands

function options(argv) {
  const o = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    const m = /^--([a-z0-9-]+)(?:=(.*))?$/.exec(argv[i]);
    if (!m) o._.push(argv[i]); else o[m[1]] = m[2] !== undefined ? m[2] : (i + 1 < argv.length && !/^--/.test(argv[i + 1]) ? argv[++i] : true);
  }
  return o;
}
function makeFilm(o) {
  const facts = JSON.parse(read(o.facts)), words = JSON.parse(read(o.words || HERE + '/words.json'));
  return load('film.js', 'makeFilm')(facts, words, { stats: o.stats, names: o.names, measure: (s, f) => shape(s, f.size, f.weight, f.tracking || 0, f.mono).width, devices: load('devices.js', 'makeDevices')(), marks: load('marks.js', 'makeMarks')(read(HERE + '/../../site/app-store-badge.svg')) });
}

function run(argv) {
  const o = options(argv), command = o._.shift();
  if (command === 'stills') {                       // stills <dir> <seconds>… --facts f.json [--scale 2] [--samples 16]
    const film = makeFilm(o), stage = new Stage(+(o.scale || 1), +(o.samples || 16)), dir = o._.shift();
    mkdirs(dir);
    for (const t of o._) {
      const t0 = Date.now(), i = Math.round(+t * film.fps); stage.draw(film, i); const ms = Date.now() - t0;
      const file = dir + '/' + (o.prefix || 'still') + '-' + (+t).toFixed(2).padStart(5, '0') + '.png'; stage.png(file); say(file + '  ' + ms + ' ms');
    }
    return;
  }
  throw new Error('unknown command ' + command + ' (README.md)');
}
