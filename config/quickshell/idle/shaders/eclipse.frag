void main() {
    vec2 p = place(); p.y -= .02;
    float t = time * .05, r = length(p), a = atan(p.y, p.x), R = .205;
    float x = max(r - R, 0.);
    vec2 dir = p / max(r, 1e-4);
    float rays = noise(dir * 2.2 + t) * .6 + noise(dir * 5. - t * 1.3 + r * .6) * .4;
    rays = smoothstep(.15, .95, rays);
    float breath = 1. + .08 * sin(time * .35);
    float corona = exp(-x * 26.) * .85 + exp(-x * (7. + 9. * (1. - rays))) * .42 * (.35 + rays) * breath;
    float at = 2.2 - time * .035;                               // the bright bead moves around the edge
    float bead = max(dot(dir, vec2(cos(at), sin(at))), 0.);
    float rim = exp(-abs(r - R) * 520.) * (.25 + .75 * pow(bead, 6.));
    float flare = exp(-length(p - R * vec2(cos(at), sin(at))) * 20.) * .8;
    float out_ = smoothstep(R - .0012, R + .0012, r);
    vec3 glow = mix(c1.rgb, vec3(1), .5 * exp(-x * 40.));
    vec3 c = bg.rgb * .14 + glow * corona * out_;
    c += mix(c1.rgb, vec3(1), .75) * (rim + flare * (.04 + .96 * out_));
    vec2 g = p * 95.; vec2 id = floor(g); float h = hash(id);   // a few faint stars
    float star = step(.985, h) * smoothstep(.11, .0, length(fract(g) - .5 - .3 * (vec2(hash(id + 3.), hash(id + 7.)) - .5)));
    c += ink.rgb * star * (.2 + .25 * sin(time * .6 + h * 900.)) * smoothstep(.28, .7, r);
    show(c);
}
