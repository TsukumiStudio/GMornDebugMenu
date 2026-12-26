extends VBoxContainer

## エディタドックの中身。セクション（タイトル+Control）をフォルダーとして並べ、選んだ1つだけを見せる。

const PATH_BAR := preload("gmorn_debug_menu_path_bar.tscn")
const FOLDER := preload("gmorn_debug_menu_folder.tscn")

## `id (StringName) -> {title: String, folder: Button, control: Control, hide_when_playing: bool}`
var _sections: Dictionary = {}
var _path_bar: Control
var _list: VBoxContainer
var _scroll: ScrollContainer
## 開いているセクション。空ならトップ。
var _current := &""
var _playing := false

func setup() -> void:
	_path_bar = PATH_BAR.instantiate()
	_path_bar.selected.connect(_on_path_selected)
	add_child(_path_bar)
	add_child(HSeparator.new())
	# 流さないと、中身の高さがそのままドックの最小になり、エディタの窓まで押し広げる。
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)

func _ready() -> void:
	_refresh()

## 同じ `id` があれば外してから差し替えるので、並び順は最後尾へ移る。
func register_section(id: StringName, title: String, control: Control, hide_when_playing := false) -> void:
	var was_current := _current == id
	if _sections.has(id):
		unregister_section(id)
	var folder: Button = FOLDER.instantiate()
	folder.text = title
	folder.pressed.connect(open_section.bind(id))
	_list.add_child(folder)
	_list.add_child(control)
	_sections[id] = {"title": title, "folder": folder, "control": control, "hide_when_playing": hide_when_playing}
	# 中にフォルダーを持つセクションは、パスをドックの1本へつなぐ。2本並ぶと現在地が分からない。
	if control.has_signal("folder_changed"):
		control.set_path_bar_visible(false)
		control.connect("folder_changed", _refresh)
	if was_current:
		_current = id
	_refresh()

## `control` は呼び出し側が作った物なので消さず、木から外すだけ。
func unregister_section(id: StringName) -> void:
	if not _sections.has(id):
		return
	var section: Dictionary = _sections[id]
	var control: Control = section.control
	if control.has_signal("folder_changed"):
		control.disconnect("folder_changed", _refresh)
		control.set_path_bar_visible(true)
	_list.remove_child(control)
	control.show()
	_list.remove_child(section.folder)
	section.folder.queue_free()
	_sections.erase(id)
	if _current == id:
		_current = &""
	_refresh()

func has_section(id: StringName) -> bool:
	return _sections.has(id)

func section_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: StringName in _sections.keys():
		ids.append(id)
	return ids

## 空か、登録していない `id` ならトップを開く。
func open_section(id: StringName) -> void:
	_current = id if _sections.has(id) else &""
	_scroll.scroll_vertical = 0
	_refresh()

## いま見えているセクション。トップなら空。
func current_section() -> StringName:
	return &"" if _current == &"" or _hidden(_sections[_current]) else _current

## 再生中に隠れるセクションを開いていたら、その間だけトップを見せ、止まれば戻す。
func set_playing(playing: bool) -> void:
	if _playing == playing:
		return
	_playing = playing
	_refresh()

func _hidden(section: Dictionary) -> bool:
	return _playing and section.hide_when_playing

func _refresh() -> void:
	if _path_bar == null:
		return
	var shown := current_section()
	for id: StringName in _sections:
		var section: Dictionary = _sections[id]
		section.folder.visible = shown == &"" and not _hidden(section)
		section.control.visible = id == shown
		if has_theme_icon("Folder", "EditorIcons"):
			section.folder.icon = get_theme_icon("Folder", "EditorIcons")
	var names := PackedStringArray()
	if shown != &"":
		names.append(_sections[shown].title)
		if _sections[shown].control.has_signal("folder_changed"):
			names.append_array(String(_sections[shown].control.current_folder()).split("/", false))
	_path_bar.show_path(names)

func _on_path_selected(depth: int) -> void:
	if depth == 0:
		open_section(&"")
		return
	var control: Control = _sections[current_section()].control
	if control.has_signal("folder_changed"):
		control.open_folder("/".join(String(control.current_folder()).split("/", false).slice(0, depth - 1)))
