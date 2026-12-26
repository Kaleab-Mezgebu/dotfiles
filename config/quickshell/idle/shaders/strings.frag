float wave(float x, float q, float t, float px) {
    float centre = exp(-pow((x - .09 * sin(q * 1.7 + time * .05)) * 4.0, 2.));
    if (centre < .003) return 0.;
    float n = noise(vec2(x * 8. + q, t + q)) * .66 + noise(vec2(x * 19. - q, t * 1.6 + q)) * .26 + noise(vec2(x * 43. + q, t * 2.)) * .08;
    return min(pow(n, 2.1) * .27, .215) * centre;
}
void main() {
    vec2 p = place(); float px = 1. / res.y, t = time * .22;
    vec3 back = bg.rgb * .28, c = back;
    float side = smoothstep(.62, .46, abs(p.x));
    if (side > 0.) for (int i = 0; i < 34; i++) {              // from the front line to the back one
        float k = float(i) / 33., y0 = mix(-.30, .24, k), q = float(i) * 7.31;
        if (p.y < y0 - .01) { break; }
        if (p.y > y0 + .22) continue;                          // no line reaches this high
        float h = wave(p.x, q, t, px), up = p.y - y0 - h;
        if (up > 14. * px) continue;                            // clearly above this line
        if (up < -14. * px) break;                              // hidden behind it
        float slope = (wave(p.x + px, q, t, px) - h) / px;
        float d = up / sqrt(1. + slope * slope) / px;           // true distance to the line, in pixels
        float l = smoothstep(1.35, .25, abs(d));
        vec3 tone = mix(c1.rgb, ink.rgb, k * .75) * side * (.34 + .66 * clamp(h * 8., 0., 1.));
        c += tone * l;
        if (d < 0.) break;
    }
    show(min(c, vec3(1)));
}
