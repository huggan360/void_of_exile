extends Node
## Load the existing standalone contracts after all project autoloads exist.
## Direct --script compilation can encounter their circular autoload dependencies.
func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var failures := 0
	for spec in [["check_space_travels", "failures"], ["check_vesperis_campaign", "failed"],
			["check_shardfield_parts_campaign", "failures"], ["check_lastlight_restaurant_campaign", "errors"]]:
		var script := load("res://tools/%s.gd" % spec[0]) as GDScript
		if script == null or not script.can_instantiate():
			failures += 1
			continue
		var contract: SceneTree = script.new()
		contract._run()
		failures += int(contract.get(spec[1]))
		contract.free()
	print("REACH CAMPAIGN CONTRACTS: ", failures, " failures")
	get_tree().quit(1 if failures else 0)
