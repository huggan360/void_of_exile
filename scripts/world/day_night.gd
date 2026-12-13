@tool
class_name DayNight
extends RefCounted
## The time of day on the Surface, the realms and the Tavern. Everyone shares
## one clock: online it is the server's (its wall time arrives on joining and
## the client keeps `clock_offset` to it), so all players in a world see the
## same dusk and the same stars; offline it is the computer's own. One day lasts CYCLE seconds: a long day, golden dusk and dawn,
## and a shorter starry night.
##   time()   0..1 through the day: 0 midnight, 0.25 dawn, 0.5 noon, 0.75 dusk
##   sun()    the sun's height, -1 (midnight) .. 1 (noon)
##   night()  0 by day .. 1 in full night;  golden()  how much dusk/dawn glow

const CYCLE := 1800.0  # 30 minutes
## The day is stretched: the sun is up about 65% of the time.
const DAY_BIAS := 0.3
## Debug / gallery: a fixed time of day (0..1), or -1 for the real clock.
## Also `-- --time=0.8` on the command line.
static var forced := -1.0
## Seconds to add to this computer's clock to get the server's (online).
static var clock_offset := 0.0
static var _arg_read := false


static func time() -> float:
	if not _arg_read:
		_arg_read = true
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--time="): forced = float(arg.trim_prefix("--time="))
	if forced >= 0.0: return fposmod(forced, 1.0)
	return fposmod((Time.get_unix_time_from_system() + clock_offset) / CYCLE, 1.0)


static func sun(t := -1.0) -> float:
	if t < 0.0: t = time()
	return clampf(-cos(t * TAU) + DAY_BIAS, -1.0, 1.0)


static func night(t := -1.0) -> float:
	return 1.0 - smoothstep(-0.28, 0.06, sun(t))


static func golden(t := -1.0) -> float:
	var s := sun(t)
	return exp(-pow((s - 0.02) / 0.22, 2.0))


## Morning (true) or evening: the sun rises in the east, sets in the west.
static func morning(t := -1.0) -> bool:
	if t < 0.0: t = time()
	return t < 0.5


## "Night", "Dusk", "Day" ... for the HUD.
static func label(t := -1.0) -> String:
	var n := night(t)
	if n > 0.85: return "Night"
	if golden(t) > 0.45: return "Dawn" if morning(t) else "Dusk"
	return "Day"
