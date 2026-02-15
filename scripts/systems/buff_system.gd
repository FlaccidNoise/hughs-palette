extends Node

## Samples ground paint color under the player every tick and applies buffs.
## Red = 2x damage, Yellow = 1.5x speed, Green = heal 1hp/s, Orange = 1.5x attack speed.

@export var sample_interval: float = 0.1

var _timer: float = 0.0
var _player: CharacterBody3D

# Buff thresholds
const MIN_PAINT_ALPHA := 0.2
const COLOR_DOMINANCE := 2.0  # How much a channel must exceed others
const COLOR_THRESHOLD := 0.3  # Minimum channel value to count

# Buff values
const BASE_DAMAGE_MULTIPLIER := 1.0
const RED_DAMAGE_MULTIPLIER := 2.0
const BASE_SPEED_MULTIPLIER := 1.0
const YELLOW_SPEED_MULTIPLIER := 1.5
const BASE_ATTACK_SPEED := 1.0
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

	if color.a < MIN_PAINT_ALPHA:
		_reset_buffs()
		return

	# Determine dominant color and apply buff
	var is_red := color.r > COLOR_THRESHOLD and color.r > color.g * COLOR_DOMINANCE and color.r > color.b * COLOR_DOMINANCE
	var is_green := color.g > COLOR_THRESHOLD and color.g > color.r * COLOR_DOMINANCE and color.g > color.b * COLOR_DOMINANCE
	var is_blue := color.b > COLOR_THRESHOLD and color.b > color.r * COLOR_DOMINANCE and color.b > color.g * COLOR_DOMINANCE

	# Yellow = high red + high green, low blue
	var is_yellow := color.r > COLOR_THRESHOLD and color.g > COLOR_THRESHOLD and color.b < COLOR_THRESHOLD
	# Purple = high red + high blue, low green
	var is_purple := color.r > COLOR_THRESHOLD and color.b > COLOR_THRESHOLD and color.g < COLOR_THRESHOLD
	# Orange = high red + moderate green, low blue (red > green)
	var is_orange := color.r > COLOR_THRESHOLD and color.g > 0.2 and color.g < color.r and color.b < 0.2

	# Reset all buffs first
	_reset_buffs()

	# Apply the dominant buff
	if is_yellow:
		_player.speed_multiplier = YELLOW_SPEED_MULTIPLIER
	elif is_orange:
		_player.attack_speed_multiplier = ORANGE_ATTACK_SPEED
	elif is_red:
		_player.damage_multiplier = RED_DAMAGE_MULTIPLIER
	elif is_green:
		_player.heal(GREEN_HEAL_PER_SEC * effective_delta)
	# Blue and purple affect enemies, not player — handled in blob_enemy.gd


func _reset_buffs() -> void:
	_player.damage_multiplier = BASE_DAMAGE_MULTIPLIER
	_player.speed_multiplier = BASE_SPEED_MULTIPLIER
	_player.attack_speed_multiplier = BASE_ATTACK_SPEED
