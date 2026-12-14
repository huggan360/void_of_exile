extends Node
## Capture frames of the launch sequence (cinematic, loading, menu handoff) to
## /home/hugo/godot/tmp/boot_shots. A stand-in warmup ticks for a few seconds
## so the loading card shows progress.
## Run: /home/hugo/godot/tmp/run_hidden.sh --path . res://tools/preview_boot.tscn
const OUT := "/home/hugo/godot/tmp/boot_shots/"
const TIMES := [1.5, 2.8, 3.6, 4.7, 5.35, 6.45, 7.1, 8.2, 8.85, 9.95, 10.6, 11.55]


class FakeWarmup extends Node:
	signal progressed(done: int, total: int)
	var _done := false

	func prepare(_progress: Callable) -> void:
		for step in 141:
			progressed.emit(step * 9, 360)
			await get_tree().create_timer(0.1).timeout


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_viewport().disable_3d = true
	var menu := Menus.new()
	add_child(menu)
	var warmup := FakeWarmup.new()
	add_child(warmup)
	var intro := preload("res://scripts/ui/launch_intro.gd").new()
	intro.warmup = warmup
	add_child(intro)
	menu.prepare_startup()
	intro.play(menu)
	# Cinematic times, on the intro's own clock (it starts after priming).
	for at: float in TIMES:
		while intro._t < at: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OUT + "%05.1f.jpg" % at, 0.85)
	get_tree().quit()
