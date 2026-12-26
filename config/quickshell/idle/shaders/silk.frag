// A ribbon of fine threads, turning slowly in the dark
void main() {
    vec2 p = place(); float t = time * .16, px = 1. / res.y, x = p.x;
    vec3 c = bg.rgb * .24;
    float ends = smoothstep(1.02, .45, abs(x));
    // The part that is the same for every thread, and how steep it is
    float turn = x * 1.55 + t * .9 + .7 * sin(x * .9 - t * .5), turnS = 1.55 + .63 * cos(x * .9 - t * .5);
    float body = .105 * sin(x * 1.9 - t * .8) + .050 * sin(x * 3.7 + t * 1.1), bodyS = .1995 * cos(x * 1.9 - t * .8) + .185 * cos(x * 3.7 + t * 1.1);
    if (abs(p.y - body) < .27) for (int i = 0; i < 56; i++) {
        float k = float(i) / 55., wide = (k - .5) * .40, a = turn + k * .75, b = x * 2.6 + k * 4.4 + t * 1.3;
        float y = body + wide * sin(a) + .035 * sin(b), s = bodyS + wide * cos(a) * turnS + .091 * cos(b);
        float d = abs(p.y - y) * inversesqrt(1. + s * s) / px;
        if (d > 9.) continue;
        float l = smoothstep(1.25, .15, d) + .035 * exp(-d * .45);
        float shine = .5 + .5 * sin(p.x * 2.1 + k * 3.2 - t * 1.9);
        vec3 tone = mix(c1.rgb, c2.rgb, smoothstep(.35, 1., k) * .75);
        c += tone * l * (.10 + .44 * shine * shine * shine) * ends;
    }
    show(1. - exp(-c * 1.25));
}
