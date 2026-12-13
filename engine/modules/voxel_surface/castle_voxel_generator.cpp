#include "castle_voxel_generator.h"

#include "storage/voxel_buffer.h"

#include "core/math/math_funcs.h"
#include "core/object/class_db.h"

#include <cmath>
#include <cstdlib>

using zylann::voxel::VoxelBuffer;

// GDScript's int is 64-bit, and the port keeps every expression in int64_t so the hashes, the
// truncating divisions and the remainders of negative numbers come out the same.

namespace {

int block_of(const Dictionary &d, const char *key) {
	return int(d.get(key, 0));
}

double fposmod_d(double x, double y) {
	double value = std::fmod(x, y);
	if ((value < 0 && y > 0) || (value > 0 && y < 0)) {
		value += y;
	}
	value += 0.0;
	return value;
}

int64_t posmod_i(int64_t a, int64_t b) {
	int64_t value = a % b;
	if ((value < 0 && b > 0) || (value > 0 && b < 0)) {
		value += b;
	}
	return value;
}

} // namespace

// config (CastleTerrain.native_config): CastleMap's arrays, its constants and the block ids.
bool CastleVoxelGenerator::configure(const Dictionary &p_config) {
	ERR_FAIL_COND_V_MSG(_configured, false, "CastleVoxelGenerator is configured once.");
	_kind = p_config.get("kind", PackedByteArray());
	_open = p_config.get("open", PackedFloat32Array());
	_paved = p_config.get("paved", PackedByteArray());
	_height = p_config.get("height", PackedFloat32Array());
	_cliff = p_config.get("cliff", PackedByteArray());
	_min_x = int(p_config.get("min_x", 0));
	_min_z = int(p_config.get("min_z", 0));
	_size_x = int(p_config.get("size_x", 0));
	_size_z = int(p_config.get("size_z", 0));
	const int64_t cells = int64_t(_size_x) * _size_z;
	ERR_FAIL_COND_V(cells <= 0, false);
	ERR_FAIL_COND_V(_kind.size() != cells || _open.size() != cells || _paved.size() != cells, false);
	ERR_FAIL_COND_V(_height.size() != cells || _cliff.size() != cells, false);
	_floor = int64_t(double(p_config.get("chasm_floor", -30.0)) * FINE);
	_bank = int64_t(double(p_config.get("bank_height", 3.25)) * FINE);
	_bridge_x = double(p_config.get("bridge_x", 7.0));
	_bridge_z_end = double(p_config.get("bridge_z_end", 35.0));
	_front_z_end = double(p_config.get("front_z_end", -40.0));
	_dais_z_end = double(p_config.get("dais_z_end", -146.0));
	_hall_z0 = double(p_config.get("hall_z0", -146.0));
	_hall_z1 = double(p_config.get("hall_z1", -105.0));
	const PackedFloat64Array piers = p_config.get("piers", PackedFloat64Array());
	_pier_count = MIN(int(piers.size()), 8);
	for (int i = 0; i < _pier_count; ++i) {
		_piers[i] = piers[i];
	}

	const Dictionary b = p_config.get("blocks", Dictionary());
	_soil = block_of(b, "soil");
	_leaf_litter = block_of(b, "leaf_litter");
	_keep_trim = block_of(b, "keep_trim");
	_keep_stone_a = block_of(b, "keep_stone_a");
	_keep_stone_b = block_of(b, "keep_stone_b");
	_keep_stone_c = block_of(b, "keep_stone_c");
	_ash_rock = block_of(b, "ash_rock");
	_strata_dark = block_of(b, "strata_dark");
	_strata_grey = block_of(b, "strata_grey");
	_moss_rock = block_of(b, "moss_rock");
	_moss = block_of(b, "moss");
	_keep_flag_a = block_of(b, "keep_flag_a");
	_keep_flag_b = block_of(b, "keep_flag_b");
	_keep_grout = block_of(b, "keep_grout");
	_gravel = block_of(b, "gravel");
	_cobble = block_of(b, "cobble");
	_autumn_grass = block_of(b, "autumn_grass");
	_dirt_path = block_of(b, "dirt_path");
	_basalt = block_of(b, "basalt");
	_lava = block_of(b, "lava");
	_cinder_soil = block_of(b, "cinder_soil");
	_carpet_saffron = block_of(b, "carpet_saffron");
	_carpet_crimson = block_of(b, "carpet_crimson");
	_keep_window = block_of(b, "keep_window");

	_configured = true;
	return true;
}

int CastleVoxelGenerator::get_used_channels_mask() const {
	return 1 << VoxelBuffer::CHANNEL_TYPE;
}

void CastleVoxelGenerator::_bind_methods() {
	ClassDB::bind_method(D_METHOD("configure", "config"), &CastleVoxelGenerator::configure);
	ClassDB::bind_method(D_METHOD("is_configured"), &CastleVoxelGenerator::is_configured);
}

// --- CastleMap queries ------------------------------------------------------------------

int64_t CastleVoxelGenerator::h(int64_t a, int64_t b, int64_t c) {
	// Wrapping 64-bit products, like GDScript's.
	const int64_t v = int64_t((uint64_t(a) * 73856093u) ^ (uint64_t(b) * 19349663u) ^ (uint64_t(c) * 83492791u));
	return (v < 0 ? -v : v) % 1009;
}

int64_t CastleVoxelGenerator::index(int64_t x, int64_t z) const {
	if (x < _min_x || z < _min_z || x >= _min_x + _size_x || z >= _min_z + _size_z) {
		return -1;
	}
	return (z - _min_z) * _size_x + (x - _min_x);
}

int CastleVoxelGenerator::kind_at(double x, double z) const {
	const int64_t i = index(int64_t(std::floor(x)), int64_t(std::floor(z)));
	return i < 0 ? WOODS : int(_kind[i]);
}

double CastleVoxelGenerator::open_at(double x, double z) const {
	const double fx = x - 0.5 - _min_x;
	const double fz = z - 0.5 - _min_z;
	const int64_t ix = CLAMP(int64_t(std::floor(fx)), int64_t(0), int64_t(_size_x - 2));
	const int64_t iz = CLAMP(int64_t(std::floor(fz)), int64_t(0), int64_t(_size_z - 2));
	const double tx = CLAMP(fx - ix, 0.0, 1.0);
	const double tz = CLAMP(fz - iz, 0.0, 1.0);
	const int64_t row = iz * _size_x;
	const double a = Math::lerp(double(_open[row + ix]), double(_open[row + ix + 1]), tx);
	const double b = Math::lerp(double(_open[row + _size_x + ix]), double(_open[row + _size_x + ix + 1]), tx);
	return Math::lerp(a, b, tz);
}

// --- Voxels (CastleTerrain._generate_block and its helpers) ---------------------------------

// Voxel range [from, to) of one column, clipped to the buffer [y0, y1).
void CastleVoxelGenerator::fill(
		VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t from, int64_t to, int block) const {
	const int64_t a = MAX(from, y0);
	const int64_t b = MIN(to, y1);
	if (b <= a) {
		return;
	}
	buf.fill_area(block, Vector3i(x, int(a - y0), z), Vector3i(x + 1, int(b - y0), z + 1), VoxelBuffer::CHANNEL_TYPE);
}

void CastleVoxelGenerator::woods(VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz,
		int64_t bottom, bool road, bool is_cliff) const {
	const double o = open_at((vx + 0.5) / FINE, (vz + 0.5) / FINE);
	if (o > 0.0) {
		int top_block;
		const int64_t patch = h(vx >> 1, vz >> 1);
		if (road) {
			top_block = o < 0.45 ? _keep_trim : (patch % 9 == 0 ? _gravel : _cobble);
		} else if (o < 0.9 + double(patch % 5) * 0.12) {
			top_block = (patch % 3) ? _autumn_grass : _leaf_litter;
		} else {
			top_block = (patch % 4 == 0) ? _leaf_litter : _dirt_path;
		}
		fill(buf, x, z, y0, y1, bottom, -1, _soil);
		fill(buf, x, z, y0, y1, -1, 0, top_block);
		return;
	}
	const int64_t top = _bank + h(vx >> 2, vz >> 2, 7) % 3 - 1;
	const int64_t low = is_cliff ? _floor - 4 : bottom;
	if (o > -1.0 && !is_cliff) {
		// The lane's dry-stone face: courses of mossy rock, a mossy cap.
		for (int64_t course = low; course < top - 1; course += 2) {
			const int stone = h((vx + vz + (course >> 1) * 2) >> 2, course) % 3 == 0 ? _moss_rock : _strata_grey;
			fill(buf, x, z, y0, y1, course, MIN(course + 2, top - 1), stone);
		}
		fill(buf, x, z, y0, y1, top - 1, top, (h(vx, vz) % 3) ? _moss : _leaf_litter);
		return;
	}
	if (is_cliff) {
		fill(buf, x, z, y0, y1, low, top - 2, ((vx + vz) % 5) ? _ash_rock : _strata_dark);
		fill(buf, x, z, y0, y1, top - 2, top - 1, _soil);
	} else {
		fill(buf, x, z, y0, y1, low, top - 1, _soil);
	}
	const int64_t patch = h(vx / 3, vz / 3, 11);
	fill(buf, x, z, y0, y1, top - 1, top, (patch % 3) ? _leaf_litter : _autumn_grass);
}

void CastleVoxelGenerator::chasm(VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz) const {
	const double mx = (vx + 0.5) / FINE;
	const double mz = (vz + 0.5) / FINE;
	const double river = std::fabs(mx - 7.0 * std::sin(mz * 0.045) - 3.0 * std::sin(mz * 0.13));
	const int64_t top = _floor + (river < 4.0 ? 0 : 1 + h(vx >> 2, vz >> 2) % 3);
	fill(buf, x, z, y0, y1, _floor - 8, top - 1, _basalt);
	const int cap = river < 3.2 ? _lava : river < 5.0 ? _cinder_soil : ((vx + vz) % 3) ? _basalt : _ash_rock;
	fill(buf, x, z, y0, y1, top - 1, top, cap);
}

void CastleVoxelGenerator::bridge(
		VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz, int64_t rail_top) const {
	const double mz = (vz + 0.5) / FINE;
	double nearest = INFINITY;
	for (int i = 0; i < _pier_count; ++i) {
		nearest = MIN(nearest, std::fabs(mz - _piers[i]));
	}
	int64_t under;
	if (nearest < 1.25) {
		under = _floor - 4;
	} else {
		const double t = CLAMP((8.0 - nearest) / 6.75, 0.0, 1.0);
		under = int64_t((-1.5 - 5.5 * std::pow(t, 2.0)) * FINE);
	}
	fill(buf, x, z, y0, y1, under, -1, ((vz >> 1) % 2) ? _keep_stone_b : _keep_stone_c);
	if (rail_top > 0) {
		fill(buf, x, z, y0, y1, -1, rail_top - 1, _keep_stone_a);
		fill(buf, x, z, y0, y1, rail_top - 1, rail_top, _keep_trim);
		return;
	}
	const double ax = std::fabs((vx + 0.5) / FINE);
	const int deck = ax > _bridge_x - 1.5 ? _keep_trim : flag(vx, vz);
	fill(buf, x, z, y0, y1, -1, 0, deck);
}

void CastleVoxelGenerator::castle_floor(
		VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz, int64_t bottom) const {
	fill(buf, x, z, y0, y1, bottom, -1, _keep_stone_b);
	const double mz = (vz + 0.5) / FINE;
	int top = flag(vx, vz);
	if (mz < _front_z_end && mz > _dais_z_end) {
		top = carpet(vx, vz, top);
	}
	fill(buf, x, z, y0, y1, -1, 0, top);
}

int CastleVoxelGenerator::flag(int64_t vx, int64_t vz) const {
	const int64_t row = vz >> 3;
	const int64_t sx = vx + ((row % 2) ? 4 : 0);
	if ((sx & 7) == 0 || (vz & 7) == 0) {
		return _keep_grout;
	}
	return (h(sx >> 3, row) % 3) ? _keep_flag_a : _keep_flag_b;
}

int CastleVoxelGenerator::carpet(int64_t vx, int64_t vz, int fallback) const {
	const double across = std::fabs((vx + 0.5) / FINE);
	if (across >= 2.0) {
		return fallback;
	}
	if (across > 1.72) {
		return _carpet_saffron;
	}
	const double along = (vz + 0.5) / FINE;
	const double diamond = std::fabs(fposmod_d(along, 3.0) - 1.5) + across;
	if ((diamond < 0.7 && diamond > 0.45) || diamond < 0.15) {
		return _carpet_saffron;
	}
	return _carpet_crimson;
}

void CastleVoxelGenerator::wall(VoxelBuffer &buf, int x, int z, int64_t y0, int64_t y1, int64_t vx, int64_t vz, int64_t mx,
		int64_t mz, int64_t top, int64_t bottom) const {
	if (((mx + mz) & 1) == 0 && top >= 10 * FINE) {
		top += 3; // battlements
	}
	// Faces: the voxel on a metre edge whose neighbour isn't wall.
	const int64_t lx = vx & 3;
	const int64_t lz = vz & 3;
	int inside = -1; // the neighbour's kind, if this voxel is a face
	if (lx == 0) {
		inside = other(mx - 1, mz, inside);
	}
	if (lx == 3) {
		inside = other(mx + 1, mz, inside);
	}
	if (lz == 0) {
		inside = other(mx, mz - 1, inside);
	}
	if (lz == 3) {
		inside = other(mx, mz + 1, inside);
	}
	if (inside < 0) {
		fill(buf, x, z, y0, y1, bottom, top, _keep_stone_b);
		return;
	}
	fill(buf, x, z, y0, y1, bottom, 2, _keep_trim); // the plinth
	const int64_t along = (lz == 0 || lz == 3) ? vx : vz;
	const int stones[3] = { _keep_stone_a, _keep_stone_b, _keep_stone_c };
	const int64_t end = MIN(top - 2, y1);
	for (int64_t course = MAX(int64_t(2), y0); course < end; course += 2) { // y0 is even (block origins)
		const int64_t shift = ((course >> 1) & 1) ? 2 : 0;
		const bool joint = ((along + shift) & 3) == 0;
		const int brick = joint ? _keep_grout : stones[h((along + 2 * ((course >> 1) & 1)) >> 2, course >> 1) % 3];
		fill(buf, x, z, y0, y1, course, MIN(course + 2, top - 2), brick);
	}
	fill(buf, x, z, y0, y1, top - 2, top, _keep_trim); // the cornice
	// Lancet windows of firelight along the throne hall's inside walls.
	const double fz = (vz + 0.5) / FINE;
	if (inside == FLOOR && fz < _hall_z1 && fz > _hall_z0 && (lx == 0 || lx == 3)) {
		const double slot = fposmod_d(fz + 4.5, 9.0);
		if (slot > 3.6 && slot < 5.4) {
			const int64_t peak = 9 * FINE - int64_t(std::fabs(slot - 4.5) * 4.0);
			fill(buf, x, z, y0, y1, 3 * FINE, peak, _keep_window);
		}
	}
}

int CastleVoxelGenerator::other(int64_t mx, int64_t mz, int current) const {
	if (current >= 0) {
		return current;
	}
	const int64_t i = index(mx, mz);
	if (i < 0) {
		return -1;
	}
	const int k = _kind[i];
	return k == WALL ? -1 : k;
}

// Above the battlements or under the chasm floor: all air (as generate_block leaves it).
bool CastleVoxelGenerator::get_uniform_block_hint(
		Vector3i origin_in_voxels, Vector3i size, int lod, uint64_t &out_value) const {
	if (!_configured || lod != 0) {
		return false;
	}
	const int64_t y0 = origin_in_voxels.y;
	const int64_t y1 = int64_t(origin_in_voxels.y) + size.y;
	if (y0 >= 20 * FINE || y1 <= _floor - 8) {
		out_value = 0;
		return true;
	}
	return false;
}

CastleVoxelGenerator::Result CastleVoxelGenerator::generate_block(VoxelQueryData input) {
	Result result;
	if (!_configured || input.lod != 0) {
		return result;
	}
	VoxelBuffer &buf = input.voxel_buffer;
	const Vector3i origin = input.origin_in_voxels;
	const Vector3i size = buf.get_size();
	const int64_t y0 = origin.y;
	const int64_t y1 = int64_t(origin.y) + size.y;
	if (y0 >= 20 * FINE || y1 <= _floor - 8) {
		return result;
	}
	const uint8_t *kind = _kind.ptr();
	const float *height = _height.ptr();
	const uint8_t *cliff = _cliff.ptr();
	const uint8_t *paved = _paved.ptr();
	for (int z = 0; z < size.z; ++z) {
		const int64_t vz = int64_t(origin.z) + z;
		const int64_t mz = vz >> 2;
		for (int x = 0; x < size.x; ++x) {
			const int64_t vx = int64_t(origin.x) + x;
			const int64_t mx = vx >> 2;
			const int64_t i = index(mx, mz);
			if (i < 0) {
				fill(buf, x, z, y0, y1, DEEP, _bank - 1, _soil);
				fill(buf, x, z, y0, y1, _bank - 1, _bank, _leaf_litter);
				continue;
			}
			const int64_t bottom = cliff[i] == 1 ? _floor - 4 : DEEP;
			switch (kind[i]) {
				case WOODS:
					woods(buf, x, z, y0, y1, vx, vz, bottom, paved[i] == 1, cliff[i] == 1);
					break;
				case CHASM:
					chasm(buf, x, z, y0, y1, vx, vz);
					break;
				case BRIDGE:
					bridge(buf, x, z, y0, y1, vx, vz, 0);
					break;
				case PARAPET: {
					const bool post = posmod_i(mz, 6) == 0;
					const int64_t top = int64_t(double(height[i]) * FINE) + (post ? 4 : 0);
					if (std::fabs(mx + 0.5) <= _bridge_x + 0.5 && mz < _bridge_z_end) {
						bridge(buf, x, z, y0, y1, vx, vz, top);
					} else {
						fill(buf, x, z, y0, y1, bottom, top - 1, _keep_stone_a);
						fill(buf, x, z, y0, y1, top - 1, top, _keep_trim);
					}
				} break;
				case FLOOR:
					castle_floor(buf, x, z, y0, y1, vx, vz, bottom);
					break;
				case WALL:
					wall(buf, x, z, y0, y1, vx, vz, mx, mz, int64_t(double(height[i]) * FINE), bottom);
					break;
				case CRAG: {
					const int64_t top = int64_t(double(height[i]) * FINE) + h(vx >> 1, vz >> 1) % 5 + (h(mx, mz) % 4);
					fill(buf, x, z, y0, y1, bottom, top - 1, ((vx + vz) % 7) ? _ash_rock : _strata_dark);
					fill(buf, x, z, y0, y1, top - 1, top, h(vx >> 2, vz >> 2, 3) % 3 == 0 ? _moss_rock : _ash_rock);
				} break;
				case DAIS: {
					const bool edge = ((vx & 3) == 0 && kind_at(mx - 0.5, mz + 0.5) != DAIS) ||
							((vx & 3) == 3 && kind_at(mx + 1.5, mz + 0.5) != DAIS) ||
							((vz & 3) == 3 && kind_at(mx + 0.5, mz + 1.5) != DAIS);
					const int64_t top = int64_t(double(height[i]) * FINE);
					fill(buf, x, z, y0, y1, bottom, top - 1, _keep_stone_c);
					const int cap = edge ? _keep_trim : carpet(vx, vz, _keep_flag_a);
					fill(buf, x, z, y0, y1, top - 1, top, cap);
				} break;
				default:
					break;
			}
		}
	}
	return result;
}
