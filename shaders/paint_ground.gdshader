shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D paint_texture : filter_linear;

// Floor base color — used to simulate soft edges in the opaque pass.
// Opaque rendering is required for correct depth testing against obstacles.
const vec3 FLOOR_GRAY = vec3(0.5);

void fragment() {
	vec4 paint = texture(paint_texture, UV);
	if (paint.a < 0.02) {
		discard;
	}
	// Blend paint toward floor gray based on alpha to simulate soft edges
	// while staying in the opaque pass for correct depth ordering.
	ALBEDO = mix(FLOOR_GRAY, paint.rgb, paint.a);
}
