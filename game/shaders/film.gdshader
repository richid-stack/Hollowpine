// A gentle lens vignette and film grain drawn over the picture.
shader_type canvas_item;

uniform float vignette = 0.34;
uniform float grain = 0.028;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, 0.82);
	float edge = smoothstep(0.1, 0.42, dot(p, p)) * vignette;
	float n = fract(sin(dot(FRAGCOORD.xy + fract(TIME * 7.31) * vec2(113.0, 57.0), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float speck = abs(n) * grain * 2.0;
	float alpha = speck + edge * (1.0 - speck);
	vec3 colour = vec3(step(0.0, n)) * speck / max(alpha, 0.0001);
	COLOR = vec4(colour, alpha);
}
