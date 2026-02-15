extends Decal

## Projects the paint texture onto all 3D geometry from above.
## The texture is set once — PaintManager updates it in-place via
## ImageTexture.update(), so the Decal sees changes automatically.

func _ready() -> void:
	texture_albedo = PaintManager.get_paint_texture()
