class_name GpuUploads
extends RefCounted
## Meshes and textures for the GPU: workers prepare them, the main thread
## uploads them within one budget per frame shared by every system.
##
## A mesh or texture made on a worker thread only queues its upload: Godot runs
## it on the main thread at its next RenderingServer call, outside every budget
## (distant terrain tiles and river chunks finishing together stalled a frame by
## ~10 ms while walking). Workers call prepare() (the CPU part: conversion to the
## renderer's format); the main thread calls build() while has_time().
const BUDGET_USEC := 2000

static var _frame := -1
static var _spent := 0


## Main thread: true while this frame's upload budget lasts.
static func has_time() -> bool:
	_roll()
	return _spent < FrameBudget.usec(BUDGET_USEC)


## Main thread: counts the time since `started_usec` (Time.get_ticks_usec()) against this frame's budget.
static func spend(started_usec: int) -> void:
	_roll()
	_spent += Time.get_ticks_usec() - started_usec


static func _roll() -> void:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_spent = 0


## Any thread: mesh surfaces (Mesh.ARRAY_MAX arrays of triangles; empty ones
## are skipped) with a material each (or null), ready for build().
static func prepare(surfaces: Array, materials: Array = []) -> RefCounted:
	if ClassDB.class_exists(&"PreparedMesh"):
		return ClassDB.class_call_static(&"PreparedMesh", &"prepare", surfaces, materials)
	return _Fallback.new(surfaces, materials)  # an engine without it: converted at build()


## Main thread: the mesh from prepare() (null when every surface was empty).
static func build(prepared: RefCounted) -> ArrayMesh:
	if prepared == null: return null
	return prepared.call(&"build")


class _Fallback extends RefCounted:
	var surfaces: Array
	var materials: Array
	func _init(s: Array, m: Array) -> void:
		surfaces = s
		materials = m
	func build() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for i in surfaces.size():
			var arrays: Array = surfaces[i]
			if arrays.size() != Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_VERTEX].is_empty(): continue
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if i < materials.size() and materials[i] != null: mesh.surface_set_material(mesh.get_surface_count() - 1, materials[i])
		return mesh if mesh.get_surface_count() > 0 else null
