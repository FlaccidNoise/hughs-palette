extends Node3D

## Headless assertions for the impact-feel pathway: trauma shake math, the
## accessibility screen_shake setting, damage-anchored shake scaling, and the
## headless hit-stop guard.
## Run: ~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless \
##          res://tests/test_impact_feel.tscn
## Runs as a scene because add_trauma reads the SaveManager autoload.
##
## Covers docs/spell-system-design.md "Game Feel Escalation" and the locked
## requirement that screen-shake is toggleable (photosensitivity).

var _failures := 0
var _checks := 0
var _rig: CameraRig


func _ready() -> void:
	_rig = CameraRig.new()
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	_rig.add_child(camera)
	add_child(_rig)

	_test_shake_setting_at_zero_blocks_all_trauma()
	_test_shake_setting_scales_trauma_proportionally()
	_test_shake_trauma_clamps_at_one()
	_test_shake_decays_to_zero_and_resets_offsets()
	_test_shake_hit_scaling_follows_the_damage_ladder()
	_test_shake_survives_a_missing_rig()
	_test_hit_stop_is_inert_headless()
	await _test_hit_stop_restores_an_external_time_scale()
	_test_burst_quads_stay_legible_at_gameplay_zoom()
	_test_projectile_contact_leaves_a_visible_pop()
	_test_t1_hit_burst_never_scales_to_invisible()

	print("")
	print("%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _set_shake_setting(value: int) -> void:
	SaveManager.set_setting("accessibility", "screen_shake", value)


func _test_shake_setting_at_zero_blocks_all_trauma() -> void:
	# Arrange: shake OFF — the photosensitivity toggle must actually bind.
	_set_shake_setting(0)
	_rig._trauma = 0.0

	# Act
	_rig.add_trauma(1.0)

	# Assert
	_check(
		is_equal_approx(_rig._trauma, 0.0),
		"screen_shake 0 blocks all trauma (%.2f)" % _rig._trauma
	)
	_set_shake_setting(100)


func _test_shake_setting_scales_trauma_proportionally() -> void:
	# Arrange
	_set_shake_setting(50)
	_rig._trauma = 0.0

	# Act
	_rig.add_trauma(0.6)

	# Assert
	_check(
		is_equal_approx(_rig._trauma, 0.3),
		"screen_shake 50 halves added trauma (%.2f)" % _rig._trauma
	)
	_set_shake_setting(100)


func _test_shake_trauma_clamps_at_one() -> void:
	# Arrange
	_rig._trauma = 0.0

	# Act: a burst of overlapping heavy hits.
	for i in 5:
		_rig.add_trauma(0.6)

	# Assert
	_check(
		is_equal_approx(_rig._trauma, 1.0),
		"stacked trauma clamps at 1.0 (%.2f)" % _rig._trauma
	)


func _test_shake_decays_to_zero_and_resets_offsets() -> void:
	# Arrange
	_rig._trauma = 1.0

	# Act: one step at full trauma displaces the frame...
	_rig._apply_shake(0.05)
	var displaced := _rig._camera.h_offset != 0.0 or _rig._camera.v_offset != 0.0
	# ...and stepping well past the decay time brings it home.
	for i in 30:
		_rig._apply_shake(0.05)

	# Assert
	_check(displaced, "full trauma visibly displaces the frame")
	_check(is_equal_approx(_rig._trauma, 0.0), "trauma decays to zero (%.2f)" % _rig._trauma)
	_check(
		_rig._camera.h_offset == 0.0 and _rig._camera.v_offset == 0.0,
		"a settled camera sits exactly at rest (%.3f, %.3f)"
			% [_rig._camera.h_offset, _rig._camera.v_offset]
	)


func _test_shake_hit_scaling_follows_the_damage_ladder() -> void:
	# Arrange/Act: T1 base damage (8) is below the shake floor — canon says
	# tier 1 shake is "None"; heavier hits shake more (Game Feel table).
	_rig._trauma = 0.0
	ImpactFeel.hit_shake(8.0)
	var after_t1 := _rig._trauma
	ImpactFeel.hit_shake(18.0)
	var after_t2 := _rig._trauma
	_rig._trauma = 0.0
	ImpactFeel.hit_shake(40.0)
	var after_t4 := _rig._trauma

	# Assert
	_check(is_equal_approx(after_t1, 0.0), "a T1 hit (8) shakes nothing (%.2f)" % after_t1)
	_check(after_t2 > 0.0, "a T2 hit (18) shakes a little (%.2f)" % after_t2)
	_check(after_t4 > after_t2, "a T4 hit (40) out-shakes a T2 (%.2f > %.2f)" % [after_t4, after_t2])


func _test_shake_survives_a_missing_rig() -> void:
	# Arrange: no live rig — menus, tests, and the frame after a scene swap.
	var kept := CameraRig.instance
	CameraRig.instance = null

	# Act (must simply not crash)
	ImpactFeel.shake(0.5)
	ImpactFeel.hit_shake(120.0)

	# Assert
	_check(true, "ImpactFeel without a camera rig is a safe no-op")
	CameraRig.instance = kept


func _test_hit_stop_is_inert_headless() -> void:
	# Arrange
	var before := Engine.time_scale

	# Act: headless runs must never freeze time — stepped-suite timings
	# depend on it.
	ImpactFeel.hit_stop(self, 0.5, 0.05)

	# Assert
	_check(
		Engine.time_scale == before,
		"hit_stop leaves time_scale alone headless (%.2f)" % Engine.time_scale
	)


func _test_hit_stop_restores_an_external_time_scale() -> void:
	# Arrange: an external system (devtools fast-forward) owns the scale.
	Engine.time_scale = 3.0

	# Act: freeze, overlap a second freeze, let the owning timer restore.
	# _hit_stop_apply bypasses only the headless guard.
	ImpactFeel._hit_stop_apply(self, 0.01, 0.05)
	ImpactFeel._hit_stop_apply(self, 0.01, 0.05)
	var frozen := Engine.time_scale
	await get_tree().create_timer(0.05, true, false, true).timeout

	# Assert
	_check(is_equal_approx(frozen, 0.05), "hit-stop freezes time (%.2f)" % frozen)
	_check(
		is_equal_approx(Engine.time_scale, 3.0),
		"the restore gives back the external scale, not 1.0 (%.2f)"
			% Engine.time_scale
	)
	Engine.time_scale = 1.0


func _test_burst_quads_stay_legible_at_gameplay_zoom() -> void:
	# Arrange/Act: the shared particle quad, as every burst renders it.
	var size: float = ImpactVFX._shared_mesh().size.x

	# Assert: >= 0.24 u ≈ 13 px at the ortho size-20 camera. 0.14 u rendered
	# ~7 px and every burst was invisible in play (playtest round 4).
	_check(size >= 0.24, "burst quads at least 0.24 u (%.2f)" % size)


func _test_projectile_contact_leaves_a_visible_pop() -> void:
	# Arrange: a red shot and a wall stand-in it just touched.
	var proj: Area3D = preload("res://scenes/spells/red_projectile.tscn").instantiate()
	add_child(proj)
	proj.global_position = Vector3(2.0, 0.5, 0.0)
	var wall := StaticBody3D.new()
	add_child(wall)
	var before := _burst_count()

	# Act
	proj._handle_hit(wall)

	# Assert: the shot's death spawned a burst node in the scene.
	_check(_burst_count() > before, "a stopped shot pops at the contact point")
	wall.queue_free()


func _test_t1_hit_burst_never_scales_to_invisible() -> void:
	# Arrange
	var enemy: Node3D = preload("res://scenes/enemies/blob_enemy.tscn").instantiate()
	add_child(enemy)
	var before := _burst_count()

	# Act: T1 Splat Shot damage (combat-math.md ladder bottom).
	enemy.take_damage(8.0)

	# Assert: the feel floor keeps the burst at readable strength.
	var pop := _newest_burst()
	_check(
		_burst_count() > before and pop != null and pop.amount >= 12,
		"a T1 hit (8) still bursts %d particles (>= 12)"
			% (pop.amount if pop else 0)
	)
	enemy.queue_free()


func _burst_count() -> int:
	var count := 0
	for child in get_children():
		if child is CPUParticles3D:
			count += 1
	return count


func _newest_burst() -> CPUParticles3D:
	var found: CPUParticles3D = null
	for child in get_children():
		if child is CPUParticles3D:
			found = child
	return found


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if passed:
		print("  ok   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
