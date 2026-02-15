extends MeshInstance3D

## Assigns the paint texture to the post-process spatial shader every frame.
## This ensures the shader always has a valid reference even after texture updates.

var _shader_mat: ShaderMaterial


func _ready() -> void:
	_shader_mat = material_override as ShaderMaterial


func _process(_delta: float) -> void:
	if not _shader_mat:
		return
	var paint_tex: ImageTexture = PaintManager.get_paint_texture()
	if paint_tex:
		_shader_mat.set_shader_parameter("paint_texture", paint_tex)
