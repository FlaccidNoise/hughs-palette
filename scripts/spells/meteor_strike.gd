class_name MeteorStrike
extends Node3D

## Crimson Meteor delayed AoE entity — implements Red T3 from spell-system-design.md.
##
## Spawned at a target location. Shows a growing telegraph circle for [delay]
## seconds, then detonates with a large AoE explosion that damages all enemies
## in [explosion_radius] and leaves a big red paint splatter.

@export var delay: float = 0.5
@export var explosion_radius: float = 6.0
@export var base_damage: float = 45.0
@export var paint_color: Color = Color(0.9, 0.1, 0.1, 1.0)
@export var paint_radius: float = 6.0

var _damage_multiplier: float = 1.0
var _age: float = 0.0
var _detonated: bool = false

# Telegraph visual: a flat cylinder that scales up over the delay duration
var _telegraph_mesh: MeshInstance3D


## Called by CrimsonMeteorSkill to pass the player's damage stat.
func setup(damage_multiplier: float) -> void:
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	_build_telegraph()


func _build_telegraph() -> void:
	_telegraph_mesh = MeshInstance3D.new()
	add_child(_telegraph_mesh)

	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.0   # Flat disc shape
	cylinder.bottom_radius = explosion_radius
	cylinder.height = 0.05
	_telegraph_mesh.mesh = cylinder
	_telegraph_mesh.position = Vector3.ZERO

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.15, 0.05, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.2, 0.05)
	mat.emission_energy_multiplier = 1.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_telegraph_mesh.material_override = mat

	# Start scaled to zero; grows to full size over the delay
	_telegraph_mesh.scale = Vector3.ZERO


func _process(delta: float) -> void:
	if _detonated:
		return

	_age += delta

	# Scale telegraph from 0 to 1 over the delay window
	var t: float = clampf(_age / delay, 0.0, 1.0)
	_telegraph_mesh.scale = Vector3(t, 1.0, t)

	if _age >= delay:
		_detonate()


func _detonate() -> void:
	_detonated = true

	# Damage all enemies within explosion radius
	var enemies := get_tree().get_nodes_in_group("enemies")
	for enemy: Node in enemies:
		if not enemy is Node3D:
			continue
		var dist: float = (enemy as Node3D).global_position.distance_to(global_position)
		if dist <= explosion_radius:
			if enemy.has_method("take_damage"):
				enemy.take_damage(base_damage * _damage_multiplier)

	# Paint
	if PaintManager:
		PaintManager.splatter(global_position, paint_color, paint_radius)

	queue_free()
