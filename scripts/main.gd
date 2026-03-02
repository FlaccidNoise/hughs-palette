extends Node3D

## Main scene controller. Wires up UI, contact damage, wave system, and game-over state.

@onready var player: CharacterBody3D = $Player
@onready var health_bar: ProgressBar = $UILayer/HealthBar
@onready var buff_indicator: Label = $UILayer/BuffIndicator
@onready var game_over_label: Label = $UILayer/GameOverLabel
@onready var damage_area: Area3D = $Player/DamageArea
@onready var level_builder: LevelBuilder = $LevelBuilder
@onready var enemy_spawner: Node3D = $EnemySpawner
@onready var wave_manager: Node = $WaveManager
@onready var wave_label: Label = $UILayer/WaveLabel
@onready var boss_health_bar: ProgressBar = $UILayer/BossHealthBar
@onready var boss_label: Label = $UILayer/BossLabel
@onready var pause_label: Label = $UILayer/PauseLabel

var _contact_enemies: Dictionary = {}  # enemy -> timer
var _contact_damage_interval: float = 0.5
var _current_boss: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	child_entered_tree.connect(_on_child_entered_tree)
	for child in get_children():
		child.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.health_changed.connect(_on_health_changed)
	player.player_died.connect(_on_player_died)
	damage_area.body_entered.connect(_on_damage_area_body_entered)
	damage_area.body_exited.connect(_on_damage_area_body_exited)

	# Wave manager signals
	wave_manager.wave_started.connect(_on_wave_started)
	wave_manager.boss_spawned.connect(_on_boss_spawned)
	wave_manager.boss_defeated.connect(_on_boss_defeated)
	wave_manager.all_waves_completed.connect(_on_all_waves_completed)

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

	# Configure and start wave system
	wave_manager.configure(enemy_spawner, player, bounds)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_tree().paused = not get_tree().paused
		pause_label.visible = get_tree().paused


func _process(delta: float) -> void:
	if get_tree().paused:
		return

	_process_contact_damage(delta)
	_update_buff_indicator()
	_update_boss_health_bar()
	_update_wave_label()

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
		_contact_enemies[body] = 0.0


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


# --- Wave system callbacks ---

func _on_wave_started(wave_num: int) -> void:
	wave_label.text = "Wave %d" % wave_num


func _update_wave_label() -> void:
	var state = wave_manager.get_state()
	if state == wave_manager.WaveState.SPAWNING:
		var secs := int(wave_manager.get_time_remaining())
		var minutes := secs / 60
		var seconds := secs % 60
		wave_label.text = "Wave %d  %d:%02d" % [wave_manager.get_current_wave(), minutes, seconds]


func _on_boss_spawned(boss: Node) -> void:
	_current_boss = boss
	wave_label.text = "BOSS!"
	boss_health_bar.visible = true
	boss_label.visible = true
	if "max_hp" in boss:
		boss_health_bar.max_value = boss.max_hp
		boss_health_bar.value = boss.hp


func _on_boss_defeated() -> void:
	_current_boss = null
	boss_health_bar.visible = false
	boss_label.visible = false


func _on_all_waves_completed() -> void:
	wave_label.text = "Victory!"


func _update_boss_health_bar() -> void:
	if _current_boss and is_instance_valid(_current_boss):
		boss_health_bar.value = _current_boss.hp


func _on_child_entered_tree(node: Node) -> void:
	node.set_deferred("process_mode", Node.PROCESS_MODE_PAUSABLE)
