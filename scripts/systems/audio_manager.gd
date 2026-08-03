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
# Sound registry — placeholder procedural tones
# ---------------------------------------------------------------------------
# All sounds below are generated tones. Replace AudioStream resources here
# when real audio assets arrive — no other code changes needed.

func _register_sounds() -> void:
	# Spell casts — each color has a distinct pitch character
	_sounds["spell_cast_red"]    = _generate_tone(440.0, 0.15)   # sharp attack
	_sounds["spell_cast_blue"]   = _generate_tone(330.0, 0.20)   # cool, lower
	_sounds["spell_cast_green"]  = _generate_tone(523.0, 0.25)   # warm, mid-high
	_sounds["spell_cast_yellow"] = _generate_tone(660.0, 0.10)   # quick zap
	_sounds["spell_cast_purple"] = _generate_tone(277.0, 0.30)   # deep, ominous
	_sounds["spell_cast_orange"] = _generate_tone(550.0, 0.12)   # fiery snap

	# Impact and environment
	_sounds["spell_impact"]  = _generate_tone(220.0, 0.10)       # projectile thud
	_sounds["paint_splat"]   = _generate_tone(180.0, 0.15)       # wet splat, lower

	# Enemy feedback
	_sounds["enemy_hit"]      = _generate_tone(350.0, 0.08)              # quick hit confirmation
	_sounds["enemy_restored"] = _generate_sweep_tone(100.0, 200.0, 0.40) # rising restoration tone

	# Player feedback
	_sounds["player_hit"] = _generate_tone(150.0, 0.20)          # heavy player impact

	# Boss cues are per-boss restoration cues (docs/audio-design.md §3.6
	# "Boss defeat"), not implemented yet. boss_roar is retired — a roar is
	# a monster dying, and every boss defeat in this game is a restoration.


# ---------------------------------------------------------------------------
# Procedural tone generators (placeholders only)
# ---------------------------------------------------------------------------

## Generate a sine tone at a fixed frequency with a linear amplitude fade.
func _generate_tone(frequency: float, duration: float, volume: float = 0.8) -> AudioStreamWAV:
	var sample_rate := 22050
	var num_samples := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(num_samples * 2)  # 16-bit samples = 2 bytes each

	for i in num_samples:
		var t := float(i) / sample_rate
		var envelope := clampf(1.0 - t / duration, 0.0, 1.0)  # linear fade out
		var sample := sin(t * frequency * TAU) * volume * envelope
		var sample_int := clampi(int(sample * 32767), -32768, 32767)
		data[i * 2]     = sample_int & 0xFF
		data[i * 2 + 1] = (sample_int >> 8) & 0xFF

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


## Generate a sine tone that linearly sweeps from start_freq to end_freq.
## Used for enemy_restored: one octave rise (100 Hz → 200 Hz) — restoration
## rises, it never falls (a descending sweep reads as a death sound).
func _generate_sweep_tone(start_freq: float, end_freq: float, duration: float, volume: float = 0.8) -> AudioStreamWAV:
	var sample_rate := 22050
	var num_samples := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(num_samples * 2)

	var phase := 0.0
	for i in num_samples:
		var t := float(i) / sample_rate
		var progress := t / duration
		var freq := lerpf(start_freq, end_freq, progress)
		var envelope := clampf(1.0 - progress, 0.0, 1.0)  # linear fade out
		var sample := sin(phase * TAU) * volume * envelope
		phase += freq / sample_rate
		# Keep phase in [0, 1] to avoid float precision drift over long samples
		if phase >= 1.0:
			phase -= 1.0
		var sample_int := clampi(int(sample * 32767), -32768, 32767)
		data[i * 2]     = sample_int & 0xFF
		data[i * 2 + 1] = (sample_int >> 8) & 0xFF

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream
