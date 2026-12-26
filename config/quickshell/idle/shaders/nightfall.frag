layout(binding = 1) uniform sampler2D src;
// v.x: how far the night has come
void main() {
    vec2 uv = qt_TexCoord0, p = place();
    vec3 day = texture(src, uv).rgb;
    float l = dot(day, vec3(.2126, .7152, .0722)), n = v.x;
    float local = smoothstep(uv.y * .5, uv.y * .5 + .5, n);     // it comes down from the sky
    vec3 blue = mix(vec3(l), day, .55) * mix(vec3(.13, .17, .30), c2.rgb * .25 + .04, .25);
    float drift = noise(p * 1.1 + vec2(time * .03, -time * .01));
    vec3 night = blue * (.55 + .75 * drift);
    float lamp = smoothstep(.62, .98, max(max(day.r, day.g), day.b)) * smoothstep(.10, .5, l);
    float warm = clamp((day.r - day.b) * 2.2, 0., 1.);
    night += day * lamp * (.10 + .55 * warm) * (.92 + .08 * sin(time * .7 + p.x * 9.));
    vec3 c = mix(day, night, local);
    c *= 1. - .35 * n * dot(p, p);
    show(c);
}
