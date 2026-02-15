extends MeshInstance3D

## Feeds the paint texture to the ground plane shader once at startup.
## ImageTexture.update() modifies the texture object in-place, so the
## shader sees changes automatically without re-setting the parameter.

var _shader_mat: ShaderMaterial


func _ready() -> void:
	_shader_mat = material_override as ShaderMaterial
	if _shader_mat:
		var paint_tex: ImageTexture = PaintManager.get_paint_texture()
		if paint_tex:
			_shader_mat.set_shader_parameter("paint_texture", paint_tex)
