class_name VineTether
extends Node3D

## Vine Tether entity — implements Green T2 from spell-system-design.md.
##
## Attaches to a target enemy. While the tether holds:
##   - Deals [dot_dps] damage per second to the enemy.
##   - Heals the player for [heal_fraction] of damage dealt.
##   - Paints green at the enemy's position each tick.
## Tether breaks when the enemy dies, moves beyond [max_range], or
## [duration] seconds elapse.

@export var duration: float = 3.0
@export var dot_dps: float = 8.0
@export var heal_fraction: float = 0.5
@export var max_range: float = 15.0
@export var paint_color: Color = Color(0.18, 0.84, 0.45, 1.0)
@export var paint_tick_interval: float = 0.4
@export var paint_radius: float = 1.8

var _player: CharacterBody3D
var _target: Node3D
var _age: float = 0.0
var _paint_timer: float = 0.0

# Tether visual: a cylinder mesh scaled/oriented between player and enemy each frame
var _beam_mesh: MeshInstance3D


## Called by VineTetherSkill to bind the tether to a player and target.
func setup(player: CharacterBody3D, target: Node3D) -> void:
	_player = player
	_target = target


func _ready() -> void:
	_build_beam()


func _build_beam() -> void:
	_beam_mesh = MeshInstance3D.new()
	add_child(_beam_mesh)

	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.06
	cylinder.bottom_radius = 0.06
	cylinder.height = 1.0  # Will be rescaled each frame
	_beam_mesh.mesh = cylinder

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.9, 0.4, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.1, 1.0, 0.4)
	mat.emission_energy_multiplier = 1.5
	_beam_mesh.material_override = mat


func _process(delta: float) -> void:
	if not _is_valid():
		queue_free()
		return

	_age += delta
	if _age >= duration:
		queue_free()
		return

	var player_pos: Vector3 = _player.global_position + Vector3(0.0, 0.8, 0.0)
	var enemy_pos: Vector3 = _target.global_position + Vector3(0.0, 0.8, 0.0)

	# Break if enemy drifted out of max range
	if player_pos.distance_to(enemy_pos) > max_range:
		queue_free()
		return

	# Position tether entity at midpoint; orient and scale the beam
	global_position = (player_pos + enemy_pos) * 0.5
	var diff: Vector3 = enemy_pos - player_pos
	var length: float = diff.length()
	if length > 0.01:
		# Align cylinder (default up-axis = Y) toward the diff vector
		_beam_mesh.scale = Vector3(1.0, length * 0.5, 1.0)
		_beam_mesh.look_at(player_pos, Vector3.UP)
		# look_at points -Z at target; cylinder is along Y, so rotate 90° on X
		_beam_mesh.rotation_degrees.x += 90.0

	# Damage and heal tick
	var damage: float = dot_dps * delta
	if _target.has_method("take_tick_damage"):
		_target.take_tick_damage(damage)
	_player.heal(damage * heal_fraction)

	# Paint tick
	_paint_timer -= delta
	if _paint_timer <= 0.0:
		_paint_timer = paint_tick_interval
		if PaintManager:
			PaintManager.stamp(
				_target.global_position, paint_color, paint_radius, -1, Vector3.ZERO, _target
			)


func _is_valid() -> bool:
	if not is_instance_valid(_player) or not is_instance_valid(_target):
		return false
	if _player.is_dead:
		return false
	# Enemy removes itself from group when dying; use that as the death signal
	if not _target.is_in_group("enemies"):
		return false
	return true
