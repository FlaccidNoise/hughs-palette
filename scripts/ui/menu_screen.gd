class_name MenuScreen
extends Control

## Base class for every full-screen menu in Hugh's Palette.
##
## Contract that every screen under `scripts/ui/` keeps:
##
## - A screen never reads or writes save data, and never mutates gameplay
##   state. Data arrives through a `populate()` or `setup()` call; player
##   intent leaves as a typed signal. The orchestrator owns everything else.
## - Every player-facing string goes through `tr()` with a
##   SCREAMING_SNAKE_CASE key declared in `locale/en.po`
##   (docs/save-and-settings.md §3.5).
## - Godot 4.6 keeps mouse focus separate from keyboard and gamepad focus
##   (docs/engine-reference/godot/modules/ui.md). A screen that never calls
##   `grab_focus()` is dead to a pad, which is an automatic Deck Verified
##   failure (docs/controller-input.md §3.3). `focus_initial()` is mandatory,
##   not decorative.
##
## Subclasses that override `_ready()` or `_unhandled_input()` MUST call
## `super._ready()` / `super._unhandled_input(event)`.

## Emitted when the player backs out with Escape or B (docs/save-and-settings.md §3.6).
signal back_requested()

## Control that takes keyboard and gamepad focus when the screen becomes visible.
## Falls back to a depth-first search for the first focusable control.
@export var initial_focus: NodePath

## When false, `ui_cancel` is ignored. The run summary has no "back" — the run
## is already over.
@export var cancel_closes: bool = true

## When true, the screen holds `get_tree().paused` for as long as it is visible.
## Card select and the pause menu use this; the orchestrator can turn it off if
## it would rather own the pause itself.
@export var pauses_tree: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visibility_changed.connect(_on_visibility_changed)
	# A hidden screen must not consume input. Screens that live in the tree
	# while invisible (pause menu, card select) otherwise eat their actions
	# leaf-first — the hidden pause menu swallowed every Escape press and the
	# game never paused.
	set_process_unhandled_input(is_visible_in_tree())
	if is_visible_in_tree():
		# One frame late on purpose: a grab_focus during the initial scene
		# build is silently dropped, so the process's first screen booted with
		# no focus at all — dead to a pad until a direction press.
		await get_tree().process_frame
		_on_visibility_changed()


func _unhandled_input(event: InputEvent) -> void:
	if not cancel_closes:
		return
	if event.is_action_pressed(&"ui_cancel"):
		accept_event()
		UISound.back()
		back_requested.emit()


## Give keyboard and gamepad focus to this screen's entry control.
func focus_initial() -> void:
	if not is_visible_in_tree():
		return
	var target := get_node_or_null(initial_focus) as Control
	if target == null or not target.is_visible_in_tree() or target.focus_mode == Control.FOCUS_NONE:
		target = _first_focusable(self)
	if target == null:
		push_warning("%s: no focusable control, screen is unusable with a gamepad" % name)
		return
	target.grab_focus()


func _on_visibility_changed() -> void:
	set_process_unhandled_input(is_visible_in_tree())
	if pauses_tree:
		get_tree().paused = is_visible_in_tree()
	if is_visible_in_tree():
		focus_initial()


func _first_focusable(from: Node) -> Control:
	for child in from.get_children():
		var control := child as Control
		if control != null and control.focus_mode != Control.FOCUS_NONE and control.is_visible_in_tree():
			var button := control as BaseButton
			if button == null or not button.disabled:
				return control
		var found := _first_focusable(child)
		if found != null:
			return found
	return null


## Wire a column of controls into a focus loop so a pad can wrap top to bottom.
## Godot's geometric focus search handles a plain column, but it stops at the
## ends; players expect the list to wrap.
static func link_focus_column(controls: Array[Control]) -> void:
	var usable: Array[Control] = []
	for control in controls:
		if control != null and control.focus_mode != Control.FOCUS_NONE:
			usable.append(control)
	if usable.size() < 2:
		return
	for i in usable.size():
		var above := usable[(i - 1 + usable.size()) % usable.size()]
		var below := usable[(i + 1) % usable.size()]
		usable[i].focus_neighbor_top = usable[i].get_path_to(above)
		usable[i].focus_neighbor_bottom = usable[i].get_path_to(below)
		usable[i].focus_previous = usable[i].get_path_to(above)
		usable[i].focus_next = usable[i].get_path_to(below)


## Wire a row of controls into a left-right focus loop.
static func link_focus_row(controls: Array[Control]) -> void:
	var usable: Array[Control] = []
	for control in controls:
		if control != null and control.focus_mode != Control.FOCUS_NONE:
			usable.append(control)
	if usable.size() < 2:
		return
	for i in usable.size():
		var left := usable[(i - 1 + usable.size()) % usable.size()]
		var right := usable[(i + 1) % usable.size()]
		usable[i].focus_neighbor_left = usable[i].get_path_to(left)
		usable[i].focus_neighbor_right = usable[i].get_path_to(right)
