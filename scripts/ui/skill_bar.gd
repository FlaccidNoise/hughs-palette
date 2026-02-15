extends HBoxContainer

## Polls SkillManager each frame and updates slot visuals.

const SKILL_ACTIONS: PackedStringArray = ["skill_1", "skill_2", "skill_3", "skill_4"]

var _skill_manager: Node = null
var _slots: Array[PanelContainer] = []
var _dash_label: Label = null


func _ready() -> void:
	# Find SkillManager on player (deferred so scene tree is ready)
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player")
	if player:
		_skill_manager = player.get_node_or_null("SkillManager")
		if _skill_manager and _skill_manager.has_signal("loadout_changed"):
			_skill_manager.loadout_changed.connect(_setup_slots)

	# Gather slot panels (children of this HBox)
	for child in get_children():
		if child is PanelContainer:
			_slots.append(child)
		elif child is Label:
			_dash_label = child

	_setup_slots()


func _setup_slots() -> void:
	if not _skill_manager:
		return
	for i in _slots.size():
		if i < _skill_manager.skills.size():
			_slots[i].setup(i, _skill_manager.skills[i], SKILL_ACTIONS[i])

	if _dash_label:
		_dash_label.text = "[%s] Dash" % KeybindManager.get_action_key_name("dash")


func _process(_delta: float) -> void:
	if not _skill_manager:
		return
	for i in _slots.size():
		if i < _skill_manager.SLOT_COUNT:
			_slots[i].update_cooldown(_skill_manager.get_cooldown_fraction(i))
