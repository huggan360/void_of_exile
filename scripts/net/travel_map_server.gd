class_name TravelMapServer
extends Node
## The travel map on the server (the client side is TravelMapScreen): the
## realm gate and the valley's waygate take a player out of their world onto
## the map (realm "map": no world, nobody sees them). From there they travel
## alone, or ask the party members who are on the map with them to go
## together: when every one of them says yes they all travel to the same place
## (the same Surface). One no, or no answer in VOTE_TIME, ends the vote.
##
## Client -> server: action "map" [op, ...]: ["together", destination],
## ["answer", yes], ["cancel"]. Server -> client: social event
## ["map_vote", state] with state {} (none) or {dest, by, until (seconds
## left), members: [{player_id, name, answer: "", "yes" or "no"}]}.

const PLACE := "map"
const VOTE_TIME := 30.0
const DESTINATIONS := ["realm_1", "hall", "fellowship_valley"]

var server: NetServer
var _votes := {}  # party id -> {dest, by: player id, answers: {player id: "" or "yes"}, until}


static func is_map(realm_id: String) -> bool:
	return realm_id == PLACE


func _process(_delta: float) -> void:
	for party_id: int in _votes.keys():
		if Net.now() > float(_votes[party_id].until):
			_end(party_id, "Not everyone answered in time.")


## Party members on the map (by player id), including `p`.
func fellows_here(party: Dictionary) -> Array[int]:
	var here: Array[int] = []
	for pid: int in party.get("members", []):
		if is_map(str(server.social.record(pid).get("realm", ""))): here.append(pid)
	return here


func on_action(p: Dictionary, args: Array) -> void:
	if args.is_empty(): return
	match str(args[0]):
		"together": if args.size() == 2: _propose(p, str(args[1]))
		"answer": if args.size() == 2: _answer(p, bool(args[1]))
		"cancel":
			var party := server.social.party_for(p.player_id)
			var vote: Dictionary = _votes.get(party.get("id", -1), {})
			if not vote.is_empty() and int(vote.by) == int(p.player_id): _end(party.id, "%s changed their mind." % p.name)


## Leaving the map (travelling on, dying, leaving the game) ends a vote that
## still counts on them.
func left(p: Dictionary) -> void:
	var party := server.social.party_for(p.player_id)
	var vote: Dictionary = _votes.get(party.get("id", -1), {})
	if not vote.is_empty() and vote.answers.has(p.player_id): _end(party.id, "%s left the map." % p.name)


func _propose(p: Dictionary, dest: String) -> void:
	if not is_map(str(p.realm)) or not dest in DESTINATIONS: return
	var party := server.social.party_for(p.player_id)
	if party.is_empty():
		server.social.system(p.player_id, "You are not in a party.")
		return
	var here := fellows_here(party)
	if here.size() < 2:
		server.social.system(p.player_id, "Nobody from your party is on the map with you.")
		return
	if _votes.has(party.id):
		server.social.system(p.player_id, "Your party is already deciding where to go.")
		return
	var answers := {}
	for pid: int in here: answers[pid] = ""
	answers[p.player_id] = "yes"
	_votes[party.id] = {dest = dest, by = p.player_id, answers = answers, until = Net.now() + VOTE_TIME}
	_send(party.id)


func _answer(p: Dictionary, yes: bool) -> void:
	var party := server.social.party_for(p.player_id)
	var vote: Dictionary = _votes.get(party.get("id", -1), {})
	if vote.is_empty() or not vote.answers.has(p.player_id): return
	if not yes:
		_end(party.id, "%s would rather not." % p.name)
		return
	vote.answers[p.player_id] = "yes"
	for answer: String in vote.answers.values():
		if answer != "yes":
			_send(party.id)
			return
	_go(party, vote)


## Everyone said yes: one place for all of them, then each game travels there.
func _go(party: Dictionary, vote: Dictionary) -> void:
	_votes.erase(party.id)
	var dest := str(vote.dest)
	var by := server.social.record(int(vote.by))
	# The public Surface: pick the instance once so they land in the same one
	# (a party in a tale is sent into its own realm by on_enter as usual).
	if dest == "realm_1" and not by.is_empty() and server.campaigns.private_destination(by, dest) == dest:
		var realm: RealmInstance = server._pick_realm(dest)
		if realm: dest = realm.realm_id
	for pid: int in vote.answers:
		server.social.send(pid, ["map_vote", {}])
		server.social.send(pid, ["goto", dest, Vector3.INF])


func _end(party_id: int, why: String) -> void:
	var vote: Dictionary = _votes.get(party_id, {})
	_votes.erase(party_id)
	for pid: int in vote.get("answers", {}):
		server.social.send(pid, ["map_vote", {}])
		server.social.system(pid, why)


func _send(party_id: int) -> void:
	var vote: Dictionary = _votes[party_id]
	var members := []
	for pid: int in vote.answers:
		members.append({player_id = pid, name = str(server.social.record(pid).get("name", "?")), answer = str(vote.answers[pid])})
	var state := {dest = vote.dest, by = str(server.social.record(int(vote.by)).get("name", "")),
		until = maxf(0.0, float(vote.until) - Net.now()), members = members}
	for pid: int in vote.answers: server.social.send(pid, ["map_vote", state])
