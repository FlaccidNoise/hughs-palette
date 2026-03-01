extends Node

## Paint system using CPU-side Image + ImageTexture.
## Stamps paint circles onto a 1024x1024 Image, then updates an ImageTexture
## for the post-process shader. The CPU image is authoritative for both
## gameplay queries and rendering.

const PAINT_RESOLUTION := 1024

# --- Color identification ---
const COLOR_THRESHOLD := 0.3
const COLOR_DOMINANCE := 2.0
const MIN_PAINT_ALPHA := 0.2

enum PaintColor { NONE, RED, GREEN, BLUE, YELLOW, PURPLE, ORANGE }

static func identify_color(color: Color) -> PaintColor:
	if color.a < MIN_PAINT_ALPHA:
		return PaintColor.NONE
	# Compound colors first (require multiple channels high)
	if color.r > COLOR_THRESHOLD and color.g > COLOR_THRESHOLD and color.b < COLOR_THRESHOLD:
		if color.g < color.r and color.b < 0.2:
			return PaintColor.ORANGE
		return PaintColor.YELLOW
	if color.r > COLOR_THRESHOLD and color.b > COLOR_THRESHOLD and color.g < COLOR_THRESHOLD:
		return PaintColor.PURPLE
	# Single-channel dominant
	if color.r > COLOR_THRESHOLD and color.r > color.g * COLOR_DOMINANCE and color.r > color.b * COLOR_DOMINANCE:
		return PaintColor.RED
	if color.g > COLOR_THRESHOLD and color.g > color.r * COLOR_DOMINANCE and color.g > color.b * COLOR_DOMINANCE:
		return PaintColor.GREEN
	if color.b > COLOR_THRESHOLD and color.b > color.r * COLOR_DOMINANCE and color.b > color.g * COLOR_DOMINANCE:
		return PaintColor.BLUE
	return PaintColor.NONE

func identify_color_at_world_pos(world_pos: Vector3) -> PaintColor:
	return PaintManager.identify_color(get_color_at_world_pos(world_pos))

var world_size := 50.0
var world_center := Vector2.ZERO

var paint_image: Image
var paint_texture: ImageTexture
var _dirty: bool = false
var texture_updated_this_frame: bool = false


func _ready() -> void:
	_setup_paint_image()


func _setup_paint_image() -> void:
	paint_image = Image.create(PAINT_RESOLUTION, PAINT_RESOLUTION, false, Image.FORMAT_RGBA8)
	paint_image.fill(Color(0, 0, 0, 0))
	paint_texture = ImageTexture.create_from_image(paint_image)


## Convert a world XZ position to paint texture UV coordinates (0-1 range).
func world_to_uv(world_pos: Vector3) -> Vector2:
	var u := (world_pos.x - world_center.x + world_size * 0.5) / world_size
	var v := (world_pos.z - world_center.y + world_size * 0.5) / world_size
	return Vector2(u, v)


## Convert world XZ to pixel coordinates on the paint texture.
func world_to_pixel(world_pos: Vector3) -> Vector2i:
	var uv := world_to_uv(world_pos)
	var px := clampi(int(uv.x * PAINT_RESOLUTION), 0, PAINT_RESOLUTION - 1)
	var py := clampi(int(uv.y * PAINT_RESOLUTION), 0, PAINT_RESOLUTION - 1)
	return Vector2i(px, py)


## Simple stamp — single circle. Use splatter() for explosive impact feel.
func stamp(world_pos: Vector3, color: Color, radius: float) -> void:
	var uv := world_to_uv(world_pos)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return
	var pixel_pos := Vector2(uv.x * PAINT_RESOLUTION, uv.y * PAINT_RESOLUTION)
	var pixel_radius := (radius / world_size) * PAINT_RESOLUTION
	_stamp_circle(pixel_pos, pixel_radius, color)
	_dirty = true


## Explosive paint splatter — center blob + satellite splashes.
func splatter(world_pos: Vector3, color: Color, radius: float) -> void:
	var uv := world_to_uv(world_pos)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return

	var center := Vector2(uv.x * PAINT_RESOLUTION, uv.y * PAINT_RESOLUTION)
	var base_radius := (radius / world_size) * PAINT_RESOLUTION

	# Main center blob
	_stamp_circle(center, base_radius, color)

	# Satellite splashes flung outward
	var num_satellites := randi_range(5, 8)
	for i in num_satellites:
		var angle := randf() * TAU
		var dist := base_radius * randf_range(0.6, 1.8)
		var sat_center := center + Vector2(cos(angle), sin(angle)) * dist
		var sat_radius := base_radius * randf_range(0.15, 0.45)
		var sat_color := color
		sat_color.r = clampf(color.r + randf_range(-0.08, 0.08), 0.0, 1.0)
		sat_color.g = clampf(color.g + randf_range(-0.08, 0.08), 0.0, 1.0)
		sat_color.b = clampf(color.b + randf_range(-0.08, 0.08), 0.0, 1.0)
		_stamp_circle(sat_center, sat_radius, sat_color)

	# Tiny droplets flung further
	var num_droplets := randi_range(3, 6)
	for i in num_droplets:
		var angle := randf() * TAU
		var dist := base_radius * randf_range(1.5, 2.8)
		var drop_center := center + Vector2(cos(angle), sin(angle)) * dist
		var drop_radius := base_radius * randf_range(0.06, 0.15)
		_stamp_circle(drop_center, drop_radius, color)

	_dirty = true


## Erase all paint within a circle, returning it to unpainted state.
func erase_radius(world_pos: Vector3, radius: float) -> void:
	var uv := world_to_uv(world_pos)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return
	var center := Vector2(uv.x * PAINT_RESOLUTION, uv.y * PAINT_RESOLUTION)
	var pixel_radius := (radius / world_size) * PAINT_RESOLUTION
	_erase_circle(center, pixel_radius)
	_dirty = true


func _erase_circle(center: Vector2, radius: float) -> void:
	if radius < 0.5:
		return
	var min_x := maxi(int(center.x - radius), 0)
	var max_x := mini(int(center.x + radius), PAINT_RESOLUTION - 1)
	var min_y := maxi(int(center.y - radius), 0)
	var max_y := mini(int(center.y + radius), PAINT_RESOLUTION - 1)
	var clear_color := Color(0, 0, 0, 0)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var dx := float(x) - center.x
			var dy := float(y) - center.y
			if dx * dx + dy * dy <= radius * radius:
				paint_image.set_pixel(x, y, clear_color)


## Erase paint along a line segment with given width.
func erase_line(start: Vector3, end_pos: Vector3, width: float) -> void:
	var uv_start := world_to_uv(start)
	var uv_end := world_to_uv(end_pos)
	var p0 := Vector2(uv_start.x * PAINT_RESOLUTION, uv_start.y * PAINT_RESOLUTION)
	var p1 := Vector2(uv_end.x * PAINT_RESOLUTION, uv_end.y * PAINT_RESOLUTION)
	var pixel_width := (width / world_size) * PAINT_RESOLUTION

	var dir := p1 - p0
	var seg_len := dir.length()
	if seg_len < 0.5:
		return
	dir = dir / seg_len  # normalize

	var min_x := maxi(int(minf(p0.x, p1.x) - pixel_width), 0)
	var max_x := mini(int(maxf(p0.x, p1.x) + pixel_width), PAINT_RESOLUTION - 1)
	var min_y := maxi(int(minf(p0.y, p1.y) - pixel_width), 0)
	var max_y := mini(int(maxf(p0.y, p1.y) + pixel_width), PAINT_RESOLUTION - 1)
	var clear_color := Color(0, 0, 0, 0)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var px := Vector2(float(x), float(y))
			var to_px := px - p0
			var proj := to_px.dot(dir)
			proj = clampf(proj, 0.0, seg_len)
			var closest := p0 + dir * proj
			var dist := px.distance_to(closest)
			if dist <= pixel_width * 0.5:
				paint_image.set_pixel(x, y, clear_color)

	_dirty = true


func _process(_delta: float) -> void:
	texture_updated_this_frame = false
	if _dirty:
		paint_texture.update(paint_image)
		_dirty = false
		texture_updated_this_frame = true


## Write a circle with smooth organic edge wobble to the paint image.
func _stamp_circle(center: Vector2, radius: float, color: Color) -> void:
	if radius < 0.5:
		return
	var margin := radius * 0.3
	var min_x := maxi(int(center.x - radius - margin), 0)
	var max_x := mini(int(center.x + radius + margin), PAINT_RESOLUTION - 1)
	var min_y := maxi(int(center.y - radius - margin), 0)
	var max_y := mini(int(center.y + radius + margin), PAINT_RESOLUTION - 1)

	# More control points with smooth interpolation for organic shape
	var wobble_count := 12
	var wobble_offsets: Array[float] = []
	for i in wobble_count:
		wobble_offsets.append(randf_range(-0.18, 0.18))

	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var dx := float(x) - center.x
			var dy := float(y) - center.y
			var dist := sqrt(dx * dx + dy * dy)
			var angle := atan2(dy, dx)

			# Cosine interpolation between wobble points for smooth edges
			var t_angle := (angle + PI) / TAU * wobble_count
			var idx_lo := int(t_angle) % wobble_count
			var idx_hi := (idx_lo - 1 + wobble_count) % wobble_count
			var blend_t := fmod(t_angle, 1.0)
			var smooth := (1.0 - cos(blend_t * PI)) * 0.5
			var wobble := wobble_offsets[idx_lo] * (1.0 - smooth) + wobble_offsets[idx_hi] * smooth
			var effective_radius := radius * (1.0 + wobble)

			if dist <= effective_radius:
				paint_image.set_pixel(x, y, Color(color.r, color.g, color.b, 1.0))


## Query paint color at a world position (CPU-side, authoritative for gameplay).
func get_color_at_world_pos(world_pos: Vector3) -> Color:
	var pixel := world_to_pixel(world_pos)
	return paint_image.get_pixel(pixel.x, pixel.y)


## Resize the paint system to cover a different world area.
func set_world_bounds(center: Vector2, size: float) -> void:
	world_center = center
	world_size = size
	_setup_paint_image()


## Resize the paint system (legacy — assumes center at origin).
func set_world_size(size: float) -> void:
	set_world_bounds(Vector2.ZERO, size)


## Get the paint texture for shader use.
func get_paint_texture() -> ImageTexture:
	return paint_texture
