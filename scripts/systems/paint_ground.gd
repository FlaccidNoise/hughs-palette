extends MeshInstance3D

## The flat surface the ground paint is drawn on. Sits just above the arena
## floor and samples PaintManager's composited paint texture by world position.
##
## Replaces the old projected Decal: Godot 4.6 rejects a ViewportTexture on a
## Decal and offers only a get_image() CPU round-trip (see
## shaders/spatial_paint_ground.gdshader).

## Lift above the floor plane; enough to beat z-fighting, small enough that the
## 45-degree camera cannot see the gap.
const GROUND_OFFSET := 0.02


func _ready() -> void:
	var mat := material_override as ShaderMaterial
	mat.set_shader_parameter("paint_tex", PaintManager.get_paint_texture())
	PaintManager.bounds_changed.connect(_on_bounds_changed)
	_on_bounds_changed(PaintManager.world_center, PaintManager.world_size)


func _on_bounds_changed(center: Vector2, size: float) -> void:
	var plane := mesh as PlaneMesh
	plane.size = Vector2(size, size)
	global_position = Vector3(center.x, GROUND_OFFSET, center.y)
	var mat := material_override as ShaderMaterial
	mat.set_shader_parameter("paint_origin", Vector2(center.x - size * 0.5, center.y - size * 0.5))
	mat.set_shader_parameter("paint_size", size)
