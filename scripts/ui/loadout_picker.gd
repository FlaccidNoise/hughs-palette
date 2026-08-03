class_name LoadoutPickerScreen
extends MenuScreen

## Pre-run loadout: four spells out of the unlocked pool, locked for the run
## (docs/spell-system-design.md, Unlock Rules).
##
## The grid is the whole 36-spell pool, six colours by six tiers, so the player
## can always see how much of the collection is still ahead of them. Ownership
## is decided by whoever holds the profile and arrives as `UISpellEntry.state`
## — this screen never reads a save file and never buys anything. Buying lives
## on the spend screen.

signal loadout_confirmed(spells: Array[StringName])

const SLOT_COUNT := MetaCatalog.LOADOUT_SLOTS

@onready var _slot_row: HBoxContainer = %SlotRow
@onready var _rows: VBoxContainer = %SpellRows
@onready var _confirm_button: Button = %ConfirmButton
@onready var _detail_label: Label = %DetailLabel

var _slots: Array[Button] = []
var _selected: Array[StringName] = []
var _entries: Array[UISpellEntry] = []
## StringName -> Button.
var _cells: Dictionary = {}
## One inner array of tier buttons per colour, for focus wiring.
var _cell_grid: Array[Array] = []


func _ready() -> void:
	super._ready()
	for child in _slot_row.get_children():
		var button := child as Button
		if button != null:
			var index := _slots.size()
			_slots.append(button)
			button.pressed.connect(_on_slot_pressed.bind(index))
			button.focus_entered.connect(UISound.move)
	_confirm_button.pressed.connect(_on_confirm_pressed)
	_confirm_button.focus_entered.connect(UISound.move)
	_selected.resize(SLOT_COUNT)


## `entries` is the full pool with its per-spell state. `preselected` is the
## loadout to start from — the profile's `last_loadout`, or the four starters
## on a fresh profile. Ids that are not owned are dropped rather than shown as
## a phantom equip.
func populate(entries: Array[UISpellEntry], preselected: Array[StringName] = []) -> void:
	_entries = entries
	_build_grid()

	var wanted := preselected
	if wanted.is_empty():
		wanted = MetaCatalog.STARTER_SPELLS.duplicate()
	_selected.clear()
	_selected.resize(SLOT_COUNT)
	var slot := 0
	for id in wanted:
		if slot >= SLOT_COUNT:
			break
		var entry := _entry_for(id)
		if entry != null and entry.is_owned() and not _selected.has(id):
			_selected[slot] = id
			slot += 1

	_refresh()
	focus_initial()


func selected_spells() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in _selected:
		if id != &"":
			out.append(id)
	return out


func _build_grid() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_cells.clear()
	_cell_grid.clear()

	# Row per colour, column per tier, so a colour line reads left to right and
	# the sequential prerequisite is visible as a wall. The row is labelled with
	# the colour's name, not just tinted, so the grouping survives a colourblind
	# palette.
	for color_index in MetaCatalog.COLOR_COUNT:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)

		var swatch := ColorRect.new()
		swatch.color = MetaCatalog.color_of(color_index)
		swatch.custom_minimum_size = Vector2(5, 0)
		row.add_child(swatch)

		var color_label := Label.new()
		color_label.text = tr(MetaCatalog.color_name_key(color_index))
		color_label.custom_minimum_size.x = 80.0
		color_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(color_label)

		var tier_cells: Array[Button] = []
		for spell in MetaCatalog.spells_in_color(color_index):
			var id: StringName = spell["id"]
			var cell := Button.new()
			cell.custom_minimum_size = Vector2(150, 58)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.clip_text = false
			cell.name = String(id)
			cell.pressed.connect(_on_cell_pressed.bind(id))
			cell.focus_entered.connect(_on_cell_focused.bind(id))
			row.add_child(cell)
			tier_cells.append(cell)
			_cells[id] = cell

		_rows.add_child(row)
		_cell_grid.append(tier_cells)


func _refresh() -> void:
	for i in SLOT_COUNT:
		var id: StringName = _selected[i] if i < _selected.size() else &""
		if id == &"":
			_slots[i].text = tr("LOADOUT_SLOT_EMPTY").format([i + 1])
		else:
			_slots[i].text = "%d. %s" % [i + 1, tr(_name_key(id))]

	for entry in _entries:
		var cell: Button = _cells.get(entry.id)
		if cell == null:
			continue
		cell.text = "%s\n%s" % [tr(entry.name_key), _state_marker(entry)]
		# A spell you cannot equip is not pressable, whatever the reason.
		cell.disabled = not entry.is_owned()
		cell.modulate = Color(1, 1, 1, 1) if entry.is_owned() else Color(1, 1, 1, 0.55)

	var filled := selected_spells().size()
	_confirm_button.disabled = filled < SLOT_COUNT
	_confirm_button.text = tr("LOADOUT_CONFIRM").format([filled, SLOT_COUNT])
	_link_focus()


## Equipped state and ownership are both spelled out in text, so nothing on
## this grid is carried by colour alone.
func _state_marker(entry: UISpellEntry) -> String:
	if _selected.has(entry.id):
		return tr("LOADOUT_MARK_EQUIPPED")
	match entry.state:
		UISpellEntry.State.OWNED:
			return tr("LOADOUT_MARK_OWNED")
		UISpellEntry.State.LOCKED:
			return tr("LOADOUT_MARK_LOCKED")
		_:
			return tr("LOADOUT_MARK_COST").format([entry.cost])


func _on_cell_pressed(id: StringName) -> void:
	var entry := _entry_for(id)
	if entry == null or not entry.is_owned():
		UISound.denied()
		return
	var existing := _selected.find(id)
	if existing != -1:
		# Second press unequips. No duplicates, so this is unambiguous.
		_selected[existing] = &""
		_compact_slots()
		UISound.back()
		_refresh()
		return
	var free_slot := _selected.find(&"")
	if free_slot == -1:
		UISound.denied()
		_detail_label.text = tr("LOADOUT_FULL")
		return
	_selected[free_slot] = id
	UISound.confirm()
	_refresh()


func _on_cell_focused(id: StringName) -> void:
	UISound.move()
	var entry := _entry_for(id)
	if entry == null:
		return
	_detail_label.text = tr("LOADOUT_DETAIL").format([
		tr(entry.name_key), tr(MetaCatalog.color_name_key(entry.color_index)), entry.tier])


func _on_slot_pressed(index: int) -> void:
	if _selected[index] == &"":
		UISound.denied()
		return
	_selected[index] = &""
	_compact_slots()
	UISound.back()
	_refresh()


func _on_confirm_pressed() -> void:
	var chosen := selected_spells()
	if chosen.size() < SLOT_COUNT:
		UISound.denied()
		return
	UISound.confirm()
	loadout_confirmed.emit(chosen)


## Keep the chosen spells left-packed so slot numbers match the skill bar.
func _compact_slots() -> void:
	var packed := selected_spells()
	_selected.clear()
	_selected.resize(SLOT_COUNT)
	for i in packed.size():
		_selected[i] = packed[i]


func _entry_for(id: StringName) -> UISpellEntry:
	for entry in _entries:
		if entry.id == id:
			return entry
	return null


func _name_key(id: StringName) -> String:
	var entry := _entry_for(id)
	if entry != null:
		return entry.name_key
	var spell := MetaCatalog.spell_by_id(id)
	return spell.get("name_key", "")


## Tiers wrap left to right within a colour, colours wrap top to bottom, the
## top row reaches the slot buttons and the bottom row reaches Confirm, so a pad
## never gets stranded in a corner.
func _link_focus() -> void:
	var slot_controls: Array[Control] = []
	for slot in _slots:
		slot_controls.append(slot)
	MenuScreen.link_focus_row(slot_controls)

	var rows := _cell_grid.size()
	if rows == 0:
		return
	var columns: int = (_cell_grid[0] as Array).size()
	for r in rows:
		for c in columns:
			var cell: Button = _cell_grid[r][c]
			cell.focus_neighbor_left = cell.get_path_to(_cell_grid[r][(c - 1 + columns) % columns])
			cell.focus_neighbor_right = cell.get_path_to(_cell_grid[r][(c + 1) % columns])
			if r == 0:
				cell.focus_neighbor_top = cell.get_path_to(_slots[mini(c, _slots.size() - 1)])
			else:
				cell.focus_neighbor_top = cell.get_path_to(_cell_grid[r - 1][c])
			if r == rows - 1:
				cell.focus_neighbor_bottom = cell.get_path_to(_confirm_button)
			else:
				cell.focus_neighbor_bottom = cell.get_path_to(_cell_grid[r + 1][c])

	for slot in _slots:
		slot.focus_neighbor_bottom = slot.get_path_to(_cell_grid[0][0])
	_confirm_button.focus_neighbor_top = _confirm_button.get_path_to(_cell_grid[rows - 1][0])
