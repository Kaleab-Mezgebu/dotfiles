// Curtains of light over a still lake
vec3 sky(vec2 q) {
    vec3 c = mix(mix(bg.rgb * .55, c2.rgb, .07), bg.rgb * .12, smoothstep(-.25, .45, q.y));
    for (int i = 0; i < 3; i++) {
        float k = float(i), t = time * (.022 + .006 * k) + k * 13.7;
        // The curtain is a winding line on the ground, seen from below: march a little way through it
        float sum = 0., tint = 0.;
        float slow = smoothstep(-.28, .42, smoothNoise(vec2(q.x * 1.25 - t * 1.6, t * 1.7 + k * 3.)));
        if (slow < .01 || q.y < -.30 + .10 * k) continue;
        float sway = 5. * smoothNoise(vec2(q.x * 2.4 + k * 4.6, t)), ripple = .05 * smoothNoise(vec2(q.x * 4.5 + k * 9. - t * 2., t * 2.));
        for (int j = 0; j < 6; j++) {
            float z = (float(j) + .5) / 6.;
            float x = q.x * (1. + z * .55) + k * 2.3;
            float base = -.06 + .10 * k + z * .055 + .20 * smoothNoise(vec2(x * 1.5 + t * 1.5, t + z * .7 + k * 5.)) + ripple;
            float ray = .35 + .65 * noise(vec2(x * 17. + sway, t * 5. + z * 1.5));
            float y = q.y - base;
            float part = smoothstep(-.030, .018, y) * exp(-max(y, 0.) * mix(12., 4.8, ray)) * ray;
            sum += part; tint += part * clamp(y * 3.0, 0., 1.);
        }
        tint /= sum + 1e-3; sum /= 6.;
        vec3 tone = mix(c2.rgb, c1.rgb, smoothstep(.12, .85, tint + .16 * k));
        c += tone * sum * slow * (1.75 - .38 * k);
    }
    vec2 g = q * 85.; vec2 id = floor(g); float h = hash(id);
    c += ink.rgb * step(.984, h) * smoothstep(.12, 0., length(fract(g) - .5 - .3 * (vec2(hash(id + 3.), hash(id + 7.)) - .5))) * .5 * smoothstep(-.1, .2, q.y);
    return c;
}
float hills(float x) {     // the far shore
    return .028 + .085 * smoothstep(-.5, .6, smoothNoise(vec2(x * 1.7 + 4., 2.))) + .016 * smoothNoise(vec2(x * 6. + 4., 7.)) + .003 * smoothNoise(vec2(x * 31., 7.));
}
void main() {
    vec2 p = place(), q = p; float shore = -.25, px = 1. / res.y;
    bool below = p.y < shore; float dd = max(shore - p.y, 0.);
    if (below) { q.y = shore + dd * 1.05; q.x += smoothNoise(vec2(p.x * 3., p.y * 60. - time * .3)) * .018 * smoothstep(0., .12, dd); }
    vec3 c = sky(q);
    c = mix(c, bg.rgb * .10, smoothstep(px, -px, q.y - shore - hills(q.x)));
    if (below) { c = c * mix(.70, .34, smoothstep(0., .25, dd)) + bg.rgb * .03; c += c2.rgb * .05 * exp(-dd * 160.); }
    show(1. - exp(-c * 1.12));
}
