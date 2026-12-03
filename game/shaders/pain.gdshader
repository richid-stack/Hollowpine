// What a blow does to the picture: a red flush at the edges that fades in a second, and, when the fighter is
// badly hurt, a lasting drain of colour and a darker, tighter frame.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float pain = 0.0;  // 0..1, a blow just landed
uniform float weak = 0.0;  // 0..1, health is low

void fragment() {
	vec3 seen = texture(screen, SCREEN_UV).rgb;
	vec2 p = (SCREEN_UV - 0.5) * vec2(1.0, 0.85);
	float r = length(p);
	float edge = smoothstep(0.18, 0.72, r);
	float grey = dot(seen, vec3(0.299, 0.587, 0.114));
	vec3 drained = mix(seen, vec3(grey), weak * 0.55);
	drained *= 1.0 - weak * 0.35 * edge;
	vec3 flush = vec3(0.62, 0.02, 0.02);
	float a = clamp(edge * (pain * 0.8 + weak * 0.25) + pain * 0.06, 0.0, 0.9);
	COLOR = vec4(mix(drained, flush, a), 1.0);
}
