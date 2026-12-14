extends Node
## Capture frames of the launch sequence (cinematic, loading, menu handoff) to
## /home/hugo/godot/tmp/boot_shots. A stand-in warmup ticks for a few seconds
## so the loading card shows progress.
## Run: /home/hugo/godot/tmp/run_hidden.sh --path . res://tools/preview_boot.tscn
const OUT := "/home/hugo/godot/tmp/boot_shots/"
const TIMES := [2.0, 3.0, 3.25, 3.5, 4.3, 4.85, 5.0, 7.0, 11.0, 12.2, 12.9, 14.0, 15.4, 17.6, 21.0, 27.0, 31.0]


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
	var started := Time.get_ticks_msec()
	for at: float in TIMES:
		while (Time.get_ticks_msec() - started) / 1000.0 < at: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OUT + "%05.1f.jpg" % at, 0.85)
	await intro.finished
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OUT + "menu.jpg", 0.85)
	get_tree().quit()
