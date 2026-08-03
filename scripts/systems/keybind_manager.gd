extends Node

## Autoload. Loads/saves custom keybindings to user://keybindings.cfg.
## Remaps InputMap at startup so all systems just read actions normally.
## Implements: docs/controller-input.md §5 (KeybindManager fix).

const CONFIG_PATH := "user://keybindings.cfg"
const SECTION := "keybindings"
const META_SECTION := "meta"
const CONFIG_VERSION := 2

# Actions managed by this system (§5.4). The ui_* set stays out permanently —
# remapping it is how a menu becomes unusable on a pad (§3.3).
var rebindable_actions: PackedStringArray = [
	"move_up", "move_down", "move_left", "move_right",
	"aim_left", "aim_right", "aim_up", "aim_down",
	"skill_1", "skill_2", "skill_3", "skill_4",
	"dash", "reroll", "banish",
]
# "pause" is deliberately absent: docs/save-and-settings.md shows it on the
# rebinding screen but blocks editing it (§5.4, displayed is not rebindable).


func _ready() -> void:
	_load_and_apply()


func _load_and_apply() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return  # No saved bindings — use project defaults

	var version: int = config.get_value(META_SECTION, "version", -1)
	if version < 1 or version > CONFIG_VERSION:
		push_warning("KeybindManager: keybindings.cfg version %s is not supported (expected 1-%s), using defaults" % [version, CONFIG_VERSION])
		return

	_apply_saved_bindings(config)

	if version < CONFIG_VERSION:
		# One-time migration: a CONFIG_VERSION 1 file may have been written
		# while an action's InputMap was missing a device class that the old
		# full-replace load path had stripped out. The merge above just
		# restored that class from the project default, so re-saving now
		# folds it into the file and future loads no longer need to default
		# through it.
		save_bindings()


## Applies `config`'s saved bindings on top of the project defaults, merging
## per device class (§5.4 fix): a saved keyboard/mouse event replaces only
## the default keyboard/mouse events for that action, and a saved gamepad
## event replaces only the default gamepad events. A device class absent
## from the save (e.g. a pad default added to project.godot after the
## player's last rebind) is left at its project default instead of being
## erased along with the class that *was* saved.
func _apply_saved_bindings(config: ConfigFile) -> void:
	for action in rebindable_actions:
		if not config.has_section_key(SECTION, action):
			continue

		var saved: Dictionary = config.get_value(SECTION, action, {})
		var saved_events: Array = saved.get("events", [])
		if saved_events.is_empty():
			continue

		var kb_mouse_events: Array[InputEvent] = []
		var joy_events: Array[InputEvent] = []
		for event_dict in saved_events:
			var event := _dict_to_event(event_dict, action)
			if event == null:
				continue
			if _is_pad_event(event):
				joy_events.append(event)
			else:
				kb_mouse_events.append(event)

		if kb_mouse_events.is_empty() and joy_events.is_empty():
			continue  # Every saved event failed to parse — keep the project defaults.

		_replace_class_events(action, kb_mouse_events)
		_replace_class_events(action, joy_events)

		if saved.has("deadzone"):
			InputMap.action_set_deadzone(action, saved["deadzone"])


## Persists at most one keyboard/mouse binding and one gamepad binding per
## action. Never persists the device index (§5.1) — device indices shift on
## reconnect, so all saved events apply to every device.
func save_bindings() -> void:
	var config := ConfigFile.new()
	config.set_value(META_SECTION, "version", CONFIG_VERSION)
	for action in rebindable_actions:
		var event_dicts: Array = []
		for event in InputMap.action_get_events(action):
			var d := _event_to_dict(event)
			if not d.is_empty():
				event_dicts.append(d)
		if event_dicts.is_empty():
			continue
		config.set_value(SECTION, action, {
			"events": event_dicts,
			"deadzone": InputMap.action_get_deadzone(action),
		})
	config.save(CONFIG_PATH)


## Rebinds `action` to `new_event`, replacing only the existing binding of the
## same device class (keyboard/mouse or gamepad). The other class's binding is
## left untouched, so rebinding a key never erases a pad binding and the
## reverse.
func rebind_action(action: String, new_event: InputEvent) -> void:
	if action not in rebindable_actions:
		return

	_replace_class_events(action, [new_event])
	save_bindings()


static func _is_pad_event(event: InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


## Erases `action`'s existing events of the same device class as `new_events`
## (all one class), then adds `new_events`. A no-op when `new_events` is
## empty, so a device class absent from a save or rebind call leaves the
## project default for that class untouched.
func _replace_class_events(action: String, new_events: Array[InputEvent]) -> void:
	if new_events.is_empty():
		return
	var is_pad := _is_pad_event(new_events[0])
	for event in InputMap.action_get_events(action):
		if _is_pad_event(event) == is_pad:
			InputMap.action_erase_event(action, event)
	for event in new_events:
		InputMap.action_add_event(action, event)


func get_action_key_name(action: String) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return event.as_text().get_slice(" (", 0)
		if event is InputEventMouseButton:
			match event.button_index:
				MOUSE_BUTTON_LEFT: return "LMB"
				MOUSE_BUTTON_RIGHT: return "RMB"
				MOUSE_BUTTON_MIDDLE: return "MMB"
				_: return "MB%d" % event.button_index
	return "?"


func _event_to_dict(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		return {"type": "key", "physical_keycode": event.physical_keycode}
	if event is InputEventMouseButton:
		return {"type": "mouse", "button_index": event.button_index}
	if event is InputEventJoypadButton:
		return {"type": "joy_button", "button_index": event.button_index}
	if event is InputEventJoypadMotion:
		return {"type": "joy_axis", "axis": event.axis, "axis_value": signf(event.axis_value)}
	return {}


## An unrecognized `type` skips that event and logs a warning rather than
## failing the whole load (§5.5) — the action keeps its other saved event, if
## any, or falls back to the project default.
func _dict_to_event(data: Dictionary, action: String) -> InputEvent:
	match data.get("type", ""):
		"key":
			var event := InputEventKey.new()
			event.physical_keycode = data.get("physical_keycode", 0)
			return event
		"mouse":
			var event := InputEventMouseButton.new()
			event.button_index = data.get("button_index", 0)
			return event
		"joy_button":
			var event := InputEventJoypadButton.new()
			event.button_index = data.get("button_index", 0)
			return event
		"joy_axis":
			var event := InputEventJoypadMotion.new()
			event.axis = data.get("axis", 0)
			event.axis_value = data.get("axis_value", 0.0)
			return event
		_:
			push_warning("KeybindManager: unknown binding type '%s' for action '%s', skipped" % [data.get("type", ""), action])
			return null
