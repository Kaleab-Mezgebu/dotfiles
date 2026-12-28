float land(vec2 p) {
    float t = time * .02;
    p += .22 * vec2(smoothNoise(p * 1.2 + t), smoothNoise(p * 1.2 - t + 9.));
    return smoothNoise(p * 1.25 + vec2(t, -t * .6)) + smoothNoise(p * 2.6 - vec2(t, 5.)) * .28 + smoothNoise(p * 5.3 + 4.) * .05;
}
void main() {
    vec2 p = place();
    float h = land(p) * 13., w = fwidth(h) + 1e-4;
    float f = abs(fract(h - .5) - .5) / w;
    float line = 1. - smoothstep(.45, 1.25, f);
    line *= smoothstep(.03, .13, length((p - vec2(0., -.428)) * vec2(.6, 1.)));     // no line runs through the time
    float level = floor(h + .5);
    float strong = step(abs(mod(level, 4.)), .5);               // every fourth line is stronger
    float at = 1. + 4. * sin(time * .10);                       // one height glows, and the glow wanders
    float lit = exp(-pow((h - at) * .8, 2.));
    float edge = 1. - smoothstep(.35, 1.10, length(p * vec2(.75, 1.)));
    vec3 c = bg.rgb * (.30 + .012 * h);
    c += mix(ink.rgb * .5, c1.rgb, .35) * line * (.15 + .17 * strong) * edge;
    c += c1.rgb * line * lit * .75 * edge + c1.rgb * lit * .035 * edge;
    show(c);
}
