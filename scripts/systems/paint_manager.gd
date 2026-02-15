extends Node

## Paint system using CPU-side Image + ImageTexture.
## Stamps paint circles onto a 1024x1024 Image, then updates an ImageTexture
## for the post-process shader. The CPU image is authoritative for both
## gameplay queries and rendering.

const PAINT_RESOLUTION := 1024
const WORLD_SIZE := 50.0  # Must match arena floor size

var paint_image: Image
var paint_texture: ImageTexture
var _dirty: bool = false


func _ready() -> void:
	_setup_paint_image()


func _setup_paint_image() -> void:
	paint_image = Image.create(PAINT_RESOLUTION, PAINT_RESOLUTION, false, Image.FORMAT_RGBA8)
	paint_image.fill(Color(0, 0, 0, 0))
	paint_texture = ImageTexture.create_from_image(paint_image)


## Convert a world XZ position to paint texture UV coordinates (0-1 range).
func world_to_uv(world_pos: Vector3) -> Vector2:
	var u := (world_pos.x + WORLD_SIZE * 0.5) / WORLD_SIZE
	var v := (world_pos.z + WORLD_SIZE * 0.5) / WORLD_SIZE
	return Vector2(u, v)


## Convert world XZ to pixel coordinates on the paint texture.
func world_to_pixel(world_pos: Vector3) -> Vector2i:
	var uv := world_to_uv(world_pos)
	var px := clampi(int(uv.x * PAINT_RESOLUTION), 0, PAINT_RESOLUTION - 1)
	var py := clampi(int(uv.y * PAINT_RESOLUTION), 0, PAINT_RESOLUTION - 1)
	return Vector2i(px, py)


## Stamp a paint circle at the given world position.
func stamp(world_pos: Vector3, color: Color, radius: float) -> void:
	var uv := world_to_uv(world_pos)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return

	var pixel_pos := Vector2(uv.x * PAINT_RESOLUTION, uv.y * PAINT_RESOLUTION)
	var pixel_radius := (radius / WORLD_SIZE) * PAINT_RESOLUTION

	_stamp_image(pixel_pos, pixel_radius, color)
	_dirty = true


func _process(_delta: float) -> void:
	if _dirty:
		paint_texture.update(paint_image)
		_dirty = false


## Write a soft circle to the paint image.
func _stamp_image(center: Vector2, radius: float, color: Color) -> void:
	var min_x := maxi(int(center.x - radius), 0)
	var max_x := mini(int(center.x + radius), PAINT_RESOLUTION - 1)
	var min_y := maxi(int(center.y - radius), 0)
	var max_y := mini(int(center.y + radius), PAINT_RESOLUTION - 1)

	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var dist := Vector2(x, y).distance_to(center)
			if dist <= radius:
				var alpha: float = clampf(1.0 - (dist / radius), 0.0, 1.0)
				alpha = alpha * alpha
				var existing := paint_image.get_pixel(x, y)
				var blended := existing.lerp(color, alpha)
				blended.a = max(existing.a, alpha * color.a)
				paint_image.set_pixel(x, y, blended)


## Query paint color at a world position (CPU-side, authoritative for gameplay).
func get_color_at_world_pos(world_pos: Vector3) -> Color:
	var pixel := world_to_pixel(world_pos)
	return paint_image.get_pixel(pixel.x, pixel.y)


## Get the paint texture for shader use.
func get_paint_texture() -> ImageTexture:
	return paint_texture
