// Terrain of the 3D desert map (Assets/Map/3D/desert_map.glb).
// Textures are the 2D iso tiles of Assets/Map, unwarped to squares and mapped in world space.
// Vertex colour = zone weights painted by art-sources/map-3d/build_map_3d.py:
//   R pavement   G swamp mud   B ravine floor   A lab floor
// Cliffs are detected from the slope and get rock strata.
// Zone borders are cut with a noise aligned on the texture pixels, so they stay crisp pixel art.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform sampler2D ground_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D pave_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D worn_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float tile_size = 2.0;      // metres per texture tile
uniform float texels_per_m = 24.0;  // 48 px per tile
uniform vec3 cliff_tint : source_color = vec3(0.62, 0.52, 0.62);
uniform vec3 mud_tint : source_color = vec3(0.62, 0.8, 0.72);
uniform vec3 ravine_tint : source_color = vec3(0.5, 0.46, 0.58);
uniform vec3 lab_color : source_color = vec3(0.69, 0.51, 0.17);
uniform float cliff_slope = 0.74;   // normal.y below this = cliff

varying vec3 wpos;
varying vec3 wnorm;
varying vec4 weights;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	weights = COLOR;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = wpos.xz / tile_size;
	vec2 px = floor(wpos.xz * texels_per_m) / texels_per_m;  // snap to the texture pixels
	float n = vnoise(px * 0.9) * 0.65 + vnoise(px * 3.7) * 0.35;
	float cut = 0.5 + (n - 0.5) * 0.7;

	vec3 ground = texture(ground_tex, uv).rgb;
	// Calm high-frequency pebble contrast slightly so foreground character silhouettes pop cleanly in 2D.
	ground = mix(vec3(0.205, 0.195, 0.235), ground, 0.62);
	ground *= 0.92 + 0.16 * vnoise(wpos.xz * 0.07);  // large soft variation, hides the tiling
	vec3 col = ground;
	col = mix(col, ground * ravine_tint, step(cut, weights.b));
	col = mix(col, ground * mud_tint, step(cut, weights.g));
	vec3 pave = mix(texture(pave_tex, uv).rgb, texture(worn_tex, uv).rgb, step(0.62, vnoise(wpos.xz * 0.35 + 7.0)));
	col = mix(col, pave * 1.1, step(cut, weights.r));
	col = mix(col, lab_color * (0.94 + 0.12 * hash(px)), step(cut, weights.a));

	// cliffs: side projection + horizontal strata
	vec3 an = abs(wnorm);
	vec2 side_uv = (an.x > an.z ? wpos.zy : wpos.xy) / tile_size;
	vec3 rock = texture(ground_tex, side_uv).rgb * cliff_tint;
	vec2 spx = floor((an.x > an.z ? wpos.zy : wpos.xy) * texels_per_m) / texels_per_m;
	float strata = fract(wpos.y * 1.25 + vnoise(spx * 0.6) * 0.35);
	rock *= 0.82 + 0.3 * step(0.55, strata);
	float cliff = 1.0 - step(cliff_slope + (n - 0.5) * 0.1, wnorm.y);
	col = mix(col, rock, cliff);

	ALBEDO = col;
	ROUGHNESS = 0.08;
}
