class_name MainMenuScreen
extends MenuScreen

## Title screen. Placeholder art — the title is a text label until the art
## direction lands (M4).
##
## When a suspend slot exists the primary button becomes
## `Resume Run — Wave 7` and New Run drops to secondary
## (docs/save-and-settings.md §2.5). The screen is told that; it never looks
## for a suspend file itself.

signal play_pressed()
signal resume_pressed()
signal settings_pressed()
signal quit_pressed()

@onready var _resume_button: Button = %ResumeButton
@onready var _play_button: Button = %PlayButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton
@onready var _restorations_label: Label = %RestorationsLabel
@onready var _notice_label: Label = %NoticeLabel

var _play_disabled_reason: String = ""


func _ready() -> void:
	super._ready()
	# Nothing sits above the title screen, so B does not back out of it.
	cancel_closes = false
	_resume_button.pressed.connect(_on_resume)
	_play_button.pressed.connect(_on_play)
	_settings_button.pressed.connect(_on_settings)
	_quit_button.pressed.connect(_on_quit)
	for button in [_resume_button, _play_button, _settings_button, _quit_button]:
		button.focus_entered.connect(UISound.move)
	_resume_button.visible = false
	_notice_label.visible = false
	_refresh_focus_order()


## Lifetime restorations is the marquee number and the one stat the title
## screen shows (docs/save-and-settings.md §1.2).
func set_lifetime_restorations(count: int) -> void:
	_restorations_label.text = tr("MENU_LIFETIME_RESTORATIONS").format([count])


## `wave` above zero shows the resume button and demotes New Run.
func set_resume_available(wave: int) -> void:
	_resume_button.visible = wave > 0
	if wave > 0:
		_resume_button.text = tr("MENU_RESUME_RUN").format([wave])
	_refresh_focus_order()


## One-line toast for a backup restore, a discarded suspend, or a save written
## by a newer build (docs/save-and-settings.md §1.3, §2.5). Empty key clears it.
func set_notice(notice_key: String, args: Array = []) -> void:
	_notice_label.visible = not notice_key.is_empty()
	if _notice_label.visible:
		_notice_label.text = tr(notice_key).format(args)


## A save from a newer build disables New Run until the player updates
## (docs/save-and-settings.md §1.6).
func set_play_blocked(blocked: bool, reason_key: String = "") -> void:
	_play_button.disabled = blocked
	_play_disabled_reason = reason_key
	if blocked and not reason_key.is_empty():
		set_notice(reason_key)
	_refresh_focus_order()


func focus_initial() -> void:
	if _resume_button.visible:
		_resume_button.grab_focus()
	elif not _play_button.disabled:
		_play_button.grab_focus()
	else:
		_settings_button.grab_focus()


func _refresh_focus_order() -> void:
	var column: Array[Control] = []
	if _resume_button.visible:
		column.append(_resume_button)
	if not _play_button.disabled:
		column.append(_play_button)
	column.append(_settings_button)
	column.append(_quit_button)
	MenuScreen.link_focus_column(column)


func _on_resume() -> void:
	UISound.confirm()
	resume_pressed.emit()


func _on_play() -> void:
	UISound.confirm()
	play_pressed.emit()


func _on_settings() -> void:
	UISound.confirm()
	settings_pressed.emit()


func _on_quit() -> void:
	UISound.confirm()
	quit_pressed.emit()
