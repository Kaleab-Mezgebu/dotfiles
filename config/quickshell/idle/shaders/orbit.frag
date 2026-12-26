// v: how far the hour, the minute and the second are around
float ring(vec2 p, float R, float px) { return smoothstep(1.1 * px, .2 * px, abs(length(p) - R)); }
void main() {
    vec2 p = place(); float px = 1. / res.y, r = length(p), a = atan(p.x, p.y) / TAU;
    vec3 c = bg.rgb * (.30 - .14 * smoothstep(0., .9, r));
    vec3 at = v.xyz; float R[3] = float[3](.235, .310, .385);
    for (int i = 0; i < 3; i++) {
        float back = fract(at[i] - a);                          // how far behind the planet this spot is
        float line = ring(p, R[i], px);
        vec3 tone = i == 2 ? c1.rgb : i == 1 ? mix(c1.rgb, ink.rgb, .55) : ink.rgb;
        float tail = i == 2 ? .42 : i == 1 ? .30 : .20;
        c += ink.rgb * line * .075 + tone * line * pow(max(1. - back / tail, 0.), 1.8) * .85;
        vec2 q = R[i] * vec2(sin(at[i] * TAU), cos(at[i] * TAU));
        float d = length(p - q), size = i == 0 ? .0085 : i == 1 ? .0065 : .0045;
        c = mix(c, mix(tone, vec3(1), .25), smoothstep(px, -px, d - size));
        c += tone * exp(-max(d - size, 0.) * 75.) * .20;
    }
    show(c);
}
