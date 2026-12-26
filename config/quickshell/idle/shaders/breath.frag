void main() {
    vec2 p = place(); p.y -= .03;
    float b = .5 - .5 * cos(time * TAU / 11.);                  // one breath takes 11 seconds
    b = smoothstep(0., 1., b);
    float R = .205 + .030 * b, r = length(p);
    float edge = smoothstep(R + .0015, R - .0015, r);
    float up = clamp((p.y + R) / (2. * R), 0., 1.);
    vec3 body = mix(mix(bg.rgb * .3, c1.rgb, .10), mix(c1.rgb, vec3(1), .12), pow(up, 1.25));
    body = mix(body, mix(c1.rgb, c2.rgb, .5), .22 * (1. - up) * up * 2.);
    float halo = exp(-max(r - R, 0.) * mix(9., 6., b)) * smoothstep(-.35, .3, p.y) * (.13 + .15 * b);
    vec3 c = bg.rgb * .30 + c1.rgb * halo * (1. - edge);
    c = mix(c, body, edge);
    show(c);
}
