class_name CastContext
extends RefCounted

## Resolved target for one spell cast. Implements docs/controller-input.md §4.2.
##
## SkillManager owns exactly ONE instance and refills it before every cast, so
## the cast path allocates nothing (.claude/rules/engine-code.md). Skills MUST
## NOT retain this reference past activate() — the next cast overwrites it.
##
## Usage:
##   var ctx := CastContext.new()          # once, at _ready()
##   ctx.fill(point, dir, enemy, CastContext.Device.GAMEPAD)
##   skill.activate(player, ctx)

## Which device produced this cast. Lives here rather than on
## InputDeviceManager because an autoload cannot also declare a class_name,
## and skills need a static type to compare against.
enum Device { KEYBOARD_MOUSE, GAMEPAD }

## Ground point the spell should resolve against, already clamped to the
## skill's max_range and to arena bounds (§Formulas, cast-time clamp).
var target_pos := Vector3.ZERO

## Normalized XZ direction from the caster toward target_pos. Never
## Vector3.ZERO — TargetingSystem falls back to the last aim, then the last
## movement direction (§Edge Cases).
var aim_dir := Vector3.FORWARD

## Enemy the cast resolved onto, or null. Tethers and marks use this instead
## of running their own search.
var snapped_enemy: Node3D = null

## Device that fired this cast, for feedback only. Targeting is device-agnostic
## by §4.5 — no skill may branch on this to change what it can reach.
var device: int = Device.KEYBOARD_MOUSE


## Overwrite every field. Called once per cast by SkillManager.
func fill(
	p_target_pos: Vector3,
	p_aim_dir: Vector3,
	p_snapped_enemy: Node3D,
	p_device: int
) -> void:
	target_pos = p_target_pos
	aim_dir = p_aim_dir
	snapped_enemy = p_snapped_enemy
	device = p_device
