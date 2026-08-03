extends Node3D

## Headless assertions for the M1 restoration lifecycle and level-up system.
## Run: ~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless \
##          res://tests/test_restoration_and_levels.tscn
## Exit code is the failure count clamped to 1, so CI can gate on it. It runs
## as a scene rather than with --script because the assertions need the
## autoloads (ThanksOrbPool, PaintManager), which only exist once a main scene
## is running.
##
## Covers docs/enemy-design.md (lifecycle, non-interactivity, color as health
## bar), docs/thanks-system.md (drop timing, curve, queued level-ups), and
## docs/player-stats.md (card pool rules, reroll and banish charges).

const PLAYER_SCENE := "res://scenes/player/player.tscn"
const ARENA_SCENE := "res://scenes/arena/arena.tscn"
const BLOB_SCENE := "res://scenes/enemies/blob_enemy.tscn"
const RANGED_SCENE := "res://scenes/enemies/ranged_enemy.tscn"

## Long enough to walk any state to its end when stepped in a loop.
const STEP := 0.1
const STEPS_PER_STATE := 40

var _failures := 0
var _checks := 0
var _seen_choices: Array = []
var _level_up_count := 0


func _ready() -> void:
	# The arena is what a departing NPC runs out of, so the real one is in the
	# stage rather than the fallback bounds.
	var arena: Arena = (load(ARENA_SCENE) as PackedScene).instantiate()
	add_child(arena)

	var player: CharacterBody3D = (load(PLAYER_SCENE) as PackedScene).instantiate()
	add_child(player)
	player.global_position = Vector3.ZERO

	await _test_lifecycle_departure_leaves_by_the_nearest_arena_edge(arena)
	await _test_lifecycle_departure_speed_is_1_2x_the_player(player)
	await _test_lifecycle_restored_blob_walks_to_departing()
	await _test_lifecycle_departing_enemy_ignores_all_damage()
	await _test_lifecycle_departing_enemy_has_no_collision()
	await _test_lifecycle_illegal_transition_is_refused()
	await _test_restoration_visual_floods_color_with_each_hit()
	await _test_tick_damage_coalesces_feedback_to_one_burst()
	await _test_red_paint_ticks_on_the_sample_timer_not_per_frame()
	await _test_ranged_windup_telegraphs_before_firing()
	await _test_awakening_blazes_past_the_restored_glow()
	await _test_departing_npc_skips_on_the_way_out()
	await _test_thanks_drop_lands_at_awakening_not_departure()

	_test_level_threshold_emits_level_up_ready(player)
	_test_level_card_application_moves_the_stat(player)
	_test_level_percent_card_resolves_against_base(player)
	_test_level_burst_queues_two_level_ups(player)
	_test_level_reroll_consumes_its_only_charge(player)
	_test_level_banish_removes_the_card_for_the_run(player)
	_test_level_pool_filters_colors_to_the_loadout(player)
	_test_level_additive_cap_holds_across_repeat_picks(player)
	_test_dash_cooldown_floor_holds(player)

	print("")
	print("%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# --- Restoration lifecycle --------------------------------------------------


func _test_lifecycle_departure_leaves_by_the_nearest_arena_edge(arena: Arena) -> void:
	# Arrange: well east of centre, so the +X wall is the closest way out.
	var bounds := arena.get_world_bounds()
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(bounds.end.x - 4.0, 0.0, 0.0))

	# Act
	blob.take_damage(blob.max_hp)
	_step(blob, BaseEnemy.Lifecycle.DEPARTING)

	# Assert
	_check(
		blob._departure_target.x > bounds.end.x,
		"the exit point sits outside the +X wall (%.2f past %.2f)"
			% [blob._departure_target.x, bounds.end.x]
	)
	_check(
		is_equal_approx(blob._departure_target.z, blob.global_position.z),
		"leaving by an X wall keeps the same Z (%.2f)" % blob._departure_target.z
	)
	blob.queue_free()
	await get_tree().process_frame


func _test_lifecycle_departure_speed_is_1_2x_the_player(player: CharacterBody3D) -> void:
	# Arrange
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(0.0, 0.0, 8.0))

	# Act
	blob.take_damage(blob.max_hp)

	# Assert: docs/combat-math.md "Speed canon" — departing NPCs move at 1.2x
	# player base speed, because they are motivated.
	_check(
		is_equal_approx(blob._departure_speed(), player.move_speed * 1.2),
		"a departing NPC runs at 1.2x the player's %.1f (%.2f)"
			% [player.move_speed, blob._departure_speed()]
	)
	blob.queue_free()
	await get_tree().process_frame


func _test_lifecycle_restored_blob_walks_to_departing() -> void:
	# Arrange
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(5.0, 0.0, 0.0))

	# Act
	blob.take_damage(blob.max_hp)

	# Assert
	_check(
		blob.lifecycle == BaseEnemy.Lifecycle.AWAKENING,
		"a restored blob enters AWAKENING on the killing hit (state %s)"
			% BaseEnemy.Lifecycle.keys()[blob.lifecycle]
	)
	_check(
		not blob.is_in_group("enemies"),
		"an awakening blob has left the enemies group — nothing targets it"
	)
	_check(
		is_equal_approx(blob.get_restoration(), 1.0),
		"restoration reads 100%% at the awakening (%.2f)" % blob.get_restoration()
	)

	_step(blob, BaseEnemy.Lifecycle.GRATITUDE)
	_check(
		blob.lifecycle == BaseEnemy.Lifecycle.GRATITUDE,
		"the stagger ends in GRATITUDE (state %s)"
			% BaseEnemy.Lifecycle.keys()[blob.lifecycle]
	)

	_step(blob, BaseEnemy.Lifecycle.DEPARTING)
	_check(
		blob.lifecycle == BaseEnemy.Lifecycle.DEPARTING,
		"the emote ends in DEPARTING (state %s)"
			% BaseEnemy.Lifecycle.keys()[blob.lifecycle]
	)

	# And departing ends in a freed node, never a corpse left in the arena.
	var start_x: float = blob.global_position.x
	for i in STEPS_PER_STATE * 4:
		if not is_instance_valid(blob):
			break
		blob._physics_process(STEP)
	var reached_edge := not is_instance_valid(blob)
	if not reached_edge:
		_check(
			absf(blob.global_position.x - start_x) > 1.0,
			"a departing NPC is running for the edge"
		)
	await get_tree().process_frame
	_check(not is_instance_valid(blob), "the departed NPC despawned off the edge")


func _test_lifecycle_departing_enemy_ignores_all_damage() -> void:
	# Arrange
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(3.0, 0.0, 0.0))
	blob.take_damage(blob.max_hp)
	_step(blob, BaseEnemy.Lifecycle.DEPARTING)

	# Act
	blob.take_damage(999.0)
	blob.apply_dot()
	blob.apply_slow()

	# Assert
	_check(
		is_instance_valid(blob) and blob.lifecycle == BaseEnemy.Lifecycle.DEPARTING,
		"a departing NPC is immune — damage cannot restore or kill it again"
	)
	_check(
		is_equal_approx(blob.hp, 0.0),
		"a departing NPC's hp is untouched by later hits (%.2f)" % blob.hp
	)
	blob.queue_free()
	await get_tree().process_frame


func _test_lifecycle_departing_enemy_has_no_collision() -> void:
	# Arrange
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(2.0, 0.0, 0.0))

	# Act
	blob.take_damage(blob.max_hp)
	await get_tree().physics_frame

	# Assert
	_check(blob.collision_layer == 0, "a restored NPC clears its collision layer")
	_check(blob.collision_mask == 0, "a restored NPC clears its collision mask")
	_check(
		is_equal_approx(blob.contact_damage, 0.0),
		"a restored NPC deals no contact damage (%.1f)" % blob.contact_damage
	)
	var shape_disabled := true
	for child in blob.get_children():
		if child is CollisionShape3D:
			shape_disabled = shape_disabled and (child as CollisionShape3D).disabled
	_check(shape_disabled, "a restored NPC's collision shapes are disabled")
	blob.queue_free()
	await get_tree().process_frame


func _test_lifecycle_illegal_transition_is_refused() -> void:
	# Arrange
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(1.0, 0.0, 0.0))

	# Act: CORRUPTED -> DEPARTING is not in the transition table.
	blob._set_lifecycle(BaseEnemy.Lifecycle.DEPARTING)

	# Assert
	_check(
		blob.lifecycle == BaseEnemy.Lifecycle.CORRUPTED,
		"an illegal transition leaves the state untouched (state %s)"
			% BaseEnemy.Lifecycle.keys()[blob.lifecycle]
	)
	blob.queue_free()
	await get_tree().process_frame


func _test_restoration_visual_floods_color_with_each_hit() -> void:
	# Arrange
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(0.0, 0.0, 4.0))
	var corrupted_tint: Color = blob.get_restoration_tint()

	# Act
	blob.take_damage(blob.max_hp * 0.5)
	var half_tint: Color = blob.get_restoration_tint()
	blob.take_damage(blob.max_hp * 0.5)
	var restored_tint: Color = blob.get_restoration_tint()

	# Assert
	_check(
		corrupted_tint.s < half_tint.s and half_tint.s < restored_tint.s,
		"each hit pushes saturation up (%.3f -> %.3f -> %.3f)"
			% [corrupted_tint.s, half_tint.s, restored_tint.s]
	)
	_check(
		corrupted_tint.v < restored_tint.v,
		"a restored body is brighter than a corrupted one (%.3f -> %.3f)"
			% [corrupted_tint.v, restored_tint.v]
	)
	_check(
		restored_tint.is_equal_approx(blob._restored_color),
		"a fully restored body lands exactly on the scene's own color"
	)
	var material: StandardMaterial3D = blob._material
	_check(
		material != null and material.emission_energy_multiplier > 0.0,
		"a fully restored body glows (emission %.3f)"
			% (material.emission_energy_multiplier if material else -1.0)
	)
	_check(
		material != null and material != blob._mesh.mesh.surface_get_material(0),
		"the tint is on a per-instance material, not the shared scene resource"
	)
	blob.queue_free()
	await get_tree().process_frame


func _test_tick_damage_coalesces_feedback_to_one_burst() -> void:
	# Arrange: the round-3 jank was 60Hz particles/audio from per-frame ticks.
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(0.0, 0.0, -4.0))
	var before := _burst_count()

	# Act: ten ticks in one frame — the worst case a DoT stack could produce.
	for i in 10:
		blob.take_tick_damage(0.5)

	# Assert: damage all lands, feedback fires once.
	_check(
		is_equal_approx(blob.hp, blob.max_hp - 5.0),
		"ten ticks apply full damage (hp %.1f)" % blob.hp
	)
	_check(
		_burst_count() - before == 1,
		"ten ticks in one window spawn one burst (%d)" % (_burst_count() - before)
	)

	# And once the coalesce window passes, the next tick may speak again.
	blob._check_paint_debuffs(BaseEnemy.TICK_FEEDBACK_INTERVAL + 0.01)
	blob.take_tick_damage(0.5)
	_check(
		_burst_count() - before == 2,
		"a tick after the window fires the next burst (%d)" % (_burst_count() - before)
	)
	blob.queue_free()
	await get_tree().process_frame


func _test_red_paint_ticks_on_the_sample_timer_not_per_frame() -> void:
	# Arrange: a blob standing in red paint, stepped at 60Hz. Red used to call
	# take_damage every frame (base_enemy.gd round-3 fix); now it shares
	# purple's PAINT_SAMPLE_INTERVAL timer. DPS canon is unchanged:
	# 5 restoration/s (docs/combat-math.md paint table).
	PaintManager.clear_all()
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(-6.0, 0.0, -6.0))
	PaintManager.stamp(
		blob.global_position, Color(0.9, 0.1, 0.1), 3.0, PaintManager.PaintColor.RED
	)
	var start_hp: float = blob.hp
	var one_tick: float = BaseEnemy.RED_DOT_DPS * BaseEnemy.PAINT_SAMPLE_INTERVAL

	# Act: 6 frames = 0.096s, inside one sample interval.
	for i in 6:
		blob._physics_process(1.0 / 60.0)
	var drop_after_6: float = start_hp - blob.hp

	# 14 more frames = 0.32s total, so the second tick has landed.
	for i in 14:
		blob._physics_process(1.0 / 60.0)
	var drop_after_20: float = start_hp - blob.hp

	# Assert: one tick's worth, then two — never 60 per-frame slivers.
	_check(
		is_equal_approx(drop_after_6, one_tick),
		"red damage lands in %.1f-restoration ticks, not per frame (%.3f)"
			% [one_tick, drop_after_6]
	)
	_check(
		is_equal_approx(drop_after_20, one_tick * 2.0),
		"0.32s in red paint is exactly two ticks (%.3f)" % drop_after_20
	)
	PaintManager.clear_all()
	blob.queue_free()
	await get_tree().process_frame


func _test_ranged_windup_telegraphs_before_firing() -> void:
	# Arrange: in the stand-and-shoot band (stop 8 < 9 < retreat 10), engine
	# stepping off so the wind-up clock is entirely ours. Position is relative
	# to the player — earlier tests' enemies shove it off origin over time.
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var ranged := await _spawn_enemy(
		RANGED_SCENE, player.global_position + Vector3(0.0, 0.0, 9.0)
	)
	ranged.set_physics_process(false)
	# Engine frames before the disable may have started a wind-up; reset so
	# the clock below is entirely this test's.
	ranged._windup_timer = 0.0
	ranged._fire_timer = 0.0
	var shots_before := _projectile_count()

	# Act: the fire timer starts spent, so the first step begins the wind-up.
	ranged._process_hostile(0.05)
	var winding_early: bool = ranged.is_winding_up()
	var glow_during: Color = ranged._material.emission
	var fired_early := _projectile_count() > shots_before
	for i in 4:
		ranged._process_hostile(0.05)
	var fired_mid := _projectile_count() > shots_before
	for i in 4:
		ranged._process_hostile(0.05)

	# Assert: telegraph first (0.35s), shot only after it — never instant.
	_check(winding_early, "the ranged winds up before its first shot")
	_check(
		glow_during.is_equal_approx(ranged._windup_glow_color()),
		"the wind-up glows violet — shape alone went unnoticed (round 4)"
	)
	_check(not fired_early, "no shot on the first frame — instant fire is the round-3 bug")
	_check(not fired_mid, "still no shot at 0.25s — inside the 0.35s wind-up")
	_check(
		_projectile_count() > shots_before,
		"the shot releases once the wind-up completes"
	)
	_check(
		not ranged.is_winding_up(),
		"the wind-up flag clears at release"
	)
	_check(
		ranged._material.emission.is_equal_approx(ranged._restored_color),
		"the glow drops back to the true color at release"
	)

	# Act: a rescue mid-wind-up — the telegraph must not strand its glow.
	ranged._fire_timer = 0.0
	ranged._process_hostile(0.05)
	ranged.take_damage(ranged.hp)

	# Assert
	_check(
		ranged._material.emission.is_equal_approx(ranged._restored_color)
			and not ranged.is_winding_up(),
		"awakening mid-wind-up clears the telegraph glow"
	)
	for child in get_children():
		if child is Area3D:
			child.queue_free()
	ranged.queue_free()
	await get_tree().process_frame


func _test_awakening_blazes_past_the_restored_glow() -> void:
	# Arrange
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(3.0, 0.0, 3.0))
	blob.set_physics_process(false)
	var corrupted_glow: float = blob._material.emission_energy_multiplier

	# Act
	blob.take_damage(blob.max_hp)
	blob._physics_process(0.05)
	var awakening_glow: float = blob._material.emission_energy_multiplier
	_step(blob, BaseEnemy.Lifecycle.GRATITUDE)
	var settled_glow: float = blob._material.emission_energy_multiplier

	# Assert: the invulnerable stagger is the one white-hot look in the game
	# (docs/enemy-design.md phase 3, owner round 3 readability).
	_check(corrupted_glow < 0.1, "a corrupted body barely glows (%.2f)" % corrupted_glow)
	_check(
		awakening_glow > 1.0,
		"an awakening body blazes past every other state (%.2f)" % awakening_glow
	)
	_check(
		settled_glow <= 0.6,
		"the blaze settles to the restored glow by gratitude (%.2f)" % settled_glow
	)
	blob.queue_free()
	await get_tree().process_frame


func _test_departing_npc_skips_on_the_way_out() -> void:
	# Arrange
	var blob := await _spawn_enemy(BLOB_SCENE, Vector3(0.0, 0.0, -5.0))
	blob.set_physics_process(false)
	blob.take_damage(blob.max_hp)
	_step(blob, BaseEnemy.Lifecycle.DEPARTING)
	var home: float = blob._mesh_home_y

	# Act: one step to the first skip peak (sin(9t) = 1 at t ~ 0.175).
	blob._physics_process(0.175)

	# Assert
	_check(
		blob._mesh.position.y > home + 0.15,
		"a departing NPC skip-hops — no combat state bounces like this (y %.2f)"
			% blob._mesh.position.y
	)
	blob.queue_free()
	await get_tree().process_frame


func _test_thanks_drop_lands_at_awakening_not_departure() -> void:
	# Arrange
	var ranged := await _spawn_enemy(RANGED_SCENE, Vector3(0.0, 0.0, 6.0))
	var before := _active_orb_count()

	# Act
	ranged.take_damage(ranged.max_hp)

	# Assert: 2 Thanks for a Ranged, dropped on the awakening frame — before
	# the gratitude emote has played (docs/thanks-system.md "Drop Timing").
	_check(
		_active_orb_count() - before == 2,
		"a restored Ranged drops 2 Thanks the moment it wakes (%d)"
			% (_active_orb_count() - before)
	)
	_check(
		ranged.lifecycle == BaseEnemy.Lifecycle.AWAKENING,
		"the drop happened during AWAKENING, not after the emote"
	)
	ranged.queue_free()
	await get_tree().process_frame


# --- Level system -----------------------------------------------------------


func _test_level_threshold_emits_level_up_ready(player: CharacterBody3D) -> void:
	# Arrange
	var levels := _make_levels(player)

	# Act: the first level costs 10 Thanks (docs/combat-math.md).
	levels.add_thanks(9)
	var before_level: int = levels.get_level()
	levels.add_thanks(1)

	# Assert
	_check(before_level == 0, "9 Thanks is not a level-up yet (level %d)" % before_level)
	_check(levels.get_level() == 1, "the 10th Thanks levels up (level %d)" % levels.get_level())
	_check(
		_level_up_count == 1 and _seen_choices.size() == 3,
		"level_up_ready fired once with 3 cards (%d fires, %d cards)"
			% [_level_up_count, _seen_choices.size()]
	)
	_check(
		levels.next_threshold() == 18,
		"the second level costs 18 Thanks (%d)" % levels.next_threshold()
	)
	levels.queue_free()


func _test_level_card_application_moves_the_stat(player: CharacterBody3D) -> void:
	# Arrange
	var levels := _make_levels(player)
	levels.add_thanks(10)
	var card: Dictionary = _seen_choices[0]
	var stat := StringName(card["stat"])
	var before: float = player.get_stat(stat)
	var expected: float = card["value"]
	if card["mode"] == "percent":
		expected *= player.get_base_stat(stat)

	# Act
	levels.apply_card(card)

	# Assert
	_check(
		is_equal_approx(player.get_stat(stat) - before, expected),
		"'%s' moved %s by %+.3f (got %+.3f)"
			% [card["id"], stat, expected, player.get_stat(stat) - before]
	)
	_check(not levels.is_choice_open(), "the prompt closes once a card is taken")
	player.remove_modifiers(StringName("card_%s_1" % card["id"]))
	levels.queue_free()


func _test_level_percent_card_resolves_against_base(player: CharacterBody3D) -> void:
	# Arrange: Warm Welcome is +20% of the 3.5-unit base magnet radius.
	var levels := _make_levels(player)
	var card := _card_by_id(levels, "magnetism_20")

	# Act
	levels._apply_to_player(card)

	# Assert
	_check(
		is_equal_approx(player.get_stat(&"magnet_radius"), 4.2),
		"+20%% magnet radius reads 4.2 from a 3.5 base (got %.3f)"
			% player.get_stat(&"magnet_radius")
	)
	player.remove_modifiers(StringName("card_magnetism_20_0"))
	levels.queue_free()


func _test_level_burst_queues_two_level_ups(player: CharacterBody3D) -> void:
	# Arrange
	var levels := _make_levels(player)

	# Act: one burst worth both the first and second levels (10 + 18).
	levels.add_thanks(28)

	# Assert
	_check(levels.get_level() == 2, "one burst grants both levels (level %d)" % levels.get_level())
	_check(
		_level_up_count == 1,
		"only the first prompt is on the table (%d prompts)" % _level_up_count
	)
	levels.apply_card(_seen_choices[0])
	_check(
		_level_up_count == 2 and levels.is_choice_open(),
		"the queued level-up presents back to back (%d prompts)" % _level_up_count
	)
	levels.queue_free()


func _test_level_reroll_consumes_its_only_charge(player: CharacterBody3D) -> void:
	# Arrange
	var levels := _make_levels(player)
	levels.add_thanks(10)

	# Act
	var first: bool = levels.reroll()
	var second: bool = levels.reroll()

	# Assert
	_check(first, "the first reroll of the run is allowed")
	_check(not second, "the second reroll is refused — 1 charge per run")
	_check(levels.get_rerolls() == 0, "the charge is spent (%d left)" % levels.get_rerolls())
	_check(_seen_choices.size() == 3, "a reroll puts 3 fresh cards on the table")
	levels.queue_free()


func _test_level_banish_removes_the_card_for_the_run(player: CharacterBody3D) -> void:
	# Arrange
	var levels := _make_levels(player)
	levels.add_thanks(10)
	var doomed: Dictionary = _seen_choices[0]

	# Act
	var banished: bool = levels.banish(doomed)
	var second: bool = levels.banish(_seen_choices[0])

	# Assert
	_check(banished, "the first banish of the run is allowed")
	_check(not second, "the second banish is refused — 1 charge per run")
	_check(levels.get_banishes() == 0, "the charge is spent (%d left)" % levels.get_banishes())
	_check(
		levels._index_of(levels.get_choices(), doomed) < 0,
		"the banished card leaves the table"
	)

	var seen_again := false
	for i in 200:
		for card: Dictionary in levels._draw(3, [] as Array[Dictionary]):
			if card["id"] == doomed["id"]:
				seen_again = true
	_check(not seen_again, "'%s' never comes back this run" % doomed["id"])
	levels.queue_free()


func _test_level_pool_filters_colors_to_the_loadout(player: CharacterBody3D) -> void:
	# Arrange: a mono-red loadout (docs/player-stats.md pool rules).
	var levels := _make_levels(player, PackedStringArray(["red"]))

	# Act
	var colors := {}
	for card: Dictionary in levels._pool:
		colors[card["color"]] = true

	# Assert
	_check(colors.has("red"), "a red loadout draws red cards")
	_check(
		not colors.has("blue") and not colors.has("green"),
		"a mono-red player never draws another color's card (%s)" % [colors.keys()]
	)
	_check(colors.has(""), "general cards are always in the pool")
	_check(
		levels._pool.size() == 20,
		"15 general cards + 5 red cards are on offer (%d)" % levels._pool.size()
	)
	levels.queue_free()

	# And with no colors passed, the pool comes from the equipped loadout:
	# the starter kit is red, blue, green, yellow (skill_manager.gd).
	var from_loadout := _make_levels(player)
	var loadout_colors := {}
	for card: Dictionary in from_loadout._pool:
		loadout_colors[card["color"]] = true
	_check(
		loadout_colors.has("red") and loadout_colors.has("blue")
			and loadout_colors.has("green") and loadout_colors.has("yellow"),
		"the starter loadout's four colors are all in the pool (%s)" % [loadout_colors.keys()]
	)
	_check(
		not loadout_colors.has("purple") and not loadout_colors.has("orange"),
		"unequipped colors stay out of the pool (%s)" % [loadout_colors.keys()]
	)
	_check(
		from_loadout._pool.size() == 35,
		"15 general cards + 4 colors x 5 are on offer (%d)" % from_loadout._pool.size()
	)
	from_loadout.queue_free()


func _test_level_additive_cap_holds_across_repeat_picks(player: CharacterBody3D) -> void:
	# Arrange: Heavy Stroke is +15% base damage, additive.
	var levels := _make_levels(player)
	var card := _card_by_id(levels, "power_15")

	# Act: far more picks than a run could ever offer.
	for i in 20:
		levels._level = i
		levels._apply_to_player(card)

	# Assert: +100% per stat per run (docs/combat-math.md stacking rules).
	_check(
		is_equal_approx(player.get_stat(&"damage"), 2.0),
		"repeat damage cards cap at +100%% (got %.3f)" % player.get_stat(&"damage")
	)
	for i in 20:
		player.remove_modifiers(StringName("card_power_15_%d" % i))
	levels.queue_free()


func _test_dash_cooldown_floor_holds(player: CharacterBody3D) -> void:
	# Arrange: Slipstream is -0.3s, and the 1.5s base allows five of them.
	var levels := _make_levels(player)
	var card := _card_by_id(levels, "dash_mastery_03")

	# Act
	for i in 10:
		levels._level = i
		levels._apply_to_player(card)

	# Assert
	_check(
		player.get_stat(&"dash_cooldown") >= player.min_dash_cooldown,
		"stacked Dash Mastery cards stop at the %.2fs floor (got %.3f)"
			% [player.min_dash_cooldown, player.get_stat(&"dash_cooldown")]
	)
	for i in 10:
		player.remove_modifiers(StringName("card_dash_mastery_03_%d" % i))
	levels.queue_free()


# --- Harness ----------------------------------------------------------------


func _spawn_enemy(scene_path: String, position: Vector3) -> BaseEnemy:
	var enemy: BaseEnemy = (load(scene_path) as PackedScene).instantiate()
	add_child(enemy)
	enemy.global_position = position
	await get_tree().process_frame
	return enemy


## Drives the enemy's own physics step until it reaches `target`, so the test
## is deterministic instead of waiting on wall-clock frames.
func _step(enemy: BaseEnemy, target: BaseEnemy.Lifecycle) -> void:
	for i in STEPS_PER_STATE:
		if not is_instance_valid(enemy) or enemy.lifecycle == target:
			return
		enemy._physics_process(STEP)


## Enemy projectiles are the only Area3D children the harness root gains,
## so their count is the shot count.
func _projectile_count() -> int:
	var count := 0
	for child in get_children():
		if child is Area3D:
			count += 1
	return count


## ImpactVFX parents one CPUParticles3D per burst under this root, so the
## count of live particle nodes is the count of feedback bursts fired.
func _burst_count() -> int:
	var count := 0
	for child in get_children():
		if child is CPUParticles3D:
			count += 1
	return count


func _active_orb_count() -> int:
	var count := 0
	for orb in ThanksOrbPool._pool:
		if orb.visible:
			count += 1
	return count


func _make_levels(
	player: CharacterBody3D, colors: PackedStringArray = PackedStringArray()
) -> LevelSystem:
	var levels := LevelSystem.new()
	add_child(levels)
	levels.set_seed(1234)
	levels.configure(player, colors)
	_seen_choices = []
	_level_up_count = 0
	levels.level_up_ready.connect(_on_level_up_ready)
	return levels


func _on_level_up_ready(choices: Array) -> void:
	_seen_choices = choices
	_level_up_count += 1


func _card_by_id(levels: LevelSystem, id: String) -> Dictionary:
	for card: Dictionary in levels._pool:
		if card["id"] == id:
			return card
	push_error("test: no card '%s' in data/level_cards.json" % id)
	return {}


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if passed:
		print("  ok   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
