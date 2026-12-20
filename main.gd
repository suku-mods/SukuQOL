extends Node
## SukuQOL: small quality-of-life features for Touhou Sukusuku Racing.
##
## Each feature is its own node in features/, with its own settings on the
## Mods page. A feature script declares `var loader: Node` and
## `var mod_id: String`, and may have `setup()`, called before the first scene.

const ID := "suku_qol"
const FEATURES := [
	"features/quit_confirm.gd",
	"features/slider_unlocker.gd",
	"features/house_shortcut.gd",
	"features/photo_mode.gd",
	"features/hit_sound_volume.gd",
]

var mod_dir: String  # set by the loader: this mod's folder
var loader: Node     # set by the loader: the SukuLoader API


func _mod_init() -> void:
	for path in FEATURES:
		var script := load(mod_dir.path_join(path)) as GDScript
		if script == null:
			loader.log_error("%s: could not load %s" % [ID, path])
			continue
		var feature: Node = script.new()
		feature.name = path.get_file().get_basename()
		feature.loader = loader
		feature.mod_id = ID
		if feature.has_method("setup"):
			feature.setup()
		add_child(feature)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	loader.log_info("%s: ready (%d features)" % [ID, get_child_count()])
