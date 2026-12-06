extends RefCounted
## The watchers' auto damage, shared: the boss (or its shell) takes a slice,
## and so does everything fighting for it: its supports, its summons and pack,
## and the objectives on its bar. Bosses that hide behind summons (shielded
## while they live) move on as they would in a real fight. Normal damage
## handling applies: immunity, floors and phase caps stay real.

## boss_share: seconds of vulnerable boss health per half bar; helper_share the same for helpers.
static func strike(boss: Boss, by: Node3D, boss_share := 90.0, helper_share := 18.0) -> void:
	if not is_instance_valid(boss): return
	if boss.is_sealed():
		boss.take_hit(boss.global_position + Vector3.UP, Vector3.ZERO, maxi(1, ceili(boss.shell_max / 10.0)), by)
		return
	if boss.state == Enemy.State.ACTIVE:
		boss.take_hit(boss.global_position + Vector3.UP, Vector3.ZERO, maxi(1, ceili(boss.max_hp * 0.5 / boss_share) + boss.defense), by)
	for helper: Enemy in helpers(boss):
		helper.take_hit(helper.global_position + Vector3.UP, Vector3.ZERO, maxi(1, ceili(helper.max_hp * 0.5 / helper_share) + helper.defense), by)


## Every living enemy on the boss's side (not the boss).
static func helpers(boss: Boss) -> Array[Enemy]:
	var found: Array[Enemy] = []
	var add := func(e: Variant) -> void:
		if not is_instance_valid(e) or not e is Enemy: return
		var enemy := e as Enemy
		if enemy != boss and enemy.is_alive() and not enemy in found: found.append(enemy)
	for role in boss._support.keys():
		for e in boss.support(str(role)): add.call(e)
	for pip: Dictionary in boss._pips:
		if is_instance_valid(pip.get("enemy")): add.call(pip.get("enemy"))
	if is_instance_valid(boss.director):
		for e: Enemy in boss.director.enemies():
			if e.encounter_id == boss.encounter_id or (boss.pack != null and e.pack == boss.pack): add.call(e)
	return found
