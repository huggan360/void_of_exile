extends SceneTree
## Loads the scripts named after "--" and reports any that fail to compile
## (autoloads are loaded, unlike --check-only).
func _initialize() -> void:
	await process_frame
	var bad := 0
	for path in OS.get_cmdline_user_args():
		var script := load(path) as Script
		if script == null or not script.can_instantiate():
			print("FAIL ", path); bad += 1
		else: print("ok   ", path)
	quit(1 if bad else 0)
