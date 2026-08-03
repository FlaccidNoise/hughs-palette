// Ground paint surface — Hugh's Palette paint system (docs/paint-tech.md).
// Target: Forward+, one screen-covering-ish quad lying flat over the arena floor.
// Budget: one texture read, no lighting.
//
// This replaces the Decal the paint used to be projected through: Godot 4.6
// refuses a ViewportTexture on a Decal (scene/3d/decal.cpp) and offers only a
// get_image() CPU round-trip, which is exactly what paint-tech.md forbids. A
// flat quad also matches the paint grid, which is XZ-only — paint never had
// any meaning on the top of an obstacle.
//
// UVs come from world position rather than mesh UVs so the mapping matches
// PaintManager.world_to_uv() exactly, whatever the mesh's own convention is.
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_back;

// source_color decodes sRGB to linear on sampling. Without it the stored texel
// is treated as linear and re-encoded on output, which washes the whole palette
// out (canonical yellow's 0.341 blue channel renders as 0.62).
uniform sampler2D paint_tex : source_color, filter_linear;
// World-space XZ of the paint area's minimum corner.
uniform vec2 paint_origin = vec2(-27.0, -27.0);
// World-space extent of the paint area, matching PaintManager.world_size.
uniform float paint_size = 54.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (world_pos.xz - paint_origin) / paint_size;
	vec4 paint = texture(paint_tex, uv);
	ALBEDO = paint.rgb;
	ALPHA = paint.a;
}
