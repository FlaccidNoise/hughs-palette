class_name CardSelectScreen
extends MenuScreen

## Level-up card prompt (docs/thanks-system.md, Upgrade Prompt;
## docs/player-stats.md, Level-Up Cards).
##
## Three cards, one reroll charge and one banish charge per run by default.
## The screen owns none of that: it shows what it is given and reports what the
## player pressed. Charges are spent by whoever owns the run, which then calls
## `populate()` or `set_charges()` again.
##
## Pad bindings follow docs/controller-input.md §3.2 — A confirms, X rerolls,
## Y banishes the focused card.
##
## A card is the plain Dictionary `LevelSystem` deals out
## (`scripts/systems/level_system.gd`). It arrives through `populate()` and
## goes back out through `card_chosen` untouched, so the caller can hand it
## straight to `LevelSystem.apply_card()`.

signal card_chosen(card: Dictionary)
signal reroll_requested()
signal banish_requested(card: Dictionary)

const CARD_SLOTS := 3

@onready var _card_row: HBoxContainer = %CardRow
@onready var _level_label: Label = %LevelLabel
@onready var _reroll_button: Button = %RerollButton
@onready var _banish_button: Button = %BanishButton

var _panels: Array[CardPanel] = []
var _reroll_charges: int = 0
var _banish_charges: int = 0


func _ready() -> void:
	super._ready()
	# A level-up cannot be dismissed. The player has to pick something.
	cancel_closes = false
	for child in _card_row.get_children():
		var panel := child as CardPanel
		if panel != null:
			_panels.append(panel)
			panel.pressed.connect(_on_card_pressed.bind(panel))
	_reroll_button.pressed.connect(_on_reroll_pressed)
	_banish_button.pressed.connect(_on_banish_pressed)
	_link_focus()


func _unhandled_input(event: InputEvent) -> void:
	super._unhandled_input(event)
	if event.is_action_pressed(&"reroll"):
		accept_event()
		_on_reroll_pressed()
	elif event.is_action_pressed(&"banish"):
		accept_event()
		_on_banish_pressed()


## Show a fresh hand. `cards` holds up to `CARD_SLOTS` entries; a shorter array
## hides the spare panels, which is what a nearly exhausted pool produces.
## Pass `LevelSystem.get_choices()` straight in.
func populate(cards: Array, reroll_charges: int, banish_charges: int, level: int = 0) -> void:
	for i in _panels.size():
		_panels[i].show_card(cards[i] if i < cards.size() else {})
	_level_label.text = tr("CARD_SELECT_LEVEL").format([level])
	_level_label.visible = level > 0
	set_charges(reroll_charges, banish_charges)
	_link_focus()
	focus_initial()


func set_charges(reroll_charges: int, banish_charges: int) -> void:
	_reroll_charges = reroll_charges
	_banish_charges = banish_charges
	_reroll_button.text = tr("CARD_REROLL").format([reroll_charges])
	_banish_button.text = tr("CARD_BANISH").format([banish_charges])
	_reroll_button.disabled = reroll_charges <= 0
	_banish_button.disabled = banish_charges <= 0


func focus_initial() -> void:
	for panel in _panels:
		if panel.visible:
			panel.grab_focus()
			return
	super.focus_initial()


func _focused_panel() -> CardPanel:
	for panel in _panels:
		if panel.has_focus():
			return panel
	for panel in _panels:
		if panel.visible:
			return panel
	return null


func _on_card_pressed(panel: CardPanel) -> void:
	if panel.card.is_empty():
		return
	UISound.confirm()
	card_chosen.emit(panel.card)


func _on_reroll_pressed() -> void:
	if _reroll_charges <= 0:
		UISound.denied()
		return
	UISound.confirm()
	reroll_requested.emit()


func _on_banish_pressed() -> void:
	if _banish_charges <= 0:
		UISound.denied()
		return
	var panel := _focused_panel()
	if panel == null or panel.card.is_empty():
		UISound.denied()
		return
	UISound.confirm()
	banish_requested.emit(panel.card)


## Cards wrap left to right; both action buttons sit one step below them.
func _link_focus() -> void:
	var visible_panels: Array[Control] = []
	for panel in _panels:
		if panel.visible:
			visible_panels.append(panel)
	MenuScreen.link_focus_row(visible_panels)
	var action_buttons: Array[Control] = [_reroll_button, _banish_button]
	MenuScreen.link_focus_row(action_buttons)
	if visible_panels.is_empty():
		return
	for panel in visible_panels:
		panel.focus_neighbor_bottom = panel.get_path_to(_reroll_button)
	var first: Control = visible_panels[0]
	_reroll_button.focus_neighbor_top = _reroll_button.get_path_to(first)
	_banish_button.focus_neighbor_top = _banish_button.get_path_to(first)
