class_name EruptionSkill
extends Skill

## Red T5 — Eruption. Implements spell-system-design.md Red Tier 5 and the
## T5 grid op (clear_color_in_radius).
##
## Detonates the red paint at the target point: every red cell inside
## [consume_radius] is consumed, and the blast's damage and radius scale
## with how much was eaten (combat-math.md T5: payoff scales with setup).
## On bare ground it is just a medium explosion. The cast point was already
## re-snapped to the densest red blob by TargetingSystem (PAINT filter).
##
## Payoff numbers are provisional agent canon — flag at the M2 gate:
## [payoff_full_cells] consumed cells (~40% of the consume disc) doubles
## damage and grows the blast from [blast_radius_bare] to [blast_radius_full].

@export var base_damage: float = 55.0
@export var consume_radius: float = 6.0
@export var blast_radius_bare: float = 3.0
@export var blast_radius_full: float = 6.0
@export var payoff_full_cells: int = 1200
@export var payoff_max_scale: float = 2.0


func _init() -> void:
	skill_name = "Eruption"
	color = &"red"
	cooldown = 12.0
	icon_color = Color(1.0, 0.278, 0.341)
	cast_sound = "spell_cast_red"
	# Click-location paint detonation — Medium, re-snaps to the densest red
	# blob within 3 units (controller-input.md §2.2 row R5).
	max_range = RANGE_MEDIUM
	target_filter = TargetFilter.PAINT
	snap_paint_color = PaintManager.PaintColor.RED


func activate(owner_node: CharacterBody3D, ctx: CastContext) -> void:
	_play_cast_sound(owner_node.global_position)
	var target := Vector3(ctx.target_pos.x, 0.0, ctx.target_pos.z)
	var consumed := 0
	if PaintManager:
		consumed = PaintManager.clear_color_in_radius(
			target, PaintManager.PaintColor.RED, consume_radius
		)
	var payoff := clampf(float(consumed) / float(payoff_full_cells), 0.0, 1.0)
	var radius := lerpf(blast_radius_bare, blast_radius_full, payoff)
	var damage := (
		base_damage * (1.0 + (payoff_max_scale - 1.0) * payoff)
		* damage_scale(owner_node)
	)

	for enemy: Node in owner_node.get_tree().get_nodes_in_group("enemies"):
		if not enemy is Node3D:
			continue
		if (enemy as Node3D).global_position.distance_to(target) <= radius:
			if enemy.has_method("take_damage"):
				enemy.take_damage(damage)

	SplatterMine.trigger_in_radius(owner_node.get_tree(), target, radius)
	ImpactVFX.burst(
		owner_node.get_tree().current_scene, target, icon_color,
		int(lerpf(18.0, 40.0, payoff)), 1.4 + payoff
	)
	# T5 escalation: massive, screen-shaking (spell-system-design.md). No
	# re-paint — Eruption trades coverage for burst.
	ImpactFeel.hit_shake(base_damage * (1.0 + payoff))
