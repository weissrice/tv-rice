#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

// One frame of TV static (channel change). The seed differs per frame file.
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + 1.37) * 43758.5453); }
void main() {
    vec2 p = floor(gl_FragCoord.xy / 2.0);
    float n = h(p);
    float band = 0.85 + 0.15 * sin(gl_FragCoord.y * 0.05 + 1.37 * 3.0);
    vec4 c = texture(tex, v_texcoord);
    vec3 v = mix(c.rgb * 0.30, vec3(n * band), 0.78);
    fragColor = vec4(v, 1.0);
}
