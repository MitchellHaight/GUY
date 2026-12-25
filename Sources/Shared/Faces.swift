/// GUY's four other bodies. Every one gets the same feelings: m = listening, thinking, speaking, pushing (0 to 1),
/// p = time, sound level, slow phase, pixels; g = where he's looking; q.w = blink.
enum Faces {
    static let src = """

    static float smin(float a, float b, float k) { float h = clamp(.5 + .5 * (b - a) / k, 0., 1.); return mix(b, a, h) - k * h * (1. - h); }
    static float4 over(float4 top, float4 under) { return top + under * (1. - top.a); }
    static float4 pm(float3 c, float a) { return float4(c * a, a); }

    // ---- Big Guy: a felt creature leaning on the edge, marched in three dimensions ----
    static float ell(float3 p, float3 r) { float k0 = length(p / r), k1 = length(p / (r * r)); return k0 * (k0 - 1.) / k1; }
    static float2 bigMap(float3 p, constant U &u) {
        float t = u.p.x, lev = u.p.y, br = sin(t * 1.7) * .012; float4 m = u.m;
        float hop = m.w * .03 * sin(t * 13.) + m.z * lev * .05;
        float3 q = p - float3(0, -.12 + hop + m.x * .03, 0);
        q.xy = float2x2(cos(m.x * .10), -sin(m.x * .10), sin(m.x * .10), cos(m.x * .10)) * q.xy;   // tilts his head to listen
        float sq = 1. + br + lev * .05 * m.z;
        float d = ell(q, float3(.60 / sqrt(sq), .60 * sq, .50));
        d = smin(d, ell(q - float3(0, -.34, .02), float3(.68, .40, .48)), .22);
        float3 e = q; e.x = abs(e.x);
        d = smin(d, ell(e - float3(.40, .46, -.02), float3(.15, .17 + .03 * m.x, .10)), .09);            // ears
        float tuft = ell(q - float3(.02 + .02 * sin(t * 2.), .60, .06), float3(.05, .15, .05));
        tuft = min(tuft, ell(q - float3(-.08, .57, .05), float3(.045, .11, .045))); tuft = min(tuft, ell(q - float3(.11, .56, .05), float3(.045, .10, .045)));
        d = smin(d, tuft, .05);
        float2 res = float2(d, 1.);
        float eye = length(e - float3(.205, .13, .405)) - .175; if (eye < res.x) res = float2(eye, 2.);
        float3 h = p; h.x = abs(h.x); float tap = m.y * .05 * max(0., sin(t * 7. + (p.x > 0 ? 1.6 : 0.)));
        h -= float3(.52, -.74 + tap, .42);
        float hand = ell(h, float3(.17, .125, .13)); hand = smin(hand, ell(h - float3(-.09, -.04, .08), float3(.055, .10, .06)), .035); hand = smin(hand, ell(h - float3(.0, -.05, .10), float3(.055, .11, .06)), .03); hand = smin(hand, ell(h - float3(.09, -.04, .08), float3(.055, .10, .06)), .035);
        if (hand < res.x) res = float2(hand, 3.);
        return res;
    }
    fragment float4 f_big(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float2 uv = in.uv * 1.02; float t = u.p.x, lev = u.p.y; float4 m = u.m; float blink = u.q.w;
        float3 ro = float3(uv, 3.), rd = float3(0, 0, -1); float z = 1.6; float2 h = 0; float near = 1.;
        for (int i = 0; i < 56; i++) { h = bigMap(ro + rd * z, u); near = min(near, h.x); if (h.x < .002 || z > 4.2) break; z += h.x * .85; }
        if (h.x > .01) { float a = smoothstep(.02, 0., near) * .0; return float4(0, 0, 0, a); }
        float3 p = ro + rd * z; float2 e = float2(.004, 0);
        float3 n = normalize(float3(bigMap(p + e.xyy, u).x - bigMap(p - e.xyy, u).x, bigMap(p + e.yxy, u).x - bigMap(p - e.yxy, u).x, bigMap(p + e.yyx, u).x - bigMap(p - e.yyx, u).x));
        float3 body = mix(float3(1., .47, .10), float3(.98, .23, .10), m.w * .7), col;
        float3 L = normalize(float3(-.45, .75, .65)); float hop = m.w * .03 * sin(t * 13.) + m.z * lev * .05;
        float3 q = p - float3(0, -.12 + hop + m.x * .03, 0); q.xy = float2x2(cos(m.x * .10), -sin(m.x * .10), sin(m.x * .10), cos(m.x * .10)) * q.xy;
        float fuzz = fbm(p.xy * 38. + p.z * 21.) - .5, dif = clamp(dot(n, L) * .55 + .5, 0., 1.), rim = pow(1. - clamp(n.z, 0., 1.), 2.2);
        float ao = clamp(bigMap(p + n * .12, u).x / .12, .35, 1.);
        if (h.y < 1.5 || h.y > 2.5) {
            col = body * (.52 + .62 * dif) * (1. + fuzz * .34) + rim * float3(1., .78, .5) * .35;
            float3 belly = float3(1., .80, .52); if (h.y < 1.5) col = mix(col, belly * (.55 + .6 * dif) * (1. + fuzz * .3), smoothstep(.10, -.02, length((q.xy - float2(0, -.50)) / float2(1.25, 1.)) - .22) * .9);
            if (h.y < 1.5 && q.z > 0.) {
                // mouth: opens with the sound, sets hard when he's pushing
                float open = m.z * (.02 + lev * .17) + m.x * .012, wide = mix(.17, .12, m.z) + m.w * .02, bend = mix(.055, -.025, m.w) * (1. - m.z * .7);
                float2 k = q.xy - float2(m.y * .05, -.185); k.y -= (k.x * k.x) / (wide * wide) * bend - bend * .5;
                float mouth = length(float2(k.x / wide, k.y / (open + .018))) - 1.;
                col = mix(col, mix(float3(.26, .05, .07), float3(.93, .36, .38), smoothstep(-.02, -.10, k.y) * step(.05, open)), smoothstep(.12, 0., mouth));
                float2 c = float2(abs(q.x) - .40, q.y + .07); col = mix(col, float3(1., .42, .34) * (.7 + .4 * dif), smoothstep(.10, .03, length(c)) * .5);
            }
            if (h.y > 2.5) col *= 1.05;
        } else {
            float side = sign(q.x); float3 c = float3(.205 * side, .13, .405); float3 d = normalize(q - c);
            float2 look = float2(u.g.x * .55 - side * .06 * (1. - m.y), u.g.y * .5 + m.y * .55); float3 to = normalize(float3(look, 1.));
            float ang = acos(clamp(dot(d, to), -1., 1.)), pup = .46 + m.x * .09 - m.w * .10;
            col = float3(.99, .985, .95) * (.70 + .36 * dif); col = mix(col, float3(.09, .06, .10), smoothstep(pup + .04, pup - .02, ang));
            col += smoothstep(.17, .12, length(d.xy - float2(-.24, .34))) * .95 + smoothstep(.09, .05, length(d.xy - float2(.18, -.16))) * .35;
            // eyelids: blinking, a heavy thinking look, and a slant when he means it
            float lid = mix(.74, .95, m.x) - m.y * .42 - m.w * .30 - side * d.x * m.w * -.62; lid = mix(lid, -1.05, blink);
            float cover = smoothstep(lid - .03, lid + .03, d.y);
            col = mix(col, body * (.55 + .55 * dif) * (1. + fuzz * .3), cover); col *= 1. - .45 * smoothstep(.09, 0., abs(d.y - lid + .05)) * (1. - cover);
            col = mix(col, body * (.55 + .5 * dif), smoothstep(-.74, -.84, d.y));
        }
        col *= mix(.62, 1., ao); float a = smoothstep(.012, .0, near);
        return pm(clamp(col, 0., 1.), a);
    }

    // ---- Fight Night: your cornerman, printed in two inks that don't quite line up ----
    static float box2(float2 p, float2 b, float r) { float2 q = abs(p) - b + r; return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r; }
    static float2 rot(float2 p, float a) { return float2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y); }
    static float dots(float2 uv, float ang, float cell, float dark) { float2 g = rot(uv, ang) / cell; float d = length(fract(g) - .5); float r = sqrt(clamp(dark, 0., 1.)) * .74; return smoothstep(r + .10, r - .10, d); }
    fragment float4 f_fight(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float2 uv = in.uv; float t = u.p.x, lev = u.p.y, aa = 2.5 / u.p.w; float4 m = u.m; float blink = u.q.w;
        float cell = max(.052, 7. / u.p.w); float3 INK = float3(.106, .063, .20), RED = float3(.86, .06, .16), PAPER = float3(1., .95, .80);
        float an = atan2(uv.y, uv.x), r = length(uv);
        // the burst behind him: turns slowly, jumps out when he's pushing
        float spikes = 18., k = abs(fract(an / 6.28318 * spikes + t * .035) - .5) * 2.; float R = mix(.80, .97, k) + m.w * .02 * sin(t * 16.) - .02 + lev * .03 * m.z;
        float4 o = pm(mix(PAPER, RED, m.w), smoothstep(aa, -aa, r - R));
        o = over(pm(mix(RED, PAPER, m.w), smoothstep(aa, -aa, abs(r - R + .05) - .012) * .0), o);
        float nod = sin(t * 1.4) * .008 + m.z * lev * .025 - m.y * .02; float2 p = uv - float2(u.g.x * .02, nod - .03); p = rot(p, m.x * .09 - m.y * .06);
        float neck = box2(p - float2(0, -.62), float2(.27, .22), .08), towel = min(box2(rot(p - float2(-.27, -.70), -.35), float2(.10, .26), .05), box2(rot(p - float2(.27, -.70), .35), float2(.10, .26), .05));
        float head = smin(box2(p - float2(0, .02), float2(.40, .42), .30), box2(p - float2(0, -.24), float2(.36, .25), .17), .10);
        float ears = box2(float2(abs(p.x) - .43, p.y + .02), float2(.065, .12), .06); float skin = min(min(head, ears), neck);
        float disk = smoothstep(aa, -aa, r - .97);
        o = over(pm(PAPER, smoothstep(aa, -aa, skin) * disk), o);
        // shading, as dots of ink. Lit from the left.
        float3 n = float3(p.x / .47, (p.y + .05) / .55, 0); n.z = sqrt(max(0., 1. - dot(n.xy, n.xy))); float lit = dot(normalize(n + float3(0, 0, .1)), normalize(float3(-.55, .45, .7)));
        float dark = smoothstep(.72, -.35, lit) * .85; dark = max(dark, smoothstep(.10, -.05, p.y + .42 + .1 * p.x) * .30);
        dark += smoothstep(.09, .0, length((p - float2(.045, -.09)) / float2(1., 1.25)) - .04) * .30;                    // nose shadow
        dark += smoothstep(.0, -.12, p.y + .22) * .16 * step(head, 0.);                                                                  // stubble
        if (neck < 0. && head > 0.) dark = .72;
        float red = smoothstep(.17, .06, length(float2(abs(p.x) - .25, p.y + .13))) * .55 + m.w * .35;                                    // cheeks, in the second ink
        float2 off = float2(.014, -.010);
        o = over(pm(RED, dots(uv + off, 1.31, cell, red) * smoothstep(aa, -aa, skin) * disk * .95), o);
        o = over(pm(INK, dots(uv, .39, cell, dark) * smoothstep(aa, -aa, skin) * disk), o);
        o = over(pm(INK, smoothstep(aa, -aa, abs(skin) - .011) * disk), o);
        o = over(pm(PAPER, smoothstep(aa, -aa, towel) * disk), o); o = over(pm(INK, smoothstep(aa, -aa, abs(towel) - .011) * disk), o);
        // eyes
        float2 q = float2(abs(p.x) - .165, p.y - .055); float side = sign(p.x);
        float open = mix(.052, .070, m.x) - m.y * .018 - m.w * .016; open *= 1. - blink * .93; float eye = length(q / float2(.088, max(open, .006))) - 1.;
        o = over(pm(PAPER, smoothstep(.12, -.12, eye)), o);
        float2 iris = float2(p.x - side * .165 - u.g.x * .038, p.y - .055 - u.g.y * .022 - m.y * .02); o = over(pm(INK, smoothstep(aa, -aa, length(iris) - .037) * smoothstep(.12, -.12, eye)), o);
        o = over(pm(INK, smoothstep(aa, -aa, (abs(eye) * .05 - .010))), o);
        // brows do most of his talking
        float2 b = float2(abs(p.x) - .17, p.y - .165 - m.x * .045 + m.w * .045 - m.y * .05 * side); b = rot(b, mix(-.10, .42, m.w) * -1. + m.x * .08); o = over(pm(INK, smoothstep(aa, -aa, box2(b, float2(.125, .036), .030))), o);
        // nose, mouth and moustache
        float nose = abs(length(float2(p.x, (p.y + .115) * 1.25)) - .066) - .010; o = over(pm(INK, smoothstep(aa, -aa, nose) * smoothstep(-.09, -.12, p.y)), o);
        float gap = m.z * lev * .11 + m.w * .012; float mouth = box2(p - float2(0, -.345 - gap * .5), float2(.095, .012 + gap), .012 + gap * .6); o = over(pm(INK, smoothstep(aa, -aa, mouth)), o);
        if (gap > .03) o = over(pm(RED, smoothstep(aa, -aa, box2(p - float2(0, -.355 - gap), float2(.055, .022), .02))), o);
        float2 w = float2(abs(p.x), p.y + .225 + sin(p.x * 60.) * .003 - m.z * lev * .018); float tash = smin(ell(float3(w - float2(.085, 0), 0), float3(.115, .058, 1)), ell(float3(rot(w - float2(.19, -.035), .55), 0), float3(.085, .034, 1)), .03); o = over(pm(INK, smoothstep(aa, -aa, tash)), o);
        // flat cap, red under black and slightly out of register
        float2 c = p - float2(-.015, .335); float cap = smin(ell(float3(c - float2(0, .06), 0), float3(.50, .235, 1)), box2(c - float2(0, -.03), float2(.44, .06), .05), .06), peak = ell(float3(rot(c - float2(-.05, -.105), .03), 0), float3(.46, .062, 1));
        float2 c2 = c + float2(.018, -.014); float capR = smin(ell(float3(c2 - float2(0, .06), 0), float3(.50, .235, 1)), box2(c2 - float2(0, -.03), float2(.44, .06), .05), .06);
        o = over(pm(RED, smoothstep(aa, -aa, capR)), o); float weave = smoothstep(.30, -.15, c.x + c.y * .5) * .30 + .52; o = over(pm(INK, smoothstep(aa, -aa, cap) * dots(uv, .39, cell, weave + .20)), o);
        o = over(pm(INK, smoothstep(aa, -aa, min(peak, abs(cap) - .012))), o);
        o *= 1. - .10 * step(.80, n2(uv * u.p.w * .22)) * o.a;   // worn type
        return o;
    }

    // ---- Magic Eye: a tuning valve. The dark wedge closes as sound gets louder ----
    fragment float4 f_eye(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float2 uv = in.uv; float t = u.p.x, lev = u.p.y, aa = 2.5 / u.p.w; float4 m = u.m; float r = length(uv), an = atan2(uv.x, -uv.y);   // 0 at the bottom
        float3 G = mix(float3(.32, 1., .58), float3(1., .74, .26), m.y); G = mix(G, float3(1., .30, .14), m.w);
        float4 o = 0;
        // brass bezel, turned on a lathe
        float brush = .5 + .5 * n2(float2(r * 90., an * 2.)); float sheen = .55 + .45 * pow(abs(cos(an * 1. + .7)), 6.) + .25 * pow(abs(sin(an * 1. + .2)), 14.);
        float3 brass = float3(.80, .58, .28) * (sheen * .85 + brush * .18); brass *= 1. - .55 * smoothstep(.86, .80, r) ; brass += float3(1., .85, .55) * smoothstep(.02, 0., abs(r - .925)) * .35;
        o = pm(brass, smoothstep(aa, -aa, r - .955));
        float dish = smoothstep(aa, -aa, r - .80); o = over(pm(float3(.045, .02, .02), dish), o);
        // the glowing target: a shallow cone seen from above
        float2 look = u.g.xy * .075; float2 q = uv - look * .5; float rr = length(q), a2 = atan2(q.x, -q.y) + m.y * sin(t * 2.6) * 1.5 * m.y; a2 = atan2(sin(a2), cos(a2));
        float idle = .95 + .16 * sin(t * 1.2), wedge = mix(idle, 1.15 - lev * 1.25, max(m.x, m.z)); wedge = mix(wedge, .62, m.y); wedge = mix(wedge, .10 + .10 * sin(t * 11.), m.w); wedge += u.q.w * .0; wedge = max(wedge, .02);
        float ring = smoothstep(aa * 2., -aa * 2., rr - .715) * smoothstep(-aa * 2., aa * 2., rr - .27);
        float lit = smoothstep(-.035, .035, abs(a2) - wedge); float edge = exp(-abs(abs(a2) - wedge) * 16.) * step(wedge, abs(a2));
        float fall = mix(1.05, .52, smoothstep(.27, .72, rr)); float grain = .90 + .10 * n2(q * 60.); float flick = .96 + .04 * sin(t * 47.) * sin(t * 13.); float dim = 1. - .85 * u.q.w;
        float3 glow = G * (lit * fall * grain + edge * .55) * flick * dim; glow += G * .055; glow = mix(glow, glow + .35 * G.gbr * 0. + float3(.35) * lit * smoothstep(.45, .27, rr), .55);
        o = over(pm(clamp(glow, 0., 1.), ring), o);
        float spill = (exp(-max(0., rr - .70) * 14.) * smoothstep(.70, .74, rr)) * .5 * dish * dim; o.rgb += G * spill * mix(.35, 1., lit);
        // the cap in the middle is his pupil
        float2 c = uv - look * 1.5; float cr = length(c); o = over(pm(float3(.03, .015, .02) + .10 * smoothstep(.25, 0., length(c - float2(-.07, .09))), smoothstep(aa, -aa, cr - (.245 - m.x * .02 + m.w * .02))), o);
        o.rgb += G * smoothstep(.02, 0., abs(cr - .245)) * .25 * dish; float heater = exp(-length(c - float2(0, -.02)) * 26.) * (.75 + .25 * sin(t * 2.)); o.rgb += float3(1., .42, .12) * heater * dish;
        // thick glass over all of it
        float2 hl = uv - float2(-.30, .40); float gl = smoothstep(.20, .0, length(rot(hl, .65) / float2(1.7, .55))) * .38 + smoothstep(.03, 0., abs(r - .755)) * smoothstep(.2, 1., uv.y) * .35; o.rgb += gl * dish; o.rgb = min(o.rgb, o.a);
        float halo = smoothstep(1., .955, r) * smoothstep(.95, .96, r) * .25; o = over(o, pm(float3(0), halo));
        return o;
    }

    // ---- Ink: one drop, alive on wet paper ----
    static float blot(float2 p, constant U &u) {
        float t = u.p.x, lev = u.p.y; float4 m = u.m; float a = atan2(p.y, p.x), r = length(p);
        float n = fbm(float2(cos(a), sin(a)) * 1.5 + float2(t * .11, -t * .07)) - .47;
        float R = .50 + .012 * sin(t * 1.5) + n * .17 + m.x * .035;
        R += m.z * (lev * .13 * sin(a * 5. + t * 5.) * .6 + lev * .10) + m.x * lev * .07 * sin(a * 9. - t * 8.);
        float2 rim = float2(cos(a), sin(a)); float sp = n2(rim * 3.4 + 40.); float beat = floor(t * 2.2) * 1.7; float spike = pow(max(0., n2(rim * 4.6 + float2(20. + beat, 9. - beat))), 5.); R += m.w * (spike * .62 + .03 * sp);
        float d = r - R;
        for (int i = 0; i < 5; i++) { float fi = float(i), w = t * (.22 + .06 * fi) * (1. + m.y * 5.) + fi * 1.9; float rad = mix(.66 + .09 * sin(t * .5 + fi * 2.), .56 + .05 * fi, m.y); float2 c = float2(cos(w), sin(w * mix(.9, 1., m.y))) * rad; d = smin(d, length(p - c) - (.035 + .022 * n2(float2(fi * 7., t * .3))) * (1. + m.y * .5), .13); }
        return d;
    }
    fragment float4 f_ink(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float2 uv = in.uv * 1.04; float t = u.p.x, lev = u.p.y, aa = 3. / u.p.w; float4 m = u.m; float d = blot(uv, u);
        float3 DEEP = float3(.055, .085, .185), WASH = float3(.20, .33, .55), SEAL = float3(.73, .13, .08);
        float gr = fbm(uv * 9. + 3.), fine = n2(uv * 46.); float feather = .010 + .030 * gr;
        float body = smoothstep(feather, -feather, d); float in1 = smoothstep(.0, -.26, d);
        // darker where it pooled, paler where the water pushed it: how a real wash dries
        float pool = exp(-abs(d + .025) * 34.) * .55; float flow = fbm(uv * 2.6 + float2(t * .05, sin(t * .13)) + fbm(uv * 3. - t * .04) * 1.3);
        float dens = clamp(.70 + pool + (flow - .5) * .85 + in1 * .20 - (fine - .5) * .10, .35, 1.); float3 col = mix(WASH, DEEP, smoothstep(.45, .92, dens)); col = mix(col, SEAL * .9, m.w * smoothstep(.15, .8, flow + .35) * .85);
        col = mix(col, mix(col, float3(.42, .30, .12), .45), m.y * smoothstep(.4, .7, flow));
        float4 o = pm(col, body * mix(.80, 1., dens)); float bleed = smoothstep(.12, 0., d) * (1. - body) * .22 * gr * 2.; o = over(o, pm(WASH, bleed));
        // two bare spots of paper for eyes
        float3 PAPER = float3(.90, .945, .915); float2 look = u.g.xy * .085 + float2(0, m.y * .05 + .06); float2 q = uv - look; float s = sign(q.x); q.x = abs(q.x) - .135;
        float tall = (mix(.078, .094, m.x) - m.y * .022) * (1. - .92 * u.q.w); q = float2(q.x + q.y * .10 * -1., q.y); float cut = m.w * smoothstep(-.02, .03, q.y - .025 - q.x * .75); 
        float eye = length(q / float2(.044 + m.x * .006, max(.006, tall))) - 1.; o = over(pm(PAPER, smoothstep(.18, -.12, eye) * (1. - cut) * body), o);
        o = over(pm(DEEP, smoothstep(aa, -aa, length(q - float2(-s * .0 + u.g.x * .012 * s, u.g.y * .02 - .006)) - .019) * (1. - u.q.w) * body), o);
        float mouth = length((uv - look * .8 - float2(0, -.165)) / float2(.040 + lev * .02, .008 + lev * .075)) - 1.; o = over(pm(PAPER, smoothstep(.2, -.2, mouth) * m.z * smoothstep(.02, .12, lev) * body), o);
        return o;
    }
    """
}
