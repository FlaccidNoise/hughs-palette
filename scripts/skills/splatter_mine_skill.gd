class_name SplatterMineSkill
extends Skill

## Red T4 — Splatter Mine. Implements spell-system-design.md Red Tier 4.
##
## Places a mine at the target point. At most [max_mines] live at once —
## placing another fizzles the oldest (provisional rule, flag at the M2
## gate). The mine entity owns every trigger path (splatter_mine.gd).

@export var max_mines: int = 3

var _mine_scene: PackedScene = preload("res://scenes/spells/splatter_mine.tscn")
## Live mines this skill placed, oldest first.
var _mines: Array[Node3D] = []


func _init() -> void:
	skill_name = "Splatter Mine"
	color = &"red"
	cooldown = 9.0
	icon_color = Color(1.0, 0.278, 0.341)
	cast_sound = "spell_cast_red"
	# Click-location trap — Medium (controller-input.md §2.2 row R4).
	max_range = RANGE_MEDIUM
	target_filter = TargetFilter.NONE


func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	_play_cast_sound(owner_node.global_position)
	_prune()
	while _mines.size() >= max_mines:
		var oldest: Node3D = _mines.pop_front()
		if is_instance_valid(oldest):
			oldest.fizzle()
	var mine := _mine_scene.instantiate() as Node3D
	owner_node.get_tree().current_scene.add_child(mine)
	mine.global_position = Vector3(ctx.target_pos.x, 0.0, ctx.target_pos.z)
	if mine.has_method("setup"):
		mine.setup(damage_scale(owner_node))
	_mines.append(mine)


## Detonated and fizzled mines free themselves — forget them.
func _prune() -> void:
	var alive: Array[Node3D] = []
	for mine in _mines:
		if is_instance_valid(mine) and not mine.is_queued_for_deletion():
			alive.append(mine)
	_mines = alive
