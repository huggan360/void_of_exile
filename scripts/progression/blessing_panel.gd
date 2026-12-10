class_name BlessingPanel
extends PanelContainer
var player: Player
var _shrine: CrystalShrine
var _title := UIStyle.heading("Crystal Blessing", 32, UIStyle.TEXT)
var _timer := UIStyle.heading("", 28, UIStyle.GOLD)
var _bad := VBoxContainer.new()
var _good := VBoxContainer.new()
var _current := HFlowContainer.new()
var _claim := UIStyle.button("Claim blessing")
var _remove := UIStyle.button("Remove")
var _status := UIStyle.label("", 16, UIStyle.BAD)
var _seal := CrystalSeal.new()
var _revision := ""
const STATS := {
	"hp": "Max health", "mp": "Max mana",
	"defense": "Defence", "defense_flat": "Defence",
	"dexterity": "Dexterity", "magic": "Magic",
	"damage": "Damage", "fire_rate": "Fire rate",
	"move_speed": "Move speed", "equipment_chance": "Equipment drops",
	"grade_one": "Chance for +1 grade", "grade_two": "Chance for +2 grades",
	"health_regen": "Health regen", "mana_regen": "Mana regen",
	"account_xp": "Account XP", "egg_chance": "Egg drops",
	"consumable_chance": "Consumable drops"
}

class CrystalSeal extends Control:
	func _ready() -> void:
		custom_minimum_size = Vector2(156,156)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var orb := ColorRect.new()
		orb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		orb.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var glass := ShaderMaterial.new()
		glass.shader=preload("res://shaders/blessing_orb.gdshader")
		glass.set_shader_parameter("crystal_color",UIStyle.ACCENT)
		orb.material=glass
		add_child(orb)

class ModifierRow extends HBoxContainer:
	var _face := UIStyle.flat(UIStyle.SURFACE,Color.TRANSPARENT,8,0)
	func _ready() -> void:
		UIStyle.add_glass(self,_face)
	func _draw() -> void:
		draw_style_box(_face,Rect2(Vector2.ZERO,size))

static func _value(entry: Dictionary) -> String:
	var value := float(entry.value)
	return "%+d" % roundi(value) if str(entry.stat).ends_with("_flat") else "%+d%%" % roundi(value * 100)

static func _condition(entry: Dictionary) -> String:
	var when: Dictionary = entry.get("when", {})
	if when.has("mp_below"): return "Below %d%% mana" % roundi(float(when.mp_below)*100)
	if when.has("unharmed"): return "After %ds unharmed" % int(when.unharmed)
	return ""

func _modifier(entry: Dictionary, positive: bool) -> Control:
	var tint := UIStyle.GOOD if positive else UIStyle.BAD
	var row := ModifierRow.new()
	row.custom_minimum_size = Vector2(300,70)
	row.add_theme_constant_override("separation", 14)
	row.tooltip_text = str(entry.text)
	var inset := Control.new()
	inset.custom_minimum_size.x = 10
	row.add_child(inset)
	var number := UIStyle.heading(_value(entry), 30,tint)
	number.custom_minimum_size.x = 88
	row.add_child(number)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var description := UIStyle.label(str(STATS.get(str(entry.stat),str(entry.stat).capitalize())),17)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	words.add_child(description)
	var condition := _condition(entry)
	if condition != "": words.add_child(UIStyle.label(condition, 13, UIStyle.GOLD))
	row.add_child(words)
	return row

func _ready() -> void:
	add_to_group("blessing_panels")
	add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	custom_minimum_size = Vector2(990,0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	add_child(box)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 14)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title_column := VBoxContainer.new()
	title_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title_column.add_theme_constant_override("separation",2)
	title_column.add_child(UIStyle.label("CRYSTAL BLESSING",14,UIStyle.TEXT_DIM))
	title_column.add_child(_title)
	heading.add_child(title_column)
	var close_button := UIStyle.button("Close")
	close_button.pressed.connect(close)
	heading.add_child(close_button)
	box.add_child(heading)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 24)
	for pair: Array in [[_bad,"Sacrifice",UIStyle.BAD],[_good,"Receive",UIStyle.GOOD]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 12)
		column.add_child(UIStyle.heading(pair[1],22,pair[2]))
		column.add_child(pair[0])
		pair[0].add_theme_constant_override("separation", 8)
		sides.add_child(column)
		if pair[0] == _bad:
			var center := VBoxContainer.new()
			center.custom_minimum_size.x=156
			center.alignment=BoxContainer.ALIGNMENT_CENTER
			center.add_theme_constant_override("separation",3)
			center.add_child(_seal)
			var caption := UIStyle.label("NEXT BLESSING",13,UIStyle.TEXT_DIM)
			caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			center.add_child(caption)
			_timer.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			center.add_child(_timer)
			sides.add_child(center)
	box.add_child(sides)
	box.add_child(HSeparator.new())
	box.add_child(UIStyle.label("CURRENT BLESSING",14,UIStyle.TEXT_DIM))
	_current.add_theme_constant_override("h_separation",14)
	_current.add_theme_constant_override("v_separation",8)
	box.add_child(_current)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation",18)
	var note := UIStyle.label("Kept until removed or death",14,UIStyle.TEXT_DIM)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(note)
	_claim.pressed.connect(func() -> void: Legacy.request("claim", {window = int(Legacy.offer.get("window", -1))}))
	_remove.pressed.connect(func() -> void: Legacy.request("remove"))
	_claim.custom_minimum_size = Vector2(210,56)
	actions.add_child(_remove)
	actions.add_child(_claim)
	box.add_child(actions)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	Legacy.changed.connect(refresh)
	hide()

func open_for(shrine: CrystalShrine, actor: Node3D) -> void:
	if not actor is Player: return
	player = actor
	_shrine = shrine
	player.begin_interaction(get_instance_id())
	show()
	_revision = ""
	Legacy.ensure_sandbox(player.stats)
	Legacy.request("state")
	refresh()

func close() -> void:
	if is_instance_valid(player): player.end_interaction(get_instance_id())
	_shrine = null
	hide()

func _exit_tree() -> void:
	if is_instance_valid(player): player.end_interaction(get_instance_id())

func _update_offer() -> void:
	var left := maxi(0,ceili(float(Legacy.offer.get("ends",Legacy.now()))-Legacy.now()))
	_timer.text = "%02d:%02d:%02d" % [left/3600,(left/60)%60,left%60] if left>0 else "Refreshing..."
	var current: bool = Legacy.blessing.get("id","") == Legacy.offer.get("id","") and int(Legacy.blessing.get("window",-1)) == int(Legacy.offer.get("window",-2))
	_claim.text = "Blessed" if current else "Replace blessing" if not Legacy.blessing.is_empty() else "Claim blessing"
	_claim.disabled = Legacy.busy or left<=0 or Legacy.offer.is_empty() or current
	_remove.visible = not Legacy.blessing.is_empty()
	_remove.disabled = Legacy.busy

func _process(_delta: float) -> void:
	if not visible: return
	if not is_instance_valid(_shrine) or not is_instance_valid(player) or not _shrine.target.available(player) or player.frozen or player.input_locked:
		close()
		return
	_update_offer()

func refresh() -> void:
	if not visible: return
	_status.text = Legacy.problem
	_status.visible = _status.text != ""
	_update_offer()
	var revision := str([Legacy.offer.get("window",-1),Legacy.blessing,Legacy.offer.get("id", "")])
	if revision == _revision: return
	_revision = revision
	var offer := Legacy.offer
	_title.text = str(offer.get("name","Reading the crystal..."))
	_title.tooltip_text = str(offer.get("lore",""))
	for pair: Array in [[_bad,offer.get("bad",[]),false],[_good,offer.get("good",[]),true]]:
		var column: VBoxContainer = pair[0]
		for child in column.get_children():
			column.remove_child(child)
			child.queue_free()
		for entry: Dictionary in pair[1]: column.add_child(_modifier(entry,pair[2]))
	for child in _current.get_children():
		_current.remove_child(child)
		child.queue_free()
	var held := LegacyDefs.blessing(str(Legacy.blessing.get("id","")))
	_current.add_child(UIStyle.heading(str(held.get("name","No blessing")),20,UIStyle.GOLD))
	if not held.is_empty():
		for entry: Dictionary in held.bad + held.good:
			var tint := UIStyle.BAD if float(entry.value)<0 else UIStyle.GOOD
			var chip := UIStyle.label("%s %s" % [_value(entry),str(STATS.get(str(entry.stat),str(entry.stat).capitalize()))],16,tint)
			chip.tooltip_text = str(entry.text)
			_current.add_child(chip)
