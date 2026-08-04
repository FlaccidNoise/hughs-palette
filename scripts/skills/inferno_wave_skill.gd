class_name InfernoWaveSkill
extends Skill

## Red T6 — Inferno Wave. Implements spell-system-design.md Red Tier 6.
##
## Self-cast nova: the ring entity (inferno_wave.gd) does the work; the cast
## supplies the T6 moment — brief freeze + near-max shake per the escalation
## table (chromatic aberration lands with the M4 post pass).

var _wave_scene: PackedScene = preload("res://scenes/spells/inferno_wave.tscn")


func _init() -> void:
	skill_name = "Inferno Wave"
	color = &"red"
	cooldown = 45.0
	icon_color = Color(1.0, 0.278, 0.341)
	cast_sound = "spell_cast_red"
	# Self-cast nova — Self, reticle ignored (controller-input.md §2.2 row R6).
	max_range = RANGE_SELF
	target_filter = TargetFilter.NONE


func activate(owner_node: CharacterBody3D, _ctx: CastContext) -> void:
	_play_cast_sound(owner_node.global_position)
	var wave := _wave_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(wave)
	wave.global_position = Vector3(
		owner_node.global_position.x, 0.0, owner_node.global_position.z
	)
	if wave.has_method("setup"):
		wave.setup(damage_scale(owner_node))
	ImpactFeel.hit_stop(owner_node)
	ImpactFeel.shake(0.9)
