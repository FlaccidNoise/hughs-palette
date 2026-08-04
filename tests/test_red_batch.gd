extends Node3D

## Headless functional checks for the M2 Red batch — spell-system-design.md
## Red tiers 4-6 at combat-math.md tier-ladder values.
##
## Every cast goes through DevTools `cast.at`, the real CastContext path, so
## each spell is aimed at exact world cells and its paint footprint and
## damage are read back from the grid and a logging dummy enemy. Covers:
## mine walk-over detonation, mine detonated by a passing projectile, the
## 3-mine cap, Eruption's consume-and-scale payoff, and Inferno Wave's
## crossing damage + ring paint flood.
##
## Run: ~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless \
##          res://tests/test_red_batch.tscn

const RED_LOADOUT: Array = [
	&"red_t1_splat_shot", &"red_t4_splatter_mine",
	&"red_t5_eruption", &"red_t6_inferno_wave",
]

var _frame := 0
var _passed := 0
var _failed := 0
var _player: CharacterBody3D
var _sm: Node
var _dummy: CharacterBody3D
var _red_cells_before := 0


func _ready() -> void:
	seed(1234)
	DevTools.enable()

	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 4
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(50, 0.1, 50)
	floor_shape.shape = floor_box
	floor_shape.position.y = -0.05
	floor_body.add_child(floor_shape)
	add_child(floor_body)

	# Wall on the world layer (4), like every arena wall — phase E proves the
	# ricochet bounce raycast sees it.
	var wall := StaticBody3D.new()
	wall.collision_layer = 4
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(1, 3, 20)
	wall_shape.shape = wall_box
	wall_shape.position = Vector3(10, 1.5, 0)
	wall.add_child(wall_shape)
	add_child(wall)

	_player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	add_child(_player)
	_player.global_position = Vector3.ZERO
	_player.set_physics_process(false)
	# The wand auto-attacks the nearest enemy — its 8-damage shots would
	# pollute the per-spell damage log.
	_player.get_node(^"Wand").process_mode = Node.PROCESS_MODE_DISABLED
	_sm = _player.get_node(^"SkillManager")
	_sm.set_loadout(SkillRegistry.build_loadout(RED_LOADOUT))

	_dummy = CharacterBody3D.new()
	_dummy.set_script(load("res://tests/damage_dummy.gd"))
	_dummy.collision_layer = 2
	_dummy.add_to_group("enemies")
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	_dummy.add_child(shape)
	add_child(_dummy)
	_dummy.global_position = Vector3(0.0, 0.8, -15.0)


func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS %s" % name)
	else:
		_failed += 1
		print("FAIL %s — %s" % [name, detail])


func _mines() -> Array:
	return get_tree().get_nodes_in_group(SplatterMine.GROUP)


## Player damage multiplier the skills apply — asserted against, not assumed.
func _mult() -> float:
	return _player.get_stat(&"damage") * _player.get_stat(&"red_potency")


func _physics_process(_delta: float) -> void:
	_frame += 1
	match _frame:
		# --- Phase A: mine placement + walk-over detonation ------------------
		5:
			var cast := DevTools.run("cast.at", {"slot": 2, "rel": [4, 0]})
			_check("test_red_mine_cast_at_places_through_cast_context", cast["ok"],
				str(cast.get("error", "")))
		10:
			var mines := _mines()
			_check(
				"test_red_mine_sits_at_the_aimed_cell",
				mines.size() == 1
				and mines[0].global_position.distance_to(Vector3(4, 0, 0)) < 0.1,
				"%d mines" % mines.size()
			)
			# Act: an enemy walks over the mine.
			_dummy.global_position = Vector3(4, 0.8, 0)
		20:
			_check(
				"test_red_mine_walkover_deals_t4_damage",
				_dummy.damage_log == [40.0 * _mult()],
				"log %s" % [_dummy.damage_log]
			)
			_check("test_red_mine_consumed_by_detonation", _mines().is_empty(), "")
			_check(
				"test_red_mine_blast_paints_red",
				PaintManager.get_cell_color(Vector3(4, 0, 0)) == PaintManager.PaintColor.RED,
				""
			)
			_dummy.global_position = Vector3(0.0, 0.8, -15.0)

		# --- Phase B: Eruption consumes red paint, payoff scales -------------
		# Waits out phase A's droplets (1.5s cap) so no stray red lands later.
		120:
			_sm.cooldown_timers.fill(0.0)
			DevTools.run("paint.clear")
			DevTools.run("paint.splat", {"pos": [-6, 0], "color": "red", "radius": 3.0})
			_red_cells_before = PaintManager.count_color_in_radius(
				Vector3(-6, 0, 0), PaintManager.PaintColor.RED, 6.0
			)
			_dummy.damage_log.clear()
			_dummy.global_position = Vector3(-6, 0.8, 2)
		125:
			var cast := DevTools.run("cast.at", {"slot": 3, "pos": [-6, 0]})
			_check("test_red_eruption_casts_at_the_paint", cast["ok"],
				str(cast.get("error", "")))
		130:
			var left := PaintManager.count_color_in_radius(
				Vector3(-6, 0, 0), PaintManager.PaintColor.RED, 6.0
			)
			_check(
				"test_red_eruption_consumes_the_red_paint",
				_red_cells_before > 500 and left <= _red_cells_before / 10,
				"%d cells -> %d" % [_red_cells_before, left]
			)
			var dmg: float = _dummy.damage_log[0] if _dummy.damage_log.size() == 1 else 0.0
			_check(
				"test_red_eruption_payoff_scales_between_base_and_double",
				dmg > 55.0 * _mult() and dmg <= 110.0 * _mult(),
				"damage %.1f, consumed %d" % [dmg, _red_cells_before]
			)
			_dummy.global_position = Vector3(0.0, 0.8, -15.0)

		# --- Phase C: Inferno Wave ring crosses, floods red ------------------
		240:
			_sm.cooldown_timers.fill(0.0)
			DevTools.run("paint.clear")
			_dummy.damage_log.clear()
			_dummy.global_position = Vector3(6, 0.8, 0)
			var cast := DevTools.run("cast.at", {"slot": 4, "rel": [0, 0]})
			_check("test_red_inferno_self_casts", cast["ok"], str(cast.get("error", "")))
		242:
			_check(
				"test_red_inferno_spawns_the_ring",
				get_tree().get_nodes_in_group("enemies").size() == 1
				and _find_wave() != null,
				""
			)
		320:
			_check(
				"test_red_inferno_hits_each_enemy_once_at_t6",
				_dummy.damage_log == [120.0 * _mult()],
				"log %s" % [_dummy.damage_log]
			)
			_check("test_red_inferno_ring_frees_at_max_radius", _find_wave() == null, "")
			var flooded := true
			for probe: Vector3 in [
				Vector3.ZERO, Vector3(5, 0, 0), Vector3(-5, 0, 0),
				Vector3(0, 0, 5), Vector3(0, 0, -5), Vector3(9, 0, 0),
			]:
				if PaintManager.get_cell_color(probe) != PaintManager.PaintColor.RED:
					flooded = false
			_check("test_red_inferno_floods_the_swept_ground_red", flooded, "")

		# --- Phase D: projectile detonates a mine + the 3-mine cap -----------
		400:
			_sm.cooldown_timers.fill(0.0)
			DevTools.run("paint.clear")
			_dummy.global_position = Vector3(0.0, 0.8, -15.0)
			DevTools.run("cast.at", {"slot": 2, "rel": [3, 0]})
		402:
			var shot := DevTools.run("cast.at", {"slot": 1, "rel": [6, 0]})
			_check("test_red_splat_shot_fires_over_the_mine", shot["ok"],
				str(shot.get("error", "")))
		440:
			_check(
				"test_red_projectile_detonates_the_mine_in_flight",
				_mines().is_empty(),
				"%d mines left" % _mines().size()
			)
			_check(
				"test_red_shot_mine_paints_its_blast",
				PaintManager.get_cell_color(Vector3(3, 0, 0)) == PaintManager.PaintColor.RED,
				""
			)
		450:
			# Act: four placements through one skill instance — cap is 3.
			var mine_skill: Skill = _sm.skills[1]
			for x in [-6, -4, -2, 0]:
				_sm.cooldown_timers.fill(0.0)
				DevTools.run("cast.at", {"slot": 2, "pos": [x, 3]})
			_check(
				"test_red_mine_cap_holds_at_three",
				mine_skill._mines.size() == 3,
				"%d tracked" % mine_skill._mines.size()
			)
			var oldest_gone := true
			for mine in _mines():
				if not mine.is_queued_for_deletion() \
						and mine.global_position.distance_to(Vector3(-6, 0, 3)) < 0.1:
					oldest_gone = false
			_check("test_red_mine_cap_fizzles_the_oldest", oldest_gone, "")

		# --- Phase E: Ricochet Bolt bounces off world-layer walls ------------
		460:
			var bolt := (
				load("res://scenes/spells/ricochet_projectile.tscn") as PackedScene
			).instantiate()
			add_child(bolt)
			bolt.name = "BounceBolt"
			bolt.global_position = Vector3(2, 0.5, 0)
			bolt.setup(Vector3.RIGHT)
		520:
			# 18 u/s covers the 7.5u to the wall face in ~0.42s — by now a
			# working bounce has it flying back; a broken raycast (the mask-2
			# regression) sails it through the wall and far past x=12.
			var bolt := get_node_or_null(^"BounceBolt") as Node3D
			_check(
				"test_red_ricochet_bounces_off_world_layer_wall",
				bolt != null and bolt._bounce_count >= 1 and bolt.global_position.x < 9.0,
				"bolt %s" % (
					"gone" if bolt == null
					else "bounces %d at x=%.1f" % [bolt._bounce_count, bolt.global_position.x]
				)
			)

			print("RED BATCH: %d/%d checks passed" % [_passed, _passed + _failed])
			get_tree().quit(0 if _failed == 0 else 1)


func _find_wave() -> Node:
	for child in get_children():
		if child is InfernoWave:
			return child
	return null
