class_name BlessingPanel
extends PanelContainer
var player: Player
var _shrine: CrystalShrine
var _title := UIStyle.heading("Crystal Blessing", 30)
var _timer := UIStyle.heading("", 28, UIStyle.GOLD)
var _bad := VBoxContainer.new()
var _good := VBoxContainer.new()
var _current := HBoxContainer.new()
var _claim := UIStyle.button("Claim blessing")
var _remove := UIStyle.button("Remove")
var _status := UIStyle.label("", 16, UIStyle.BAD)
var _seal := CrystalSeal.new()
var _revision := ""
const STATS := {
	"hp": ["heart", "Max health"], "mp": ["potion", "Max mana"],
	"defense": ["shield", "Defence"], "defense_flat": ["shield", "Defence"],
	"dexterity": ["bow", "Dexterity"], "magic": ["book", "Magic"],
	"damage": ["sword", "Damage"], "fire_rate": ["flame", "Fire rate"],
	"move_speed": ["boot", "Move speed"], "equipment_chance": ["coin", "Equipment drops"],
	"grade_one": ["star", "Chance for +1 grade"], "grade_two": ["star", "Chance for +2 grades"],
	"health_regen": ["heart", "Health regen"], "mana_regen": ["potion", "Mana regen"],
	"account_xp": ["card", "Account XP"], "egg_chance": ["egg", "Egg drops"],
	"consumable_chance": ["potion", "Consumable drops"]
}

class CrystalSeal extends Control:
	var fraction := 1.0
	var age := 0.0
	func _ready() -> void:
		custom_minimum_size = Vector2(150,240)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(delta: float) -> void:
		age += delta
		queue_redraw()
	func _draw() -> void:
		var center := size * .5
		var tint := UIStyle.SOULBOUND
		draw_circle(center, 62, Color(tint,.045))
		draw_arc(center, 65, 0, TAU, 96, Color(UIStyle.GOLD,.18), 2)
		draw_arc(center, 65, -PI*.5, -PI*.5 + maxf(.001, fraction)*TAU, 96, Color(UIStyle.GOLD,.8), 3)
		for i in 12:
			var at := center + Vector2.from_angle(TAU*float(i)/12.0)*77
			draw_rect(Rect2(at-Vector2.ONE*2, Vector2.ONE*4), Color(tint, .35+.2*sin(age+float(i))))
		var offset := Vector2(0, sin(age*1.4)*4)
		draw_texture_rect(LegacyArt.symbol("crystal", tint), Rect2(center-Vector2(39,39)+offset, Vector2(78,78)), false)

class ModifierRow extends HBoxContainer:
	func _draw() -> void:
		var tint := UIStyle.GOOD if bool(get_meta("positive",true)) else UIStyle.BAD
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, size.y)), Color(tint,.045))
		draw_rect(Rect2(0,12,3,maxf(0,size.y-24)), Color(tint,.65))

static func _value(entry: Dictionary) -> String:
	var value := float(entry.value)
	return "%+d" % roundi(value) if str(entry.stat).ends_with("_flat") else "%+d%%" % roundi(value * 100)

static func _condition(entry: Dictionary) -> String:
	var when: Dictionary = entry.get("when", {})
	if when.has("mp_below"): return "Below %d%% mana" % roundi(float(when.mp_below)*100)
	if when.has("unharmed"): return "After %ds unharmed" % int(when.unharmed)
	return ""

static func _icon(symbol: String, tint: Color, pixels: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = LegacyArt.symbol(symbol,tint)
	icon.custom_minimum_size = Vector2(pixels,pixels)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

func _modifier(entry: Dictionary, positive: bool) -> Control:
	var tint := UIStyle.GOOD if positive else UIStyle.BAD
	var row := ModifierRow.new()
	row.set_meta("positive", positive)
	row.custom_minimum_size = Vector2(300,78)
	row.add_theme_constant_override("separation", 14)
	row.tooltip_text = str(entry.text)
	var inset := Control.new()
	inset.custom_minimum_size.x = 10
	row.add_child(inset)
	var info: Array = STATS.get(str(entry.stat), ["crystal", str(entry.stat).capitalize()])
	row.add_child(_icon(str(info[0]), tint, 38))
	var number := UIStyle.heading(_value(entry), 30,tint)
	number.custom_minimum_size.x = 88
	row.add_child(number)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 0)
	words.add_child(UIStyle.label(str(info[1]), 17))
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
	heading.add_child(_icon("crystal", UIStyle.SOULBOUND, 32))
	heading.add_theme_constant_override("separation", 14)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_title)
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
		if pair[0] == _bad: sides.add_child(_seal)
	box.add_child(sides)
	var refresh_row := HBoxContainer.new()
	refresh_row.alignment = BoxContainer.ALIGNMENT_CENTER
	refresh_row.add_theme_constant_override("separation", 18)
	refresh_row.add_child(UIStyle.label("Next blessing",16,UIStyle.TEXT_DIM))
	refresh_row.add_child(_timer)
	box.add_child(refresh_row)
	box.add_child(HSeparator.new())
	_current.add_theme_constant_override("separation", 14)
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
	_seal.fraction = clampf(float(left)/float(LegacyDefs.data().window_seconds),0,1)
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
	_current.add_child(_icon("check" if not held.is_empty() else "crystal", UIStyle.GOLD,24))
	_current.add_child(UIStyle.label(str(held.get("name","No blessing")),18,UIStyle.GOLD))
	if not held.is_empty():
		for entry: Dictionary in held.bad + held.good:
			var tint := UIStyle.BAD if float(entry.value)<0 else UIStyle.GOOD
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation",4)
			chip.tooltip_text = str(entry.text)
			chip.add_child(_icon(str(STATS.get(str(entry.stat),["crystal"])[0]),tint,20))
			chip.add_child(UIStyle.label(_value(entry),16,tint))
			_current.add_child(chip)
