// Everything V2 draws. Colours are display-referred and premultiplied, because that is how the desktop compositor blends.
// Units are pixels: x right, y down, z away from the viewer. z = 0 lands exactly on the pixel grid.
cbuffer F : register(b0) { row_major float4x4 vp; float4 scr; float4 mood; };          // scr: w, h, time, scale   mood: advanced, sweep, original eye, eye distance
cbuffer O : register(b1) { row_major float4x4 world; float4 col, a, b, c; };
cbuffer H : register(b2) { float4 hist[24]; };                                          // the last 96 real sound levels, newest first
Texture2D tex : register(t0); Texture2D tex2 : register(t1); SamplerState lin : register(s0);
static const float PI = 3.14159265, TAU = 6.2831853;
static const float3 ICE = float3(.93, .97, 1), CYAN = float3(.14, .58, 1), CRIM = float3(1, .13, .15), GOLD = float3(1, .64, .15), NAVY = float3(.006, .045, .115);

struct V { float3 p : POSITION; float3 n : NORMAL; float2 t : TEXCOORD; };
struct I { float4 h : SV_Position; float3 w : W; float3 n : N; float2 t : T; };
I vs(V v) { I o; float4 w = mul(float4(v.p, 1), world); o.h = mul(w, vp); o.w = w.xyz; o.n = mul(v.n, (float3x3)world); o.t = v.t; return o; }

float hash(float2 p) { p = frac(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return frac(p.x * p.y); }
float noise(float2 p) { float2 i = floor(p), f = frac(p); f = f * f * (3 - 2 * f); return lerp(lerp(hash(i), hash(i + float2(1, 0)), f.x), lerp(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y); }
float ease(float t) { t = saturate(t); return t * t * (3 - 2 * t); }
float3 accent() { return lerp(CYAN, CRIM, mood.x); }   // normal character glow is blue; DEVIL EYE high mode floods it red

// ---- Machined titanium under two studio softboxes ----------------------------------------------------------------------
float3 env(float3 r)
{
    float up = -r.y * .5 + .5; float3 e = lerp(float3(.015, .020, .026), float3(.11, .135, .155), up * up);
    float key = smoothstep(.78, .93, dot(r, normalize(float3(-.52, -.70, -.49)))); e += key * float3(.95, 1.0, 1.04) * 1.25;
    float rim = smoothstep(.10, 0, abs(r.x - .62)) * smoothstep(-.7, .1, -r.y); e += rim * accent() * .38;
    float run = smoothstep(.16, 0, abs(r.x * .8 + r.y * .6 - mood.y)); e += run * float3(1, 1, 1) * .9;                 // a highlight that travels while parts move
    return e;
}
float4 ps_metal(I i) : SV_Target
{
    float3 n = normalize(i.n), v = normalize(i.w - float3(scr.x * .5, scr.y * .5, -mood.w)); if (dot(n, v) > 0) n = -n;
    float grain = (noise(float2(i.t.x * 3, i.t.y * 240)) - .5) * .06 * a.w; float3 r = reflect(v, normalize(n + float3(grain, grain * .5, 0)));
    float f = .42 + .58 * pow(1 - saturate(-dot(n, v)), 4); float3 k = col.rgb * (.30 + .5 * saturate(dot(n, normalize(float3(-.4, -.75, -.5))))) + env(r) * f * a.y;
    if (b.x > 0)
    {   // the visor frame: near-black, worn, catching a little cold light from above, warm light from below and the glow of its own lamps
        float2 q = i.w.xy; float worn = noise(q * float2(.9, .9)) * .5 + noise(q * .055) * .8 + noise(q * float2(.012, .31)) * .5; float f2 = pow(1 - saturate(-dot(n, v)), 2); float side = sign(q.x - scr.x * .5);
        float cold = pow(saturate(dot(r, normalize(float3(-.15 * side, -.80, -.58)))), 5), warm = pow(saturate(dot(r, normalize(float3(.25 * side, .74, -.62)))), 7), blue = pow(saturate(dot(r, normalize(float3(-.80 * side, .05, -.60)))), 4);
        k = col.rgb * (.35 + .5 * worn) + (float3(.17, .22, .29) * cold + lerp(float3(.21, .150, .105), float3(.24, .09, .07), mood.x) * warm + accent() * .24 * blue) * (.35 + .75 * worn) + accent() * .05 * f2;
        float2 sx = abs(frac(q / float2(157, 211) + .13) - .5); k *= 1 - .55 * smoothstep(.0045, .002, min(sx.x, sx.y * .74));                  // seams between its plates
    }
    k += accent() * a.z; float al = a.x * col.a; return float4(k * al, al);
}

// ---- Holographic glass: a sheet of blue light, denser where the desktop behind is bright or busy ------------------------
// a: reveal, growth direction (0 left, 1 right, 2 down, 3 up), density, chamfer     b: w, h, thinning toward the far edge, front light     c: fill, outline
float4 ps_glass(I i) : SV_Target
{
    float2 s = b.xy, p = i.t * s; float u = a.y < .5 ? i.t.x : a.y < 1.5 ? 1 - i.t.x : a.y < 2.5 ? i.t.y : 1 - i.t.y; float len = a.y < 1.5 ? s.x : s.y;
    float2 q = abs(p - s * .5) - s * .5; float d = max(q.x, q.y); float2 far_ = a.y < .5 ? float2(s.x, s.y) : a.y < 1.5 ? float2(0, s.y) : a.y < 2.5 ? float2(s.x, s.y) : float2(s.x, 0);
    float cut = (a.w - (abs(p.x - far_.x) + abs(p.y - far_.y))) * .7071; d = max(d, cut);                                  // one corner is taken off, always the one farthest from the rail
    if (s.y > 60) { float2 m = s * .5 - abs(p - s * .5); d = max(max(q.x, q.y), (a.w - (m.x + m.y)) * .7071); }           // larger sheets lose all four corners
    float w = max(fwidth(d), .7), in_ = smoothstep(w * .5, -w * .5, d); float front = (a.x * 1.02 - u) * len; in_ *= smoothstep(0, 1.2, front);
    float thin = lerp(1, lerp(b.z, 1, saturate((a.z - .70) / .2) * .8), ease((u - .35) / .65)); float dens = a.z * thin; float2 g = p / s;
    float3 tint = (s.y > 60 ? lerp(float3(.0015, .026, .058), float3(.052, .003, .008), mood.x) : lerp(float3(.004, .058, .135), float3(.120, .008, .018), mood.x)) * lerp(1.30, .80, g.y);             // lit from above
    float4 o = float4(tint * dens, dens); float3 li = lerp(accent(), ICE, .45);
    o.rgb += accent() * (exp(min(d, 0) / 9) * .13 + exp(min(d, 0) / 46) * .075) * saturate(len / 120);                                                  // light gathers in the edge of the sheet
    o = lerp(o, float4(accent() * .62, .94), c.x);
    float2 cn = s * .5 - abs(p - s * .5); float hot = s.y > 60 ? smoothstep(64, 20, cn.x + cn.y) + smoothstep(3, 0, p.y) * smoothstep(6, 0, abs(p.x - s.x * .30) - s.x * .09) * .8 + smoothstep(3, 0, s.y - p.y) * smoothstep(6, 0, abs(p.x - s.x * .74) - s.x * .07) * .8 : 0;
    float edge = smoothstep(w * 1.2, 0, abs(d + .9)) * (c.y > 0 ? c.y : s.y > 60 ? .46 + .54 * saturate(hot) : .72 * lerp(1, .62, g.y)); li *= 1 + .9 * saturate(hot); o.rgb = lerp(o.rgb, li, edge); o.a = saturate(o.a + edge * .8);
    if (b.y > 100) { float2 c2 = abs(frac(p / 9) - .5); o.rgb += li * smoothstep(.40, .50, min(c2.x, c2.y)) * .030 * lerp(1, .25, g.y); o.rgb += accent() * exp(-g.y * 6) * .050; }   // a fine grid of points, strongest where the light enters
    float sheen = smoothstep(.30, 0, abs(g.x * .75 + g.y * .5 - .34 - mood.y * .05)) * .035; o.rgb += li * sheen * thin;
    o.rgb += accent() * (smoothstep(34, 0, front) * .45 + smoothstep(2.5, 0, front) * 1.6) * b.w * step(0, front);         // the advancing edge is hot, then cools
    return o * in_ * col.a;
}

// ---- Words -------------------------------------------------------------------------------------------------------------
// a: reveal, shadow, split, hot front     b: w, h in pixels
float4 ps_text(I i) : SV_Target
{
    float2 t = i.t; float f = a.x * 1.35 - t.x; float on = saturate(f / .22); float lag = (1 - on) * (1 - on);
    if (a.z > 0) { float band = floor(t.y * 14); float k = (hash(float2(band, floor(scr.z * 24))) - .5) * a.z; t.x += k * .10; }   // optical split, our own, on our own letters
    float4 x = tex.SampleBias(lin, t + float2(0, lag * .10), -.6); if (a.z > 0) { x.r = tex.Sample(lin, t + float2(.006 * a.z, 0)).r; x.b = tex.Sample(lin, t - float2(.006 * a.z, 0)).b; }
    float sh = max(tex.SampleLevel(lin, t, 3.2).a, tex.SampleLevel(lin, t, 4.2).a * .9) * a.y;
    float3 hue = lerp(col.rgb, float3(1, .86, .84), mood.x * saturate((col.b - col.g) * 12));                                 // quiet blue words turn warm with the rest of the interface
    float4 o = x * float4(hue, 1); o.rgb += x.a * accent() * smoothstep(.16, 0, abs(f - .06)) * a.w * 1.6;
    sh = saturate(sh * 1.1); o = o + float4(NAVY * sh, sh) * (1 - o.a); return o * on * col.a;
}

// ---- Pictures: slices slide together, then the picture is whole --------------------------------------------------------
// a: reveal, feather bottom, dim, slices    b: w, h, chamfer, -
float4 ps_image(I i) : SV_Target
{
    float2 t = i.t, s = b.xy; float n = a.w, k = floor(t.y * n); float on = ease((a.x * 1.6 - k / n * .6)); float side = fmod(k, 2) * 2 - 1;
    t.x += side * pow(1 - on, 3) * .35; float in_ = step(0, t.x) * step(t.x, 1) * on;
    float2 p = i.t * s; float2 q = abs(p - s * .5) - s * .5; float d = max(q.x, q.y); d = max(d, (b.z - (p.x + p.y)) * .7071); in_ *= smoothstep(.8, -.8, d);
    float3 x = tex.Sample(lin, t).rgb; float g = dot(x, float3(.30, .59, .11)); x = lerp(x, g * float3(.74, .96, 1.22), .42); x = x * a.z;
    float al = in_ * smoothstep(0, a.y, 1 - i.t.y) * col.a; float seam = smoothstep(1.2, 0, abs(frac(t.y * n) - .5 - .5) * s.y / n) * (1 - on);
    return float4(x + accent() * seam, 1) * al;
}

// ---- Precision lines and arcs. Light with substance: they cover what is behind them, so they also read on white --------
// line  a: draw 0..1, glow, dash, taper    b: w, h
float4 ps_line(I i) : SV_Target
{
    float2 s = b.xy, p = i.t * s; float y = abs(p.y - s.y * .5), th = b.z * .5; float w = max(fwidth(p.y), .6);
    float l = smoothstep(th + w * .5, th - w * .5, y) * step(i.t.x, a.x); if (a.z > 0) l *= step(frac(p.x / a.z), .5); l *= lerp(1, 1 - i.t.x, a.w);
    float g = exp(-y * y / (s.y * s.y * .045)) * a.y * step(i.t.x, a.x) * lerp(1, 1 - i.t.x, a.w); float al = l * col.a; return float4(col.rgb * (al + g * col.a), saturate(al + g * .25 * col.a));
}
// arc   a: radius, width, start, sweep (turns)    b: size, glow, tail, round    c.x: ticks
float4 ps_arc(I i) : SV_Target
{
    float2 p = (i.t - .5) * b.x; float r = length(p), th = atan2(p.x, -p.y) / TAU; float k = frac(th - a.z); if (a.w < 0) k = frac(-(th - a.z)); float sw = abs(a.w);
    float w = max(fwidth(r), .6), ring = smoothstep(a.y * .5 + w * .5, a.y * .5 - w * .5, abs(r - a.x)); float edge = w / (TAU * max(r, 1));
    float on = sw >= 1 ? 1 : smoothstep(sw + edge, sw - edge, k) * smoothstep(0, edge, k + edge * .5); if (c.x > 0) { float q = abs(frac(th * c.x) - .5) / c.x * TAU * r; on *= smoothstep(.5 + w, .5 - w * .2, (.5 / c.x * TAU * r) - q); }
    on *= lerp(1, saturate(k / max(sw, .001)), b.z); float past = sw >= 1 ? 0 : max(0, min(k - sw, 1 - k)) * TAU * r; float fall = a.y * 1.1 + 2.5; float g = exp(-(pow(r - a.x, 2) + past * past) / (fall * fall)) * b.y * (sw >= 1 ? on : lerp(1, saturate(k > sw + (1 - sw) * .5 ? 0 : k / max(sw, .001)), b.z)) * ease((abs(r - a.x) < fall * 3) ? 1 : 0); float al = ring * on * col.a; return float4(col.rgb * (al + g * col.a), saturate(al + g * .22 * col.a));
}
float4 ps_glow(I i) : SV_Target { float2 p = i.t * 2 - 1; float r = dot(p, p); float g = exp(-r * 5) * saturate(1 - r); return float4(col.rgb * g * col.a, g * col.a * a.x); }
float4 ps_disc(I i) : SV_Target { float2 p = (i.t - .5) * b.x; float r = length(p); float w = max(fwidth(r), .6); float m = smoothstep(a.x + w * .5, a.x - w * .5, r) * col.a; m *= lerp(1, smoothstep(a.x, a.x * .2, r), a.y); return float4(col.rgb * m, m); }

// ---- The character -------------------------------------------------------------------------------------------------
// A silver robot head in the owner's reference style, drawn as distance fields in our own code (no picture pasted
// in, no outside repo embedded), so it stays sharp at any size and can really move: the head sways and turns with
// the gaze, the eyes blink and pulse with the voice, and the mouth grille lights while it speaks. Normal mode the
// eyes and glow are blue; DEVIL EYE high mode floods them red, melting through every colour between.
// a: ignition, pupil, red flood, voice level    b: turn, focus flash, presence, blur    c: speaking, listening, thinking, melt    col: pattern angle, look x, look y
float sdSeg(float2 p, float2 a1, float2 b1, float r1, float r2)
{
    float2 pa = p - a1, ba = b1 - a1; float h = saturate(dot(pa, ba) / dot(ba, ba));
    return length(pa - ba * h) - lerp(r1, r2, h);
}
float sdEll(float2 p, float2 c, float2 r) { float2 q = (p - c) / r; return (length(q) - 1) * min(r.x, r.y); }
float smin(float a, float b, float k) { float h = saturate(.5 + .5 * (b - a) / k); return lerp(b, a, h) - k * h * (1 - h); }
float headShape(float2 p)
{
    float d = sdEll(p, float2(0, -.24), float2(.54, .58));                                   // cranium
    d = smin(d, sdEll(p, float2(0, .26), float2(.40, .48)), .09);                            // face and jaw
    float2 q = float2(abs(p.x), p.y);
    d = max(d, -sdEll(q, float2(.66, -.50), float2(.20, .32)));                              // temple cuts: an angular skull, not an egg
    d = max(d, (q.x - (.47 - .16 * smoothstep(.15, .85, p.y))) * .9);                        // tapered jaw line
    d = smin(d, sdEll(q, float2(.45, .14), float2(.18, .34)), .06);                          // cheek guards
    d = smin(d, length(q - float2(.63, -.04)) - .155, .05);                                  // ear discs
    d = smin(d, sdSeg(p, float2(-.30, .72), float2(.30, .72), .16, .16), .08);               // neck
    d = max(d, p.y - .98);                                                                   // cut at the shoulders
    return d;
}
float4 ps_iris(I i) : SV_Target
{
    float devil = saturate(a.z * 1.35 - .18) * (1 - saturate(mood.z));
    float3 glow = lerp(float3(.16, .55, 1), float3(1, .12, .10), devil);
    float2 p = (i.t * 2 - 1) * 1.08;
    float talk = c.x * saturate(a.w * 1.6);                                                  // how hard it is talking right now
    float tilt = sin(scr.z * .45) * .018 + col.g * .055 + sin(scr.z * 6.3) * .022 * talk + sin(scr.z * .8) * .03 * c.z;
    float cs = cos(tilt), sn = sin(tilt); p = float2(p.x * cs - p.y * sn, p.x * sn + p.y * cs);
    p.x -= col.g * .045 + sin(scr.z * .55) * .02 * c.z;                                      // thinking: eyes and head scan slowly
    p.y -= col.b * .035 + sin(scr.z * 1.1) * .006 + abs(sin(scr.z * 6.3)) * .018 * talk - .022 * c.y;   // nod on syllables; lean in to listen
    float d = headShape(p);
    float w = max(fwidth(d), .0035);
    float body = smoothstep(w, -w, d);
    float halo = exp(-max(d, 0) * 6.5) * (1 - body);
    if (body < .002 && halo < .01) discard;
    float lit = .30 + .70 * a.x;
    float2 q = float2(abs(p.x), p.y);
    // Silver metal: brushed, panelled, worn at the seams, lit from the upper left.
    float brush = noise(float2(p.x * 90, p.y * 6)) * .5 + noise(p * 26) * .5;
    float shade = saturate(.72 - p.y * .38 - q.x * .30 + brush * .16);
    float3 metal = lerp(float3(.045, .06, .085), float3(.34, .38, .44), shade * shade);   // deep silver, never blown white
    metal = lerp(metal, float3(.16, .07, .07), devil * .38);                                 // the metal itself darkens toward red in high mode
    float seam = min(abs(p.y + .46 - .30 * p.x * p.x), min(abs(q.x - .40 + .12 * p.y), abs(p.y - .34 + .18 * q.x)));
    metal *= 1 - .55 * smoothstep(.012, .002, seam);
    metal *= 1 - .35 * smoothstep(.010, .002, abs(p.x)) * smoothstep(-.75, -.55, p.y) * smoothstep(-.05, -.25, p.y);   // forehead centre seam
    float crack = pow(saturate(1 - abs(noise(p * 6.5) * .6 + noise(p * 15) * .4 - .52) * 6), 3);
    metal += glow * crack * (.04 + .38 * devil) * (1 + .4 * a.w + talk * .6);                     // energy cracks, faint blue at rest, burning red in high mode
    float plate = min(abs(p.y + .58 - .22 * p.x * p.x), abs(q.x - .34 + .20 * p.y));
    metal += glow * smoothstep(.010, .002, plate) * (.10 + .35 * talk + .18 * c.z);          // plate seams light up while it talks and thinks
    float spec = pow(saturate(1 - length((p - float2(-.30, -.52)) / float2(.42, .20))), 3);
    metal += float3(.75, .82, .92) * spec * .22;
    metal += glow * exp(-max(d, 0) * 14) * (.16 + .38 * devil + .25 * a.w);                    // rim light in the mode colour
    float3 k = metal;
    // Ear discs: dark hub, glowing ring.
    float ear = length(q - float2(.63, -.04));
    k = lerp(k, float3(.03, .04, .05), smoothstep(.115, .10, ear));
    k += glow * exp(-pow((ear - .085) / .012, 2)) * (.5 + a.w);
    // Brow plates over dark sockets.
    float brow = sdSeg(q, float2(.10, -.30), float2(.46, -.22), .055, .045);
    k = lerp(k, metal * .55, smoothstep(.01, -.01, brow));
    k += glow * exp(-max(brow, 0) * 26) * .35;
    float socket = sdEll(q, float2(.27, -.13), float2(.185, .105));
    k = lerp(k, float3(.008, .010, .016), smoothstep(.012, -.012, socket));
    // The eyes: slanted slits of light. They blink, look with the gaze, and pulse with the voice.
    float blink = smoothstep(.012, 0, abs(frac(scr.z / 4.7) - .5) - .487) ;
    float eyeH = lerp(1, .08, blink) * (1 - .38 * c.y) * (1 + .25 * talk);                   // narrowed focus listening, wide and bright talking
    float2 ep = float2(q.x - .27 - col.g * .018 - sin(scr.z * .55) * .022 * c.z, (p.y + .13 - col.b * .012 + .02 * c.z) / max(eyeH, .08));
    float eyeD = sdSeg(ep, float2(-.12, .030), float2(.12, -.032), .048, .034);   // open almond eyes, clearly lit
    float pulse = .78 + .55 * a.w + .10 * sin(scr.z * 2.3) + .8 * b.y + 1.1 * talk + .35 * c.y + .25 * c.z * (.5 + .5 * sin(scr.z * 3.4));
    k += glow * exp(-max(eyeD, 0) * 22) * pulse * .85;
    k = lerp(k, lerp(glow, float3(1, 1, 1), .22) * (.95 + a.w * .5), smoothstep(.006, -.006, eyeD) * eyeH);
    // Nose bridge and vents.
    float nose = sdSeg(p, float2(0, -.06), float2(0, .26), .045, .075);
    k = lerp(k, metal * 1.12, smoothstep(.01, -.01, nose) * .8);
    float vent = sdSeg(q, float2(.055, .30), float2(.13, .335), .016, .012);
    k = lerp(k, float3(.01, .012, .018), smoothstep(.006, -.006, vent));
    k += glow * exp(-max(vent, 0) * 40) * (.25 + .8 * a.w);
    // Mouth grille: dark cavity, metal teeth, light between them while it speaks.
    float jaw = talk * .055;                                                                 // the jaw drops on loud syllables
    float mouth = sdEll(p, float2(0, .515 + jaw * .5), float2(.215, .105 + jaw));
    k = lerp(k, float3(.006, .008, .014), smoothstep(.012, -.012, mouth));
    float bars = smoothstep(.30, .18, abs(frac(p.x / .058 + .5) - .5));
    float inMouth = smoothstep(.01, -.03, mouth);
    k += glow * inMouth * (1 - bars) * (.18 + 1.5 * talk + .4 * a.w * c.y) * (0.75 + .25 * sin(scr.z * 9.0));   // grille flickers with every syllable
    k = lerp(k, metal * .8, inMouth * bars * smoothstep(.12 + jaw, .02, abs(p.y - .515 - jaw * .5)));
    float lip = sdSeg(p, float2(-.24, .385), float2(.24, .385), .028, .028);
    k = lerp(k, metal * .65, smoothstep(.008, -.008, lip));
    k += glow * exp(-max(lip, 0) * 30) * (.18 + .5 * a.w);
    // Chin plate and jaw seams.
    float chin = sdSeg(p, float2(-.16, .72 + jaw), float2(.16, .72 + jaw), .035, .035);
    k = lerp(k, metal * .7, smoothstep(.008, -.008, chin));
    k *= lit * (1 + .16 * a.w);
    float al = saturate(body + halo * .32) * col.a * saturate(.25 + a.x * 2) * b.z;
    return float4(k * body + glow * halo * .22 * lit, al);
}

// The dark rim the cockpit's light sits on. a.x: which edge of the screen (0 top, 1 bottom, 2 left, 3 right)
float4 ps_shade(I i) : SV_Target { float u = a.x < .5 ? i.t.y : a.x < 1.5 ? 1 - i.t.y : a.x < 2.5 ? i.t.x : 1 - i.t.x; float k = 1 - u; k = k * k * (3 - 2 * k) * col.a; return float4(col.rgb * k, k); }

// The world outside the visor: clear enough to work through in the middle, dark toward the rim, so light reads as light. a: centre, rim
float4 ps_visor(I i) : SV_Target { float2 p = (i.t * 2 - 1) * float2(1, .96); float d = length(p); float k = lerp(a.x, a.y, smoothstep(.22, 1.12, d)) * col.a; float3 t = col.rgb * (1 - .6 * smoothstep(.3, 1.1, d)); return float4(t * k, k); }

// A reading in cells of light. a: value, cells, presence     b: w, h
float4 ps_meter(I i) : SV_Target
{
    float x = i.t.x * a.y, f = abs(frac(x) - .5), w = max(fwidth(x), .001); float cell = smoothstep(.39 + w * .5, .39 - w * .5, f) * smoothstep(.5, .5 - 2 / b.y, abs(i.t.y - .5)); float lit = step(floor(x) + .5, a.x * a.y); float tip = exp(-abs(i.t.x - a.x) * 16) * lit;
    float3 k = lerp(col.rgb * .55, lerp(col.rgb, ICE, .35 + .5 * tip) * (1 + tip * .5), lit); float al = cell * lerp(.30, 1, lit) * a.z * col.a; return float4(k * al, al);
}

// Holograms: faces of thin light with bright edges, so the far side shows through.  a: 0 box / 1 floor grid, fill or columns, rows
float4 ps_holo(I i) : SV_Target
{
    float2 fw = max(fwidth(i.t), 1e-4);
    if (a.x > .5) { float2 g = i.t * a.yz, gw = max(fwidth(g), 1e-4); float2 d = abs(frac(g - .5) - .5) / gw; float l = saturate(1.2 - min(d.x, d.y)); float2 c = abs(i.t - .5) * 2; float fade = 1 - .6 * ease(max(c.x, c.y)); float al = (l * .60 + .07) * fade * col.a; return float4(lerp(col.rgb, ICE, .15) * al, al); }
    float2 d = min(i.t, 1 - i.t) / fw; float e = saturate(1.5 - min(d.x, d.y)); float3 n = normalize(i.n); float up = saturate(-n.y), lit = .55 + .45 * abs(n.z) + .5 * up; float rise = lerp(.35, 1, i.t.y); if (up > .5) rise = 1.15;
    float scan = .86 + .14 * step(.5, frac(i.h.y * .25)); float f = a.y * rise * scan; float al = saturate(f + e * .85) * col.a; float3 k = col.rgb * f * lit + lerp(col.rgb, ICE, .50) * e * .95; return float4(k * col.a, al);
}

// A streak of light across the eye. a: core thickness 0..1, skew
float4 ps_flare(I i) : SV_Target { float2 p = i.t * 2 - 1; p.y += p.x * p.x * a.y; float x = abs(p.x), th = a.x * pow(saturate(1 - x), 1.6) + .001; float g = exp(-p.y * p.y / (th * th)) * saturate(1 - x), h = exp(-p.y * p.y / (th * th * .05)) * saturate(1 - x * 1.15); float3 k = col.rgb * g * .55 + lerp(col.rgb, 1, .7) * h; return float4(k * col.a, saturate(g * .5 + h) * col.a); }

// The voice: every bar is a moment of real sound, newest at the bottom, rising up both sides as it ages.
// a: inner radius, reach, owner(1)/ONE EYE GOD(0), presence    b.x: size
float4 ps_voice(I i) : SV_Target
{
    float2 p = (i.t - .5) * b.x; float r = length(p), th = atan2(p.x, p.y); float N = 96; float s = (th / TAU + .5) * N * 2 / 2; float id = floor(s), fr = abs(frac(s) - .5); float age = abs(id + .5 - N * .5);
    int n = (int)min(95, age * 1.9); float lv = hist[n / 4][n % 4]; float len = 1.5 + lv * a.y; float w = max(fwidth(r), .6);
    float arc = TAU * r / N; float bar = smoothstep(1.25 + w * .5, 1.25 - w * .5, fr * arc) * smoothstep(a.x - w, a.x, r) * smoothstep(a.x + len + w, a.x + len, r); float fade = 1 - age / (N * .5);
    float3 k = lerp(ICE, accent(), .25 + .6 * a.z); float al = bar * (.20 + .80 * fade) * a.w; return float4(k * al * (1 + lv * .7), al);
}

// ---- Lens: bloom and the final write -----------------------------------------------------------------------------------
struct P { float4 h : SV_Position; float2 t : T; };
P vs_full(uint i : SV_VertexID) { P o; o.t = float2(i == 1 ? 2 : 0, i == 2 ? 2 : 0); o.h = float4(o.t.x * 2 - 1, 1 - o.t.y * 2, 0, 1); return o; }
float4 ps_bright(P i) : SV_Target { float4 x = tex.Sample(lin, i.t); float m = max(x.r, max(x.g, x.b)); return float4(x.rgb * saturate((m - .72) / .5), 0); }
float4 ps_down(P i) : SV_Target { float2 d = b.xy; float4 s = tex.Sample(lin, i.t) * 4; s += tex.Sample(lin, i.t + d * float2(-1, -1)) + tex.Sample(lin, i.t + d * float2(1, -1)) + tex.Sample(lin, i.t + d * float2(-1, 1)) + tex.Sample(lin, i.t + d); return s / 8; }
float4 ps_up(P i) : SV_Target { float2 d = b.xy; float4 s = 0; [unroll] for (int y = -1; y <= 1; y++) [unroll] for (int x = -1; x <= 1; x++) s += tex.Sample(lin, i.t + d * float2(x, y)) * (2 - abs(x)) * (2 - abs(y)); return s / 16 * a.x; }
float4 ps_final(P i) : SV_Target
{
    float4 x = tex.Load(int3(i.h.xy, 0)); float3 g = tex2.Sample(lin, i.t).rgb; x.rgb += g * a.x; float3 over_ = max(x.rgb - .82, 0); x.rgb = min(x.rgb, .82) + .18 * (1 - exp(-over_ / .18));
    float dither = (hash(i.h.xy + frac(scr.z)) - .5) / 255; x.rgb += dither * step(.004, x.a); x.a = saturate(x.a); return x;
}
