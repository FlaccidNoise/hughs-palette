// Paint-layer erase brush — Hugh's Palette paint system (docs/paint-tech.md).
// Target: Forward+, canvas pass inside PaintManager's never-cleared paint SubViewport.
// Budget: one quad per erase call, no texture reads in loops.
//
// The paint SubViewport is never cleared, so paint is removed by writing
// fully transparent texels rather than by blending. blend_disabled makes the
// fragment replace the destination outright; texels outside the brush
// silhouette are discarded so they keep the paint already there.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

// Silhouette coverage below this is treated as outside the brush. A hard cut
// avoids leaving partially-erased texels behind a vacuum sweep.
const float COVERAGE_CUTOFF = 0.5;

void fragment() {
	float coverage = texture(TEXTURE, UV).a * COLOR.a;
	if (coverage < COVERAGE_CUTOFF) {
		discard;
	}
	COLOR = vec4(0.0);
}
