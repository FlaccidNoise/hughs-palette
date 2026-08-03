class_name SettingsPanelScreen
extends MenuScreen

## Minimal settings for M1: three volume sliders and a fullscreen toggle.
##
## The full five-tab menu in docs/save-and-settings.md §3 — video, input
## rebinding, accessibility, game options — is M4 work. What is here follows
## the same rules the full menu will: every slider shows its number (§3.6), a
## bare slider with no readout is not acceptable, and every control is
## reachable with a pad alone.
##
## Audio and display changes apply immediately to `AudioServer` and
## `DisplayServer`. Persistence is somebody else's job: the screen emits
## `setting_changed` per change and `settings_committed` once the player stops
## fiddling, and whoever owns `settings.cfg` writes the file.

signal setting_changed(key: StringName, value: Variant)
## Fired 0.5s after the last change and again on close (§3.6 write debounce).
signal settings_committed()

const KEY_MASTER := &"audio/master"
const KEY_MUSIC := &"audio/music"
const KEY_SFX := &"audio/sfx"
const KEY_FULLSCREEN := &"video/fullscreen"

## docs/save-and-settings.md §3.2 defaults.
const DEFAULT_MASTER := 80
const DEFAULT_MUSIC := 70
const DEFAULT_SFX := 85
const DEFAULT_FULLSCREEN := true

const WRITE_DEBOUNCE_SECONDS := 0.5

@onready var _master_slider: HSlider = %MasterSlider
@onready var _master_value: Label = %MasterValue
@onready var _music_slider: HSlider = %MusicSlider
@onready var _music_value: Label = %MusicValue
@onready var _sfx_slider: HSlider = %SfxSlider
@onready var _sfx_value: Label = %SfxValue
@onready var _fullscreen_check: CheckButton = %FullscreenCheck
@onready var _back_button: Button = %BackButton

var _debounce: Timer


func _ready() -> void:
	super._ready()
	_debounce = Timer.new()
	_debounce.one_shot = true
	_debounce.wait_time = WRITE_DEBOUNCE_SECONDS
	# The settings menu opens over a paused game, so its timer must ignore pause.
	_debounce.process_mode = Node.PROCESS_MODE_ALWAYS
	_debounce.timeout.connect(func() -> void: settings_committed.emit())
	add_child(_debounce)

	_master_slider.value_changed.connect(_on_volume_changed.bind(KEY_MASTER, "Master", _master_value))
	_music_slider.value_changed.connect(_on_volume_changed.bind(KEY_MUSIC, "Music", _music_value))
	_sfx_slider.value_changed.connect(_on_volume_changed.bind(KEY_SFX, "SFX", _sfx_value))
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	_back_button.pressed.connect(_on_back)
	# Backing out with B commits too, so both exit routes write once (§3.6).
	back_requested.connect(func() -> void: settings_committed.emit())

	var column: Array[Control] = [_master_slider, _music_slider, _sfx_slider,
		_fullscreen_check, _back_button]
	MenuScreen.link_focus_column(column)

	# Labels only. Nothing is pushed at AudioServer or DisplayServer until the
	# owner calls populate() with real values, so instantiating this scene can
	# never stomp settings that were already loaded from disk.
	_master_value.text = str(int(_master_slider.value))
	_music_value.text = str(int(_music_slider.value))
	_sfx_value.text = str(int(_sfx_slider.value))


## Load current values. Missing keys fall back to the §3.2 defaults, which is
## also the first-boot path.
func populate(values: Dictionary) -> void:
	_set_slider(_master_slider, _master_value, KEY_MASTER, "Master",
		int(values.get(KEY_MASTER, DEFAULT_MASTER)))
	_set_slider(_music_slider, _music_value, KEY_MUSIC, "Music",
		int(values.get(KEY_MUSIC, DEFAULT_MUSIC)))
	_set_slider(_sfx_slider, _sfx_value, KEY_SFX, "SFX",
		int(values.get(KEY_SFX, DEFAULT_SFX)))
	var fullscreen := bool(values.get(KEY_FULLSCREEN, DEFAULT_FULLSCREEN))
	_fullscreen_check.set_pressed_no_signal(fullscreen)
	_apply_fullscreen(fullscreen)


## Current state, for whoever writes `settings.cfg`.
func current_values() -> Dictionary:
	return {
		KEY_MASTER: int(_master_slider.value),
		KEY_MUSIC: int(_music_slider.value),
		KEY_SFX: int(_sfx_slider.value),
		KEY_FULLSCREEN: _fullscreen_check.button_pressed,
	}


func _set_slider(slider: HSlider, value_label: Label, key: StringName,
		bus_name: String, value: int) -> void:
	slider.set_value_no_signal(value)
	value_label.text = str(value)
	_apply_bus_volume(bus_name, value)
	setting_changed.emit(key, value)


## `if v == 0: mute the bus, else volume_db = linear_to_db(v / 100.0)`
## (docs/save-and-settings.md Formulas). Muting rather than driving the slider
## to -80 dB means a bus at zero is genuinely silent.
func _apply_bus_volume(bus_name: String, value: int) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		push_warning("SettingsPanel: no audio bus named '%s'" % bus_name)
		return
	AudioServer.set_bus_mute(index, value <= 0)
	if value > 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(value / 100.0))


func _apply_fullscreen(enabled: bool) -> void:
	# Borderless fullscreen, which is the §3.1 default, not exclusive.
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled
		else DisplayServer.WINDOW_MODE_WINDOWED)


func _on_volume_changed(value: float, key: StringName, bus_name: String,
		value_label: Label) -> void:
	var whole := int(value)
	value_label.text = str(whole)
	_apply_bus_volume(bus_name, whole)
	setting_changed.emit(key, whole)
	_debounce.start()


func _on_fullscreen_toggled(pressed: bool) -> void:
	_apply_fullscreen(pressed)
	setting_changed.emit(KEY_FULLSCREEN, pressed)
	_debounce.start()


func _on_back() -> void:
	UISound.back()
	back_requested.emit()
