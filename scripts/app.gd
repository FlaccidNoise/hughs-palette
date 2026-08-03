extends Node

## Application flow controller: menu → spend → loadout → run → summary → loop.
## Owns every between-run screen and all profile writes at run boundaries.
## Screens are dumb (data in via populate, signals out) — this is the one
## place their signals meet SaveManager and MetaCatalog.
## Design refs: docs/save-and-settings.md §5, docs/color-economy.md.

const MAIN_MENU := preload("res://scenes/ui/main_menu.tscn")
const SPEND := preload("res://scenes/ui/spend_screen.tscn")
const LOADOUT := preload("res://scenes/ui/loadout_picker.tscn")
const SUMMARY := preload("res://scenes/ui/run_summary.tscn")
const SETTINGS := preload("res://scenes/ui/settings_panel.tscn")
const GAME := preload("res://scenes/main.tscn")

const MEGABLOB_BOSS_BONUS := 25
const MEGABLOB_FIRST_CLEAR_BONUS := 150

var _screen: Control = null
var _settings_overlay: Control = null
var _game: Node = null
var _loadout_ids: Array = []


func _ready() -> void:
	_show_menu()


func _swap_screen(scene: PackedScene) -> Control:
	if _settings_overlay:
		_settings_overlay.queue_free()
		_settings_overlay = null
	if _screen:
		_screen.queue_free()
	_screen = scene.instantiate()
	add_child(_screen)
	return _screen


# --- Menu -------------------------------------------------------------------


func _show_menu() -> void:
	var menu := _swap_screen(MAIN_MENU)
	menu.set_lifetime_restorations(int(SaveManager.get_statistic("lifetime_restorations", 0)))
	if SaveManager.has_run_snapshot():
		menu.set_resume_available(SaveManager.peek_run_snapshot_wave())
	menu.play_pressed.connect(_show_spend)
	menu.resume_pressed.connect(_resume_run)
	menu.settings_pressed.connect(_show_settings)
	menu.quit_pressed.connect(get_tree().quit)


func _show_settings() -> void:
	if _settings_overlay:
		return
	_settings_overlay = SETTINGS.instantiate()
	add_child(_settings_overlay)
	_settings_overlay.populate(_settings_values())
	_settings_overlay.setting_changed.connect(_on_setting_changed)
	_settings_overlay.back_requested.connect(
		func() -> void:
			SaveManager.save_settings()
			_settings_overlay.queue_free()
			_settings_overlay = null)


## Panel keys are "section/key" paths into SaveManager's settings schema.
func _settings_values() -> Dictionary:
	var values := {}
	for key in ["audio/master", "audio/music", "audio/sfx", "video/fullscreen"]:
		var parts: PackedStringArray = key.split("/")
		values[key] = SaveManager.get_setting(parts[0], parts[1])
	return values


func _on_setting_changed(key: String, value: Variant) -> void:
	var parts: PackedStringArray = key.split("/")
	SaveManager.set_setting(parts[0], parts[1], value)


# --- Spend + loadout --------------------------------------------------------


func _show_spend() -> void:
	var spend := _swap_screen(SPEND)
	spend.populate(SaveManager.get_color_balance(), _spell_entries(), _stat_rank_view())
	spend.purchase_requested.connect(_on_purchase)
	spend.back_requested.connect(_show_loadout)


func _on_purchase(item_id: StringName) -> void:
	var balance := SaveManager.get_color_balance()
	var id := String(item_id)
	if id.begins_with("stat_"):
		var rank_split := id.rsplit("_", true, 1)
		var track_id := StringName(rank_split[0].trim_prefix("stat_"))
		var cost := MetaCatalog.stat_rank_cost(track_id, SaveManager.get_stat_rank(track_id))
		if cost < 0 or cost > balance:
			return
		SaveManager.set_color_balance(balance - cost)
		SaveManager.set_stat_rank(track_id, SaveManager.get_stat_rank(track_id) + 1)
	else:
		var spell := MetaCatalog.spell_by_id(item_id)
		if spell.is_empty() or SaveManager.is_spell_unlocked(item_id):
			return
		var cost := MetaCatalog.tier_cost(int(spell["tier"]))
		if cost > balance or not _tier_below_owned(spell):
			return
		SaveManager.set_color_balance(balance - cost)
		SaveManager.unlock_spell(item_id)
	SaveManager.save_profile()
	_screen.populate(SaveManager.get_color_balance(), _spell_entries(), _stat_rank_view())


func _tier_below_owned(spell: Dictionary) -> bool:
	if int(spell["tier"]) <= 1:
		return true
	for other in MetaCatalog.spells_in_color(int(spell["color"])):
		if int(other["tier"]) == int(spell["tier"]) - 1:
			return SaveManager.is_spell_unlocked(other["id"])
	return false


func _spell_entries() -> Array[UISpellEntry]:
	var balance := SaveManager.get_color_balance()
	var entries: Array[UISpellEntry] = []
	for spell in MetaCatalog.SPELLS:
		var e := UISpellEntry.new()
		e.id = spell["id"]
		e.name_key = spell["name_key"]
		e.color_index = int(spell["color"])
		e.tier = int(spell["tier"])
		e.cost = MetaCatalog.tier_cost(e.tier)
		if SaveManager.is_spell_unlocked(e.id):
			e.state = UISpellEntry.State.OWNED
		elif not _tier_below_owned(spell):
			e.state = UISpellEntry.State.LOCKED
		elif e.cost <= balance:
			e.state = UISpellEntry.State.AFFORDABLE
		else:
			e.state = UISpellEntry.State.UNAFFORDABLE
		entries.append(e)
	return entries


func _stat_rank_view() -> Dictionary:
	var view := {}
	for track in MetaCatalog.STAT_TRACKS:
		view[track["id"]] = SaveManager.get_stat_rank(track["id"])
	return view


func _show_loadout() -> void:
	var picker := _swap_screen(LOADOUT)
	var last: Array = SaveManager.get_last_loadout()
	var preselected: Array[StringName] = []
	for id in last:
		var sid := StringName(id)
		if SaveManager.is_spell_unlocked(sid) and SkillRegistry.is_implemented(sid):
			preselected.append(sid)
	picker.populate(_pickable_entries(), preselected)
	picker.loadout_confirmed.connect(_on_loadout_confirmed)


## The picker additionally greys spells that are owned but not implemented yet
## by presenting them as LOCKED — a designed-not-built spell must not be
## equippable mid-M2.
func _pickable_entries() -> Array[UISpellEntry]:
	var entries := _spell_entries()
	for e in entries:
		if e.state == UISpellEntry.State.OWNED and not SkillRegistry.is_implemented(e.id):
			e.state = UISpellEntry.State.LOCKED
	return entries


func _on_loadout_confirmed(spells: Array[StringName]) -> void:
	SaveManager.set_last_loadout(spells)
	SaveManager.save_profile()
	_start_run(spells, {})


# --- The run ----------------------------------------------------------------


func _resume_run() -> void:
	var snapshot := SaveManager.consume_run_snapshot()
	if snapshot.is_empty():
		_show_menu()
		return
	_start_run(snapshot.get("loadout", []), snapshot)


func _start_run(loadout_ids: Array, snapshot: Dictionary) -> void:
	_loadout_ids = loadout_ids.duplicate()
	if _settings_overlay:
		_settings_overlay.queue_free()
		_settings_overlay = null
	if _screen:
		_screen.queue_free()
		_screen = null
	_game = GAME.instantiate()
	_game.run_config = {"loadout": _loadout_ids, "snapshot": snapshot}
	_game.run_ended.connect(_on_run_ended, CONNECT_ONE_SHOT)
	# Everything in the codebase spawns via get_tree().current_scene — point it
	# at the run so projectiles and enemies parent INSIDE the game subtree and
	# die with it. current_scene MUST be a direct child of root (the engine
	# rejects anything else), so the run lives beside App, not under it.
	get_tree().root.add_child(_game)
	get_tree().current_scene = _game


func _on_run_ended(result: Dictionary) -> void:
	get_tree().current_scene = self
	_game.queue_free()
	_game = null
	get_tree().paused = false

	# The run is over — a stale suspend must not survive it (§2.5).
	if SaveManager.has_run_snapshot():
		SaveManager.consume_run_snapshot()

	var outcome: String = result.get("outcome", "death")
	var restorations: int = result.get("restorations", 0)
	var waves_cleared: int = result.get("waves_cleared", 0)
	var boss_defeated: bool = result.get("boss_defeated", false)

	# Color earn (docs/color-economy.md formula, danger_mult lands with M3).
	var earn_restorations := int(floor(restorations * 0.25))
	var earn_waves := 5 * waves_cleared
	var earn_boss := MEGABLOB_BOSS_BONUS if boss_defeated else 0
	var first_clear := boss_defeated and not SaveManager.has_boss_first_clear("megablob")
	var earn_first := MEGABLOB_FIRST_CLEAR_BONUS if first_clear else 0
	var earn_total := earn_restorations + earn_waves + earn_boss + earn_first

	SaveManager.set_color_balance(SaveManager.get_color_balance() + earn_total)
	if first_clear:
		SaveManager.set_boss_first_clear("megablob")
	SaveManager.increment_statistic("lifetime_restorations", restorations)
	SaveManager.increment_statistic("runs", 1)
	if outcome == "victory":
		SaveManager.increment_statistic("wins", 1)
	var save_ok := SaveManager.save_profile()

	_show_summary(result, earn_total, [
		["SUMMARY_COLOR_ROW_RESTORATIONS", earn_restorations],
		["SUMMARY_COLOR_ROW_WAVES", earn_waves],
		["SUMMARY_COLOR_ROW_BOSS", earn_boss],
		["SUMMARY_COLOR_ROW_FIRST_CLEAR", earn_first],
	], save_ok)


func _show_summary(result: Dictionary, earn_total: int, earn_rows: Array, save_ok: bool) -> void:
	var data := RunSummaryData.new()
	match result.get("outcome", "death"):
		"victory":
			data.variant = RunSummaryData.Variant.VICTORY
			data.boss_name = tr("BOSS_MEGABLOB")
		"abandon":
			data.variant = RunSummaryData.Variant.ABANDON
		_:
			data.variant = RunSummaryData.Variant.DEATH
			data.killer_name = result.get("killer_name", "")

	data.wave_reached = result.get("wave_reached", 0)
	data.wave_total = result.get("wave_total", 9)

	data.stat_rows = [
		UISummaryRow.make("SUMMARY_ROW_RESTORATIONS", result.get("restorations", 0), "%d"),
		UISummaryRow.make("SUMMARY_ROW_THANKS", result.get("thanks", 0), "%d"),
		UISummaryRow.make("SUMMARY_ROW_WAVES", result.get("waves_cleared", 0), "%d"),
		UISummaryRow.make_text("SUMMARY_ROW_TIME", _format_time(result.get("elapsed", 0.0))),
	]
	data.stat_rows[0].emphasis = true

	var color_rows: Array[UISummaryRow] = []
	for row in earn_rows:
		if row[1] > 0:
			color_rows.append(UISummaryRow.make(row[0], row[1], "+%d"))
	data.color_rows = color_rows
	data.color_total = earn_total
	data.new_balance = SaveManager.get_color_balance()
	if not save_ok:
		data.save_error_key = "SUMMARY_SAVE_ERROR"

	var summary := _swap_screen(SUMMARY)
	summary.populate(data)
	summary.one_more_run.connect(func() -> void: _start_run(_loadout_ids, {}))
	summary.to_loadout.connect(_show_spend)
	summary.to_menu.connect(_show_menu)
	summary.play_reveal()


func _format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d" % [s / 60, s % 60]
