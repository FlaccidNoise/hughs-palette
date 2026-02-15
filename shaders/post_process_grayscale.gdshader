shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled;

// The paint SubViewport texture
uniform sampler2D paint_texture : filter_linear;

// Screen depth + color from the main viewport
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;

// Arena world size (must match PaintManager.WORLD_SIZE)
uniform float world_size = 50.0;

// Grayscale desaturation strength (1.0 = fully gray, 0.0 = original color)
uniform float grayscale_strength = 1.0;

// How sharp the paint-to-gray transition is
uniform float paint_blend_sharpness = 3.0;

// Set to 1 to debug: output reconstructed world XZ as color
uniform int debug_mode = 0;


vec2 world_to_paint_uv(vec3 world_pos) {
	float u = (world_pos.x + world_size * 0.5) / world_size;
	float v = (world_pos.z + world_size * 0.5) / world_size;
	return vec2(u, v);
}


void vertex() {
	// Fullscreen quad: position directly in clip space
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}


void fragment() {
	// Sample screen color
	vec3 screen_color = texture(screen_texture, SCREEN_UV).rgb;

	// Reconstruct world position from depth buffer
	float depth = texture(depth_texture, SCREEN_UV).r;

	// Build clip-space coordinate
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	ndc.y = -ndc.y;

	// Clip -> View space (works for both perspective and orthographic)
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;

	// View -> World space
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(view_pos.xyz, 1.0)).xyz;

	// Map world XZ to paint texture UV
	vec2 paint_uv = world_to_paint_uv(world_pos);

	if (debug_mode == 1) {
		// Debug: visualize reconstructed world position as color
		ALBEDO = vec3(paint_uv.x, 0.0, paint_uv.y);
	} else {
		// Sample paint at this world position
		vec4 paint = texture(paint_texture, paint_uv);

		// Compute grayscale version of the screen color (luminance)
		float luminance = dot(screen_color, vec3(0.299, 0.587, 0.114));
		vec3 gray = vec3(luminance);

		// Start with fully grayscale
		vec3 grayscale_color = mix(screen_color, gray, grayscale_strength);

		// Blend toward original color based on paint alpha
		float paint_alpha = clamp(paint.a * paint_blend_sharpness, 0.0, 1.0);
		// Tint the revealed color slightly toward the paint color for vibrancy
		vec3 painted_color = mix(screen_color, screen_color * paint.rgb * 2.0, 0.3);

		ALBEDO = mix(grayscale_color, painted_color, paint_alpha);
	}
	ALPHA = 1.0;
}
