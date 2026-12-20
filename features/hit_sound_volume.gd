extends Node
## SukuQOL feature: the volume of the hit sound, the one you hear when your
## item hits somebody (setting "hit_sound_volume", in % of the game's).
##
## The game plays it (res://audio/curated/hit-confirm.wav) on one of
## GameAudio's "feedback" players at a volume fixed in its code. Every frame,
## after the game's own code has run, a feedback player that has just started
## the hit sound gets its volume changed by the setting; a player the game
## restarted (it sets the volume again) is changed again.

const HIT_SOUND := "res://audio/curated/hit-confirm.wav"
const SET_META := "suku_qol_hit_volume"  # the volume_db this feature set
const SILENT_DB := -80.0

var loader: Node
var mod_id: String

var _offset_db := 0.0
var _silent := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Last in every frame: after the game has started its sounds.
	process_priority = 1000
	process_physics_priority = 1000
	_read_setting()
	loader.setting_changed.connect(func(id: String, key: String, _value: Variant) -> void:
		if id == mod_id and key == "hit_sound_volume":
			_read_setting())


func _read_setting() -> void:
	var percent := float(loader.get_setting(mod_id, "hit_sound_volume", 100.0))
	_silent = percent <= 0.0
	_offset_db = 0.0 if _silent else linear_to_db(percent / 100.0)
	# Nothing to do at 100 %: the game's own volume.
	set_process(_silent or not is_zero_approx(_offset_db))
	set_physics_process(is_processing())


func _process(_delta: float) -> void:
	_adjust()


func _physics_process(_delta: float) -> void:
	_adjust()


func _adjust() -> void:
	var audio := get_node_or_null("/root/GameAudio")
	if audio == null:
		return
	var voices: Variant = audio.get("_feedback")
	if not voices is Array:
		return
	for voice in voices:
		if not (voice is AudioStreamPlayer and voice.playing and voice.stream != null
				and voice.stream.resource_path == HIT_SOUND):
			continue
		if voice.has_meta(SET_META) and is_equal_approx(voice.volume_db, float(voice.get_meta(SET_META))):
			continue  # already ours
		var volume: float = SILENT_DB if _silent else voice.volume_db + _offset_db
		voice.volume_db = volume
		voice.set_meta(SET_META, volume)
