#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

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
    fragColor = vec4(crt(c.rgb, v_texcoord), c.a);
}
