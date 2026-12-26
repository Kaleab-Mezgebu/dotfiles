// v.x: how far around the shadow is
void main() {
    vec2 p = place(); float px = 1.2 / res.y, r = length(p), R = .335;
    float ang = v.x * TAU; vec2 s = vec2(sin(ang), cos(ang));   // where the shadow points
    vec3 plate = mix(bg.rgb * .62, c1.rgb, .17);
    float sheen = .78 + .42 * smoothstep(.6, -.6, dot(p, s) / R * .8 + .15);
    float grain = (noise(p * 240.) - .5) * .018;
    vec3 c = bg.rgb * .17 + c1.rgb * .05 * exp(-length(p + s * .22) * 3.4);
    c *= 1. - .55 * exp(-max(length(p - s * .022) - R, 0.) * 26.);    // the plate's own shadow
    vec3 face = plate * sheen * 1.25 + grain * c1.rgb;
    float a = atan(p.x, p.y) / TAU * 12., near = abs(fract(a + .5) - .5) / 12. * TAU * r;
    float big = step(abs(mod(floor(a + .5) + 12., 3.)), .1);
    float tick = smoothstep(px * 1.1, 0., near - .0010 - .0007 * big) * smoothstep(px, -px, abs(r - (R * .905 - .011 * big * .5)) - (.010 + .011 * big));
    face = mix(face, mix(c1.rgb, ink.rgb, .4) * .9, tick * (.5 + .4 * big));
    float along = dot(p, s), across = abs(dot(p, vec2(s.y, -s.x)));
    float len = R * .80, soft = .0012 + max(along, 0.) * .022;
    float wide = .0105 * (1. - .35 * clamp(along / len, 0., 1.));
    float sh = smoothstep(soft, -soft, across - wide) * step(0., along) * smoothstep(len + .03, len - .05, along);
    sh = max(sh, smoothstep(.004, -.004, length(p - s * .006) - .0165));
    face *= 1. - .80 * sh * (1. - .35 * clamp(along / len, 0., 1.));
    float pin = smoothstep(px, -px, r - .0115);
    face = mix(face, mix(c1.rgb, vec3(1), .35) * (.85 + .25 * dot(p, -s) / .0115), pin);
    c = mix(c, face, smoothstep(px, -px, r - R));
    c += mix(c1.rgb, vec3(1), .3) * smoothstep(1.2 * px, .1 * px, abs(r - R)) * (.10 + .50 * smoothstep(-.1, 1., dot(p, -s) / R));
    show(c);
}
