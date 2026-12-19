class_name RaidChestTarget
extends InteractionTarget
## A raid chest's prompt: hold to open. A hoard says whether you carry a Hoard Key
## and warns while wards still burn (unlocking it then wakes the place).

var world: RaidWorld
var index := -1
var hoard := false


func _ready() -> void:
	super()
	hold = true
	reach = 3.0
	action_text = "Unlock" if hoard else "Open"
	large = hoard
	response = ""
	activated.connect(_open)


func refresh(player: Node3D) -> void:
	if not hoard or not is_instance_valid(world): return
	var keys := 0
	if player is Player and (player as Player).stats:
		var stats := (player as Player).stats
		for item: Item in stats.backpack + stats.quick:
			if item and item.id == "hoard_key": keys += item.count
	var lines := PackedStringArray()
	lines.append("Takes a Hoard Key. You carry %d." % keys if keys > 0 else "Takes a Hoard Key. You have none.")
	var burning := world.lit_count()
	if burning > 0 and not world.woken:
		lines.append("[enemy]%d %s still %s.[/enemy] Unlocking now wakes the keepers." % [burning,
			str(world.site.get("wards", "wards")) if burning > 1 else str(world.site.get("ward", "ward")).to_lower(), "burn" if burning > 1 else "burns"])
	description = "\n".join(lines)
	enabled = true


func _open(_player: Node3D) -> void:
	if Net.is_client(): Net.client.send_action("raid", ["chest", index])
