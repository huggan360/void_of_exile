#pragma once

// The Hollow Castle's voxels (scripts/world/castle/castle_terrain.gd, _generate_block) in C++.
// CastleTerrain hands it CastleMap's arrays, the map's constants and the block ids (configure);
// after that it only reads, from any number of threads. It must produce exactly what the
// GDScript generator produces (tools/check_castle_generator.tscn compares them voxel by voxel).
// The GDScript version ran a few thousand script calls per column on the worker threads: the
// castle streamed in far behind a running player.

#include "generators/voxel_generator.h"

#include "core/variant/dictionary.h"

class CastleVoxelGenerator : public zylann::voxel::VoxelGenerator {
	GDCLASS(CastleVoxelGenerator, zylann::voxel::VoxelGenerator)

public:
	bool configure(const Dictionary &p_config);
	bool is_configured() const { return _configured; }

	Result generate_block(VoxelQueryData input) override;
	bool get_uniform_block_hint(Vector3i origin_in_voxels, Vector3i size, int lod, uint64_t &out_value) const override;
	int get_used_channels_mask() const override;

protected:
	static void _bind_methods();

private:
	static constexpr int FINE = 4;
	static constexpr int DEEP = -8;

	// CastleMap kinds.
	enum { WOODS, CHASM, BRIDGE, PARAPET, FLOOR, WALL, CRAG, DAIS };

	static int64_t h(int64_t a, int64_t b, int64_t c = 0);

	int64_t index(int64_t x, int64_t z) const;
	int kind_at(double x, double z) const;
	double open_at(double x, double z) const;

	void fill(zylann::voxel::VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t from, int64_t to, int block) const;
	void woods(zylann::voxel::VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz, int64_t bottom,
			bool road, bool is_cliff) const;
	void chasm(zylann::voxel::VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz) const;
	void bridge(zylann::voxel::VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz, int64_t rail_top) const;
	void castle_floor(zylann::voxel::VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz, int64_t bottom) const;
	int flag(int64_t vx, int64_t vz) const;
	int carpet(int64_t vx, int64_t vz, int fallback) const;
	void wall(zylann::voxel::VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz, int64_t mx, int64_t mz,
			int64_t top, int64_t bottom) const;
	int other(int64_t mx, int64_t mz, int current) const;

	bool _configured = false;

	PackedByteArray _kind;
	PackedFloat32Array _open;
	PackedByteArray _paved;
	PackedFloat32Array _height;
	PackedByteArray _cliff;

	// CastleMap constants (metres).
	int _min_x = 0, _min_z = 0, _size_x = 0, _size_z = 0;
	int64_t _floor = 0; // chasm floor (voxels)
	int64_t _bank = 0; // bank height (voxels)
	double _bridge_x = 0.0;
	double _bridge_z_end = 0.0;
	double _front_z_end = 0.0;
	double _dais_z_end = 0.0;
	double _hall_z0 = 0.0, _hall_z1 = 0.0;
	double _piers[8] = {};
	int _pier_count = 0;

	// Blocks.
	int _soil = 0, _leaf_litter = 0, _keep_trim = 0, _keep_stone_a = 0, _keep_stone_b = 0, _keep_stone_c = 0;
	int _ash_rock = 0, _strata_dark = 0, _strata_grey = 0, _moss_rock = 0, _moss = 0, _keep_flag_a = 0, _keep_flag_b = 0;
	int _keep_grout = 0, _gravel = 0, _cobble = 0, _autumn_grass = 0, _dirt_path = 0, _basalt = 0, _lava = 0;
	int _cinder_soil = 0, _carpet_saffron = 0, _carpet_crimson = 0, _keep_window = 0;
};
