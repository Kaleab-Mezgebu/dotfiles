float crest(float x, float k) { return .055 * sin(x * (2.1 - .22 * k) + k * 2.4) + .024 * sin(x * (4.7 - .5 * k) + k * 5.1) + .010 * sin(x * 9.3 + k * 1.7); }
void main() {
    vec2 p = place(); float px = 1.2 / res.y;
    vec3 top = bg.rgb * .35, low = mix(bg.rgb, c1.rgb, .42);
    vec3 c = mix(low, top, smoothstep(-.18, .46, p.y));
    c = mix(c, mix(bg.rgb, c2.rgb, .30), .35 * smoothstep(.0, .5, p.y));
    vec2 sun = vec2(-.24, .125 + .012 * sin(time * .05)); float r = length(p - sun);
    c += c1.rgb * exp(-r * 5.) * .30;
    c = mix(c, mix(c1.rgb, vec3(1), .45), smoothstep(px, -px, r - .062));
    for (int i = 0; i < 6; i++) {
        float k = float(i), z = k / 5.;
        float x = p.x + time * (.0012 + .0045 * z * z) + k * 3.1;
        float y = .015 - .080 * k + crest(x, k) * (.55 + .75 * z);
        float d = p.y - y, in_ = min(d, 0.);
        float e = crest(x + .01, k) - crest(x, k);
        vec3 tone = mix(mix(bg.rgb, c1.rgb, .40), bg.rgb * .16, pow(z, .75));
        tone += c1.rgb * .16 * (1. - z) * smoothstep(-.0015, .004, -e);
        tone = mix(tone, low, smoothstep(0., .22, -d) * .20 * (1. - z));    // haze in the valleys
        tone += c1.rgb * exp(in_ * 240.) * .10 * (1. - z * .7);
        c = mix(c, tone, smoothstep(px, -px, d));
    }
    show(c);
}
