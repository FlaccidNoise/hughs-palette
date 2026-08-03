class_name BaseEnemy
extends CharacterBody3D

## A corrupted townsperson: hostile until the player paints the corruption out
## of them, then a grateful NPC who thanks the player and leaves.
## Implements docs/enemy-design.md — "Enemy Lifecycle", "Color as Health Bar",
## and the locked 2026-08-02 decisions on non-interactivity and ceremony density.
##
## Lifecycle states and the only legal moves between them (LIFECYCLE_TRANSITIONS):
##   CORRUPTED -> AWAKENING   restoration hits 100%; hostility ends the same frame,
##                            Thanks drop here (docs/thanks-system.md "Drop Timing")
##   AWAKENING -> GRATITUDE   the stagger is over
##   GRATITUDE -> DEPARTING   the thanks emote is over
##   DEPARTING -> freed       off the arena edge, or the safety timeout
##
## From AWAKENING onward the townsperson is fully non-interactive: no collision
## layer or mask, no contact damage, immune to every source. That is what makes
## an uncapped number of simultaneous ceremonies safe.
##
## Subclasses implement _process_hostile(); the base owns _physics_process and
## calls it only while CORRUPTED, so a restored NPC cannot run hostile code.
##
## Tuning: data/enemy_lifecycle.json. Combat stats (max_hp, contact_damage,
## speeds) stay as scene exports because WaveManager scales them at spawn.

@export var max_hp: float = 20.0
@export var contact_damage: float = 10.0
## Key into data/enemy_lifecycle.json "enemies" — decides the Thanks payout.
@export var enemy_id: StringName = &"blob"

enum Lifecycle { CORRUPTED, AWAKENING, GRATITUDE, DEPARTING }

## The transition table. _set_lifecycle() refuses anything not listed here, so
## no code path can reach an invalid state (.claude/rules/gameplay-code.md).
const LIFECYCLE_TRANSITIONS := {
	Lifecycle.CORRUPTED: [Lifecycle.AWAKENING],
	Lifecycle.AWAKENING: [Lifecycle.GRATITUDE],
	Lifecycle.GRATITUDE: [Lifecycle.DEPARTING],
	Lifecycle.DEPARTING: [],
}

## Distance at which a departing NPC counts as off the edge and despawns.
const ARRIVAL_EPSILON := 0.5

var hp: float
var lifecycle: Lifecycle = Lifecycle.CORRUPTED
var _target: CharacterBody3D
## True once hostility has ended. Kept alongside `lifecycle` because Megablob
## runs its own boss state machine on top of this class and writes this flag.
var _dying: bool = false
var _flash_tween: Tween
var _paint_speed_multiplier: float = 1.0
var _paint_dot_timer: float = 0.0
## Bosses set this to 0.1 while channeling: ground-paint ticks are 90%
## reduced during channels, direct hits stay full (combat-math.md channel rule).
var channel_paint_resistance: float = 1.0
var _direct_slow_timer: float = 0.0
var _direct_dot_timer: float = 0.0
var _tick_feedback_timer: float = 0.0

# Restoration visuals — the enemy's color IS its health bar, so every hit has
# to read on the body itself (docs/enemy-design.md "Color as Health Bar").
var _cfg: Dictionary = {}
var _mesh: MeshInstance3D
var _material: StandardMaterial3D
var _restored_color: Color = Color.WHITE
var _corrupted_color: Color = Color.WHITE
var _mesh_home_y: float = 0.0

var _state_time: float = 0.0
var _departure_target: Vector3 = Vector3.ZERO

## Resolved once per scene: every enemy departs toward the same arena edges.
static var _arena: Arena = null

# Paint debuff constants
const BLUE_SLOW_MULTIPLIER := 0.5
## Slows never take an enemy below this fraction of its speed, whatever the
## sources (docs/combat-math.md stacking rules). Clamped once, where the
## multiplier is finalised, so every subclass that reads
## _paint_speed_multiplier gets the floor for free.
const SLOW_FLOOR := 0.35
const PURPLE_DOT_DPS := 3.0
const RED_DOT_DPS := 5.0
const PAINT_SAMPLE_INTERVAL := 0.2
## Continuous damage (paint ticks, DoTs) coalesces its flash/burst/SFX to this
## interval. A 60Hz tick source must never fire 60Hz feedback — that was the
## owner's "janky particles/audio every tick" (playtest round 3).
const TICK_FEEDBACK_INTERVAL := 0.4

# Direct projectile debuffs
const DIRECT_SLOW_DURATION := 3.0
const DIRECT_DOT_DURATION := 5.0
const DIRECT_DOT_DPS := 3.0

# Impact feel (spell-system-design.md "Game Feel Escalation", damage-anchored
# to the combat-math.md tier ladder)
## Damage at which the impact burst reaches full size (T4 base).
const FEEL_ANCHOR_DAMAGE := 40.0
## Hits at or past T3 base damage earn a micro hit-stop.
const HIT_STOP_DAMAGE := 30.0

## Fired the frame restoration completes, before the gratitude emote plays.
signal enemy_restored(enemy: CharacterBody3D)
## Every accepted lifecycle move, for debugging and for tests.
signal lifecycle_changed(from: Lifecycle, to: Lifecycle)


func _ready() -> void:
	hp = max_hp
	_cfg = GameData.enemy_lifecycle()
	add_to_group("enemies")
	_setup_restoration_material()
	_find_player()
	_on_ready()


## Override in subclasses for additional init.
func _on_ready() -> void:
	pass


## Hostile behaviour for the CORRUPTED state. The base class calls this only
## while corrupted, with a live _target and paint debuffs already sampled.
func _process_hostile(_delta: float) -> void:
	pass


func _find_player() -> void:
	await get_tree().process_frame
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_target = players[0] as CharacterBody3D


func _physics_process(delta: float) -> void:
	match lifecycle:
		Lifecycle.CORRUPTED:
			if not _target or not is_instance_valid(_target):
				return
			_check_paint_debuffs(delta)
			_process_hostile(delta)
		Lifecycle.AWAKENING:
			_process_awakening(delta)
		Lifecycle.GRATITUDE:
			_process_gratitude(delta)
		Lifecycle.DEPARTING:
			_process_departing(delta)


# --- Damage and restoration -------------------------------------------------


func take_damage(amount: float) -> void:
	# Restoration is one-way: once the townsperson wakes up nothing can touch
	# them again, including a stray projectile already in the air
	# (docs/enemy-design.md, re-corruption is not possible).
	if lifecycle != Lifecycle.CORRUPTED:
		return
	hp -= amount
	_apply_restoration_visual()
	_flash_hit()
	# Impact burst in the tint the body just gained — the hit must read on the
	# enemy, not only on the ground (M1 gate feedback). Burst, shake and
	# hit-stop all scale with what the hit did, anchored to the tier damage
	# ladder (combat-math.md T1 8 → T4 40; spell-system-design.md Game Feel).
	# Floor 0.3: shake and hit-stop stay damage-anchored (T1 = none), but the
	# burst itself must stay visible at T1's 8 damage — scaling it toward zero
	# made bread-and-butter hits invisible (owner playtest round 4).
	var feel := clampf(amount / FEEL_ANCHOR_DAMAGE, 0.3, 1.0)
	ImpactVFX.burst(
		get_parent(), global_position + Vector3(0, 0.6, 0), get_restoration_tint(),
		8 + int(feel * 16.0), 0.8 + feel
	)
	ImpactFeel.hit_shake(amount)
	if amount >= HIT_STOP_DAMAGE:
		ImpactFeel.hit_stop(self)
	if _mesh and lifecycle == Lifecycle.CORRUPTED:
		var pop := create_tween()
		pop.tween_property(_mesh, "scale", Vector3.ONE * 1.14, 0.05)
		pop.tween_property(_mesh, "scale", Vector3.ONE, 0.08)
	if AudioManager:
		AudioManager.play_sfx("enemy_hit", global_position)
	if hp <= 0.0:
		_begin_awakening()


## Damage from continuous sources — paint ticks and DoTs. Same restoration math
## as take_damage, but the per-hit feedback (flash, burst, pop, SFX) coalesces
## onto TICK_FEEDBACK_INTERVAL instead of firing per call, so a per-frame tick
## cannot spam particles or audio.
func take_tick_damage(amount: float) -> void:
	if lifecycle != Lifecycle.CORRUPTED:
		return
	hp -= amount
	_apply_restoration_visual()
	if _tick_feedback_timer <= 0.0:
		_tick_feedback_timer = TICK_FEEDBACK_INTERVAL
		_flash_hit()
		ImpactVFX.burst(get_parent(), global_position + Vector3(0, 0.6, 0), get_restoration_tint(), 4, 0.5)
		if AudioManager:
			AudioManager.play_sfx("enemy_hit", global_position)
	if hp <= 0.0:
		_begin_awakening()


## How far along the rescue this townsperson is: 0.0 fully corrupted,
## 1.0 fully restored.
func get_restoration() -> float:
	if max_hp <= 0.0:
		return 1.0
	return clampf(1.0 - hp / max_hp, 0.0, 1.0)


## The body colour for the current restoration level: grey at 0, the scene's
## own albedo at 1.
func get_restoration_tint() -> Color:
	return _corrupted_color.lerp(_restored_color, get_restoration())


func apply_slow() -> void:
	_direct_slow_timer = DIRECT_SLOW_DURATION


func apply_dot() -> void:
	_direct_dot_timer = DIRECT_DOT_DURATION


func _check_paint_debuffs(delta: float) -> void:
	if _tick_feedback_timer > 0.0:
		_tick_feedback_timer -= delta
	_sample_debuff_sources(delta)
	# The one place a slow is finalised, so the floor binds no matter which
	# source set it.
	_paint_speed_multiplier = maxf(_paint_speed_multiplier, SLOW_FLOOR)


func _sample_debuff_sources(delta: float) -> void:
	_paint_speed_multiplier = 1.0

	# Direct projectile slow
	if _direct_slow_timer > 0.0:
		_direct_slow_timer -= delta
		_paint_speed_multiplier = BLUE_SLOW_MULTIPLIER

	# Direct projectile DoT
	if _direct_dot_timer > 0.0:
		_direct_dot_timer -= delta
		take_tick_damage(DIRECT_DOT_DPS * delta)

	if not PaintManager:
		return

	var cell := PaintManager.get_cell_raw(global_position)
	# Corruption inverts who the paint targets, so corrupted cells hit the
	# player instead of the enemy standing in them (docs/combat-math.md).
	if cell & PaintManager.CELL_CORRUPTED:
		return

	match cell & PaintManager.CELL_COLOR_MASK:
		PaintManager.PaintColor.BLUE:
			_paint_speed_multiplier = BLUE_SLOW_MULTIPLIER
		PaintManager.PaintColor.PURPLE:
			_paint_dot_timer -= delta
			if _paint_dot_timer <= 0.0:
				take_tick_damage(PURPLE_DOT_DPS * PAINT_SAMPLE_INTERVAL * channel_paint_resistance)
				_paint_dot_timer = PAINT_SAMPLE_INTERVAL
		PaintManager.PaintColor.RED:
			_paint_dot_timer -= delta
			if _paint_dot_timer <= 0.0:
				take_tick_damage(RED_DOT_DPS * PAINT_SAMPLE_INTERVAL * channel_paint_resistance)
				_paint_dot_timer = PAINT_SAMPLE_INTERVAL


# --- Lifecycle --------------------------------------------------------------


func _set_lifecycle(next: Lifecycle) -> void:
	if next == lifecycle:
		return
	var allowed: Array = LIFECYCLE_TRANSITIONS[lifecycle]
	if next not in allowed:
		var legal := PackedStringArray()
		for state: Lifecycle in allowed:
			legal.append(Lifecycle.keys()[state])
		push_error(
			"BaseEnemy(%s): illegal lifecycle move %s -> %s. Legal from %s: [%s]"
				% [
					name,
					Lifecycle.keys()[lifecycle],
					Lifecycle.keys()[next],
					Lifecycle.keys()[lifecycle],
					", ".join(legal),
				]
		)
		return
	var previous := lifecycle
	lifecycle = next
	# 25 enemies can transition in one frame, so the log is verbose-only
	# (.claude/rules/ai-code.md wants transitions traceable, not spammed).
	if OS.is_stdout_verbose():
		print(
			"[lifecycle] %s: %s -> %s"
				% [name, Lifecycle.keys()[previous], Lifecycle.keys()[next]]
		)
	lifecycle_changed.emit(previous, next)


## 100% restoration. Hostility stops on this frame and the Thanks drop happens
## here, not after the emote (docs/thanks-system.md "Drop Timing").
func _begin_awakening() -> void:
	hp = 0.0
	_apply_restoration_visual()
	_set_lifecycle(Lifecycle.AWAKENING)
	_dying = true
	_state_time = 0.0
	velocity = Vector3.ZERO
	remove_from_group("enemies")
	_make_non_interactive()
	# The rescue moment must be unmissable in a horde: a big burst in the
	# townsperson's true color, a shake and a micro-freeze
	# (docs/enemy-design.md phase 3, spell-system-design.md Game Feel).
	ImpactVFX.burst(get_parent(), global_position + Vector3(0, 0.8, 0), _restored_color, 26, 1.8)
	ImpactFeel.shake(0.3)
	ImpactFeel.hit_stop(self, 0.06)
	enemy_restored.emit(self)
	_drop_thanks()
	if AudioManager:
		AudioManager.play_sfx("enemy_restored", global_position)


## Restored townspeople walk through enemies, the player, and projectiles, and
## take nothing (locked 2026-08-02). Clearing the layer also hides them from
## every Area3D — spells and the player's contact area stop seeing them.
func _make_non_interactive() -> void:
	collision_layer = 0
	collision_mask = 0
	contact_damage = 0.0
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred(&"disabled", true)


func _drop_thanks() -> void:
	if not ThanksOrbPool:
		return
	var count := _thanks_value()
	var spread := float(_cfg.get("thanks_drop_spread", 0.4))
	for i in count:
		var angle := TAU * float(i) / float(maxi(count, 1))
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * spread
		ThanksOrbPool.spawn_orb(global_position + offset)


## Thanks dropped by this enemy type — canon in docs/combat-math.md.
func _thanks_value() -> int:
	var enemies: Dictionary = _cfg.get("enemies", {})
	var entry: Dictionary = enemies.get(String(enemy_id), {})
	if entry.is_empty():
		push_warning(
			"BaseEnemy(%s): no '%s' entry in data/enemy_lifecycle.json — "
			% [name, enemy_id]
			+ "add one with a \"thanks\" value; dropping 1 for now"
		)
		return 1
	return int(entry.get("thanks", 1))


## Stagger: they stop dead and shake off the corruption before they can see
## where they are (docs/enemy-design.md phase 3). The body blazes far past
## its normal glow for the whole stagger — the one white-hot look in the
## game, so "invulnerable, stop shooting it" reads at a glance (owner
## playtest round 3: states were indistinguishable).
func _process_awakening(delta: float) -> void:
	_state_time += delta
	velocity = Vector3.ZERO
	var duration := float(_cfg.get("awakening_duration", 0.5))
	var settle := 1.0 - clampf(_state_time / maxf(duration, 0.01), 0.0, 1.0)
	if _mesh:
		_mesh.rotation.z = (
			sin(_state_time * float(_cfg.get("awakening_shake_speed", 34.0)))
			* float(_cfg.get("awakening_shake_angle", 0.22))
			* settle
		)
	if _material:
		var blaze := float(_cfg.get("awakening_blaze_energy", 2.5))
		var rest := float(_cfg.get("restored_emission_energy", 0.55))
		_material.emission_energy_multiplier = lerpf(rest, blaze, settle)
	if _state_time >= duration:
		_enter_gratitude()


func _enter_gratitude() -> void:
	_set_lifecycle(Lifecycle.GRATITUDE)
	_state_time = 0.0
	# Subclass attack animations tween the mesh; clear their leftovers so the
	# emote starts from a neutral pose.
	if _mesh:
		_mesh.scale = Vector3.ONE
		_mesh.rotation = Vector3.ZERO
		_mesh.position.y = _mesh_home_y
	_face_player()


## Placeholder emote: face the player and bob with a scale pulse. Swapped for a
## real wave/bow animation when rigged models land (docs/enemy-design.md
## phase 4).
func _process_gratitude(delta: float) -> void:
	_state_time += delta
	velocity = Vector3.ZERO
	_face_player()
	if _mesh:
		var wave := absf(sin(_state_time * float(_cfg.get("gratitude_bob_speed", 7.0))))
		_mesh.position.y = _mesh_home_y + wave * float(_cfg.get("gratitude_bob_height", 0.3))
		var pulse := 1.0 + wave * (float(_cfg.get("gratitude_pulse_scale", 1.2)) - 1.0)
		_mesh.scale = Vector3.ONE * pulse
	if _state_time >= float(_cfg.get("gratitude_duration", 1.2)):
		_enter_departing()


func _enter_departing() -> void:
	_set_lifecycle(Lifecycle.DEPARTING)
	_state_time = 0.0
	_departure_target = _nearest_edge_point()
	if _mesh:
		_mesh.scale = Vector3.ONE
		_mesh.position.y = _mesh_home_y


## They run for the nearest edge and despawn off it. Movement integrates the
## position directly instead of move_and_slide: a departing NPC walks through
## anything in the way, arena walls included.
func _process_departing(delta: float) -> void:
	_state_time += delta
	var to_edge := _departure_target - global_position
	to_edge.y = 0.0

	if to_edge.length() <= ARRIVAL_EPSILON:
		queue_free()
		return
	# Safety net: nothing may leak a node if the edge becomes unreachable.
	if _state_time >= float(_cfg.get("departure_timeout", 12.0)):
		queue_free()
		return

	var direction := to_edge.normalized()
	if _mesh:
		_mesh.rotation.y = atan2(direction.x, direction.z)
		# Skip-hop on the way out: no combat state bounces like this, so a
		# leaving NPC never reads as a threat (owner playtest round 3).
		_mesh.position.y = (
			_mesh_home_y
			+ absf(sin(_state_time * float(_cfg.get("departure_skip_speed", 9.0))))
			* float(_cfg.get("departure_skip_height", 0.22))
		)
	global_position += direction * _departure_speed() * delta
	# Collision is off — never let a departing NPC sink below the floor.
	global_position.y = maxf(global_position.y, 0.0)


## Departing NPCs move at 1.2x player base speed — they are motivated
## (docs/combat-math.md "Speed canon").
func _departure_speed() -> float:
	var player_speed := float(_cfg.get("fallback_player_speed", 8.0))
	if _target and is_instance_valid(_target) and "move_speed" in _target:
		player_speed = _target.move_speed
	return player_speed * float(_cfg.get("departure_speed_ratio", 1.2))


## The point just outside the closest arena wall.
func _nearest_edge_point() -> Vector3:
	var bounds := _arena_bounds()
	var margin := float(_cfg.get("departure_margin", 4.0))
	var pos := global_position

	var to_min_x := pos.x - bounds.position.x
	var to_max_x := bounds.end.x - pos.x
	var to_min_z := pos.z - bounds.position.z
	var to_max_z := bounds.end.z - pos.z
	var nearest := minf(minf(to_min_x, to_max_x), minf(to_min_z, to_max_z))

	if is_equal_approx(nearest, to_min_x):
		return Vector3(bounds.position.x - margin, pos.y, pos.z)
	if is_equal_approx(nearest, to_max_x):
		return Vector3(bounds.end.x + margin, pos.y, pos.z)
	if is_equal_approx(nearest, to_min_z):
		return Vector3(pos.x, pos.y, bounds.position.z - margin)
	return Vector3(pos.x, pos.y, bounds.end.z + margin)


func _arena_bounds() -> AABB:
	if _arena and not is_instance_valid(_arena):
		_arena = null
	if not _arena:
		var scene := get_tree().current_scene
		if scene:
			for child in scene.get_children():
				if child is Arena:
					_arena = child as Arena
					break
	if _arena:
		return _arena.get_world_bounds()

	# No arena in the scene (tests, prototypes): fall back to a square centred
	# on the origin so departure still terminates.
	var half := float(_cfg.get("fallback_arena_half_extent", 25.0))
	return AABB(Vector3(-half, 0.0, -half), Vector3(half * 2.0, 3.0, half * 2.0))


func _face_player() -> void:
	if not _mesh or not _target or not is_instance_valid(_target):
		return
	var to_player := _target.global_position - global_position
	to_player.y = 0.0
	if to_player.length_squared() > 0.01:
		_mesh.rotation.y = atan2(to_player.x, to_player.z)


# --- Visuals ----------------------------------------------------------------


## Builds the per-instance material every restoration visual writes to. The
## scene's own albedo is the *restored* colour; the corrupted look is that
## colour drained of saturation and brightness.
func _setup_restoration_material() -> void:
	_mesh = _find_mesh()
	if not _mesh:
		return
	_mesh_home_y = _mesh.position.y

	var base_material := _mesh.get_active_material(0) as StandardMaterial3D
	if not base_material:
		return

	_restored_color = base_material.albedo_color
	_corrupted_color = _restored_color
	_corrupted_color.s *= float(_cfg.get("corrupted_saturation", 0.12))
	_corrupted_color.v *= float(_cfg.get("corrupted_value", 0.35))

	# Duplicate: the scene material is shared by every spawn of this enemy, so
	# tinting it in place would recolour the whole wave at once.
	_material = base_material.duplicate() as StandardMaterial3D
	_material.emission_enabled = true
	_material.emission = _restored_color
	_mesh.material_override = _material
	_apply_restoration_visual()


func _apply_restoration_visual() -> void:
	if not _material:
		return
	var progress := get_restoration()
	_material.albedo_color = get_restoration_tint()
	# The glow is what sells the last few hits: a nearly-restored townsperson
	# is already lighting up before the awakening plays.
	_material.emission_energy_multiplier = (
		progress * float(_cfg.get("restored_emission_energy", 0.55))
	)


## White pop on impact, easing back to whatever the new restoration level is.
func _flash_hit() -> void:
	if not _material:
		return
	# Kill any in-progress flash tween (handles rapid hits)
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	_material.albedo_color = Color.WHITE
	_flash_tween = create_tween()
	_flash_tween.tween_property(
		_material,
		"albedo_color",
		get_restoration_tint(),
		float(_cfg.get("hit_flash_duration", 0.15))
	)


func _find_mesh() -> MeshInstance3D:
	for child in get_children():
		if child is MeshInstance3D:
			return child
	return null
