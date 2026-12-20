extends RefCounted
## Acted scenes (scripts/cinematic/README.md, "Acting"): the party cast as themselves,
## people who walk, turn, gesture and talk, and cameras framed on them. Party films
## (CampaignServer.film_party) end with everyone standing where the next part begins.
const FILMS := {
	# The Lily Thief: after Warden Ilse's welcome she shows the party round the deep and
	# hands out the keys; it ends at the southern mouth, where the burrow opens (spawn).
	rootwell_warden = {
		title = "The Deep", world = "surface", look = {warmth = 0.2, vignette = 0.55},
		cast = [
			{id = "ilse", model = "npc_registrar", name = "Warden Ilse", pos = Vector3(0, 46, 6.5), keep_height = true, stands_in = true},
			{party = true, pos = Vector3(0, 46, 6.5), turn = 180.0, at = Vector3(0, 0, 7.5), keep_height = true},
		],
		shots = [
			{frame = {kind = "track", on = "lead", side = 1.0}, duration = 3.6,
				beats = [{at = 0.0, who = "party", do = "walk", to = Vector3(0, 0, 3.0)},
					{at = 0.6, who = "ilse", do = "gesture", name = "wave", time = 1.6}]},
			{frame = {kind = "two", on = "ilse", with = "lead", side = 1.0}, duration = 4.4, cut = true,
				beats = [{at = 0.2, who = "party", do = "look", toward = "ilse"}, {at = 0.4, who = "ilse", do = "look", toward = "lead"}],
				lines = [{at = 0.3, who = "ilse", text = "Down here we keep our own trades. Listen, because I only say it once."}]},
			{frame = {kind = "over", on = "lead", with = "ilse", side = -1.0}, duration = 4.6, cut = true,
				beats = [{at = 0.2, who = "ilse", do = "gesture", name = "sweep", time = 2.6}],
				lines = [{at = 0.3, who = "ilse", text = "[npc]Odila[/npc] sells keys to the old places' hoards. The [npc]Distiller[/npc] turns little essences into great ones."}]},
			{frame = {kind = "close", on = "lead", side = 1.0}, duration = 2.8, cut = true,
				beats = [{at = 0.2, who = "lead", do = "gesture", name = "think", time = 2.0}],
				lines = [{at = 0.2, who = "lead", text = "A key for every hoard in the realm?"}]},
			{frame = {kind = "close", on = "ilse", side = -1.0}, duration = 3.2, cut = true,
				beats = [{at = 0.2, who = "ilse", do = "gesture", name = "shrug", time = 1.6}],
				lines = [{at = 0.2, who = "ilse", text = "Every hoard. Not every door. Here, one each."}]},
			{frame = {kind = "two", on = "ilse", with = "lead", side = -1.0}, duration = 3.6, cut = true,
				beats = [{at = 0.1, who = "ilse", do = "gesture", name = "give", time = 1.8},
					{at = 0.5, who = "party", do = "gesture", name = "give", time = 1.4},
					{at = 2.0, who = "party", do = "gesture", name = "cheer", time = 1.4}]},
			{frame = {kind = "low", on = "ilse", side = 1.0, dist = 3.6}, duration = 3.4, cut = true,
				beats = [{at = 0.2, who = "ilse", do = "gesture", name = "point", time = 2.4}],
				lines = [{at = 0.2, who = "ilse", text = "The burrow is down the southern mouth. Bring the goblins my regards."}]},
		],
	},
}
