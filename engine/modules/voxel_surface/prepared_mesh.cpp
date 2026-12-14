#include "prepared_mesh.h"

#include "core/object/class_db.h"
#include "servers/rendering/rendering_server.h"

Ref<PreparedMesh> PreparedMesh::prepare(const Array &p_surfaces, const Array &p_materials) {
	Ref<PreparedMesh> prepared;
	prepared.instantiate();
	RenderingServer *rs = RenderingServer::get_singleton();
	ERR_FAIL_NULL_V(rs, prepared);
	for (int i = 0; i < p_surfaces.size(); i++) {
		const Array arrays = p_surfaces[i];
		if (arrays.size() != Mesh::ARRAY_MAX || arrays[Mesh::ARRAY_VERTEX].get_type() == Variant::NIL) {
			continue;
		}
		const Variant &vertices = arrays[Mesh::ARRAY_VERTEX];
		if (vertices.get_type() == Variant::PACKED_VECTOR3_ARRAY && PackedVector3Array(vertices).is_empty()) {
			continue;
		}
		// The conversion ArrayMesh::add_surface_from_arrays does: it only reads the arrays, no server state.
		RenderingServerTypes::SurfaceData sd;
		if (rs->mesh_create_surface_data_from_arrays(&sd, RSE::PRIMITIVE_TRIANGLES, arrays, Array(), Dictionary(), 0) != OK) {
			continue;
		}
		prepared->bytes += sd.vertex_data.size() + sd.attribute_data.size() + sd.index_data.size();
		prepared->surfaces.push_back(sd);
		prepared->materials.push_back(i < p_materials.size() ? p_materials[i] : Variant());
	}
	return prepared;
}

Ref<ArrayMesh> PreparedMesh::build() const {
	if (surfaces.is_empty()) {
		return Ref<ArrayMesh>();
	}
	Ref<ArrayMesh> mesh;
	mesh.instantiate();
	for (uint32_t i = 0; i < surfaces.size(); i++) {
		const RenderingServerTypes::SurfaceData &sd = surfaces[i];
		mesh->add_surface(sd.format, Mesh::PRIMITIVE_TRIANGLES, sd.vertex_data, sd.attribute_data, sd.skin_data,
				sd.vertex_count, sd.index_data, sd.index_count, sd.aabb, sd.blend_shape_data, sd.bone_aabbs, sd.lods,
				sd.uv_scale);
		const Ref<Material> material = materials[i];
		if (material.is_valid()) {
			mesh->surface_set_material(i, material);
		}
	}
	return mesh;
}

void PreparedMesh::_bind_methods() {
	ClassDB::bind_static_method("PreparedMesh", D_METHOD("prepare", "surfaces", "materials"), &PreparedMesh::prepare,
			DEFVAL(Array()));
	ClassDB::bind_method(D_METHOD("build"), &PreparedMesh::build);
	ClassDB::bind_method(D_METHOD("get_surface_count"), &PreparedMesh::get_surface_count);
	ClassDB::bind_method(D_METHOD("get_byte_size"), &PreparedMesh::get_byte_size);
}
