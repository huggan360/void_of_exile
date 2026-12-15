class_name HoldPress
## Long presses, shared by the code that waits for one and the keycaps that
## show it filling (KeyCap). A hold counts from the frame its key went down
## while someone was watching it, so a key already held when a hold is
## offered never completes it by accident. Ask from _process, not physics.
const SECONDS := 0.65
static var _held := {}  # action -> {start = msec, frame = process frame, spent, cancelled}

## 0 to 1 while `action` is held; 0 when it is up.
static func progress(action: String) -> float:
	if action=="" or not InputMap.has_action(action): return 0.0
	if not Input.is_action_pressed(action):
		_held.erase(action)
		return 0.0
	var frame := Engine.get_process_frames()
	if Input.is_action_just_pressed(action) and int(_held.get(action, {}).get("frame", -1))!=frame:
		_held[action] = {start = Time.get_ticks_msec(), frame = frame, spent = false, cancelled = false}
	if not _held.has(action) or bool(_held[action].cancelled): return 0.0
	return clampf((Time.get_ticks_msec()-int(_held[action].start))/(SECONDS*1000.0), 0.0, 1.0)

## True once, the moment a hold of `action` completes.
static func fired(action: String) -> bool:
	if progress(action)<1.0 or bool(_held[action].spent): return false
	_held[action].spent = true
	return true

## The hold completed (or was cancelled) and the key is still down.
static func spent(action: String) -> bool:
	return _held.has(action) and bool(_held[action].spent)

## The current hold of `action` can no longer complete (what it was for went away).
static func cancel(action: String) -> void:
	if _held.has(action) and not bool(_held[action].spent):
		_held[action].spent = true
		_held[action].cancelled = true
