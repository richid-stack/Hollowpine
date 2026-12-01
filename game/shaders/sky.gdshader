// Shows the photographed (or stand-in) sky panorama, turned so the sun sits where the level wants it.
shader_type sky;

uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float yaw = 0.0;
uniform float energy = 1.0;
uniform float ceiling = 16.0;
uniform vec3 ground_colour : source_color = vec3(0.23, 0.19, 0.17);

void sky() {
	vec3 d = EYEDIR;
	float u = (atan(d.x, -d.z) - yaw) / TAU + 0.5;
	float v = acos(clamp(d.y, -1.0, 1.0)) / PI;
	vec3 colour = textureLod(panorama, vec2(fract(u), v), 0.0).rgb * energy;
	colour = mix(colour, ground_colour * 0.5, smoothstep(0.0, 0.12, -d.y));
	COLOR = min(colour, vec3(ceiling));
}
