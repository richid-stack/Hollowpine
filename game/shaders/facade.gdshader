// A building wall in Akraba: painted render with rows of louvred windows, a few lit, shop doors at street level,
// and dirt that has crept up from the ground and run down from the roof. Laid out in world metres so that every box
// gets whole windows without any model.
shader_type spatial;

uniform vec3 paint : source_color = vec3(0.6, 0.55, 0.45);
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 2.0;
uniform float mean_luminance = 0.3;  // of the photograph, so that the paint keeps its own brightness

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = mat3(MODEL_MATRIX) * NORMAL;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float box(vec2 p, vec2 half_size) {
	vec2 soft = fwidth(p) + 0.001;
	vec2 inside = 1.0 - smoothstep(half_size - soft, half_size + soft, abs(p));
	return inside.x * inside.y;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float along = abs(n.x) > 0.5 ? world_pos.z : world_pos.x;
	float up = world_pos.y;
	float dirt = texture(noise_tex, vec2(along, up) * 0.09).r;
	float streak = texture(noise_tex, vec2(along * 0.9, up * 0.05)).g;
	vec2 uv = vec2(along, -up) / tile;
	float grain = dot(texture(albedo_tex, uv).rgb, vec3(0.2126, 0.7152, 0.0722)) / mean_luminance;
	vec3 colour = paint * mix(1.0, grain, 0.8) * (0.82 + 0.3 * dirt) * (0.85 + 0.25 * streak);
	colour = mix(colour, vec3(0.13, 0.07, 0.04), smoothstep(1.1, 0.1, up + dirt * 0.6) * 0.7);
	float rough = 0.55 + 0.45 * texture(rough_tex, uv).r;
	float wall = 1.0;  // how much of the pixel is bare wall (not glass or a shutter)
	vec3 glow = vec3(0.0);
	if (abs(n.y) < 0.5) {
		vec2 cell = vec2(floor(along / 2.7), floor(up / 3.1));
		vec2 p = vec2(fract(along / 2.7) * 2.7 - 1.35, fract(up / 3.1) * 3.1 - 1.65);
		float r = hash(cell + abs(n.x) * 17.0);
		if (up < 3.1) {
			float door = box(p + vec2(0.0, 0.35), vec2(0.95, 1.2)) * step(0.25, r);
			float ribs = 0.75 + 0.25 * sin(up * 45.0);
			vec3 shutter = mix(vec3(0.05, 0.12, 0.13), vec3(0.16, 0.15, 0.14), step(0.62, r)) * ribs;
			colour = mix(colour, shutter, door);
			rough = mix(rough, 0.55, door);
			wall -= door;
		} else {
			float frame = box(p, vec2(0.72, 0.72));
			float pane = box(p, vec2(0.62, 0.62));
			float louvre = 0.7 + 0.3 * step(0.45, fract(p.y * 8.0));
			float lit = step(0.8, r);
			colour = mix(colour, vec3(0.55, 0.53, 0.48), frame - pane);
			colour = mix(colour, vec3(0.015, 0.02, 0.025) * louvre, pane);
			rough = mix(rough, 0.2, pane);
			wall -= frame;
			// behind the louvres a room: its back wall slides against the frame as the eye moves
			vec3 eye = normalize(world_pos - CAMERA_POSITION_WORLD);
			float side = abs(n.x) > 0.5 ? eye.z : eye.x;
			float depth = 1.2 / max(abs(dot(eye, n)), 0.15);
			vec2 room = p + vec2(side, eye.y) * depth;
			float back = box(room, vec2(0.62, 0.62));
			vec3 lamp = mix(vec3(1.0, 0.62, 0.28), vec3(0.6, 0.75, 1.0), step(0.95, r));
			float furniture = 1.0 - 0.6 * box(room + vec2(0.2, 0.45), vec2(0.45, 0.3)) * back;
			glow = lamp * pane * lit * louvre * (0.5 + hash(cell.yx) * 0.9) * mix(0.45, 1.0, back) * furniture;
			colour *= 1.0 - 0.35 * box(p + vec2(0.0, 0.95), vec2(0.8, 0.22)) * streak;
		}
		colour *= 1.0 - 0.3 * box(vec2(0.0, fract(up / 3.1) * 3.1 - 0.05), vec2(1.0, 0.07));
	}
	ALBEDO = colour;
	if (abs(n.y) < 0.5) {
		NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(normal_tex, uv).rgb, clamp(wall, 0.0, 1.0));
		TANGENT = normalize((VIEW_MATRIX * vec4(abs(n.x) > 0.5 ? vec3(0.0, 0.0, -sign(n.x)) : vec3(sign(n.z), 0.0, 0.0), 0.0)).xyz);
		BINORMAL = normalize((VIEW_MATRIX * vec4(0.0, -1.0, 0.0, 0.0)).xyz);
	}
	ROUGHNESS = rough;
	EMISSION = glow;
}
