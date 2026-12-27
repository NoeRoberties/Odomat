// Material used by the 3D models (player, enemies, map props) while the game is shown in 2D.
// It shapes the 3D render so it reads like a hand-shaded 2D pixel-art sprite once flattened:
// - 3 hard light bands (lit / hue-shifted mid-tone / ambient), no soft gradient, no specular,
//   so every surface turns into a few flat colour areas like a sprite palette;
// - near-black colours are lifted to a dark purple, so joints, soles, guns... stay readable
//   and never merge with the ink outline drawn by stylize_2d_world.gdshader;
// - slightly boosted saturation, matching the punchy palette of the 2D sprites;
// - a top rim highlight (the classic 1-pixel light edge of pixel-art sprites), which keeps
//   characters readable against the dark map.
// The swap with the original toon StandardMaterial3D is done by sprite_material_2d.gd.
shader_type spatial;
render_mode specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, hint_default_white;
uniform bool use_tex = false;

uniform float saturation : hint_range(0.5, 2.0) = 1.18;
uniform vec3 dark_floor : source_color = vec3(0.13, 0.09, 0.19);

uniform float lit_threshold : hint_range(0.0, 1.0) = 0.42;
uniform float mid_threshold : hint_range(0.0, 1.0) = 0.07;
uniform float mid_level : hint_range(0.0, 1.0) = 0.55;
uniform vec3 mid_tint : source_color = vec3(0.80, 0.74, 1.0);
uniform vec3 lit_tint : source_color = vec3(1.04, 1.0, 0.94);

uniform float rim_strength : hint_range(0.0, 1.0) = 0.28;
uniform float rim_width : hint_range(0.0, 1.0) = 0.58;

// Hit flash (same role as StandardMaterial3D emission, driven by enemy_3d.gd flash()).
uniform vec3 emission : source_color = vec3(1.0);
uniform float emission_energy = 0.0;

void fragment() {
	vec3 c = albedo.rgb;
	if (use_tex) {
		c *= texture(albedo_tex, UV).rgb;
	}
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	c = max(mix(vec3(luma), c, saturation), vec3(0.0));
	// Lift only the near-black colours (weight fades out above ~25% luma).
	float dark_w = 1.0 - smoothstep(0.0, 0.25, luma);
	c = max(c, dark_floor * dark_w);

	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;

	// Top rim: view-space normal facing up and grazing the camera.
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = step(rim_width, fres) * step(0.3, NORMAL.y);
	EMISSION = c * rim * rim_strength + emission * emission_energy;
}

void light() {
	float l = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	vec3 band = vec3(0.0);
	if (l > lit_threshold) {
		band = lit_tint;
	} else if (l > mid_threshold) {
		band = mid_tint * mid_level;
	}
	DIFFUSE_LIGHT += band * LIGHT_COLOR / PI;
}
