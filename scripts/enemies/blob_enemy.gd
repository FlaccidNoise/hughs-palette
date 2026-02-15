extends CharacterBody3D

@export var move_speed: float = 3.5
@export var max_hp: float = 30.0
@export var contact_damage: float = 10.0
@export var damage_interval: float = 0.5

var hp: float
var _target: CharacterBody3D
var _damage_timer: float = 0.0
var _dying: bool = false
var _death_tween: Tween

signal enemy_died(enemy: CharacterBody3D)


func _ready() -> void:
	hp = max_hp
	add_to_group("enemies")
	_find_player()


func _find_player() -> void:
	# Deferred lookup since player may not be ready yet
	await get_tree().process_frame
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_target = players[0] as CharacterBody3D


func _physics_process(delta: float) -> void:
	if _dying or not _target or not is_instance_valid(_target):
		return

	# Chase player
	var direction := (_target.global_position - global_position).normalized()
	direction.y = 0.0
	velocity = direction * move_speed
	move_and_slide()


func take_damage(amount: float) -> void:
	if _dying:
		return
	hp -= amount
	# Flash white briefly
	_flash_hit()
	if hp <= 0.0:
		_die()


func _flash_hit() -> void:
	var mesh := _find_mesh()
	if not mesh:
		return
	var mat := mesh.get_active_material(0) as StandardMaterial3D
	if mat:
		var orig_color := mat.albedo_color
		mat.albedo_color = Color.WHITE
		await get_tree().create_timer(0.05).timeout
		if is_instance_valid(self) and mat:
			mat.albedo_color = orig_color


func _die() -> void:
	_dying = true
	remove_from_group("enemies")
	enemy_died.emit(self)

	# Scale-to-zero death animation
	_death_tween = create_tween()
	_death_tween.tween_property(self, "scale", Vector3.ZERO, 0.3).set_ease(Tween.EASE_IN)
	_death_tween.tween_callback(queue_free)


func _find_mesh() -> MeshInstance3D:
	for child in get_children():
		if child is MeshInstance3D:
			return child
	return null


# Called by player's damage area
func _on_player_contact(player: CharacterBody3D, delta: float) -> void:
	_damage_timer -= delta
	if _damage_timer <= 0.0:
		player.take_damage(contact_damage)
		_damage_timer = damage_interval
