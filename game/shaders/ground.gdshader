// The yard floor: asphalt and poured concrete with joints, stains, painted lines and puddles.
shader_type spatial;

uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float asphalt_tile = 3.0;
uniform float concrete_tile = 3.0;
uniform vec4 slab = vec4(-16.0, -15.0, 8.5, -9.5); // poured concrete: x0, z0, x1, z1
uniform float wetness : hint_range(0.0, 1.0) = 1.0;
uniform vec4 wet_area = vec4(-20.0, -24.0, 20.0, 24.0); // puddles only inside the yard walls

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float band(float distance_to_centre, float half_width) {
	float soft = fwidth(distance_to_centre) + 0.004;
	return 1.0 - smoothstep(half_width - soft, half_width + soft, distance_to_centre);
}

void fragment() {
	vec2 w = world_pos.xz;
	// Two differently scaled samples, mixed in large patches, hide the repeating tile.
	float swap = smoothstep(0.4, 0.6, texture(noise_tex, w * 0.061).g);
	vec2 a1 = w / asphalt_tile;
	vec2 a2 = w / (asphalt_tile * 1.37) + vec2(0.37, 0.71);
	vec2 c1 = w / concrete_tile;
	vec2 c2 = w / (concrete_tile * 1.29) + vec2(0.53, 0.19);

	float ragged = (texture(noise_tex, w * 0.31).g - 0.5) * 0.5 + (texture(noise_tex, w * 1.7).b - 0.5) * 0.12;
	float inside = min(min(w.x - slab.x, slab.z - w.x), min(w.y - slab.y, slab.w - w.y));
	float concrete = smoothstep(-0.03, 0.03, inside + ragged);

	vec3 colour = mix(
		mix(texture(asphalt_albedo, a1).rgb, texture(asphalt_albedo, a2).rgb, swap),
		mix(texture(concrete_albedo, c1).rgb, texture(concrete_albedo, c2).rgb, swap) * 0.9,
		concrete);
	vec3 bumps = mix(
		mix(texture(asphalt_normal, a1).rgb, texture(asphalt_normal, a2).rgb, swap),
		mix(texture(concrete_normal, c1).rgb, texture(concrete_normal, c2).rgb, swap),
		concrete);
	float rough = mix(
		mix(texture(asphalt_rough, a1).r, texture(asphalt_rough, a2).r, swap),
		mix(texture(concrete_rough, c1).r, texture(concrete_rough, c2).r, swap),
		concrete);

	// Large-scale unevenness in tone.
	float macro = texture(noise_tex, w * 0.017).r;
	colour *= mix(0.74, 1.18, macro);

	// Saw-cut joints in the concrete and cracks in the asphalt.
	vec2 grid = abs(fract(w / 3.2 + 0.5) - 0.5) * 3.2;
	float joint = band(min(grid.x, grid.y), 0.012) * concrete;
	float crack_field = texture(noise_tex, w * 0.083 + 0.4).g + (texture(noise_tex, w * 0.62).b - 0.5) * 0.08;
	float crack = band(abs(crack_field - 0.5), 0.0035) * (1.0 - concrete)
		* smoothstep(0.45, 0.62, texture(noise_tex, w * 0.029 + 0.8).r);

	// Worn paint: parking bays on the south side and a walkway line by the warehouse.
	float bays = band(abs(mod(w.x - 1.0, 3.2) - 1.6), 0.055)
		* step(1.0, w.x) * step(w.x, 10.7) * step(13.2, w.y) * step(w.y, 18.4);
	float walkway = band(abs(w.y + 8.6), 0.06) * step(-15.0, w.x) * step(w.x, 8.0);
	float scuffed = smoothstep(0.38, 0.62, texture(noise_tex, w * 0.9).g + texture(noise_tex, w * 0.13).r - 0.5);
	float line = max(bays, walkway) * scuffed;
	colour = mix(colour, mix(vec3(0.55, 0.53, 0.47), vec3(0.62, 0.38, 0.025), walkway), line * 0.85);

	// Oil stains, then standing water in the low spots.
	float oil = smoothstep(0.66, 0.8, texture(noise_tex, w * 0.097 + 0.21).r * 0.7 + texture(noise_tex, w * 0.43).g * 0.3);
	float dip = texture(noise_tex, w * 0.037 + vec2(0.13, 0.57)).r * 0.72 + texture(noise_tex, w * 0.171).g * 0.28;
	float inner = min(min(w.x - wet_area.x, wet_area.z - w.x), min(w.y - wet_area.y, wet_area.w - w.y));
	float rain = wetness * smoothstep(-1.0, 0.5, inner);
	// Stones in the surface stand proud of shallow water, which gives puddles broken edges.
	float stones = (texture(noise_tex, w * 2.3).g - 0.5) * 0.018 + (texture(noise_tex, w * 0.71).b - 0.5) * 0.016;
	float damp = smoothstep(0.40, 0.62, dip) * rain; // dark wet ground around the standing water
	float puddle = smoothstep(0.615, 0.627, dip + stones) * rain;

	colour *= 1.0 - oil * 0.4;
	colour *= 1.0 - joint * 0.55 - crack * 0.6;
	colour *= mix(1.0, 0.6, damp);
	colour = mix(colour, colour * 0.45, puddle);
	rough = mix(rough, 0.32, oil * 0.6);
	rough *= mix(1.0, 0.72, rain); // after rain everything outdoors keeps a thin film of water
	rough = mix(rough, rough * 0.55, damp);
	rough = mix(rough, 0.025, puddle);
	// Water is never a perfect mirror out of doors: a slow ripple bends the reflections.
	vec2 ripple = vec2(texture(noise_tex, w * 0.53).g, texture(noise_tex, w * 0.53 + vec2(0.41, 0.17)).g) - 0.5;
	bumps = mix(bumps, vec3(0.5 + ripple * 0.035, 1.0), puddle);

	ALBEDO = colour;
	ROUGHNESS = rough;
	SPECULAR = mix(0.4, 0.26, puddle); // water reflects about 2% when seen from above
	NORMAL_MAP = bumps;
	NORMAL_MAP_DEPTH = 1.0;
}
