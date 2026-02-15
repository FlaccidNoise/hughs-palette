extends Decal

## Projects the paint texture onto all 3D geometry from above.
## Syncs the texture reference each frame because PaintManager may
## recreate it (e.g. when set_world_size() is called during level load).

var _current_tex: ImageTexture

func _process(_delta: float) -> void:
	var tex := PaintManager.get_paint_texture()
	if tex != _current_tex:
		texture_albedo = tex
		_current_tex = tex
	elif PaintManager.texture_updated_this_frame:
		texture_albedo = null
		texture_albedo = tex
