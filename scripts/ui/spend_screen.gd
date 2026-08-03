class_name SpendScreen
extends MenuScreen

## Between-run Color spending (docs/color-economy.md).
##
## Two sinks: 36 spell unlocks laid out as six colour columns by six tiers, and
## eight permanent stat tracks. Spell tiers are sequential within a colour, so
## a column shows exactly one buyable cell — the tier above the last one owned
## — and everything past it is locked at any price.
##
## Prices come from `MetaCatalog`, never from a literal in this file. Ownership
## and affordability for spells arrive as `UISpellEntry.state` from whoever
## holds the profile. This screen never reads or writes a save, and a purchase
## leaves as `purchase_requested`; the balance only changes when the owner
## calls `populate()` again.

signal purchase_requested(item_id: StringName)

@onready var _balance_label: Label = %BalanceLabel
@onready var _spell_columns: HBoxContainer = %SpellColumns
@onready var _stat_rows: VBoxContainer = %StatRows
@onready var _detail_label: Label = %DetailLabel
@onready var _back_button: Button = %BackButton

var _balance: int = 0
## StringName -> Button, for both spell cells and stat buy buttons.
var _buttons: Dictionary = {}
## color_index -> Array[Button], tier order.
var _spell_grid: Array[Array] = []
var _stat_buttons: Array[Button] = []
var _focused_id: StringName = &""


func _ready() -> void:
	super._ready()
	_back_button.pressed.connect(_on_back)
	_back_button.focus_entered.connect(UISound.move)


## `stat_ranks` maps a track id to the number of ranks already owned. Whether
## the next rank is affordable is just `cost <= balance`, so it is derived here
## rather than passed in — unlike spells, there is no prerequisite rule to get
## wrong.
func populate(balance: int, spells: Array[UISpellEntry], stat_ranks: Dictionary) -> void:
	_balance = balance
	_balance_label.text = tr("SPEND_BALANCE").format([balance])
	_build_spell_columns(spells)
	_build_stat_rows(stat_ranks)
	_link_focus()
	_restore_focus()


func _build_spell_columns(spells: Array[UISpellEntry]) -> void:
	for child in _spell_columns.get_children():
		_spell_columns.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_spell_grid.clear()

	var by_id: Dictionary = {}
	for entry in spells:
		by_id[entry.id] = entry

	for color_index in MetaCatalog.COLOR_COUNT:
		var column := VBoxContainer.new()
		column.add_theme_constant_override(&"separation", 6)
		var header := Label.new()
		header.text = tr(MetaCatalog.color_name_key(color_index))
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# The colour swatch is decoration; the colour's name is the real label.
		var swatch := ColorRect.new()
		swatch.color = MetaCatalog.color_of(color_index)
		swatch.custom_minimum_size = Vector2(0, 5)
		column.add_child(swatch)
		column.add_child(header)

		var tier_buttons: Array[Button] = []
		for spell in MetaCatalog.spells_in_color(color_index):
			var id: StringName = spell["id"]
			var button := Button.new()
			button.custom_minimum_size = Vector2(180, 56)
			button.clip_text = false
			button.name = String(id)
			var entry: UISpellEntry = by_id.get(id)
			_apply_spell_state(button, spell, entry)
			button.pressed.connect(_on_spell_pressed.bind(id, entry))
			button.focus_entered.connect(_on_item_focused.bind(id, _spell_detail(spell, entry)))
			column.add_child(button)
			tier_buttons.append(button)
			_buttons[id] = button

		_spell_columns.add_child(column)
		_spell_grid.append(tier_buttons)


func _apply_spell_state(button: Button, spell: Dictionary, entry: UISpellEntry) -> void:
	var tier: int = spell["tier"]
	var name_text := tr(spell["name_key"])
	var cost := MetaCatalog.tier_cost(tier)
	if entry == null:
		button.text = "T%d %s\n%s" % [tier, name_text, tr("SPEND_MARK_LOCKED")]
		button.disabled = true
		button.modulate = Color(1, 1, 1, 0.5)
		return
	match entry.state:
		UISpellEntry.State.OWNED:
			button.text = "T%d %s\n%s" % [tier, name_text, tr("SPEND_MARK_OWNED")]
			button.disabled = true
			button.modulate = Color(1, 1, 1, 1)
		UISpellEntry.State.AFFORDABLE:
			# The one buyable cell in the column, called out in text as well as
			# by being the only enabled button.
			button.text = "T%d %s\n%s" % [tier, name_text,
				tr("SPEND_MARK_BUY").format([entry.cost if entry.cost > 0 else cost])]
			button.disabled = false
			button.modulate = Color(1, 1, 1, 1)
		UISpellEntry.State.UNAFFORDABLE:
			button.text = "T%d %s\n%s" % [tier, name_text,
				tr("SPEND_MARK_SHORT").format([(entry.cost if entry.cost > 0 else cost) - _balance])]
			button.disabled = true
			button.modulate = Color(1, 1, 1, 0.8)
		_:
			button.text = "T%d %s\n%s" % [tier, name_text, tr("SPEND_MARK_LOCKED")]
			button.disabled = true
			button.modulate = Color(1, 1, 1, 0.5)


func _build_stat_rows(stat_ranks: Dictionary) -> void:
	for child in _stat_rows.get_children():
		_stat_rows.remove_child(child)
		child.queue_free()
	_stat_buttons.clear()

	for track in MetaCatalog.STAT_TRACKS:
		var track_id: StringName = track["id"]
		var costs: Array = track["costs"]
		var owned: int = stat_ranks.get(track_id, 0)

		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 12)

		var name_label := Label.new()
		name_label.text = tr(track["name_key"])
		name_label.custom_minimum_size.x = 180.0
		row.add_child(name_label)

		var effect_label := Label.new()
		effect_label.text = tr(track["effect_key"])
		effect_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(effect_label)

		var pips := Label.new()
		pips.text = "%s  %d/%d" % [_rank_pips(owned, costs.size()), owned, costs.size()]
		row.add_child(pips)

		var buy := Button.new()
		buy.custom_minimum_size = Vector2(200, 40)
		var cost := MetaCatalog.stat_rank_cost(track_id, owned)
		if cost < 0:
			buy.text = tr("SPEND_STAT_MAXED")
			buy.disabled = true
		elif cost > _balance:
			buy.text = tr("SPEND_MARK_SHORT").format([cost - _balance])
			buy.disabled = true
		else:
			buy.text = tr("SPEND_MARK_BUY").format([cost])
			buy.disabled = false
		var item_id := MetaCatalog.stat_purchase_id(track_id, owned + 1)
		buy.name = String(item_id)
		buy.pressed.connect(_on_stat_pressed.bind(item_id, cost))
		buy.focus_entered.connect(_on_item_focused.bind(item_id,
			tr("SPEND_STAT_DETAIL").format([tr(track["name_key"]), tr(track["effect_key"])])))
		row.add_child(buy)

		_stat_rows.add_child(row)
		_stat_buttons.append(buy)
		_buttons[item_id] = buy


## Filled and empty ranks as text, so rank progress is never colour-only.
func _rank_pips(owned: int, total: int) -> String:
	var out := ""
	for i in total:
		out += "●" if i < owned else "○"
	return out


func _spell_detail(spell: Dictionary, entry: UISpellEntry) -> String:
	var color_name := tr(MetaCatalog.color_name_key(spell["color"]))
	if entry != null and entry.state == UISpellEntry.State.LOCKED:
		return tr("SPEND_DETAIL_LOCKED").format([tr(spell["name_key"]), color_name, spell["tier"]])
	return tr("SPEND_DETAIL").format([tr(spell["name_key"]), color_name, spell["tier"],
		MetaCatalog.tier_cost(spell["tier"])])


func _on_spell_pressed(id: StringName, entry: UISpellEntry) -> void:
	if entry == null or not entry.is_buyable():
		UISound.denied()
		return
	_focused_id = id
	UISound.purchase()
	purchase_requested.emit(id)


func _on_stat_pressed(item_id: StringName, cost: int) -> void:
	if cost < 0 or cost > _balance:
		UISound.denied()
		return
	_focused_id = item_id
	UISound.purchase()
	purchase_requested.emit(item_id)


func _on_item_focused(id: StringName, detail: String) -> void:
	_focused_id = id
	_detail_label.text = detail
	UISound.move()


func focus_initial() -> void:
	if _restore_focus():
		return
	super.focus_initial()


## After a purchase the whole screen is rebuilt, so put focus back where the
## player left it instead of throwing them to the top-left corner.
func _restore_focus() -> bool:
	var button: Button = _buttons.get(_focused_id)
	if button != null and not button.disabled and button.is_visible_in_tree():
		button.grab_focus()
		return true
	for column in _spell_grid:
		for cell in column:
			if not (cell as Button).disabled:
				(cell as Button).grab_focus()
				return true
	for stat_button in _stat_buttons:
		if not stat_button.disabled:
			stat_button.grab_focus()
			return true
	if _back_button.is_visible_in_tree():
		_back_button.grab_focus()
		return true
	return false


## Columns wrap left to right, tiers wrap top to bottom, the bottom tier row
## reaches the stat tracks, and the last stat track reaches Back.
func _link_focus() -> void:
	var columns := _spell_grid.size()
	if columns == 0:
		return
	var tiers: int = (_spell_grid[0] as Array).size()
	for c in columns:
		for t in tiers:
			var cell: Button = _spell_grid[c][t]
			var left: Button = _spell_grid[(c - 1 + columns) % columns][t]
			var right: Button = _spell_grid[(c + 1) % columns][t]
			cell.focus_neighbor_left = cell.get_path_to(left)
			cell.focus_neighbor_right = cell.get_path_to(right)
			if t > 0:
				cell.focus_neighbor_top = cell.get_path_to(_spell_grid[c][t - 1])
			if t < tiers - 1:
				cell.focus_neighbor_bottom = cell.get_path_to(_spell_grid[c][t + 1])
			elif not _stat_buttons.is_empty():
				cell.focus_neighbor_bottom = cell.get_path_to(_stat_buttons[0])

	var stat_controls: Array[Control] = []
	for stat_button in _stat_buttons:
		stat_controls.append(stat_button)
	MenuScreen.link_focus_column(stat_controls)
	if not _stat_buttons.is_empty():
		var first_stat := _stat_buttons[0]
		first_stat.focus_neighbor_top = first_stat.get_path_to(_spell_grid[0][tiers - 1])
		var last_stat := _stat_buttons[_stat_buttons.size() - 1]
		last_stat.focus_neighbor_bottom = last_stat.get_path_to(_back_button)
		_back_button.focus_neighbor_top = _back_button.get_path_to(last_stat)


func _on_back() -> void:
	UISound.back()
	back_requested.emit()
