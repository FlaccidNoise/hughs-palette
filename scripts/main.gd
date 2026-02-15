extends Node3D

## Main scene controller. Wires up UI, contact damage, and game-over state.

@onready var player: CharacterBody3D = $Player
@onready var health_bar: ProgressBar = $UILayer/HealthBar
@onready var buff_indicator: Label = $UILayer/BuffIndicator
@onready var game_over_label: Label = $UILayer/GameOverLabel
@onready var damage_area: Area3D = $Player/DamageArea
@onready var level_builder: LevelBuilder = $LevelBuilder
@onready var enemy_spawner: Node3D = $EnemySpawner

var _contact_enemies: Dictionary = {}  # enemy -> timer
var _contact_damage_interval: float = 0.5


func _ready() -> void:
	player.health_changed.connect(_on_health_changed)
	player.player_died.connect(_on_player_died)
	damage_area.body_entered.connect(_on_damage_area_body_entered)
	damage_area.body_exited.connect(_on_damage_area_body_exited)

	# Load level
	level_builder.build_from_file("res://data/levels/level_01_sunken_gallery.json")

	# Resize paint decal to computed world bounds
	var bounds := level_builder.get_world_bounds()
	var ws := level_builder.get_world_size()
	var center := Vector2(bounds.position.x + bounds.size.x * 0.5, bounds.position.z + bounds.size.z * 0.5)
	PaintManager.set_world_bounds(center, ws)
	$PaintDecal.size = Vector3(ws, 5, ws)
	$PaintDecal.global_position = Vector3(center.x, 2.5, center.y)

	# Move player to spawn
	player.global_position = level_builder.get_player_spawn()
	enemy_spawner.configure(8.0, 12.0, 15, bounds)


func _process(delta: float) -> void:
	_process_contact_damage(delta)
	_update_buff_indicator()

	if player.is_dead and Input.is_physical_key_pressed(KEY_R):
		get_tree().reload_current_scene()


func _process_contact_damage(delta: float) -> void:
	if player.is_dead:
		return

	var to_remove := []
	for enemy in _contact_enemies:
		if not is_instance_valid(enemy):
			to_remove.append(enemy)
			continue
		_contact_enemies[enemy] -= delta
		if _contact_enemies[enemy] <= 0.0:
			var dmg := 10.0
			if "contact_damage" in enemy:
				dmg = enemy.contact_damage
			player.take_damage(dmg)
			_contact_enemies[enemy] = _contact_damage_interval

	for enemy in to_remove:
		_contact_enemies.erase(enemy)


func _on_damage_area_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemies"):
		_contact_enemies[body] = 0.0  # Damage immediately on contact


func _on_damage_area_body_exited(body: Node3D) -> void:
	_contact_enemies.erase(body)


func _on_health_changed(current_hp: float, max_hp: float) -> void:
	health_bar.max_value = max_hp
	health_bar.value = current_hp


func _on_player_died() -> void:
	game_over_label.visible = true


func _update_buff_indicator() -> void:
	if player.has_modifier_from(&"paint_yellow"):
		buff_indicator.text = "SPEED x%.1f" % player.get_stat(&"speed")
		buff_indicator.add_theme_color_override("font_color", Color(0.95, 0.85, 0.1))
	elif player.has_modifier_from(&"paint_orange"):
		buff_indicator.text = "ATTACK SPEED x%.1f" % player.get_stat(&"attack_speed")
		buff_indicator.add_theme_color_override("font_color", Color(0.95, 0.5, 0.05))
	else:
		buff_indicator.text = ""
