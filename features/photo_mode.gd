extends Node
## SukuQOL feature: Photo mode in the shrine.
##
## Scrolling panel (setting photo_scroll): Photo mode's settings panel on the
## right is a column that runs off the bottom of the screen at small sizes or
## low resolutions. It is moved into a ScrollContainer that ends at the
## screen's bottom edge (mouse wheel over the panel, the scroll bar, or
## following the controller's focus).
##
## Size slider (setting photo_size): adds "Size" under the day/night time
## slider in Photo mode's panel, built with Photo mode's own slider helper so
## it looks like the others. It sizes the current subject: your sukusuku, or
## the resident you clicked. Sizes go through the slider_unlocker feature, so
## its limits (Mods page) and custom sizes beyond 50-200% apply; an online
## guest gets the game's 50-200% and the host decides. Saved like sizes set in the Sukusuku House.

const HOME_SCENE := "res://home/hakurei_home.tscn"
const SLIDER_NAME := "SukuQolPhotoSize"
const SAVE_DELAY := 0.4
const SCROLL_NAME := "SukuQolPhotoScroll"
const SCROLLBAR_ROOM := 14.0  # the panel moves this far left of the scroll bar
const WHEEL_STEP := 48.0      # pixels per wheel notch

var loader: Node
var mod_id: String

var _slider: Range
var _header: Control
var _shown_id := ""
var _was_active := false
var _save_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DELAY
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)


func _sizes() -> Node:
	return get_parent().get_node_or_null("slider_unlocker")


func _home() -> Node:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != HOME_SCENE or not bool(scene.get_meta("home_ready", false)):
		return null
	if not "photo" in scene or not "residents" in scene or not is_instance_valid(scene.residents):
		return null
	return scene


func _process(_delta: float) -> void:
	var home := _home()
	if home != null and bool(loader.get_setting(mod_id, "photo_scroll")):
		_make_scrollable(home.photo)
	if home == null or not bool(loader.get_setting(mod_id, "photo_size")) or _sizes() == null:
		if is_instance_valid(_slider):
			_remove()
		return
	var photo: Node = home.photo
	if not is_instance_valid(_slider):
		_add(home, photo)
		if not is_instance_valid(_slider):
			return
	if not photo.active:
		_was_active = false
		return
	var id := _subject_id(home, photo)
	if not _was_active or id != _shown_id:
		_was_active = true
		_shown_id = id
		_sync(home)


func _add(home: Node, photo: Node) -> void:
	var panel: Control = photo.get("_panel")
	if not is_instance_valid(panel) or panel.has_node(SLIDER_NAME):
		return
	var after: Node = panel.get_node_or_null("DaylightTime")
	var count := panel.get_child_count()
	# "尺寸" is the game's own word for Size; the game translates it.
	_slider = photo._slider(panel, "尺寸", 10, 500, 1, 100, _on_value, "", "",
		func(value: float) -> String: return "%d%%" % roundi(value))
	_slider.name = SLIDER_NAME
	_slider.exp_edit = true
	_header = panel.get_child(count)  # the caption row added before the slider
	if after != null:
		panel.move_child(_header, after.get_index() + 1)
		panel.move_child(_slider, _header.get_index() + 1)
	_shown_id = ""
	_was_active = false
	if photo.has_method("_wire_panel_focus"):
		photo._wire_panel_focus()
	loader.log_info("%s: Photo mode size slider added" % mod_id)


## Put Photo mode's panel (a VBoxContainer anchored top right) in a
## ScrollContainer that takes its place and reaches down to the screen edge.
func _make_scrollable(photo: Node) -> void:
	var panel: Control = photo.get("_panel")
	if not is_instance_valid(panel) or panel.get_parent() is ScrollContainer:
		return
	var canvas := panel.get_parent()
	if canvas == null:
		return
	var scroll := ScrollContainer.new()
	scroll.name = SCROLL_NAME
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	canvas.add_child(scroll)
	canvas.move_child(scroll, panel.get_index())
	scroll.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	scroll.offset_left = panel.offset_left
	scroll.offset_right = panel.offset_right + SCROLLBAR_ROOM
	scroll.offset_top = panel.offset_top
	scroll.offset_bottom = -panel.offset_top
	var bar := scroll.get_v_scroll_bar()
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(0.71, 0.89, 0.83, 0.55)
	grabber.set_corner_radius_all(3)
	grabber.content_margin_left = 3
	grabber.content_margin_right = 3
	var lit := grabber.duplicate() as StyleBoxFlat
	lit.bg_color = Color(0.71, 0.89, 0.83, 0.85)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.04, 0.12, 0.13, 0.45)
	track.set_corner_radius_all(3)
	track.content_margin_left = 3
	track.content_margin_right = 3
	bar.add_theme_stylebox_override("grabber", grabber)
	bar.add_theme_stylebox_override("grabber_highlight", lit)
	bar.add_theme_stylebox_override("grabber_pressed", lit)
	bar.add_theme_stylebox_override("scroll", track)
	# The mouse wheel over the panel only scrolls it: the container's own
	# scrolling lets the wheel through at the top and bottom, where the shrine
	# then zooms the camera, so the wheel is handled here and always kept.
	scroll.gui_input.connect(func(event: InputEvent) -> void:
		var wheel := event as InputEventMouseButton
		if wheel == null or not wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return
		if wheel.pressed:
			var step := WHEEL_STEP * (wheel.factor if wheel.factor > 0.0 else 1.0)
			scroll.scroll_vertical += roundi(-step if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else step)
		scroll.accept_event())
	panel.reparent(scroll, false)
	_wheel_scrolls(panel)
	panel.child_entered_tree.connect(func(_child: Node) -> void: _wheel_scrolls.call_deferred(panel))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.visible = panel.visible
	panel.visibility_changed.connect(func() -> void:
		if is_instance_valid(scroll):
			scroll.visible = panel.visible)
	loader.log_info("%s: Photo mode panel scrolls" % mod_id)


## Controls in the panel leave the mouse wheel to the scrolling: sliders no
## longer change their value on the wheel (drag or the keys still do), and
## the wheel goes on to the scroll area instead of stopping at a slider or
## button (PASS instead of STOP; clicks are still theirs).
func _wheel_scrolls(panel: Node) -> void:
	if not is_instance_valid(panel):
		return
	for child in panel.get_children():
		if child is Slider:
			child.scrollable = false
		if child is Control and child.mouse_filter == Control.MOUSE_FILTER_STOP:
			child.mouse_filter = Control.MOUSE_FILTER_PASS


func _remove() -> void:
	if is_instance_valid(_header):
		_header.queue_free()
	if is_instance_valid(_slider):
		_slider.queue_free()
	_slider = null
	_header = null


func _subject_id(home: Node, photo: Node) -> String:
	var actor: Node = photo.subject()
	var residents: Node = home.residents
	if actor == home.player:
		return residents.current_id()
	for id in residents.actors:
		if residents.actors[id] == actor:
			return str(id)
	return ""


## Show the subject's size without changing it.
func _sync(home: Node) -> void:
	var sizes := _sizes()
	var limits: Vector2 = sizes.size_limits(home)
	_slider.min_value = limits.x
	_slider.max_value = limits.y
	_slider.editable = not _shown_id.is_empty()
	var percent: float = sizes.size_of(home, _shown_id) if not _shown_id.is_empty() else 100.0
	_slider.set_value_no_signal(percent)
	var readout: Variant = _slider.get_meta("readout", null)
	if readout is Label:
		readout.text = "%d%%" % roundi(percent)


func _on_value(percent: float) -> void:
	var home := _home()
	if home == null or _shown_id.is_empty() or _sizes() == null:
		return
	_sizes().set_size(home, _shown_id, percent, false)
	if not home.is_network_guest():
		_save_timer.start()


func _save() -> void:
	var home := _home()
	if home != null and not home.is_network_guest():
		home.residents.save_configuration()
		loader.log_info("%s: %s size %d%% (Photo mode)" % [mod_id, _shown_id, roundi(_sizes().size_of(home, _shown_id))])
