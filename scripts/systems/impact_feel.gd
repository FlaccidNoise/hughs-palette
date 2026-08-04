class_name ImpactFeel
extends RefCounted

## Impact-feel pathway: hit-stop and damage-scaled camera shake.
## Implements docs/spell-system-design.md "Game Feel Escalation" — shake
## strength is anchored to the combat-math.md tier damage ladder (T1 8 →
## T6 120), so what a hit *did* decides how hard it reads without every
## spell plumbing a tier id to its impact site.
##
## Usage:
##   ImpactFeel.hit_shake(damage)          # on any damaging impact
##   ImpactFeel.shake(0.45)                # explicit trauma (boss slam, death)
##   ImpactFeel.hit_stop(self)             # micro-freeze on a heavy moment
##
## The accessibility screen_shake setting is applied inside CameraRig, not
## here. Hit-stop is feel-only and self-disables headless, so the test
## suites' stepped timings stay deterministic.

## Damage below this shakes nothing — T1 spam (8) must stay quiet
## (Game Feel table: tier 1 camera shake "None").
const SHAKE_DAMAGE_FLOOR := 12.0
## Damage that earns near-full trauma (T6 ladder anchor).
const SHAKE_DAMAGE_CEILING := 120.0
const SHAKE_TRAUMA_MIN := 0.1
const SHAKE_TRAUMA_MAX := 0.9

const HIT_STOP_DURATION := 0.05
const HIT_STOP_TIME_SCALE := 0.05

## Monotonic id: an overlapping hit-stop takes ownership and the stale
## timer's restore becomes a no-op, so time_scale can never stick low.
static var _hitstop_id := 0
## Captured when a stop begins (not on overlaps): the restore must give back
## whatever scale an external system owned (devtools fast-forward, a future
## slow-mo), never a hardcoded 1.0.
static var _restore_scale := 1.0
static var _stopped := false


## Camera shake for a damage number, per the Game Feel escalation table.
static func hit_shake(amount: float) -> void:
	if amount < SHAKE_DAMAGE_FLOOR:
		return
	shake(
		remap(
			minf(amount, SHAKE_DAMAGE_CEILING),
			SHAKE_DAMAGE_FLOOR, SHAKE_DAMAGE_CEILING,
			SHAKE_TRAUMA_MIN, SHAKE_TRAUMA_MAX
		)
	)


## Adds trauma (0-1) to the live camera rig, if there is one.
static func shake(trauma: float) -> void:
	if CameraRig.instance:
		CameraRig.instance.add_trauma(trauma)


## Freezes the game for `duration` real seconds by dropping Engine.time_scale.
## `node` only supplies the SceneTree for the restore timer.
static func hit_stop(
	node: Node,
	duration: float = HIT_STOP_DURATION,
	time_scale: float = HIT_STOP_TIME_SCALE
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_hit_stop_apply(node, duration, time_scale)


static func _hit_stop_apply(node: Node, duration: float, time_scale: float) -> void:
	if not node.is_inside_tree():
		return
	if not _stopped:
		_restore_scale = Engine.time_scale
		_stopped = true
	Engine.time_scale = time_scale
	_hitstop_id += 1
	var id := _hitstop_id
	# process_always + ignore_time_scale: the restore must run while the
	# game is frozen and must not be stretched by the freeze itself.
	node.get_tree().create_timer(duration, true, false, true).timeout.connect(
		func() -> void:
			if id == _hitstop_id:
				Engine.time_scale = _restore_scale
				_stopped = false
	)
