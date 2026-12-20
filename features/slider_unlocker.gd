extends Node
## SukuQOL feature: values outside the game's slider limits.
##
## Sukusuku size (shrine, character panel): the game clamps sizes to 0.5-2.0
## in three places (the % box and slider, residents.set_character_size(),
## home_player.set_home_size(), and again when loading saved sizes). The mod
## takes over the panel's size controls; a size inside 50-200% still goes
## through the game, one outside is applied to the sukusuku directly
## (_force_size mirrors set_home_size without the clamp). Custom sizes are
## kept in mod_settings.cfg ("sizes") and re-applied whenever the game clamps
## them back (loading, switching character...). Changing the size through the
## game (e.g. its Reset button) drops the custom size.
## Online: only in your own shrine or as host; a guest's sizes go through the
## host, which clamps them.
##
## Every other slider: right-click it to type an exact value (the slider
## stops limiting it). Number boxes (SpinBox) accept values beyond their range.

const HOME_SCENE := "res://home/hakurei_home.tscn"
const GAME_MIN := 0.5
const GAME_MAX := 2.0
## Number boxes whose range must stay (network port).
const KEEP_RANGE := ["RoomPort"]

var loader: Node
var mod_id: String

var _custom := {}  # character id -> ratio outside 0.5..2.0
var _layer: CanvasLayer
var _editor: LineEdit
var _editing: Range


func setup() -> void:
	var saved: Variant = loader.get_setting(mod_id, "sizes", {})
	if saved is Dictionary:
		for id in saved:
			if (saved[id] is float or saved[id] is int) and is_finite(float(saved[id])) and float(saved[id]) > 0.0:
				_custom[str(id)] = float(saved[id])
	loader.register_action_handler(mod_id, _on_action)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 900
	# Deferred: set up once the control and its parents are ready.
	loader.watch_nodes(mod_id, func(n: Node) -> bool: return n is SpinBox, _setup_number_box)
	loader.watch_nodes(mod_id, func(n: Node) -> bool: return n is Slider, _setup_slider)
	_layer = CanvasLayer.new()
	_layer.layer = 128
	add_child(_layer)
	if not _custom.is_empty():
		loader.log_info("%s: %d custom size(s): %s" % [mod_id, _custom.size(), _custom])


func _on_action(key: String) -> String:
	if key != "reset_sizes":
		return ""
	var home := _home()
	for id in _custom.keys():
		if home != null:
			home.residents.set_character_size(id, clampf(_custom[id], GAME_MIN, GAME_MAX))
	_custom.clear()
	_save_custom()
	return "Custom sizes removed"


# --- Controls ------------------------------------------------------------------

func _setup_number_box(box: SpinBox) -> void:
	if box.name == "CharacterSizePercent":
		_take_over_size(box)
		return
	if box.name in KEEP_RANGE or not bool(loader.get_setting(mod_id, "unlock_number_boxes")):
		return
	box.allow_greater = true
	box.allow_lesser = true


func _setup_slider(slider: Slider) -> void:
	if slider.name == "CharacterSizeSlider":
		_take_over_size(slider)
	if not slider.gui_input.is_connected(_on_slider_input.bind(slider)):
		slider.gui_input.connect(_on_slider_input.bind(slider))


func _on_slider_input(event: InputEvent, slider: Slider) -> void:
	if not bool(loader.get_setting(mod_id, "slider_typing")):
		return
	var mouse := event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_RIGHT:
		return
	slider.accept_event()
	_open_editor(slider)


## A small text box over the slider; Enter applies, Escape or clicking away closes.
func _open_editor(control: Range) -> void:
	_close_editor()
	_editing = control
	_editor = LineEdit.new()
	_editor.text = _format(control.value)
	_editor.placeholder_text = "value"
	_editor.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_editor.add_theme_font_size_override("font_size", 18)
	var xf := control.get_global_transform_with_canvas()
	var rect_size := control.size * xf.get_scale()
	_editor.size = Vector2(maxf(120.0, rect_size.x * 0.4), 36)
	_editor.position = xf.origin + Vector2(rect_size.x - _editor.size.x, (rect_size.y - _editor.size.y) * 0.5)
	_layer.add_child(_editor)
	_editor.text_submitted.connect(_on_editor_submitted)
	_editor.focus_exited.connect(_close_editor)
	_editor.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			_editor.accept_event()
			_close_editor())
	_editor.grab_focus()
	_editor.select_all()


func _on_editor_submitted(text: String) -> void:
	var target := _editing
	_close_editor()
	if not is_instance_valid(target) or not text.strip_edges().is_valid_float():
		return
	var value := text.strip_edges().to_float()
	if not is_finite(value):
		return
	target.allow_greater = true
	target.allow_lesser = true
	target.value = value
	loader.log_info("%s: %s set to %s" % [mod_id, target.name, _format(value)])


func _close_editor() -> void:
	if is_instance_valid(_editor):
		var editor := _editor
		_editor = null
		editor.queue_free()
	_editing = null


static func _format(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.3f" % value


# --- Sukusuku size ---------------------------------------------------------------

func _take_over_size(control: Range) -> void:
	var overlay := control.get_parent()
	while overlay != null and not overlay.has_method("_change_size"):
		overlay = overlay.get_parent()
	if overlay == null:
		loader.log_error("%s: size control without the shrine panel; game changed?" % mod_id)
		return
	for connection in control.value_changed.get_connections():
		var callable: Callable = connection.callable
		if callable.get_object() == overlay:
			control.value_changed.disconnect(callable)
	control.value_changed.connect(_on_size_value.bind(overlay))
	control.allow_greater = true
	control.allow_lesser = true
	if control is SpinBox:
		control.min_value = float(loader.get_setting(mod_id, "size_min"))
		control.max_value = float(loader.get_setting(mod_id, "size_max"))
		# The slider keeps the game's 50-200 track; values past it sit at an end.
	loader.log_info("%s: took over %s" % [mod_id, control.name])


func _on_size_value(percent: float, overlay: Node) -> void:
	var id: String = overlay.get("_selected_id")
	var home: Node = overlay.get("home")
	if id.is_empty() or home == null:
		return
	percent = clampf(percent, float(loader.get_setting(mod_id, "size_min")), float(loader.get_setting(mod_id, "size_max")))
	var ratio := percent / 100.0
	if home.is_network_guest() or (ratio >= GAME_MIN and ratio <= GAME_MAX):
		if _custom.erase(id):
			_save_custom()
		overlay._change_size(clampf(percent, GAME_MIN * 100.0, GAME_MAX * 100.0))
		return
	_custom[id] = ratio
	_save_custom()
	_apply_custom(home.residents, id, ratio)
	overlay._sync_size()
	overlay.set("_size_dirty", true)
	var timer: Timer = overlay.get("_size_save_timer")
	if is_instance_valid(timer):
		timer.start()
	loader.log_info("%s: %s size %d%%" % [mod_id, id, roundi(percent)])


## Size limits in percent: the Mods page's, or the game's for an online guest.
func size_limits(home: Node) -> Vector2:
	if home.is_network_guest():
		return Vector2(GAME_MIN, GAME_MAX) * 100.0
	return Vector2(float(loader.get_setting(mod_id, "size_min")), float(loader.get_setting(mod_id, "size_max")))


## A character's size in percent, custom sizes included.
func size_of(home: Node, id: String) -> float:
	return float(_custom.get(id, home.residents.size_for(id))) * 100.0


## Set a character's size (percent), beyond 50-200% where allowed (own shrine
## or host). Without save, the caller saves later (residents.save_configuration()).
## Used by other features (Photo mode).
func set_size(home: Node, id: String, percent: float, save := true) -> void:
	var limits := size_limits(home)
	var ratio := clampf(percent, limits.x, limits.y) / 100.0
	if home.is_network_guest():
		home.home_session.request_size(id, ratio)
		return
	if ratio >= GAME_MIN and ratio <= GAME_MAX:
		if _custom.erase(id):
			_save_custom()
		home.residents.set_character_size(id, ratio, save)
		return
	_custom[id] = ratio
	_save_custom()
	_apply_custom(home.residents, id, ratio)
	if save:
		home.residents.save_configuration()


func _apply_custom(residents: Node, id: String, ratio: float) -> void:
	residents.sizes[id] = ratio
	var actor: CharacterBody3D = residents.player if id == residents.current_id() else residents.actors.get(id)
	if is_instance_valid(actor):
		_force_size(actor, ratio)
		residents._settle_resized_actor(actor)
	residents.size_changed.emit(id, ratio)


## home_player.set_home_size() without its 0.5..2.0 clamp.
static func _force_size(actor: CharacterBody3D, ratio: float) -> void:
	actor.home_size_ratio = ratio
	if not is_instance_valid(actor.visual_root):
		return
	actor._body_rest_shapes.clear()
	actor._body_fit_stamp.clear()
	actor._apply_arrival_scale()
	actor.sync_home_body_shapes()
	actor.floor_snap_length = 0.42 * actor.DEFAULT_HOME_SCALE * ratio


func _save_custom() -> void:
	loader.set_setting(mod_id, "sizes", _custom.duplicate())


func _home() -> Node:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != HOME_SCENE or not bool(scene.get_meta("home_ready", false)):
		return null
	if not "residents" in scene or not is_instance_valid(scene.residents):
		return null
	return scene


## Keep custom sizes applied: the game clamps them back when it loads saved
## sizes or re-applies a size (character switch, arrival...).
func _process(_delta: float) -> void:
	if _custom.is_empty():
		return
	var home := _home()
	if home == null or home.is_network_guest():
		return
	var residents: Node = home.residents
	for id in _custom.keys():
		var ratio: float = _custom[id]
		var stored := float(residents.sizes.get(id, 1.0))
		if not is_equal_approx(stored, ratio):
			if is_equal_approx(stored, clampf(ratio, GAME_MIN, GAME_MAX)):
				residents.sizes[id] = ratio  # clamped by the game: restore
			else:
				_custom.erase(id)  # changed through the game (e.g. its Reset button)
				_save_custom()
				continue
		var actor: CharacterBody3D = residents.player if id == residents.current_id() else residents.actors.get(id)
		if is_instance_valid(actor) and not actor.is_queued_for_deletion() and not is_equal_approx(actor.home_size_ratio, ratio):
			_force_size(actor, ratio)
			residents._settle_resized_actor(actor)
