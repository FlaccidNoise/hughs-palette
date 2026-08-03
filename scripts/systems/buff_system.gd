extends Node

## Samples the paint grid cell under the player every tick and applies buffs.
## Yellow = 1.5x speed, Orange = 1.5x attack speed, Green = heal 1hp/s.
## Magnitudes are canon in docs/combat-math.md "Ground paint magnitudes".

@export var sample_interval: float = 0.1

var _timer: float = 0.0
var _player: CharacterBody3D

const SRC_YELLOW := &"paint_yellow"
const SRC_ORANGE := &"paint_orange"

# Buff values
const YELLOW_SPEED_MULTIPLIER := 1.5
const ORANGE_ATTACK_SPEED := 1.5
const GREEN_HEAL_PER_SEC := 1.0


func _ready() -> void:
	await get_tree().process_frame
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_player = players[0] as CharacterBody3D


func _process(delta: float) -> void:
	if not _player or _player.is_dead:
		return

	_timer -= delta
	if _timer > 0.0:
		return
	_timer = sample_interval

	_update_buffs(delta + sample_interval)


func _update_buffs(effective_delta: float) -> void:
	var cell := PaintManager.get_cell_raw(_player.global_position)

	_player.remove_modifiers(SRC_YELLOW)
	_player.remove_modifiers(SRC_ORANGE)

	# Corrupted paint inverts who the effect targets (docs/combat-math.md).
	# Applying the inverted effects to the player is a later task; until then a
	# corrupted cell grants nothing rather than granting the clean buff.
	if cell & PaintManager.CELL_CORRUPTED:
		return

	match cell & PaintManager.CELL_COLOR_MASK:
		PaintManager.PaintColor.YELLOW:
			_player.add_modifier(&"speed", SRC_YELLOW, &"multiply", YELLOW_SPEED_MULTIPLIER)
		PaintManager.PaintColor.ORANGE:
			_player.add_modifier(&"attack_speed", SRC_ORANGE, &"multiply", ORANGE_ATTACK_SPEED)
		PaintManager.PaintColor.GREEN:
			_player.heal(GREEN_HEAL_PER_SEC * effective_delta)
	# Red, blue, and purple affect enemies, not player — handled in enemy scripts
