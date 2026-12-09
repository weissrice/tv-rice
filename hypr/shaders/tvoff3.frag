#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec2 cc = (v_texcoord - 0.5) * vec2(16.0 / 9.0, 1.0);
    float g = smoothstep(0.03, 0.0, length(cc));
    fragColor = vec4(vec3(g), 1.0);
}
