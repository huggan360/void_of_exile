class_name SurfaceBlocks
## Block types of the Surface's 0.25 m voxel terrain. Ids below Blocks.COUNT
## are the shared blocks (fortress walls, ruins and runes keep theirs); the
## Surface's own ground follows. All of them draw with one material
## (surface_terrain.gdshader), which finds each block's palette row from the
## atlas tile the mesher writes, so a terrain chunk is a single draw call.
##
## A palette: [style, [color a, b, c, d, e], emission, roughness]; the styles
## are the shader's (Blocks.Style plus STRATA, PLANKS, LEAVES).

enum Style { STRATA = 12, PLANKS = 13, LEAVES = 14, VEIN = 15, PANES = 16 }

enum {
	GRASS = Blocks.COUNT, GRASS_LUSH, GRASS_DRY, MEADOW, FOREST_FLOOR, MOSS, SOIL, DIRT_PATH,
	COBBLE, DIRT_ROAD, PLAZA_STONE, FARM_SOIL, SAND_FINE, RIVERBED, RIVER_STONE,
	STRATA_GREY, STRATA_WARM, STRATA_DARK, STRATA_SAND, STRATA_FROST, SNOW_FINE, TUNDRA_FINE,
	ASH_FINE, BASALT, DESERT_FINE, DEEP_SAND_FINE, BLUE_MOSS_FINE, DEEP_STONE_FINE, JUNGLE_FINE,
	PLANKS, SEAFLOOR_FINE, CRACKED_EARTH, BLACK_SAND, YARD, ROAD_SAND, ROAD_ASH, ROAD_SNOW,
	GRAVEL_FINE, MOSS_ROCK, VINE, VINE_FLOWER, ROOTS, ICE_FINE,
	# The fine dungeons' own (Dungeons.THEMES, FineDungeonGenerator).
	SPORE_LOAM, MYCELIUM, FUNGAL_ROCK, SHELF_CAP,
	WET_PLANKS, WET_SAND, BARNACLE_ROCK, KELP_TOP, TIDE_POOL,
	JADE_TILE, JADE_BRICK, TEMPLE_STONE, GOLD_GLYPH, JUNGLE_MOSS,
	SOUL_LOAM, SPIRIT_MOSS, GHOST_STONE, PALE_STONE, SOUL_POOL,
	GLACIER, BARROW_STONE, RUNE_ICE, FROST_FLAG,
	GLASS_SAND, GLASS_VEIN, GLASS_CLEAR, GLASS_TILE,
	BASALT_TILE, CATHEDRAL_BRICK, STAINED_GLASS,
	KINTSUGI, STARFIELD, MOON_DUST, VOID_TILE,
	# The endgame (docs/ENDGAME.md): the Reliquary and the Hollow Heart.
	CELLAR_FLAG, CELLAR_FLAG_DARK, CELLAR_OAK, CELLAR_GLASS, WINE_STAIN,
	HEART_TILE, HEART_TILE_DARK, HEART_BRICK, HEART_GLASS, HEART_GOLD,
	CARPET_VIOLET, CARPET_IVORY, CARPET_CRIMSON, CARPET_SAFFRON,
	# The five outer biomes' ground (docs/WORLD.md).
	MOOR_GRASS_FINE, HEATHER_FINE, AUTUMN_GRASS_FINE, LEAF_LITTER_FINE, SLATE_FINE, STRATA_SLATE, CRYSTAL_FINE,
	STEPPE_FINE, RED_EARTH_FINE, PALE_SAND_FINE, MARBLE_FINE, STRATA_MARBLE,
	# Morgrave's castle and the Ashwood round it (CastleFineGenerator).
	KEEP_STONE_A, KEEP_STONE_B, KEEP_STONE_C, KEEP_TRIM, KEEP_FLAG_A, KEEP_FLAG_B, KEEP_GROUT, KEEP_WINDOW,
	ASHEN_SOIL, CINDER_SOIL, CHAR_BARK, EMBER_BARK, EMBER_LEAVES, ASH_ROCK,
	# The built world (2026-12-07): real materials (SURFACE_TEX).
	SIDEWALK, SIDEWALK_OLD, STONE_TILES, MARBLE_FLOOR, FAN_COBBLE, GOLD_TRIM, ENGRAVED_STONE,
	BRICK_WALL, STONE_WALL, BARK, GRAVEL_ROAD, MUD, PEBBLES,
	COUNT,
}

const S := Blocks.Style
## Layers of assets/materials/terrain/terrain_*.png (tools/materials/import_materials.py TERRAIN, same order).
const TERRAIN_LAYERS := ["grass_lush", "grass_dry", "grass_ground", "dirt", "dirt_light", "mud", "leaves", "gravel",
	"pebbles", "cobble", "sidewalk", "sidewalk_old", "stone_tiles", "rock", "stone_wall", "sand", "ground_stone",
	"planks", "bricks", "marble", "fan_cobble", "gold", "engraved", "bark"]
## Blocks drawn with a real material: [layer, realness, metres per repeat, normal strength].
## Realness 0 keeps the palette's voxel colours and takes the texture's light and shade
## (natural ground keeps its painted look); 1 shows the texture's own colours (built things).
const SURFACE_TEX := {
	GRASS: ["grass_lush", 0.0, 3.0, 0.5], GRASS_LUSH: ["grass_lush", 0.0, 3.0, 0.5], MEADOW: ["grass_lush", 0.0, 3.0, 0.5],
	YARD: ["grass_ground", 0.0, 3.0, 0.5], GRASS_DRY: ["grass_dry", 0.0, 3.0, 0.5], STEPPE_FINE: ["grass_dry", 0.0, 3.0, 0.5],
	AUTUMN_GRASS_FINE: ["grass_dry", 0.0, 3.0, 0.5], MOSS: ["grass_lush", 0.0, 2.0, 0.5], TUNDRA_FINE: ["grass_dry", 0.0, 3.0, 0.4],
	JUNGLE_FINE: ["grass_lush", 0.0, 3.0, 0.5],
	FOREST_FLOOR: ["leaves", 0.0, 2.5, 0.6], LEAF_LITTER_FINE: ["leaves", 0.25, 2.5, 0.6],
	SOIL: ["dirt", 0.0, 3.0, 0.6], FARM_SOIL: ["dirt", 0.0, 3.0, 0.7], DIRT_PATH: ["dirt_light", 0.0, 3.0, 0.6],
	DIRT_ROAD: ["dirt_light", 0.0, 3.0, 0.6], GRAVEL_FINE: ["gravel", 0.55, 2.0, 0.8], RIVERBED: ["pebbles", 0.35, 2.0, 0.8],
	RIVER_STONE: ["pebbles", 0.5, 1.5, 0.8], COBBLE: ["cobble", 0.85, 2.0, 0.9], PLAZA_STONE: ["stone_tiles", 0.75, 2.5, 0.8],
	STRATA_GREY: ["rock", 0.0, 4.0, 0.8], STRATA_WARM: ["rock", 0.0, 4.0, 0.8], MOSS_ROCK: ["rock", 0.15, 3.0, 0.8],
	STRATA_FROST: ["rock", 0.0, 4.0, 0.7], STRATA_SLATE: ["rock", 0.0, 4.0, 0.8], STRATA_MARBLE: ["rock", 0.0, 4.0, 0.6],
	SAND_FINE: ["sand", 0.0, 3.0, 0.5], DESERT_FINE: ["sand", 0.0, 3.0, 0.5], PALE_SAND_FINE: ["sand", 0.0, 3.0, 0.5],
	SEAFLOOR_FINE: ["sand", 0.0, 3.0, 0.5], STRATA_SAND: ["ground_stone", 0.0, 4.0, 0.6], BASALT: ["ground_stone", 0.0, 3.0, 0.7],
	PLANKS: ["planks", 0.8, 2.0, 0.8],
	SIDEWALK: ["sidewalk", 0.9, 2.0, 0.9], SIDEWALK_OLD: ["sidewalk_old", 0.9, 2.0, 0.9], STONE_TILES: ["stone_tiles", 0.9, 2.5, 0.9],
	MARBLE_FLOOR: ["marble", 0.95, 2.5, 0.7], FAN_COBBLE: ["fan_cobble", 0.55, 2.5, 0.9], GOLD_TRIM: ["gold", 1.0, 1.5, 0.8],
	ENGRAVED_STONE: ["engraved", 0.95, 2.0, 1.0], BRICK_WALL: ["bricks", 0.95, 2.0, 1.0], STONE_WALL: ["stone_wall", 0.9, 2.5, 1.0],
	BARK: ["bark", 0.85, 2.0, 1.0], GRAVEL_ROAD: ["gravel", 0.7, 2.0, 0.8], MUD: ["mud", 0.6, 2.5, 0.8], PEBBLES: ["pebbles", 0.85, 1.6, 0.9],
}
const TEXTURES := {
	GRASS: [S.GRASS, [Color("5f9a3e"), Color("6fa848"), Color("86b955"), Color("f2e27a"), Color("6b4a30")], 0.0, 0.92],
	GRASS_LUSH: [S.GRASS, [Color("4f8c38"), Color("5d9b40"), Color("74b04e"), Color("f0a8c8"), Color("5e4029")], 0.0, 0.92],
	GRASS_DRY: [S.GRASS, [Color("8a9c48"), Color("9aa852"), Color("b0b45e"), Color("e6d070"), Color("6f5234")], 0.0, 0.92],
	MEADOW: [S.GRASS, [Color("78ad4c"), Color("88ba56"), Color("9cc860"), Color("f5f0f8"), Color("6b4a30")], 0.0, 0.92],
	FOREST_FLOOR: [S.GRASS, [Color("3f6b30"), Color("4b7835"), Color("6a6a34"), Color("b8742e"), Color("4a3524")], 0.0, 0.95],
	MOSS: [S.GRASS, [Color("4e7a34"), Color("5b8a3a"), Color("6f9a44"), Color("c8d070"), Color("57493a")], 0.0, 0.95],
	SOIL: [S.SPECKLE, [Color("6b4a30"), Color("5e4029"), Color("7a563a"), Color("8f8478"), Color.BLACK], 0.0, 0.95],
	DIRT_PATH: [S.SPECKLE, [Color("9a7a52"), Color("8c6c46"), Color("a88a60"), Color("b8b0a0"), Color.BLACK], 0.0, 0.95],
	COBBLE: [S.COBBLE, [Color("9a958a"), Color("888378"), Color("5a564f"), Color.BLACK, Color("a8a090")], 0.0, 0.8],
	DIRT_ROAD: [S.SPECKLE, [Color("a08058"), Color("93734e"), Color("ab8f66"), Color("8a8a80"), Color.BLACK], 0.0, 0.95],
	PLAZA_STONE: [S.TILES, [Color("b4ab98"), Color("a69d8a"), Color("6e665a"), Color.BLACK, Color("c0b8a4")], 0.0, 0.75],
	FARM_SOIL: [S.SPECKLE, [Color("6e4c30"), Color("5f412a"), Color("7d5838"), Color("96a050"), Color.BLACK], 0.0, 0.95],
	SAND_FINE: [S.SAND, [Color("e6d6a6"), Color("dccb98"), Color("c8b582"), Color("f8f2e4"), Color.BLACK], 0.0, 0.9],
	RIVERBED: [S.SPECKLE, [Color("7d786a"), Color("6c6a60"), Color("8e8a78"), Color("a8a490"), Color.BLACK], 0.0, 0.7],
	RIVER_STONE: [S.SPECKLE, [Color("8d8a84"), Color("7a7872"), Color("a09c94"), Color("6a8a50"), Color.BLACK], 0.0, 0.55],
	STRATA_GREY: [Style.STRATA, [Color("8a8680"), Color("7a7670"), Color("9a958c"), Color("b8b0a0"), Color("5f8a3e")], 0.0, 0.9],
	STRATA_WARM: [Style.STRATA, [Color("9a8670"), Color("8a7660"), Color("a8957c"), Color("c8b090"), Color("5f8a3e")], 0.0, 0.9],
	STRATA_DARK: [Style.STRATA, [Color("3e3a3a"), Color("332f30"), Color("4a4442"), Color("ff6a20"), Color("2e2a2a")], 0.0, 0.85],
	STRATA_SAND: [Style.STRATA, [Color("c8946a"), Color("b8845c"), Color("d8a87c"), Color("e8c8a0"), Color("c8a070")], 0.0, 0.9],
	STRATA_FROST: [Style.STRATA, [Color("7c828e"), Color("6c7280"), Color("8c929c"), Color("c8d8e8"), Color("e8f0f8")], 0.0, 0.85],
	SNOW_FINE: [S.SNOW, [Color("eef3f8"), Color("dde7f2"), Color("6a7280"), Color("ffffff"), Color("7c828e")], 0.8, 0.6],
	TUNDRA_FINE: [S.GRASS, [Color("788c74"), Color("6c806c"), Color("8a9a84"), Color("e8eef6"), Color("5c5a58")], 0.0, 0.9],
	ASH_FINE: [S.CRACKED, [Color("4a4240"), Color("3e3836"), Color("1a1414"), Color("ff6a1a"), Color("332d2b")], 3.0, 0.95],
	BASALT: [S.SPECKLE, [Color("3a3434"), Color("2e2a2a"), Color("484040"), Color("6a3020"), Color.BLACK], 0.0, 0.8],
	DESERT_FINE: [S.SAND, [Color("e8bc78"), Color("dcae6a"), Color("c89a58"), Color("f8e0b0"), Color.BLACK], 0.0, 0.9],
	DEEP_SAND_FINE: [S.SAND, [Color("f2c460"), Color("e8b450"), Color("d8a040"), Color("fff0c0"), Color.BLACK], 0.0, 0.9],
	BLUE_MOSS_FINE: [S.MOSS, [Color("34557e"), Color("2c4a70"), Color("3e6690"), Color("5ae6ff"), Color("3a4058")], 3.0, 0.9],
	# The Deep Dark's bog: black peat and moss with faint green glints.
	DEEP_STONE_FINE: [S.MOSS, [Color("15180f"), Color("1b1f14"), Color("0f120b"), Color("3dff8a"), Color("0b0c09")], 0.6, 0.97],
	JUNGLE_FINE: [S.GRASS, [Color("2f7a2c"), Color("38882f"), Color("4a9a38"), Color("ee5a7a"), Color("4c3a24")], 0.0, 0.92],
	PLANKS: [Style.PLANKS, [Color("9a6e44"), Color("8a6240"), Color("4e3624"), Color("2a2a2a"), Color.BLACK], 0.0, 0.85],
	SEAFLOOR_FINE: [S.SAND, [Color("a89c78"), Color("9a8e6c"), Color("8a7e5e"), Color("c8c0a8"), Color.BLACK], 0.0, 0.9],
	CRACKED_EARTH: [S.CRACKED, [Color("c89a68"), Color("b88a5a"), Color("8a6440"), Color("8a6440"), Color.BLACK], 0.0, 0.95],
	BLACK_SAND: [S.SAND, [Color("3a3638"), Color("312e30"), Color("4a4446"), Color("ff7a30"), Color.BLACK], 0.0, 0.85],
	YARD: [S.GRASS, [Color("7a9a48"), Color("8a8a4e"), Color("9a8458"), Color("e8d880"), Color("6b4a30")], 0.0, 0.94],
	ROAD_SAND: [S.COBBLE, [Color("d8b080"), Color("c8a070"), Color("9a7650"), Color.BLACK, Color("e0bc8c")], 0.0, 0.85],
	ROAD_ASH: [S.COBBLE, [Color("4a4040"), Color("3c3434"), Color("1c1818"), Color.BLACK, Color("5a4a44")], 0.0, 0.85],
	ROAD_SNOW: [S.COBBLE, [Color("a8acb4"), Color("989ca4"), Color("6a6e78"), Color.BLACK, Color("dfe6ee")], 0.0, 0.75],
	GRAVEL_FINE: [S.SPECKLE, [Color("9a968c"), Color("86827a"), Color("aaa498"), Color("6e6a62"), Color.BLACK], 0.0, 0.9],
	MOSS_ROCK: [Style.STRATA, [Color("7e7c74"), Color("6e6c66"), Color("8e8a80"), Color("a8a490"), Color("5f8a3e")], 0.0, 0.9],
	VINE: [Style.LEAVES, [Color("3e7a32"), Color("4a8a38"), Color("5c9a42"), Color("e8e0f0"), Color("3e7a32")], 0.0, 0.9],
	VINE_FLOWER: [Style.LEAVES, [Color("447e34"), Color("508c3a"), Color("5c9a42"), Color("d878b0"), Color("447e34")], 0.0, 0.9],
	ROOTS: [S.SPECKLE, [Color("5a3e28"), Color("4e3624"), Color("6a4a30"), Color("7a6040"), Color.BLACK], 0.0, 0.95],
	ICE_FINE: [S.ICE, [Color("b8d8ec"), Color("a4cce4"), Color("e4f4ff"), Color.BLACK, Color.BLACK], 0.0, 0.15],
	# The Sporewomb: loam dusted with glowing spores, pale mycelium, amber-veined rock, shelf fungus.
	SPORE_LOAM: [S.MOSS, [Color("4a3626"), Color("553d2a"), Color("3e2e22"), Color("ffc04a"), Color("2e2219")], 2.0, 0.95],
	MYCELIUM: [S.GRASS, [Color("cfc6ae"), Color("b8ae94"), Color("e2dccb"), Color("6fe0d0"), Color("4a3626")], 0.0, 0.9],
	FUNGAL_ROCK: [Style.VEIN, [Color("5a4a3c"), Color("4e4034"), Color("665443"), Color("ffb347"), Color("4fd8c8")], 2.2, 0.9],
	SHELF_CAP: [S.MOSS, [Color("b8742e"), Color("a2652a"), Color("c98a3c"), Color("6fe8d6"), Color("5a4a3c")], 2.5, 0.85],
	# Saltbone Wreck: wet planks and sand, barnacled rock, kelp, glowing tide pools.
	WET_PLANKS: [Style.PLANKS, [Color("5a4330"), Color("4c3828"), Color("2a2018"), Color("6a7a70"), Color.BLACK], 0.0, 0.6],
	WET_SAND: [S.SAND, [Color("8a8068"), Color("7c735e"), Color("6a634f"), Color("c8d0c0"), Color.BLACK], 0.0, 0.7],
	BARNACLE_ROCK: [Style.STRATA, [Color("4a5450"), Color("3e4744"), Color("56605a"), Color("d8d4c4"), Color("3f6a4a")], 0.0, 0.8],
	KELP_TOP: [Style.LEAVES, [Color("2f4a2a"), Color("3a5a30"), Color("48663a"), Color("8ad8b0"), Color("2f4a2a")], 0.0, 0.7],
	TIDE_POOL: [S.CRYSTAL, [Color("1f6a6a"), Color("2a8a84"), Color("6af0e0"), Color.BLACK, Color.BLACK], 1.2, 0.1],
	# The Jade Ziggurat: jade tiles and bricks, mossy limestone, gold glyphs.
	JADE_TILE: [S.TILES, [Color("3f8a6a"), Color("357a5c"), Color("1f4a38"), Color.BLACK, Color("d8b04a")], 0.0, 0.5],
	JADE_BRICK: [S.BRICK, [Color("4a9a74"), Color("3c8462"), Color("244a3a"), Color("5aa882"), Color("3c8462")], 0.0, 0.55],
	TEMPLE_STONE: [Style.STRATA, [Color("a8a088"), Color("9a927a"), Color("b8b098"), Color("d8b04a"), Color("4f8a3a")], 0.0, 0.85],
	GOLD_GLYPH: [Style.VEIN, [Color("3f8a6a"), Color("357a5c"), Color("4a9a74"), Color("ffd060"), Color("6af0a0")], 2.5, 0.5],
	JUNGLE_MOSS: [S.MOSS, [Color("3f7a2e"), Color("4a8a34"), Color("56963c"), Color("ff7ab0"), Color("3e5a34")], 1.0, 0.9],
	# Afterlife: dark loam full of soul light, spirit moss, veined ghost stone, pale arches, soul pools.
	SOUL_LOAM: [S.MOSS, [Color("1c1a2e"), Color("221f38"), Color("2a2542"), Color("5ff0ff"), Color("151322")], 3.0, 0.95],
	SPIRIT_MOSS: [S.GRASS, [Color("1f3a44"), Color("24424e"), Color("2a3158"), Color("d070ff"), Color("1c1a2e")], 0.0, 0.9],
	GHOST_STONE: [Style.VEIN, [Color("2c2a44"), Color("25233a"), Color("34314f"), Color("5ff0ff"), Color("e070ff")], 3.0, 0.85],
	PALE_STONE: [Style.STRATA, [Color("8f8ca8"), Color("7f7c98"), Color("a09cb8"), Color("c8f8ff"), Color("4a5a8a")], 0.0, 0.8],
	SOUL_POOL: [S.CRYSTAL, [Color("123048"), Color("1a4a66"), Color("8ff8ff"), Color.BLACK, Color.BLACK], 2.0, 0.1],
	# Rimewake Barrow: glacier ice, frosted barrow stone, rune veins, frozen flagstones.
	GLACIER: [S.CRYSTAL, [Color("5a98c8"), Color("7ab4dc"), Color("d0f0ff"), Color.BLACK, Color.BLACK], 0.6, 0.15],
	BARROW_STONE: [Style.STRATA, [Color("4a5262"), Color("3e4554"), Color("566072"), Color("a8d8ff"), Color("e8f0f8")], 0.0, 0.85],
	RUNE_ICE: [Style.VEIN, [Color("3a4a62"), Color("334156"), Color("44566e"), Color("6ad0ff"), Color("a0ffd8")], 2.5, 0.6],
	FROST_FLAG: [S.TILES, [Color("5a6474"), Color("4e5868"), Color("2a303a"), Color.BLACK, Color("dfe8f0")], 0.0, 0.6],
	# The Glass Labyrinth: white-gold sand, glass with rainbow light running in it, clear glass, glass tiles.
	GLASS_SAND: [S.SAND, [Color("f0e2c0"), Color("e6d6b0"), Color("d8c69c"), Color("ffffff"), Color.BLACK], 0.0, 0.85],
	GLASS_VEIN: [Style.VEIN, [Color("d8c89a"), Color("e6dab0"), Color("c8b888"), Color("ff8af0"), Color("7af0ff")], 2.0, 0.15],
	GLASS_CLEAR: [S.ICE, [Color("cfe6ee"), Color("e2f2f6"), Color("ffffff"), Color.BLACK, Color.BLACK], 0.0, 0.05],
	GLASS_TILE: [S.TILES, [Color("e8dcc0"), Color("dccfae"), Color("b8a888"), Color.BLACK, Color("ffe08a")], 0.0, 0.3],
	# The Unlit Cathedral: black basalt tiles and bricks, stained glass.
	BASALT_TILE: [S.TILES, [Color("2a2830"), Color("24222a"), Color("121116"), Color.BLACK, Color("8a5ab8")], 0.0, 0.5],
	CATHEDRAL_BRICK: [S.BRICK, [Color("2e2c36"), Color("26242e"), Color("141318"), Color("3a3844"), Color("26242e")], 0.0, 0.8],
	STAINED_GLASS: [Style.PANES, [Color("e04a8a"), Color("8a4ae0"), Color("4a6ae0"), Color("f0c04a"), Color("18161c")], 3.0, 0.2],
	# The Starless Sepulchre: black stone mended with gold, starfield walls, moon dust, void tiles.
	KINTSUGI: [Style.VEIN, [Color("141218"), Color("18161e"), Color("1e1b26"), Color("ffc24a"), Color("fff0b0")], 3.5, 0.4],
	STARFIELD: [Style.VEIN, [Color("0a0a14"), Color("0e0e1a"), Color("121222"), Color("ffffff"), Color("8a7aff")], 2.0, 0.6],
	MOON_DUST: [S.SAND, [Color("d8d4e0"), Color("ccc8d6"), Color("bab6c6"), Color("ffffff"), Color.BLACK], 0.0, 0.9],
	VOID_TILE: [S.TILES, [Color("1c1a24"), Color("17151e"), Color("6a5428"), Color.BLACK, Color("ffc24a")], 0.0, 0.4],
	# The Reliquary: pale lavender-grey flagstones, dark oak panelling, red and green stained glass, black wine.
	CELLAR_FLAG: [S.TILES, [Color("a49cb2"), Color("978fa6"), Color("6e667e"), Color.BLACK, Color("bdb5c8")], 0.0, 0.55],
	CELLAR_FLAG_DARK: [S.TILES, [Color("857d94"), Color("7a7289"), Color("59526a"), Color.BLACK, Color("a098b0")], 0.0, 0.6],
	CELLAR_OAK: [Style.PLANKS, [Color("5a3a22"), Color("4e321e"), Color("2c1c12"), Color("70492b"), Color("3e2818")], 0.0, 0.8],
	CELLAR_GLASS: [Style.PANES, [Color("b0203a"), Color("2a8a4a"), Color("8a1a30"), Color("e0b040"), Color("1a1214")], 2.6, 0.2],
	WINE_STAIN: [S.SPECKLE, [Color("3a0a14"), Color("2c0710"), Color("4e0f1c"), Color("7a1828"), Color("1e050a")], 0.15, 0.25],
	# The Hollow Heart: dark navy tiles and brick, teal glass, gold trim; a carpet for each wing.
	HEART_TILE: [S.TILES, [Color("1e2440"), Color("1a2038"), Color("0e1222"), Color.BLACK, Color("3a4a7a")], 0.0, 0.45],
	HEART_TILE_DARK: [S.TILES, [Color("161b32"), Color("12162a"), Color("0a0d1a"), Color.BLACK, Color("2a3666")], 0.0, 0.5],
	HEART_BRICK: [S.BRICK, [Color("232a4a"), Color("1c2240"), Color("0c0f1e"), Color("2e3760"), Color("1c2240")], 0.0, 0.75],
	HEART_GLASS: [Style.PANES, [Color("2ad6c8"), Color("1a9aa8"), Color("c8fff6"), Color("ffd060"), Color("0c1220")], 3.0, 0.15],
	HEART_GOLD: [Style.VEIN, [Color("232a4a"), Color("1c2240"), Color("2e3760"), Color("ffc84a"), Color("fff0b0")], 2.2, 0.4],
	CARPET_VIOLET: [S.SPECKLE, [Color("5a2a8a"), Color("4e2478"), Color("6a349e"), Color("c8a0ff"), Color("3c1c5e")], 0.0, 0.95],
	CARPET_IVORY: [S.SPECKLE, [Color("e8e0cc"), Color("dcd4c0"), Color("f2ecdc"), Color("ffd060"), Color("c8c0aa")], 0.0, 0.95],
	CARPET_CRIMSON: [S.SPECKLE, [Color("8e1f24"), Color("7d1a20"), Color("a3282c"), Color("e0b040"), Color("6d161c")], 0.0, 0.95],
	# Moonmoor: silver-blue grass and purple heather.
	MOOR_GRASS_FINE: [S.GRASS, [Color("5e7a80"), Color("6a8890"), Color("7e9aa6"), Color("c8e0ff"), Color("3e4a52")], 0.0, 0.92],
	HEATHER_FINE: [S.GRASS, [Color("6a4a7e"), Color("7a5690"), Color("8e64a6"), Color("d8a8ff"), Color("4a3a4e")], 0.0, 0.92],
	# Emberleaf: golden autumn grass and fallen red leaves.
	AUTUMN_GRASS_FINE: [S.GRASS, [Color("a8883e"), Color("b8963e"), Color("c8a44a"), Color("e8603a"), Color("6b4a30")], 0.0, 0.92],
	LEAF_LITTER_FINE: [S.SPECKLE, [Color("a4482a"), Color("b85e2a"), Color("c8862e"), Color("8a3020"), Color("5e3a22")], 0.0, 0.95],
	# The Shatterpeaks: dark slate, its strata, and slate shot through with glowing crystal.
	SLATE_FINE: [S.COBBLE, [Color("4a4858"), Color("40404e"), Color("26262e"), Color("5a5a6c"), Color("3a3a46")], 0.0, 0.8],
	STRATA_SLATE: [Style.STRATA, [Color("3e3e4c"), Color("363644"), Color("4a4a5a"), Color("8a7aff"), Color("2a2a34")], 0.0, 0.85],
	CRYSTAL_FINE: [Style.VEIN, [Color("3a3a48"), Color("34343e"), Color("44445a"), Color("b07aff"), Color("8ad8ff")], 2.4, 0.4],
	# Goldsteppe: tall golden grass and rust-red earth.
	STEPPE_FINE: [S.GRASS, [Color("c0a050"), Color("cca852"), Color("d8b85e"), Color("f0d890"), Color("7a5a30")], 0.0, 0.92],
	RED_EARTH_FINE: [S.CRACKED, [Color("a4583a"), Color("964e34"), Color("6a3424"), Color("b86a44"), Color("8a4a30")], 0.0, 0.9],
	# The Pale Ruins: bleached sand, white marble and its strata.
	PALE_SAND_FINE: [S.SAND, [Color("e4ded0"), Color("d8d2c2"), Color("cac2b0"), Color("ffffff"), Color.BLACK], 0.0, 0.9],
	MARBLE_FINE: [S.TILES, [Color("ecebe4"), Color("e2e0d8"), Color("b8b4a8"), Color.BLACK, Color("d8c08a")], 0.0, 0.45],
	STRATA_MARBLE: [Style.STRATA, [Color("dcdad2"), Color("d0cec4"), Color("e8e6de"), Color("c8a86a"), Color("b8b4a8")], 0.0, 0.6],
	KEEP_STONE_A: [S.SPECKLE, [Color("5c5e6a"), Color("545662"), Color("646672"), Color("4a4c58"), Color.BLACK], 0.0, 0.85],
	KEEP_STONE_B: [S.SPECKLE, [Color("4c4e5a"), Color("464854"), Color("555764"), Color("3e404c"), Color.BLACK], 0.0, 0.85],
	KEEP_STONE_C: [S.SPECKLE, [Color("686a74"), Color("5e606c"), Color("72747e"), Color("52545e"), Color.BLACK], 0.0, 0.85],
	KEEP_TRIM: [S.SPECKLE, [Color("8e8c94"), Color("86848c"), Color("9a98a0"), Color("7a7880"), Color.BLACK], 0.0, 0.7],
	KEEP_FLAG_A: [S.SPECKLE, [Color("6a6670"), Color("625e68"), Color("726e78"), Color("5a5660"), Color.BLACK], 0.0, 0.75],
	KEEP_FLAG_B: [S.SPECKLE, [Color("57545e"), Color("504d57"), Color("5f5c66"), Color("48454f"), Color.BLACK], 0.0, 0.75],
	KEEP_GROUT: [S.SPECKLE, [Color("2c2a30"), Color("28262c"), Color("302e34"), Color("242228"), Color.BLACK], 0.0, 0.95],
	KEEP_WINDOW: [Blocks.Style.LAVA, [Color("5a2a10"), Color("ffb050"), Color("ffe0a0"), Color.BLACK, Color.BLACK], 2.2, 0.4],
	ASHEN_SOIL: [S.SPECKLE, [Color("4a4440"), Color("413c38"), Color("554e48"), Color("36312e"), Color.BLACK], 0.0, 0.95],
	CINDER_SOIL: [S.SPECKLE, [Color("3a3432"), Color("322d2b"), Color("443d3a"), Color("ff6a20"), Color.BLACK], 0.6, 0.95],
	CHAR_BARK: [Style.PLANKS, [Color("2e2624"), Color("26201e"), Color("120e0d"), Color("3a302c"), Color.BLACK], 0.0, 0.95],
	EMBER_BARK: [Style.VEIN, [Color("2a2220"), Color("221c1a"), Color("322926"), Color("ff6a1a"), Color("ffb040")], 2.6, 0.9],
	EMBER_LEAVES: [Style.LEAVES, [Color("8a2416"), Color("a8341a"), Color("c8501e"), Color("ffa040"), Color("7a1e14")], 0.8, 0.9],
	SIDEWALK: [S.TILES, [Color("8c8a86"), Color("807e7a"), Color("5e5c58"), Color.BLACK, Color("9a9894")], 0.0, 0.8],
	SIDEWALK_OLD: [S.TILES, [Color("7e7c78"), Color("74726e"), Color("54524e"), Color.BLACK, Color("8a8884")], 0.0, 0.85],
	STONE_TILES: [S.TILES, [Color("b0aca4"), Color("a29e96"), Color("6e6a64"), Color.BLACK, Color("bcb8b0")], 0.0, 0.75],
	MARBLE_FLOOR: [S.TILES, [Color("e4ded2"), Color("d8d2c6"), Color("b8a888"), Color.BLACK, Color("eee8dc")], 0.0, 0.35],
	FAN_COBBLE: [S.COBBLE, [Color("a8927a"), Color("9a846c"), Color("6a5a48"), Color.BLACK, Color("b49e86")], 0.0, 0.8],
	GOLD_TRIM: [S.TILES, [Color("d8b25a"), Color("c8a04a"), Color("8a6a2a"), Color.BLACK, Color("e8c870")], 0.0, 0.35],
	ENGRAVED_STONE: [S.TILES, [Color("9a968e"), Color("8c8880"), Color("5e5a54"), Color.BLACK, Color("a6a29a")], 0.0, 0.8],
	BRICK_WALL: [S.BRICK, [Color("8a5a44"), Color("7a4e3a"), Color("4a3a30"), Color.BLACK, Color("9a6a52")], 0.0, 0.85],
	STONE_WALL: [S.SPECKLE, [Color("7a7a70"), Color("6c6c62"), Color("8a8a7e"), Color("5a7a3e"), Color.BLACK], 0.0, 0.85],
	BARK: [S.SPECKLE, [Color("5a4a3a"), Color("4e4034"), Color("665444"), Color("4a6a30"), Color.BLACK], 0.0, 0.9],
	GRAVEL_ROAD: [S.SPECKLE, [Color("9a948a"), Color("8a847a"), Color("aaa498"), Color("6a665e"), Color.BLACK], 0.0, 0.9],
	MUD: [S.SPECKLE, [Color("5a4634"), Color("4e3c2c"), Color("66503c"), Color("3a2e22"), Color.BLACK], 0.0, 0.6],
	PEBBLES: [S.SPECKLE, [Color("a09c94"), Color("908c84"), Color("b0aca4"), Color("6a8a50"), Color.BLACK], 0.0, 0.7],
	ASH_ROCK: [Style.STRATA, [Color("3e3a3c"), Color("363234"), Color("484446"), Color("2c2a2c"), Color("403c3e")], 0.0, 0.9],
	CARPET_SAFFRON: [S.SPECKLE, [Color("c8962a"), Color("b88624"), Color("dcaa3a"), Color("fff0b0"), Color("a07420")], 0.0, 0.95],
}

## Walk-through blocks (ivy on the walls).
const NO_COLLISION := [VINE, VINE_FLOWER]

static var _mesher: VoxelMesherBlocky
static var _material: ShaderMaterial


## Style, colors, emission, roughness of any block (shared or Surface).
static func texture(id: int) -> Array:
	if TEXTURES.has(id): return TEXTURES[id]
	if Blocks.TEXTURES.has(id): return Blocks.TEXTURES[id]
	return [S.SPECKLE, [Color.MAGENTA, Color.MAGENTA, Color.MAGENTA, Color.MAGENTA, Color.MAGENTA], 0.0, 0.9]


static func map_color(id: int) -> Color:
	if id == Blocks.AIR: return Color.BLACK
	return texture(id)[1][0]


static func mesher() -> VoxelMesherBlocky:
	if _mesher: return _mesher
	var lib := VoxelBlockyLibrary.new()
	for id in COUNT:
		if id == Blocks.AIR:
			lib.add_model(VoxelBlockyModelEmpty.new())
			continue
		var cube := VoxelBlockyModelCube.new()
		cube.color = Color.WHITE  # the mesher's ambient occlusion darkens this; the shader reads it
		cube.atlas_size_in_tiles = Vector2i(COUNT * 2, 1)
		for side in 6: cube.set_tile(side, Vector2i(id * 2, 0))
		if id in NO_COLLISION:
			cube.collision_aabbs = []
		lib.add_model(cube)
	lib.bake()
	_mesher = VoxelMesherBlocky.new()
	_mesher.library = lib
	_mesher.occlusion_enabled = true
	if "edge_mask_enabled" in _mesher: _mesher.set("edge_mask_enabled", true)  # rounded open edges (voxel_bevel)
	# Coplanar faces alike in every corner (block, ambient occlusion, edge mask) merge into larger quads: open
	# ground is a few quads instead of one per 0.25 m voxel; shading stays as it was (engine patch).
	if "greedy_merge_enabled" in _mesher: _mesher.set("greedy_merge_enabled", true)
	return _mesher


## The one material for the whole terrain.
static func material() -> ShaderMaterial:
	if _material: return _material
	var img := Image.create_empty(COUNT, 7, false, Image.FORMAT_RGBAF)
	for id in COUNT:
		var tex := texture(id)
		var colors: Array = tex[1]
		for i in 5:
			img.set_pixel(id, i, colors[i] if i < colors.size() else Color.BLACK)
		var emission: float = tex[2] if tex.size() > 2 else 0.0
		var rough: float = tex[3] if tex.size() > 3 else 0.9
		img.set_pixel(id, 5, Color(int(tex[0]) / 255.0, emission / 8.0, rough, 1.0))
		if SURFACE_TEX.has(id):
			var real: Array = SURFACE_TEX[id]
			img.set_pixel(id, 6, Color((TERRAIN_LAYERS.find(real[0]) + 1) / 255.0, real[1], real[2] / 16.0, real[3]))
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/surface_terrain.gdshader")
	_material.set_shader_parameter("palette", ImageTexture.create_from_image(img))
	_material.set_shader_parameter("atlas_width", float(COUNT * 2))
	_material.set_shader_parameter("terrain_albedo", load("res://assets/materials/terrain/terrain_albedo.png"))
	_material.set_shader_parameter("terrain_normal", load("res://assets/materials/terrain/terrain_normal.png"))
	return _material
