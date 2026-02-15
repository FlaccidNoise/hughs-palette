extends Node

## Samples ground paint color under the player every tick and applies buffs.
## Red paint = 2x damage multiplier.

@export var sample_interval: float = 0.1

var _timer: float = 0.0
var _player: CharacterBody3D

# Buff thresholds
const RED_THRESHOLD := 0.3  # Minimum red channel dominance to count as "red"
const MIN_PAINT_ALPHA := 0.2  # Minimum alpha to count as painted

# Buff values
const RED_DAMAGE_MULTIPLIER := 2.0
const BASE_DAMAGE_MULTIPLIER := 1.0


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

	_update_buffs()


func _update_buffs() -> void:
	var color := PaintManager.get_color_at_world_pos(_player.global_position)

	if color.a < MIN_PAINT_ALPHA:
		# Not standing on paint
		_player.damage_multiplier = BASE_DAMAGE_MULTIPLIER
		return

	# Check for red dominance
	if color.r > RED_THRESHOLD and color.r > color.g * 2.0 and color.r > color.b * 2.0:
		_player.damage_multiplier = RED_DAMAGE_MULTIPLIER
	else:
		_player.damage_multiplier = BASE_DAMAGE_MULTIPLIER
