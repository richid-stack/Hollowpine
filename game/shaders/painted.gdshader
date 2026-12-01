// Painted steel with rust patches, streaks and ground grime. Colour is set per object.
shader_type spatial;

uniform sampler2D paint_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float paint_tile = 2.0;
uniform float rust_tile = 1.5;
uniform float mean_luminance = 0.1;
uniform float wear = 0.45;
uniform vec3 material_tint : source_color = vec3(1.0);
uniform float instance_weight = 1.0;

instance uniform vec4 instance_tint : source_color = vec4(0.25, 0.3, 0.33, 1.0);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 uv = UV / paint_tile;
	vec3 base = texture(paint_albedo, uv).rgb;
	float shade = clamp(dot(base, vec3(0.2126, 0.7152, 0.0722)) / max(mean_luminance, 0.01), 0.55, 1.5);
	vec3 tint = material_tint * mix(vec3(1.0), instance_tint.rgb, instance_weight);
	vec3 paint = tint * mix(1.0, shade, 0.65);

	// Rust gathers in patches, runs down in streaks and creeps up from the ground.
	vec2 w = vec2(world_pos.x + world_pos.z, world_pos.y);
	float patches = texture(noise_tex, w * 0.19).r * 0.55 + texture(noise_tex, w * 0.83 + 0.37).g * 0.45;
	float streaks = texture(noise_tex, vec2(w.x * 1.9, w.y * 0.11)).g;
	float low = 1.0 - smoothstep(0.02, 0.6, world_pos.y);
	float upward = smoothstep(0.7, 0.98, world_normal.y);
	float score = patches + low * 0.17 + upward * 0.07 + (streaks - 0.5) * 0.22;
	float rust = smoothstep(0.80 - wear * 0.28, 0.84 - wear * 0.26, score);
	float edge = smoothstep(0.72 - wear * 0.28, 0.80 - wear * 0.26, score) - rust;
	vec3 rust_colour = texture(rust_albedo, UV / rust_tile).rgb;
	vec3 colour = mix(paint, mix(paint, rust_colour, 0.55), edge);
	colour = mix(colour, rust_colour, rust);
	float grime = texture(noise_tex, w * 0.41 + 0.11).b;
	colour *= 1.0 - low * 0.4 * grime - smoothstep(0.58, 0.82, streaks) * 0.2;

	ALBEDO = colour;
	ROUGHNESS = clamp(mix(texture(paint_rough, uv).r * 0.75, 0.88, rust) + low * 0.1 + upward * 0.05, 0.08, 1.0);
	METALLIC = mix(0.12, 0.28, rust);
	NORMAL_MAP = mix(texture(paint_normal, uv).rgb, texture(rust_normal, UV / rust_tile).rgb, rust);
	NORMAL_MAP_DEPTH = 0.85;
}
