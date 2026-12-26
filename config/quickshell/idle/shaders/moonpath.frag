void main() {
    vec2 p = place(); float hz = -.06, px = 1.2 / res.y;
    vec2 m = vec2(0, .17); float R = .083, r = length(p - m);
    vec3 top = bg.rgb * .22, low = mix(bg.rgb * .75, c1.rgb, .10);
    vec3 c;
    if (p.y > hz) {
        c = mix(low, top, smoothstep(hz, .42, p.y));
        c += c1.rgb * (exp(-r * 4.5) * .17 + exp(-max(r - R, 0.) * 24.) * .20);
        vec3 disc = mix(c1.rgb, vec3(1), .38) * mix(.80, 1.02, smoothstep(-R, R, p.y - m.y));
        c = mix(c, disc, smoothstep(px, -px, r - R));
        float cloud = smoothstep(.50, .85, noise(vec2(p.x * 1.5 - time * .012, p.y * 15.)) ) * exp(-pow((p.y - .115) * 13., 2.));
        c = mix(c, mix(bg.rgb * .55, c1.rgb, .10), cloud * .85);
    } else {
        float d = hz - p.y, z = 1. / (d + .018);                // far water is squeezed together
        vec2 w = vec2(p.x * z * .55, z * 1.15);
        float wave = noise(w * vec2(1., 3.) + vec2(time * .10, time * .50)) * .5
                   + noise(w * vec2(2.7, 8.) + vec2(-time * .16, time * .85)) * .32
                   + noise(w * vec2(6.1, 19.) + vec2(time * .2, time * 1.3)) * .18;
        float width_ = .050 + d * .20;
        float path = exp(-pow(p.x / width_, 2.));
        float glint = smoothstep(.66 - .20 * path, .74 - .14 * path, wave) * path;
        c = mix(low * .72, bg.rgb * .13, smoothstep(0., .36, d));
        c += c1.rgb * path * .08 * exp(-d * 3.);
        c += mix(c1.rgb, vec3(1), .32) * glint * mix(.95, .45, smoothstep(0., .45, d));
        c += c1.rgb * smoothstep(.62, .9, wave) * .035;
    }
    c += c1.rgb * exp(-abs(p.y - hz) * 90.) * .07 * exp(-p.x * p.x * 3.);
    show(c);
}
