class_name ImpactVFX
extends RefCounted

## One-shot particle bursts for hit and restoration feedback. Shared mesh and
## material — a burst allocates one CPUParticles3D node, nothing else
## (.claude/rules/engine-code.md). Placeholder-tier juice: per-tier escalation
## lands with the M2 spell batches (spell-system-design.md Game Feel table).

static var _mesh: QuadMesh
static var _material: StandardMaterial3D


static func _shared_mesh() -> QuadMesh:
	if not _mesh:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_material.vertex_color_use_as_albedo = true
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(0.14, 0.14)
		_mesh.material = _material
	return _mesh


## Spawns a colored burst at `pos`. `size` scales speed and particle size.
static func burst(parent: Node, pos: Vector3, color: Color, amount: int = 12, size: float = 1.0) -> void:
	if not parent or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = 3.0 * size
	p.initial_velocity_max = 6.5 * size
	p.gravity = Vector3(0.0, -14.0, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4 * size
	p.color = color
	p.mesh = _shared_mesh()
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(0.7).timeout.connect(p.queue_free)
