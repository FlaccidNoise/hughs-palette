extends Node3D

## One run of the game: wires waves, level-ups, card/pause overlays, contact
## damage, suspend snapshots, and reports the finished run to the app flow
## controller (scripts/app.gd) via run_ended.

signal run_ended(result: Dictionary)

const CARD_SELECT := preload("res://scenes/ui/card_select.tscn")
const PAUSE_MENU := preload("res://scenes/ui/pause_menu.tscn")

## Set by app.gd before add_child: {loadout: Array of spell ids, snapshot: Dictionary}.
var run_config: Dictionary = {}

@onready var player: CharacterBody3D = $Player
@onready var health_bar: ProgressBar = $UILayer/HealthBar
@onready var buff_indicator: Label = $UILayer/BuffIndicator
@onready var game_over_label: Label = $UILayer/GameOverLabel
@onready var damage_area: Area3D = $Player/DamageArea
@onready var arena: Arena = $Arena
@onready var enemy_spawner: Node3D = $EnemySpawner
@onready var wave_manager: Node = $WaveManager
@onready var wave_label: Label = $UILayer/WaveLabel
@onready var boss_health_bar: ProgressBar = $UILayer/BossHealthBar
@onready var boss_label: Label = $UILayer/BossLabel
@onready var pause_label: Label = $UILayer/PauseLabel

var _contact_enemies: Dictionary = {}  # enemy -> timer
var _contact_damage_interval: float = 0.5
var _current_boss: Node = null

var _level_system: Node
var _card_select: Control
var _pause_menu: Control
var _loadout_ids: Array = []
var _card_history: Array = []
var _thanks_total: int = 0
var _boss_defeated: bool = false
var _run_start_ms: int = 0
var _run_over: bool = false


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

	# Size paint coverage to the arena
	var bounds := arena.get_world_bounds()
	var ws := arena.get_world_size()
	var center := Vector2(bounds.position.x + bounds.size.x * 0.5, bounds.position.z + bounds.size.z * 0.5)
	# PaintGround re-fits itself from PaintManager.bounds_changed.
	PaintManager.set_world_bounds(center, ws)

	# Move player to spawn
	player.global_position = arena.get_player_spawn()

	_run_start_ms = Time.get_ticks_msec()
	var snapshot: Dictionary = run_config.get("snapshot", {})
	_loadout_ids = run_config.get("loadout", MetaCatalog.STARTER_SPELLS.duplicate())

	# Loadout
	var skill_manager: Node = player.get_node(^"SkillManager")
	skill_manager.set_loadout(SkillRegistry.build_loadout(_loadout_ids))

	# Permanent meta stat ranks (docs/color-economy.md tracks)
	_apply_meta_ranks()

	# Level-up system + card overlay
	_level_system = preload("res://scripts/systems/level_system.gd").new()
	add_child(_level_system)
	_level_system.configure(player, SkillRegistry.loadout_colors(_loadout_ids))
	_level_system.add_bonus_charges(
		SaveManager.get_stat_rank(&"fresh_start"), SaveManager.get_stat_rank(&"clean_slate"))
	_level_system.thanks_changed.connect(func(total: int, _into: int, _need: int) -> void: _thanks_total = total)
	_level_system.level_up_ready.connect(_on_level_up_ready)
	_level_system.card_applied.connect(_on_card_applied)

	_card_select = CARD_SELECT.instantiate()
	_card_select.visible = false
	$UILayer.add_child(_card_select)
	_card_select.card_chosen.connect(_on_card_chosen)
	_card_select.reroll_requested.connect(func() -> void: _level_system.reroll())
	_card_select.banish_requested.connect(func(card: Dictionary) -> void: _level_system.banish(card))

	_pause_menu = PAUSE_MENU.instantiate()
	_pause_menu.visible = false
	$UILayer.add_child(_pause_menu)
	_pause_menu.resume_pressed.connect(_set_paused.bind(false))
	_pause_menu.abandon_confirmed.connect(func() -> void: _end_run("abandon"))
	_pause_menu.quit_confirmed.connect(get_tree().quit)

	# Suspend restore (docs/save-and-settings.md §2.5): restart the stored wave.
	var start_wave := 0
	if not snapshot.is_empty():
		start_wave = int(snapshot.get("wave", 0))
		player.hp = float(snapshot.get("hp", player.max_hp))
		if snapshot.has("paint_grid"):
			PaintManager.grid_from_bytes(snapshot["paint_grid"])
		_card_history = snapshot.get("cards", [])
		_level_system.restore(
			int(snapshot.get("thanks", 0)), _card_history,
			int(snapshot.get("rerolls", 1)), int(snapshot.get("banishes", 1)))

	wave_manager.wave_completed.connect(_on_wave_completed_suspend)

	# First-run contextual prompt (dismiss-forever, docs/save-and-settings.md)
	if not SaveManager.has_seen_onboarding_prompt("intro"):
		_show_intro_prompt()
		SaveManager.mark_onboarding_prompt_seen("intro")
		SaveManager.save_profile()

	# Configure and start wave system
	wave_manager.configure(enemy_spawner, player, bounds, start_wave)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not _run_over and not _card_select.visible:
		_set_paused(not get_tree().paused)


func _set_paused(paused: bool) -> void:
	get_tree().paused = paused
	_pause_menu.visible = paused
	if paused:
		_pause_menu.set_run_status(
			wave_manager.get_current_wave(),
			(Time.get_ticks_msec() - _run_start_ms) / 1000.0,
			enemy_spawner.total_restored,
			_thanks_total)


func _process(delta: float) -> void:
	if get_tree().paused:
		return

	_process_contact_damage(delta)
	_update_buff_indicator()
	_update_boss_health_bar()
	_update_wave_label()

	if player.regen > 0.0 and not player.is_dead:
		player.heal(player.regen * delta)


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
	get_tree().create_timer(1.5).timeout.connect(func() -> void: _end_run("death"))


func _end_run(outcome: String) -> void:
	if _run_over:
		return
	_run_over = true
	get_tree().paused = false
	var waves_cleared: int = wave_manager.get_current_wave() - 1
	if outcome == "victory":
		waves_cleared = wave_manager.get_wave_count()
	run_ended.emit({
		"outcome": outcome,
		"restorations": enemy_spawner.total_restored,
		"thanks": _thanks_total,
		"waves_cleared": waves_cleared,
		"wave_reached": wave_manager.get_current_wave(),
		"wave_total": wave_manager.get_wave_count(),
		"boss_defeated": _boss_defeated,
		"elapsed": (Time.get_ticks_msec() - _run_start_ms) / 1000.0,
		"killer_name": tr("BOSS_MEGABLOB") if _current_boss else "",
	})


# --- Level-up flow ----------------------------------------------------------


func _on_level_up_ready(choices: Array) -> void:
	_card_select.populate(choices, _level_system.charges()[0], _level_system.charges()[1], _level_system.get_level())
	_card_select.visible = true
	get_tree().paused = true


func _on_card_chosen(card: Dictionary) -> void:
	_level_system.apply_card(card)
	if not _level_system.is_choice_open():
		_card_select.visible = false
		get_tree().paused = false


func _on_card_applied(card: Dictionary) -> void:
	_card_history.append(card)


# --- Suspend + meta ---------------------------------------------------------


func _on_wave_completed_suspend(wave_num: int) -> void:
	if _run_over or wave_num >= wave_manager.get_wave_count():
		return
	SaveManager.save_run_snapshot({
		"loadout": _loadout_ids,
		"wave": wave_num,
		"hp": player.hp,
		"thanks": _thanks_total,
		"cards": _card_history,
		"rerolls": _level_system.charges()[0],
		"banishes": _level_system.charges()[1],
	})


func _apply_meta_ranks() -> void:
	var ranks := {
		&"vitality": [&"max_hp", 5.0],
		&"brush_power": [&"damage", 0.02],
		&"fleet_foot": [&"speed", 0.02],
		&"second_coat": [&"regen", 0.2],
		&"magnetism": [&"magnet_radius", 0.525],
		&"quick_dash": [&"dash_cooldown", -0.1],
	}
	for track: StringName in ranks:
		var owned := SaveManager.get_stat_rank(track)
		if owned > 0:
			var stat: StringName = ranks[track][0]
			player.add_modifier(stat, StringName("meta_" + String(track)), &"add", ranks[track][1] * owned)
	player.hp = player.max_hp


func _show_intro_prompt() -> void:
	var prompt := Label.new()
	prompt.text = tr("PROMPT_INTRO")
	prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.position.y -= 120.0
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	$UILayer.add_child(prompt)
	get_tree().create_timer(8.0).timeout.connect(prompt.queue_free)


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
	_boss_defeated = true
	boss_health_bar.visible = false
	boss_label.visible = false


func _on_all_waves_completed() -> void:
	wave_label.text = tr("WAVE_VICTORY")
	get_tree().create_timer(2.0).timeout.connect(func() -> void: _end_run("victory"))


func _update_boss_health_bar() -> void:
	if _current_boss and is_instance_valid(_current_boss):
		boss_health_bar.value = _current_boss.hp


func _on_child_entered_tree(node: Node) -> void:
	node.set_deferred("process_mode", Node.PROCESS_MODE_PAUSABLE)
