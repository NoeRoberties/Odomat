// 2D Display Canvas post-process shader applied to the SubViewport sprite in 2D space.
// Unifies opaque pixel-art characters/map AND transparent additive VFX (sword slashes,
// cannon blasts, furnace light pools, boss comets) into a cohesive 2D palette with
// optional ordered 4x4 Bayer dithering so dynamic 3D lighting reads as 2D pixel-art rings.
shader_type canvas_item;

uniform float color_levels : hint_range(0.0, 64.0) = 28.0;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.35;
uniform float saturation : hint_range(0.5, 1.6) = 1.08;
uniform float contrast : hint_range(0.8, 1.4) = 1.04;

int bayer2(int x, int y) {
	return 2 * (x ^ y) + y;
}

float bayer4x4(ivec2 p) {
	int x = p.x & 3;
	int y = p.y & 3;
	int v = 4 * bayer2(x & 1, y & 1) + bayer2(x >> 1, y >> 1);
	return (float(v) + 0.5) / 16.0 - 0.5;
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	vec3 col = src.rgb;

	// Subtle contrast & saturation boost for punchy 2D Dead Cells / Hades palette vibrancy.
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation);
	col = clamp((col - 0.5) * contrast + 0.5, 0.0, 1.0);

	// Ordered Bayer dithering + palette quantization in SubViewport texel space
	// (turns smooth OmniLight3D pools and glow halos into authentic 2D pixel-art clusters).
	if (color_levels > 1.0) {
		vec2 tex_size = vec2(textureSize(TEXTURE, 0));
		ivec2 px = ivec2(floor(UV * tex_size));
		float d = bayer4x4(px) * (dither_strength / color_levels);
		col = clamp(floor((col + d) * color_levels + 0.5) / color_levels, 0.0, 1.0);
	}

	COLOR = vec4(col, src.a);
}
