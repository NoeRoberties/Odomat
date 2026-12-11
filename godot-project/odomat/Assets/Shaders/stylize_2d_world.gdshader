// Real-time 3D-to-2D stylizer (Dead Cells / Hades / t3ssel8r pipeline).
// Runs on a full-screen quad attached to the orthographic Camera3D at render_priority = -10
// (right after opaque geometry, before transparent additive VFX and interior_fade).
//
// Produces:
// 1. Strictly 1-pixel outer dark colored-ink silhouettes via tangent-plane depth residuals
//    (zero false stripes on steep cliffs, dunes, or slopes at any grazing angle).
// 2. Strictly 1-pixel convex ridge highlights & concave crevice lines from view-space normals
//    using asymmetric neighbor ownership (+X, -Y) so interior lines never double up to 2 px.
// 3. Discrete 2D cel value quantization + cool twilight shadow hue-shifting so 3D meshes
//    flatten into hand-painted / pixel-art 2D sprites and tiles.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;

uniform vec3 ink_color : source_color = vec3(0.035, 0.015, 0.055);
uniform float ink_tint_mix : hint_range(0.0, 1.0) = 0.32;
uniform float outline_strength : hint_range(0.0, 1.0) = 1.0;
uniform float depth_threshold = 0.20;
uniform float min_depth_gap = 0.16;

uniform float ridge_highlight : hint_range(0.0, 1.0) = 0.30;
uniform float crevice_darken : hint_range(0.0, 1.0) = 0.42;
uniform float normal_threshold = 0.34;

uniform float outline_thickness : hint_range(1.0, 2.5) = 1.0;
uniform float cel_posterize : hint_range(0.0, 32.0) = 14.0;
uniform vec3 shadow_tint : source_color = vec3(0.86, 0.80, 1.04);
uniform vec3 light_tint : source_color = vec3(1.03, 1.00, 0.96);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

vec3 reconstruct_view_pos(vec2 uv, float raw_depth, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, raw_depth, 1.0);
	return v.xyz / v.w;
}

vec3 sample_view_normal(vec2 uv) {
	vec3 n = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	float l = length(n);
	return l > 0.01 ? (n / l) : vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 texel = (1.0 / VIEWPORT_SIZE) * outline_thickness;
	vec3 base = texture(screen_tex, SCREEN_UV).rgb;
	float raw_d = texture(depth_tex, SCREEN_UV).x;

	// Background sky / void clear pixels (reversed-Z far plane is 0.0).
	if (raw_d <= 0.00001) {
		ALBEDO = base;
		ALPHA = 1.0;
	} else {
		vec3 pos_c = reconstruct_view_pos(SCREEN_UV, raw_d, INV_PROJECTION_MATRIX);
		vec3 norm_c = sample_view_normal(SCREEN_UV);
		float lin_c = -pos_c.z;

		// Preserve self-lit neon/HDR accents (visor, sword blade, stinger, glowing eyes).
		float peak = max(base.r, max(base.g, base.b));
		float emissive_mask = smoothstep(0.92, 1.35, peak);

		float silhouette = 0.0;
		float convex_edge = 0.0;
		float concave_edge = 0.0;

		for (int i = 0; i < 4; i++) {
			vec2 dir = (i == 0) ? vec2(1.0, 0.0) : ((i == 1) ? vec2(-1.0, 0.0) : ((i == 2) ? vec2(0.0, 1.0) : vec2(0.0, -1.0)));
			vec2 uv_n = clamp(SCREEN_UV + dir * texel, vec2(0.0005), vec2(0.9995));
			float raw_dn = texture(depth_tex, uv_n).x;

			if (raw_dn <= 0.00001) {
				// Foreground object against background void.
				silhouette = 1.0;
				continue;
			}

			vec3 pos_n = reconstruct_view_pos(uv_n, raw_dn, INV_PROJECTION_MATRIX);
			float lin_n = -pos_n.z;
			float z_gap = lin_n - lin_c;

			// Plane-predicted depth residual: > 0 only when C is genuinely in front of N's surface,
			// while flat slopes and steep cliffs satisfy dot(pos_n - pos_c, norm_c) ~= 0.
			float plane_residual = -dot(pos_n - pos_c, norm_c);
			if (z_gap > min_depth_gap && plane_residual > depth_threshold) {
				silhouette = 1.0;
			}

			// Asymmetric neighbor check (+X right and -Y down on screen, note SCREEN_UV.y=0 at top in Vulkan
			// or bottom in GL; we align view-space dir y with screen derivative of pos_n.y - pos_c.y)
			// so only ONE side of a normal seam draws a 1-pixel ridge/crevice line.
			if (i == 0 || i == 3) {
				if (abs(z_gap) < min_depth_gap * 1.15 && abs(plane_residual) < depth_threshold * 0.9) {
					vec3 norm_n = sample_view_normal(uv_n);
					float n_diff = 1.0 - dot(norm_c, norm_n);
					if (n_diff > normal_threshold) {
						vec2 view_step = pos_n.xy - pos_c.xy;
						float step_len = length(view_step);
						if (step_len > 0.0001) {
							float curvature = dot(norm_n.xy - norm_c.xy, view_step / step_len);
							float strength = smoothstep(normal_threshold, normal_threshold + 0.28, n_diff);
							if (curvature > 0.08) {
								convex_edge = max(convex_edge, strength);
							} else if (curvature < -0.08) {
								concave_edge = max(concave_edge, strength);
							}
						}
					}
				}
			}
		}

		// Subtle 2D hue-shifted value grading & discrete cel banding on non-HDR pixels.
		vec3 col = base;
		if (cel_posterize > 1.0 && emissive_mask < 0.99) {
			float luma = dot(col, vec3(0.299, 0.587, 0.114));
			if (luma > 0.001) {
				float q_luma = floor(luma * cel_posterize + 0.5) / cel_posterize;
				q_luma = max(q_luma, luma * 0.65);
				vec3 graded = col * (q_luma / luma);
				vec3 tint = mix(shadow_tint, light_tint, clamp(q_luma * 1.45, 0.0, 1.0));
				col = mix(graded * tint, col, emissive_mask);
			}
		}

		// Apply 1px interior convex pixel-art highlight (only on lit faces) and concave crevice ink.
		float lit_factor = smoothstep(0.06, 0.25, dot(col, vec3(0.333)));
		if (concave_edge > 0.0 && silhouette < 0.5) {
			vec3 seam_col = mix(ink_color, col * 0.42, 0.55);
			col = mix(col, seam_col, concave_edge * crevice_darken * (1.0 - emissive_mask * 0.7));
		}
		if (convex_edge > 0.0 && silhouette < 0.5) {
			vec3 hi_col = col * 1.34 + vec3(0.045, 0.04, 0.05);
			col = mix(col, hi_col, convex_edge * ridge_highlight * lit_factor * (1.0 - emissive_mask * 0.5));
		}

		// Apply strictly 1px outer colored-ink silhouette outline.
		if (silhouette > 0.5) {
			vec3 tinted_ink = mix(ink_color, min(col, vec3(1.0)) * 0.22, ink_tint_mix);
			float keep_glow = emissive_mask * 0.55;
			col = mix(col, tinted_ink, outline_strength * (1.0 - keep_glow));
		}

		ALBEDO = col;
		ALPHA = 1.0;
	}
}
