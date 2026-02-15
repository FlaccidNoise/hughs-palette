extends Node

## Autoload. Loads/saves custom keybindings to user://keybindings.cfg.
## Remaps InputMap at startup so all systems just read actions normally.

const CONFIG_PATH := "user://keybindings.cfg"
const SECTION := "keybindings"

# Actions managed by this system (excludes built-in Godot actions)
var rebindable_actions: PackedStringArray = [
	"move_up", "move_down", "move_left", "move_right",
	"skill_1", "skill_2", "skill_3", "skill_4",
	"dash",
]


func _ready() -> void:
	_load_and_apply()


func _load_and_apply() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return  # No saved bindings — use project defaults

	for action in rebindable_actions:
		if not config.has_section_key(SECTION, action):
			continue

		var saved: Dictionary = config.get_value(SECTION, action, {})
		if saved.is_empty():
			continue

		# Clear existing events and add the saved one
		InputMap.action_erase_events(action)
		var event := _dict_to_event(saved)
		if event:
			InputMap.action_add_event(action, event)


func save_bindings() -> void:
	var config := ConfigFile.new()
	for action in rebindable_actions:
		var events := InputMap.action_get_events(action)
		if events.size() > 0:
			config.set_value(SECTION, action, _event_to_dict(events[0]))
	config.save(CONFIG_PATH)


func rebind_action(action: String, new_event: InputEvent) -> void:
	if action not in rebindable_actions:
		return
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, new_event)
	save_bindings()


func get_action_key_name(action: String) -> String:
	var events := InputMap.action_get_events(action)
	if events.size() == 0:
		return "?"
	var event := events[0]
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
	return {}


func _dict_to_event(data: Dictionary) -> InputEvent:
	match data.get("type", ""):
		"key":
			var event := InputEventKey.new()
			event.physical_keycode = data.get("physical_keycode", 0)
			return event
		"mouse":
			var event := InputEventMouseButton.new()
			event.button_index = data.get("button_index", 0)
			return event
	return null
