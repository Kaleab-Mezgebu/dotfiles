#version 440
// One glass, seen a little from above. The liquid can have up to five layers; it sways, and it can be poured.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix; float qt_Opacity;
    float time;
    vec2 res;                           // size in pixels
    vec4 bg; vec4 ink;                  // the theme
    vec4 c0; vec4 c1; vec4 c2; vec4 c3; vec4 c4;    // the layers, from the bottom up
    vec4 tops;                          // where the first four layers end, as a part of the liquid
    vec4 shape;                         // the rim and the foot (pixels from the top), half the width there
    vec4 state;                         // how full (0 to 1), how much it sways, how much is poured, how dim
    vec4 mark;                          // a limit: how high (0 to 1; below 0: none), 1 when reached, light theme
};

float line(float d, float w) { return smoothstep(w * .5 + .6, w * .5 - .4, abs(d)); }
vec4 over(vec4 a, vec4 b) { return b + a * (1. - b.a); }        // b on top of a, both with their alpha in them
vec4 ink_(vec3 c, float a) { a = clamp(a, 0., 1.); return vec4(c * a, a); }

void main() {
    vec2 p = qt_TexCoord0 * res; float rim = shape.x, foot = shape.y, x = p.x - res.x * .5, y = p.y;
    float wide = mix(shape.z, shape.w, clamp((y - rim) / (foot - rim), 0., 1.)), flat_ = shape.z * .175;      // flat_: how round the ellipses look
    float u = clamp(x / wide, -1., 1.), arc = sqrt(1. - u * u);
    vec4 o = vec4(0.);

    // ---- The table: a shadow, and light that fell through the drink ----
    vec2 s = vec2(x / (shape.w * 1.75), (y - foot - 3.) / (flat_ * 1.05)); float under = exp(-dot(s, s) * 2.4);
    o = over(o, ink_(vec3(0.), under * mix(.46, .20, mark.z)));
    vec2 g = vec2((x - shape.w * .28) / (shape.w * 1.5), (y - foot - 6.) / (flat_ * .95)); o = over(o, ink_(c0.rgb, exp(-dot(g, g) * 3.4) * .30 * smoothstep(0., .25, state.x)));

    // ---- The body of the glass, its foot round like the rim ----
    float R = 11., low = foot + flat_ * .42 * (arc - 1.);
    vec2 q = vec2(abs(x) - (wide - R), y - (low - R)); float body = q.y > 0. ? length(max(q, 0.)) + min(max(q.x, q.y), 0.) - R : q.x - R;
    float in_ = smoothstep(.6, -.6, body) * smoothstep(rim - flat_ * arc - .5, rim - flat_ * arc + .8, y);
    vec3 shine = mix(mix(ink.rgb, vec3(1.), .7), ink.rgb, mark.z);
    o = over(o, ink_(shine, in_ * (.030 + .10 * pow(abs(u), 5.) + .035 * smoothstep(.3, -.9, u))));

    // ---- The liquid ----
    float wall = 3.4, bed = foot - 10., r = wide - wall, v = clamp(x / r, -1., 1.), a = sqrt(1. - v * v), ry = flat_ * r / shape.z;
    float top = rim + flat_ + 5., lev = bed - (bed - top) * state.x;                          // the middle of the surface
    float t = time, sway = state.y, tilt = sway * sin(t * 6.4) * 5.5 * v + sway * sin(t * 9.1 + v * 3.2) * 1.3 + state.z * sin(t * 13. + v * 7.) * .7;
    float mid = lev + tilt, front = mid + ry * a, back = mid - ry * a;
    float R2 = 9., low2 = bed + 3. + flat_ * .42 * (a - 1.);
    vec2 q2 = vec2(abs(x) - (r - R2), y - (low2 - R2)); float d2 = q2.y > 0. ? length(max(q2, 0.)) + min(max(q2.x, q2.y), 0.) - R2 : q2.x - R2;
    float wet = smoothstep(.6, -.6, d2) * smoothstep(.0, .012, state.x);
    // What is poured, behind the front of the glass
    float fall = state.z * smoothstep(13., 42., y) * smoothstep(back + ry + 2., back + ry - 1., y), thin = mix(2.9, 1.7, clamp(y / max(lev, 1.), 0., 1.)) + .35 * sin(y * .12 - t * 16.);
    vec3 newest = state.x < .001 ? c0.rgb : tops.x > .999 ? c0.rgb : tops.y > .999 ? c1.rgb : tops.z > .999 ? c2.rgb : tops.w > .999 ? c3.rgb : c4.rgb;
    if (wet > 0.) {
        float h = (bed - (y - ry * a)) / max(bed - mid, 1.), soft = 1.6 / max(bed - lev, 6.);       // how high in the liquid; the layers are round too
        vec3 c = c0.rgb;
        c = mix(c, c1.rgb, smoothstep(tops.x - soft, tops.x + soft, h)); c = mix(c, c2.rgb, smoothstep(tops.y - soft, tops.y + soft, h));
        c = mix(c, c3.rgb, smoothstep(tops.z - soft, tops.z + soft, h)); c = mix(c, c4.rgb, smoothstep(tops.w - soft, tops.w + soft, h));
        float deep = clamp((y - mid) / max(bed - top, 1.), 0., 1.);
        c = mix(c, bg.rgb, .02 + .27 * deep * (1. - .5 * mark.z));                            // deeper means darker
        c = mix(c, bg.rgb, .24 * pow(abs(v), 4.));                                            // and thicker at the sides
        c = mix(c, vec3(1.), .13 * exp(-pow((v + .42) * 2.6, 2.)) + .10 * exp(-pow((v - .80) * 9., 2.)));
        c = mix(c, vec3(1.), .16 * exp(-pow((y - low2 + 5.) / 4., 2.)) * a);                  // light gathers at the bottom
        o = over(o, ink_(c, wet * smoothstep(front + .7, front - .7, 2. * front - y) * .96));
        // The surface
        float e = length(vec2(x / r, (y - mid) / ry)), disc = smoothstep(1. + .7 / ry, 1. - .7 / ry, e) * smoothstep(.0, .012, state.x);
        vec3 face = mix(newest, vec3(1.), .20 + .10 * v - .07 * (y - mid) / ry);
        face = mix(face, vec3(1.), .30 * smoothstep(.80, .97, e));                            // where it clings to the glass
        face = mix(face, vec3(1.), state.z * .28 * sin(e * 19. - t * 15.) * exp(-e * 2.4));   // rings from what falls in
        o = over(o, ink_(face, disc));
    }
    o = over(o, ink_(mix(newest, vec3(1.), .22 + .25 * exp(-pow((x + .8) / 1.1, 2.))), fall * smoothstep(thin + .6, thin - .6, abs(x)) * .95));

    // ---- The front of the glass ----
    float side = line(body, 1.25) * step(rim, y) * (.34 + .22 * smoothstep(.2, -1., u));
    o = over(o, ink_(shine, side));
    float e = (length(vec2(x / shape.z, (y - rim) / flat_)) - 1.) * mix(flat_, shape.z, smoothstep(.5, 1., abs(x / shape.z)));
    o = over(o, ink_(shine, line(e, 1.25) * (y > rim ? .62 : .40)));
    o = over(o, ink_(shine, in_ * .17 * exp(-pow((y - low + 4.6) / 1.9, 2.)) * a));           // the thick foot
    float glint = exp(-pow((u + .74) * wide / 1.7, 2.)) * smoothstep(rim + 13., rim + 26., y) * smoothstep(foot - 18., foot - 34., y);
    o = over(o, ink_(vec3(1.), glint * .34));
    o = over(o, ink_(vec3(1.), exp(-pow((u - .84) * wide / 1.2, 2.)) * smoothstep(rim + 13., rim + 40., y) * smoothstep(foot - 70., foot - 100., y) * .16));
    // A limit, etched into the glass
    if (mark.x >= 0.) {
        float m = bed - (bed - top) * mark.x + ry * a, w = line(y - m, 1.7) * step(abs(x), wide - 1.);
        o = over(o, ink_(shine, w * .85 * (mark.y > .5 ? 1. : step(.42, fract((asin(v) + 1.5708) * 4.4)))));
    }
    fragColor = o * qt_Opacity * (1. - state.w);
}
