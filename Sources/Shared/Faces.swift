/// GUY's bodies. Each is an instrument made of light, never a cartoon: thin lines, real depth, slow movement.
/// p = time, sound level, slow phase, pixels. g = where he's looking, blink. m = listening, thinking, speaking, pushing (0 to 1).
enum Faces {
    private static let base = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float4 p, g, m; };
    struct V { float4 pos [[position]]; float2 uv; };
    vertex V v(uint i [[vertex_id]]) { float2 c = float2((i << 1) & 2, i & 2); V o; o.pos = float4(c * 2 - 1, 0, 1); o.uv = c * 2 - 1; return o; }
    static float h2(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
    static float n2(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f); return mix(mix(h2(i), h2(i + float2(1, 0)), f.x), mix(h2(i + float2(0, 1)), h2(i + 1), f.x), f.y); }
    static float2 rot(float2 p, float a) { return float2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y); }
    static float ln(float d, float w, float aa) { return smoothstep(w + aa, w, abs(d)); }
    /// 1 inside a stretch of a circle, with crisp ends. a and s run 0 to 1 around it.
    static float arc(float a, float s, float len, float e) { float x = fract(a - s); return smoothstep(0., e, x) * smoothstep(len + e, len, x); }
    /// Light, not paint: brighter than it is solid, so what's behind shows through.
    static float4 light(float3 c) { c = min(c, 1.); return float4(c, clamp(max(c.r, max(c.g, c.b)) * .62, 0., 1.)); }
    static float3 tone(float3 calm, float4 m) { return mix(mix(calm, float3(1., .72, .36), m.y), float3(1., .30, .22), m.w); }

    // ---- Arc: a reactor seen through glass. Rings at different depths slide against each other as he looks around ----
    fragment float4 f_arc(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.2 / u.p.w; float2 g = u.g.xy; float4 m = u.m; float fine = smoothstep(130., 300., u.p.w);
        float2 uv = in.uv * (1. + dot(in.uv, g) * .07); float3 C = tone(float3(.34, .84, 1.), m); float c = 0, w = 0; const float T = 6.28318;
        #define LAY(z) float2 p = uv - g * (z); float r = length(p), a = atan2(p.x, p.y) / T;
        { LAY(.085) float br = .92 + .08 * sin(t * 1.1); w += exp(-r * r * 210.) * (.95 + lev * .5) * br; c += exp(-r * r * 26.) * (.50 + lev * .55) * br; w += ln(r - .115, .0035, aa) * .75; }
        { LAY(.065) float k = a * 10., x = abs(fract(k) - .5), cell = floor(k); float rad = smoothstep(.185, .185 + aa, r) * smoothstep(.285 + aa, .285, r);
          float run = .5 + .5 * cos((cell / 10. - ph * .55) * T); float on = mix(.42 + lev * .4, .12 + .95 * pow(run, 3.), m.y); float body = rad * smoothstep(.38 + aa * 3., .38, x);
          c += body * on * (.55 + .9 * smoothstep(.185, .285, r)); float rim = body * (1. - smoothstep(.0, .016, r - .185) * smoothstep(.0, .016, .285 - r) * smoothstep(.38, .33, x)); c += rim * .5; }
        { LAY(.05) c += ln(r - .165, .002, aa) * .55 + ln(r - .305, .0025, aa) * .8; }
        { LAY(.03) float q = abs(a) * 2.; float k = floor(q * 64.), x = abs(fract(q * 64.) - .5); float s = n2(float2(k * .33, t * 5.)) * n2(float2(k * .11 + 9., t * 2.3)); float amp = max(m.x, m.z) * lev;
          float h = .006 + amp * .20 * s; float bar = smoothstep(.30 + aa * 22., .30, x) * smoothstep(h + aa, h, abs(r - .425)); c += bar * (.55 + amp * .6) * mix(.5, 1., fine); w += bar * amp * .45; }
        { LAY(.0) float k = a * 90., x = abs(fract(k) - .5) / 90. * T * r; float big = step(fmod(floor(k) + 90., 15.), .5); c += smoothstep(.0035 + aa, .0035, abs(.5 / 90. * T * r - x)) * smoothstep(aa, 0., .615 - r) * smoothstep(aa, 0., r - .632 - big * .022) * (.45 + big * .5) * fine; }
        { LAY(-.018) float e = aa * .4 + .001, sp = ph * .16; c += ln(r - .700, .0085, aa) * (arc(a, sp, .19, e) + arc(a, sp + .36, .09, e) + arc(a, sp + .62, .24, e)) * .85; c += ln(r - .724, .0015, aa) * .35; }
        { LAY(-.038) float e = aa * .4 + .001, sp = -ph * .10; c += ln(r - .800, .002, aa) * (1. - arc(a, sp, .13, e) - arc(a, sp + .5, .13, e)) * .55; c += ln(r - .800, .013, aa) * (arc(a, sp + .035, .06, e) + arc(a, sp + .535, .06, e)) * .8; w += ln(r - .800, .004, aa) * m.x * arc(a, -t * .12, .10, .05) * .8; }
        { LAY(-.060) float e = aa * .4 + .001; c += ln(r - .905, .0015, aa) * .32; float q = fract(a * 4. + .5) - .5; c += ln(r - .905, .010, aa) * smoothstep(.010 + aa * .6, .010, abs(q)) * .9; c += ln(r - .938, .003, aa) * arc(a, .30 + ph * .05, .11, e) * .7; }
        float sheen = .80 + .20 * cos(atan2(uv.y, uv.x) - 2.2);
        float3 col = C * c * sheen + mix(C, float3(1), .82) * w; col += C * exp(-length(uv) * 3.4) * .10;
        return light(col);
    }

    // ---- Flight: a pilot's head-up display. He's the marker in the middle; the horizon carries his voice ----
    fragment float4 f_flight(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.2 / u.p.w; float2 g = u.g.xy, uv = in.uv; float4 m = u.m; float r = length(uv); float fine = smoothstep(130., 300., u.p.w);
        float3 C = tone(float3(.46, 1., .56), float4(m.x, m.y * .85, m.z, m.w)); float w = mix(.011, .0048, fine), c = 0; const float T = 6.28318;
        float roll = g.x * .20 + .025 * sin(t * .5) + m.x * .05; float2 q = rot(uv, roll); q.y -= -g.y * .14 + .012 * sin(t * .37);
        // the ladder: solid above the horizon, dashed below, faded at the edge of the glass
        float amp = lev * m.z + lev * m.x * .7, wave = amp * .16 * (n2(float2(q.x * 9. + t * 3., t * 1.3)) - .5) * smoothstep(.80, .25, abs(q.x)) * 2.; 
        for (int i = -2; i <= 2; i++) { float y = float(i) * .27, dy = q.y - y; float ax = abs(q.x);
            if (i == 0) { c += ln(q.y - wave, w * (1. + amp), aa) * smoothstep(.22, .22 + aa, ax) * smoothstep(.80, .74, ax) * 1.05; continue; }
            float len = .44, span = smoothstep(.20, .20 + aa, ax) * smoothstep(len + aa, len, ax); if (i < 0) span *= smoothstep(.62 + aa * 8., .62, fract((ax - .20) / .085)); 
            c += ln(dy, w * .8, aa) * span * .72; float side = i > 0 ? -1. : 1.; c += ln(ax - len, w * .8, aa) * smoothstep(0., aa, dy * side) * smoothstep(.055 + aa, .055, dy * side) * .72; }
        c *= smoothstep(.80, .60, r) ;
        // him
        float2 p = uv - g * .05; float pr = length(p), him = ln(pr - .085, w * 1.25, aa); him += ln(p.y, w * 1.25, aa) * smoothstep(.085, .085 + aa, abs(p.x)) * smoothstep(.205 + aa, .205, abs(p.x)); him += ln(p.x, w * 1.25, aa) * smoothstep(.085, .085 + aa, p.y) * smoothstep(.155 + aa, .155, p.y);
        him += smoothstep(.020 + aa, .020, pr) * (.35 + lev); c += him * 1.15;
        // bank scale above, heading below
        float a = atan2(uv.x, uv.y); float ring = 0; float k = a / T * 72.; float near = abs(fract(k + .5) - .5) / 72. * T * r; float id = abs(floor(k + .5)); 
        if (id <= 12.) { float big = step(fmod(id, 6.), .5) + step(fmod(id, 3.), .5) * .5; ring += smoothstep(w * .8 + aa, w * .8, near) * smoothstep(.835 - aa, .835, r) * smoothstep(.865 + big * .025 + aa, .865 + big * .025, r) * step(fmod(id, 2.), .5); }
        float2 tp = rot(uv, roll * 2.2) - float2(0, .80); ring += smoothstep(aa, 0., max(abs(tp.x) * 1.7 + tp.y * 1.0 - .022, -tp.y - .030)) * .95;
        float ha = atan2(uv.x, -uv.y); float hk = (ha + g.x * .5 + ph * .05) / T * 60.; float hn = abs(fract(hk + .5) - .5) / 60. * T * r, big = step(abs(fmod(floor(hk + .5) + 600., 5.)), .5); 
        ring += smoothstep(w * .8 + aa, w * .8, hn) * smoothstep(.62, .50, abs(ha)) * smoothstep(.835 - aa, .835, r) * smoothstep(.860 + big * .035 + aa, .860 + big * .035, r) * .9;
        // tapes at the sides; the right one climbs with the sound
        for (int s = 0; s < 2; s++) { float x = s == 0 ? uv.x + .86 : .86 - uv.x, y = uv.y * 16. - (s == 0 ? ph * 1.2 : lev * 6. + ph * .4); float d = abs(fract(y + .5) - .5) / 16., b5 = step(abs(fmod(floor(y + .5) + 500., 5.)), .5); ring += smoothstep(w * .7 + aa, w * .7, d) * smoothstep(0., aa, x) * smoothstep(.030 + b5 * .035 + aa, .030 + b5 * .035, x) * smoothstep(.34, .22, abs(uv.y)) * .75; }
        c += ring * mix(.55, .85, fine);
        // gun reticle: whole while listening, unwinding while he thinks
        float ra = fract(a / T + 1.); float gun = ln(pr - .315, w, aa) * (m.x * .85 + m.y * smoothstep(0., .01, ra - fract(ph * .30)) * .95); gun += m.y * smoothstep(.022 + aa, .022, length(p - .315 * float2(sin(ph * .30 * T), cos(ph * .30 * T)))); gun += (m.x + m.y) * ln(pr - .335, .018, aa) * smoothstep(.004 + aa, .004, abs(fract(ra * 4. + .5) - .5) / 4. * T * pr) * .8; c += gun;
        // break: the cross that means pull up
        float2 b = abs(p); float X = ln((b.x - b.y) * .7071, w * 1.5, aa) * smoothstep(.27, .27 + aa, pr) * smoothstep(.52 + aa, .52, pr); c += X * m.w * (.65 + .35 * sin(t * 2.4));
        float3 col = C * c; col += C * exp(-pr * 5.) * .07; return light(col * 1.02);
    }

    // ---- Gold: the lens inside the suit. Filaments of light around an aperture that opens as he speaks ----
    fragment float4 f_gold(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.2 / u.p.w; float2 g = u.g.xy; float4 m = u.m; const float T = 6.28318; float fine = smoothstep(130., 300., u.p.w);
        float2 uv = in.uv * (1. + dot(in.uv, g) * .08); float3 C = mix(float3(1., .70, .28), float3(1., .30, .20), m.w), HOT = mix(float3(1., .93, .78), float3(1., .74, .62), m.w); float c = 0, w = 0;
        float ap = .185 + .035 * m.x + lev * .10 * max(m.z, m.x * .5) - .045 * m.w - .02 * m.y + .004 * sin(t * .9);
        { float2 p = uv - g * .075; float r = length(p); float2 d = r > 1e-4 ? p / r : float2(0, 1);
          float2 d1 = rot(d, ph * .05 + r * .5), d2 = rot(d, -ph * .035 - r * .8); float f1 = n2(d1 * 46. + r * 2.), f2 = n2(d2 * 23. + 40. - r * 3.), f3 = n2(d1 * 90. + 11.);
          float fib = pow(f1, 3.) * 1.5 + pow(f2, 2.6) * .75 + pow(f3, 5.) * 1.1; float o = .575; float body = smoothstep(ap, ap + .03, r) * smoothstep(o + .01, o - .05, r);
          float shade = mix(1.15, .32, smoothstep(ap, o, r)) + .30 * exp(-pow((r - (ap + .11)) * 15., 2.)); shade *= .72 + .28 * dot(d, float2(-.45, .89)); shade += lev * .35 * exp(-(r - ap) * 9.);
          float sweep = m.y * pow(max(0., cos(atan2(p.x, p.y) - ph * 2.2)), 8.); c += fib * body * (shade + sweep * 1.3); w += pow(f3, 9.) * body * 1.3; c += ln(r - o, .003, aa) * .8 + exp(-abs(r - o) * 46.) * .16; }
        { // eight blades: each edge runs past the opening and fades
          float2 p = uv - g * .10; float r = length(p); float a = atan2(p.x, p.y) + .25 + (ap - .185) * 2.4, s = T / 8.; float oct = cos(floor(.5 + a / s) * s - a) * r; w += ln(oct - ap, .0034, aa) * .85; c += exp(-abs(oct - ap) * 40.) * .30;
          for (int i = 0; i < 8; i++) { float2 q = rot(p, .25 + (ap - .185) * 2.4 + float(i) * s); float x = q.x; c += ln(q.y - ap, .0018, aa) * smoothstep(0., .02, x) * smoothstep(ap * .41 + .19, ap * .41, x) * .75; }
          float in_ = smoothstep(ap, ap - .02, oct); w += in_ * exp(-r * r * 320.) * (.75 + lev * .5); c += in_ * exp(-r * r * 40.) * (.24 + lev * .5); }
        { // the frame around the lens: angular, broken, precise
          float2 p = uv + g * .02; float r = length(p); float a = atan2(p.x, p.y), s = T / 6.; float hexa = cos(floor(.5 + a / s) * s - a) * r; float a1 = fract(a / T + 1.);
          float cut = smoothstep(.0, .004, abs(fract(a1 * 6.) - .5) * .33 - .035); c += ln(hexa - .690, .0032, aa) * cut * .85; c += ln(hexa - .715, .0014, aa) * (arc(a1, .02, .29, .002) + arc(a1, .52, .29, .002)) * .65; 
          float kn = ln(hexa - .690, .010, aa) * (1. - cut) * .9; c += kn; }
        { float2 p = uv + g * .05; float r = length(p); float a1 = fract(atan2(p.x, p.y) / T + 1.), e = aa * .4 + .001, sp = ph * .06; c += ln(r - .900, .0085, aa) * (arc(a1, sp + .04, .14, e) + arc(a1, sp + .54, .14, e)) * .85; c += ln(r - .900, .0016, aa) * .35; 
          float k = a1 * 48., x = abs(fract(k + .5) - .5) / 48. * T * r; c += smoothstep(.0035 + aa, .0035, x) * smoothstep(.842 - aa, .842, r) * smoothstep(.862 + aa, .862, r) * arc(a1, sp + .24, .22, e) * fine * .8; }
        float2 hl = rot(uv - float2(-.20, .34), .55) / float2(.24, .045); w += exp(-dot(hl, hl)) * .13;   // the glass in front
        return light(C * c + HOT * w);
    }

    // ---- Street: a direction finder. He's the arrow; sound leaves it as sweeps ahead ----
    fragment float4 f_street(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.2 / u.p.w; float2 g = u.g.xy, uv = in.uv; float4 m = u.m; const float T = 6.28318; float fine = smoothstep(130., 300., u.p.w), w = mix(.016, .0065, fine);
        float3 LIME = mix(mix(float3(.66, 1., .16), float3(.26, .90, 1.), m.y), float3(1., .38, .28), m.w), CY = mix(float3(.26, .90, 1.), float3(1., .38, .28), m.w); float r = length(uv), a = fract(atan2(uv.x, uv.y) / T + 1.); float3 col = 0;
        float turn = -g.x * .55 + m.y * ph * 1.6; float2 p = rot(uv - g * .03, -turn);
        float ring = ln(r - .74, w, aa); float ha = fract(a + turn / T); ring *= 1. - m.y * .75 * (1. - arc(ha, .0, .30, .02)); col += float3(1) * ring * .82;
        float k = a * 36., x = abs(fract(k + .5) - .5) / 36. * T * r, big = step(abs(fmod(floor(k + .5), 9.)), .5); col += float3(1) * smoothstep(w * .7 + aa, w * .7, x) * smoothstep(.80 - aa, .80, r) * smoothstep(.835 + big * .05 + aa, .835 + big * .05, r) * (.45 + big * .5) * fine;
        // the arrow: a folded sheet, one side lit
        float2 q = p; q.x = abs(q.x); float edge = dot(q - float2(0, .30), normalize(float2(.52, .235))), notch = dot(q - float2(0, -.115), normalize(float2(-.115, -.235))); float body = smoothstep(aa, -aa, max(edge, notch)); col += LIME * body * (p.x < 0 ? 1. : .72);
        float amp = lev * max(m.z, m.x); for (int i = 0; i < 3; i++) { float R = .42 + float(i) * .095, on = smoothstep(.10 + float(i) * .22, .28 + float(i) * .22, amp + (m.x + m.z) * .16); float wide = .10 + .02 * float(i); float s = smoothstep(wide + .015, wide, abs(fract(atan2(p.x, p.y) / T + .5) - .5)); col += mix(LIME, CY, float(i & 1)) * ln(length(p) - R, w * 1.5, aa) * s * on; }
        return light(col);
    }

    // ---- Signal: one point of light. It opens into a line when there's sound ----
    fragment float4 f_signal(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.2 / u.p.w; float2 g = u.g.xy, uv = in.uv - g * .05; float4 m = u.m; const float T = 6.28318;
        float3 Y = mix(float3(1., .86, .19), float3(1., .42, .28), m.w); float talk = max(m.x, m.z), amp = lev * talk; float3 col = 0; float r = length(uv);
        float open = min(1., talk), dot_ = smoothstep(.185 + aa, .185, r) * (1. - open); float3 REST = mix(float3(1), Y, m.w); col = max(REST * dot_, REST * exp(-r * 6.) * .30 * (1. - open));
        // seven bars, tallest in the middle
        float k = uv.x / .17, i = clamp(floor(k + .5), -3., 3.); float s = n2(float2(i * 1.7 + 4., t * 5.)); float h = .035 + amp * (.62 - abs(i) * .13) * (.45 + s * .9) + talk * .03; float2 b = float2(uv.x - i * .17, uv.y); b.y = b.y - clamp(b.y, -h, h); float3 BAR = mix(float3(1), Y, step(abs(i), .5)); col += BAR * smoothstep(.040 + aa, .040, length(b)) * open;
        // thinking: the point goes round a thin track
        float2 q = .52 * float2(sin(ph * 2.4), cos(ph * 2.4)); col = mix(col, float3(1) * ln(r - .52, .012, aa) * .38, m.y); col = mix(col, max(col, Y * max(smoothstep(.115 + aa, .115, length(uv - q)), exp(-length(uv - q) * 8.) * .4)), m.y);
        return light(col);
    }

    // ---- Core: the workshop dial. A lit globe in the middle, his voice around it, the hours of the day, and two arms that sweep round the outside ----
    fragment float4 f_core(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.2 / u.p.w; float2 g = u.g.xy, uv = in.uv; float4 m = u.m; const float T = 6.28318; float fine = smoothstep(130., 300., u.p.w), w = mix(.012, .0045, fine);
        float3 C = tone(float3(.34, .92, .82), m), W = float3(.92, 1., .98), R = float3(1., .27, .32), col = 0; float amp = lev * max(m.x, m.z);
        { LAY(.05) float in_ = smoothstep(.41 + aa, .41, r); float shade = .5 + .5 * dot(p, normalize(float2(-.4, .8))) / .41; col += C * in_ * (.07 + .17 * shade * shade + .20 * lev) + C * exp(-r * r * 22.) * (.10 + lev * .55);
          float cross = ln(p.y, w * .5, aa) + ln(p.x, w * .5, aa); col += W * cross * smoothstep(.41 + aa, .41, r) * smoothstep(.355 - aa, .355, r) * .8; col += mix(C, W, .4) * ln(r - .41, w * .7, aa) * .75; }
        { LAY(.03) float q = fract(a + 1.) * 120., k = floor(q), x = abs(fract(q) - .5); float mir = min(k, 119. - k); float s = n2(float2(mir * .31, t * 5.)) * .8 + n2(float2(mir * .09 + 7., t * 2.2)) * .5; float h = .008 + amp * .085 * s;
          col += C * smoothstep(.30 + aa * 20., .30, x) * smoothstep(h + aa, h, abs(r - .475)) * (.55 + amp * .9); }
        { LAY(.012) float e = aa * .4 + .001; col += C * ln(r - .575, w * .5, aa) * .55; float sp = -ph * .13; col += R * ln(r - .575, w * 1.7, aa) * (arc(a, sp, .15, e) + arc(a, sp + .46, .05, e)); }
        float r = length(uv), a = fract(atan2(uv.x, uv.y) / T + 1.);
        { float k = a * 144., x = abs(fract(k + .5) - .5) / 144. * T * r, big = step(abs(fmod(floor(k + .5), 6.)), .5); col += W * smoothstep(w * .6 + aa, w * .6, x) * smoothstep(.625 - aa, .625, r) * smoothstep(.642 + big * .022 + aa, .642 + big * .022, r) * (.35 + big * .45) * fine; }
        // the hours. Dim until there's something in them; the widget lights the ones you've logged
        { float q = a * 24., k = floor(q), x = abs(fract(q) - .5); float seg = smoothstep(.40 + aa * 5., .40, x) * smoothstep(.70 - aa, .70, r) * smoothstep(.77 + aa, .77, r); float run = pow(.5 + .5 * cos((k / 24. - ph * .42) * T), 7.);
          col += mix(C, W, .35) * seg * (.20 + m.y * run * .85 + m.x * .18 + m.z * (.08 + lev * .5)); }
        col += C * ln(r - .80, w * .5, aa) * .50;
        // two arms, each ending in a block. They close in while he listens
        { LAY(-.022) float e = aa * .4 + .001, sp = ph * .10, len = mix(.31, .20, m.x), b = fract(a + 1. - sp); float half_ = fract(b * 2.) * .5; col += W * ln(r - .905, w * 1.5, aa) * smoothstep(0., e, half_) * smoothstep(len + e, len, half_) * .95;
          float cap = max(smoothstep(.010 + e, .010, abs(half_ - .010)), smoothstep(.010 + e, .010, abs(half_ - len + .010))); col += W * cap * smoothstep(.872 - aa, .872, r) * smoothstep(.948 + aa, .948, r); }
        return light(col * (1. - m.w * .05));
    }

    // ---- Halo: a ring of light. Brighter where he's looking, and a voice bends it ----
    fragment float4 f_halo(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.2 / u.p.w; float2 g = u.g.xy, uv = in.uv; float4 m = u.m; float r = length(uv); float2 d = r > 1e-4 ? uv / r : float2(0, 1); float fine = smoothstep(130., 300., u.p.w);
        float3 C = mix(mix(float3(.22, .46, 1.), float3(1., .66, .30), m.y), float3(1., .24, .28), m.w); float amp = lev * (m.z + m.x * .7);
        float wob = ((n2(d * 1.5 + float2(t * .9, 3.)) - .5) * 1.5 + (n2(d * 2.6 - float2(0, t * 1.2)) - .5) * .6) * amp * .055; float R = .74 + wob + .004 * sin(t * .7); float x = r - R;
        float top = .5 + .5 * dot(d, normalize(float2(.25, 1.) + g * .8)); float slow = n2(d * 1.6 + ph * .5); float2 run = float2(sin(ph * 3.), cos(ph * 3.)); float lit = mix(.42 + .58 * pow(top, 1.6) * (.7 + .6 * slow), .15 + 1.1 * pow(max(0., dot(d, run) * .5 + .5), 4.), m.y) * (1. + amp * .5);
        float core = ln(x, mix(.017, .0085, fine), aa * 1.3); float in_ = x < 0 ? 1. : 0.; float glow = exp(-abs(x) * mix(34., 17., in_)) * .62 + exp(-abs(x) * 7.) * .17; float second = ln(r - (.74 - wob * 1.6) + .030, .0022, aa) * .55 * fine;
        float3 col = float3(.93, .97, 1.) * core * (.35 + .75 * lit) + C * glow * lit * 1.25 + mix(C, float3(1), .5) * second * lit; col += C * in_ * exp(-pow(max(0., .74 - r), 1.) * 9.) * .10; col *= smoothstep(1.0, .90, r); return light(col);
    }

    // ---- Depth: panes of glass going back into the distance. Sound travels through them, front to back ----
    static float box(float2 p, float b, float c) { float2 q = abs(p) - b + c; return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - c; }
    fragment float4 f_depth(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.2 / u.p.w; float2 g = u.g.xy, uv = in.uv; float4 m = u.m; float fine = smoothstep(130., 300., u.p.w); float3 C = mix(mix(float3(1), float3(1., .88, .70), m.y), float3(1., .44, .36), m.w); float c = 0, amp = lev * max(m.x, m.z); int N = fine > .5 ? 7 : 4;
        for (int i = 0; i < N; i++) { float z = float(i) / float(N - 1), k = 1. / (1. + z * 2.6); float wave = amp * .10 * sin(t * 9. - z * 6.) * (1. - z * .4) + amp * .05; float2 p = uv - g * .10 * z - float2(0, .055) * z * (1. - k) * 2.; p = rot(p, m.y * .09 * sin(ph * 2.2 - z * 2.4)); float s = .74 * k * (1. + wave); float d = box(p, s, s * .30);
            float b = mix(1., .30, z); if (m.x + m.z > .01) b += amp * .9 * pow(max(0., sin(t * 6. - z * 5.)), 6.); c += ln(d, mix(.013, .0055, fine) * mix(1., .6, z), aa) * b; c += smoothstep(0., -aa, d) * .022; }
        float2 e = uv - g * .10 - float2(0, .079); c += exp(-dot(e, e) * 260.) * (.9 + lev) + exp(-dot(e, e) * 28.) * (.12 + lev * .3);
        return light(C * c);
    }

    // ---- Mind: a globe of light. Bands of circuitry around a bright centre, and a voice travels through it as a wave ----
    struct P { float4 pos [[position]]; float size [[point_size]]; float3 col; };
    vertex P v_mind(uint id [[vertex_id]], constant U &u [[buffer(0)]]) {
        float t = u.p.x, lev = u.p.y, ph = u.p.z, px = u.p.w; float2 g = u.g.xy; float4 m = u.m; bool small = px < 220.; uint N = small ? 64 : 170; float total = float(N * N), k = float(id); const float T = 6.28318;
        float h = h2(float2(fmod(k, 977.) * .37 + 1., floor(k / 977.) * 1.91)), h1 = h2(float2(h * 91., fmod(k, 613.))); float3 p; float b, s = 1.; float share = k / total;
        if (share < .70) {   // the shell: latitude bands cut into traces, each band sliding on its own
            float q = share / .70, bands = small ? 13. : 31., z0 = q * 2. - 1.; float band = floor((asin(z0) / 3.14159 + .5) * bands); float la = ((band + .5) / bands - .5) * 3.14159; float r1 = h2(float2(band, 3.)), dir = r1 > .5 ? 1. : -1.;
            float steps = floor(cos(la) * (small ? 90. : 300.)) + 6., lo = floor(h * steps) / steps; float seg = floor(lo * (6. + floor(r1 * 9.))), on = h2(float2(band * 1.3, seg)); float lane = floor(h1 * 3.) - 1.;
            la += on > .62 && !small ? lane * .018 : 0.; float a = lo * T + ph * dir * (.10 + r1 * .22) + r1 * 9.; float R = .70 + (on > .86 ? .045 : 0.);
            if (h1 > .93 && !small) { la += (fract(h1 * 130.) - .5) * 3.14159 / bands; a = floor(a * 14.) / 14.; }   // the short links between bands
            p = float3(cos(la) * sin(a), sin(la), cos(la) * cos(a)) * R; b = on < (small ? .14 : .24) ? .10 : .42 + on * .55; float pulse = fract(lo * 1. - t * .10 * dir - r1); b += (.35 + m.y * 1.5) * exp(-pulse * 26.) * step(.24, on);
        } else if (share < .90) {   // the centre: dense, soft, brighter as he talks
            float q = (share - .70) / .20, z = q * 2. - 1., a = k * 2.39996 + ph * .5; float R = pow(h, .55) * (.25 + lev * .07) ; p = float3(sqrt(1. - z * z) * sin(a), z, sqrt(1. - z * z) * cos(a)) * R; b = (.25 + lev * .5) * (1.25 - R * 2.2); s = .85;
        } else {   // loose sparks between the two, and two thin orbits outside
            float q = (share - .90) / .10; if (q < .45) { float z = h * 2. - 1., a = h1 * T + ph * .3; p = float3(sqrt(1. - z * z) * sin(a), z, sqrt(1. - z * z) * cos(a)) * (.30 + .38 * fract(h1 * 17. - t * .03 * (1. + m.y * 3.))); b = .30; s = .8; }
            else { float w = q < .72 ? 0. : 1., a = (q - (w < .5 ? .45 : .72)) / .275 * T + ph * (w < .5 ? .25 : -.18); float3 c = float3(sin(a), 0., cos(a)) * (w < .5 ? .90 : .955); c.xy = rot(c.xy, w < .5 ? .42 : -.30); p = c; float gap = fract(a / T + w * .3 - ph * (w < .5 ? .04 : -.03)); b = gap < .62 ? .55 : .12; s = .85; }
        }
        // a voice starts at the centre and runs outward
        float3 d = normalize(p + 1e-5); float w1 = n2(d.xy * 3.2 + float2(t * 1.6, 0)) + n2(d.yz * 3.2 + float2(0, t * 1.4)) - 1.; float amp = lev * (m.z * .115 + m.x * .07); p += d * (w1 * amp + .010 * sin(t * .8)); p *= 1. - m.w * .07 + m.x * .02; b *= 1. + lev * (m.z + m.x * .6) * (.5 + w1 * .9);
        float2 xz = rot(p.xz, -(g.x * .45 + ph * .22)); p = float3(xz.x, p.y, xz.y); float2 yz = rot(p.yz, .30 - g.y * .28); p = float3(p.x, yz);
        float depth = clamp(p.z / .75 * .5 + .5, 0., 1.), rim = 1. - abs(clamp(p.z / .72, -1., 1.)); b *= mix(.16, 1., depth * depth) + pow(rim, 5.) * .45;
        float3 C = mix(float3(.50, .60, 1.), float3(.95, .97, 1.), clamp(b, 0., 1.)); C = mix(C, float3(1., .74, .42) * (.8 + .3 * b), m.y); C = mix(C, float3(1., .30, .26) * (.8 + .3 * b), m.w);
        float persp = 3.2 / (3.2 - p.z); P o; o.pos = float4(p.xy * persp * .97, 0, 1); o.size = clamp(px / 330. * s * (.95 + .75 * depth + .35 * b) * (small ? 2.3 : 1.), small ? 1.7 : 1.15, 8.); o.col = C * b * (small ? 1.25 : .92); return o;
    }
    fragment float4 f_mind(P in [[stage_in]], float2 c [[point_coord]]) { float k = smoothstep(1., .25, length(c * 2. - 1.)); float3 l = in.col * k; return float4(l, max(l.r, max(l.g, l.b)) * .62); }
    """

    /// The blue looks wear the same two faces as Core and Signal, in their own light.
    static let src: String = {
        func part(_ n: String) -> String { let a = base.range(of: "fragment float4 f_\(n)(")!; return String(base[a.lowerBound..<base.range(of: "\n}", range: a.upperBound..<base.endIndex)!.upperBound]) }
        func dial(_ n: String, _ c: String, _ w: String, _ r: String) -> String { part("core").replacingOccurrences(of: "f_core", with: "f_\(n)").replacingOccurrences(of: "float3(.34, .92, .82)", with: "float3(\(c))").replacingOccurrences(of: "float3(.92, 1., .98)", with: "float3(\(w))").replacingOccurrences(of: "float3(1., .27, .32)", with: "float3(\(r))") }
        let bars = part("signal").replacingOccurrences(of: "f_signal", with: "f_cobalt").replacingOccurrences(of: "float3(1., .86, .19)", with: "float3(.55, .80, 1.)")
        return [base, dial("reactor", ".22, .64, 1.", ".90, .96, 1.", ".60, .84, 1."), dial("orbit", ".40, .86, 1.", ".94, .99, 1.", ".75, .95, 1."), dial("horizon", ".50, .68, 1.", ".93, .96, 1.", ".78, .87, 1."), bars].joined(separator: "\n")
    }()
}
