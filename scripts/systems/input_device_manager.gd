extends Node

## Autoload. Tracks the last-used input device and announces changes.
## Implements docs/controller-input.md §4.3 (device detection table).
##
## Global rather than player-scoped because the main menu shows glyphs and no
## Player exists there. Glyph lookup itself is not here yet — this only owns
## "which device is the player holding right now".
##
## Usage:
##   InputDeviceManager.device_changed.connect(_on_device_changed)
##   if InputDeviceManager.device == CastContext.Device.GAMEPAD:
##       show_pad_glyphs()

## Emitted only when the device actually changes, never on repeat events.
signal device_changed(new_device: int)

## Relative mouse motion below this many pixels is ignored, so a bumped desk
## does not flip every glyph mid-fight (§4.3).
const MOUSE_MOTION_THRESHOLD := 2.0

## Joypad axis motion below this is treated as noise, not intent. Matches the
## aim stick's radial deadzone so resting thumbs never claim the device.
const JOY_MOTION_THRESHOLD := 0.15

var device: int = CastContext.Device.KEYBOARD_MOUSE


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		_set_device(CastContext.Device.GAMEPAD)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > JOY_MOTION_THRESHOLD:
			_set_device(CastContext.Device.GAMEPAD)
	elif event is InputEventKey or event is InputEventMouseButton:
		_set_device(CastContext.Device.KEYBOARD_MOUSE)
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() > MOUSE_MOTION_THRESHOLD:
			_set_device(CastContext.Device.KEYBOARD_MOUSE)


func _set_device(new_device: int) -> void:
	if device == new_device:
		return
	device = new_device
	_apply_mouse_mode()
	device_changed.emit(device)


## Pad mode hides the hardware cursor, keyboard and mouse mode restores it
## (§4.3). Skipped on a headless build, which has no mouse to hide.
func _apply_mouse_mode() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_MOUSE):
		return
	Input.mouse_mode = (
		Input.MOUSE_MODE_HIDDEN
		if device == CastContext.Device.GAMEPAD
		else Input.MOUSE_MODE_VISIBLE
	)
