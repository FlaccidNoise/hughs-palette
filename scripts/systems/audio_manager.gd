extends Node

## AudioManager — pooled SFX playback singleton.
##
## REGISTRATION REQUIRED: Add this script to Project Settings > Autoload as "AudioManager".
## Path: res://scripts/systems/audio_manager.gd
##
## Implements: docs/audio-design.md
## Pool: SFX_POOL_SIZE AudioStreamPlayer3D nodes, round-robin with oldest-recycle.
## Pitch: randomized ±5% per play call so repeated sounds don't feel robotic.
## Buses: gameplay SFX → "SFX" bus; non-positional events → "SFX" bus via AudioStreamPlayer.

const SFX_POOL_SIZE := 12
const PITCH_VARIANCE := 0.05

## Maps sound name → AudioStream resource.
var _sounds: Dictionary = {}

## Round-robin pool for 3D positional SFX.
var _sfx_pool: Array[AudioStreamPlayer3D] = []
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
## Allocates the next pool slot round-robin; interrupts oldest if all busy.
func play_sfx(sound_name: String, position: Vector3 = Vector3.ZERO, volume_db: float = 0.0) -> void:
	var stream: AudioStream = _sounds.get(sound_name)
	if not stream:
		push_warning("AudioManager: unknown sound '%s'" % sound_name)
		return

	var player := _sfx_pool[_pool_index]
	_pool_index = (_pool_index + 1) % SFX_POOL_SIZE

	player.stop()
	player.stream = stream
	player.global_position = position
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-PITCH_VARIANCE, PITCH_VARIANCE)
	player.play()


## Play a non-positional sound effect (UI events, global notifications).
func play_sfx_2d(sound_name: String, volume_db: float = 0.0) -> void:
	var stream: AudioStream = _sounds.get(sound_name)
	if not stream:
		push_warning("AudioManager: unknown sound '%s'" % sound_name)
		return

	_player_2d.stop()
	_player_2d.stream = stream
	_player_2d.volume_db = volume_db
	_player_2d.pitch_scale = 1.0 + randf_range(-PITCH_VARIANCE, PITCH_VARIANCE)
	_player_2d.play()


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
	_sounds["enemy_hit"]   = _generate_tone(350.0, 0.08)         # quick hit confirmation
	_sounds["enemy_death"] = _generate_sweep_tone(200.0, 100.0, 0.40)  # descending death tone

	# Player feedback
	_sounds["player_hit"] = _generate_tone(150.0, 0.20)          # heavy player impact

	# Boss
	_sounds["boss_roar"] = _generate_tone(100.0, 0.60)           # deep rumble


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


## Generate a sine tone that linearly sweeps from start_freq down to end_freq.
## Used for enemy_death: one octave drop (e.g. 200 Hz → 100 Hz).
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
