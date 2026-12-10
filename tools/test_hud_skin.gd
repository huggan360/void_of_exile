extends Node

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("HUD SKIN FAILED: " + label)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var transition := Transition.new()
	add_child(transition)
	var stats := PlayerStats.new()
	var hp := StatBar.new(UIStyle.HP, UIStyle.HP_LIGHT, 7)
	var mana := StatBar.new(UIStyle.MAGIC, UIStyle.MAGIC_LIGHT, 5)
	var xp := XpRing.new()
	var slot := ItemSlot.new("Bow", stats, {kind = "gear", key = "weapon"})
	var backpack := InventoryPanel.new(stats)
	var effects := StatusEffects.new()
	var buffs := BuffStrip.new()
	buffs.effects = effects
	add_child(hp)
	add_child(mana)
	add_child(xp)
	add_child(slot)
	add_child(backpack)
	add_child(buffs)
	effects.add("speed", "45s", 10, "preview")
	await get_tree().process_frame
	await get_tree().process_frame

	hp.set_values(42, 80)
	mana.set_values(18, 100)
	xp.set_values(12, 0.64)
	buffs._process(0.0)
	check(hp._label.text == "42/80" and mana._label.text == "18/100",
		"Health and mana pills retain readable numeric values")
	check(hp._value_pill.get_theme_stylebox("panel") is StyleBoxEmpty
		and mana._value_pill.get_theme_stylebox("panel") is StyleBoxEmpty,
		"Resource numbers stay free of a separate mismatched frame")
	check(hp._label.get_theme_color("font_color") == UIStyle.TEXT
		and mana._label.get_theme_color("font_color") == UIStyle.TEXT,
		"Resource numbers keep a bright text contrast")
	check(xp.level == 12 and xp._level_label.text == "12" and xp.size == xp.custom_minimum_size,
		"XP ring keeps the level number legible and preserves its footprint")
	check(backpack.get_theme_stylebox("panel") is UIFrameBox,
		"Backpack uses the shared glass card")
	check(slot.custom_minimum_size == Vector2.ONE * ItemSlot.SLOT_SIZE
		and slot._frame_style(false) is StyleBoxFlat,
		"Item slots retain their gameplay footprint")
	check(slot._frame_style(true).bg_color != slot._frame_style(false).bg_color,
		"Drop/hover state remains visibly distinguishable")
	check(buffs._badges.has("speed"), "Active buffs produce a badge")
	var badge: Control = buffs._badges.get("speed")
	check(badge.get_node("Stone").get_theme_stylebox("panel") is StyleBoxFlat
		and badge.get_node("TimerPill").get_theme_stylebox("panel") is StyleBoxFlat,
		"Buff status and timer both retain their backplates")

	var loading = transition._loading
	loading.set_destination("The Ember Bastion")
	loading.show()
	await get_tree().process_frame
	check(transition.is_loading() and loading._where.text == "The Ember Bastion",
		"Loading screen remains visible and names its destination")
	loading.set_progress(.8)
	loading.set_progress(.4)
	check(is_equal_approx(loading._progress,.8), "Stale loader updates never move progress backwards")
	loading.set_destination("The Surface")
	check(is_zero_approx(loading._progress) and is_zero_approx(loading._bar.value), "Each trip resets measured progress")
	check(loading._frames.size()==3 and loading._frames[0].size()==6,
		"All three original six-pose weapon animations remain available")
	check((loading._bar.get_theme_stylebox("fill") as StyleBoxFlat).corner_radius_top_left==0,
		"Bottom screen loader has square corners")

	print("HUD SKIN: %d checks, %d failures" % [checks, failures])
	transition.queue_free()
	hp.queue_free()
	mana.queue_free()
	xp.queue_free()
	slot.queue_free()
	backpack.queue_free()
	buffs.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
