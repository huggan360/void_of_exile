extends Node3D
var checks := 0
var failures := 0
func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(why)
func _ready() -> void: _run.call_deferred()
func _run() -> void:
	GameAudio._disabled = true
	var center := Vector3.ZERO
	check(SpellSanctuary.entry_fraction(Vector3(8,1,0), Vector3(0,1,0), Vector3(8,1,0), center) > 0.0, "Outside shot enters dome")
	check(SpellSanctuary.entry_fraction(Vector3(8,1,0), Vector3(-8,1,0), Vector3(8,1,0), center) > 0.0, "Fast projectile cannot tunnel across whole dome")
	check(SpellSanctuary.entry_fraction(Vector3(0,1,0), Vector3(8,1,0), Vector3(0,1,0), center) < 0.0, "Attack born inside can leave")
	check(SpellSanctuary.entry_fraction(Vector3(8,1,0), Vector3(0,1,0), Vector3(0,1,0), center) < 0.0, "Attack born inside is still free on returning")
	check(SpellSanctuary.entry_fraction(Vector3(8,8,0),Vector3(-8,8,0),Vector3(8,8,0),center) < 0.0,"Shot above sphere is unaffected")
	var spell := Items.make("L_spell_sanctuary")
	check(spell.ring.cost == 300 and is_equal_approx(SpellSanctuary.DURATION,5.6),"Sanctuary costs 300 MP and lasts 5.6 seconds")
	var a := GameServer.join(false)
	var b := GameServer.join(false)
	var realm := "endgame_supplies_fixture"
	for id in [a,b]: GameServer.enter_realm(id,realm); GameServer.report_position(id,realm,Vector3.ZERO)
	GameServer.enemy_killed(realm,Enemies.get_def("hollow_king"),Vector3.ZERO,{a:999999})
	for id in [a,b]:
		var blue: Array = GameServer.bags_in(realm,id).filter(func(bag: Dictionary) -> bool: return bag.type=="blue" and bag.viewer==id)
		check(blue.size()==1,"One extra private blue chest per nearby player")
		if blue.is_empty():continue
		var potions: Array = blue[0].items.filter(func(item: Variant) -> bool: return item!=null and item.id=="elixir_hp")
		check(potions.size()==8,"Resupply chest contains eight HP elixirs")
		check(not GameServer.bags_in(realm,b if id==a else a).any(func(bag: Dictionary) -> bool: return bag.id==blue[0].id),"Other players cannot see a private resupply chest")
	var king := Enemies.get_def("hollow_king")
	check(king.portal_drop.get("dungeon","")=="reliquary" and king.portal_drop.get("always",false),"Morgrave always opens Reliquary")
	check(Enemies.get_def("ysolde").follow_up.get("dungeon","")=="hollow_heart","Ysolde opens Hollow Heart")
	var seen := {}
	for seed in 24:
		var layout := DungeonLayout.new(Dungeons.definition("hollow_heart"),seed)
		seen[layout.wing]=true
		check(layout.miniboss>=0 and not layout.gate_cells.is_empty(),"Courtier and closed Heart gate exist")
		check(_connected(layout,false)==false,"Heart cannot be reached before courtier gate opens")
		check(_connected(layout,true),"Heart is reachable after courtier gate opens")
	check(seen.size()==4,"All four courtier wings appear across runs")
	for point: Vector3 in CastleWoods.SPAWNS:
		check(absf(point.x)>100 and absf(point.z)>100 and CastleWoods.in_woods(point.x,point.z),"Four distinct corner spawns stand on playable ground")
	var data := PlayerStats.new()
	var server := NetServer.new()
	server.call("_prepare_endgame_review",data)
	var spells: Array = Items.all().filter(func(item: Item) -> bool: return item.slot=="spell")
	check(data.level==50 and data.backpack.size()>=spells.size(),"p3 review is level fifty with enough backpack space")
	for item: Item in spells: check(not data.find_item(item.id).is_empty(),"Review backpack contains "+item.id)
	var replica := PlayerStats.new()
	replica.load_data(data.to_data())
	check(replica.backpack.size()==data.backpack.size(),"Extra testing rows survive network inventory updates")
	server.free()
	print("ENDGAME REVISION: %d checks, %d failures" % [checks,failures])
	get_tree().quit(1 if failures else 0)
func _connected(layout: DungeonLayout, opened: bool) -> bool:
	var start: Vector2i = layout.rooms[0].center
	var todo: Array[Vector2i] = [start]
	var seen := {start:true}
	var i := 0
	while i<todo.size():
		var at := todo[i]
		i+=1
		if at==Vector2i.ZERO:return true
		for dir: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var next := at+dir
			if seen.has(next) or not layout.floor_cells.has(next) or (not opened and layout.gate_cells.has(next)):continue
			seen[next]=true
			todo.append(next)
	return false
