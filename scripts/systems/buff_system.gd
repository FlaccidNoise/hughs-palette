extends Node

## Samples ground paint color under the player every tick and applies buffs.
## Yellow = 1.5x speed, Orange = 1.5x attack speed, Green = heal 1hp/s.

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
	var color := PaintManager.get_color_at_world_pos(_player.global_position)
	var paint_color := PaintManager.identify_color(color)

	_player.remove_modifiers(SRC_YELLOW)
	_player.remove_modifiers(SRC_ORANGE)

	match paint_color:
		PaintManager.PaintColor.YELLOW:
			_player.add_modifier(&"speed", SRC_YELLOW, &"multiply", YELLOW_SPEED_MULTIPLIER)
		PaintManager.PaintColor.ORANGE:
			_player.add_modifier(&"attack_speed", SRC_ORANGE, &"multiply", ORANGE_ATTACK_SPEED)
		PaintManager.PaintColor.GREEN:
			_player.heal(GREEN_HEAL_PER_SEC * effective_delta)
	# Red, blue, and purple affect enemies, not player — handled in enemy scripts
