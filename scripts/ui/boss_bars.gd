class_name BossBars
extends Control
## The boss bars across the top of the screen: one large bar for one boss, or
## two compact ones side by side when two fight you at once (the castle's
## guardian pairs, twin bosses), nearest on the left.

const GAP := 28.0
var bars: Array[BossBar] = [BossBar.new(), BossBar.new()]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for bar in bars: add_child(bar)
	hide()


## Up to two bosses (nearest first); an empty list hides the bars.
func track_list(list: Array) -> void:
	var pair := list.size() >= 2
	for i in bars.size():
		var bar := bars[i]
		if i < list.size():
			if bar.compact != pair: bar.set_compact(pair)
			bar.track(list[i])
		else:
			bar.track(null)
	visible = not list.is_empty()
	if not visible: return
	var total := bars[0].width() + (GAP + bars[1].width() if pair else 0.0)
	size = Vector2(total, bars[0].custom_minimum_size.y + 24)
	position.x = (get_parent_area_size().x - total) * 0.5
	bars[0].position = Vector2.ZERO
	bars[1].position = Vector2(bars[0].width() + GAP, 0)
