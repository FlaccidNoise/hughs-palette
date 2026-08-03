class_name CardPanel
extends Button

## One of the three level-up cards (docs/thanks-system.md, Upgrade Prompt).
##
## A Button rather than a PanelContainer, so focus, activation, keyboard,
## mouse and gamepad all come from the engine instead of a hand-rolled
## reimplementation.
##
## The card is the plain Dictionary that `LevelSystem` deals out
## (`scripts/systems/level_system.gd`): `id`, `name_key`, `body_key`,
## `body_args`, `kind_key`, `color`. It travels through this screen untouched
## and goes back to `LevelSystem.apply_card()` as-is, so there is no adapter to
## keep in step and no id round-trip to get wrong.

## Neutral accent for a general stat card, which has no paint colour.
const GENERAL_ACCENT := Color(0.72, 0.72, 0.72)

@onready var _accent: ColorRect = %Accent
@onready var _kind_label: Label = %KindLabel
@onready var _focus_marker: Label = %FocusMarker
@onready var _title_label: Label = %TitleLabel
@onready var _body_label: Label = %BodyLabel
@onready var _rank_label: Label = %RankLabel

var card: Dictionary = {}


func _ready() -> void:
	focus_entered.connect(_on_focus_changed.bind(true))
	focus_exited.connect(_on_focus_changed.bind(false))
	_focus_marker.visible = has_focus()


## An empty dictionary hides the panel, which is how a short hand from a nearly
## exhausted pool renders.
func show_card(data: Dictionary) -> void:
	card = data
	if data.is_empty():
		visible = false
		return
	visible = true

	var color_id := StringName(data.get("color", ""))
	_accent.color = GENERAL_ACCENT if color_id == &"" else MetaCatalog.color_of(
		MetaCatalog.color_index_of(color_id))

	var kind_key: String = data.get("kind_key", "CARD_KIND_STAT")
	_kind_label.text = tr(kind_key)
	_title_label.text = tr(data.get("name_key", ""))

	# A colour card's body takes {1} as well: the colour's own name. The card
	# data carries a key rather than English, so the substitution happens here.
	var args: Array = (data.get("body_args", []) as Array).duplicate()
	if color_id != &"":
		args.append(tr(kind_key))
	_body_label.text = tr(data.get("body_key", "")).format(args)

	_rank_label.text = data.get("rank_label", "")
	_rank_label.visible = not _rank_label.text.is_empty()
	# The accent colour is decoration. The kind label carries the same
	# information as text, so nothing here is colour-only.
	tooltip_text = "%s — %s" % [_title_label.text, _body_label.text]


func _on_focus_changed(focused: bool) -> void:
	_focus_marker.visible = focused
	_accent.custom_minimum_size.y = 10.0 if focused else 4.0
	if focused:
		UISound.move()
