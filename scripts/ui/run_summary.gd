class_name RunSummaryScreen
extends MenuScreen

## The screen every run ends on (docs/save-and-settings.md §5).
##
## Death, victory and abandon are the same skeleton with different copy, so
## they are one scene driven by `RunSummaryData.variant` rather than three.
##
## Two rules from §5.1 make this survivable at run forty, and both are
## implemented here rather than left to the orchestrator:
##
## - Any input during the counters completes all of them in the same frame.
## - The panel ignores input for its first 0.5 seconds, so a player who died
##   with a movement key held cannot blow through the screen before it renders.
##
## The screen owns the panel-in, the counters and the buttons. The beats before
## it — slow motion, the world desaturating to gray, the 1.0s hold — belong to
## the orchestrator, because they happen in the 3D world and before this scene
## is even visible.
##
## Deferred to M4 polish: the paint-stroke wipe, the gold stroke on victory,
## the restored-townsfolk crowd behind the panel, and the killer portrait.

signal one_more_run()
signal to_loadout()
signal to_menu()

## docs/save-and-settings.md Tuning Knobs.
const PANEL_IN_SECONDS := 0.4
const ROW_STEP_SECONDS := 0.15
const ROWS_TOTAL_CAP_SECONDS := 2.0
const COLOR_COUNT_SECONDS := 0.6
const INPUT_LOCKOUT_SECONDS := 0.5

enum Phase { IDLE, PANEL, ROWS, COLOR, DONE }

@onready var _panel: Control = %Panel
@onready var _headline: Label = %Headline
@onready var _subhead: Label = %Subhead
@onready var _variant_accent: ColorRect = %VariantAccent
@onready var _stat_rows_box: VBoxContainer = %StatRows
@onready var _cause_label: Label = %CauseLabel
@onready var _color_rows_box: VBoxContainer = %ColorRows
@onready var _color_total_label: Label = %ColorTotalLabel
@onready var _balance_label: Label = %BalanceLabel
@onready var _highlight_box: VBoxContainer = %HighlightBox
@onready var _highlight_label: Label = %HighlightLabel
@onready var _highlight_sub: Label = %HighlightSub
@onready var _teaser_label: Label = %TeaserLabel
@onready var _save_error_label: Label = %SaveErrorLabel
@onready var _button_row: HBoxContainer = %ButtonRow
@onready var _primary_button: Button = %PrimaryButton
@onready var _secondary_button: Button = %SecondaryButton
@onready var _tertiary_button: Button = %TertiaryButton

var _data: RunSummaryData = null
var _rows: Array[UISummaryRow] = []
var _row_boxes: Array[Control] = []
var _row_values: Array[Label] = []
var _phase: Phase = Phase.IDLE
var _phase_start_msec: int = 0
var _input_unlock_msec: int = 0


func _ready() -> void:
	super._ready()
	# There is no "back" from the end of a run.
	cancel_closes = false
	set_process(false)
	_primary_button.pressed.connect(_on_primary)
	_secondary_button.pressed.connect(_on_secondary)
	_tertiary_button.pressed.connect(_on_tertiary)
	for button in [_primary_button, _secondary_button, _tertiary_button]:
		button.focus_entered.connect(UISound.move)
	var buttons: Array[Control] = [_primary_button, _secondary_button, _tertiary_button]
	MenuScreen.link_focus_row(buttons)
	_set_buttons_active(false)


## Fill the screen and leave it in its pre-reveal state. Color has already been
## awarded and banked at this point (§5.5), so nothing here can fail.
func populate(data: RunSummaryData) -> void:
	_data = data
	_phase = Phase.IDLE
	set_process(false)

	_headline.text = tr(data.headline_key()).format([data.boss_name])
	_subhead.text = tr("SUMMARY_WAVE_OF").format([data.wave_reached, data.wave_total])
	_subhead.visible = data.wave_total > 0
	_variant_accent.color = _accent_for(data.variant)

	_rows.clear()
	_row_boxes.clear()
	_row_values.clear()
	_clear(_stat_rows_box)
	_clear(_color_rows_box)
	for row in data.stat_rows:
		_add_row(_stat_rows_box, row)

	_cause_label.visible = data.has_cause_of_death()
	if _cause_label.visible:
		_cause_label.text = tr("SUMMARY_CAUSE_OF_DEATH").format(
			[data.killer_name, data.killer_ability, data.killing_damage])

	for row in data.color_rows:
		_add_row(_color_rows_box, row)
	_color_total_label.text = "0"
	_balance_label.text = tr("SUMMARY_BALANCE").format([data.new_balance - data.color_total])

	_highlight_box.visible = not data.highlight_key.is_empty()
	if _highlight_box.visible:
		_highlight_label.text = tr(data.highlight_key).format(data.highlight_args)
		_highlight_sub.visible = not data.highlight_sub_key.is_empty()
		if _highlight_sub.visible:
			_highlight_sub.text = tr(data.highlight_sub_key).format(data.highlight_sub_args)

	# The ladder row replaces the unlock teaser when a new boss opened up (§5.3).
	if not data.ladder_key.is_empty():
		_teaser_label.visible = true
		_teaser_label.text = tr(data.ladder_key).format(data.ladder_args)
	elif not data.teaser_key.is_empty():
		_teaser_label.visible = true
		_teaser_label.text = tr(data.teaser_key).format(data.teaser_args)
	else:
		_teaser_label.visible = false

	_save_error_label.visible = not data.save_error_key.is_empty()
	if _save_error_label.visible:
		_save_error_label.text = tr(data.save_error_key).format(data.save_error_args)

	_primary_button.text = tr("SUMMARY_ONE_MORE_RUN")
	_secondary_button.text = tr(data.secondary_button_key if not data.secondary_button_key.is_empty()
		else "SUMMARY_CHANGE_LOADOUT")
	_tertiary_button.text = tr("SUMMARY_MAIN_MENU")

	_panel.modulate.a = 0.0
	_set_buttons_active(false)
	for box in _row_boxes:
		box.modulate.a = 0.0


## Start the reveal. Call this once the world beats are finished and the screen
## is visible.
func play_reveal() -> void:
	_input_unlock_msec = Time.get_ticks_msec() + int(INPUT_LOCKOUT_SECONDS * 1000.0)
	_enter_phase(Phase.PANEL)
	set_process(true)


## Land every counter on its final value and hand focus to the primary button.
## Called by any input during the reveal, and safe to call at any time.
func skip_reveal() -> void:
	if _phase == Phase.DONE:
		return
	_panel.modulate.a = 1.0
	for i in _rows.size():
		_row_boxes[i].modulate.a = 1.0
		_row_values[i].text = _rows[i].text_at(1.0)
	if _data != null:
		_color_total_label.text = "%d" % _data.color_total
		_balance_label.text = tr("SUMMARY_BALANCE").format([_data.new_balance])
	_enter_phase(Phase.DONE)


func is_revealing() -> bool:
	return _phase != Phase.IDLE and _phase != Phase.DONE


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventMouseButton
			or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if not event.is_pressed():
		return
	# §5.1: the first 0.5 seconds swallow everything, held keys included.
	if Time.get_ticks_msec() < _input_unlock_msec:
		accept_event()
		return
	if is_revealing():
		accept_event()
		skip_reveal()


func _process(_delta: float) -> void:
	var elapsed := (Time.get_ticks_msec() - _phase_start_msec) / 1000.0
	match _phase:
		Phase.PANEL:
			var t := clampf(elapsed / PANEL_IN_SECONDS, 0.0, 1.0)
			_panel.modulate.a = t
			if t >= 1.0:
				_enter_phase(Phase.ROWS)
		Phase.ROWS:
			_advance_rows(elapsed)
		Phase.COLOR:
			var t2 := clampf(elapsed / COLOR_COUNT_SECONDS, 0.0, 1.0)
			_color_total_label.text = "%d" % int(round(_data.color_total * t2))
			var shown := _data.new_balance - _data.color_total + int(round(_data.color_total * t2))
			_balance_label.text = tr("SUMMARY_BALANCE").format([shown])
			if t2 >= 1.0:
				_enter_phase(Phase.DONE)
		_:
			set_process(false)


## Rows reveal in order, `step` apart, each counting up over its own step.
## `total_seconds = min(0.15 × visible_rows, 2.0)` (Formulas, save-and-settings).
func _advance_rows(elapsed: float) -> void:
	var count := _rows.size()
	if count == 0:
		_enter_phase(Phase.COLOR)
		return
	var step := minf(ROW_STEP_SECONDS, ROWS_TOTAL_CAP_SECONDS / float(count))
	for i in count:
		var row_progress := clampf((elapsed - i * step) / step, 0.0, 1.0)
		if row_progress <= 0.0:
			continue
		if _row_boxes[i].modulate.a == 0.0:
			UISound.tick()
		_row_boxes[i].modulate.a = 1.0
		_row_values[i].text = _rows[i].text_at(row_progress)
	if elapsed >= step * count:
		_enter_phase(Phase.COLOR)


func _enter_phase(phase: Phase) -> void:
	_phase = phase
	_phase_start_msec = Time.get_ticks_msec()
	if phase == Phase.DONE:
		set_process(false)
		_set_buttons_active(true)
		_primary_button.grab_focus()


func _set_buttons_active(active: bool) -> void:
	_button_row.modulate.a = 1.0 if active else 0.0
	for button in [_primary_button, _secondary_button, _tertiary_button]:
		button.disabled = not active


func _add_row(parent: VBoxContainer, row: UISummaryRow) -> void:
	var line := HBoxContainer.new()
	var label := Label.new()
	label.text = tr(row.label_key).format(row.label_args)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := Label.new()
	value.text = row.text_at(0.0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.custom_minimum_size.x = 140.0
	if row.emphasis:
		label.add_theme_font_size_override(&"font_size", 24)
		value.add_theme_font_size_override(&"font_size", 24)
	line.add_child(label)
	line.add_child(value)
	line.modulate.a = 0.0
	parent.add_child(line)
	_rows.append(row)
	_row_boxes.append(line)
	_row_values.append(value)


func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _accent_for(variant: RunSummaryData.Variant) -> Color:
	match variant:
		RunSummaryData.Variant.VICTORY:
			return Color(1.0, 0.84, 0.35)
		RunSummaryData.Variant.ABANDON:
			return Color(0.55, 0.55, 0.60)
		_:
			return Color(0.36, 0.36, 0.42)


func _on_primary() -> void:
	UISound.confirm()
	one_more_run.emit()


func _on_secondary() -> void:
	UISound.confirm()
	to_loadout.emit()


func _on_tertiary() -> void:
	UISound.confirm()
	to_menu.emit()
