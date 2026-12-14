#pragma once

#include "core/object/ref_counted.h"
#include "scene/resources/mesh.h"
#include "servers/rendering/rendering_server_types.h"

// A mesh's surfaces already converted to the renderer's format, made on a worker
// thread (prepare), and turned into an ArrayMesh on the main thread (build).
//
// An ArrayMesh made on a worker only queues its upload: Godot runs it on the main
// thread at its next RenderingServer call, outside every frame budget (several
// tiles finishing together stalled a frame by ~10 ms while walking). Split this
// way the worker does the conversion (the costly CPU part) and the main thread
// does the upload when it decides to, inside a budget.
class PreparedMesh : public RefCounted {
	GDCLASS(PreparedMesh, RefCounted);

	LocalVector<RenderingServerTypes::SurfaceData> surfaces;
	Array materials;
	int64_t bytes = 0;

protected:
	static void _bind_methods();

public:
	// Any thread: `p_surfaces` are mesh arrays (Mesh.ARRAY_MAX long, triangles);
	// empty ones are skipped. `p_materials[i]` goes with surface i (optional).
	static Ref<PreparedMesh> prepare(const Array &p_surfaces, const Array &p_materials);
	// Main thread: the mesh (null when every surface was empty).
	Ref<ArrayMesh> build() const;
	int get_surface_count() const { return surfaces.size(); }
	// Vertex, attribute and index bytes: what the upload sends.
	int64_t get_byte_size() const { return bytes; }
};
