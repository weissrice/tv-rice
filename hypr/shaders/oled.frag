#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

const float CR    = 1480.0;  // measured contrast ratio
const float GAMMA = 2.2;     // assumed panel gamma
const float SAT   = 1.22;
const float DEEP  = 1.15;

void main() {
    vec4 c = texture(tex, v_texcoord);
    vec3 v = c.rgb;

    // gamut stretch
    float l = dot(v, vec3(0.2126, 0.7152, 0.0722));
    v = clamp(mix(vec3(l), v, SAT), 0.0, 1.0);

    // subtract the panel black floor so dark tones match a true-black display
    float b = 1.0 / CR;
    vec3 lin = max(pow(v, vec3(GAMMA)) - b, 0.0) / (1.0 - b);
    vec3 u = pow(lin, vec3(1.0 / GAMMA));

    // optional deeper shadows
    float lu = dot(u, vec3(0.2126, 0.7152, 0.0722));
    u = mix(u, pow(u, vec3(DEEP)), 1.0 - smoothstep(0.0, 0.5, lu));

    fragColor = vec4(clamp(u, 0.0, 1.0), c.a);
}
