class_name Cutscenes
## Every film in the game, by id. Films are plain dictionaries written in the
## files under scripts/cinematic/films/ (add a file to SOURCES, or a film to
## one of them); scripts/cinematic/README.md describes the format. The server
## only sends a film's id; each client looks it up here, so the films are
## shared data like Campaigns.
const SOURCES := [
	preload("res://scripts/cinematic/films/hidden_power_films.gd"),
	preload("res://scripts/cinematic/films/astral_films.gd"),
	preload("res://scripts/cinematic/films/realm_history.gd"),
	preload("res://scripts/cinematic/films/scene_films.gd"),
]
## About how long Cutscenes.arrival plays (votes wait this much longer).
const ARRIVAL_SECONDS := 10.0
const NUMBERS := ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve"]

static var _films := {}

static func all() -> Dictionary:
	if _films.is_empty():
		for source: GDScript in SOURCES:
			_films.merge(source.FILMS)
	return _films

static func has(id: String) -> bool:
	return all().has(id)

## A ready-to-play copy of a film: with its chapter card when it opens a tale.
## Takes an id or (from an older server) a film dictionary itself.
static func film(film_or_id: Variant) -> Dictionary:
	var out: Dictionary = (all().get(str(film_or_id), {}) if film_or_id is String else film_or_id).duplicate(true)
	if out.has("campaign") and not out.has("chapter"):
		out.chapter = chapter_card(str(out.campaign))
	return out

## "Chapter Three", then the tale's title over its pack's name.
static func chapter_card(campaign_id: String) -> Dictionary:
	var def := Campaigns.get_def(campaign_id)
	var pack: Dictionary = Campaigns.PACKS.get(str(def.get("pack", "")), {})
	var index: int = pack.get("campaigns", []).find(campaign_id)
	return {line = "Chapter %s" % (NUMBERS[index] if index>=0 and index<NUMBERS.size() else str(index+1)),
		title = str(def.get("title", "")), subtitle = str(pack.get("title", ""))}

## The opening film of a tale ("" when it has none).
static func intro_of(campaign_id: String) -> String:
	var intro: Variant = Campaigns.get_def(campaign_id).get("intro", "")
	return str(intro) if intro is String else ""

## Whether `film` can play in `world` now. Its `world`: "tavern", "surface",
## "space", "castle" or "any"; the client keeps it until the party is there.
static func plays_in(film: Dictionary, world: GameWorld) -> bool:
	if not is_instance_valid(world): return false
	match str(film.get("world", "any" if film.get("anywhere", false) else "tavern")):
		"tavern": return world.realm_id.begins_with("ctav_")  # the party's own Tavern
		"surface": return world is IslandWorld
		"space": return world is SpaceWorld
		"castle": return world is CastleWorld
	return true


## The party arriving together at `at` (CampaignServer._pull_party): everyone walks in
## from behind, low and close; they stop and look round, someone points; a nod. Then the
## server stands them at `at`. Sent whole, since it is made for one place.
static func arrival(at: Vector3, toward: Vector3) -> Dictionary:
	var dir := toward - at
	dir.y = 0.0
	if dir.length() < 0.5: dir = Vector3(0, 0, -1)
	var turn := rad_to_deg(atan2(-dir.x, -dir.z))
	return {title = "", world = "surface", cast = [{party = true, pos = at, turn = turn, at = Vector3(0, 0, 9)}],
		shots = [
			{frame = {kind = "low", on = "lead", dist = 4.5}, duration = 3.8,
				beats = [{at = 0.0, who = "party", do = "walk", to = Vector3.ZERO}]},
			{frame = {kind = "wide", on = "party", side = -1.0}, duration = 3.4, cut = true,
				beats = [{at = 0.1, who = "party", do = "gesture", name = "look_around", time = 2.6},
					{at = 0.9, who = "p2", do = "gesture", name = "point", time = 1.6}]},
			{frame = {kind = "close", on = "lead", side = -1.0}, duration = 2.0, cut = true,
				beats = [{at = 0.2, who = "lead", do = "gesture", name = "nod", time = 1.0}]},
		]}


## Through the gates of a fortress, just unlocked: the party walks from `outside` under
## the gate to `inside`, stops in the yard and looks up at the walls, someone points, the
## first of them clenches a fist. They stand inside afterwards (CampaignServer.film_party).
static func stronghold_entry(outside: Vector3, inside: Vector3, title: String) -> Dictionary:
	var dir := inside - outside
	dir.y = 0.0
	var turn := rad_to_deg(atan2(-dir.x, -dir.z))
	var d := dir.length()
	return {title = title, world = "surface", look = {vignette = 0.55, contrast = 1.08},
		cast = [{party = true, pos = outside, turn = turn, spacing = 1.8}],
		shots = [
			{frame = {kind = "low", on = "lead", dist = 5.0, side = 1.0}, duration = 4.6, sound = "fellowship.gate_open",
				beats = [{at = 0.3, who = "party", do = "walk", to = Vector3(0, 0, -d)}]},
			{frame = {kind = "track", on = "lead", side = -1.0}, duration = 3.4, cut = true},
			{frame = {kind = "orbit", on = "party", dist = 9.0, turn = 70.0, from_angle = 200.0}, duration = 5.2,
				beats = [{at = 0.2, who = "party", do = "gesture", name = "look_around", time = 3.4},
					{at = 1.2, who = "lead", do = "look", point = Vector3(0, 12, -d - 30)},
					{at = 2.6, who = "p2", do = "gesture", name = "point", time = 1.8}]},
			{frame = {kind = "close", on = "lead", side = 1.0}, duration = 2.4, cut = true,
				beats = [{at = 0.2, who = "lead", do = "gesture", name = "fist", time = 1.4}]},
		]}
