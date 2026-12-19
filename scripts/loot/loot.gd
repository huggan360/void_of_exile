class_name Loot
## Rolls what an enemy drops when it dies (Realm of the Mad God style).
## Runs on the server (GameServer.enemy_killed).
##
## Each enemy has a loot table (EnemyDef.loot): entries of
##   {item = "elixir_hp", chance = 0.4}           a specific item
##   {pool = {tier = 2, slots = ["weapon", "armor"]}, chance = 0.1}
##                                                 any graded item that fits
## with chance 1.0 meaning a guaranteed drop.
##
## Bosses and gods roll all rewards privately for each eligible contributor.
## Ordinary public rolls remain shared unless merged into their top contributor's
## private chest. One ordinary chest per recipient uses its best item's tier;
## HP/MP elixirs are discarded above gray. Story chests always stay separate.
##
## Private rolls follow damage: the top contributor (or a lone player) rolls
## each item's full chance, someone just over the threshold only
## EnemyDef.loot_share_floor of it (0.9: a 5% item rolls 4.5%), and everyone
## between them slides along with what they dealt. A drop never holds two items
## of the same kind (two bows): only the rarest stays, Divine or Legendary before any grade.

## Every boss's two stat elixirs: each player over its damage threshold always
## gets one of them, 50/50. These replace any elixir_of_ entry in a boss's
## table (and dungeon boss potions). Regeneration comes from the bosses whose
## sets heal: Pyre Ent and Thornmaw Bloom (shield healing), the Scarab Regent
## (Holy Divine) and Mother Mycora (Mycelium); Oblivara rolls any stat.
const BOSS_POTIONS := {
	vharok = ["attack", "defense"], goblin_king = ["attack", "speed"], magma_warden = ["attack", "dexterity"],
	stormeye_tyrant = ["attack", "magic"], hollow_king = ["attack", "hp"], pyre_ent = ["attack", "regeneration"],
	amber_colossus = ["defense", "speed"], veil_herald = ["defense", "dexterity"], gilded_vizier = ["defense", "magic"],
	scarab_regent = ["defense", "regeneration"], abyssal_siren = ["defense", "mp"],
	mad_farmer = ["speed", "dexterity"], selenarch = ["speed", "magic"], thornmaw_bloom = ["speed", "regeneration"],
	hollow_crown = ["speed", "mp"],
	rimeheart_prism = ["dexterity", "magic"], void_empress = ["dexterity", "hp"], drowned_cantor = ["dexterity", "mp"],
	queen_briarrose = ["magic", "hp"], blue_dragon = ["magic", "mp"],
	brood_matriarch = ["hp", "mp"],
	# The Surface dungeons (Oblivara rolls one to three of any stat instead: EnemyDef.dungeon_potions).
	mother_mycora = ["hp", "regeneration"], captain_saltmourn = ["attack", "dexterity"], ixalith = ["magic", "speed"],
	lantern_shepherd = ["speed", "dexterity"], jarl_hrimvald = ["defense", "attack"], solenne = ["magic", "mp"],
	choirless_seraph = ["attack", "mp"],
}

## The harder bosses roll extra high grades on top of their own table (each
## roll on its own, so a lucky chest holds two G6 and a G7): grade 7 bosses
## G6 30% and G7 15%, grade 8 bosses G6 40%, G7 30% and G8 15%. Every other
## boss tops out at G6.
const BOSS_GRADES := {
	stormeye_tyrant = 8, brood_matriarch = 8, selenarch = 8, hollow_king = 7,
	amber_colossus = 7, veil_herald = 7, vharok = 7, pyre_ent = 7, hollow_crown = 7, rimeheart_prism = 7,
	drowned_cantor = 7, scarab_regent = 7, blue_dragon = 7, void_empress = 7,
	# The Surface dungeons, by rating.
	mother_mycora = 4, captain_saltmourn = 5, ixalith = 6, lantern_shepherd = 6, jarl_hrimvald = 7, solenne = 8,
	choirless_seraph = 9, oblivara = 10,
	# The endgame: the Reliquary, the Hollow Heart's courtiers and Veyl.
	ysolde = 9, orsolt = 10, aurik = 10, ilvane = 10, brannoc = 10, veyl = 10,
	# The outer dungeons' bosses.
	vesperine = 8, malverne = 9, ostrael = 9, ankhara = 9, nhul = 10,
	# The biome lords.
	azuryth = 7, hrimgard = 7, morthax = 7, sekhara = 7, noctra = 7, howlmother = 7, wickerfell = 7, kaldrith = 7, asharu = 7, aldamar = 7,
}
const GRADE_ROLLS := {
	7: [{pool = {tier = 6}, chance = 0.30}, {pool = {tier = 7}, chance = 0.15}],
	8: [{pool = {tier = 6}, chance = 0.40}, {pool = {tier = 7}, chance = 0.30}, {pool = {tier = 8}, chance = 0.15}],
	# The Surface dungeons' own: 3.5 and 4.5 rated bosses top out at G5/G6, the 9/10 and 10/10 at G8 twice.
	4: [{pool = {tier = 4}, chance = 0.60}, {pool = {tier = 5}, chance = 0.15}],
	5: [{pool = {tier = 5}, chance = 0.40}, {pool = {tier = 6}, chance = 0.08}],
	6: [{pool = {tier = 5}, chance = 0.40}, {pool = {tier = 6}, chance = 0.25}],
	9: [{pool = {tier = 6}, chance = 0.50}, {pool = {tier = 7}, chance = 0.40}, {pool = {tier = 8}, chance = 0.25}],
	10: [{pool = {tier = 7}, chance = 0.60}, {pool = {tier = 8}, chance = 0.45}, {pool = {tier = 8}, chance = 0.25}],
}


## [{items: Array[Item], viewer: player id or GameServer.PUBLIC}] - one entry
## per bag. damage_by: player id -> damage dealt.
## max_hp: the health this kill really had (bosses scale theirs with the
## players present); 0 = the def's base health. Eligibility is a share of it.
## A boss's chance to leave a Hoard Key for each eligible player.
const HOARD_KEY_CHANCE := 0.1


static func roll(def: EnemyDef, damage_by: Dictionary, rng: RandomNumberGenerator, biome_stat: Variant = "magic",
		max_hp := 0, modifiers: Dictionary = {}) -> Array[Dictionary]:
	var bags: Array[Dictionary] = []
	if damage_by.is_empty(): return bags
	var seed_value := rng.randi()
	var health := max_hp if max_hp > 0 else def.hp
	var eligible := damage_by.keys().filter(func(p: int) -> bool: return damage_by[p] >= health * def.loot_threshold)
	var top := 0
	for p in damage_by:
		if top == 0 or damage_by[p] > damage_by[top]: top = p
	var share := {}
	for p in eligible:
		share[p] = share_factor(def.loot_share_floor, float(damage_by[p]), health * def.loot_threshold, float(damage_by[top]))
	var public: Array[Item] = []
	var public_promotions := {}
	var personal := {}
	var baseline_personal := false
	var pair: Array = BOSS_POTIONS.get(def.id, []) if def is BossDef else []
	var entries := _with_special(def)
	for index in entries.size():
		var entry: Dictionary = entries[index]
		if not pair.is_empty() and str(entry.get("item", "")).begins_with("elixir_of_"): continue
		var sample := _make(entry, _roll_rng(seed_value, "sample:%d" % index), biome_stat)
		if sample == null or not _allowed(def, sample): continue
		var base := Items.signature_chance(sample) if sample.is_legendary() or sample.is_artifact() else Items.divine_chance(sample, def.id) if sample.is_divine() else float(entry.chance)
		var guaranteed := base >= 1.0 or sample.is_story() or sample.is_key() or sample.is_artifact()
		if not sample.soulbound() and not def.is_god and not def is BossDef:
			# Preserve the original public roll. Only the top contributor's additional
			# chance can create a private reward; their fortune cannot change shared loot.
			var u := _roll_rng(seed_value, "public:%d" % index).randf()
			if u < base:
				public.append(sample)
				if not guaranteed: public_promotions[sample.get_instance_id()] = index
			elif top in eligible and not guaranteed:
				var bonus: Dictionary = modifiers.get(top, {})
				if u < minf(1.0, base * (1.0 + _chance_bonus(sample, bonus))):
					if not personal.has(top): personal[top] = []
					personal[top].append(upgrade(sample, float(bonus.get("tier", 0.0)), _roll_rng(seed_value, "grade:%d:%d" % [index, top]), float(bonus.get("grade_two", 0.0))))
			continue
		for p in eligible:
			var bonus: Dictionary = modifiers.get(p, {})
			var chance := base * float(share[p])
			if not guaranteed: chance = minf(1.0, chance * (1.0 + _chance_bonus(sample, bonus)))
			# Fixed independent streams mean changing an egg, grade or consumable
			# bonus cannot consume equipment's randomness or displace its rolls.
			var rolled := _roll_rng(seed_value, "chance:%d:%d" % [index, p]).randf()
			if rolled < base * float(share[p]): baseline_personal = true
			if rolled < chance:
				if not personal.has(p): personal[p] = []
				var item := _make(entry, _roll_rng(seed_value, "item:%d:%d" % [index, p]), biome_stat)
				if not guaranteed:
					item = upgrade(item, float(bonus.get("tier", 0.0)), _roll_rng(seed_value, "grade:%d:%d" % [index, p]), float(bonus.get("grade_two", 0.0)))
				personal[p].append(item)
	for p in eligible:
		if pair.is_empty(): break
		if not personal.has(p): personal[p] = []
		baseline_personal = true
		var potion_rng := _roll_rng(seed_value, "potion:%d" % p)
		personal[p].append(Items.stat_elixir(str(pair[potion_rng.randi_range(0, 1)])))
	if def.dungeon_reward and pair.is_empty():
		for p in eligible:
			var potion_rng := _roll_rng(seed_value, "dungeon_potion:%d" % p)
			if potion_rng.randf() >= .95: continue
			baseline_personal = true
			if not personal.has(p): personal[p] = []
			var count := 1
			var potion_bonus: Dictionary = modifiers.get(p, {})
			var luck := clampf(.15 * (1.0 + float(potion_bonus.get("consumable", potion_bonus.get("chance", 0.0)))), 0.0, .75)
			for extra in def.dungeon_potion_max - 1:
				if potion_rng.randf() < luck: count += 1
			for potion in count:
				personal[p].append(Items.stat_elixir(str(def.dungeon_potions[potion_rng.randi_range(0, def.dungeon_potions.size() - 1)])))
	# The egg remains a separate roll for the top contributor. It never uses an equipment slot.
	var egg_roll := _roll_rng(seed_value, "egg").randf()
	var egg_base := .02 if def is BossDef else .0015
	if top != 0 and egg_roll < egg_base: baseline_personal = true
	if top != 0 and egg_roll < egg_base * (1.0 + clampf(float(modifiers.get(top, {}).get("egg", 0.0)), 0.0, .50)):
		if not personal.has(top): personal[top] = []
		personal[top].append(Items.make("pet_egg"))
	# Bosses sometimes leave a Hoard Key for each who fought well (docs/RAIDS.md).
	if def is BossDef:
		for p in eligible:
			if _roll_rng(seed_value, "hoard_key:%d" % p).randf() < HOARD_KEY_CHANCE:
				if not personal.has(p): personal[p] = []
				personal[p].append(Items.hoard_key())
	var story := public.filter(func(item: Item) -> bool: return item.is_story())
	public = public.filter(func(item: Item) -> bool: return not item.is_story())
	_pack(bags, story, GameServer.PUBLIC)
	if baseline_personal and not public.is_empty():
		if not personal.has(top): personal[top] = []
		var bonus: Dictionary = modifiers.get(top, {})
		for item: Item in public:
			if public_promotions.has(item.get_instance_id()):
				var stream := "public_grade:%d:%d" % [int(public_promotions[item.get_instance_id()]), top]
				personal[top].append(upgrade(item, float(bonus.get("tier", 0.0)), _roll_rng(seed_value, stream), float(bonus.get("grade_two", 0.0))))
			else: personal[top].append(item)
		public.clear()
	_pack(bags, rarest_per_kind(public), GameServer.PUBLIC)
	for p in personal: _pack(bags, rarest_per_kind(personal[p]), p)
	_fellowship_drops(bags, def, _roll_rng(seed_value, "fellowship"))
	return bags


## Shared gathering rewards use their own stream and gray bag, even beside personal gear.
static func _fellowship_drops(bags: Array[Dictionary], def: EnemyDef, rng: RandomNumberGenerator) -> void:
	if not def is BossDef and (def.xp <= 0 or def.loot.is_empty()): return
	var items: Array[Item] = []
	var material := Materials.roll(def, rng)
	if material: items.append(material)
	if def is BossDef:
		items.append(Items.make("EB_" + def.id))
	elif rng.randf() < 1.0 / 3.0:
		var essence := Items.make("E_" + Essences.family(def.id))
		essence.count = rng.randi_range(1, 3)
		items.append(essence)
	if items.is_empty(): return
	for bag: Dictionary in bags:
		if bag.viewer == GameServer.PUBLIC and bag.type == "gray":
			bag.items.append_array(items)
			return
	bags.append({items=items,viewer=GameServer.PUBLIC,type="gray"})


static func _roll_rng(seed_value: int, stream: String) -> RandomNumberGenerator:
	var random := RandomNumberGenerator.new()
	random.seed = (str(seed_value) + ":" + stream).hash()
	return random

static func _chance_bonus(item: Item, bonus: Dictionary) -> float:
	if item.is_artifact() or item.is_story() or item.is_key(): return 0.0
	var kind := "legendary" if item.is_legendary() else "divine" if item.is_divine() else "consumable" if item.is_consumable() else "equipment"
	var cap := .25 if kind in ["legendary", "divine"] else .50 if kind == "consumable" else 1.0
	return clampf(float(bonus.get(kind, bonus.get("chance", 0.0))), 0.0, cap)


## The share of an item's chance a contributor rolls with: `floor` just over
## the loot threshold, 1.0 for the top damage dealer, linear in between.
static func share_factor(floor_share: float, dealt: float, threshold: float, top_dealt: float) -> float:
	if top_dealt <= threshold: return 1.0
	return lerpf(clampf(floor_share, 0.0, 1.0), 1.0, clampf((dealt - threshold) / (top_dealt - threshold), 0.0, 1.0))


## Preserve every distinct special item. For regular gear, only the best
## grade per kind survives, and special gear displaces that graded kind.
static func rarest_per_kind(items: Array) -> Array:
	# Every distinct special reward survives. A Legendary bow must never erase
	# a Divine bow (or an Artifact) rolled alongside it in the same black chest.
	var specials := {}
	var special_kinds := {}
	var unique: Array = []
	for item: Item in items:
		if item == null or not item.is_special(): continue
		# A showpiece may be weak in combat; keep useful graded gear beside it.
		if not item.is_artifact(): special_kinds[item.slot + ":" + item.kind] = true
		if specials.has(item.id): continue
		specials[item.id] = true
		unique.append(item)
	var best := {}  # kind -> index of the kept item
	var kept: Array = unique
	for item: Item in items:
		if item != null and (item.is_special() or special_kinds.has(item.slot + ":" + item.kind)): continue
		if item == null or not item.slot in PlayerStats.GEAR_SLOTS:
			kept.append(item)
			continue
		var kind := item.slot + ":" + (item.kind if item.kind != "" else item.id.trim_prefix("G%d_" % item.tier))
		if not best.has(kind):
			best[kind] = kept.size()
			kept.append(item)
		elif _rarity(item) > _rarity(kept[best[kind]]):
			kept[best[kind]] = item
	return kept


static func _rarity(item: Item) -> int:
	return 200 if item.is_legendary() or item.is_artifact() else 100 if item.is_divine() else item.tier


## The loot table plus a harder boss's grade rolls (BOSS_GRADES) and every
## piece of the enemy's Divine set, listed cross-set relics and Legendary gear that the
## table doesn't name. Divine chances come from
## Items.divine_chance, not from the table.
static func _with_special(def: EnemyDef) -> Array:
	var table: Array = []
	var named := {}
	for original: Dictionary in def.loot:
		var entry := original
		if entry.has("item"):
			var id := str(entry.item)
			# Old server overrides must not turn four retired relics into four
			# extra rolls for the surviving one. Save migration is separate.
			if Items.RETIRED_ITEM_IDS.has(id) and id != "D_wand_thewandofash": continue
			id = Items.canonical_id(id)
			if id.begins_with("D_") or id.begins_with("L_") or id.begins_with("A_"):
				if named.has(id): continue
				entry = entry.duplicate()
				entry.item = id
			named[id] = true
		table.append(entry)
	if def is BossDef: table.append_array(GRADE_ROLLS.get(BOSS_GRADES.get(def.id, 0), []))
	for id in Items.loot_ids_for(def.id) + Items.BOSS_DIVINE_EXTRAS.get(def.id, []):
		if not named.has(id): table.append({item = id, chance = 0.0})
	return table


static func _make(entry: Dictionary, rng: RandomNumberGenerator, biome_stat: Variant = "magic") -> Item:
	if entry.get("biome_stat", false):
		var stat: String = biome_stat[rng.randi_range(0, biome_stat.size() - 1)] if biome_stat is Array and not biome_stat.is_empty() else str(biome_stat)
		return Items.stat_elixir(stat)
	if entry.has("item"):
		return Items.make(entry.item)
	return Items.from_pool(entry.pool, rng)


## Realm safety rules apply even if a future loot table accidentally exceeds its cap.
static func _allowed(def: EnemyDef, item: Item) -> bool:
	if item.is_artifact():
		return def is BossDef and item.id in Items.artifact_ids_for(def.id)
	if item.is_legendary():
		return def is BossDef and item.id in Items.legendary_ids_for(def.id)
	if item.is_divine():
		# Assigned full set plus explicitly listed cross-set boss relics.
		return item.id in Items.divine_ids_for(def.id) or item.id in Items.BOSS_DIVINE_EXTRAS.get(def.id, [])
	if item.is_consumable():
		return true
	# Grades below 7 (the gentler Surface dungeons) only name their own roll table; bosses cap at G6 or more.
	var cap: int = maxi(BOSS_GRADES.get(def.id, 6), 6) if def is BossDef else 5 if def.is_god else 4
	return item.tier <= cap


## One ordinary chest plus an optional story chest, without truncating loot.
static func _pack(bags: Array[Dictionary], items: Array, viewer: int) -> void:
	var story: Array = items.filter(func(item: Item) -> bool: return item != null and item.is_story())
	var ordinary: Array = items.filter(func(item: Item) -> bool: return item != null and not item.is_story())
	if not story.is_empty(): bags.append({items = story, viewer = viewer, type = "story"})
	if ordinary.is_empty(): return
	var tier := LootBag.type_for(ordinary)
	if tier != "gray":
		ordinary = ordinary.filter(func(item: Item) -> bool: return not item.is_elixir())
	if not ordinary.is_empty(): bags.append({items = ordinary, viewer = viewer, type = tier})


## Upgrade already-dropped graded gear one step. Never Divine, Legendary or consumables.
static func upgrade(item: Item, chance: float, rng: RandomNumberGenerator, two_chance := 0.0) -> Item:
	if item == null or item.is_consumable() or item.is_special() or item.tier>=8 or (chance<=0.0 and two_chance<=0.0):
		return item
	var u := rng.randf()
	var two := clampf(two_chance, 0.0, .10)
	var steps := 2 if u < two else 1 if u < two + clampf(chance, 0.0, 1.0-two) else 0
	if steps == 0: return item
	var prefix := "G%d_" % item.tier
	if not item.id.begins_with(prefix): return item
	var next_id := "G%d_" % mini(8, item.tier+steps)+item.id.substr(prefix.length())
	if not Items.exists(next_id): return item
	var higher := Items.make(next_id)
	higher.count = item.count
	higher.infusion = item.infusion
	return higher
