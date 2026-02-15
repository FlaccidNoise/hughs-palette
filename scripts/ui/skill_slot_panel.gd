extends PanelContainer

## Individual skill slot: icon color, cooldown overlay, keybind label.

@onready var icon_rect: ColorRect = $VBox/IconBG/IconColor
@onready var cooldown_overlay: ColorRect = $VBox/IconBG/CooldownOverlay
@onready var keybind_label: Label = $VBox/KeybindLabel

var _slot_index: int = -1


func setup(slot_index: int, skill: Skill, action_name: String) -> void:
	_slot_index = slot_index
	if skill:
		icon_rect.color = skill.icon_color
	else:
		icon_rect.color = Color(0.3, 0.3, 0.3)

	cooldown_overlay.color = Color(0, 0, 0, 0.7)
	cooldown_overlay.scale.y = 0.0

	keybind_label.text = KeybindManager.get_action_key_name(action_name)


func update_cooldown(fraction: float) -> void:
	# fraction: 1.0 = full cooldown, 0.0 = ready
	cooldown_overlay.scale.y = clampf(fraction, 0.0, 1.0)
	# Anchor overlay from bottom
	cooldown_overlay.pivot_offset.y = cooldown_overlay.size.y
