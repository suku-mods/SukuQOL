extends Node
## SukuQOL feature: open the Sukusuku House from the pause menu at the shrine.
##
## In the shrine (free roam) the Sukusuku House (the character panel: invite
## residents, switch character, sizes) opens only when you walk to it. This
## adds a button for it to the pause menu at the shrine, right under "Main
## menu" / "Back to room": it closes the pause menu and opens the panel, as
## walking up to it and pressing the interact key would.
##
## Room for the button: the pause menu's icon row (Video / Audio / Controls /
## Quit) and its captions move down by one row, to where the game puts them in
## the race pause menu (which has its Restart row there). They are moved the
## moment they are added, before the game starts their slide-in animation,
## which then ends at the new place. Matched by position (the game names them
## only after adding them); if the layout ever changes, nothing moves and no
## button is added.

const HOME_SCENE := "res://home/hakurei_home.tscn"
const PAGE_NAME := "MenuActions"
const ICON_ROW_Y := 184.0     # icon row in the shrine pause menu
const CAPTION_ROW_Y := 257.0  # captions under the icons
const SHIFT := 51.0           # the race pause menu has the icons at 235, captions at 308
const BUTTON_RECT := Rect2(0, 176, 386, 42)  # where the race menu has Restart / Unstuck
const BUTTON_NAME := "SukuQolOpenHouse"
const SHIFTED_META := "suku_qol_house_row"
const ICONS := ["PauseAction_video", "PauseAction_audio", "PauseAction_controls", "PauseAction_quit"]
const ABOVE := "ReturnHome"   # "Main menu" / "Back to room"
## The game's own name for the house; the game's menus translate it.
const CAPTION := "白泽舍"

var loader: Node
var mod_id: String


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# At once (not deferred): before main_menu.gd starts the reveal animation.
	loader.watch_nodes(mod_id, func(n: Node) -> bool:
		return n is Control and n.get_parent() != null and n.get_parent().name == PAGE_NAME,
		_on_page_child, false)


func _home() -> Node:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != HOME_SCENE or not scene.has_method("open_interaction"):
		return null
	return scene


## The shrine's pause menu (main_menu.gd with pause_menu, on its home page).
func _pause_menu(page: Node) -> Node:
	var menu := page.get_parent().get_parent() if page.get_parent() != null else null
	if menu == null or not menu.has_method("art_button") or not bool(menu.get("pause_menu")):
		return null
	if str(menu.get("_tab")) != "home":
		return null
	return menu


func _on_page_child(node: Control) -> void:
	if not bool(loader.get_setting(mod_id, "house_button")) or _home() == null:
		return
	var page := node.get_parent()
	var menu := _pause_menu(page)
	if menu == null:
		return
	var is_icon := node is BaseButton and is_equal_approx(node.position.y, ICON_ROW_Y)
	var is_caption := node is Label and is_equal_approx(node.position.y, CAPTION_ROW_Y)
	if not is_icon and not is_caption:
		return
	node.position.y += SHIFT
	if is_icon and not page.has_meta(SHIFTED_META):
		page.set_meta(SHIFTED_META, true)
		_add_button.call_deferred(page, menu)


func _add_button(page: Control, menu: Node) -> void:
	if not is_instance_valid(page) or not is_instance_valid(menu) or page.has_node(BUTTON_NAME):
		return
	var open: Button = menu.art_button(page, CAPTION, BUTTON_RECT, _open)
	open.name = BUTTON_NAME
	if menu.has_method("reveal"):
		menu.reveal(open, 0.18)
	# Focus: after "Main menu", before the icon row.
	var above: Control = page.get_node_or_null(ABOVE)
	var icons: Array[Control] = []
	for icon_name in ICONS:
		var icon: Control = page.get_node_or_null(str(icon_name))
		if icon != null:
			icons.append(icon)
	if above != null:
		above.focus_neighbor_bottom = above.get_path_to(open)
		open.focus_neighbor_top = open.get_path_to(above)
	if not icons.is_empty():
		open.focus_neighbor_bottom = open.get_path_to(icons[0])
		open.focus_neighbor_left = open.get_path_to(icons[-1])
		open.focus_neighbor_right = open.get_path_to(icons[0])
		for icon in icons:
			icon.focus_neighbor_top = icon.get_path_to(open)


func _open() -> void:
	if _home() == null:
		return
	get_node("/root/GameFlow").resume()
	await get_tree().process_frame
	var home := _home()
	if home == null or home.photo.active:
		return
	home.open_interaction("characters")
	loader.log_info("%s: opened the Sukusuku House from the pause menu" % mod_id)
