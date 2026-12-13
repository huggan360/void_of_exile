extends Node
## How long the dedicated server's main thread stalls opening a Surface realm
## (everyone on the server waits that long). Headless:
##   godot --headless --path . res://tools/probe/realm_open_probe.tscn
func _ready() -> void:
	for id in ["realm_1", "realm_2", "realm_3"]:
		var record := WorldServer.get_or_create_realm(id)
		var t0 := Time.get_ticks_usec()
		var realm := RealmInstance.new(record)
		realm.name = id
		add_child(realm)
		var t1 := Time.get_ticks_usec()
		await get_tree().process_frame
		print("OPEN %s: construct+ready %.0f ms (frame after %.0f ms)" % [id, (t1 - t0) / 1000.0, (Time.get_ticks_usec() - t1) / 1000.0])
	get_tree().quit()
