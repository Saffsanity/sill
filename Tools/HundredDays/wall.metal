// wall.metal — the wall of 100 windows, and the finish that turns a frame's layers into pixels.
//
// The wall is a small scene, ray-traced per sample: a dark plaster plane, 20 × 5 openings with a frame, a reveal, panes
// with a cross of glazing bars, a room behind with one lamp, and a sill under each. The camera is a real one in front of
// it (centre, distance, focal length), so a move closer shows the depth of the openings and nothing snaps to pixels:
// every edge is found by the rays, and `samples` of them per pixel make it smooth.
//
// Units are the drawing's points: at rest (k = 1) a wall unit is a point of the 1920 × 1080 frame. The compositing is in
// display space (sRGB), as the other films'; the light is linear until the tone curve.
#include <metal_stdlib>
using namespace metal;

constant int COLS = 20, ROWS = 5;
constant float2 ORIGIN = float2(140, 216);          // the first window's top left
constant float2 PITCH = float2(83, 126);
constant float2 WIN = float2(62, 88);
constant float DEPTH = 9;                            // the reveal
constant float SILL_OUT = 10;                        // how far a sill stands out
constant float2 SILL_PAD = float2(6, 3);
constant float SILL_H = 5;
constant float BAR = 1.7;                            // half a glazing bar

struct Frame {
    float4 size;      // width, height in pixels; pixels per point; samples per pixel
    float4 seed;      // frame number; exposure; bloom; grain
    float4 glow;      // the stage's glow: x, y, radius, strength (points)
    float4 fade;      // whole-frame fade; vignette; viewports; time
};
struct View {
    float4 rect;      // where the picture is on the frame, points
    float4 shape;     // corner radius; points of the frame per wall unit at k = 1; opacity; which set of lights
    float4 camera;    // centre x, y; zoom k; focal length in points
    float4 mood;      // ambient; light; how a passing day looks (`passing`); plaster
    float4 middle;    // where the middle of the wall's own 1920 × 1080 picture is on the frame, points
    float4 drift;     // how far the camera goes while the shutter is open: x, y, the zoom's logarithm
};
struct Light { float4 a, b; };   // a: brightness; 0 warm … 1 blue; the sill's light; 0 a window … 1 a dashed outline
                                 // b: who stands in the room (`standing`); the white glow of the day going by; 1 while the day
                                 //    is still to come; how far across the glass the passing light is

// A proper integer hash (PCG's three-word mix): a quicker one of fractions left streaks along the rows of the grain.
static float random(int2 at, uint s) {
    uint3 v = uint3(uint2(at + 32768), s) * 1664525u + 1013904223u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y; v ^= v >> 16u; v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    return float(v.x >> 8) / 16777216.0;
}
static float hash(float2 p) { return random(int2(floor(p)), 11u); }
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
}
static float box(float2 p, float2 c, float2 h, float r) { float2 q = abs(p - c) - h + r; return length(max(q, 0)) + min(max(q.x, q.y), 0.0) - r; }

constant float3 WARM = float3(1.0, 0.545, 0.235);    // FFC48A, linear
constant float3 BLUE = float3(0.300, 0.455, 1.0);    // 9BB7FF, linear: the films' accent
// A lamp's colour by its brightness: a quiet day is an ember, a busy one nearly daylight.
static float3 tint(float blue, float bright) {
    float b = clamp(bright, 0.0, 1.5);
    float3 warm = mix(float3(1.0, 0.400, 0.105), float3(1.0, 0.610, 0.310), smoothstep(0.10, 1.25, b));
    float3 cold = mix(float3(0.175, 0.330, 1.0), float3(0.400, 0.560, 1.0), smoothstep(0.10, 1.25, b));
    return mix(warm, cold, blue);
}

// A day going by: a faint white light in its window, whether anything was built or not. `u`: 0 to 1 across the glass.
// way 0: the glass glows and goes dark again; 1: the frame and its bars do; 2: a light passes behind it, on to the next.
constant float3 WHITE = float3(0.88, 0.94, 1.0);
static float3 passing(float2 u, float4 b, int way) {
    if (b.y <= 0.0005 || way == 1) return float3(0);
    float2 q = (u - float2(0.5, 0.44)) * float2(1.6, 1.25);
    float body = 0.46 + 0.54 * exp(-dot(q, q) * 2.4);
    if (way == 2) { float x = (u.x - b.w) / 0.42; body *= exp(-x * x); }
    return WHITE * b.y * body;
}

static float capsule(float2 p, float2 a, float2 b, float r) { float2 ab = b - a, ap = p - a; return length(ap - ab * clamp(dot(ap, ab) / dot(ab, ab), 0.0, 1.0)) - r; }
static float oval(float2 p, float2 c, float2 r) { float2 q = (p - c) / r; return (length(q) - 1) * min(r.x, r.y); }

// What stands in a room, as a shape against its light: a desk, and on it a Mac (the app icon's), a laptop, or, once, a cat.
// `p` from the window's top left; negative inside. `kind`: 0 nothing, 1 a Mac, 2 a laptop, 3 the cat (and its Mac).
static float standing(float2 p, float kind, float side) {
    if (kind < 0.5) return 1e3;
    float desk = p.y - 77.5;                                                    // positive below it
    float d = -desk;                                                            // everything below the desk's edge
    float x = 31 + side * 7.5;
    if (kind < 1.5 || kind > 2.5) {
        d = min(d, box(p, float2(x, 60.6), float2(14.2, 9.7), 2.4));
        d = min(d, box(p, float2(x, 72.4), float2(1.7, 3.2), 0.3));
        d = min(d, box(p, float2(x, 76.7), float2(6.4, 1.4), 0.9));
    } else {
        float2 q = p - float2(x, 76.6);
        d = min(d, box(q, float2(0, 0.2), float2(14.5, 0.95), 0.9));
        d = min(d, box(float2(q.x, q.y), float2(0, -9.6), float2(12.2, 8.6), 1.6));
    }
    if (kind > 2.5) {
        // The cat, in the other corner, looking out.
        float2 q = p - float2(31 - side * 17.5, 77.5);
        float cat = min(oval(q, float2(0, -5.9), float2(5.5, 7.0)), capsule(q, float2(0, -6.0), float2(0, -13.0), 3.3));          // sitting: haunches and chest
        cat = min(cat, oval(q, float2(0, -15.3), float2(4.6, 3.9)));
        float2 e = float2(abs(q.x), q.y);                                                                                     // the ears: points up, their feet inside the head
        cat = min(cat, max(max(dot(e - float2(3.3, -21.7), float2(0.985, -0.174)), dot(e - float2(3.3, -21.7), float2(-0.800, -0.600))), e.y + 17.0));
        cat = min(cat, min(capsule(q, float2(3.6, -1.1), float2(8.2, -1.1), 1.0), min(capsule(q, float2(8.2, -1.1), float2(10.4, -2.2), 1.0), capsule(q, float2(10.4, -2.2), float2(11.3, -5.0), 0.95))));
        d = min(d, cat);
    }
    return d;
}

// MARK: - Light: how it is squeezed into an ordinary picture, and the days' windows on a brighter screen

static float3 curve(float3 x) {
    // A soft shoulder: straight in the shadows, bending toward white, so a busy day glows instead of clipping.
    x = max(x, 0.0);
    return x * (1 + x / 7.0) / (1 + x * 0.98);
}
static float3 encode(float3 c) { c = clamp(c, 0.0, 1.0); return select(1.055 * pow(c, 1 / 2.4) - 0.055, c * 12.92, c <= 0.0031308); }

// HDR (host.js, --hdr). The picture is the ordinary one, value for value: everything in it, white type included, is read as an Apple
// screen reads ordinary video (code value to the power 1.961) and put where its white is, at 203 nits. One thing is added: the
// lamp in a day's window is not squeezed. `beyond` is what it gives over what the ordinary picture shows of it, in the same colour
// and as a share of white. An ember has nothing to add; from there it grows faster than the light, so a day of 1 commit stays
// the ember it was (40 nits), one of 19 is at 90 (it was 69), one of 122 at 370 (130) and the busiest, 260, over three times white. No channel passes 1,000 nits:
// from three times white on the light bends toward that, and only the instant a very busy day lights up gets near it.
// A brighter grade (host.js, `graded`; a trial) sets these. MORE is added light that grows with the square of the light itself, so it goes to the
// busy days: at MORE = 1 a day of 19 commits gets 5 % more of what HDR adds to it, one of 122 gets 80 %, one of 260 gets 200 %.
#ifndef PEAK_NITS
#define PEAK_NITS 1000.0
#endif
#ifndef MORE
#define LIMIT 1000.0
#define KNEE 3.0
#define MORE 0.0
#define BEND(x) (1 - exp(-(x)))
#else
#define LIMIT PEAK_NITS
#define BEND(x) ((x) < 2 ? (x) * (1 - (x) / 4) : 1.0)      // gets all the way there, so a flash does
#endif
constant float3 LUMA = float3(0.2126, 0.7152, 0.0722);
constant float WHITE_NITS = 203, PEAK = LIMIT / WHITE_NITS, SCREEN = 1.961;
constant float3x3 TO_2020 = float3x3(float3(0.627404, 0.069097, 0.016391), float3(0.329283, 0.919540, 0.088013), float3(0.043313, 0.011362, 0.895595));
constant float3x3 FROM_2020 = float3x3(float3(1.660491, -0.124550, -0.018151), float3(-0.587641, 1.132900, -0.100579), float3(-0.072850, -0.008349, 1.118730));
static float most(float3 c) { return max(c.r, max(c.g, c.b)); }
static float3 beyond(float3 lamp) {
    float3 plain = pow(encode(curve(lamp)), SCREEN);
    float over = max(0.0, dot(lamp, LUMA) - 0.2), y = max(1e-5, dot(plain, LUMA));
    float3 c = plain * (1 + 1.5 * pow(over, 1.6) * (1 + MORE * over * over) / y);
    float m = max(1e-5, most(TO_2020 * c)), held = m > KNEE ? KNEE + (PEAK - KNEE) * BEND((m - KNEE) / (PEAK - KNEE)) : m;
    return max(c * (held / m) - plain, 0.0);
}
static float3 toPQ(float3 nits) { float3 p = pow(clamp(nits / 10000, 0.0, 1.0), 0.1593017578125); return pow((0.8359375 + 18.8515625 * p) / (1 + 18.6875 * p), 78.84375); }
static float3 fromPQ(float3 v) { float3 p = pow(max(v, 0.0), 1 / 78.84375); return 10000 * pow(max(p - 0.8359375, 0.0) / (18.8515625 - 18.6875 * p), 1 / 0.1593017578125); }

// The other way to share the light out (host.js, `--hdr-spread`): a day's light goes by what the eye tells apart, not by the lamp. PQ is made of steps
// that are just seen, so an equal way along it looks equally brighter; each doubling of a day's commits goes the same way along it, from the ember of
// one commit, which stays as it was, to RESTS at 260. SPREAD other than 1 bends that: more keeps the middle darker, less lifts it. A lamp that is
// lighting up stands above its day for an instant (film.js, `strike`), 1.315 times at the most, and at that the busiest one reaches PEAK_NITS in its
// strongest colour. `middle` is the lamp where it is brightest, `I` its level. The windows that draw a number are no days, and keep `beyond`.
#ifdef SPREAD
static float3 shared(float3 lamp, float3 middle, float I) {
    const float FAINT = 0.267, FULL = 1.42;                          // film.js, `brightness`, of 1 commit and of 260
    float3 plain = pow(encode(curve(lamp)), SCREEN), all = pow(encode(curve(middle)), SCREEN);
    float doublings = log(260 * pow((clamp(I, FAINT, FULL) - 0.17) / 1.25, 1 / 0.46)) / log(260.0);
    float3 ends = toPQ(float3(EMBER, RESTS, FLASH));
    float e = I < FULL ? mix(ends.x, ends.y, pow(clamp(doublings, 0.0, 1.0), SPREAD)) : mix(ends.y, ends.z, min(1.0, (I - FULL) / (0.315 * FULL)));
    float asked = I > FAINT ? max(0.0, fromPQ(float3(e)).x / WHITE_NITS - dot(all, LUMA)) * min(1.0, dot(lamp, LUMA) / dot(middle, LUMA)) : 0, y = max(1e-5, dot(plain, LUMA));
    float add = max(asked, 1.5 * pow(max(0.0, dot(lamp, LUMA) - 0.2), 1.6));       // never less than `beyond` gives, so an ember is the one it was
    float3 c = plain * (1 + add / y); y += add;
    float m = most(TO_2020 * c), top = 1.04 * PEAK_NITS / WHITE_NITS;      // a flash with a colour past the top goes toward white, not toward dark (4 %: what the frame's edges take off after this)
    if (m > top) c = y < top ? mix(float3(y), c, (top - y) / (m - y)) : float3(top);
    return max(c - plain, 0.0);
}
#endif


// The colour a ray meets: `p` in points of a 1920 × 1080 picture of the wall.
// `shutter`, −½ to ½: when in the frame's exposure this sample is taken, so a moving camera blurs as a real one does.
// `bright`: also find `more`, what a day's lamp gives over the ordinary picture (HDR).
static float3 wallAt(float2 p, constant View &v, constant Light *lights, float shutter, bool bright, thread float3 &more) {
    more = float3(0);
    float k = v.camera.z * exp(v.drift.z * shutter), F = v.camera.w, D = F / k;
    float2 dir = (p - float2(960, 540)) / F;          // per unit of depth
    float2 eye = v.camera.xy + v.drift.xy * shutter;
    float2 at0 = eye + dir * D;                       // on the wall
    float2 atS = eye + dir * (D - SILL_OUT);          // on the sills' fronts
    float plasterAmount = v.mood.w; int way = int(v.mood.z);

    // The sill in front, if the ray meets one.
    for (int pass = 0; pass < 2; pass++) {
        float2 q = pass == 0 ? atS : at0;
        int2 cell = int2(floor((q - ORIGIN + float2(10.5, 30)) / PITCH));
        if (any(cell < 0) || cell.x >= COLS || cell.y >= ROWS) continue;
        constant Light &l = lights[cell.y * COLS + cell.x];
        if (l.a.w > 0.5) continue;
        float ambient = v.mood.x * (1 - 0.45 * l.b.z);
        float2 o = ORIGIN + float2(cell) * PITCH;
        float x0 = o.x - SILL_PAD.x, x1 = o.x + WIN.x + SILL_PAD.x, y0 = o.y + WIN.y + SILL_PAD.y, y1 = y0 + SILL_H;
        float3 c = tint(l.a.y, l.a.x);
        if (pass == 0 && q.x >= x0 && q.x <= x1 && q.y >= y0 && q.y <= y1) {
            float edge = smoothstep(0.0, 1.2, q.y - y0);
            float ends = smoothstep(0.0, 9.0, min(q.x - x0, x1 - q.x));
            float3 stone = float3(0.0088, 0.0105, 0.0150) * (0.75 + 0.5 * (1 - edge));
            float3 lit = BLUE * l.a.z * (1.35 * (0.35 + 0.65 * ends));
            // The front's top edge catches the window's own light.
            return stone * ambient + lit + c * l.a.x * 0.10 * (1 - smoothstep(0.0, 1.6, q.y - y0));
        }
        if (pass == 1) {
            // The top (seen from above) or the underside (from below): the plane y = y0 or y1 between the front and the wall.
            float yy = dir.y > 0 ? y0 : y1;
            float z = dir.y != 0 ? (yy - eye.y) / dir.y - D : 1;       // 0 at the wall, −SILL_OUT at the front
            if (z <= 0 && z >= -SILL_OUT) {
                float x = eye.x + dir.x * (D + z);
                if (x >= x0 && x <= x1) {
                    if (dir.y > 0) {
                        float across = 1 - smoothstep(26.0, 40.0, abs(x - (o.x + WIN.x / 2)));
                        float back = 1 + z / (SILL_OUT * 1.9);          // brighter near the pane
                        return float3(0.014, 0.016, 0.022) * ambient + c * l.a.x * 0.46 * back * (0.35 + 0.65 * across) + BLUE * l.a.z * 0.10;
                    }
                    return float3(0.004, 0.005, 0.008) * ambient + BLUE * l.a.z * 0.05;
                }
            }
        }
    }

    int2 cell = int2(floor((at0 - ORIGIN + float2(10.5, 19)) / PITCH));
    bool inGrid = all(cell >= 0) && cell.x < COLS && cell.y < ROWS;
    if (inGrid) {
        constant Light &l = lights[cell.y * COLS + cell.x];
        float ambient = v.mood.x * (1 - 0.45 * l.b.z);
        float3 framed = WHITE * l.b.y * (way == 1 ? 1.0 : 0.05);                     // what the passing day puts on the frame
        float2 o = ORIGIN + float2(cell) * PITCH, mid = o + WIN / 2;
        float d0 = box(at0, mid, WIN / 2, 4);
        float seed = random(cell, 7u);
        if (l.a.w > 0.5) {
            // A day still to come: a dashed outline, nothing behind it.
            float band = abs(d0) - 1.0;
            if (band < 0) {
                float2 h = WIN / 2, q = at0 - mid; float s;
                if (abs(q.x) / h.x > abs(q.y) / h.y) s = q.x > 0 ? h.x * 2 + (q.y + h.y) : h.x * 4 + h.y * 2 + (h.y - q.y);
                else s = q.y > 0 ? h.x * 2 + h.y * 2 + (h.x - q.x) : (q.x + h.x);
                float per = (h.x + h.y) * 4, step1 = per / 24;
                if (fract(s / step1) < 0.52) return float3(0.105, 0.130, 0.190) * l.a.w;
            }
        } else if (d0 < 0) {
            float2 atG = at0 + dir * DEPTH;
            float dg = box(atG, mid, WIN / 2, 4);
            float3 c = tint(l.a.y, l.a.x); float I = l.a.x;
            if (dg >= -0.2) {
                // The reveal: the opening's own thickness, lit from inside.
                float2 n = abs(atG - mid) / (WIN / 2);
                float down = atG.y > mid.y && n.y > n.x ? 1.0 : 0.62;
                return float3(0.0074, 0.0088, 0.0135) * ambient + c * I * 0.42 * down + WHITE * l.b.y * down * (way == 1 ? 0.9 : 0.34);
            }
            float2 u = (atG - o) / WIN;
            float bx = abs(atG.x - mid.x), by = abs(atG.y - (o.y + WIN.y * 0.42));
            float rim = -dg;
            bool wood = bx < BAR || by < BAR || rim < 2.4;
            if (wood) {
                float glowIn = exp(-max(0.0, min(min(bx, by), rim)) * 0.5);
                return float3(0.0092, 0.0108, 0.0158) * ambient + c * I * (0.030 + 0.05 * (1 - glowIn)) + framed;
            }
            if (I < 0.003) {
                // A dark pane: the night in it, a shade lighter toward the top, and a slanted sheen.
                float sheen = smoothstep(0.30, 0.34, fract(u.x * 0.5 + u.y * 0.35 + 0.08)) * (1 - smoothstep(0.44, 0.48, fract(u.x * 0.5 + u.y * 0.35 + 0.08)));
                return (mix(float3(0.0056, 0.0073, 0.0122), float3(0.0026, 0.0033, 0.0056), u.y) + sheen * float3(0.0012, 0.0016, 0.0026)) * ambient + passing(u, l.b, way);
            }
            // The room: one lamp, at a depth of its own, so the light slides behind the bars as the camera moves.
            float2 lamp = o + WIN * float2(0.40 + 0.20 * seed, 0.50 + 0.10 * random(cell, 3u));
            float2 r = (at0 + dir * 58 - lamp) / float2(33, 42);
            float g = exp(-dot(r, r) * 0.5);
            float hem = 0.86 + 0.14 * smoothstep(0.0, 0.30, u.y);        // a little darker under the lintel
            float sides = 0.90 + 0.10 * smoothstep(0.0, 9.0, min(atG.x - o.x, o.x + WIN.x - atG.x));
            float hot = clamp(I - 0.55, 0.0, 1.5);
            float3 body = c * I * (0.44 + 0.86 * g) * hem * sides + passing(u, l.b, way);
            body += mix(c, mix(float3(1.0, 0.93, 0.84), float3(0.86, 0.92, 1.0), l.a.y), 0.55) * hot * 0.55 * g * g;
            // Whatever stands in the room is dark against the lamp, with the light creeping round its edge.
            float2 atR = at0 + dir * (DEPTH + 13);
            float solid = standing(atR - o, l.b.x, seed > 0.5 ? 1.0 : -1.0);
            float cover = clamp(0.5 - solid / max(0.12, 1.4 / k), 0.0, 1.0);
#ifdef SPREAD
            if (bright && l.b.x > 0.5) more = shared(body - passing(u, l.b, way), c * I * 1.30 + mix(c, mix(float3(1.0, 0.93, 0.84), float3(0.86, 0.92, 1.0), l.a.y), 0.55) * hot * 0.55, I) * (1 - cover); else
#endif
            if (bright) more = beyond(body - passing(u, l.b, way)) * (1 - cover);
            return cover > 0 ? mix(body, c * I * (0.055 + 0.10 * exp(min(solid, 0.0) * 0.55)), cover) : body;
        } else if (d0 < 2.6) {
            // The frame round the opening.
            float3 stone = float3(0.0128, 0.0152, 0.0220);
            float3 c = tint(l.a.y, l.a.x);
            return stone * ambient * (at0.y < o.y ? 1.18 : 0.92) + c * l.a.x * 0.050 * exp(-d0 * 0.55) + WHITE * l.b.y * (way == 1 ? 0.8 : 0.10);
        }
    }

    // The plaster, by the light the windows near it spill.
    float3 light = float3(0);
    int2 c0 = int2(floor((at0 - ORIGIN) / PITCH));
    // A light's reach ends, smoothly, at 118 units: two windows across, one up and down.
    for (int y = max(0, c0.y - 1); y <= min(ROWS - 1, c0.y + 1); y++)
        for (int x = max(0, c0.x - 2); x <= min(COLS - 1, c0.x + 2); x++) {
            constant Light &l = lights[y * COLS + x];
            if (l.a.w > 0.5) continue;
            float2 o = ORIGIN + float2(x, y) * PITCH;
            if (l.a.x > 0.003 || l.b.y > 0.003) {
                float d = max(0.0, box(at0, o + WIN / 2, WIN / 2, 4));
                float end = max(0.0, 1 - d / 118); end *= end;
                light += tint(l.a.y, l.a.x) * l.a.x * (0.034 * exp(-d / 9.0) + 0.022 * exp(-d / 40.0)) * end;
                light += WHITE * l.b.y * (0.070 * exp(-d / 7.0) + 0.020 * exp(-d / 30.0)) * end;
            }
            if (l.a.z > 0.003) {
                float2 q = at0 - (o + float2(WIN.x / 2, WIN.y + SILL_PAD.y + SILL_H));
                float d = length(max(abs(q) - float2(WIN.x / 2 - 6, 0), 0));
                float under = q.y > 0 ? 1.0 : 0.45;
                float end = max(0.0, 1 - d / 105); end *= end;
                light += BLUE * l.a.z * under * (0.105 * exp(-d / 6.5) + 0.036 * exp(-d / 28.0)) * end;
            }
        }
    float grain = 1;
    if (plasterAmount > 0) {
        float fine = noise(at0 * 1.15) * 0.5 + noise(at0 * 2.7) * 0.3 + noise(at0 * 0.31) * 0.55;
        grain = 1 + plasterAmount * (fine - 0.67);
    }
    // The wall keeps a trace of the night's blue, and falls away toward its ends.
    float2 far = (at0 - float2(960, 512)) / float2(1080, 620);
    float edge = exp(-dot(far, far) * 1.15);
    return float3(0.00135, 0.00175, 0.00300) * v.mood.x * edge * grain + light * grain * v.mood.y;
}

constant float2 PATTERN[16] = {
    float2(0.0625, 0.4375), float2(0.3125, 0.1875), float2(0.5625, 0.3125), float2(0.8125, 0.0625),
    float2(0.1875, 0.8125), float2(0.4375, 0.5625), float2(0.6875, 0.9375), float2(0.9375, 0.6875),
    float2(0.0000, 0.0000), float2(0.2500, 0.6250), float2(0.5000, 0.7500), float2(0.7500, 0.5000),
    float2(0.1250, 0.2500), float2(0.3750, 0.8750), float2(0.6250, 0.1250), float2(0.8750, 0.3750) };

// Every pass is one triangle over the whole target, so the host has no structure to hand over (macOS's script host cannot).
vertex float4 sheet(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? -3 : 1, 0, 1); }

// The wall, wherever a picture of it is on the frame: linear light, and how much of the pixel it covers.
static float4 wallOn(float2 at, constant Frame &f, constant View *views, constant Light *lights, bool bright, thread float3 &more) {
    uint2 id = uint2(at);
    int n = max(1, int(f.size.w));
    int count = int(f.fade.z);
    float px = 1 / f.size.z;
    float4 sum = float4(0); more = float3(0);
    for (int i = 0; i < count; i++) {
        constant View &v = views[i];
        if (v.shape.z <= 0.001) continue;
        float2 c = v.rect.xy + v.rect.zw / 2, h = v.rect.zw / 2;
        float2 p0 = (float2(id) + 0.5) * px;
        if (any(abs(p0 - c) > h + px)) continue;
        for (int s = 0; s < n; s++) {
            float2 p = (float2(id) + PATTERN[s % 16] + 0.03125) * px;
            if (box(p, c, h, v.shape.x) > 0) continue;
            float2 q = (p - v.middle.xy) / v.shape.y + float2(960, 540); float3 extra;
            sum += float4(wallAt(q, v, lights + int(v.shape.w) * 100, (float((s * 7) % n) + 0.5) / float(n) - 0.5, bright, extra), 1) * v.shape.z;
            more += extra * v.shape.z;
        }
    }
    more = any(isnan(more)) || any(isinf(more)) ? float3(0) : more / float(n);
    return any(isnan(sum)) || any(isinf(sum)) ? float4(0) : sum / float(n);    // one bad sample would blacken the bloom around it
}
fragment float4 wall(float4 at [[position]],
                     constant Frame &f [[buffer(0)]], constant View *views [[buffer(1)]], constant Light *lights [[buffer(2)]]) {
    float3 none; return wallOn(at.xy, f, views, lights, false, none);
}
struct Bright { float4 wall [[color(0)]]; float4 more [[color(1)]]; };
fragment Bright wallHDR(float4 at [[position]],
                        constant Frame &f [[buffer(0)]], constant View *views [[buffer(1)]], constant Light *lights [[buffer(2)]]) {
    float3 more; float4 c = wallOn(at.xy, f, views, lights, true, more); return { c, float4(more, 1) };
}

// MARK: - The lens's bloom: halved down a chain of textures, and added back up it

constexpr sampler smooth(coord::normalized, address::clamp_to_edge, filter::linear);

fragment float4 down(float4 at [[position]], texture2d<float> in [[texture(0)]], constant float2 &size [[buffer(0)]]) {
    float2 t = 1 / float2(in.get_width(), in.get_height()), u = at.xy / size;
    float4 a = in.sample(smooth, u) * 4;
    a += in.sample(smooth, u + t * float2(-1, -1)) + in.sample(smooth, u + t * float2(1, -1));
    a += in.sample(smooth, u + t * float2(-1, 1)) + in.sample(smooth, u + t * float2(1, 1));
    return a / 8;
}

fragment float4 up(float4 at [[position]], texture2d<float> small [[texture(0)]], texture2d<float> same [[texture(1)]],
                   constant float2 &size [[buffer(0)]], constant float &keep [[buffer(1)]]) {
    float2 t = 1 / float2(small.get_width(), small.get_height()), u = at.xy / size;
    float4 a = small.sample(smooth, u) * 4;
    a += (small.sample(smooth, u + t * float2(-1, 0)) + small.sample(smooth, u + t * float2(1, 0))
        + small.sample(smooth, u + t * float2(0, -1)) + small.sample(smooth, u + t * float2(0, 1))) * 2;
    a += small.sample(smooth, u + t * float2(-1, -1)) + small.sample(smooth, u + t * float2(1, -1))
        + small.sample(smooth, u + t * float2(-1, 1)) + small.sample(smooth, u + t * float2(1, 1));
    return same.sample(smooth, u) * (1 - keep) + a / 16 * keep;
}

// MARK: - The finish

static float tri(int2 p, uint s) { return random(p, s * 2u) + random(p, s * 2u + 1u) - 1; }

// The finished picture in display space, before it is rounded to levels. `through`: how much of the wall's light comes past what lies over it.
static float3 composed(uint2 id, texture2d<float> wall, texture2d<float> bloom, texture2d<float> under, texture2d<float> over, constant Frame &f, thread float &luma, thread float &through) {
    float2 res = f.size.xy, p = (float2(id) + 0.5) / f.size.z;         // points
    float2 u = (float2(id) + 0.5) / res;
    // The stage: black, with the films' faint blue glow.
    float3 accent = float3(0.608, 0.718, 1.0);
    float g = max(0.0, 1 - length(p - f.glow.xy) / f.glow.z);
    float3 c = accent * f.glow.w * g;
    float4 un = under.read(id);
    c = c * (1 - un.a) + un.rgb;
    float4 w = wall.read(id);
    if (w.a > 0.0005) {
        float3 halo = bloom.sample(smooth, u).rgb;
        float3 lin = w.rgb / w.a + halo * f.seed.z;
        float3 seen = encode(curve(lin * f.seed.y));
        c = mix(c, seen, w.a);
    }
    float4 ov = over.read(id);
    c = c * (1 - ov.a) + ov.rgb;
    // The vignette (18 % at the corners), the fade, the grain at the other films' cell size, and a dither of one level.
    float2 e = (p - float2(960, 540)) / length(float2(960, 540));
    c *= 1 - f.fade.y * dot(e, e);
    c *= f.fade.x;
    through = (1 - ov.a) * (1 - f.fade.y * dot(e, e)) * f.fade.x;
    luma = dot(c, float3(0.2126, 0.7152, 0.0722));
    uint now = uint(f.seed.x) * 8u + 100u;
    float n = tri(int2(floor(p)), now) * f.seed.w * 4 * luma * (1 - luma);
    return c + n;
}
static float3 dither(uint2 id, constant Frame &f) { uint now = uint(f.seed.x) * 8u + 100u; return float3(tri(int2(id), now + 1u), tri(int2(id), now + 2u), tri(int2(id), now + 3u)); }

fragment float4 finish(float4 at [[position]], texture2d<float> wall [[texture(0)]], texture2d<float> bloom [[texture(1)]],
                       texture2d<float> under [[texture(2)]], texture2d<float> over [[texture(3)]], constant Frame &f [[buffer(0)]]) {
    uint2 id = uint2(at.xy); float luma, through;
    float3 c = composed(id, wall, bloom, under, over, f, luma, through);
    float near = smoothstep(0.0, 1.0 / 255, luma);                    // true black stays black, everything else is dithered
    c += dither(id, f) * near / 255;
    return float4(clamp(c, 0.0, 1.0), 1);
}

// The same picture for HDR: BT.2020 primaries, the PQ curve, ten bits a channel. What lies over a window dims its light as it dims the window.
fragment float4 finishHDR(float4 at [[position]], texture2d<float> wall [[texture(0)]], texture2d<float> bloom [[texture(1)]],
                          texture2d<float> under [[texture(2)]], texture2d<float> over [[texture(3)]], texture2d<float> more [[texture(4)]], constant Frame &f [[buffer(0)]]) {
    uint2 id = uint2(at.xy); float luma, through;
    float3 c = composed(id, wall, bloom, under, over, f, luma, through);
    float3 light = pow(clamp(c, 0.0, 1.0), SCREEN) + more.read(id).rgb * pow(max(through, 0.0), SCREEN);
    float3 v = toPQ(clamp(TO_2020 * light * WHITE_NITS, 0.0, PEAK_NITS)), near = smoothstep(0.0, 1.0 / 255, luma);
    return float4(clamp(v + dither(id, f) * near / 1023, 0.0, 1.0), 1);
}

// MARK: - Reading an HDR picture back, for the checks

// `what` 0: the levels an ordinary picture would have (its white is 1, a window may be over 2), so one check serves both.
// `what` 1: the largest channel and the light itself, both as a share of white (MaxCLL and MaxFALL are made of the first).
static float4 seenAs(float3 pq, float what) {
    float3 wide = fromPQ(pq) / WHITE_NITS, c = max(FROM_2020 * wide, 0.0);
    return what > 0.5 ? float4(most(wide), dot(c, LUMA), 0, 1) : float4(pow(c, 1 / SCREEN), 1);
}
fragment float4 readDrawn(float4 at [[position]], texture2d<float> in [[texture(0)]], constant float &what [[buffer(0)]]) { return seenAs(in.read(uint2(at.xy)).rgb, what); }
// Out of a file: 10 bits in the top of 16, video range, BT.2020's matrix, a colour for every four pixels, sited at their left.
fragment float4 readFile(float4 at [[position]], texture2d<float> luma [[texture(0)]], texture2d<float> chroma [[texture(1)]], constant float &what [[buffer(0)]]) {
    float2 half_ = float2(chroma.get_width(), chroma.get_height()), u = (at.xy / 2 + float2(0.25, 0)) / half_;
    float y = (luma.read(uint2(at.xy)).r * 65535 / 64 - 64) / 876; float2 q = (chroma.sample(smooth, u).rg * 65535 / 64 - 512) / 896;
    return seenAs(clamp(float3(y + 1.4746 * q.y, y - 0.16455 * q.x - 0.57135 * q.y, y + 1.8814 * q.x), 0.0, 1.0), what);
}
