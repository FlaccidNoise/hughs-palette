class_name ThanksOrb
extends Area3D

## Collectible Thanks orb. Drifts toward the player when within pickup range.
## Pooled by ThanksOrbPool (docs/thanks-system.md, .claude/rules/engine-code.md
## forbids per-spawn allocation in hot paths) — spawn via
## ThanksOrbPool.spawn_orb(), never instantiate directly.

## Fallback reach, used only until the player node is resolved. The live value
## is the player's magnet_radius stat (docs/player-stats.md), which Magnetism
## cards raise.
const PICKUP_RANGE := 3.0
const DRIFT_SPEED := 8.0
const FLOAT_HEIGHT := 0.5
const BOB_SPEED := 2.0
const BOB_AMPLITUDE := 0.15
## Where the pickup tween stops. Small enough to read as gone, large enough to
## keep the orb's transform invertible.
const VANISH_SCALE := 0.01

## How much Thanks this orb credits when picked up. Visual tiers (bronze /
## silver / gold) will vary it later — docs/thanks-system.md "Visual tiers".
var value: int = 1

var _player: Node3D
var _collected := false
var _vacuuming := false
var _base_y: float

## The one place a pickup is reported. ThanksOrbPool forwards this so the
## level system has a single route for Thanks credit.
signal collected(amount: int)


func _ready() -> void:
	body_entered.connect(_on_body_entered)


## Activates this pooled orb at world_pos, ready to be collected again.
func reset(world_pos: Vector3, orb_value: int = 1) -> void:
	_collected = false
	_vacuuming = false
	value = orb_value
	scale = Vector3.ONE
	global_position = world_pos
	_base_y = world_pos.y + FLOAT_HEIGHT
	global_position.y = _base_y
	monitoring = true
	visible = true
	set_physics_process(true)

	if not _player or not is_instance_valid(_player):
		var players := get_tree().get_nodes_in_group("player")
		if players.size() > 0:
			_player = players[0]


## Skips the pickup-range gate — used for wave-end auto-vacuum, where every
## live orb flies to the player regardless of distance.
func start_vacuum() -> void:
	_vacuuming = true


func _physics_process(delta: float) -> void:
	if _collected or not _player or not is_instance_valid(_player):
		return

	# Bob up and down
	global_position.y = _base_y + sin(Time.get_ticks_msec() * 0.001 * BOB_SPEED) * BOB_AMPLITUDE

	# Drift toward player when close, or unconditionally while vacuuming
	var dist := global_position.distance_to(_player.global_position)
	if _vacuuming or dist < _pickup_range():
		var dir := (_player.global_position - global_position).normalized()
		global_position += dir * DRIFT_SPEED * delta


func _pickup_range() -> float:
	if _player.has_method("get_stat"):
		return _player.get_stat(&"magnet_radius")
	return PICKUP_RANGE


func _on_body_entered(body: Node3D) -> void:
	if _collected:
		return
	if not body.is_in_group("player"):
		return
	_collected = true
	# Credited on contact, not when the shrink tween finishes — the player owns
	# the Thanks the moment they touch the orb.
	collected.emit(value)
	# Pickup tween: scale down, then return to the pool. It stops just short of
	# zero — a zero-scaled Area3D has a degenerate transform and the physics
	# server logs "det == 0" for every single pickup.
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * VANISH_SCALE, 0.15).set_ease(Tween.EASE_IN)
	tw.tween_callback(_release)


func _release() -> void:
	monitoring = false
	visible = false
	set_physics_process(false)
