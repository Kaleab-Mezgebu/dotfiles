void main() {
    vec2 p = place();
    float cyc = .5 - .5 * cos(time * TAU / 90.);                // a dawn that comes and goes
    float R = 1.9; vec2 mid = vec2(0, -R - .12);
    float d = length(p - mid) - R;                              // height above the edge of the planet
    float along = p.x - mix(-.34, .20, cyc);
    float near = exp(-along * along * 3.2);
    float power = mix(.35, 1., cyc);
    float air = exp(-max(d, 0.) * mix(26., 11., near * power)) * (.12 + .88 * near) * power;
    float thin = exp(-abs(d) * 330.) * (.10 + 1.3 * near * power);
    float sun = exp(-length(vec2(along * .55, d - .004)) * 17.) * power;
    vec3 sky = bg.rgb * .16;
    vec3 warm = mix(c1.rgb, vec3(1), .25), cool = mix(c2.rgb, c1.rgb, .35 + .65 * near);
    vec3 c = sky + (d > 0. ? cool * air * .55 + warm * air * air * .5 : vec3(0));
    c = d > 0. ? c : bg.rgb * .10 + c1.rgb * exp(d * 60.) * near * .10 * power;
    c += mix(warm, vec3(1), .6) * (thin + sun * sun * 1.4 * smoothstep(-.012, .004, d) + sun * .18);
    vec2 g = p * 80.; vec2 id = floor(g); float h = hash(id);
    float star = step(.982, h) * smoothstep(.12, 0., length(fract(g) - .5 - .3 * (vec2(hash(id + 3.), hash(id + 7.)) - .5)));
    c += ink.rgb * star * (.45 * h) * smoothstep(.06, .4, d) * (1. - air);
    show(c);
}
