// A night sky made from nothing but maths (no photograph): a deep blue dome, the orange glow of the town on the
// horizon, a few thousand faint stars, a moon with a halo, and thin cloud lit from below by the town.
shader_type sky;

uniform vec3 zenith : source_color = vec3(0.005, 0.0115, 0.034);
uniform vec3 horizon : source_color = vec3(0.022, 0.04, 0.078);
uniform vec3 town_glow : source_color = vec3(0.34, 0.19, 0.095);
uniform vec2 town_bearing = vec2(0.45, 0.89); // x, z direction of the town (the glow is strongest there)
uniform vec3 moon_direction = vec3(-0.45, 0.62, -0.64);
uniform vec3 moon_colour : source_color = vec3(0.78, 0.86, 1.0);
uniform float moon_energy = 14.0;
uniform float star_energy = 1.0;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.42;
uniform vec3 ground_colour : source_color = vec3(0.02, 0.022, 0.03);

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += amp * value_noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		amp *= 0.5;
	}
	return sum;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 colour = mix(horizon, zenith, pow(up, 0.42));

	// the town's light, stronger towards the town and fading with height
	float toward_town = 0.5 + 0.5 * dot(normalize(d.xz + vec2(1e-4)), normalize(town_bearing));
	float glow = exp(-up * 15.0) * mix(0.25, 1.0, toward_town * toward_town);
	colour += town_glow * glow * 0.3;

	// stars: one per cell, most too faint to see, a few bright; they vanish in the town's glow and behind the moon
	vec3 sd = d * 260.0;
	vec3 cell = floor(sd);
	vec3 local = fract(sd) - 0.5;
	float h = hash13(cell);
	float present = step(0.965, h);
	float size = mix(0.12, 0.26, hash13(cell + 7.7));
	float star = present * smoothstep(size, 0.0, length(local));
	float twinkle = 0.55 + 0.45 * hash13(cell + 3.3);
	vec3 star_tint = mix(vec3(0.8, 0.88, 1.0), vec3(1.0, 0.86, 0.7), hash13(cell + 1.9));
	float haze = smoothstep(0.0, 0.35, up) * (1.0 - glow * 0.9);

	// thin cloud on a flat layer, lit from below by the town and edged by the moon
	vec2 sheet = d.xz / (d.y + 0.28);
	float clouds = fbm(sheet * 1.15 + vec2(3.0, 1.0));
	clouds = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.28, clouds) * smoothstep(0.0, 0.16, d.y);
	vec3 cloud_colour = town_glow * (0.012 + 0.6 * glow) + horizon * 0.9 + vec3(0.008, 0.012, 0.026);

	// the moon: a bright disc (0.5 degrees across is too small to see, so it is drawn larger) and a soft halo
	float m = dot(d, normalize(moon_direction));
	float disc = smoothstep(0.99955, 0.99975, m);
	float halo = pow(max(m, 0.0), 220.0) * 0.5 + pow(max(m, 0.0), 24.0) * 0.06;
	float moon_visible = 1.0 - clouds * 0.7;
	vec3 moon_light = moon_colour * (disc * moon_energy + halo * 2.0) * moon_visible;
	cloud_colour += moon_colour * pow(max(m, 0.0), 8.0) * 0.1;

	colour += star_tint * star * twinkle * star_energy * 5.0 * haze * (1.0 - clouds) * (1.0 - smoothstep(0.995, 0.9999, m));
	colour = mix(colour, cloud_colour, clouds * 0.82);
	colour += moon_light;
	colour = mix(colour, ground_colour, smoothstep(0.0, 0.1, -d.y));
	COLOR = colour;
}
