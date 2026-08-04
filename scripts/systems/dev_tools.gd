extends Node

## DevTools — debug-only command registry (docs/devtools.md).
##
## One entry point, run(), shared by every transport: headless suites call it
## in-process, the TCP bridge (gate 2) forwards the same calls from outside
## the process. Commands take a Dictionary of args and return
## {ok: true, data: {...}} or {ok: false, error: "...including the fix"}.
##
## Inert in release builds and normal playtests: active only when the build is
## debug AND HUGH_DEVTOOLS=1 (env) or --devtools (user arg after --) is set.
## Cheat commands write the real profile, so enable() snapshots every save
## file first and profile.restore puts them back.
##
## Dev-cheat commands reach into private state of WaveManager and SaveManager
## on purpose — the reach-ins live only here, never in gameplay code.

var enabled := false

## name -> {doc: String, fn: Callable}
var _commands := {}
## path -> PackedByteArray, or null when the file did not exist at enable().
var _save_backups := {}

const ENEMY_SCENES := {
	&"blob": "res://scenes/enemies/blob_enemy.tscn",
	&"ranged": "res://scenes/enemies/ranged_enemy.tscn",
	&"megablob": "res://scenes/enemies/megablob.tscn",
}

const BRIDGE_DEFAULT_PORT := 8642

var _server: TCPServer
## Each entry: {peer: StreamPeerTCP, buf: String}.
var _peers: Array[Dictionary] = []


func _ready() -> void:
	# The bridge must keep serving while the tree is paused (card select,
	# pause menu, time.pause) — a pausable DevTools would deadlock the agent
	# at the exact moments it needs to act.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_all()
	if OS.is_debug_build() and (
		OS.get_environment("HUGH_DEVTOOLS") == "1"
		or OS.get_cmdline_user_args().has("--devtools")
	):
		enable()
		start_bridge()


## Arms the registry. Called from _ready when the env gate passes; test suites
## call it directly so they never depend on launch environment.
func enable() -> void:
	if enabled:
		return
	enabled = true
	_backup_saves()
	print("[DevTools] enabled — %d commands, run(\"help\") lists them" % _commands.size())


## Opens the localhost JSON-lines bridge (tools/devctl.py is the client).
## Called from _ready on env-gated launches; the loopback suite calls it with
## a test port. Request {"id", "cmd", "args"} → one-line JSON response.
func start_bridge(port: int = BRIDGE_DEFAULT_PORT) -> Error:
	if _server:
		return OK
	_server = TCPServer.new()
	var err := _server.listen(port, "127.0.0.1")
	if err != OK:
		_server = null
		push_error("[DevTools] bridge cannot listen on %d (%s) — port in use? Set another via start_bridge" % [port, error_string(err)])
		return err
	print("[DevTools] bridge listening on 127.0.0.1:%d" % port)
	return OK


func _process(_delta: float) -> void:
	if _server == null:
		return
	while _server.is_connection_available():
		_peers.append({"peer": _server.take_connection(), "buf": ""})
	for i in range(_peers.size() - 1, -1, -1):
		var entry: Dictionary = _peers[i]
		var peer: StreamPeerTCP = entry["peer"]
		peer.poll()
		var status := peer.get_status()
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			_peers.remove_at(i)
			continue
		if status != StreamPeerTCP.STATUS_CONNECTED:
			continue
		var available := peer.get_available_bytes()
		if available > 0:
			entry["buf"] += peer.get_utf8_string(available)
			var nl: int = (entry["buf"] as String).find("\n")
			while nl >= 0:
				var line: String = (entry["buf"] as String).substr(0, nl).strip_edges()
				entry["buf"] = (entry["buf"] as String).substr(nl + 1)
				if not line.is_empty():
					peer.put_data((_handle_bridge_line(line) + "\n").to_utf8_buffer())
				nl = (entry["buf"] as String).find("\n")


func _handle_bridge_line(line: String) -> String:
	var parsed: Variant = JSON.parse_string(line)
	if parsed == null or not parsed is Dictionary:
		return JSON.stringify(
			{"id": null, "ok": false, "error": 'Malformed JSON — send {"id": 1, "cmd": "help"}'})
	var request: Dictionary = parsed
	var result := run(str(request.get("cmd", "")), request.get("args", {}))
	result["id"] = request.get("id", null)
	return JSON.stringify(result)


## Executes one command. The single entry point every transport shares.
func run(cmd: String, args: Dictionary = {}) -> Dictionary:
	if not enabled:
		return _err("DevTools is disabled — launch a debug build with HUGH_DEVTOOLS=1")
	if not _commands.has(cmd):
		return _err("Unknown command '%s' — run 'help' for the list" % cmd)
	return _commands[cmd]["fn"].call(args)


# ---------------------------------------------------------------------------
# Registry
# ---------------------------------------------------------------------------


func _register(name: String, doc: String, fn: Callable) -> void:
	_commands[name] = {"doc": doc, "fn": fn}


func _register_all() -> void:
	_register("help", "List every command with its doc line", _cmd_help)
	_register("enemy.spawn",
		"{type: blob|ranged|megablob, pos:[x,z]|rel:[dx,dz], count} spawn enemies", _cmd_enemy_spawn)
	_register("enemy.list", "List live enemies: id, type, pos, hp, lifecycle", _cmd_enemy_list)
	_register("enemy.kill",
		"{id} or {all: true} — full damage through the restoration lifecycle", _cmd_enemy_kill)
	_register("wave.set", "{wave: 1-based} jump the run to that wave", _cmd_wave_set)
	_register("boss.spawn", "Jump to the final wave's boss immediately", _cmd_boss_spawn)
	_register("run.start", "{loadout: [ids]} start a run from the menu (app flow)", _cmd_run_start)
	_register("run.end", "{outcome: victory|death|abandon} end the active run", _cmd_run_end)
	_register("player.hp", "{value} set player HP (clamped to max)", _cmd_player_hp)
	_register("player.god", "{on: bool} toggle player invulnerability", _cmd_player_god)
	_register("player.teleport", "{pos:[x,z]|rel:[dx,dz]} move the player", _cmd_player_teleport)
	_register("grant.thanks", "{amount} credit Thanks to the level system", _cmd_grant_thanks)
	_register("grant.levels", "{count} grant whole level-ups", _cmd_grant_levels)
	_register("grant.color", "{amount} add meta Color to the profile", _cmd_grant_color)
	_register("loadout.equip",
		"{ids: [4 spell ids]} equip live (in-run) and persist as last loadout", _cmd_loadout_equip)
	_register("cast.at",
		"{slot: 1-4, pos:[x,z]|rel:[dx,dz]} cast that slot at a world point through the real CastContext path", _cmd_cast_at)
	_register("paint.splat",
		"{pos, color: red|green|blue|yellow|purple|orange, radius, splatter: bool} paint", _cmd_paint_splat)
	_register("paint.erase", "{pos, radius} erase paint", _cmd_paint_erase)
	_register("paint.corrupt", "{pos, radius} corrupt existing paint", _cmd_paint_corrupt)
	_register("paint.query", "{pos} cell state: color, corrupted, spent", _cmd_paint_query)
	_register("paint.clear", "Wipe the whole paint grid", _cmd_paint_clear)
	_register("time.scale", "{value} set Engine.time_scale (0-20)", _cmd_time_scale)
	_register("time.pause", "{paused: bool} pause/unpause the tree", _cmd_time_pause)
	_register("state.player", "Player position, HP, flags", _cmd_state_player)
	_register("state.enemies", "Same as enemy.list", _cmd_enemy_list)
	_register("state.wave", "Wave number/state/timer, spawner counts", _cmd_state_wave)
	_register("state.paint", "Grid cell counts: painted, per color, corrupted", _cmd_state_paint)
	_register("state.app", "Current scene, pause, time scale, fps", _cmd_state_app)
	_register("state.feel", "Camera trauma + shake setting (feel systems no-op headless)", _cmd_state_feel)
	_register("profile.restore", "Restore every save file snapshotted at enable()", _cmd_profile_restore)
	_register("screenshot",
		"{path?} capture the game viewport to PNG, returns the absolute path", _cmd_screenshot)
	_register("input.action",
		"{name, mode: tap|press|release} inject an InputMap action through real routing", _cmd_input_action)
	_register("input.key",
		"{key: 'escape', mode: tap|press|release} inject a keyboard event", _cmd_input_key)
	_register("input.click",
		"{node: path | pos: [x,y]} left-click through the real UI pipeline", _cmd_input_click)
	_register("state.ui",
		"Visible screens, focused control, clickable buttons with centers", _cmd_state_ui)


# ---------------------------------------------------------------------------
# Result + lookup helpers
# ---------------------------------------------------------------------------


func _ok(data: Dictionary = {}) -> Dictionary:
	return {"ok": true, "data": data}


func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg}


func _vec(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


## Parses args.pos [x,z]/[x,y,z] or args.rel [dx,dz] (player-relative — actors
## drift off origin over long sessions, prefer rel in tests). Returns Vector3,
## or a String error message.
func _arg_pos(args: Dictionary, fallback: Variant = null) -> Variant:
	if args.has("rel"):
		var p := _player()
		if p == null:
			return "rel position needs a player in the scene — use pos instead"
		var r: Array = args["rel"]
		if r.size() != 2:
			return "rel must be [dx, dz]"
		return p.global_position + Vector3(r[0], 0.0, r[1])
	if args.has("pos"):
		var a: Array = args["pos"]
		if a.size() == 2:
			return Vector3(a[0], 0.0, a[1])
		if a.size() == 3:
			return Vector3(a[0], a[1], a[2])
		return "pos must be [x, z] or [x, y, z]"
	if fallback != null:
		return fallback
	return "missing pos [x, z] or rel [dx, dz]"


func _player() -> CharacterBody3D:
	var players := get_tree().get_nodes_in_group("player")
	return players[0] if players.size() > 0 else null


## The run scene, identified by its run_ended signal rather than by name.
func _game() -> Node:
	var cs := get_tree().current_scene
	return cs if cs and cs.has_signal("run_ended") else null


func _wave_manager() -> Node:
	var cs := get_tree().current_scene
	return cs.find_child("WaveManager", true, false) if cs else null


func _spawner() -> Node:
	var cs := get_tree().current_scene
	return cs.find_child("EnemySpawner", true, false) if cs else null


func _level_system() -> LevelSystem:
	var cs := get_tree().current_scene
	if cs == null:
		return null
	var stack: Array[Node] = [cs]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is LevelSystem:
			return n
		stack.append_array(n.get_children())
	return null


func _parse_paint_color(name: String) -> int:
	var keys: Array = PaintManager.PaintColor.keys()
	var idx := keys.find(name.to_upper())
	if idx <= 0:
		return -1
	return idx


# ---------------------------------------------------------------------------
# Commands — enemies + flow
# ---------------------------------------------------------------------------


func _cmd_help(_args: Dictionary) -> Dictionary:
	var listing := {}
	for name: String in _commands:
		listing[name] = _commands[name]["doc"]
	return _ok({"commands": listing})


func _cmd_enemy_spawn(args: Dictionary) -> Dictionary:
	var type := StringName(str(args.get("type", "blob")))
	if not ENEMY_SCENES.has(type):
		return _err("Unknown enemy type '%s' — one of %s" % [type, ENEMY_SCENES.keys()])
	var pos: Variant = _arg_pos(args, null)
	if pos is String:
		return _err(pos)
	var count := int(args.get("count", 1))
	var scene: PackedScene = load(ENEMY_SCENES[type])
	var spawner := _spawner()
	var ids := []
	for _i in count:
		var enemy: CharacterBody3D
		# The spawner path applies wave scaling and counts restorations for the
		# run summary; the direct path serves scenes without one (tests, boss).
		if spawner and type != &"megablob":
			enemy = spawner.spawn_at(scene, pos)
		else:
			enemy = scene.instantiate()
			get_tree().current_scene.add_child(enemy)
			enemy.global_position = pos
		ids.append(enemy.get_instance_id())
	return _ok({"spawned": ids, "pos": _vec(pos)})


func _cmd_enemy_list(_args: Dictionary) -> Dictionary:
	var out := []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		out.append({
			"id": enemy.get_instance_id(),
			"type": String(enemy.enemy_id) if "enemy_id" in enemy else enemy.name,
			"pos": _vec(enemy.global_position),
			"hp": enemy.hp,
			"max_hp": enemy.max_hp,
			"lifecycle": BaseEnemy.Lifecycle.keys()[enemy.lifecycle] if "lifecycle" in enemy else "",
		})
	return _ok({"enemies": out, "count": out.size()})


func _cmd_enemy_kill(args: Dictionary) -> Dictionary:
	var targets: Array = []
	if args.get("all", false):
		targets = get_tree().get_nodes_in_group("enemies")
	elif args.has("id"):
		var node := instance_from_id(int(args["id"]))
		if node == null or not (node is Node and node.is_in_group("enemies")):
			return _err("No live enemy with id %s — enemy.list shows current ids" % args["id"])
		targets = [node]
	else:
		return _err("enemy.kill needs {id: N} or {all: true}")
	var killed := 0
	for enemy in targets:
		if is_instance_valid(enemy) and enemy.has_method("take_damage"):
			enemy.take_damage(9.9e9)
			killed += 1
	return _ok({"killed": killed})


func _cmd_wave_set(args: Dictionary) -> Dictionary:
	var wm := _wave_manager()
	if wm == null:
		return _err("No WaveManager — wave commands need an active run")
	var wave := int(args.get("wave", 0))
	if wave < 1 or wave > wm.get_wave_count():
		return _err("wave must be 1-%d" % wm.get_wave_count())
	wm.start_wave(wave - 1)
	return _ok({"wave": wm.get_current_wave()})


func _cmd_boss_spawn(_args: Dictionary) -> Dictionary:
	var wm := _wave_manager()
	if wm == null:
		return _err("No WaveManager — boss.spawn needs an active run")
	# Dev cheat: point the wave index at the final (boss) wave definition and
	# trigger its spawn directly.
	wm._current_wave = wm._waves.size() - 1
	wm._spawn_boss()
	return _ok({"wave": wm.get_current_wave()})


func _cmd_run_start(args: Dictionary) -> Dictionary:
	var cs := get_tree().current_scene
	if cs == null or not cs.has_method("_start_run"):
		return _err("run.start needs the app flow (main menu) as current scene")
	var loadout: Array = args.get("loadout", MetaCatalog.STARTER_SPELLS.duplicate())
	cs._start_run(loadout, {})
	return _ok({"loadout": loadout})


func _cmd_run_end(args: Dictionary) -> Dictionary:
	var game := _game()
	if game == null:
		return _err("No active run to end")
	game._end_run(str(args.get("outcome", "abandon")))
	return _ok({"outcome": args.get("outcome", "abandon")})


# ---------------------------------------------------------------------------
# Commands — player + grants
# ---------------------------------------------------------------------------


func _cmd_player_hp(args: Dictionary) -> Dictionary:
	var p := _player()
	if p == null:
		return _err("No player in the scene")
	if not args.has("value"):
		return _err("player.hp needs {value: N}")
	p.hp = clampf(float(args["value"]), 0.0, p.max_hp)
	p.health_changed.emit(p.hp, p.max_hp)
	return _ok({"hp": p.hp, "max_hp": p.max_hp})


func _cmd_player_god(args: Dictionary) -> Dictionary:
	var p := _player()
	if p == null:
		return _err("No player in the scene")
	p.dev_invulnerable = bool(args.get("on", true))
	return _ok({"god": p.dev_invulnerable})


func _cmd_player_teleport(args: Dictionary) -> Dictionary:
	var p := _player()
	if p == null:
		return _err("No player in the scene")
	var pos: Variant = _arg_pos(args)
	if pos is String:
		return _err(pos)
	p.global_position = pos
	return _ok({"pos": _vec(p.global_position)})


func _cmd_grant_thanks(args: Dictionary) -> Dictionary:
	var ls := _level_system()
	if ls == null:
		return _err("No LevelSystem in the scene — grants need an active run")
	ls.add_thanks(int(args.get("amount", 1)))
	return _ok({"total_thanks": ls.get_total_thanks(), "level": ls.get_level()})


func _cmd_grant_levels(args: Dictionary) -> Dictionary:
	var ls := _level_system()
	if ls == null:
		return _err("No LevelSystem in the scene — grants need an active run")
	for _i in int(args.get("count", 1)):
		var cost := ls.next_threshold()
		if cost <= 0:
			break
		ls.add_thanks(cost - ls.get_thanks_into_level())
	return _ok({"level": ls.get_level(), "total_thanks": ls.get_total_thanks()})


func _cmd_grant_color(args: Dictionary) -> Dictionary:
	var balance: int = SaveManager.get_color_balance() + int(args.get("amount", 0))
	SaveManager.set_color_balance(balance)
	SaveManager.save_profile()
	return _ok({"balance": balance})


func _cmd_loadout_equip(args: Dictionary) -> Dictionary:
	var ids: Array = args.get("ids", [])
	if ids.is_empty():
		return _err("loadout.equip needs {ids: [spell ids]} — see MetaCatalog.SPELLS")
	SaveManager.set_last_loadout(ids)
	var p := _player()
	if p and p.has_node(^"SkillManager"):
		p.get_node(^"SkillManager").set_loadout(SkillRegistry.build_loadout(ids))
		return _ok({"equipped": ids, "live": true})
	return _ok({"equipped": ids, "live": false})


## Casts through the REAL pipeline — TargetingSystem.fill_context (range
## clamp, arena clamp, enemy snap, paint re-snap) then Skill.activate — by
## overriding the aim point for exactly one cast. Never calls the skill
## directly: what this command verifies is the cast path itself.
func _cmd_cast_at(args: Dictionary) -> Dictionary:
	var p := _player()
	if p == null:
		return _err("No player in the scene")
	if p.is_dead:
		return _err("Player is dead — revive via player.hp first")
	var sm: Node = p.get_node_or_null(^"SkillManager")
	var targeting: Node3D = p.get_node_or_null(^"TargetingSystem")
	if sm == null or targeting == null:
		return _err("Player is missing SkillManager/TargetingSystem — cast.at needs the full player scene")
	var slot := int(args.get("slot", 0))
	if slot < 1 or slot > sm.SLOT_COUNT:
		return _err("slot must be 1-%d (matches the skill bar)" % sm.SLOT_COUNT)
	var skill: Skill = sm.skills[slot - 1]
	if skill == null:
		return _err("Slot %d is empty — loadout.equip fills slots" % slot)
	var remaining: float = sm.cooldown_timers[slot - 1]
	if remaining > 0.0:
		return _err("Slot %d cooling down, %.2fs left — wait, or time.scale to burn it" % [slot, remaining])
	var pos: Variant = _arg_pos(args)
	if pos is String:
		return _err(pos)

	targeting.dev_aim_override = pos
	sm._try_activate(slot - 1)
	targeting.dev_aim_override = null

	var ctx: CastContext = sm._ctx
	return _ok({
		"slot": slot,
		"skill": skill.skill_name,
		"target": _vec(ctx.target_pos),
		"aim_dir": _vec(ctx.aim_dir),
		"snapped_enemy": ctx.snapped_enemy.get_instance_id() if ctx.snapped_enemy else null,
		"cooldown": sm.cooldown_timers[slot - 1],
	})


# ---------------------------------------------------------------------------
# Commands — paint
# ---------------------------------------------------------------------------


func _cmd_paint_splat(args: Dictionary) -> Dictionary:
	var pos: Variant = _arg_pos(args)
	if pos is String:
		return _err(pos)
	var logical := _parse_paint_color(str(args.get("color", "red")))
	if logical < 0:
		return _err("Unknown color '%s' — one of red|green|blue|yellow|purple|orange" % args.get("color"))
	var radius := float(args.get("radius", 2.0))
	var render: Color = PaintManager.PALETTE[logical]
	if args.get("splatter", false):
		PaintManager.splatter(pos, render, radius, logical)
	else:
		PaintManager.stamp(pos, render, radius, logical)
	return _ok({"pos": _vec(pos), "color": str(args.get("color", "red")), "radius": radius})


func _cmd_paint_erase(args: Dictionary) -> Dictionary:
	var pos: Variant = _arg_pos(args)
	if pos is String:
		return _err(pos)
	PaintManager.erase_radius(pos, float(args.get("radius", 2.0)))
	return _ok()


func _cmd_paint_corrupt(args: Dictionary) -> Dictionary:
	var pos: Variant = _arg_pos(args)
	if pos is String:
		return _err(pos)
	PaintManager.corrupt_radius(pos, float(args.get("radius", 2.0)))
	return _ok()


func _cmd_paint_query(args: Dictionary) -> Dictionary:
	var pos: Variant = _arg_pos(args)
	if pos is String:
		return _err(pos)
	var state: Dictionary = PaintManager.get_cell_state(pos)
	state["color"] = str(PaintManager.PaintColor.keys()[state["color"]]).to_lower()
	return _ok(state)


func _cmd_paint_clear(_args: Dictionary) -> Dictionary:
	PaintManager.clear_all()
	return _ok()


# ---------------------------------------------------------------------------
# Commands — time + observation
# ---------------------------------------------------------------------------


func _cmd_time_scale(args: Dictionary) -> Dictionary:
	Engine.time_scale = clampf(float(args.get("value", 1.0)), 0.0, 20.0)
	return _ok({"time_scale": Engine.time_scale})


func _cmd_time_pause(args: Dictionary) -> Dictionary:
	get_tree().paused = bool(args.get("paused", true))
	return _ok({"paused": get_tree().paused})


func _cmd_state_player(_args: Dictionary) -> Dictionary:
	var p := _player()
	if p == null:
		return _err("No player in the scene")
	return _ok({
		"pos": _vec(p.global_position),
		"hp": p.hp,
		"max_hp": p.max_hp,
		"is_dead": p.is_dead,
		"god": p.dev_invulnerable,
		"dashing": p.is_dashing(),
		"speed": p.get_stat(&"speed"),
	})


func _cmd_state_wave(_args: Dictionary) -> Dictionary:
	var wm := _wave_manager()
	if wm == null:
		return _err("No WaveManager — state.wave needs an active run")
	var data := {
		"wave": wm.get_current_wave(),
		"total": wm.get_wave_count(),
		"state": wm.WaveState.keys()[wm.get_state()],
		"time_remaining": wm.get_time_remaining(),
	}
	var spawner := _spawner()
	if spawner:
		data["active_enemies"] = spawner.get_active_enemy_count()
		data["restored"] = spawner.total_restored
	return _ok(data)


func _cmd_state_paint(_args: Dictionary) -> Dictionary:
	var grid: PackedByteArray = PaintManager.grid_to_bytes()
	var by_color := {}
	for name: String in PaintManager.PaintColor.keys():
		by_color[name.to_lower()] = 0
	var painted := 0
	var corrupted := 0
	for cell in grid:
		var color: int = cell & PaintManager.CELL_COLOR_MASK
		if color != PaintManager.PaintColor.NONE:
			painted += 1
			by_color[str(PaintManager.PaintColor.keys()[color]).to_lower()] += 1
		if cell & PaintManager.CELL_CORRUPTED:
			corrupted += 1
	by_color.erase("none")
	return _ok({
		"painted_cells": painted,
		"corrupted_cells": corrupted,
		"by_color": by_color,
		"coverage": float(painted) / grid.size(),
	})


func _cmd_state_app(_args: Dictionary) -> Dictionary:
	var cs := get_tree().current_scene
	return _ok({
		"scene": cs.name if cs else "",
		"in_run": _game() != null,
		"paused": get_tree().paused,
		"time_scale": Engine.time_scale,
		"fps": Engine.get_frames_per_second(),
		"headless": DisplayServer.get_name() == "headless",
	})


func _cmd_state_feel(_args: Dictionary) -> Dictionary:
	var cs := get_tree().current_scene
	var rig: Node = cs.find_child("CameraRig", true, false) if cs else null
	return _ok({
		"trauma": rig._trauma if rig else 0.0,
		"shake_setting": SaveManager.get_setting("accessibility", "screen_shake"),
		"time_scale": Engine.time_scale,
	})


# ---------------------------------------------------------------------------
# Commands — input injection + UI observation
#
# Events go through Input.parse_input_event — the real routing path — so
# focus, visibility gating (menu_screen.gd), and overlay occlusion all apply
# exactly as they do for a human. A "tap" releases two frames after the
# press so both event handlers and per-frame polls observe the press.
# ---------------------------------------------------------------------------


## Keyboard/action events go through Input.parse_input_event so polled action
## state (Input.is_action_pressed) updates too. Mouse events go through
## Viewport.push_input with in_local_coords=true — parse_input_event mouse
## events never reach Control picking (any display server), and the default
## screen-coordinate path mistranslates the position.
func _dispatch(event: InputEvent) -> void:
	if event is InputEventMouse:
		get_viewport().push_input(event, true)
	else:
		Input.parse_input_event(event)


func _release_later(event: InputEvent) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_dispatch(event)


func _inject_pair(mode: String, press: InputEvent, release: InputEvent) -> Dictionary:
	match mode:
		"press":
			_dispatch(press)
		"release":
			_dispatch(release)
		"tap":
			_dispatch(press)
			_release_later(release)
		_:
			return _err("mode must be tap, press, or release")
	return _ok({"mode": mode})


func _cmd_input_action(args: Dictionary) -> Dictionary:
	var action := StringName(str(args.get("name", "")))
	if not InputMap.has_action(action):
		return _err("Unknown action '%s' — see InputMap in project.godot" % action)
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	return _inject_pair(str(args.get("mode", "tap")), press, release)


func _cmd_input_key(args: Dictionary) -> Dictionary:
	var keycode := OS.find_keycode_from_string(str(args.get("key", "")))
	if keycode == KEY_NONE:
		return _err("Unknown key '%s' — use names like escape, enter, a" % args.get("key"))
	var press := InputEventKey.new()
	press.keycode = keycode
	press.physical_keycode = keycode
	press.pressed = true
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	return _inject_pair(str(args.get("mode", "tap")), press, release)


func _cmd_input_click(args: Dictionary) -> Dictionary:
	var pos: Vector2
	if args.has("node"):
		var control := get_tree().root.get_node_or_null(NodePath(str(args["node"]))) as Control
		if control == null:
			return _err("No Control at '%s' — state.ui lists clickable paths" % args["node"])
		if not control.is_visible_in_tree():
			return _err("'%s' is not visible — a hidden control cannot be clicked" % args["node"])
		pos = control.get_global_rect().get_center()
	elif args.has("pos"):
		var a: Array = args["pos"]
		if a.size() != 2:
			return _err("pos must be [x, y] in viewport pixels")
		pos = Vector2(a[0], a[1])
	else:
		return _err("input.click needs {node: path} or {pos: [x, y]}")

	# Hover first so the control under the cursor is current, then press;
	# buttons act on release (ACTION_MODE_BUTTON_RELEASE), two frames later.
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	_dispatch(motion)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = pos
	press.global_position = pos
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	release.button_mask = 0
	var result := _inject_pair("tap", press, release)
	if result["ok"]:
		result["data"]["pos"] = [pos.x, pos.y]
	return result


func _cmd_state_ui(_args: Dictionary) -> Dictionary:
	var focused := get_viewport().gui_get_focus_owner()
	var screens := []
	var buttons := []
	_collect_ui(get_tree().root, screens, buttons)
	return _ok({
		"focused": str(focused.get_path()) if focused else "",
		"screens": screens,
		"buttons": buttons,
	})


func _collect_ui(node: Node, screens: Array, buttons: Array) -> void:
	if node is MenuScreen and (node as Control).is_visible_in_tree():
		screens.append(node.name)
	if node is BaseButton and (node as Control).is_visible_in_tree():
		var button := node as BaseButton
		var center := button.get_global_rect().get_center()
		buttons.append({
			"path": str(button.get_path()),
			"text": str(button.get("text")) if button.get("text") != null else button.name,
			"disabled": button.disabled,
			"focused": button.has_focus(),
			"center": [center.x, center.y],
		})
	for child in node.get_children():
		_collect_ui(child, screens, buttons)


func _cmd_screenshot(args: Dictionary) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return _err("screenshot needs a window — launch via 'make dev-run', not headless")
	var dir := "user://devtools"
	DirAccess.make_dir_recursive_absolute(dir)
	var path := str(args.get("path", "%s/shot_%d.png" % [dir, Time.get_ticks_msec()]))
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(path)
	if err != OK:
		return _err("save_png(%s) failed: %s — is the directory writable?" % [path, error_string(err)])
	return _ok({"path": ProjectSettings.globalize_path(path)})


# ---------------------------------------------------------------------------
# Profile safety
# ---------------------------------------------------------------------------


func _save_paths() -> Array:
	return [SaveManager.PROFILE_PATH, SaveManager.SETTINGS_PATH, SaveManager.RUN_SUSPEND_PATH]


func _backup_saves() -> void:
	for path: String in _save_paths():
		_save_backups[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null


func _cmd_profile_restore(_args: Dictionary) -> Dictionary:
	for path: String in _save_paths():
		var bytes: Variant = _save_backups[path]
		if bytes == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f == null:
				return _err("Cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
			f.store_buffer(bytes)
			f.close()
	# Reload so in-memory state matches the restored files.
	SaveManager._load_profile()
	SaveManager._load_settings()
	return _ok({"restored": _save_paths()})
