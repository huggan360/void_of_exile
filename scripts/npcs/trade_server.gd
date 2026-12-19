class_name TradeServer
extends Node
## Makes a trader's trade (Exchanges, docs/NPCS.md) on the authoritative server: you must
## stand by that kind of trader (NpcPlaces.near), carry what the row asks and afford its
## Dots, and have room for what it gives. Dots move through EconomyServer (spend/award);
## the character saves as after any other inventory change.

var server: NetServer


## [npc, offer id, hour]: the hour the client saw (one either side of ours is fine).
func on_action(p: Dictionary, args: Array) -> void:
	if args.size() != 3 or p.dead or p.switching or not p.joined or p.get("saving", false): return
	var npc := str(args[0])
	var id := str(args[1])
	var hour := int(args[2])
	if not Exchanges.NPCS.has(npc) or absi(hour - Exchanges.hour_now()) > 1: return
	var realm: RealmInstance = server.realms.get(p.realm)
	if realm == null or not NpcPlaces.near(npc, p.pos, realm.world): return
	if server.fellowship.storage.locked(p): return
	var row := Exchanges.offer(npc, hour, id)
	var stats := GameServer.character(p.player_id)
	if row.is_empty() or stats == null: return
	var who := str(Exchanges.NPCS[npc].name)
	if not Exchanges.can_give(stats, row):
		server.social.system(p.player_id, "%s: \"That's not all of it.\"" % who)
		return
	if int(p.get("dots", 0)) < int(row.cost):
		server.social.system(p.player_id, "Not enough Dots: that costs %s." % Dots.format(int(row.cost)))
		return
	var rewards := Exchanges.rewards(row)
	var free := stats.backpack.count(null)
	if rewards.size() > free:
		server.social.system(p.player_id, "Your backpack is full.")
		return
	if int(row.cost) > 0 and not server.economy.spend(p, int(row.cost), "trade"): return
	for pair: Array in row.give: Exchanges.remove(stats, str(pair[0]), int(pair[1]))
	if not rewards.is_empty(): stats.give(rewards)
	if int(row.dots) > 0: server.economy.award(p, int(row.dots), "trade")
	p.dirty = true
	server._send_character(p.peer_id)
	var got := PackedStringArray()
	for item: Item in rewards: got.append("%s%s" % [item.item_name, " x%d" % item.count if item.count > 1 else ""])
	if int(row.dots) > 0: got.append("%s Dots" % Dots.format(int(row.dots)))
	server.social.system(p.player_id, "Traded with %s: [b]%s[/b]." % [who, ", ".join(got)])
