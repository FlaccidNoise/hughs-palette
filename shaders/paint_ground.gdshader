shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

uniform sampler2D paint_texture : filter_linear;

void fragment() {
	vec4 paint = texture(paint_texture, UV);
	if (paint.a < 0.01) {
		discard;
	}
	ALBEDO = paint.rgb;
	ALPHA = paint.a;
}
