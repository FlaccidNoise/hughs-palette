class_name PauseMenuScreen
extends MenuScreen

## Pause menu (docs/save-and-settings.md §4).
##
## Four items and a read-only run panel. There is deliberately no "Quit to
## Menu": Quit to Desktop and Abandon Run cover both intents without making
## the player reason about which one keeps the run.
##
## Confirmation is an in-scene overlay rather than a `ConfirmationDialog`,
## because a popup Window is a second focus context and this screen has to be
## reachable with a pad from the first frame. Both confirms default focus to
## Cancel (§4).
##
## Deferred: ducking music to 40% belongs to the audio system, not to a UI
## script (`.claude/rules/ui-code.md`). The 60% world dim is the ColorRect here.

signal resume_pressed()
signal settings_pressed()
signal abandon_confirmed()
signal quit_confirmed()

@onready var _menu_box: VBoxContainer = %MenuBox
@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _abandon_button: Button = %AbandonButton
@onready var _quit_button: Button = %QuitButton
@onready var _run_status_label: Label = %RunStatusLabel
@onready var _confirm_overlay: Control = %ConfirmOverlay
@onready var _confirm_title: Label = %ConfirmTitle
@onready var _confirm_body: Label = %ConfirmBody
@onready var _confirm_accept: Button = %ConfirmAccept
@onready var _confirm_cancel: Button = %ConfirmCancel

## Wave the suspend slot will resume at, named in the quit copy (§4).
var _resume_wave: int = 0
## True while a run is in progress; Quit to Desktop only confirms during a run.
var _run_active: bool = true
var _pending_action: StringName = &""


func _ready() -> void:
	super._ready()
	_resume_button.pressed.connect(_on_resume)
	_settings_button.pressed.connect(_on_settings)
	_abandon_button.pressed.connect(_on_abandon)
	_quit_button.pressed.connect(_on_quit)
	_confirm_accept.pressed.connect(_on_confirm_accept)
	_confirm_cancel.pressed.connect(_close_confirm)
	for button in [_resume_button, _settings_button, _abandon_button, _quit_button,
			_confirm_accept, _confirm_cancel]:
		button.focus_entered.connect(UISound.move)
	var column: Array[Control] = [_resume_button, _settings_button, _abandon_button, _quit_button]
	MenuScreen.link_focus_column(column)
	var confirm_row: Array[Control] = [_confirm_cancel, _confirm_accept]
	MenuScreen.link_focus_row(confirm_row)
	_confirm_overlay.visible = false


func _unhandled_input(event: InputEvent) -> void:
	# While the confirm overlay is up, B cancels the confirm rather than
	# closing the whole pause menu.
	if _confirm_overlay.visible:
		if event.is_action_pressed(&"ui_cancel"):
			accept_event()
			_close_confirm()
		return
	if event.is_action_pressed(&"pause"):
		accept_event()
		_on_resume()
		return
	super._unhandled_input(event)


## Read-only run panel above the menu items (§4).
func set_run_status(wave: int, elapsed_seconds: float, restorations: int, thanks: int) -> void:
	_run_status_label.text = tr("PAUSE_RUN_STATUS").format(
		[wave, _format_time(elapsed_seconds), restorations, thanks])


## The wave a resume would start at. Quit to Desktop names it so the player
## knows exactly what they are walking away from (§4).
func set_resume_wave(wave: int) -> void:
	_resume_wave = wave


## Outside a run, Abandon is hidden and Quit to Desktop skips its confirm (§4).
func set_run_active(active: bool) -> void:
	_run_active = active
	_abandon_button.visible = active
	var column: Array[Control] = [_resume_button, _settings_button]
	if active:
		column.append(_abandon_button)
	column.append(_quit_button)
	MenuScreen.link_focus_column(column)


func focus_initial() -> void:
	if _confirm_overlay.visible:
		_confirm_cancel.grab_focus()
		return
	_resume_button.grab_focus()


func _on_resume() -> void:
	UISound.back()
	resume_pressed.emit()


func _on_settings() -> void:
	UISound.confirm()
	settings_pressed.emit()


## The copy states exactly what the player keeps. Abandoning awards Color for
## everything done in the run (§4, docs/color-economy.md Edge Cases).
func _on_abandon() -> void:
	_open_confirm(&"abandon", "PAUSE_ABANDON_TITLE", "PAUSE_ABANDON_BODY", [],
		"PAUSE_ABANDON_ACCEPT")


func _on_quit() -> void:
	if not _run_active:
		UISound.confirm()
		quit_confirmed.emit()
		return
	_open_confirm(&"quit", "PAUSE_QUIT_TITLE", "PAUSE_QUIT_BODY", [_resume_wave],
		"PAUSE_QUIT_ACCEPT")


func _open_confirm(action: StringName, title_key: String, body_key: String,
		body_args: Array, accept_key: String) -> void:
	_pending_action = action
	_confirm_title.text = tr(title_key)
	_confirm_body.text = tr(body_key).format(body_args)
	_confirm_accept.text = tr(accept_key)
	_confirm_cancel.text = tr("COMMON_CANCEL")
	_confirm_overlay.visible = true
	_menu_box.modulate.a = 0.35
	# Focus defaults to Cancel so a mashed A does not end a run (§4).
	_confirm_cancel.grab_focus()
	UISound.confirm()


func _close_confirm() -> void:
	if not _confirm_overlay.visible:
		return
	_confirm_overlay.visible = false
	_menu_box.modulate.a = 1.0
	_pending_action = &""
	UISound.back()
	focus_initial()


func _on_confirm_accept() -> void:
	var action := _pending_action
	_confirm_overlay.visible = false
	_menu_box.modulate.a = 1.0
	_pending_action = &""
	UISound.confirm()
	match action:
		&"abandon":
			abandon_confirmed.emit()
		&"quit":
			quit_confirmed.emit()


func _format_time(seconds: float) -> String:
	var whole := int(maxf(seconds, 0.0))
	return "%d:%02d" % [whole / 60, whole % 60]
