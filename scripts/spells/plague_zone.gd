class_name PlagueZone
extends Area3D

## Plague Creep zone — implements Purple T2 from spell-system-design.md.
##
## Starts at [start_radius] and expands to [end_radius] over [duration].
## Enemies inside take [dot_dps] damage per second (purple DoT).
## Ground is painted purple as the zone expands. After [duration] seconds
## the zone dissipates.

@export var start_radius: float = 2.0
@export var end_radius: float = 8.0
@export var duration: float = 5.0
@export var dot_dps: float = 3.0
@export var paint_color: Color = Color(0.65, 0.12, 0.92, 1.0)
@export var paint_interval: float = 0.5

var _age: float = 0.0
var _paint_timer: float = 0.0
var _current_radius: float = 0.0

# Physics shape — radius updated each frame as zone grows
var _collision_shape: CollisionShape3D
var _sphere_shape: SphereShape3D

# Visual: semi-transparent disc on ground
var _disc_mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4  # Enemy layer — so body_entered fires

	_build_collision()
	_build_visual()

	body_entered.connect(_on_body_entered)

	_current_radius = start_radius
	_apply_radius(_current_radius)


func _build_collision() -> void:
	_collision_shape = CollisionShape3D.new()
	_sphere_shape = SphereShape3D.new()
	_sphere_shape.radius = start_radius
	_collision_shape.shape = _sphere_shape
	add_child(_collision_shape)


func _build_visual() -> void:
	_disc_mesh = MeshInstance3D.new()
	add_child(_disc_mesh)

	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.0
	cylinder.bottom_radius = 1.0  # Normalized; scaled via node scale
	cylinder.height = 0.04
	_disc_mesh.mesh = cylinder

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.65, 0.05, 0.9, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.7, 0.1, 1.0)
	mat.emission_energy_multiplier = 0.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_disc_mesh.material_override = mat

	_disc_mesh.scale = Vector3(start_radius, 1.0, start_radius)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return

	# Expand radius linearly over duration
	var t: float = _age / duration
	_current_radius = lerpf(start_radius, end_radius, t)
	_apply_radius(_current_radius)

	# Damage overlapping enemies every frame (Area3D monitors them)
	for body: Node3D in get_overlapping_bodies():
		if body.is_in_group("enemies") and body.has_method("take_tick_damage"):
			body.take_tick_damage(dot_dps * delta)

	# Paint the ground as the zone grows
	_paint_timer -= delta
	if _paint_timer <= 0.0:
		_paint_timer = paint_interval
		if PaintManager:
			PaintManager.stamp(global_position, paint_color, _current_radius)


func _apply_radius(r: float) -> void:
	_sphere_shape.radius = r
	_disc_mesh.scale = Vector3(r, 1.0, r)


func _on_body_entered(body: Node3D) -> void:
	# Handled in _physics_process polling loop; this is a backup signal.
	pass
