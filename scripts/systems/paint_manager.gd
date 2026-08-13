extends Node

## Ground paint system. Implements docs/paint-tech.md.
##
## Two halves that never disagree:
##   * A 256x256 logical cell grid (PackedByteArray) is the source of truth for
##     every gameplay query. Exact, O(1) per cell, no colour classification.
##   * A never-cleared 1024x1024 SubViewport holds the rendered paint. Stamps
##     are GPU quads using procedural brush textures. The paint texture never
##     round-trips through the CPU.
##
## Usage:
##   PaintManager.splatter(pos, Color(0.9, 0.1, 0.1), 2.0)
##   if PaintManager.get_cell_color(pos) == PaintManager.PaintColor.RED:
##       take_tick_damage(RED_DOT_DPS * PAINT_SAMPLE_INTERVAL)  # on the sample timer
##   var fuel := PaintManager.clear_color_in_radius(pos, PaintManager.PaintColor.RED, 6.0)

enum PaintColor { NONE, RED, GREEN, BLUE, YELLOW, PURPLE, ORANGE }

# --- Cell encoding (paint-tech.md section 1) ---
## Bits 0-2 hold PaintColor.
const CELL_COLOR_MASK := 0x07
## Bit 6: Blight Bloom lockout. Survives overwrite and erasure by design —
## re-painting a spent cell must not reset the lockout.
const CELL_SPENT := 0x40
## Bit 7: corrupted. Colour bits survive corruption — corrupted red is red.
const CELL_CORRUPTED := 0x80

const GRID_SIZE := 256
const GRID_CELLS := GRID_SIZE * GRID_SIZE

const PAINT_RESOLUTION := 1024
## The corruption mask is derived from the grid, so it is 1:1 with it.
const CORRUPTION_RESOLUTION := GRID_SIZE
## Paint-layer pixels per grid cell.
const CELL_PIXELS := float(PAINT_RESOLUTION) / float(GRID_SIZE)

# --- Brush generation ---
const BRUSH_COUNT := 5
const BRUSH_RESOLUTION := 128
const BRUSH_WOBBLE_POINTS := 12
const BRUSH_WOBBLE := 0.18
const BRUSH_FEATHER_PX := 2.5
const BRUSH_MIN_SCALE := 0.88
const BRUSH_MAX_SCALE := 1.12
## Erase brushes are scaled past their nominal radius so the wobbly silhouette
## still covers the full circle the caller asked to clear.
const ERASE_OVERSCAN := 1.25

# --- Render queue ---
## Stamps queued in one frame. Overflow drops from the render layer only; the
## grid is always written. Sized for a full Overgrowth dilation ring.
const MAX_QUEUED_STAMPS := 4096
## px, py, half_w, half_h, rotation, flip, r, g, b, a
const STAMP_STRIDE := 10

# Values for _stamp_brush. Zero and up index _brushes.
## Brush-shaped quad that erases.
const STAMP_BRUSH_ERASE := -1
## Axis-aligned rectangle of flat colour.
const STAMP_RECT := -2
## Axis-aligned rectangle that erases.
const STAMP_RECT_ERASE := -3

## Grid rows re-stamped per frame when rebuilding the render layer from a
## restored grid. Runs off the gameplay clock (see grid_from_bytes).
const REBUILD_ROWS_PER_FRAME := 8

## Boundary cells considered by one dilate_color_in_radius call.
const MAX_DILATE_BOUNDARY := 8192

## Cells per side of a density block in find_densest_color_centroid.
const DENSITY_BLOCK := 8
const DENSITY_BLOCKS_PER_SIDE := GRID_SIZE / DENSITY_BLOCK

const MIN_PAINT_ALPHA := 0.2

## Canonical spell palette, indexed by PaintColor (docs/spell-system-design.md
## "Color Palette"). Index 0 (NONE) is never matched against.
const PALETTE := [
	Color(0.0, 0.0, 0.0, 0.0),
	Color(1.0, 0.278, 0.341),  # RED    #FF4757
	Color(0.180, 0.835, 0.451),  # GREEN  #2ED573
	Color(0.271, 0.667, 0.949),  # BLUE   #45AAF2
	Color(0.996, 0.792, 0.341),  # YELLOW #FECA57
	Color(0.647, 0.369, 0.918),  # PURPLE #A55EEA
	Color(1.0, 0.624, 0.263),  # ORANGE #FF9F43
]

## Emitted when the paint area moves or resizes, so the ground surface can
## re-fit itself to the new arena.
signal bounds_changed(center: Vector2, size: float)

var world_size := 50.0
var world_center := Vector2.ZERO

var _grid := PackedByteArray()
var _cell_size := 1.0
var _origin := Vector2.ZERO

# --- Render nodes ---
var _composite_viewport: SubViewport
var _paint_viewport: SubViewport
var _paint_canvas: StampCanvas
var _erase_canvas: StampCanvas
var _brushes: Array[Texture2D] = []
var _splats: SplatDecalPool

var _corruption_image: Image
var _corruption_texture: ImageTexture
var _corruption_dirty := false

# --- Pre-allocated buffers (engine-code.md: zero allocation in hot paths) ---
var _stamp_data := PackedFloat32Array()
var _stamp_brush := PackedInt32Array()
var _stamp_count := 0
## Stamps armed for the draw that is about to happen. Anything queued past this
## point belongs to the next flush, not this one.
var _drawn_count := 0
var _render_dirty := false

var _dilate_boundary := PackedInt32Array()
var _density_counts := PackedInt32Array()

var _rebuild_row := -1


## Canvas layer inside the paint SubViewport. One instance draws colour stamps
## and one draws erase quads, because the two need different blend modes and a
## CanvasItem carries a single material.
class StampCanvas extends Node2D:
	var manager: Node
	var erase_pass := false

	func _draw() -> void:
		manager._draw_queue(self, erase_pass)


func _ready() -> void:
	# Flush the render queue after every other node has had its turn, so paint
	# cast this frame reaches the GPU this frame.
	process_priority = 1000
	_grid.resize(GRID_CELLS)
	_stamp_data.resize(MAX_QUEUED_STAMPS * STAMP_STRIDE)
	_stamp_brush.resize(MAX_QUEUED_STAMPS)
	_dilate_boundary.resize(MAX_DILATE_BOUNDARY)
	_density_counts.resize(DENSITY_BLOCKS_PER_SIDE * DENSITY_BLOCKS_PER_SIDE)
	_generate_brushes()
	_build_render_graph()
	_derive_bounds()
	# On-geometry splats (paint-tech.md "OWNER RULING 2026-08-03"). The pool
	# loads its own Kenney splat silhouettes; the two layers are tied together
	# by size instead — a geometry splat matches the floor blob the same cast
	# writes (#464), which is what makes them read as one system.
	_splats = SplatDecalPool.new()
	_splats.name = "SplatDecals"
	add_child(_splats)


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

## Build irregular splat silhouettes once at startup. The organic edge wobble
## that used to be recomputed per pixel per stamp lives here now; stamps get
## their variety from random brush choice, rotation, scale and flip.
func _generate_brushes() -> void:
	var half := BRUSH_RESOLUTION * 0.5
	var base_radius := half - BRUSH_FEATHER_PX - 1.0
	var wobble := PackedFloat32Array()
	wobble.resize(BRUSH_WOBBLE_POINTS)
	var pixels := PackedByteArray()
	pixels.resize(BRUSH_RESOLUTION * BRUSH_RESOLUTION * 4)

	for _brush_index in BRUSH_COUNT:
		for i in BRUSH_WOBBLE_POINTS:
			wobble[i] = randf_range(-BRUSH_WOBBLE, BRUSH_WOBBLE)
		for y in BRUSH_RESOLUTION:
			var dy := float(y) + 0.5 - half
			for x in BRUSH_RESOLUTION:
				var dx := float(x) + 0.5 - half
				var dist := sqrt(dx * dx + dy * dy)
				# Cosine-interpolate between wobble control points so the
				# silhouette is lumpy but never faceted.
				var t := (atan2(dy, dx) + PI) / TAU * BRUSH_WOBBLE_POINTS
				var lo := int(t) % BRUSH_WOBBLE_POINTS
				var hi := (lo + 1) % BRUSH_WOBBLE_POINTS
				var blend := (1.0 - cos(fmod(t, 1.0) * PI)) * 0.5
				var edge := base_radius * (1.0 + wobble[lo] * (1.0 - blend) + wobble[hi] * blend)
				var alpha := 1.0 - smoothstep(edge - BRUSH_FEATHER_PX, edge, dist)
				var o := (y * BRUSH_RESOLUTION + x) * 4
				pixels[o] = 255
				pixels[o + 1] = 255
				pixels[o + 2] = 255
				pixels[o + 3] = int(alpha * 255.0)
		var img := Image.create_from_data(
			BRUSH_RESOLUTION, BRUSH_RESOLUTION, false, Image.FORMAT_RGBA8, pixels
		)
		_brushes.append(ImageTexture.create_from_image(img))


func _build_render_graph() -> void:
	# Nesting the paint viewport inside the composite viewport makes the
	# renderer draw paint first, so the composite always reads current paint.
	_composite_viewport = SubViewport.new()
	_composite_viewport.name = "PaintComposite"
	_composite_viewport.size = Vector2i(PAINT_RESOLUTION, PAINT_RESOLUTION)
	_composite_viewport.transparent_bg = true
	_composite_viewport.disable_3d = true
	_composite_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_composite_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_composite_viewport)

	_paint_viewport = SubViewport.new()
	_paint_viewport.name = "PaintLayer"
	_paint_viewport.size = Vector2i(PAINT_RESOLUTION, PAINT_RESOLUTION)
	_paint_viewport.transparent_bg = true
	_paint_viewport.disable_3d = true
	# Never cleared: the render target IS the accumulated paint.
	_paint_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	_paint_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_composite_viewport.add_child(_paint_viewport)

	# Erase draws below paint, so a stamp and an erase queued in the same frame
	# resolve as last-writer-wins in favour of the paint.
	_erase_canvas = _make_canvas("EraseCanvas", true)
	_paint_canvas = _make_canvas("PaintCanvas", false)

	_corruption_image = Image.create_empty(
		CORRUPTION_RESOLUTION, CORRUPTION_RESOLUTION, false, Image.FORMAT_RGBA8
	)
	_corruption_image.fill(Color(0, 0, 0, 0))
	_corruption_texture = ImageTexture.create_from_image(_corruption_image)

	var composite_material := ShaderMaterial.new()
	composite_material.shader = load("res://shaders/canvas_paint_composite.gdshader")
	composite_material.set_shader_parameter("paint_tex", _paint_viewport.get_texture())
	composite_material.set_shader_parameter("corruption_tex", _corruption_texture)
	var composite_rect := ColorRect.new()
	composite_rect.name = "CompositeRect"
	composite_rect.size = Vector2(PAINT_RESOLUTION, PAINT_RESOLUTION)
	composite_rect.material = composite_material
	_composite_viewport.add_child(composite_rect)


func _make_canvas(canvas_name: String, erase_pass: bool) -> StampCanvas:
	var canvas := StampCanvas.new()
	canvas.name = canvas_name
	canvas.manager = self
	canvas.erase_pass = erase_pass
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if erase_pass:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/canvas_paint_erase.gdshader")
		canvas.material = mat
	_paint_viewport.add_child(canvas)
	return canvas


## Resize the paint system to cover a different world area. Clears all paint.
func set_world_bounds(center: Vector2, size: float) -> void:
	world_center = center
	world_size = size
	_derive_bounds()
	clear_all()
	bounds_changed.emit(center, size)


func _derive_bounds() -> void:
	_cell_size = world_size / float(GRID_SIZE)
	_origin = Vector2(world_center.x - world_size * 0.5, world_center.y - world_size * 0.5)


## Wipe the grid and the rendered paint back to bare ground.
func clear_all() -> void:
	_grid.fill(0)
	_corruption_image.fill(Color(0, 0, 0, 0))
	_corruption_dirty = true
	_rebuild_row = -1
	if _splats:
		_splats.clear_all()
	clear_render_only()


## Wipe the rendered paint without touching the grid. A full-viewport erase
## quad is how a never-cleared render target gets reset deterministically.
func clear_render_only() -> void:
	_stamp_count = 0
	_queue_quad(
		PAINT_RESOLUTION * 0.5, PAINT_RESOLUTION * 0.5,
		PAINT_RESOLUTION, PAINT_RESOLUTION,
		0.0, 1.0, Color.WHITE, STAMP_RECT_ERASE
	)


# ---------------------------------------------------------------------------
# Coordinate mapping
# ---------------------------------------------------------------------------

## Convert a world XZ position to paint UV coordinates (0-1 across the arena).
func world_to_uv(world_pos: Vector3) -> Vector2:
	return Vector2(
		(world_pos.x - _origin.x) / world_size,
		(world_pos.z - _origin.y) / world_size
	)


func _grid_x(world_x: float) -> float:
	return (world_x - _origin.x) / _cell_size


func _grid_y(world_z: float) -> float:
	return (world_z - _origin.y) / _cell_size


# ---------------------------------------------------------------------------
# Colour identity
# ---------------------------------------------------------------------------

## Snap an arbitrary Color to the nearest canonical palette entry.
##
## This exists so the existing Color-based call sites keep working. It is exact
## for the canonical palette and unambiguous for every colour the game passes
## today, but it is still a nearest-match: call sites that know what they are
## casting should pass logical_color to stamp()/splatter() instead.
##
##   PaintManager.nearest_palette_color(Color(1.0, 0.624, 0.263))  # -> ORANGE
static func nearest_palette_color(color: Color) -> int:
	if color.a < MIN_PAINT_ALPHA:
		return PaintColor.NONE
	var best := int(PaintColor.RED)
	var best_dist := INF
	for i in range(1, PALETTE.size()):
		var p: Color = PALETTE[i]
		var dr := color.r - p.r
		var dg := color.g - p.g
		var db := color.b - p.b
		var dist := dr * dr + dg * dg + db * db
		if dist < best_dist:
			best_dist = dist
			best = i
	return best


# ---------------------------------------------------------------------------
# Stamping
# ---------------------------------------------------------------------------

## Simple stamp — single blob. Use splatter() for explosive impact feel.
##
## color drives the rendered look only. logical_color is what every gameplay
## query reads; pass -1 to derive it from color.
##
## hit_normal/hit_body feed the on-geometry decal pool (visual only): pass the
## surface normal when the caller knows it, and the body struck when it is an
## enemy. Defaults mean "unknown" — nearby geometry is still probed.
##
##   PaintManager.stamp(pos, GREEN_COLOR, 2.0, PaintManager.PaintColor.GREEN)
func stamp(
	world_pos: Vector3, color: Color, radius: float, logical_color: int = -1,
	hit_normal := Vector3.ZERO, hit_body: Node = null
) -> void:
	var logical := logical_color if logical_color >= 0 else nearest_palette_color(color)
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	_write_disc(cx, cy, cell_radius, logical)
	_queue_brush(cx, cy, cell_radius, color, randi() % BRUSH_COUNT)
	_splats.queue_impact(world_pos, color, radius, logical, hit_normal, hit_body)


## Explosive paint splatter — centre blob, satellite splashes; the physics
## droplets the splat pool throws land the thrown paint.
##
## Satellite colour jitter is render-only; every cell written carries the same
## logical colour (paint-tech.md section 1).
##
## hit_normal/hit_body feed the on-geometry decal pool (visual only) — see
## stamp() for the contract.
func splatter(
	world_pos: Vector3, color: Color, radius: float, logical_color: int = -1,
	hit_normal := Vector3.ZERO, hit_body: Node = null
) -> void:
	var logical := logical_color if logical_color >= 0 else nearest_palette_color(color)
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size

	_write_disc(cx, cy, cell_radius, logical)
	_queue_brush(cx, cy, cell_radius, color, randi() % BRUSH_COUNT)
	_splats.queue_impact(world_pos, color, radius, logical, hit_normal, hit_body)

	for _i in randi_range(5, 8):
		var angle := randf() * TAU
		var dist := cell_radius * randf_range(0.6, 1.8)
		var sat_x := cx + cos(angle) * dist
		var sat_y := cy + sin(angle) * dist
		var sat_radius := cell_radius * randf_range(0.15, 0.45)
		_write_disc(sat_x, sat_y, sat_radius, logical)
		_queue_brush(
			sat_x, sat_y, sat_radius,
			Color(
				clampf(color.r + randf_range(-0.08, 0.08), 0.0, 1.0),
				clampf(color.g + randf_range(-0.08, 0.08), 0.0, 1.0),
				clampf(color.b + randf_range(-0.08, 0.08), 0.0, 1.0),
				color.a
			),
			randi() % BRUSH_COUNT
		)


## One physics droplet landing on the floor: a tiny logical disc plus its
## brush stroke at the exact contact point. The splat pool calls this per
## droplet — the ballistic successor of splatter()'s old flung-droplet loop,
## which wrote the same tiny discs at faked offsets.
func droplet_land(world_pos: Vector3, color: Color, radius: float, logical_color: int) -> void:
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	_write_disc(cx, cy, cell_radius, logical_color)
	_queue_brush(cx, cy, cell_radius, color, randi() % BRUSH_COUNT)


## Erase all paint within a circle, returning it to bare ground.
## The spent lockout survives erasure by design.
func erase_radius(world_pos: Vector3, radius: float) -> void:
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	_erase_disc(cx, cy, cell_radius)
	_queue_brush(cx, cy, cell_radius * ERASE_OVERSCAN, Color.WHITE, STAMP_BRUSH_ERASE)
	# Removal must read on every surface — walls and enemies too (#103).
	if _splats:
		_splats.erase_radius(world_pos, radius)


## Erase paint along a line segment with the given width.
func erase_line(start: Vector3, end_pos: Vector3, width: float) -> void:
	var x0 := _grid_x(start.x)
	var y0 := _grid_y(start.z)
	var dx := _grid_x(end_pos.x) - x0
	var dy := _grid_y(end_pos.z) - y0
	var seg_len := sqrt(dx * dx + dy * dy)
	if seg_len < 0.5:
		return
	var half_width := width * 0.5 / _cell_size
	var dir_x := dx / seg_len
	var dir_y := dy / seg_len
	_erase_capsule(x0, y0, dir_x, dir_y, seg_len, half_width)

	# Render the swept capsule as overlapping discs; one per half-width of
	# travel keeps the trail solid.
	var step := maxf(half_width, 1.0)
	var steps := int(seg_len / step)
	for i in steps + 1:
		var t := minf(float(i) * step, seg_len)
		_queue_brush(
			x0 + dir_x * t, y0 + dir_y * t, half_width * ERASE_OVERSCAN,
			Color.WHITE, STAMP_BRUSH_ERASE
		)


# ---------------------------------------------------------------------------
# Grid rasterisation
#
# Each op walks the circle row by row, solving the span analytically instead of
# testing every cell in the bounding box. The loops are deliberately repeated
# rather than abstracted behind a per-cell callback — a Callable per cell would
# cost more than the work it wraps.
# ---------------------------------------------------------------------------

func _row_span_lo(cx: float, half_span: float) -> int:
	# Cell gx covers [gx, gx+1); its centre is gx + 0.5.
	return maxi(ceili(cx - half_span - 0.5), 0)


func _row_span_hi(cx: float, half_span: float) -> int:
	return mini(floori(cx + half_span - 0.5), GRID_SIZE - 1)


func _write_disc(cx: float, cy: float, cell_radius: float, logical: int) -> void:
	cell_radius = maxf(cell_radius, 0.5)
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius
	var bits := logical & CELL_COLOR_MASK
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			var i := row + gx
			# New paint clears corruption (overwriting IS the cleanse) and
			# keeps the spent lockout.
			_grid[i] = (_grid[i] & CELL_SPENT) | bits
	_render_dirty = true


func _erase_disc(cx: float, cy: float, cell_radius: float) -> void:
	cell_radius = maxf(cell_radius, 0.5)
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			_grid[row + gx] = _grid[row + gx] & CELL_SPENT


func _erase_capsule(
	x0: float, y0: float, dir_x: float, dir_y: float, seg_len: float, half_width: float
) -> void:
	var x1 := x0 + dir_x * seg_len
	var y1 := y0 + dir_y * seg_len
	var min_x := maxi(floori(minf(x0, x1) - half_width), 0)
	var max_x := mini(ceili(maxf(x0, x1) + half_width), GRID_SIZE - 1)
	var min_y := maxi(floori(minf(y0, y1) - half_width), 0)
	var max_y := mini(ceili(maxf(y0, y1) + half_width), GRID_SIZE - 1)
	var w2 := half_width * half_width
	for gy in range(min_y, max_y + 1):
		var row := gy * GRID_SIZE
		var py := float(gy) + 0.5 - y0
		for gx in range(min_x, max_x + 1):
			var px := float(gx) + 0.5 - x0
			var proj := clampf(px * dir_x + py * dir_y, 0.0, seg_len)
			var ox := px - dir_x * proj
			var oy := py - dir_y * proj
			if ox * ox + oy * oy <= w2:
				_grid[row + gx] = _grid[row + gx] & CELL_SPENT


# ---------------------------------------------------------------------------
# Queries — every one reads the grid
# ---------------------------------------------------------------------------

## Raw cell byte at a world position, 0 outside the arena. Use this in hot
## paths and test it against CELL_COLOR_MASK / CELL_CORRUPTED / CELL_SPENT;
## it allocates nothing.
##
##   var cell := PaintManager.get_cell_raw(global_position)
##   if cell & PaintManager.CELL_CORRUPTED:
##       return
func get_cell_raw(world_pos: Vector3) -> int:
	var gx := floori(_grid_x(world_pos.x))
	var gy := floori(_grid_y(world_pos.z))
	if gx < 0 or gx >= GRID_SIZE or gy < 0 or gy >= GRID_SIZE:
		return 0
	return _grid[gy * GRID_SIZE + gx]


## Paint colour at a world position. Exact — no thresholds, no classification.
func get_cell_color(world_pos: Vector3) -> int:
	return get_cell_raw(world_pos) & CELL_COLOR_MASK


## Full cell state as {color, corrupted, spent}. Allocates a Dictionary — use
## get_cell_raw() in per-frame code.
func get_cell_state(world_pos: Vector3) -> Dictionary:
	var cell := get_cell_raw(world_pos)
	return {
		"color": cell & CELL_COLOR_MASK,
		"corrupted": (cell & CELL_CORRUPTED) != 0,
		"spent": (cell & CELL_SPENT) != 0,
	}


func is_cell_corrupted(world_pos: Vector3) -> bool:
	return (get_cell_raw(world_pos) & CELL_CORRUPTED) != 0


func is_cell_spent(world_pos: Vector3) -> bool:
	return (get_cell_raw(world_pos) & CELL_SPENT) != 0


## Cells of the given colour inside the radius. Drives Eruption and Overcharge.
##
##   var red := PaintManager.count_color_in_radius(pos, PaintManager.PaintColor.RED, 6.0)
func count_color_in_radius(world_pos: Vector3, color: int, radius: float) -> int:
	var total := 0
	var bits := color & CELL_COLOR_MASK
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			if (_grid[row + gx] & CELL_COLOR_MASK) == bits:
				total += 1
	return total


## Consume every cell of the given colour inside the radius, returning how many
## were cleared. Drives Eruption (R5) and Overcharge (Y5).
##
## The grid clears exactly the matching cells. The render layer erases the
## whole circle, so paint of other colours inside the radius disappears
## visually while surviving in the grid — exact per-cell re-stamping would cost
## one quad per surviving cell (~31k on a 20-unit radius).
func clear_color_in_radius(world_pos: Vector3, color: int, radius: float) -> int:
	var cleared := 0
	var bits := color & CELL_COLOR_MASK
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			var i := row + gx
			if (_grid[i] & CELL_COLOR_MASK) == bits:
				_grid[i] = _grid[i] & CELL_SPENT
				cleared += 1
	if cleared > 0:
		_queue_brush(cx, cy, cell_radius * ERASE_OVERSCAN, Color.WHITE, STAMP_BRUSH_ERASE)
		# Consumption reads on every surface, same whole-circle rule as the
		# render erase above (#103).
		if _splats:
			_splats.erase_radius(world_pos, radius)
	return cleared


## Grow the colour's footprint outward by growth world units, filling only bare
## ground. Drives Overgrowth (G4).
func dilate_color_in_radius(world_pos: Vector3, color: int, radius: float, growth: float) -> void:
	var bits := color & CELL_COLOR_MASK
	if bits == PaintColor.NONE:
		return
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	var grow_cells := maxf(growth / _cell_size, 1.0)
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius

	# Pass 1: collect boundary cells against the untouched grid, so growth
	# cannot chain outward from cells this call just created.
	var boundary_count := 0
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			var i := row + gx
			if (_grid[i] & CELL_COLOR_MASK) != bits:
				continue
			if not _has_bare_neighbour(gx, gy, i):
				continue
			if boundary_count >= MAX_DILATE_BOUNDARY:
				break
			_dilate_boundary[boundary_count] = i
			boundary_count += 1

	# Pass 2: grow a disc from each boundary cell into bare ground only.
	var render_color: Color = PALETTE[bits]
	for b in boundary_count:
		var i: int = _dilate_boundary[b]
		var bx := float(i % GRID_SIZE) + 0.5
		var by := float(i / GRID_SIZE) + 0.5
		_grow_disc(bx, by, grow_cells, bits)
		_queue_brush(bx, by, grow_cells, render_color, randi() % BRUSH_COUNT)


func _has_bare_neighbour(gx: int, gy: int, i: int) -> bool:
	if gx > 0 and (_grid[i - 1] & CELL_COLOR_MASK) == PaintColor.NONE:
		return true
	if gx < GRID_SIZE - 1 and (_grid[i + 1] & CELL_COLOR_MASK) == PaintColor.NONE:
		return true
	if gy > 0 and (_grid[i - GRID_SIZE] & CELL_COLOR_MASK) == PaintColor.NONE:
		return true
	if gy < GRID_SIZE - 1 and (_grid[i + GRID_SIZE] & CELL_COLOR_MASK) == PaintColor.NONE:
		return true
	return false


func _grow_disc(cx: float, cy: float, cell_radius: float, bits: int) -> void:
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			var i := row + gx
			if (_grid[i] & CELL_COLOR_MASK) == PaintColor.NONE:
				_grid[i] = (_grid[i] & CELL_SPENT) | bits
	_render_dirty = true


## Mark cells inside the radius as spent (Blight Bloom's 10s lockout). The
## caster owns the timer and calls clear_spent_in_radius() when it expires.
func set_spent_in_radius(world_pos: Vector3, radius: float) -> void:
	_set_spent_in_radius(world_pos, radius, true)


func clear_spent_in_radius(world_pos: Vector3, radius: float) -> void:
	_set_spent_in_radius(world_pos, radius, false)


func _set_spent_in_radius(world_pos: Vector3, radius: float, spent: bool) -> void:
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			var i := row + gx
			_grid[i] = (_grid[i] | CELL_SPENT) if spent else (_grid[i] & ~CELL_SPENT)


## Corrupt existing paint inside the radius. Bare ground stays bare —
## corruption inverts the player's paint, it cannot create paint
## (docs/boss-palette.md). Colour bits survive.
func corrupt_radius(world_pos: Vector3, radius: float) -> void:
	_set_corrupt_in_radius(world_pos, radius, true)
	# Inversion must read on every surface — walls and enemies too (#103).
	if _splats:
		_splats.corrupt_radius(world_pos, radius)


## Cleanse corruption inside the radius, preserving the underlying colour.
func cleanse_radius(world_pos: Vector3, radius: float) -> void:
	_set_corrupt_in_radius(world_pos, radius, false)


func _set_corrupt_in_radius(world_pos: Vector3, radius: float, corrupt: bool) -> void:
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius
	var mask := Color(1, 1, 1, 1) if corrupt else Color(0, 0, 0, 0)
	var touched := false
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			var i := row + gx
			if corrupt and (_grid[i] & CELL_COLOR_MASK) == PaintColor.NONE:
				continue
			_grid[i] = (_grid[i] | CELL_CORRUPTED) if corrupt else (_grid[i] & ~CELL_CORRUPTED)
			_corruption_image.set_pixel(gx, gy, mask)
			touched = true
	if touched:
		_corruption_dirty = true


## Fraction of the arena carrying paint, 0-1. Drives the ambient audio bed.
## Full-grid scan — call it on a timer, not every frame.
func painted_fraction() -> float:
	var painted := 0
	for i in GRID_CELLS:
		if (_grid[i] & CELL_COLOR_MASK) != PaintColor.NONE:
			painted += 1
	return float(painted) / float(GRID_CELLS)


## World position of the densest cluster of the given colour within the radius,
## for the controller reticle's soft snap (docs/controller-input.md). The
## returned y matches world_pos.y.
##
## Returns Vector3(NAN, NAN, NAN) when the colour is not present in range —
## test it with is_nan(result.x).
func find_densest_color_centroid(world_pos: Vector3, color: int, radius: float) -> Vector3:
	var bits := color & CELL_COLOR_MASK
	var cx := _grid_x(world_pos.x)
	var cy := _grid_y(world_pos.z)
	var cell_radius := radius / _cell_size
	var min_x := maxi(floori(cx - cell_radius), 0)
	var max_x := mini(ceili(cx + cell_radius), GRID_SIZE - 1)
	var min_y := maxi(floori(cy - cell_radius), 0)
	var max_y := mini(ceili(cy + cell_radius), GRID_SIZE - 1)
	var r2 := cell_radius * cell_radius

	var block_min_x := min_x / DENSITY_BLOCK
	var block_max_x := max_x / DENSITY_BLOCK
	var block_min_y := min_y / DENSITY_BLOCK
	var block_max_y := max_y / DENSITY_BLOCK
	for by in range(block_min_y, block_max_y + 1):
		var brow := by * DENSITY_BLOCKS_PER_SIDE
		for bx in range(block_min_x, block_max_x + 1):
			_density_counts[brow + bx] = 0

	# Bucket matching cells into blocks, then take the densest block.
	var found := false
	for gy in range(min_y, max_y + 1):
		var dy := float(gy) + 0.5 - cy
		var span := r2 - dy * dy
		if span < 0.0:
			continue
		var half_span := sqrt(span)
		var row := gy * GRID_SIZE
		var brow := (gy / DENSITY_BLOCK) * DENSITY_BLOCKS_PER_SIDE
		for gx in range(_row_span_lo(cx, half_span), _row_span_hi(cx, half_span) + 1):
			if (_grid[row + gx] & CELL_COLOR_MASK) == bits:
				_density_counts[brow + gx / DENSITY_BLOCK] += 1
				found = true
	if not found:
		return Vector3(NAN, NAN, NAN)

	var best_bx := block_min_x
	var best_by := block_min_y
	var best_count := -1
	for by in range(block_min_y, block_max_y + 1):
		var brow := by * DENSITY_BLOCKS_PER_SIDE
		for bx in range(block_min_x, block_max_x + 1):
			var c: int = _density_counts[brow + bx]
			if c > best_count:
				best_count = c
				best_bx = bx
				best_by = by

	# Centroid of matching cells across the winning block and its neighbours,
	# so the snap point sits inside the cluster rather than on a block seam.
	var sum_x := 0.0
	var sum_y := 0.0
	var total := 0
	for gy in range(
		maxi((best_by - 1) * DENSITY_BLOCK, min_y),
		mini((best_by + 2) * DENSITY_BLOCK - 1, max_y) + 1
	):
		var row := gy * GRID_SIZE
		for gx in range(
			maxi((best_bx - 1) * DENSITY_BLOCK, min_x),
			mini((best_bx + 2) * DENSITY_BLOCK - 1, max_x) + 1
		):
			if (_grid[row + gx] & CELL_COLOR_MASK) == bits:
				sum_x += float(gx) + 0.5
				sum_y += float(gy) + 0.5
				total += 1
	if total == 0:
		return Vector3(NAN, NAN, NAN)
	return Vector3(
		_origin.x + sum_x / float(total) * _cell_size,
		world_pos.y,
		_origin.y + sum_y / float(total) * _cell_size
	)


# ---------------------------------------------------------------------------
# Serialisation (suspend / resume)
# ---------------------------------------------------------------------------

## Snapshot the logical grid — 65 KB, the whole gameplay state of the paint.
func grid_to_bytes() -> PackedByteArray:
	return _grid.duplicate()


## Restore a snapshot and rebuild the render layer from it.
##
## The rebuild re-stamps the grid row by row at REBUILD_ROWS_PER_FRAME, merging
## runs of same-coloured cells in a row into one rectangle each. It runs off
## the gameplay clock — a restored arena finishes filling in over ~32 frames of
## the load screen, and every gameplay query is already correct on the first
## frame because those read the grid, not the render.
func grid_from_bytes(bytes: PackedByteArray) -> bool:
	if bytes.size() != GRID_CELLS:
		push_error(
			"PaintManager.grid_from_bytes: expected %d bytes, got %d. The snapshot is from a different grid size — discard it and start the run from a cleared grid."
			% [GRID_CELLS, bytes.size()]
		)
		return false
	_grid = bytes.duplicate()
	_rebuild_corruption_mask()
	clear_render_only()
	_rebuild_row = 0
	return true


func _rebuild_corruption_mask() -> void:
	var on := Color(1, 1, 1, 1)
	var off := Color(0, 0, 0, 0)
	for gy in GRID_SIZE:
		var row := gy * GRID_SIZE
		for gx in GRID_SIZE:
			_corruption_image.set_pixel(gx, gy, on if (_grid[row + gx] & CELL_CORRUPTED) else off)
	_corruption_dirty = true


func _advance_rebuild() -> void:
	if _rebuild_row < 0:
		return
	var end_row := mini(_rebuild_row + REBUILD_ROWS_PER_FRAME, GRID_SIZE)
	for gy in range(_rebuild_row, end_row):
		var row := gy * GRID_SIZE
		var gx := 0
		while gx < GRID_SIZE:
			var bits := _grid[row + gx] & CELL_COLOR_MASK
			if bits == PaintColor.NONE:
				gx += 1
				continue
			var run_start := gx
			while gx < GRID_SIZE and (_grid[row + gx] & CELL_COLOR_MASK) == bits:
				gx += 1
			var run_len := gx - run_start
			_queue_quad(
				(float(run_start) + run_len * 0.5) * CELL_PIXELS,
				(float(gy) + 0.5) * CELL_PIXELS,
				run_len * CELL_PIXELS * 0.5,
				CELL_PIXELS * 0.5,
				0.0, 1.0, PALETTE[bits], STAMP_RECT
			)
	_rebuild_row = end_row
	if _rebuild_row >= GRID_SIZE:
		_rebuild_row = -1


# ---------------------------------------------------------------------------
# Render queue
# ---------------------------------------------------------------------------

## Queue one brush quad, sized and positioned in grid-cell space. All the
## randomness happens here, never in _draw_queue — a canvas can redraw the same
## queue more than once and the result must not change.
func _queue_brush(
	cell_x: float, cell_y: float, cell_radius: float, color: Color, brush: int
) -> void:
	var half := cell_radius * CELL_PIXELS * randf_range(BRUSH_MIN_SCALE, BRUSH_MAX_SCALE)
	_queue_quad(
		cell_x * CELL_PIXELS,
		cell_y * CELL_PIXELS,
		half, half,
		randf() * TAU,
		1.0 if randf() < 0.5 else -1.0,
		color,
		brush
	)


func _queue_quad(
	px: float, py: float, half_w: float, half_h: float,
	rotation: float, flip: float, color: Color, brush: int
) -> void:
	if _stamp_count >= MAX_QUEUED_STAMPS:
		return
	var o := _stamp_count * STAMP_STRIDE
	_stamp_data[o] = px
	_stamp_data[o + 1] = py
	_stamp_data[o + 2] = maxf(half_w, 0.5)
	_stamp_data[o + 3] = maxf(half_h, 0.5)
	_stamp_data[o + 4] = rotation
	_stamp_data[o + 5] = flip
	_stamp_data[o + 6] = color.r
	_stamp_data[o + 7] = color.g
	_stamp_data[o + 8] = color.b
	_stamp_data[o + 9] = color.a
	_stamp_brush[_stamp_count] = brush
	_stamp_count += 1
	_render_dirty = true


func _draw_queue(canvas: StampCanvas, erase_pass: bool) -> void:
	for s in _drawn_count:
		var brush: int = _stamp_brush[s]
		var is_erase := brush == STAMP_BRUSH_ERASE or brush == STAMP_RECT_ERASE
		if is_erase != erase_pass:
			continue
		var o := s * STAMP_STRIDE
		var half_w := _stamp_data[o + 2]
		var half_h := _stamp_data[o + 3]
		canvas.draw_set_transform(
			Vector2(_stamp_data[o], _stamp_data[o + 1]),
			_stamp_data[o + 4],
			Vector2(_stamp_data[o + 5], 1.0)
		)
		var rect := Rect2(-half_w, -half_h, half_w * 2.0, half_h * 2.0)
		var color := Color(
			_stamp_data[o + 6], _stamp_data[o + 7], _stamp_data[o + 8], _stamp_data[o + 9]
		)
		if brush == STAMP_RECT or brush == STAMP_RECT_ERASE:
			canvas.draw_rect(rect, color)
		else:
			canvas.draw_texture_rect(
				_brushes[0 if brush == STAMP_BRUSH_ERASE else brush], rect, false, color
			)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _process(_delta: float) -> void:
	_retire_drawn_stamps()
	_advance_rebuild()

	if _stamp_count > 0:
		# Both canvases redraw, so a spent command list never re-stamps the
		# never-cleared target on a later viewport update.
		_drawn_count = _stamp_count
		_erase_canvas.queue_redraw()
		_paint_canvas.queue_redraw()
		_request_render(_paint_viewport)

	if _render_dirty or _corruption_dirty:
		if _corruption_dirty:
			_corruption_texture.update(_corruption_image)
			_corruption_dirty = false
		_request_render(_composite_viewport)
		_render_dirty = false


## Drop the stamps that were drawn last frame, keeping any queued after the
## arming point.
##
## This runs at process_priority 1000, after every other node's _process, so the
## draw armed last frame has already happened. Stamps can still arrive after
## that — an `await get_tree().process_frame` resumes past it, and so do
## deferred calls — so the tail is compacted to the front instead of the whole
## queue being cleared. Clearing it outright silently discarded that paint.
func _retire_drawn_stamps() -> void:
	if _drawn_count == 0:
		return
	var remaining := _stamp_count - _drawn_count
	for i in remaining:
		var src := (_drawn_count + i) * STAMP_STRIDE
		var dst := i * STAMP_STRIDE
		for k in STAMP_STRIDE:
			_stamp_data[dst + k] = _stamp_data[src + k]
		_stamp_brush[i] = _stamp_brush[_drawn_count + i]
	_stamp_count = remaining
	_drawn_count = 0


## Arm a SubViewport for exactly one more render.
##
## Godot 4.6 leaves render_target_update_mode reading UPDATE_ONCE after the
## one-shot has been consumed, so assigning UPDATE_ONCE again is a no-op and
## the viewport never redraws. Cycling through UPDATE_DISABLED forces the
## property to change and re-arms it. Verified on 4.6.stable: without the
## cycle, only the first flush after startup ever reached the paint layer.
func _request_render(viewport: SubViewport) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


# ---------------------------------------------------------------------------
# Texture access
# ---------------------------------------------------------------------------

## Composited paint + corruption texture for the ground decal.
func get_paint_texture() -> Texture2D:
	return _composite_viewport.get_texture()


## Corruption mask, 1:1 with the logical grid. Red channel is the mask.
func get_corruption_texture() -> Texture2D:
	return _corruption_texture


## The on-geometry splat pool. Visual only — the grid is gameplay authority.
func get_splat_pool() -> SplatDecalPool:
	return _splats
