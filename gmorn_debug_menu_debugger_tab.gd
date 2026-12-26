extends VBoxContainer

## 項目一覧を描き、操作をランタイム（`gmorn_debug_menu.gd` の `_bridge_*`）へ送る。
## デバッガパネルのタブとドックの両方から使う。ドックはセッションが無くても表示する。

signal folder_changed

const DISCONNECTED_STATUS := "実行中プロセスなし"

var _session: EditorDebuggerSession
var _list: VBoxContainer
var _status_label: Label
## `id -> {kind, control}`。
var _rows: Dictionary = {}

const BROWSER := preload("gmorn_debug_menu_browser.tscn")
const ROW := preload("gmorn_debug_menu_remote_row.tscn")
var _items: Array = []
const FOLDER := preload("gmorn_debug_menu_folder.tscn")
var _folder := ""
var _path_bar: Control
var _path_bar_allowed := true
var _browser: Control

func setup(session: EditorDebuggerSession = null) -> void:
	_browser = BROWSER.instantiate()
	add_child(_browser)
	_list = _browser.get_node("Scroll/Rows")
	_status_label = _browser.get_node("Status")
	_path_bar = _browser.get_node("PathBar")
	_path_bar.selected.connect(func(depth: int) -> void:
		open_folder("/".join(current_folder().split("/", false).slice(0, depth))))
	set_session(session)

## `null` なら未接続として表示する。
func set_session(session: EditorDebuggerSession) -> void:
	_session = session
	if _session == null:
		_rebuild([])
		_status_label.text = DISCONNECTED_STATUS
	else:
		_status_label.text = ""

func on_session_stopped() -> void:
	set_session(null)

func request_sync() -> void:
	if _session != null:
		_session.send_message("gmorn_debug_menu:sync_request")

func handle_message(message: String, data: Array) -> void:
	match message:
		"gmorn_debug_menu:sync":
			_rebuild(data[0] if data.size() >= 1 else [])
		"gmorn_debug_menu:value":
			if data.size() >= 2:
				_update_value(int(data[0]), data[1])
		"gmorn_debug_menu:status":
			if data.size() >= 1:
				_status_label.text = String(data[0])
		"gmorn_debug_menu:clear":
			_rebuild([])

func _rebuild(items: Array) -> void:
	size_flags_vertical = Control.SIZE_FILL if items.is_empty() else Control.SIZE_EXPAND_FILL
	_items = items
	_render_items()

## 項目は1つ足すごとに届き、再実行では一度空になる。居場所が無い間は近い親を見せ、`_folder` は残す。
func current_folder() -> String:
	var path := _folder
	while not path.is_empty() and not _items.any(func(item: Dictionary) -> bool:
			return (String(item.get("category", "")) + "/").begins_with(path + "/")):
		path = path.substr(0, maxi(path.rfind("/"), 0))
	return path

func open_folder(path: String) -> void:
	_folder = path
	_browser.get_node("Scroll").scroll_vertical = 0
	_render_items()

func set_path_bar_visible(value: bool) -> void:
	_path_bar_allowed = value
	_render_items()

func _render_items() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	var path := current_folder()
	_path_bar.visible = _path_bar_allowed \
		and _items.any(func(item: Dictionary) -> bool: return not String(item.get("category", "")).is_empty())
	_path_bar.show_path(path.split("/", false))
	_render_folder(path)
	folder_changed.emit()

func _render_folder(path: String) -> void:
	var prefix := "" if path.is_empty() else path + "/"
	var folders: Dictionary = {}
	for item: Dictionary in _items:
		var category := String(item.get("category", ""))
		if category == path or not category.begins_with(prefix):
			continue
		var folder := category.trim_prefix(prefix).get_slice("/", 0)
		if folders.has(folder):
			continue
		folders[folder] = true
		var button: Button = FOLDER.instantiate()
		button.text = folder
		if has_theme_icon("Folder", "EditorIcons"):
			button.icon = get_theme_icon("Folder", "EditorIcons")
		button.pressed.connect(open_folder.bind(prefix + folder))
		_list.add_child(button)
	var groups: Dictionary = {}
	for item: Dictionary in _items:
		if String(item.get("category", "")) == path:
			var group := String(item.get("row_group", ""))
			if group.is_empty():
				_add_row(item, _list)
			else:
				if not groups.has(group):
					groups[group] = preload("gmorn_debug_menu_button_group.tscn").instantiate()
					_list.add_child(groups[group])
				_add_row(item, groups[group])

func _prepare_row(row: Control) -> void:
	row.get_node("Value").hide()
	for control in row.get_node("Actions").get_children():
		control.hide()

func _add_row(item: Dictionary, parent: Container) -> void:
	var id: int = item.get("id", -1)
	var kind: String = item.get("kind", "")
	var row: Control = ROW.instantiate()
	_prepare_row(row)
	var name_label: Label = row.get_node("Name")
	name_label.text = String(item.get("label", ""))
	name_label.visible = not name_label.text.is_empty()
	var button: Button = row.get_node("Actions/Action")
	var value_label: Label = row.get_node("Value")
	match kind:
		"button":
			name_label.hide()
			button.text = name_label.text
			button.tooltip_text = name_label.text
			button.show()
			button.pressed.connect(func() -> void:
				if _session != null:
					_session.send_message("gmorn_debug_menu:invoke", [id]))
		"toggle":
			var check: CheckButton = row.get_node("Actions/Toggle")
			check.show()
			check.button_pressed = bool(item.get("value", false))
			check.toggled.connect(func(value: bool) -> void:
				if _session != null:
					_session.send_message("gmorn_debug_menu:set_value", [id, value]))
			_rows[id] = {"kind": kind, "control": check}
		"option":
			var option: OptionButton = row.get_node("Actions/Option")
			option.show()
			for text: String in item.get("options", PackedStringArray()):
				option.add_item(text)
			option.selected = int(item.get("value", 0))
			option.item_selected.connect(func(index: int) -> void:
				if _session != null:
					_session.send_message("gmorn_debug_menu:set_value", [id, index]))
			_rows[id] = {"kind": kind, "control": option}
		"number", "slider":
			value_label.show()
			value_label.text = "現在: " + str(item.get("value", ""))
			var spin: SpinBox = row.get_node("Actions/Spin")
			spin.show()
			spin.min_value = float(item.get("minimum", -99999999.0))
			spin.max_value = float(item.get("maximum", 99999999.0))
			spin.step = float(item.get("step", 1.0))
			spin.value = float(item.get("value", 0.0))
			button.show()
			button.text = "設定"
			button.clip_text = false
			button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			button.size_flags_horizontal = Control.SIZE_FILL
			button.pressed.connect(func() -> void:
				if _session != null:
					_session.send_message("gmorn_debug_menu:set_value", [id, spin.value]))
			_rows[id] = {"kind": kind, "control": value_label}
		"label":
			name_label.hide()
			value_label.show()
			value_label.text = str(item.get("value", ""))
			_rows[id] = {"kind": kind, "control": value_label}
	parent.add_child(row)

func _update_value(id: int, value: Variant) -> void:
	for item: Dictionary in _items:
		if int(item.get("id", -1)) == id:
			item["value"] = value
			break
	if not _rows.has(id):
		return
	var info: Dictionary = _rows[id]
	var control: Control = info.control
	match info.kind:
		"toggle":
			(control as CheckButton).set_pressed_no_signal(bool(value))
		"option":
			(control as OptionButton).select(int(value))
		"number", "slider":
			(control as Label).text = "現在: " + str(value)
		"label":
			(control as Label).text = str(value)
