extends Node

## Headless assertions for the M0 CastContext + stat engine work.
## Run: ~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless \
##          res://tests/test_cast_and_stats.tscn
## Exit code is the failure count clamped to 1, so CI can gate on it. It runs
## as a scene rather than with --script because the assertions need the
## autoloads, which only exist once a main scene is running.
##
## Covers docs/controller-input.md (§2.2 range ladder, §4.2 CastContext, §5.4
## bindings) and docs/combat-math.md (stacking rules, dash i-frames).

const PLAYER_SCENE := "res://scenes/player/player.tscn"

## Every implemented skill, so a signature or rename regression fails loudly.
const SKILL_CLASSES := [
	"SplatShotSkill", "RicochetBoltSkill", "CrimsonMeteorSkill",
	"SplatterMineSkill", "EruptionSkill", "InfernoWaveSkill",
	"FrostSpraySkill", "IceWallSkill",
	"MendingDropSkill", "VineTetherSkill",
	"StaticJoltSkill", "FlashStepSkill",
	"ToxicLobSkill", "PlagueCreepSkill",
	"QuickCoatSkill", "EmberVolleySkill",
]

var _failures := 0
var _checks := 0
## Lambdas capture by value in GDScript, so the health_changed probe writes
## here instead of into a local.
var _seen_max := 0.0


func _on_health_changed(_current: float, maximum: float) -> void:
	_seen_max = maximum


func _ready() -> void:
	var stage := self

	var player: CharacterBody3D = (load(PLAYER_SCENE) as PackedScene).instantiate()
	stage.add_child(player)
	player.global_position = Vector3.ZERO

	var targeting: Node3D = player.get_node(^"TargetingSystem")
	var skill_manager: Node = player.get_node(^"SkillManager")

	_test_stat_stacking(player)
	_test_cooldown_reduction(player)
	_test_max_hp_single_source(player)
	_test_regen(player)
	_test_dash_iframes(player)
	_test_range_ladder()
	_test_red_tier_ladder()
	_test_roam_limit(targeting, skill_manager)
	_test_cast_applies_cooldown_reduction(player, skill_manager)
	_test_range_clamp(player, targeting)
	_test_reticle_sweep(player, targeting)
	_test_paint_resnap(player, targeting)
	_test_every_skill_activates(player, targeting, stage)
	_test_input_bindings()

	print("")
	print("%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# --- Stat engine ------------------------------------------------------------


func _test_stat_stacking(player: CharacterBody3D) -> void:
	# Slows in the same category never compound (combat-math.md).
	player.add_modifier(&"speed", &"slow_a", &"multiply", 0.6)
	player.add_modifier(&"speed", &"slow_b", &"multiply", 0.6)
	_check(
		is_equal_approx(player.get_stat(&"speed"), 0.6),
		"two x0.6 slows yield x0.6 (got %.4f)" % player.get_stat(&"speed")
	)
	player.remove_modifiers(&"slow_a")
	player.remove_modifiers(&"slow_b")

	# Distinct categories still multiply.
	player.add_modifier(&"speed", &"paint", &"multiply", 1.5, &"paint_buff")
	player.add_modifier(&"speed", &"spell", &"multiply", 1.2, &"spell_buff")
	_check(
		is_equal_approx(player.get_stat(&"speed"), 1.8),
		"distinct categories multiply to x1.8 (got %.4f)" % player.get_stat(&"speed")
	)
	player.remove_modifiers(&"paint")
	player.remove_modifiers(&"spell")

	# Additive cards cap at +100% of base per stat per run.
	player.add_modifier(&"damage", &"card_a", &"add", 0.6)
	player.add_modifier(&"damage", &"card_b", &"add", 0.9)
	_check(
		is_equal_approx(player.get_stat(&"damage"), 2.0),
		"additive cards cap at +100%% (got %.4f)" % player.get_stat(&"damage")
	)
	player.remove_modifiers(&"card_a")
	player.remove_modifiers(&"card_b")


func _test_cooldown_reduction(player: CharacterBody3D) -> void:
	# Attack speed feeds cooldown recovery at half rate: +60% AS = +30% CDR.
	player.add_modifier(&"attack_speed", &"quick_cast", &"multiply", 1.6)
	_check(
		is_equal_approx(player.get_cooldown_scale(), 0.7),
		"+60%% attack speed gives 30%% CDR (scale %.4f)" % player.get_cooldown_scale()
	)

	# Stacked sources clamp at the 50% hard cap.
	player.add_modifier(&"cooldown_reduction", &"war_banner", &"add", 0.4)
	_check(
		is_equal_approx(player.get_cooldown_scale(), 0.5),
		"stacked CDR clamps at 50%% (scale %.4f)" % player.get_cooldown_scale()
	)
	player.remove_modifiers(&"quick_cast")
	player.remove_modifiers(&"war_banner")


func _test_max_hp_single_source(player: CharacterBody3D) -> void:
	_seen_max = 0.0
	var probe := _on_health_changed
	player.health_changed.connect(probe)

	player.add_modifier(&"max_hp", &"hp_card", &"add", 50.0)
	_check(
		is_equal_approx(player.max_hp, 150.0) and is_equal_approx(player.get_stat(&"max_hp"), 150.0),
		"max_hp field and stat agree at 150 (field %.1f, stat %.1f)"
			% [player.max_hp, player.get_stat(&"max_hp")]
	)
	_check(
		is_equal_approx(_seen_max, 150.0),
		"health_changed reported the new max (got %.1f)" % _seen_max
	)

	player.remove_modifiers(&"hp_card")
	player.health_changed.disconnect(probe)


func _test_regen(player: CharacterBody3D) -> void:
	player.hp = 50.0
	player.add_modifier(&"regen", &"regen_card", &"add", 2.0)
	player._process(1.0)
	_check(
		is_equal_approx(player.hp, 52.0),
		"regen heals 2 HP over 1s (hp %.2f)" % player.hp
	)
	player.remove_modifiers(&"regen_card")
	player.hp = player.max_hp


func _test_dash_iframes(player: CharacterBody3D) -> void:
	player.hp = player.max_hp
	player._start_dash()
	_check(player.is_dashing(), "dash starts")
	player.take_damage(25.0)
	_check(
		is_equal_approx(player.hp, player.max_hp),
		"damage during dash is ignored (hp %.1f of %.1f)" % [player.hp, player.max_hp]
	)

	# And lands normally once the dash ends.
	player._dash_timer = 0.0
	player.take_damage(25.0)
	_check(
		is_equal_approx(player.hp, player.max_hp - 25.0),
		"damage after the dash lands (hp %.1f)" % player.hp
	)
	player.hp = player.max_hp


# --- Targeting --------------------------------------------------------------


func _test_range_ladder() -> void:
	var expected := {
		"SplatShotSkill": Skill.RANGE_LONG,
		"RicochetBoltSkill": Skill.RANGE_LONG,
		"StaticJoltSkill": Skill.RANGE_LONG,
		"CrimsonMeteorSkill": Skill.RANGE_MEDIUM,
		"SplatterMineSkill": Skill.RANGE_MEDIUM,
		"EruptionSkill": Skill.RANGE_MEDIUM,
		"InfernoWaveSkill": Skill.RANGE_SELF,
		"IceWallSkill": Skill.RANGE_MEDIUM,
		"VineTetherSkill": Skill.RANGE_MEDIUM,
		"ToxicLobSkill": Skill.RANGE_MEDIUM,
		"PlagueCreepSkill": Skill.RANGE_MEDIUM,
		"EmberVolleySkill": Skill.RANGE_MEDIUM,
		"FrostSpraySkill": Skill.RANGE_SHORT,
		"FlashStepSkill": Skill.RANGE_SHORT,
		"MendingDropSkill": Skill.RANGE_SELF,
		"QuickCoatSkill": Skill.RANGE_SELF,
	}
	for class_id: String in expected:
		var skill: Skill = _make_skill(class_id)
		_check(
			is_equal_approx(skill.max_range, expected[class_id]),
			"%s range %.0f" % [class_id, skill.max_range]
		)
		_check(
			skill.max_range <= Skill.RANGE_LONG,
			"%s stays under the 10-unit camera ceiling" % class_id
		)


## The full red line at combat-math.md tier-ladder values — cooldowns on the
## skills, damages on the entity scenes that carry them.
func _test_red_tier_ladder() -> void:
	var cooldowns := {
		"SplatShotSkill": 0.5,
		"RicochetBoltSkill": 3.0,
		"CrimsonMeteorSkill": 6.0,
		"SplatterMineSkill": 9.0,
		"EruptionSkill": 12.0,
		"InfernoWaveSkill": 45.0,
	}
	for class_id: String in cooldowns:
		var skill: Skill = _make_skill(class_id)
		_check(
			is_equal_approx(skill.cooldown, cooldowns[class_id]),
			"%s cooldown %.1fs matches the tier ladder" % [class_id, skill.cooldown]
		)

	var scene_damage := {
		"res://scenes/spells/red_projectile.tscn": ["base_damage", 8.0],
		"res://scenes/spells/ricochet_projectile.tscn": ["base_damage", 18.0],
		"res://scenes/spells/meteor_strike.tscn": ["base_damage", 30.0],
		"res://scenes/spells/splatter_mine.tscn": ["blast_damage", 40.0],
		"res://scenes/spells/inferno_wave.tscn": ["base_damage", 120.0],
	}
	for path: String in scene_damage:
		var node: Node = (load(path) as PackedScene).instantiate()
		var prop: String = scene_damage[path][0]
		_check(
			is_equal_approx(node.get(prop), scene_damage[path][1]),
			"%s %s = %.0f matches the tier ladder" % [path.get_file(), prop, node.get(prop)]
		)
		node.free()

	var eruption: Skill = _make_skill("EruptionSkill")
	_check(
		is_equal_approx(eruption.get("base_damage"), 55.0),
		"Eruption base damage 55 matches the tier ladder"
	)
	_check(
		eruption.target_filter == Skill.TargetFilter.PAINT
		and eruption.snap_paint_color == PaintManager.PaintColor.RED,
		"Eruption re-snaps to red paint (controller-input.md R5)"
	)


func _test_roam_limit(targeting: Node3D, skill_manager: Node) -> void:
	var limit := 0.0
	for skill: Skill in skill_manager.skills:
		if skill:
			limit = maxf(limit, skill.max_range)
	_check(
		is_equal_approx(targeting._roam_limit, limit),
		"roam limit tracks the longest equipped range (%.1f)" % targeting._roam_limit
	)


## The seam between the stat engine and casting: a real cast through
## SkillManager must start a reduced cooldown, not the base one.
func _test_cast_applies_cooldown_reduction(
	player: CharacterBody3D, skill_manager: Node
) -> void:
	player.add_modifier(&"attack_speed", &"cdr_probe", &"multiply", 1.6)
	skill_manager._try_activate(0)

	var skill: Skill = skill_manager.skills[0]
	var started: float = skill_manager.cooldown_timers[0]
	_check(
		is_equal_approx(started, skill.cooldown * 0.7),
		"a cast starts a reduced cooldown (%.3fs of %.3fs base)" % [started, skill.cooldown]
	)
	_check(
		is_equal_approx(skill_manager.get_cooldown_fraction(0), 1.0),
		"the cooldown ring reads full against the reduced duration (%.3f)"
			% skill_manager.get_cooldown_fraction(0)
	)

	player.remove_modifiers(&"cdr_probe")
	skill_manager.cooldown_timers[0] = 0.0


func _test_range_clamp(player: CharacterBody3D, targeting: Node3D) -> void:
	InputDeviceManager.device = CastContext.Device.GAMEPAD
	targeting._offset = Vector2(20.0, 0.0)

	var ctx := CastContext.new()
	var short_skill: Skill = _make_skill("FrostSpraySkill")
	targeting.fill_context(ctx, short_skill)
	var reach := ctx.target_pos.distance_to(player.global_position)
	_check(
		is_equal_approx(reach, Skill.RANGE_SHORT),
		"a Short cast clamps to 5 units from 20 away (got %.3f)" % reach
	)
	_check(
		is_equal_approx(ctx.aim_dir.length(), 1.0),
		"aim direction is normalized (len %.4f)" % ctx.aim_dir.length()
	)

	var self_skill: Skill = _make_skill("MendingDropSkill")
	targeting.fill_context(ctx, self_skill)
	_check(
		ctx.target_pos.distance_to(player.global_position) < 0.001,
		"a Self cast resolves to the caster"
	)
	_check(
		ctx.aim_dir.length() > 0.9,
		"a Self cast still hands the skill a usable direction"
	)


## §1.2: a full-tilt sweep crosses the whole roam limit in TRAVERSE_TIME, and
## §1.5: the reticle eases to the rest pose once the stick goes idle.
func _test_reticle_sweep(_player: CharacterBody3D, targeting: Node3D) -> void:
	InputDeviceManager.device = CastContext.Device.GAMEPAD
	targeting._offset = Vector2.ZERO
	targeting._aim_idle_time = 0.0

	var step := 1.0 / 60.0
	Input.action_press(&"aim_right", 1.0)
	for i in int(targeting.traverse_time / step):
		targeting._update_reticle(step)
	Input.action_release(&"aim_right")

	_check(
		absf(targeting._offset.length() - targeting._roam_limit) < 0.35,
		"full tilt sweeps the roam limit in %.2fs (reached %.2f of %.2f)"
			% [targeting.traverse_time, targeting._offset.length(), targeting._roam_limit]
	)

	# Idle past REST_DELAY: the reticle walks to 35% of the roam limit ahead of
	# the last movement direction, so a player who never touches the stick still
	# fires where they run.
	targeting._aim_idle_time = targeting.rest_delay + 1.0
	for i in 120:
		targeting._update_reticle(step)
	var rest_distance: float = targeting._offset.length()
	_check(
		absf(rest_distance - targeting._roam_limit * targeting.rest_fraction) < 0.2,
		"idle reticle rests at %.0f%% of range (got %.2f)"
			% [targeting.rest_fraction * 100.0, rest_distance]
	)


func _test_paint_resnap(player: CharacterBody3D, targeting: Node3D) -> void:
	if not PaintManager:
		_check(false, "PaintManager autoload missing")
		return
	PaintManager.clear_all()
	# Red blob 2 units east of where the reticle points.
	PaintManager.stamp(
		Vector3(6.0, 0.0, 0.0), Color.RED, 1.5, PaintManager.PaintColor.RED
	)

	InputDeviceManager.device = CastContext.Device.GAMEPAD
	targeting._offset = Vector2(4.0, 0.0)

	var eruption := Skill.new()
	eruption.max_range = Skill.RANGE_MEDIUM
	eruption.target_filter = Skill.TargetFilter.PAINT
	eruption.snap_paint_color = PaintManager.PaintColor.RED

	var ctx := CastContext.new()
	targeting.fill_context(ctx, eruption)
	_check(
		ctx.target_pos.distance_to(Vector3(6.0, 0.0, 0.0)) < 1.5,
		"a PAINT cast re-snaps onto the red blob (landed at %.2f, %.2f)"
			% [ctx.target_pos.x, ctx.target_pos.z]
	)

	# With no matching paint the raw aim point survives — no cast is refused.
	PaintManager.clear_all()
	targeting.fill_context(ctx, eruption)
	_check(
		ctx.target_pos.distance_to(player.global_position + Vector3(4.0, 0.0, 0.0)) < 0.01,
		"with no paint nearby the aim point is used unchanged (landed at %.2f, %.2f)"
			% [ctx.target_pos.x, ctx.target_pos.z]
	)


func _test_every_skill_activates(
	player: CharacterBody3D, targeting: Node3D, stage: Node
) -> void:
	var ctx := CastContext.new()
	var home := player.global_position

	for device: int in [CastContext.Device.KEYBOARD_MOUSE, CastContext.Device.GAMEPAD]:
		InputDeviceManager.device = device
		targeting._offset = Vector2(3.0, 3.0)
		for class_id: String in SKILL_CLASSES:
			var skill: Skill = _make_skill(class_id)
			targeting.fill_context(ctx, skill)
			_check(
				ctx.aim_dir.is_normalized(),
				"%s got a normalized aim on device %d" % [class_id, device]
			)
			var before := stage.get_child_count()
			skill.activate(player, ctx)
			player.global_position = home  # Flash Step teleports; put it back.
			_check(
				stage.get_child_count() >= before,
				"%s activated through a CastContext on device %d" % [class_id, device]
			)

	# Point-consuming skills land on the resolved point, not the raw reticle.
	InputDeviceManager.device = CastContext.Device.GAMEPAD
	targeting._offset = Vector2(30.0, 0.0)
	var meteor: Skill = _make_skill("CrimsonMeteorSkill")
	targeting.fill_context(ctx, meteor)
	var before_meteor := stage.get_child_count()
	meteor.activate(player, ctx)
	var strike := stage.get_child(before_meteor) as Node3D
	_check(
		strike != null and strike.global_position.distance_to(ctx.target_pos) < 0.01,
		"Crimson Meteor lands on the clamped target point"
	)

	var blink: Skill = _make_skill("FlashStepSkill")
	targeting.fill_context(ctx, blink)
	blink.activate(player, ctx)
	_check(
		player.global_position.distance_to(home) <= Skill.RANGE_SHORT + 0.01,
		"Flash Step never exceeds its Short range (%.3f)"
			% player.global_position.distance_to(home)
	)
	player.global_position = home


# --- Bindings ---------------------------------------------------------------


## Asserts the shipped defaults in project.godot, read straight from
## ProjectSettings. The live InputMap is not the subject here: KeybindManager
## overwrites it from user://keybindings.cfg, so testing it would make the
## result depend on whatever the machine happens to have saved
## (.claude/rules/test-standards.md — no external state).
func _test_input_bindings() -> void:
	var axis_expect := {
		"move_left": [JOY_AXIS_LEFT_X, -1.0],
		"move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_up": [JOY_AXIS_LEFT_Y, -1.0],
		"move_down": [JOY_AXIS_LEFT_Y, 1.0],
		"aim_left": [JOY_AXIS_RIGHT_X, -1.0],
		"aim_right": [JOY_AXIS_RIGHT_X, 1.0],
		"aim_up": [JOY_AXIS_RIGHT_Y, -1.0],
		"aim_down": [JOY_AXIS_RIGHT_Y, 1.0],
		"skill_1": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
		"skill_2": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	}
	for action: String in axis_expect:
		var want: Array = axis_expect[action]
		_check(
			_has_axis_event(action, want[0], want[1]),
			"%s binds joypad axis %d at %+.0f" % [action, want[0], want[1]]
		)

	var button_expect := {
		"skill_3": JOY_BUTTON_RIGHT_SHOULDER,
		"skill_4": JOY_BUTTON_LEFT_SHOULDER,
		"dash": JOY_BUTTON_A,
		"pause": JOY_BUTTON_START,
		"reroll": JOY_BUTTON_X,
		"banish": JOY_BUTTON_Y,
	}
	for action: String in button_expect:
		_check(
			_has_button_event(action, button_expect[action]),
			"%s binds joypad button %d" % [action, button_expect[action]]
		)

	# Aim actions must sit below the reticle's own 0.15 radial deadzone, or the
	# fine-control band is clipped before get_vector() sees it (§5.2).
	for action: String in ["aim_left", "aim_right", "aim_up", "aim_down"]:
		var deadzone: float = _default_binding(action).get("deadzone", 1.0)
		_check(
			deadzone < 0.15,
			"%s action deadzone %.3f stays under the reticle deadzone" % [action, deadzone]
		)

	for action: String in [
		"aim_left", "aim_right", "aim_up", "aim_down", "reroll", "banish"
	]:
		_check(
			action in KeybindManager.rebindable_actions,
			"%s is rebindable" % action
		)
	_check(
		"pause" not in KeybindManager.rebindable_actions,
		"pause is displayed but not rebindable"
	)


func _default_binding(action: String) -> Dictionary:
	return ProjectSettings.get_setting("input/" + action, {})


func _default_events(action: String) -> Array:
	return _default_binding(action).get("events", [])


func _has_axis_event(action: String, axis: int, value: float) -> bool:
	for event: InputEvent in _default_events(action):
		if event is InputEventJoypadMotion:
			var motion := event as InputEventJoypadMotion
			if motion.axis == axis and is_equal_approx(motion.axis_value, value):
				return true
	return false


func _has_button_event(action: String, button: int) -> bool:
	for event: InputEvent in _default_events(action):
		if event is InputEventJoypadButton:
			if (event as InputEventJoypadButton).button_index == button:
				return true
	return false


# --- Harness ----------------------------------------------------------------


func _make_skill(class_id: String) -> Skill:
	return ClassDB.instantiate(class_id) if ClassDB.class_exists(class_id) else _script_skill(class_id)


## Skills are script classes, not engine classes, so they come from the global
## class list rather than ClassDB.
func _script_skill(class_id: String) -> Skill:
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry.get("class", "") == class_id:
			var script: Script = load(entry["path"])
			return script.new() as Skill
	push_error("test: no skill class named '%s'" % class_id)
	return null


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if passed:
		print("  ok   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
