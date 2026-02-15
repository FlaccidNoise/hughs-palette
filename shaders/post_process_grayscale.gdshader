shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float grayscale_strength = 0.95;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	vec3 col = texture(screen_texture, SCREEN_UV).rgb;

	// Luminance for grayscale conversion
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 gray = vec3(lum);

	// Detect saturation: painted pixels are colorful, everything else is gray
	float max_c = max(max(col.r, col.g), col.b);
	float min_c = min(min(col.r, col.g), col.b);
	float sat = (max_c > 0.01) ? (max_c - min_c) / max_c : 0.0;

	// Preserve color for saturated pixels (paint), desaturate the rest
	float desat = grayscale_strength * (1.0 - smoothstep(0.15, 0.4, sat));

	ALBEDO = mix(col, gray, desat);
	ALPHA = 1.0;
}
