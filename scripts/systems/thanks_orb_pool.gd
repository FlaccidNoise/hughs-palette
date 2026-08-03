extends Node

## Autoload. Pre-allocates and recycles Thanks orb instances so bursts of
## enemy restorations never allocate a PackedScene instance in a hot path
## (.claude/rules/engine-code.md). Implements: docs/thanks-system.md.
##
## POOL_SIZE covers the 25-enemy concurrent cap (combat-math.md) at the
## highest per-enemy drop count. Callers use spawn_orb(), never
## ORB_SCENE.instantiate() directly.

const ORB_SCENE: PackedScene = preload("res://scenes/pickups/thanks_orb.tscn")
const POOL_SIZE := 64

var _pool: Array[ThanksOrb] = []

## Every Thanks pickup in the run, whichever orb it came from. LevelSystem
## connects here — this is the single credit route (docs/thanks-system.md).
signal thanks_collected(amount: int)


func _ready() -> void:
	for i in POOL_SIZE:
		_pool.append(_make_orb())


## Activates a pooled orb at world_pos worth `value` Thanks. Falls back to a
## fresh instance if the pool is exhausted (graceful degradation,
## .claude/rules/engine-code.md).
func spawn_orb(world_pos: Vector3, value: int = 1) -> void:
	for orb in _pool:
		if not orb.visible:
			orb.reset(world_pos, value)
			return

	var new_orb := _make_orb()
	_pool.append(new_orb)
	new_orb.reset(world_pos, value)


## Sends every currently active orb to the player, ignoring pickup range.
## Wired to WaveManager.wave_completed (docs/thanks-system.md: "at wave end,
## all remaining orbs auto-vacuum to the player").
func vacuum_all() -> void:
	for orb in _pool:
		if orb.visible:
			orb.start_vacuum()


func _make_orb() -> ThanksOrb:
	var orb := ORB_SCENE.instantiate() as ThanksOrb
	add_child(orb)
	orb.collected.connect(_on_orb_collected)
	orb.visible = false
	orb.monitoring = false
	orb.set_physics_process(false)
	return orb


func _on_orb_collected(amount: int) -> void:
	thanks_collected.emit(amount)
