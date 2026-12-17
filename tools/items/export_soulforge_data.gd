extends Node

func _ready() -> void:
	var enemies := []
	for id in Enemies.all_ids():
		var d := Enemies.get_def(id)
		enemies.append({id=id,name=d.enemy_name,hp=d.hp,boss=d is BossDef,god=d.is_god,xp=d.xp,loot=not d.loot.is_empty(),color=d.burst_color.to_html(false) if d is BossDef else "",set=Items.BOSS_DIVINE_SET.get(id, "")})
	var biomes := []
	for i in Biomes.COUNT:
		var b := Biomes.get_biome(i)
		biomes.append({id=i,name=b.biome_name,packs=b.enemy_packs,features=b.features})
	var packs := Enemies.PACKS.duplicate()
	packs.merge(Enemies.pack_overrides,true)
	var out := {enemies=enemies,biomes=biomes,packs=packs,dungeons=Dungeons.DEFINITIONS,sets=DivineSetBonuses.definitions()}
	var f := FileAccess.open("/home/hugo/tmp/soulforge_data.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(out," "))
	get_tree().quit()
