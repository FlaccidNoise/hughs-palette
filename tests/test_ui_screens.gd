extends Node

## Headless harness for the M1 UI screens.
##
## Run it directly:
##   Godot --path . --headless res://tests/test_ui_screens.tscn
##
## Each screen is exercised the way the orchestrator will drive it: populate
## with data, poke a control, watch for the signal. Focus is asserted on every
## screen because a screen that opens with nothing focused is unusable with a
## gamepad (docs/controller-input.md §3.3).

const SAMPLE := preload("res://tests/ui_sample_data.gd")

const CARD_SELECT := preload("res://scenes/ui/card_select.tscn")
const RUN_SUMMARY := preload("res://scenes/ui/run_summary.tscn")
const LOADOUT_PICKER := preload("res://scenes/ui/loadout_picker.tscn")
const MAIN_MENU := preload("res://scenes/ui/main_menu.tscn")
const PAUSE_MENU := preload("res://scenes/ui/pause_menu.tscn")
const SPEND_SCREEN := preload("res://scenes/ui/spend_screen.tscn")
const SETTINGS_PANEL := preload("res://scenes/ui/settings_panel.tscn")

var _passes: int = 0
var _failures: PackedStringArray = []

## Signal tallies. A lambda captures a local `int` by value, so a counter has
## to live somewhere the lambda can reach through `self`.
var _events: Dictionary = {}


func _ready() -> void:
	# The harness has to keep running while a screen holds the tree paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame

	await _test_card_select()
	await _test_run_summary()
	await _test_loadout_picker()
	await _test_main_menu()
	await _test_pause_menu()
	await _test_spend_screen()
	await _test_settings_panel()
	_test_localization_keys_resolve()

	print("")
	print("=== UI SCREENS: %d passed, %d failed ===" % [_passes, _failures.size()])
	for failure in _failures:
		print("  FAIL %s" % failure)
	get_tree().quit(1 if _failures.size() > 0 else 0)


# ---------------------------------------------------------------------------
# Card select
# ---------------------------------------------------------------------------

func _test_card_select() -> void:
	var screen: CardSelectScreen = CARD_SELECT.instantiate()
	add_child(screen)
	await get_tree().process_frame

	_check("test_card_select_visible_pauses_tree", get_tree().paused,
		"pauses_tree is set, so showing the prompt must pause gameplay")

	var chosen: Array[Dictionary] = []
	var banished: Array[Dictionary] = []
	screen.card_chosen.connect(func(card: Dictionary) -> void: chosen.append(card))
	screen.reroll_requested.connect(func() -> void: _bump("reroll"))
	screen.banish_requested.connect(func(card: Dictionary) -> void: banished.append(card))

	screen.populate(SAMPLE.cards(), 1, 1, 6)
	await get_tree().process_frame

	var focus_owner := screen.get_viewport().gui_get_focus_owner()
	_check("test_card_select_populate_focuses_a_card", focus_owner is CardPanel,
		"focus landed on %s" % focus_owner)

	var first_card := _find(screen, "Card1") as CardPanel
	_check("test_card_select_card_shows_localized_title",
		_label_text(first_card, "TitleLabel") == "Max HP Up",
		"title read '%s'" % _label_text(first_card, "TitleLabel"))
	_check("test_card_select_card_body_fills_placeholders",
		_label_text(first_card, "BodyLabel") == "+15 maximum HP.",
		"body read '%s'" % _label_text(first_card, "BodyLabel"))

	# A colour card's body takes {1} as well, and the card data carries a key
	# for it rather than English, so the screen has to substitute the name.
	var color_card := _find(screen, "Card3") as CardPanel
	_check("test_card_select_color_card_body_substitutes_the_colour_name",
		_label_text(color_card, "BodyLabel")
			== "+15% damage for every Red spell you have equipped.",
		"body read '%s'" % _label_text(color_card, "BodyLabel"))
	_check("test_card_select_color_card_states_its_colour_as_text",
		_label_text(color_card, "KindLabel") == "Red",
		"the accent stripe must not be the only colour cue; kind read '%s'"
			% _label_text(color_card, "KindLabel"))

	# The dictionary comes back byte-for-byte, so the caller can hand it
	# straight to LevelSystem.apply_card() with no lookup in between.
	first_card.pressed.emit()
	_check("test_card_select_press_card_returns_the_same_dictionary",
		chosen.size() == 1 and chosen[0] == SAMPLE.cards()[0],
		"got %s" % [chosen])

	var reroll_button := _find(screen, "RerollButton") as Button
	reroll_button.pressed.emit()
	_check("test_card_select_reroll_with_charge_emits_request", _count("reroll") == 1,
		"got %d emissions" % _count("reroll"))

	var banish_button := _find(screen, "BanishButton") as Button
	banish_button.pressed.emit()
	_check("test_card_select_banish_emits_focused_card",
		banished.size() == 1 and banished[0].get("id") == "max_hp_15",
		"got %s" % [banished])

	screen.set_charges(0, 0)
	_check("test_card_select_zero_charges_disables_both_buttons",
		reroll_button.disabled and banish_button.disabled,
		"reroll disabled=%s banish disabled=%s" % [reroll_button.disabled, banish_button.disabled])

	reroll_button.pressed.emit()
	_check("test_card_select_reroll_without_charge_emits_nothing", _count("reroll") == 1,
		"charge count went to %d, so a spent charge still fired" % _count("reroll"))

	screen.populate(SAMPLE.cards().slice(0, 2), 1, 1)
	await get_tree().process_frame
	var third_card := _find(screen, "Card3") as CardPanel
	_check("test_card_select_short_hand_hides_spare_panel", not third_card.visible,
		"third panel visible=%s" % third_card.visible)

	await _check_real_card_pool_renders(screen)
	_teardown(screen)


## The sample cards above are hand-written. This one feeds the screen the
## actual pool from `data/level_cards.json`, which is where a key added by the
## level-up system but missing from `locale/en.po` would otherwise slip through
## and reach a player as raw SCREAMING_SNAKE text.
func _check_real_card_pool_renders(screen: CardSelectScreen) -> void:
	var raw := FileAccess.get_file_as_string("res://data/level_cards.json")
	var parsed = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		_check("test_card_select_real_pool_renders_without_raw_keys", false,
			"could not parse res://data/level_cards.json")
		return

	var pool: Array = []
	for card in (parsed.get("general_cards", []) as Array):
		pool.append(card)
	# Colour templates are stamped per colour by LevelSystem; stamp one here.
	for template in (parsed.get("color_card_templates", []) as Array):
		var card: Dictionary = (template as Dictionary).duplicate()
		card["color"] = "red"
		card["kind_key"] = (parsed.get("color_kind_keys", {}) as Dictionary).get("red", "")
		pool.append(card)

	var unresolved: PackedStringArray = []
	var slots := CardSelectScreen.CARD_SLOTS
	for i in range(0, pool.size(), slots):
		screen.populate(pool.slice(i, i + slots), 1, 1)
		await get_tree().process_frame
		for panel_name in ["Card1", "Card2", "Card3"]:
			var panel := _find(screen, panel_name) as CardPanel
			if not panel.visible:
				continue
			for label_name in ["TitleLabel", "BodyLabel", "KindLabel"]:
				var text := _label_text(panel, label_name)
				if text.is_empty() or text == text.to_upper():
					unresolved.append("%s.%s = '%s'" % [panel.card.get("id", "?"),
						label_name, text])

	_check("test_card_select_real_pool_renders_without_raw_keys", unresolved.is_empty(),
		"%d cards checked, unresolved: %s" % [pool.size(), ", ".join(unresolved)])


# ---------------------------------------------------------------------------
# Run summary
# ---------------------------------------------------------------------------

func _test_run_summary() -> void:
	var screen: RunSummaryScreen = RUN_SUMMARY.instantiate()
	add_child(screen)
	await get_tree().process_frame

	screen.one_more_run.connect(func() -> void: _bump("one_more"))
	screen.to_loadout.connect(func() -> void: _bump("to_loadout"))
	screen.to_menu.connect(func() -> void: _bump("to_menu"))

	var data := SAMPLE.run_summary(RunSummaryData.Variant.DEATH)
	screen.populate(data)
	await get_tree().process_frame

	_check("test_run_summary_death_headline_is_not_a_fail_screen",
		_label_text(screen, "Headline") == "The color faded.",
		"headline read '%s'" % _label_text(screen, "Headline"))

	var primary := _find(screen, "PrimaryButton") as Button
	_check("test_run_summary_buttons_disabled_before_reveal", primary.disabled,
		"primary disabled=%s" % primary.disabled)

	screen.play_reveal()
	_check("test_run_summary_play_reveal_starts_the_choreography", screen.is_revealing(),
		"is_revealing=%s" % screen.is_revealing())

	# §5.1: input inside the first 0.5s does nothing at all.
	screen._unhandled_input(_key_event(KEY_SPACE))
	_check("test_run_summary_input_lockout_ignores_early_input", screen.is_revealing(),
		"reveal was skipped during the lockout window")

	# Past the lockout, any input completes every counter in the same frame.
	await get_tree().create_timer(0.6, true, false, true).timeout
	screen._unhandled_input(_key_event(KEY_SPACE))
	_check("test_run_summary_input_after_lockout_completes_all_counters",
		not screen.is_revealing(), "reveal still running after input")

	var restorations_value := _row_value(screen, "StatRows", 0)
	_check("test_run_summary_skip_lands_every_row_on_its_final_value",
		restorations_value == "214", "first row read '%s'" % restorations_value)
	_check("test_run_summary_skip_lands_color_total",
		_label_text(screen, "ColorTotalLabel") == "83",
		"color total read '%s'" % _label_text(screen, "ColorTotalLabel"))
	_check("test_run_summary_skip_lands_new_balance",
		_label_text(screen, "BalanceLabel") == "Balance 1046",
		"balance read '%s'" % _label_text(screen, "BalanceLabel"))

	await get_tree().process_frame
	_check("test_run_summary_reveal_end_focuses_one_more_run",
		screen.get_viewport().gui_get_focus_owner() == primary,
		"focus landed on %s" % screen.get_viewport().gui_get_focus_owner())
	_check("test_run_summary_reveal_end_enables_buttons", not primary.disabled,
		"primary disabled=%s" % primary.disabled)

	primary.pressed.emit()
	_check("test_run_summary_primary_emits_one_more_run", _count("one_more") == 1,
		"got %d emissions" % _count("one_more"))
	(_find(screen, "SecondaryButton") as Button).pressed.emit()
	_check("test_run_summary_secondary_emits_to_loadout", _count("to_loadout") == 1,
		"got %d emissions" % _count("to_loadout"))
	(_find(screen, "TertiaryButton") as Button).pressed.emit()
	_check("test_run_summary_tertiary_emits_to_menu", _count("to_menu") == 1,
		"got %d emissions" % _count("to_menu"))

	_check("test_run_summary_death_shows_cause_of_death_row",
		(_find(screen, "CauseLabel") as Label).visible
			and _label_text(screen, "CauseLabel") == "Felled by Megablob — Seismic Slam (30)",
		"cause read '%s'" % _label_text(screen, "CauseLabel"))

	screen.populate(SAMPLE.run_summary(RunSummaryData.Variant.ABANDON))
	await get_tree().process_frame
	_check("test_run_summary_abandon_hides_cause_of_death_row",
		not (_find(screen, "CauseLabel") as Label).visible,
		"cause row was still visible on the abandon variant")
	_check("test_run_summary_abandon_keeps_the_highlight",
		(_find(screen, "HighlightBox") as Control).visible,
		"a personal best set before abandoning is still a personal best")

	var victory := SAMPLE.run_summary(RunSummaryData.Variant.VICTORY)
	screen.populate(victory)
	await get_tree().process_frame
	_check("test_run_summary_victory_headline_names_the_boss",
		_label_text(screen, "Headline") == "Megablob restored.",
		"headline read '%s'" % _label_text(screen, "Headline"))
	_check("test_run_summary_victory_ladder_replaces_the_teaser",
		_label_text(screen, "TeaserLabel") == "The Sketch is now available.",
		"teaser read '%s'" % _label_text(screen, "TeaserLabel"))
	_check("test_run_summary_victory_relabels_the_secondary_button",
		(_find(screen, "SecondaryButton") as Button).text == "Choose Next Boss",
		"secondary read '%s'" % (_find(screen, "SecondaryButton") as Button).text)

	var failed := SAMPLE.run_summary(RunSummaryData.Variant.DEATH)
	failed.save_error_key = "SUMMARY_SAVE_FAILED"
	failed.save_error_args = ["disk full"]
	screen.populate(failed)
	screen.skip_reveal()
	await get_tree().process_frame
	_check("test_run_summary_failed_save_shows_banner_and_still_enables_buttons",
		(_find(screen, "SaveErrorLabel") as Label).visible and not primary.disabled,
		"a failed save must never trap the player on this screen")

	_teardown(screen)


# ---------------------------------------------------------------------------
# Loadout picker
# ---------------------------------------------------------------------------

func _test_loadout_picker() -> void:
	var screen: LoadoutPickerScreen = LOADOUT_PICKER.instantiate()
	add_child(screen)
	await get_tree().process_frame

	var confirmed: Array = []
	screen.loadout_confirmed.connect(func(spells: Array) -> void: confirmed.append(spells))

	var owned := SAMPLE.starter_owned()
	screen.populate(SAMPLE.spell_entries(0, owned))
	await get_tree().process_frame

	_check("test_loadout_picker_starters_are_prefilled",
		screen.selected_spells().size() == 4,
		"prefilled %d slots" % screen.selected_spells().size())
	_check("test_loadout_picker_focuses_a_control",
		screen.get_viewport().gui_get_focus_owner() != null,
		"nothing had focus")

	var confirm := _find(screen, "ConfirmButton") as Button
	_check("test_loadout_picker_full_loadout_enables_confirm", not confirm.disabled,
		"confirm disabled=%s" % confirm.disabled)

	var splat := _find(screen, "red_t1_splat_shot") as Button
	splat.pressed.emit()
	await get_tree().process_frame
	_check("test_loadout_picker_second_press_unequips",
		screen.selected_spells().size() == 3,
		"selection is %s" % [screen.selected_spells()])
	_check("test_loadout_picker_partial_loadout_disables_confirm", confirm.disabled,
		"confirm disabled=%s" % confirm.disabled)

	splat.pressed.emit()
	await get_tree().process_frame
	_check("test_loadout_picker_reequip_refills_the_slot",
		screen.selected_spells().size() == 4,
		"selection is %s" % [screen.selected_spells()])
	_check("test_loadout_picker_never_holds_duplicates",
		screen.selected_spells().size() == _unique_count(screen.selected_spells()),
		"selection is %s" % [screen.selected_spells()])

	var locked := _find(screen, "red_t2_ricochet_bolt") as Button
	_check("test_loadout_picker_unowned_spell_is_not_pressable", locked.disabled,
		"an unowned spell must not be equippable")

	confirm.pressed.emit()
	_check("test_loadout_picker_confirm_emits_four_spells",
		confirmed.size() == 1 and (confirmed[0] as Array).size() == 4,
		"got %s" % [confirmed])

	# SaveManager seeds a fresh profile with the four starters as string
	# literals, and MetaCatalog lists them separately. If the two lists drift,
	# a fresh player gets a slot they cannot fill and the first run is
	# unstartable — so assert they agree rather than trusting them to.
	var seeded: Array = SaveManager._default_profile().get("unlocked_spells", [])
	var missing: PackedStringArray = []
	for id in MetaCatalog.STARTER_SPELLS:
		if not seeded.has(String(id)):
			missing.append(String(id))
	_check("test_loadout_picker_starters_match_the_seeded_profile",
		missing.is_empty() and seeded.size() == MetaCatalog.STARTER_SPELLS.size(),
		"profile seeds %s, catalogue expects %s" % [seeded, MetaCatalog.STARTER_SPELLS])

	_teardown(screen)


# ---------------------------------------------------------------------------
# Main menu
# ---------------------------------------------------------------------------

func _test_main_menu() -> void:
	var screen: MainMenuScreen = MAIN_MENU.instantiate()
	add_child(screen)
	await get_tree().process_frame

	screen.play_pressed.connect(func() -> void: _bump("menu_play"))
	screen.resume_pressed.connect(func() -> void: _bump("menu_resume"))
	screen.settings_pressed.connect(func() -> void: _bump("menu_settings"))
	screen.quit_pressed.connect(func() -> void: _bump("menu_quit"))

	screen.set_lifetime_restorations(1482)
	_check("test_main_menu_shows_lifetime_restorations",
		_label_text(screen, "RestorationsLabel") == "1482 townspeople restored",
		"label read '%s'" % _label_text(screen, "RestorationsLabel"))

	var resume_button := _find(screen, "ResumeButton") as Button
	var play_button := _find(screen, "PlayButton") as Button
	_check("test_main_menu_without_suspend_hides_resume", not resume_button.visible,
		"resume visible=%s" % resume_button.visible)
	screen.focus_initial()
	_check("test_main_menu_without_suspend_focuses_new_run",
		screen.get_viewport().gui_get_focus_owner() == play_button,
		"focus landed on %s" % screen.get_viewport().gui_get_focus_owner())

	screen.set_resume_available(7)
	await get_tree().process_frame
	_check("test_main_menu_with_suspend_names_the_resume_wave",
		resume_button.visible and resume_button.text == "Resume Run — Wave 7",
		"resume read '%s'" % resume_button.text)
	screen.focus_initial()
	_check("test_main_menu_with_suspend_focuses_resume",
		screen.get_viewport().gui_get_focus_owner() == resume_button,
		"focus landed on %s" % screen.get_viewport().gui_get_focus_owner())

	screen.set_play_blocked(true, "SAVE_FROM_NEWER_VERSION")
	_check("test_main_menu_save_from_newer_build_disables_new_run",
		play_button.disabled and (_find(screen, "NoticeLabel") as Label).visible,
		"play disabled=%s" % play_button.disabled)

	screen.set_play_blocked(false)
	resume_button.pressed.emit()
	play_button.pressed.emit()
	(_find(screen, "SettingsButton") as Button).pressed.emit()
	(_find(screen, "QuitButton") as Button).pressed.emit()
	_check("test_main_menu_every_item_emits_its_signal",
		_count("menu_resume") == 1 and _count("menu_play") == 1
			and _count("menu_settings") == 1 and _count("menu_quit") == 1,
		"resume=%d play=%d settings=%d quit=%d" % [_count("menu_resume"),
			_count("menu_play"), _count("menu_settings"), _count("menu_quit")])

	_teardown(screen)


# ---------------------------------------------------------------------------
# Pause menu
# ---------------------------------------------------------------------------

func _test_pause_menu() -> void:
	var screen: PauseMenuScreen = PAUSE_MENU.instantiate()
	add_child(screen)
	await get_tree().process_frame

	_check("test_pause_menu_visible_pauses_tree", get_tree().paused,
		"showing the pause menu must pause the tree")

	screen.resume_pressed.connect(func() -> void: _bump("pause_resume"))
	screen.abandon_confirmed.connect(func() -> void: _bump("pause_abandon"))
	screen.quit_confirmed.connect(func() -> void: _bump("pause_quit"))

	screen.set_run_status(7, 512.4, 214, 288)
	screen.set_resume_wave(7)
	screen.set_run_active(true)
	await get_tree().process_frame

	_check("test_pause_menu_run_panel_formats_elapsed_time",
		_label_text(screen, "RunStatusLabel").contains("8:32"),
		"status read '%s'" % _label_text(screen, "RunStatusLabel"))
	_check("test_pause_menu_focuses_resume",
		screen.get_viewport().gui_get_focus_owner() == _find(screen, "ResumeButton"),
		"focus landed on %s" % screen.get_viewport().gui_get_focus_owner())

	var overlay := _find(screen, "ConfirmOverlay") as Control
	var cancel := _find(screen, "ConfirmCancel") as Button
	var accept := _find(screen, "ConfirmAccept") as Button

	(_find(screen, "AbandonButton") as Button).pressed.emit()
	await get_tree().process_frame
	_check("test_pause_menu_abandon_opens_a_confirm", overlay.visible,
		"confirm overlay visible=%s" % overlay.visible)
	_check("test_pause_menu_confirm_defaults_focus_to_cancel",
		screen.get_viewport().gui_get_focus_owner() == cancel,
		"focus landed on %s" % screen.get_viewport().gui_get_focus_owner())
	_check("test_pause_menu_abandon_copy_states_color_is_kept",
		_label_text(screen, "ConfirmBody") == "You will keep the Color earned so far.",
		"body read '%s'" % _label_text(screen, "ConfirmBody"))

	cancel.pressed.emit()
	await get_tree().process_frame
	_check("test_pause_menu_confirm_cancel_emits_nothing",
		not overlay.visible and _count("pause_abandon") == 0,
		"overlay visible=%s abandoned=%d" % [overlay.visible, _count("pause_abandon")])

	(_find(screen, "AbandonButton") as Button).pressed.emit()
	accept.pressed.emit()
	_check("test_pause_menu_confirm_accept_emits_abandon", _count("pause_abandon") == 1,
		"got %d emissions" % _count("pause_abandon"))

	(_find(screen, "QuitButton") as Button).pressed.emit()
	await get_tree().process_frame
	_check("test_pause_menu_quit_copy_names_the_resume_wave",
		_label_text(screen, "ConfirmBody") == "Your run will resume at the start of Wave 7.",
		"body read '%s'" % _label_text(screen, "ConfirmBody"))
	accept.pressed.emit()
	_check("test_pause_menu_quit_confirm_emits_quit", _count("pause_quit") == 1,
		"got %d emissions" % _count("pause_quit"))

	(_find(screen, "ResumeButton") as Button).pressed.emit()
	_check("test_pause_menu_resume_emits_resume", _count("pause_resume") == 1,
		"got %d emissions" % _count("pause_resume"))

	screen.set_run_active(false)
	await get_tree().process_frame
	_check("test_pause_menu_outside_a_run_hides_abandon",
		not (_find(screen, "AbandonButton") as Button).visible,
		"abandon was still visible with no run active")
	(_find(screen, "QuitButton") as Button).pressed.emit()
	_check("test_pause_menu_outside_a_run_quits_without_confirm", _count("pause_quit") == 2,
		"got %d emissions" % _count("pause_quit"))

	# Regression: a HIDDEN pause menu must not consume the pause action. It
	# used to swallow every Escape press leaf-first, so the game never paused.
	screen.visible = false
	await get_tree().process_frame
	var resumes_before := _count("pause_resume")
	_press_escape()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("test_pause_menu_hidden_ignores_pause_action",
		_count("pause_resume") == resumes_before,
		"hidden menu consumed the pause action")

	screen.visible = true
	await get_tree().process_frame
	_press_escape()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("test_pause_menu_visible_pause_action_resumes",
		_count("pause_resume") == resumes_before + 1,
		"visible menu did not react to the pause action")

	_teardown(screen)


func _press_escape() -> void:
	var down := InputEventKey.new()
	down.physical_keycode = KEY_ESCAPE
	down.pressed = true
	Input.parse_input_event(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)


# ---------------------------------------------------------------------------
# Spend screen
# ---------------------------------------------------------------------------

func _test_spend_screen() -> void:
	var screen: SpendScreen = SPEND_SCREEN.instantiate()
	add_child(screen)
	await get_tree().process_frame

	var purchases: Array[StringName] = []
	screen.purchase_requested.connect(func(id: StringName) -> void: purchases.append(id))

	screen.populate(100, SAMPLE.spell_entries(100, SAMPLE.starter_owned()), SAMPLE.stat_ranks())
	await get_tree().process_frame

	_check("test_spend_screen_shows_the_balance",
		_label_text(screen, "BalanceLabel") == "Color 100",
		"balance read '%s'" % _label_text(screen, "BalanceLabel"))

	var t1 := _find(screen, "red_t1_splat_shot") as Button
	var t2 := _find(screen, "red_t2_ricochet_bolt") as Button
	var t3 := _find(screen, "red_t3_crimson_meteor") as Button
	_check("test_spend_screen_owned_tier_is_not_repurchasable", t1.disabled,
		"owned spell was still buyable")
	_check("test_spend_screen_next_tier_is_buyable_when_affordable", not t2.disabled,
		"T2 costs 80 against a balance of 100 and should be buyable")
	_check("test_spend_screen_tier_beyond_the_next_is_locked", t3.disabled,
		"sequential prerequisites must gate T3 behind T2")
	_check("test_spend_screen_locked_tier_says_so_in_text",
		t3.text.ends_with("Locked"), "T3 label read '%s'" % t3.text)

	t2.pressed.emit()
	_check("test_spend_screen_purchase_emits_the_item_id",
		purchases.size() == 1 and purchases[0] == &"red_t2_ricochet_bolt",
		"got %s" % [purchases])

	t3.pressed.emit()
	_check("test_spend_screen_locked_tier_emits_nothing", purchases.size() == 1,
		"got %s" % [purchases])

	# Below the T2 price, the next tier reports the shortfall instead.
	screen.populate(50, SAMPLE.spell_entries(50, SAMPLE.starter_owned()), SAMPLE.stat_ranks())
	await get_tree().process_frame
	var t2_poor := _find(screen, "red_t2_ricochet_bolt") as Button
	_check("test_spend_screen_unaffordable_tier_shows_the_shortfall",
		t2_poor.disabled and t2_poor.text.ends_with("30 more Color"),
		"T2 label read '%s'" % t2_poor.text)

	# Three Vitality ranks are owned, so the next one is rank 4 at 150 Color.
	# Against the current balance of 50 that reads as a shortfall.
	var poor_vitality := _find(screen, "stat_vitality_4") as Button
	_check("test_spend_screen_stat_rank_shortfall_uses_the_per_rank_cost",
		poor_vitality != null and poor_vitality.disabled
			and poor_vitality.text == "100 more Color",
		"label read '%s'" % ("<missing>" if poor_vitality == null else poor_vitality.text))

	screen.populate(1000, SAMPLE.spell_entries(1000, SAMPLE.starter_owned()), SAMPLE.stat_ranks())
	await get_tree().process_frame
	var rich_vitality := _find(screen, "stat_vitality_4") as Button
	_check("test_spend_screen_stat_rank_uses_the_per_rank_cost",
		rich_vitality != null and rich_vitality.text == "Buy — 150",
		"rank 4 of Vitality costs 150; label read '%s'" %
			("<missing>" if rich_vitality == null else rich_vitality.text))
	rich_vitality.pressed.emit()
	_check("test_spend_screen_stat_purchase_emits_a_rank_id",
		purchases.size() == 2 and purchases[1] == &"stat_vitality_4",
		"got %s" % [purchases])

	var maxed := SAMPLE.stat_ranks()
	maxed[&"fresh_start"] = 2
	screen.populate(1000, SAMPLE.spell_entries(1000, SAMPLE.starter_owned()), maxed)
	await get_tree().process_frame
	var fresh := _find(screen, "stat_fresh_start_3") as Button
	_check("test_spend_screen_maxed_track_is_not_purchasable",
		fresh != null and fresh.disabled and fresh.text == "Maxed",
		"label read '%s'" % ("<missing>" if fresh == null else fresh.text))

	screen.back_requested.connect(func() -> void: _bump("spend_back"))
	(_find(screen, "BackButton") as Button).pressed.emit()
	_check("test_spend_screen_back_emits_back_requested", _count("spend_back") == 1,
		"got %d emissions" % _count("spend_back"))

	_teardown(screen)


# ---------------------------------------------------------------------------
# Settings panel
# ---------------------------------------------------------------------------

func _test_settings_panel() -> void:
	var screen: SettingsPanelScreen = SETTINGS_PANEL.instantiate()
	add_child(screen)
	await get_tree().process_frame

	var changes: Array = []
	screen.setting_changed.connect(func(key: StringName, value: Variant) -> void:
		changes.append([key, value]))
	screen.settings_committed.connect(func() -> void: _bump("settings_commit"))

	var master := _find(screen, "MasterSlider") as HSlider
	_check("test_settings_panel_slider_is_focusable_for_a_pad",
		master.focus_mode != Control.FOCUS_NONE,
		"a slider that cannot take focus cannot be changed with a gamepad")
	_check("test_settings_panel_slider_steps_by_five", master.step == 5.0,
		"step is %s" % master.step)

	master.value = 40.0
	await get_tree().process_frame
	_check("test_settings_panel_slider_shows_its_number",
		_label_text(screen, "MasterValue") == "40",
		"readout read '%s'" % _label_text(screen, "MasterValue"))

	var bus := AudioServer.get_bus_index("Master")
	_check("test_settings_panel_slider_applies_bus_volume",
		bus >= 0 and is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(0.4)),
		"bus %d is at %s dB, expected %s" %
			[bus, AudioServer.get_bus_volume_db(bus), linear_to_db(0.4)])

	master.value = 0.0
	await get_tree().process_frame
	_check("test_settings_panel_zero_volume_mutes_the_bus",
		AudioServer.is_bus_mute(bus),
		"a slider at zero must mute rather than sit at a very low gain")

	master.value = 80.0
	await get_tree().process_frame
	_check("test_settings_panel_raising_from_zero_unmutes",
		not AudioServer.is_bus_mute(bus), "bus stayed muted")

	_check("test_settings_panel_each_change_emits_setting_changed",
		changes.size() >= 3, "got %d emissions" % changes.size())

	screen.populate({&"audio/master": 55, &"audio/music": 25, &"audio/sfx": 90,
		&"video/fullscreen": false})
	await get_tree().process_frame
	_check("test_settings_panel_populate_restores_saved_values",
		int(master.value) == 55 and _label_text(screen, "MasterValue") == "55",
		"slider is %s, readout '%s'" % [master.value, _label_text(screen, "MasterValue")])
	_check("test_settings_panel_current_values_round_trips",
		screen.current_values()[SettingsPanelScreen.KEY_SFX] == 90,
		"current_values returned %s" % [screen.current_values()])

	(_find(screen, "BackButton") as Button).pressed.emit()
	await get_tree().process_frame
	_check("test_settings_panel_back_commits_once", _count("settings_commit") == 1,
		"got %d commits" % _count("settings_commit"))

	# Leave the mixer where the rest of the suite expects it.
	AudioServer.set_bus_volume_db(bus, 0.0)
	AudioServer.set_bus_mute(bus, false)
	_teardown(screen)


# ---------------------------------------------------------------------------
# Localization
# ---------------------------------------------------------------------------

## Every SCREAMING_SNAKE_CASE string baked into a UI scene has to exist in
## `locale/en.po`, or it renders to the player as its own key
## (docs/save-and-settings.md acceptance criteria).
func _test_localization_keys_resolve() -> void:
	var missing: PackedStringArray = []
	var checked := 0
	var key_pattern := RegEx.new()
	key_pattern.compile("\"([A-Z][A-Z0-9_]{3,})\"")

	for file_name in DirAccess.get_files_at("res://scenes/ui"):
		if not file_name.ends_with(".tscn"):
			continue
		var text := FileAccess.get_file_as_string("res://scenes/ui/%s" % file_name)
		for result in key_pattern.search_all(text):
			var key := result.get_string(1)
			checked += 1
			if tr(key) == key:
				missing.append("%s (%s)" % [key, file_name])

	for spell in MetaCatalog.SPELLS:
		checked += 1
		if tr(spell["name_key"]) == spell["name_key"]:
			missing.append(String(spell["name_key"]))
	for track in MetaCatalog.STAT_TRACKS:
		for key_name in ["name_key", "effect_key"]:
			checked += 1
			if tr(track[key_name]) == track[key_name]:
				missing.append(String(track[key_name]))
	for color_index in MetaCatalog.COLOR_COUNT:
		var color_key := MetaCatalog.color_name_key(color_index)
		checked += 1
		if tr(color_key) == color_key:
			missing.append(color_key)

	_check("test_localization_every_ui_key_resolves_to_text", missing.is_empty(),
		"checked %d keys, unresolved: %s" % [checked, ", ".join(missing)])


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _bump(key: String) -> void:
	_events[key] = int(_events.get(key, 0)) + 1


func _count(key: String) -> int:
	return int(_events.get(key, 0))


func _check(test_name: String, condition: bool, detail: String) -> void:
	if condition:
		_passes += 1
		print("PASS %s" % test_name)
	else:
		_failures.append("%s — %s" % [test_name, detail])
		print("FAIL %s — %s" % [test_name, detail])


func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


func _label_text(root: Node, node_name: String) -> String:
	var label := _find(root, node_name) as Label
	return "" if label == null else label.text


## Value column of the nth generated row inside a summary row container.
func _row_value(root: Node, container_name: String, index: int) -> String:
	var container := _find(root, container_name)
	if container == null or index >= container.get_child_count():
		return ""
	var line := container.get_child(index)
	if line.get_child_count() < 2:
		return ""
	return (line.get_child(1) as Label).text


func _unique_count(items: Array) -> int:
	var seen: Array = []
	for item in items:
		if not seen.has(item):
			seen.append(item)
	return seen.size()


func _key_event(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _teardown(screen: Node) -> void:
	remove_child(screen)
	screen.queue_free()
	get_tree().paused = false
