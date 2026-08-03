// Paint + corruption compositor — Hugh's Palette paint system (docs/paint-tech.md).
// Target: Forward+, canvas pass filling PaintManager's composite SubViewport.
// Budget: two texture reads, one fullscreen quad, run only on frames the
// paint or corruption layer changed.
//
// Output feeds the ground Decal. Corrupted paint keeps its hue (the player
// must still read "that is my red") but goes dark and desaturated with an
// oily sheen, per docs/boss-palette.md.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

group_uniforms layers;
// Raw paint colour, alpha = painted coverage.
uniform sampler2D paint_tex : filter_linear;
// Corruption mask, red channel = corrupted, 1:1 with the logical paint grid.
uniform sampler2D corruption_tex : filter_linear;

group_uniforms corruption;
uniform float corrupt_darken : hint_range(0.0, 1.0) = 0.45;
uniform float corrupt_desaturate : hint_range(0.0, 1.0) = 0.35;
// Raw linear offset, deliberately not source_color — these are added after the
// darken, so an sRGB round-trip on the default would change the result. Keep it
// weak: the player must still read a corrupted zone as the colour they painted,
// so the sheen must never out-weigh the paint's own dominant channel.
uniform vec3 corrupt_sheen = vec3(0.06, 0.03, 0.08);

// Rec. 601 luma weights, matching post_process_grayscale.gdshader.
const vec3 LUMA = vec3(0.299, 0.587, 0.114);

void fragment() {
	vec4 paint = texture(paint_tex, UV);
	// Corruption cannot exist where there is no paint (docs/boss-palette.md).
	float corrupt = texture(corruption_tex, UV).r * step(0.001, paint.a);

	float luma = dot(paint.rgb, LUMA);
	vec3 sick = mix(paint.rgb, vec3(luma), corrupt_desaturate) * corrupt_darken + corrupt_sheen;

	COLOR = vec4(mix(paint.rgb, sick, corrupt), paint.a);
}
