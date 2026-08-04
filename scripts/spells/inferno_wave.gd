class_name InfernoWave
extends Node3D

## Inferno Wave nova — implements Red T6 from spell-system-design.md.
##
## An expanding ring of red fire. Every enemy is hit once as the front
## crosses them, the swept ground floods red band by band, and mines caught
## inside the ring detonate. The ring frees itself at [max_radius].
##
## Usage (InfernoWaveSkill spawns it at the player's feet):
##   var wave := scene.instantiate()
##   parent.add_child(wave)
##   wave.setup(skill.damage_scale(player))

## Tier ladder T6 (docs/combat-math.md); radius fills the ortho size-20 view.
@export var max_radius: float = 12.0
@export var expand_speed: float = 16.0
@export var base_damage: float = 120.0
@export var paint_color := Color(1.0, 0.278, 0.341)
## Radial spacing between painted bands, and the stamp radius that fills
## them — stamps overlap in both directions so the flood has no gaps.
@export var paint_band: float = 1.2
@export var paint_stamp_radius: float = 1.5

var _damage_multiplier := 1.0
var _radius := 0.0
var _last_paint_radius := 0.0
var _hit_ids := {}
var _ring: MeshInstance3D


## Called by InfernoWaveSkill to pass the player's damage stat.
func setup(damage_multiplier: float) -> void:
	_damage_multiplier = damage_multiplier


func _ready() -> void:
	_build_ring()


## Placeholder ring visual — a flat unshaded torus scaled to the live front.
## The art pass (M4) replaces mesh and material together.
func _build_ring() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.35, 0.2, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.25, 0.1)
	mat.emission_energy_multiplier = 2.5
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3(0.0, 0.4, 0.0)
	_ring.scale = Vector3(0.05, 1.0, 0.05)
	add_child(_ring)


func _physics_process(delta: float) -> void:
	_radius += expand_speed * delta
	_ring.scale = Vector3(_radius, 1.0, _radius)

	# The front hits each enemy exactly once as it crosses them.
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not enemy is Node3D:
			continue
		var id := enemy.get_instance_id()
		if _hit_ids.has(id):
			continue
		if (enemy as Node3D).global_position.distance_to(global_position) <= _radius:
			_hit_ids[id] = true
			if enemy.has_method("take_damage"):
				enemy.take_damage(base_damage * _damage_multiplier)

	# Mines the ring has swept detonate ("hit by any of your other spells").
	SplatterMine.trigger_in_radius(get_tree(), global_position, _radius)

	while _radius - _last_paint_radius >= paint_band:
		_last_paint_radius += paint_band
		_paint_band_at(_last_paint_radius)

	if _radius >= max_radius:
		queue_free()


## One overlapping ring of stamps at the given radius.
func _paint_band_at(radius: float) -> void:
	if not PaintManager:
		return
	var count := clampi(ceili(TAU * radius / (paint_stamp_radius * 1.2)), 6, 48)
	var offset := randf() * TAU
	for i in count:
		var angle := offset + TAU * float(i) / float(count)
		PaintManager.stamp(
			global_position + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius),
			paint_color, paint_stamp_radius
		)
