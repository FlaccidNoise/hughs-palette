extends Node

## AudioManager — pooled SFX playback singleton.
##
## REGISTRATION REQUIRED: Add this script to Project Settings > Autoload as "AudioManager".
## Path: res://scripts/systems/audio_manager.gd
##
## Implements: docs/audio-design.md
## Pool: SFX_POOL_SIZE AudioStreamPlayer3D nodes, priority-aware allocation
## (docs/audio-design.md §3.9): a free slot is used first; if the pool is
## full, the lowest-priority currently-playing slot is stolen, but only if
## its priority is below the incoming sound's. A slot can never be stolen by
## a sound of equal or lower priority.
## Pitch: randomized ±5% per play call so repeated sounds don't feel robotic,
## unless `pitch_override` is given (required by the Thanks pickup cascade).
## Buses: gameplay SFX → "SFX" bus; non-positional events → "SFX" bus via AudioStreamPlayer.

const SFX_POOL_SIZE := 32
const PITCH_VARIANCE := 0.05

## Priority tiers from docs/audio-design.md §3.9. Higher steals lower.
enum Priority { LOW, MEDIUM, HIGH, CRITICAL }

## Maps sound name → priority tier. Unlisted sounds default to MEDIUM.
const SOUND_PRIORITY: Dictionary = {
	"player_hit": Priority.CRITICAL,
	"spell_cast_red": Priority.HIGH,
	"spell_cast_blue": Priority.HIGH,
	"spell_cast_green": Priority.HIGH,
	"spell_cast_yellow": Priority.HIGH,
	"spell_cast_purple": Priority.HIGH,
	"spell_cast_orange": Priority.HIGH,
	"spell_impact": Priority.HIGH,
	"enemy_hit": Priority.MEDIUM,
	"enemy_restored": Priority.MEDIUM,
	"paint_splat": Priority.LOW,
}

## Maps sound name → asset path. Kenney CC0 audio (docs/audio-design.md);
## color-family and impact character chosen per §3.3 and Appendix A.
const SOUND_PATHS: Dictionary = {
	"spell_cast_red":    "res://assets/audio/kenney_impact_sounds/Audio/impactWood_light_000.ogg",
	"spell_cast_blue":   "res://assets/audio/kenney_impact_sounds/Audio/impactGlass_light_000.ogg",
	"spell_cast_green":  "res://assets/audio/kenney_impact_sounds/Audio/impactSoft_medium_000.ogg",
	"spell_cast_yellow": "res://assets/audio/kenney_impact_sounds/Audio/impactMetal_light_000.ogg",
	"spell_cast_purple": "res://assets/audio/kenney_impact_sounds/Audio/impactSoft_heavy_000.ogg",
	"spell_cast_orange": "res://assets/audio/kenney_impact_sounds/Audio/impactMetal_medium_000.ogg",
	"spell_impact":      "res://assets/audio/kenney_impact_sounds/Audio/impactGeneric_light_000.ogg",
	"paint_splat":       "res://assets/audio/kenney_impact_sounds/Audio/impactSoft_heavy_002.ogg",
	"enemy_hit":         "res://assets/audio/kenney_impact_sounds/Audio/impactPunch_medium_000.ogg",
	"enemy_restored":    "res://assets/audio/kenney_interface_sounds/Audio/confirmation_001.ogg",
	"player_hit":        "res://assets/audio/kenney_impact_sounds/Audio/impactPunch_heavy_000.ogg",
	"ui_move":           "res://assets/audio/kenney_interface_sounds/Audio/scroll_001.ogg",
	"ui_confirm":        "res://assets/audio/kenney_interface_sounds/Audio/click_001.ogg",
	"ui_back":           "res://assets/audio/kenney_interface_sounds/Audio/back_001.ogg",
	"ui_denied":         "res://assets/audio/kenney_interface_sounds/Audio/error_001.ogg",
	"ui_tick":           "res://assets/audio/kenney_interface_sounds/Audio/tick_001.ogg",
	"ui_purchase":       "res://assets/audio/kenney_interface_sounds/Audio/confirmation_002.ogg",
}

## Maps sound name → AudioStream resource.
var _sounds: Dictionary = {}

## Pool for 3D positional SFX, plus the priority currently held by each slot.
var _sfx_pool: Array[AudioStreamPlayer3D] = []
var _slot_priority: Array[int] = []
var _pool_index: int = 0

## Single non-positional player for 2D/UI sounds.
var _player_2d: AudioStreamPlayer


func _ready() -> void:
	_create_sfx_pool()
	_register_sounds()


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Play a named sound effect at a world position.
## `pitch_override`, when >= 0, replaces the default ±5% pitch randomization —
## needed for musical sequences like the Thanks pickup cascade.
func play_sfx(sound_name: String, position: Vector3 = Vector3.ZERO, volume_db: float = 0.0, pitch_override: float = -1.0) -> void:
	var stream: AudioStream = _sounds.get(sound_name)
	if not stream:
		push_warning("AudioManager: unknown sound '%s'" % sound_name)
		return

	var priority: int = SOUND_PRIORITY.get(sound_name, Priority.MEDIUM)
	var slot_idx := _allocate_slot(priority)
	if slot_idx == -1:
		return  # Pool is full of equal-or-higher priority audio — drop this sound.

	var player := _sfx_pool[slot_idx]
	_slot_priority[slot_idx] = priority
	player.stop()
	player.stream = stream
	player.global_position = position
	player.volume_db = volume_db
	player.pitch_scale = pitch_override if pitch_override >= 0.0 else 1.0 + randf_range(-PITCH_VARIANCE, PITCH_VARIANCE)
	player.play()


## Play a non-positional sound effect (UI events, global notifications).
func play_sfx_2d(sound_name: String, volume_db: float = 0.0, pitch_override: float = -1.0) -> void:
	var stream: AudioStream = _sounds.get(sound_name)
	if not stream:
		push_warning("AudioManager: unknown sound '%s'" % sound_name)
		return

	_player_2d.stop()
	_player_2d.stream = stream
	_player_2d.volume_db = volume_db
	_player_2d.pitch_scale = pitch_override if pitch_override >= 0.0 else 1.0 + randf_range(-PITCH_VARIANCE, PITCH_VARIANCE)
	_player_2d.play()


## Returns true if `sound_name` is registered and can be played.
func has_sound(sound_name: String) -> bool:
	return _sounds.has(sound_name)


## Finds a pool slot for `priority`: a free slot first, round-robin for even
## wear; failing that, the lowest-priority playing slot below `priority`.
## Returns -1 if every slot holds equal-or-higher priority audio.
func _allocate_slot(priority: int) -> int:
	for i in SFX_POOL_SIZE:
		var idx := (_pool_index + i) % SFX_POOL_SIZE
		if not _sfx_pool[idx].playing:
			_pool_index = (idx + 1) % SFX_POOL_SIZE
			return idx

	var steal_idx := -1
	var steal_priority := Priority.CRITICAL + 1
	for i in SFX_POOL_SIZE:
		if _slot_priority[i] < priority and _slot_priority[i] < steal_priority:
			steal_priority = _slot_priority[i]
			steal_idx = i

	if steal_idx != -1:
		_pool_index = (steal_idx + 1) % SFX_POOL_SIZE
	return steal_idx


## Set volume for a named audio bus (0.0 = full volume, -80.0 = silence).
func set_bus_volume(bus_name: String, volume_db: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, volume_db)


## Mute or unmute a named audio bus.
func set_bus_mute(bus_name: String, muted: bool) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_mute(idx, muted)


# ---------------------------------------------------------------------------
# Pool setup
# ---------------------------------------------------------------------------

func _create_sfx_pool() -> void:
	for i in SFX_POOL_SIZE:
		var player := AudioStreamPlayer3D.new()
		player.bus = &"SFX"
		player.max_distance = 50.0
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player.unit_size = 10.0
		add_child(player)
		_sfx_pool.append(player)
		_slot_priority.append(Priority.LOW)

	_player_2d = AudioStreamPlayer.new()
	_player_2d.bus = &"SFX"
	add_child(_player_2d)


# ---------------------------------------------------------------------------
# Sound registry
# ---------------------------------------------------------------------------
# Kenney CC0 audio (assets/audio/kenney_impact_sounds/,
# assets/audio/kenney_interface_sounds/). See docs/audio-design.md for the
# sound design spec.
#
# Boss cues are per-boss restoration cues (docs/audio-design.md §3.6
# "Boss defeat"), not implemented yet. boss_roar is retired — a roar is
# a monster dying, and every boss defeat in this game is a restoration.

func _register_sounds() -> void:
	for sound_name in SOUND_PATHS:
		_sounds[sound_name] = load(SOUND_PATHS[sound_name])
