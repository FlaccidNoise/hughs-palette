class_name BaseEnemy
extends CharacterBody3D

@export var max_hp: float = 20.0
@export var contact_damage: float = 10.0

var hp: float
var _target: CharacterBody3D
var _dying: bool = false
var _death_tween: Tween
var _flash_tween: Tween
var _flash_original_color: Color
var _paint_speed_multiplier: float = 1.0
var _paint_dot_timer: float = 0.0
var _direct_slow_timer: float = 0.0
var _direct_dot_timer: float = 0.0

# Paint debuff constants
const BLUE_SLOW_MULTIPLIER := 0.5
## Slows never take an enemy below this fraction of its speed, whatever the
## sources (docs/combat-math.md stacking rules). Clamped once, where the
## multiplier is finalised, so every subclass that reads
## _paint_speed_multiplier gets the floor for free.
const SLOW_FLOOR := 0.35
const PURPLE_DOT_DPS := 3.0
const RED_DOT_DPS := 5.0
const PAINT_SAMPLE_INTERVAL := 0.2

# Direct projectile debuffs
const DIRECT_SLOW_DURATION := 3.0
const DIRECT_DOT_DURATION := 5.0
const DIRECT_DOT_DPS := 3.0

signal enemy_restored(enemy: CharacterBody3D)


func _ready() -> void:
	hp = max_hp
	add_to_group("enemies")
	_find_player()
	_on_ready()


## Override in subclasses for additional init.
func _on_ready() -> void:
	pass


func _find_player() -> void:
	await get_tree().process_frame
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_target = players[0] as CharacterBody3D


func apply_slow() -> void:
	_direct_slow_timer = DIRECT_SLOW_DURATION


func apply_dot() -> void:
	_direct_dot_timer = DIRECT_DOT_DURATION


func _check_paint_debuffs(delta: float) -> void:
	_sample_debuff_sources(delta)
	# The one place a slow is finalised, so the floor binds no matter which
	# source set it.
	_paint_speed_multiplier = maxf(_paint_speed_multiplier, SLOW_FLOOR)


func _sample_debuff_sources(delta: float) -> void:
	_paint_speed_multiplier = 1.0

	# Direct projectile slow
	if _direct_slow_timer > 0.0:
		_direct_slow_timer -= delta
		_paint_speed_multiplier = BLUE_SLOW_MULTIPLIER

	# Direct projectile DoT
	if _direct_dot_timer > 0.0:
		_direct_dot_timer -= delta
		take_damage(DIRECT_DOT_DPS * delta)

	if not PaintManager:
		return

	var cell := PaintManager.get_cell_raw(global_position)
	# Corruption inverts who the paint targets, so corrupted cells hit the
	# player instead of the enemy standing in them (docs/combat-math.md).
	if cell & PaintManager.CELL_CORRUPTED:
		return

	match cell & PaintManager.CELL_COLOR_MASK:
		PaintManager.PaintColor.BLUE:
			_paint_speed_multiplier = BLUE_SLOW_MULTIPLIER
		PaintManager.PaintColor.PURPLE:
			_paint_dot_timer -= delta
			if _paint_dot_timer <= 0.0:
				take_damage(PURPLE_DOT_DPS * PAINT_SAMPLE_INTERVAL)
				_paint_dot_timer = PAINT_SAMPLE_INTERVAL
		PaintManager.PaintColor.RED:
			take_damage(RED_DOT_DPS * delta)


func take_damage(amount: float) -> void:
	if _dying:
		return
	hp -= amount
	_flash_hit()
	if AudioManager:
		AudioManager.play_sfx("enemy_hit", global_position)
	if hp <= 0.0:
		_die()


func _flash_hit() -> void:
	var mesh := _find_mesh()
	if not mesh:
		return
	# Duplicate material into material_override so we never mutate a shared resource
	if not mesh.material_override:
		var base_mat := mesh.get_active_material(0) as StandardMaterial3D
		if not base_mat:
			return
		_flash_original_color = base_mat.albedo_color
		mesh.material_override = base_mat.duplicate()
	var mat := mesh.material_override as StandardMaterial3D
	if not mat:
		return
	# Kill any in-progress flash tween (handles rapid hits)
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	mat.albedo_color = Color.WHITE
	_flash_tween = create_tween()
	_flash_tween.tween_property(mat, "albedo_color", _flash_original_color, 0.15)


func _die() -> void:
	_dying = true
	remove_from_group("enemies")
	enemy_restored.emit(self)
	if AudioManager:
		AudioManager.play_sfx("enemy_restored", global_position)
	_death_tween = create_tween()
	_death_tween.tween_property(self, "scale", Vector3.ZERO, 0.3).set_ease(Tween.EASE_IN)
	_death_tween.tween_callback(queue_free)


func _find_mesh() -> MeshInstance3D:
	for child in get_children():
		if child is MeshInstance3D:
			return child
	return null
