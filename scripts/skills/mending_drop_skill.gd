class_name MendingDropSkill
extends Skill

## Green T1 — Mending Drop. Implements spell-system-design.md Green Tier 1.
##
## Self-cast: instant self-heal + a green splash at the player's feet.
## Heal magnitude is provisional canon (set 2026-08-02): healing spells
## deviate from the damage tier ladder. Tuned in the M2 green batch.

const GREEN_COLOR := Color(0.1, 0.85, 0.2, 1.0)
const PAINT_RADIUS := 6.0
const HEAL_AMOUNT := 10.0


func _init() -> void:
	skill_name = "Mending Drop"
	color = &"green"
	cooldown = 4.0
	icon_color = Color(0.2, 0.8, 0.3)
	cast_sound = "spell_cast_green"
	# Self-cast — Self (controller-input.md §2.2).
	max_range = RANGE_SELF
	target_filter = TargetFilter.NONE


func activate(owner_node: CharacterBody3D, _ctx: CastContext) -> void:
	_play_cast_sound(owner_node.global_position)
	if owner_node.has_method("heal"):
		owner_node.heal(HEAL_AMOUNT)
	if PaintManager:
		PaintManager.splatter(
			owner_node.global_position,
			GREEN_COLOR,
			PAINT_RADIUS,
			PaintManager.PaintColor.GREEN
		)
