@tool
class_name BuildInfo
extends RefCounted
## Exported games carry their revision in the pack; source runs use the checkout.
const METADATA := "res://build_info.json"
static var _cached_id := ""

static func build_id() -> String:
	if not _cached_id.is_empty(): return _cached_id
	if FileAccess.file_exists(METADATA):
		var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(METADATA))
		if data is Dictionary: _cached_id=str(data.get("build_id",""))
	if _cached_id.is_empty(): _cached_id=source_build_id()+"-dev"
	return _cached_id

static func source_build_id() -> String:
	# A worktree has a .git file; the primary checkout has a .git directory.
	if not FileAccess.file_exists("res://.git") and not DirAccess.dir_exists_absolute("res://.git"): return "local"
	var output: Array=[]
	var project := ProjectSettings.globalize_path("res://")
	if OS.execute("git",["-C",project,"rev-parse","--short=12","HEAD"],output)!=0: return "local"
	var revision := str(output[0]).strip_edges()
	output.clear()
	if OS.execute("git",["-C",project,"status","--porcelain"],output)==0 and not str(output[0]).strip_edges().is_empty():
		revision+="-modified"
	return revision
