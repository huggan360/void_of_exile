class_name GiftDialog
extends UIModal
## A gift from the developers (the website's admin panel): its title and
## message, the items with their tooltips and any Dots. Claim puts the items
## in the backpack and the Dots on the account (ModerationServer.claim);
## Later keeps it waiting until the next login. Gifts that arrive while one
## is open wait their turn.

static var _queue: Array = []
static var _open: GiftDialog

var gift := {}
var social: SocialClient
var stats: PlayerStats
var _tooltip := ItemTooltip.new()
var _status := UIStyle.label("", UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM)
var _claim: Button


func _init() -> void:
	super("", 560.0)


## Shows the gift now, or after the one on screen.
static func offer(hud: Node, p_social: SocialClient, p_stats: PlayerStats, p_gift: Dictionary) -> void:
	if is_instance_valid(_open):
		if int(_open.gift.get("id", 0)) == int(p_gift.get("id", 0)): return
		for g: Dictionary in _queue:
			if int(g.get("id", 0)) == int(p_gift.get("id", 0)): return
		_queue.append(p_gift)
		return
	var dialog := GiftDialog.new()
	dialog.gift = p_gift
	dialog.social = p_social
	dialog.stats = p_stats
	_open = dialog
	hud.add_dialog(dialog)
	dialog.tree_exited.connect(func() -> void:
		_open = null
		if not _queue.is_empty() and is_instance_valid(hud): offer(hud, p_social, p_stats, _queue.pop_front()))


static func forget() -> void:
	_queue.clear()


func _ready() -> void:
	super._ready()
	GameAudio.play("ui.open", Vector3.INF, {cooldown = 0.2})
	var tag := UIStyle.label("GIFT", UIStyle.SIZE_SMALL, UIStyle.ACCENT)
	tag.add_theme_font_override("font", UIStyle.bold())
	body.add_child(tag)
	var title := UIStyle.heading(str(gift.get("title", "A gift from the developers")).to_upper(), 34, UIStyle.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(title)
	var message := str(gift.get("message", ""))
	if message != "":
		var text := UIStyle.label(message, UIStyle.SIZE_NORMAL, UIStyle.TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = 500
		body.add_child(text)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	for entry: Variant in gift.get("items", []):
		if not entry is Dictionary or not Items.exists(str(entry.get("id", ""))): continue
		var item := Items.make(str(entry.id))
		item.count = clampi(int(entry.get("count", 1)), 1, maxi(1, item.stack_max))
		var slot := ItemSlot.new()
		slot.set_item(item)
		slot.hovered.connect(func(_s: ItemSlot, it: Item) -> void: _tooltip.show_item(it))
		slot.unhovered.connect(_tooltip.hide)
		row.add_child(slot)
	if row.get_child_count() > 0: body.add_child(row)
	var dots := int(gift.get("dots", 0))
	if dots > 0:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var gem := TextureRect.new()
		gem.texture = load("res://assets/ui/tactical/dots.svg")
		gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gem.custom_minimum_size = Vector2(30, 30)
		gem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		line.add_child(gem)
		line.add_child(UIStyle.heading("+%s" % Dots.format(dots), 28, UIStyle.DOTS))
		body.add_child(line)
	var from := UIStyle.label("From %s" % str(gift.get("sender", "the developers")), UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM)
	body.add_child(from)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_claim = UIModal.button("Claim", _on_claim, 160)
	UIStyle.button_styles(_claim, "primary")
	buttons([UIModal.button("Later", close), _claim])
	_tooltip.stats = stats
	add_child(_tooltip)
	social.gift_done.connect(_on_done)


func _on_claim() -> void:
	if not Net.is_client(): return
	_claim.disabled = true
	_status.text = "Claiming..."
	_status.add_theme_color_override("font_color", UIStyle.TEXT_DIM)
	Net.client.send_action("gift", [int(gift.get("id", 0))])


func _on_done(id: int, ok: bool, text: String) -> void:
	if id != int(gift.get("id", 0)): return
	if ok:
		GameAudio.play("buy", Vector3.INF, {cooldown = 0.1})
		close()
		return
	_status.text = text
	_status.add_theme_color_override("font_color", UIStyle.BAD)
	_claim.disabled = false
