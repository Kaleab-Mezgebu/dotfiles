void main() {
    vec2 p = place(), pole = vec2(.16, .06), q = p - pole;
    float r = length(q), a = atan(q.y, q.x), ground = -.30 + noise(vec2(p.x * 1.8 + 2., 1.)) * .13 + noise(vec2(p.x * 6., 3.)) * .03;
    vec3 c = mix(mix(bg.rgb * .60, c1.rgb, .09), bg.rgb * .15, smoothstep(-.30, .40, p.y));
    float n = 150., id = floor(r * n), f = (fract(r * n) - .5) / n * res.y;   // thin rings, distance in pixels
    for (int k = 0; k < 2; k++) {
        float h = hash(vec2(id, 3.7 + float(k) * 9.)), h2 = hash(vec2(id, 11.3 + float(k) * 5.)), h3 = hash(vec2(id, 23.1 + float(k)));
        float len = (.35 + .75 * h2) * smoothstep(0., 60., time + 45.);
        float start = h * TAU - time * .012;
        float s = mod(a - start, TAU);
        float arc = step(s, len) * smoothstep(0., .5 * len, s) * smoothstep(len, len - .01 / max(r, .05), s);
        vec3 tone = mix(mix(ink.rgb, vec3(1), .3), h3 < .35 ? c1.rgb : c2.rgb, h3 < .55 ? .65 : .1);
        c += tone * arc * exp(-f * f * 1.1) * (.10 + .62 * h3 * h3) * step(.25, h2);
    }
    c += mix(ink.rgb, vec3(1), .5) * exp(-r * r * 90000.) * .8;
    float px = 1.2 / res.y;
    c = mix(c, bg.rgb * .07, smoothstep(px, -px, p.y - ground));
    show(c);
}
