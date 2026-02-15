extends Node3D

## Main scene controller. Wires up UI, contact damage, and game-over state.

@onready var player: CharacterBody3D = $Player
@onready var health_bar: ProgressBar = $UILayer/HealthBar
@onready var buff_indicator: Label = $UILayer/BuffIndicator
@onready var game_over_label: Label = $UILayer/GameOverLabel
@onready var damage_area: Area3D = $Player/DamageArea

var _contact_enemies: Dictionary = {}  # enemy -> timer
var _contact_damage_interval: float = 0.5


func _ready() -> void:
	player.health_changed.connect(_on_health_changed)
	player.player_died.connect(_on_player_died)
	damage_area.body_entered.connect(_on_damage_area_body_entered)
	damage_area.body_exited.connect(_on_damage_area_body_exited)


func _process(delta: float) -> void:
	_process_contact_damage(delta)
	_update_buff_indicator()

	if player.is_dead and Input.is_physical_key_pressed(KEY_R):
		get_tree().reload_current_scene()


func _physics_process(_delta: float) -> void:
	# Debug: spacebar stamps paint at player position
	if Input.is_action_just_pressed("debug_paint") and not player.is_dead:
		PaintManager.stamp(player.global_position, Color(0.9, 0.1, 0.1, 1.0), 2.0)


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
	if player.damage_multiplier > 1.0:
		buff_indicator.text = "DAMAGE x%.0f" % player.damage_multiplier
		buff_indicator.add_theme_color_override("font_color", Color(1, 0.3, 0.3))
	elif player.speed_multiplier > 1.0:
		buff_indicator.text = "SPEED x%.1f" % player.speed_multiplier
		buff_indicator.add_theme_color_override("font_color", Color(0.95, 0.85, 0.1))
	elif player.attack_speed_multiplier > 1.0:
		buff_indicator.text = "ATTACK SPEED x%.1f" % player.attack_speed_multiplier
		buff_indicator.add_theme_color_override("font_color", Color(0.95, 0.5, 0.05))
	else:
		buff_indicator.text = ""
