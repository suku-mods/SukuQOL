extends Node
## SukuQOL feature: ask before quitting the game.
##
## The Quit icon on the title screen (MainAction_quit) and in the pause menu
## (PauseAction_quit) quits at once in the game. This feature replaces the
## button's action with a "Quit the game?" pop-up: Cancel (focused, also
## Escape / the back button / a click outside) or Quit.
##
## The pop-up is built with the game's own menu helpers (res://ui/menu_base.gd:
## panel, label and button styles, menu sounds), on its own CanvasLayer, so it
## works over the title screen, the pause menu and a running race.
##
## Optional: the window's close button and Alt+F4 ask too (setting
## confirm_window_close, off by default). A second close request while the
## pop-up is open quits, so the window can always be closed.

const MENU_BASE := "res://ui/menu_base.gd"
const QUIT_BUTTONS := ["MainAction_quit", "PauseAction_quit"]
const STAGE := Vector2(1280, 720)  # the game's menu layout size
const TEXT := {
	"en": ["Quit the game?", "Cancel", "Quit"],
	"zh_CN": ["确定要退出游戏吗？", "取消", "退出"],
	"zh_TW": ["確定要退出遊戲嗎？", "取消", "退出"],
	"ja": ["ゲームを終了しますか？", "キャンセル", "終了"],
	"ko": ["게임을 종료하시겠습니까?", "취소", "종료"],
	"ru": ["Выйти из игры?", "Отмена", "Выйти"],
}

var loader: Node
var mod_id: String

var _layer: CanvasLayer
var _host: Control      # an instance of the game's menu_base.gd; the pop-up's root
var _stage: Control     # 1280x720, scaled to the window like the game's menus
var _return_focus: Control
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	# The game names the button after adding it, so match by name later, in
	# the deferred callback (watch_nodes' name filter sees the unnamed node).
	loader.watch_nodes(mod_id, func(n: Node) -> bool: return n is BaseButton, _take_over)
	loader.setting_changed.connect(func(id: String, key: String, _value: Variant) -> void:
		if id == mod_id and key == "confirm_window_close":
			_apply_window_close())
	_apply_window_close()


func _apply_window_close() -> void:
	get_tree().set_auto_accept_quit(not bool(loader.get_setting(mod_id, "confirm_window_close")))


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or get_tree().is_auto_accept_quit():
		return
	if is_open():
		get_tree().quit()  # closing twice always quits
	else:
		open()


## Swap the game's "quit now" action on a Quit button for the pop-up.
func _take_over(button: Node) -> void:
	if not button is BaseButton or not button.name in QUIT_BUTTONS:
		return
	if button.pressed.is_connected(_on_quit_pressed):
		return
	var removed := 0
	for connection in button.pressed.get_connections():
		var callable: Callable = connection.callable
		var target := callable.get_object()
		if target != null and target != self and target.get_script() != null \
				and target.has_method("art_button"):  # the game's menu
			button.pressed.disconnect(callable)
			removed += 1
	if removed == 0:
		loader.log_error("%s: %s has no game action to replace; game changed?" % [mod_id, button.name])
		return
	button.pressed.connect(_on_quit_pressed)
	loader.log_info("%s: %s asks before quitting" % [mod_id, button.name])


func _on_quit_pressed() -> void:
	if bool(loader.get_setting(mod_id, "confirm_quit")):
		open()
	else:
		get_tree().quit()


func is_open() -> bool:
	return is_instance_valid(_host)


func open() -> void:
	if is_open():
		return
	var base := load(MENU_BASE) as GDScript
	if base == null:
		loader.log_error("%s: %s not found; quitting without asking" % [mod_id, MENU_BASE])
		get_tree().quit()
		return
	var text: Array = _text()
	_return_focus = get_viewport().gui_get_focus_owner()
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_host = base.new()
	_host.name = "SukuQolQuitConfirm"
	_host.process_mode = Node.PROCESS_MODE_ALWAYS
	_host.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # our own text
	_host.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(_host)
	_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var font := FontVariation.new()  # as the game's menus set up their font
	font.base_font = base.BODY_FONT
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 550.0}
	_host.set("_font", font)
	_host.add_theme_font_override("font", font)
	_host.gui_input.connect(func(event: InputEvent) -> void:
		var mouse := event as InputEventMouseButton
		if mouse != null and mouse.pressed:
			_host.accept_event()
			close())

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_stage = Control.new()
	_stage.size = STAGE
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(_stage)
	_fit_stage()
	get_viewport().size_changed.connect(_fit_stage)

	var box: Panel = _host.panel(_stage, Rect2(400, 250, 480, 210))
	box.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks on the panel don't cancel
	var title: Label = _host._label(_stage, text[0], Vector2(400, 286), 30)
	title.size.x = 480
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cancel: Button = _host.art_button(_stage, text[1], Rect2(440, 370, 190, 58), _on_cancel, true)
	cancel.name = "QuitConfirmCancel"
	var quit: Button = _host.art_button(_stage, text[2], Rect2(650, 370, 190, 58), _on_quit)
	quit.name = "QuitConfirmQuit"
	for pair in [[cancel, quit], [quit, cancel]]:
		var from: Button = pair[0]
		var to: NodePath = from.get_path_to(pair[1])
		var own: NodePath = from.get_path_to(from)
		from.focus_neighbor_left = to
		from.focus_neighbor_right = to
		from.focus_neighbor_top = own
		from.focus_neighbor_bottom = own
		from.focus_next = to
		from.focus_previous = to
	_host.reveal(box, 0.0, 10)
	_host.reveal(title, 0.03, 8)
	_host.reveal(cancel, 0.06, 8)
	_host.reveal(quit, 0.08, 8)
	cancel.grab_focus()
	for button in [cancel, quit]:  # menu sound when moving between the two
		button.focus_entered.connect(func() -> void:
			if is_open() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				_host._sound("select"))
	_host._sound("menu_confirm")
	loader.log_info("%s: quit confirmation opened" % mod_id)


func close() -> void:
	if not is_open():
		return
	_host._sound("menu_back")
	if get_viewport().size_changed.is_connected(_fit_stage):
		get_viewport().size_changed.disconnect(_fit_stage)
	_host.queue_free()
	_host = null
	_stage = null
	Input.mouse_mode = _mouse_mode
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null


func _on_cancel() -> void:
	close()


func _on_quit() -> void:
	loader.log_info("%s: quitting" % mod_id)
	get_tree().quit()


## Escape / the back button cancels, before the menu underneath sees it.
func _input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		close()


func _fit_stage() -> void:
	if not is_instance_valid(_stage):
		return
	var view := get_viewport().get_visible_rect().size
	var stage_scale := minf(view.x / STAGE.x, view.y / STAGE.y)
	_stage.scale = Vector2.ONE * stage_scale
	_stage.position = (view - STAGE * stage_scale) * 0.5


func _text() -> Array:
	var locale := TranslationServer.get_locale()
	if TEXT.has(locale):
		return TEXT[locale]
	return TEXT.get(locale.get_slice("_", 0), TEXT["en"])
