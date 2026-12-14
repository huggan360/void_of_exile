class_name FrameBudget
extends Node
## Streaming budgets that follow the frame rate. Terrain, collision, uploads
## and chunks each get a fixed slice of main-thread time per frame, so at 9 fps
## they got a seventh of the time per second they get at 60 and a fast runner
## left the collision behind. With a slow frame (a weak GPU) each slice grows,
## up to 2.5x: the GPU is the limit there, the CPU waits on it anyway.
## Main adds one; `scale` is 1.0 without it.
const VOXEL_BASE_USEC := 4000  # project.godot voxel/threads/main/time_budget_ms
const MAX_SCALE := 2.5
static var scale := 1.0
var _smoothed := 1.0 / 60.0


## Base budget times the current scale.
static func usec(base: int) -> int:
	return int(base * scale)


func _process(delta: float) -> void:
	_smoothed = lerpf(_smoothed, minf(delta, 0.25), 0.1)
	var next := clampf(_smoothed * 60.0, 1.0, MAX_SCALE)
	if absf(next - scale) < 0.05: return
	scale = next
	if VoxelEngine.has_method(&"set_main_thread_time_budget_usec"):  # engine/patches/voxel_runtime_budget.patch
		VoxelEngine.call(&"set_main_thread_time_budget_usec", usec(VOXEL_BASE_USEC))


func _exit_tree() -> void:
	scale = 1.0
	if VoxelEngine.has_method(&"set_main_thread_time_budget_usec"):
		VoxelEngine.call(&"set_main_thread_time_budget_usec", VOXEL_BASE_USEC)
