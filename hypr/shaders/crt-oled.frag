#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

// OLED look (from Serpantinum): stretch colors, drop the panel's black floor.
const float CR    = 1480.0;
const float GAMMA = 2.2;
const float SAT   = 1.22;
const float DEEP  = 1.15;
vec3 oled(vec3 v) {
    float l = dot(v, vec3(0.2126, 0.7152, 0.0722));
    v = clamp(mix(vec3(l), v, SAT), 0.0, 1.0);
    float b = 1.0 / CR;
    vec3 lin = max(pow(v, vec3(GAMMA)) - b, 0.0) / (1.0 - b);
    vec3 u = pow(lin, vec3(1.0 / GAMMA));
    float lu = dot(u, vec3(0.2126, 0.7152, 0.0722));
    return mix(u, pow(u, vec3(DEEP)), 1.0 - smoothstep(0.0, 0.5, lu));
}

// CRT look: scanlines, a soft phosphor mask and a vignette. No curvature, so the
// mouse still lands exactly where you see things.
vec3 crt(vec3 v, vec2 uv) {
    float line = mod(gl_FragCoord.y, 3.0);
    v *= (line < 1.0) ? 0.80 : 1.0;
    float m = mod(gl_FragCoord.x, 3.0);
    vec3 mask = m < 1.0 ? vec3(1.0, 0.92, 0.92) : (m < 2.0 ? vec3(0.92, 1.0, 0.92) : vec3(0.92, 0.92, 1.0));
    v *= mask;
    vec2 cc = uv - 0.5;
    float vig = smoothstep(0.80, 0.30, length(cc * vec2(1.0, 0.85)));
    v *= mix(0.72, 1.0, vig);
    return clamp(v * 1.10, 0.0, 1.0);
}

void main() {
    vec4 c = texture(tex, v_texcoord);
    fragColor = vec4(crt(oled(c.rgb), v_texcoord), c.a);
}
