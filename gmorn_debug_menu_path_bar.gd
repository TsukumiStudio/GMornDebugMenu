@tool
extends HBoxContainer

## いま居るフォルダーのパス。親の名前か「戻る」を押すと、そこまで戻る。

## 先頭から何段ぶんを残すか。
signal selected(depth: int)

const ROOT_NAME := "トップ"

var _depth := 0

func _ready() -> void:
	$Back.pressed.connect(func() -> void: selected.emit(_depth - 1))

func show_path(names: PackedStringArray) -> void:
	_depth = names.size()
	# 隠すと、潜るたびにパスの位置が横へずれる。
	$Back.disabled = names.is_empty()
	for child in $Crumbs.get_children():
		$Crumbs.remove_child(child)
		child.queue_free()
	for depth in _depth + 1:
		var text := ROOT_NAME if depth == 0 else names[depth - 1]
		if depth == _depth:
			_add_label(text)
			return
		# `Button` はテーマの余白を含むので、細いドックで何行にも折り返す。
		var button := LinkButton.new()
		button.text = text
		button.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: selected.emit(depth))
		$Crumbs.add_child(button)
		_add_label("/")

func _add_label(text: String) -> void:
	var label := Label.new()
	label.text = text
	# Editorのテーマは文字だけの行にも左右の余白を付ける。
	label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	$Crumbs.add_child(label)
