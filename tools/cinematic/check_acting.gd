extends Node
## Headless checks for acted films (scripts/cinematic/README.md "Acting"): every beat and
## line names someone in the cast, gestures and frames exist, the generated films are
## well formed, and a hero and an NPC actor survive every gesture.
## godot_voxel_editor --headless --path . res://tools/cinematic/check_acting.tscn
const FRAMES := ["wide", "close", "two", "over", "low", "track", "orbit", "push"]
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", what)

func _film(id: String, film: Dictionary) -> void:
	var ids := {"party": true, "lead": true, "p1": true, "p2": true, "p3": true, "p4": true}
	for spec: Dictionary in film.get("cast", []):
		if spec.has("id"): ids[str(spec.id)] = true
	if film.get("cast", []).is_empty(): return
	for shot: Dictionary in film.get("shots", []):
		if shot.has("frame"):
			check(str(shot.frame.get("kind", "wide")) in FRAMES, "%s frame kind" % id)
			check(ids.has(str(shot.frame.get("on", "lead"))), "%s frames %s" % [id, shot.frame.get("on")])
		for beat: Dictionary in shot.get("beats", []):
			check(ids.has(str(beat.get("who", ""))), "%s beat for %s" % [id, beat.get("who")])
			if beat.get("do", "") == "gesture": check(str(beat.name) in FilmActor.GESTURES, "%s gesture %s" % [id, beat.name])
			if beat.has("toward"): check(ids.has(str(beat.toward)), "%s toward %s" % [id, beat.toward])
		for line: Dictionary in shot.get("lines", []):
			check(ids.has(str(line.get("who", ""))), "%s line by %s" % [id, line.get("who")])
	print("film %s: %d shots" % [id, film.get("shots", []).size()])

func _ready() -> void:
	for id: String in Cutscenes.all(): _film(id, Cutscenes.all()[id])
	_film("arrival", Cutscenes.arrival(Vector3(10, 12, 10), Vector3(10, 12, 0)))
	_film("stronghold_entry", Cutscenes.stronghold_entry(Vector3(0, 10, 40), Vector3(0, 10, 18), "Test Keep"))
	check(Cutscenes.all().realm_history.get("fit_music", false), "the recap fits its music")
	# The story data.
	for step_id: String in ["thief", "warden", "cave"]: check(Campaigns.step_index("lily_thief", step_id) >= 0, "lily step %s" % step_id)
	check(Campaigns.step_index("lily_thief", "warden") == Campaigns.step_index("lily_thief", "thief") + 1, "warden right after the thief")
	check(Campaigns.NPCS.has("ilse") and Campaigns.NPCS.has("vael"), "new story NPCs")
	check(str(Campaigns.step_def("frozen_whisper", 0, true).get("kind", "")) == "raid", "frozen whisper raid side")
	check(Cutscenes.has("rootwell_warden"), "warden film")
	# Actors through every gesture.
	var hero := FilmActor.make_hero("p1", "wizard", "G3_wand", "G3_robe")
	var npc := FilmActor.make_creature("ilse", "npc_registrar")
	add_child(hero)
	add_child(npc)
	await get_tree().process_frame
	for a: FilmActor in [hero, npc]:
		a.do({do = "walk", to = Vector3(3, 0, -3)})
		a.do({do = "look", toward = npc if a == hero else hero})
		a.do({do = "talk", time = 0.5})
		for g: String in FilmActor.GESTURES:
			a.do({do = "gesture", name = g, time = 0.3})
			for i in 3: a._process(0.1)
	check(hero.global_position.distance_to(Vector3(3, 0, -3)) < 2.0, "hero walked toward the mark")
	print("acting checks: %s" % ("ok" if failures == 0 else "%d failed" % failures))
	get_tree().quit(1 if failures else 0)
