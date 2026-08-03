class_name UISound
extends RefCounted

## Single routing point for menu audio. UI never calls an AudioStreamPlayer
## directly (`.claude/rules/ui-code.md`); it names an event and AudioManager
## decides what that event sounds like.
##
## None of these events are registered in `scripts/systems/audio_manager.gd`
## yet — the audio owner adds them. Until then each missing event warns once
## and then goes quiet, so a missing sound is reported but does not drown the
## console on every focus change.

const MOVE := "ui_move"
const CONFIRM := "ui_confirm"
const BACK := "ui_back"
const DENIED := "ui_denied"
const TICK := "ui_tick"
const PURCHASE := "ui_purchase"

static var _warned: Dictionary = {}


static func move() -> void:
	_play(MOVE)


static func confirm() -> void:
	_play(CONFIRM)


static func back() -> void:
	_play(BACK)


## Rejected input: an unaffordable purchase, a spent reroll charge.
static func denied() -> void:
	_play(DENIED)


## One counter row landing on the run summary (docs/save-and-settings.md §5.1).
static func tick() -> void:
	_play(TICK)


static func purchase() -> void:
	_play(PURCHASE)


static func _play(event: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var audio := tree.root.get_node_or_null(^"/root/AudioManager")
	if audio == null:
		return
	# `has_sound` does not exist on AudioManager yet. Once the audio owner adds
	# it and registers the events below, menu audio starts working with no
	# change here.
	if not audio.has_method(&"has_sound") or not audio.has_sound(event):
		if not _warned.has(event):
			_warned[event] = true
			push_warning("UISound: '%s' is not registered in AudioManager (docs/audio-design.md menu sounds)" % event)
		return
	audio.play_sfx_2d(event)
