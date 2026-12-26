extends SceneTree

## 項目の足し方・二度押し・橋渡し・配置・音量・ドックのセクションを保証する。
## 板を作らない側でも、項目を足す呼び出しが通ることを見る。

const MENU_PATH := "res://addons/gmorn_debug_menu/gmorn_debug_menu.gd"

static func _is_under(node: Node, ancestor: Node) -> bool:
	var walk := node
	while walk != null:
		if walk == ancestor:
			return true
		walk = walk.get_parent()
	return false

## `user://` は作品名から決まり走をまたいで残るので、倍率の置き場を消す。
static func _forget_stored_volume() -> void:
	for path: String in ["user://gmorn_debug_menu.cfg", "user://verify_volume.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_restart_section()
	var script: GDScript = load(MENU_PATH)
	_forget_stored_volume()

	# 板を作らない側。項目を足しても落ちない。
	var quiet: CanvasLayer = script.new()
	root.add_child(quiet)
	await process_frame
	assert(not quiet.is_open(), "板が無いのに開いていると言う")
	quiet.add_button("何か", func() -> void: pass)
	quiet.add_label("見るだけ")
	quiet.add_toggle("入り切り", func(_v: bool) -> void: pass)
	quiet.set_status("何も起きない")
	quiet.toggle()
	assert(not quiet.is_open(), "板が無いのに開いた")

	# 橋渡し。`EngineDebugger` に繋がっていなくても記録は続き、`_bridge_*` を直に呼べる。
	assert(quiet._bridge_items.size() == 3, "板の無い側でも記録が %d 件" % quiet._bridge_items.size())
	var snapshot: Array = quiet._bridge_snapshot()
	assert(snapshot.size() == 3, "一覧の数が %d" % snapshot.size())
	assert(snapshot[0].kind == "button" and snapshot[0].label == "何か",
		"釦の記録が %s" % str(snapshot[0]))
	assert(snapshot[1].kind == "label" and snapshot[1].value == "見るだけ",
		"見るだけの行の記録が %s" % str(snapshot[1]))
	assert(snapshot[2].kind == "toggle" and snapshot[2].value == false,
		"入り切りの行の記録が %s" % str(snapshot[2]))

	# 知らない知らせは扱わず false を返す。
	assert(not quiet._bridge_capture("何か知らない", []),
		"知らない知らせを扱ってしまった")

	# invoke は釦を押した扱いと同じ道を通す。
	var bridged_pressed: Array = []
	quiet.add_button("橋渡し用", func() -> void: bridged_pressed.append(true))
	var bridged_button_id: int = quiet._bridge_next_id - 1
	assert(quiet._bridge_capture("invoke", [bridged_button_id]),
		"invoke を扱わなかった")
	assert(bridged_pressed.size() == 1, "invoke で押されない")

	# set_value は対応する受け口を呼ぶ。
	var bridged_toggled: Array = []
	quiet.add_toggle("橋渡し切替", func(value: bool) -> void: bridged_toggled.append(value))
	var toggle_id: int = quiet._bridge_next_id - 1
	assert(quiet._bridge_capture("set_value", [toggle_id, true]),
		"set_value を扱わなかった")
	assert(bridged_toggled == [true], "set_value で切り替わらない: %s" % str(bridged_toggled))

	# 巡回すると、変わった監視値を憶える。
	quiet._bridge_poll_values()
	assert(quiet._bridge_items[toggle_id].last_value == true,
		"巡回しても監視値が更新されない")
	# 変わっていないところをもう一度巡っても落ちない。
	quiet._bridge_poll_values()
	assert(quiet._bridge_items[toggle_id].last_value == true,
		"変わっていないのに監視値が変わった")

	# clear_items() で記録も一緒に消える。次に開いたときに古い id が残らない。
	quiet.clear_items()
	assert(quiet._bridge_items.is_empty(), "clear_items() で橋渡しの記録が残っている")

	# ここから先は板を作らせる。
	ProjectSettings.set_setting("gmorn_debug_menu/build_when_headless", true)
	var menu: CanvasLayer = script.new()
	root.add_child(menu)
	await process_frame
	assert(not menu.is_open(), "はじめから開いている")

	# 開け閉めのたびに知らせが流れる。
	var toggles: Array = []
	menu.panel_toggled.connect(func(opened: bool) -> void: toggles.append(opened))
	menu.open()
	assert(menu.is_open(), "開かない")
	menu.open()
	assert(toggles.size() == 1, "同じ状態で流れている: %d" % toggles.size())
	menu.close()
	assert(not menu.is_open(), "閉じない")
	assert(toggles == [true, false], "知らせの中身が %s" % str(toggles))

	# 押すと呼ばれる。
	var pressed: Array = []
	var button: Button = menu.add_button("押す", func() -> void: pressed.append(true))
	button.pressed.emit()
	assert(pressed.size() == 1, "押しても呼ばれない")

	# 二度押しの釦は、1度目では通さない。
	var erased: Array = []
	var danger: Button = menu.add_confirm_button(
		"削除", func() -> void: erased.append(true), "もう一度押して削除", 3.0)
	danger.pressed.emit()
	assert(erased.is_empty(), "1度目で通ってしまった")
	assert(danger.text == "もう一度押して削除", "構えた文字が %s" % danger.text)
	danger.pressed.emit()
	assert(erased.size() == 1, "2度目で通らない")
	assert(danger.text == "削除", "通した後の文字が %s" % danger.text)

	# 数の行は、決めたときだけ受け口へ渡る。
	var stored := [0.0]
	var spin: SpinBox = menu.add_number("お金",
		func() -> float: return stored[0],
		func(value: float) -> void: stored[0] = value,
		0.0, 1000.0, 1.0)
	spin.value = 500.0
	assert(stored[0] == 0.0, "決める前に渡っている")
	# 「決定」は数の行の3つ目に置いてある。
	var apply := spin.get_parent().get_child(2) as Button
	apply.pressed.emit()
	assert(stored[0] == 500.0, "決めても渡らない: %f" % stored[0])

	await process_frame
	spin.get_line_edit().text = "625"
	assert(stored[0] == 500.0, "入力中に数値が渡った")
	apply.pressed.emit()
	assert(stored[0] == 625.0, "未確定の入力が古い数値で上書きされた")

	# 板を開き直すと、いまの値へ戻る。
	stored[0] = 42.0
	menu.open()
	assert(is_equal_approx(spin.value, 42.0), "開き直しても %f のまま" % spin.value)

	# 選ぶ行は選んだ番号を渡す。
	var chosen := [-1]
	var option: OptionButton = menu.add_option("状況",
		PackedStringArray(["なし", "地雷", "天使"]),
		func(index: int) -> void: chosen[0] = index)
	option.item_selected.emit(2)
	assert(chosen[0] == 2, "選んだ番号が %d" % chosen[0])

	# 状況の一行が書き換わる。
	menu.set_status("試した")
	assert(menu._status_label.text == "試した", "状況が %s" % menu._status_label.text)

	# 開いている間に外で値が変わったら、変えた側から読み直させられる。
	stored[0] = 7.0
	menu.refresh_numbers()
	assert(is_equal_approx(spin.value, 7.0), "読み直しても %f のまま" % spin.value)

	# 構えたまま項目を外しても、待ちが明けたときに落ちない。
	var short_confirm: Button = menu.add_confirm_button(
		"短い確認", func() -> void: pass, "もう一度", 0.2)
	short_confirm.pressed.emit()
	menu.clear_items()
	await create_timer(0.5).timeout

	# 外した後に開き直しても、数の行の読み直しが消えた入力欄を触らない。
	menu.close()
	menu.open()
	assert(menu.is_open(), "開き直せない")

	# 状況の一行は流れる側に入れない。
	var scrolls: Array = []
	for child in menu._status_label.get_parent().get_children():
		if child is ScrollContainer:
			scrolls.append(child)
	assert(scrolls.size() == 1, "流れる場所が %d 個ある" % scrolls.size())
	# 直の親ではなく、流れる側の下にあるかで見る。間に置き場が挟まってもよい。
	assert(_is_under(menu._items, scrolls[0]), "項目が流れる側に入っていない")
	assert(not _is_under(menu._status_label, scrolls[0]), "状況の一行が流れる側に入っている")
	assert(_is_under(menu._builtins, scrolls[0]), "部品が持つ行が流れる側に入っていない")

	# 分類はフォルダーになり、居る場所の中身だけが見える。
	menu.clear_items()
	menu.set_category("勤務/ランク")
	var ranked: Button = menu.add_button("ランク釦", func() -> void: pass)
	menu.set_category("勤務")
	var worked: Label = menu.add_label("勤務の行")
	# 釦は板いっぱいに伸ばさない（横に並べた釦も同じ）。
	var lone: Button = menu.add_button("ひとつ", func() -> void: pass)
	var paired: Button = menu.add_button("並び", func() -> void: pass, "並べる")
	assert(lone.size_flags_horizontal == Control.SIZE_SHRINK_BEGIN and paired.size_flags_horizontal == Control.SIZE_SHRINK_BEGIN,
		"釦を左右に伸ばしている")
	var composed := HBoxContainer.new()
	assert(menu.add_control(composed) == composed, "add_control が渡した部品を返さない")
	menu.set_category("")
	var loose: Label = menu.add_label("分類なし")
	var shown := func(controls: Array) -> Array: return controls.map(func(c: Control) -> bool: return c.is_visible_in_tree())
	assert(shown.call([loose, worked, composed, ranked, menu._builtins]) == [true, false, false, false, true], "トップでフォルダーの中身まで見える")
	var folder := func(name: String) -> Button:
		return menu._items.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == ">  " + name)[0]
	assert(folder.call("勤務").is_visible_in_tree() and not folder.call("ランク").is_visible_in_tree(), "トップに子のフォルダーまで並ぶ")
	folder.call("勤務").pressed.emit()
	assert(shown.call([loose, worked, composed, ranked, menu._builtins]) == [false, true, true, false, false], "潜った先の中身だけにならない")
	folder.call("ランク").pressed.emit()
	assert(shown.call([loose, worked, ranked]) == [false, false, true], "2段目へ潜れない")
	assert(_crumbs(menu._path_bar) == "トップ/勤務/ランク", "パスが %s" % _crumbs(menu._path_bar))
	assert(not _is_under(menu._path_bar, menu._scroll), "パスが中身と一緒に流れる")
	# 足し直しても同じ場所に居る。
	menu.clear_items()
	assert(menu.current_folder().is_empty(), "項目が無いのにフォルダーの中に居る")
	menu.set_category("勤務/ランク")
	ranked = menu.add_button("足し直し", func() -> void: pass)
	menu.set_category("")
	loose = menu.add_label("分類なし")
	assert(ranked.is_visible_in_tree() and not loose.is_visible_in_tree(), "足し直すと居場所が戻る")
	menu._path_bar.get_node("Back").pressed.emit()
	assert(menu.current_folder() == "勤務", "「戻る」で1つ上へ戻らない")
	menu.open_folder("勤務/ランク")
	menu._path_bar.get_node("Crumbs").get_child(0).pressed.emit()
	assert(loose.is_visible_in_tree() and menu._path_bar.get_node("Back").disabled, "パスの先頭を押してもトップへ戻らない")
	menu.clear_items()

	# 書体を指定していなくても釦の見た目は板が決め、書体は既定のまま。
	assert(menu._ui_theme() != null and menu._ui_theme().default_font == null, "指定していないのに書体を変えた")
	assert(menu._ui_theme().get_stylebox("normal", "Button") is StyleBoxFlat
		and menu._ui_theme().get_stylebox("pressed", "Button") is StyleBoxFlat, "釦に板の見た目が無い")

	# 大きさだけでも指定すればテーマができ、板と釦の両方へ付く。
	ProjectSettings.set_setting("gmorn_debug_menu/font_size", 25)
	var themed: CanvasLayer = script.new()
	root.add_child(themed)
	await process_frame
	assert(themed._panel.theme != null, "板へテーマが付いていない")
	assert(themed._button.theme != null, "釦へテーマが付いていない")
	assert(themed._panel.theme.default_font_size == 25,
		"文字の大きさが %d" % themed._panel.theme.default_font_size)
	# 板と釦で同じテーマを使い回す。
	assert(themed._panel.theme == themed._button.theme, "テーマを作り直している")
	ProjectSettings.set_setting("gmorn_debug_menu/font_size", 0)
	# 縁の太さと角の丸みを設定で変えられる。既定は太さ3・丸み16。
	var default_style := themed._panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert(default_style.border_width_left == 3 and default_style.corner_radius_top_left == 16, "縁と角の既定が変わった")
	themed.queue_free()
	ProjectSettings.set_setting("gmorn_debug_menu/panel_border_width", 0)
	ProjectSettings.set_setting("gmorn_debug_menu/panel_corner_radius", 2)
	var flat: CanvasLayer = script.new()
	root.add_child(flat)
	await process_frame
	var flat_style := flat._panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert(flat_style.border_width_left == 0 and flat_style.corner_radius_top_left == 2,
		"縁の太さか角の丸みが設定どおりでない")
	flat.queue_free()
	ProjectSettings.set_setting("gmorn_debug_menu/panel_border_width", 3)
	ProjectSettings.set_setting("gmorn_debug_menu/panel_corner_radius", 16)

	# 読めない置き場を指しても落ちない。既定のままにするだけ。
	ProjectSettings.set_setting("gmorn_debug_menu/font_path", "res://無い書体.otf")
	var broken: CanvasLayer = script.new()
	root.add_child(broken)
	await process_frame
	assert(broken._panel != null, "書体を読めないだけで板が作られなくなった")
	ProjectSettings.set_setting("gmorn_debug_menu/font_path", "")

	# 覚えた倍率は、起動し直しても戻る。
	var store := "user://verify_volume.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store))
	ProjectSettings.set_setting("gmorn_debug_menu/volume_store", store)
	var first: CanvasLayer = script.new()
	root.add_child(first)
	await process_frame
	assert(is_equal_approx(first.volume_multiplier(), 1.0),
		"覚えていないのに等倍でない: %f" % first.volume_multiplier())
	first.set_volume_multiplier(0.4)
	assert(FileAccess.file_exists(store), "しまう先が作られていない")
	var second: CanvasLayer = script.new()
	root.add_child(second)
	await process_frame
	assert(is_equal_approx(second.volume_multiplier(), 0.4),
		"覚えた倍率が戻らない: %f" % second.volume_multiplier())
	# 同じ置き場に並べた他の値を消さない。
	var shared := ConfigFile.new()
	shared.load(store)
	shared.set_value("別の節", "残す", 7)
	shared.save(store)
	second.set_volume_multiplier(0.9)
	var reread := ConfigFile.new()
	reread.load(store)
	assert(int(reread.get_value("別の節", "残す", 0)) == 7, "同じ置き場の他の値を消した")
	# 置き場を空にすれば覚えない。
	ProjectSettings.set_setting("gmorn_debug_menu/volume_store", "")
	var forgetful: CanvasLayer = script.new()
	root.add_child(forgetful)
	await process_frame
	assert(is_equal_approx(forgetful.volume_multiplier(), 1.0),
		"覚えない設定なのに読んだ: %f" % forgetful.volume_multiplier())
	forgetful.set_volume_multiplier(0.2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store))
	first.set_volume_multiplier(1.0)
	second.set_volume_multiplier(1.0)
	forgetful.set_volume_multiplier(1.0)

	# 音量の倍率。板を作らない側でも通る。
	assert(is_equal_approx(quiet.volume_multiplier(), 1.0), "はじめから等倍でない")
	quiet.set_volume_multiplier(0.5)
	assert(is_equal_approx(quiet.volume_multiplier(), 0.5), "倍率が入らない")

	# 等倍のあいだは母線へ何も積まない。
	var bus := AudioServer.get_bus_index("Master")
	var before: int = AudioServer.get_bus_effect_count(bus)
	var untouched: CanvasLayer = script.new()
	root.add_child(untouched)
	await process_frame
	assert(AudioServer.get_bus_effect_count(bus) == before,
		"等倍なのに効果を積んでいる: %d → %d" % [before, AudioServer.get_bus_effect_count(bus)])

	# 倍率を変えたところで初めて積む。母線の音量そのものは触らない。
	var volume_before := AudioServer.get_bus_volume_db(bus)
	untouched.set_volume_multiplier(0.25)
	assert(AudioServer.get_bus_effect_count(bus) == before + 1,
		"倍率を変えても効果を積んでいない")
	assert(is_equal_approx(AudioServer.get_bus_volume_db(bus), volume_before),
		"母線の音量そのものを書き換えている")
	var amp := AudioServer.get_bus_effect(bus, before) as AudioEffectAmplify
	assert(amp != null, "積んだものが増幅でない")
	assert(is_equal_approx(amp.volume_db, linear_to_db(0.25)),
		"掛かった量が %f" % amp.volume_db)
	# 作品が母線の音量を変えても、倍率は掛かったまま残る。
	AudioServer.set_bus_volume_db(bus, volume_before - 6.0)
	assert(is_equal_approx(amp.volume_db, linear_to_db(0.25)),
		"作品が音量を変えたら倍率が消えた")
	AudioServer.set_bus_volume_db(bus, volume_before)
	# 0 倍は無音まで落とす。
	untouched.set_volume_multiplier(0.0)
	assert(amp.volume_db <= -80.0, "0倍で無音になっていない: %f" % amp.volume_db)
	untouched.set_volume_multiplier(1.0)

	# 音量の行は `clear_items()` で消えない。
	assert(menu._builtins != null and menu._builtins.get_child_count() > 0,
		"音量の行が置かれていない")
	var builtin_rows: int = menu._builtins.get_child_count()
	menu.add_button("あとで消す", func() -> void: pass)
	menu.clear_items()
	assert(menu._builtins.get_child_count() == builtin_rows,
		"clear_items() で音量の行まで消えた")

	# つまみの行は、動かしている最中に渡る。
	var slid: Array = []
	var slider: HSlider = menu.add_slider("つまみ",
		func() -> float: return 0.5,
		func(value: float) -> void: slid.append(value), 0.0, 1.0, 0.1)
	assert(is_equal_approx(slider.value, 0.5), "はじめの値が %f" % slider.value)
	slider.value = 0.8
	assert(slid.size() == 1 and is_equal_approx(slid[0], 0.8),
		"動かしても渡らない: %s" % str(slid))

	# どんな行を足しても、板は画面の中に収まる。
	ProjectSettings.set_setting("gmorn_debug_menu/font_size", 0)
	# ヘッドレスの既定 64×64 では何を置いてもはみ出すので、画面の広さを決めてから測る。
	root.size = Vector2i(1280, 720)
	await process_frame
	var view: Vector2 = root.get_visible_rect().size
	assert(view.x >= 1000.0, "画面の広さを決められていない: %s" % view)

	# 広げる側。指定を 100px まで絞って、必ずこの枝に落とす。
	ProjectSettings.set_setting("gmorn_debug_menu/panel_width", 100.0)
	var widened: CanvasLayer = script.new()
	root.add_child(widened)
	await process_frame
	widened.add_button("そこそこ長い行", func() -> void: pass)
	widened.open()
	await process_frame
	var widened_content: float = widened._stack.get_combined_minimum_size().x \
		+ widened._panel_inner_width()
	assert(widened_content > 100.0 and widened_content < view.x - 24.0,
		"検査の前提が崩れている。中身の幅が %.0f（100 と %.0f の間に無い）" % [
			widened_content, view.x - 24.0])
	assert(absf(widened._panel.size.x - widened_content) <= 1.0,
		"中身に合わせて広がっていない: 板 %.0f / 中身 %.0f" % [
			widened._panel.size.x, widened_content])
	widened.queue_free()
	await process_frame
	ProjectSettings.set_setting("gmorn_debug_menu/panel_width", 420.0)

	# 止める側。寄せ方ごとに座標の出し方が違うので4隅すべてで見る。
	for corner: String in ["top_right", "top_left", "bottom_right", "bottom_left"]:
		ProjectSettings.set_setting("gmorn_debug_menu/button_corner", corner)
		var cornered: CanvasLayer = script.new()
		root.add_child(cornered)
		await process_frame
		cornered.add_label("と".repeat(400))
		cornered.add_button("も" + "の".repeat(200), func() -> void: pass)
		cornered.open()
		await process_frame
		# 前提を先に確かめる。字幅は環境で変わるので、足した行が狭いと分岐を通らず素通りする。
		var content: float = cornered._stack.get_combined_minimum_size().x \
			+ cornered._panel_inner_width()
		assert(content > view.x - 24.0,
			"検査の前提が崩れている。足した行の幅が %.0f で、画面（%.0f）に収まってしまう" % [
				content, view.x - 24.0])
		var panel: PanelContainer = cornered._panel
		var rect := Rect2(panel.position, panel.size)
		assert(rect.position.x >= -0.5 and rect.position.y >= -0.5,
			"%s で板が画面の左上より外にある: %s" % [corner, rect])
		assert(rect.end.x <= view.x + 0.5 and rect.end.y <= view.y + 0.5,
			"%s で板が画面の外へ出ている: 右端 %.0f / 下端 %.0f（画面は %s）" % [
				corner, rect.end.x, rect.end.y, view])
		# 入り切らないぶんは流して見せる。
		assert(cornered._scroll.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED,
			"%s で横に流せない。入り切らない行へ届かなくなる" % corner)
		cornered.queue_free()
		await process_frame
	ProjectSettings.set_setting("gmorn_debug_menu/button_corner", "top_right")

	# 中央に出す形。板は画面の真ん中、後ろは幕で覆い、幕か Esc で閉じる。
	ProjectSettings.set_setting("gmorn_debug_menu/modal", true)
	var modal: CanvasLayer = script.new()
	root.add_child(modal)
	await process_frame
	assert(modal._dim != null and not modal._dim.visible, "閉じている間に幕が出ている")
	modal.open()
	await process_frame
	assert(modal._dim.visible, "開いたのに幕が出ない")
	assert(modal._dim.get_index() < modal._button.get_index(), "幕が釦の上に敷かれ、釦で閉じられない")
	var center: Vector2 = modal._panel.position + modal._panel.size * 0.5
	assert(center.distance_to(view * 0.5) <= 1.0,
		"板が中央にない: 中心 %s / 画面の中心 %s" % [center, view * 0.5])
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	modal._unhandled_input(escape)
	assert(not modal.is_open() and not modal._dim.visible, "Esc で閉じない")
	modal.open()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	modal._dim.gui_input.emit(click)
	assert(not modal.is_open(), "幕を押しても閉じない")
	modal.queue_free()
	await process_frame
	ProjectSettings.set_setting("gmorn_debug_menu/modal", false)

	# 開いたまま画面を縮めても収まる。
	var resized: CanvasLayer = script.new()
	root.add_child(resized)
	await process_frame
	resized.add_label("と".repeat(120))
	resized.open()
	await process_frame
	root.size = Vector2i(900, 500)
	await process_frame
	var small_view: Vector2 = root.get_visible_rect().size
	var small_rect := Rect2(resized._panel.position, resized._panel.size)
	assert(small_rect.position.x >= -0.5 and small_rect.position.y >= -0.5,
		"縮めた画面で板が左上より外にある: %s" % small_rect)
	assert(small_rect.end.x <= small_view.x + 0.5 and small_rect.end.y <= small_view.y + 0.5,
		"開いたまま画面を縮めたら板がはみ出した: 右端 %.0f / 下端 %.0f（画面は %s）" % [
			small_rect.end.x, small_rect.end.y, small_view])
	resized.queue_free()
	root.size = Vector2i(1280, 720)
	await process_frame

	# 釦は隠せる。
	menu.set_button_visible(false)
	assert(not menu._button.visible, "隠れない")

	# 次の走に置き土産を残さない。
	_forget_stored_volume()

	# 項目UI（gmorn_debug_menu_debugger_tab.gd）。本物の EditorDebuggerSession は
	# エディタの中でしか作れないので、繋がない側の分岐だけを見る。
	var tab_script: GDScript = load(
		"res://addons/gmorn_debug_menu/gmorn_debug_menu_debugger_tab.gd")
	var tab: VBoxContainer = tab_script.new()
	root.add_child(tab)
	tab.setup()
	assert(tab._status_label.text == "実行中プロセスなし",
		"未接続の表示が %s" % tab._status_label.text)
	tab.handle_message("gmorn_debug_menu:sync", [[
		{"id": 1, "kind": "button", "label": "何か"},
	]])
	assert(tab._list.get_child_count() == 1, "項目が描かれない")
	tab.on_session_stopped()
	assert(tab._list.get_child_count() == 0, "止まっても一覧が残る")
	assert(tab._status_label.text == "実行中プロセスなし",
		"止まっても未接続の表示に戻らない")
	# セッションが無いまま釦を押しても落ちない。
	tab.handle_message("gmorn_debug_menu:sync", [[
		{"id": 2, "kind": "button", "label": "押しても落ちない"},
	]])
	var pressless_button: Button = tab._list.get_child(0).get_node("Actions/Action")
	pressless_button.pressed.emit()
	tab.queue_free()

	# ドックのセクション（gmorn_debug_menu_dock.gd）。`plugin.gd` はエディタでしか動かない。
	var dock_script: GDScript = load(
		"res://addons/gmorn_debug_menu/gmorn_debug_menu_dock.gd")
	var dock: VBoxContainer = dock_script.new()
	root.add_child(dock)
	dock.setup()
	assert(dock.section_ids().is_empty(), "はじめから節がある")

	var section_a := Label.new()
	section_a.text = "節A"
	dock.register_section(&"a", "節A", section_a)
	var section_b := Label.new()
	section_b.text = "節B"
	dock.register_section(&"b", "節B", section_b)
	assert(dock.section_ids() == [&"a", &"b"], "登録した順に並ばない: %s" % str(dock.section_ids()))
	assert(dock.has_section(&"a") and dock.has_section(&"b"), "登録した節が無いと言う")
	assert(_is_under(section_a, dock), "節Aの中身がドックの下に無い")
	assert(_is_under(section_b, dock), "節Bの中身がドックの下に無い")

	# トップはフォルダーだけ。押すとその節だけになり、パスで戻る。
	assert(not section_a.visible and not section_b.visible, "トップで中身まで見える")
	dock._sections[&"a"].folder.pressed.emit()
	assert(section_a.visible and not section_b.visible and not dock._sections[&"b"].folder.visible, "開いた節だけにならない")
	assert(_crumbs(dock._path_bar) == "トップ/節A", "ドックのパスが %s" % _crumbs(dock._path_bar))

	# 中にフォルダーを持つ節は、ドックのパスへつながる。
	var nested: VBoxContainer = tab_script.new()
	nested.setup()
	dock.register_section(&"nested", "実行中", nested)
	dock.open_section(&"nested")
	nested.handle_message("gmorn_debug_menu:sync", [[{"id": 1, "kind": "button", "label": "奥", "category": "勤務/ランク"}]])
	nested.open_folder("勤務/ランク")
	assert(_crumbs(dock._path_bar) == "トップ/実行中/勤務/ランク" and not nested._path_bar.visible, "中のパスがドックの1本につながらない")
	dock._path_bar.get_node("Back").pressed.emit()
	assert(nested.current_folder() == "勤務", "ドックの「戻る」が中のフォルダーへ効かない")
	dock._path_bar.selected.emit(1)
	assert(nested.current_folder().is_empty() and nested.visible, "パスで節の先頭へ戻らない")
	dock._path_bar.get_node("Back").pressed.emit()
	assert(dock.current_section() == &"" and not nested.visible, "節からトップへ戻らない")
	dock.unregister_section(&"nested")
	nested.free()

	# 再生中に隠れる節を開いていたら、その間だけトップを見せる。
	var stopped_only := Label.new()
	dock.register_section(&"stopped", "停止中だけ", stopped_only, true)
	dock.open_section(&"stopped")
	dock.set_playing(true)
	assert(not stopped_only.visible and not dock._sections[&"stopped"].folder.visible and dock._sections[&"a"].folder.visible, "再生中に隠れない")
	dock.set_playing(false)
	assert(stopped_only.visible, "止めても元の節へ戻らない")
	dock.unregister_section(&"stopped")
	assert(dock.current_section() == &"", "外した節に居続ける")
	stopped_only.free()

	# 同じ id で登録し直すと差し替え、並び順は最後尾へ移る。
	var section_a2 := Label.new()
	section_a2.text = "節A差し替え"
	dock.register_section(&"a", "節A差し替え", section_a2)
	assert(dock.section_ids() == [&"b", &"a"], "差し替え後の並びが %s" % str(dock.section_ids()))
	assert(not _is_under(section_a, dock), "差し替えた古い中身が残っている")
	assert(_is_under(section_a2, dock), "差し替えた新しい中身が無い")
	section_a.queue_free()

	# 外すと一覧から消える。渡した Control 自体は消さない。
	dock.unregister_section(&"b")
	assert(dock.section_ids() == [&"a"], "外した後の並びが %s" % str(dock.section_ids()))
	assert(not dock.has_section(&"b"), "外したのに残っていると言う")
	assert(section_b.get_parent() == null, "外した中身がまだ木に居る")
	assert(not section_b.is_queued_for_deletion(), "外しただけで中身を消してしまった")
	section_b.queue_free()

	# 登録していない id を外しても落ちない。
	dock.unregister_section(&"存在しない")
	# パスは幅が無いと折り返すので、実際のドックの幅で測る。
	dock.size = Vector2(320.0, 600.0)
	await process_frame
	var before_height := dock.get_combined_minimum_size().y
	var tall := Control.new()
	tall.custom_minimum_size.y = 3000.0
	dock.register_section(&"tall", "背の高い節", tall)
	dock.open_section(&"tall")
	await process_frame
	assert(dock.get_combined_minimum_size().y <= before_height, "節を開くとドックの最小の高さが伸び、窓を押し広げる")
	dock.queue_free()

	# .tres 駆動のセクション（gmorn_debug_menu_section.gd / _scanner.gd）。
	var scanner_script: GDScript = load(
		"res://addons/gmorn_debug_menu/gmorn_debug_menu_section_scanner.gd")
	var section_dir_path: String = scanner_script.section_dir()
	assert(section_dir_path == "res://assets/debug_sections/",
		"既定の置き場が %s" % section_dir_path)
	# 置いていないプロジェクトでも落ちない。
	assert(scanner_script.scan("res://存在しないフォルダ/").is_empty(),
		"無い置き場でも空にならない")

	var abs_section_dir: String = ProjectSettings.globalize_path(section_dir_path)
	DirAccess.make_dir_recursive_absolute(abs_section_dir)

	# 派生スクリプト。`class_name` は付けず、絶対パスの extends にする。
	var derived := GDScript.new()
	derived.source_code = "extends \"res://addons/gmorn_debug_menu/gmorn_debug_menu_section.gd\"\n" \
		+ "func create_control() -> Control:\n" \
		+ "\tvar label := Label.new()\n" \
		+ "\tlabel.text = \"検証用セクション\"\n" \
		+ "\treturn label\n"
	assert(derived.reload() == OK, "派生スクリプトの読み込みに失敗")
	var derived_path := "res://verify_debug_section.gd"
	assert(ResourceSaver.save(derived, derived_path) == OK, "派生スクリプトを書けない")
	derived = load(derived_path)

	# id を指定しない .tres はファイル名から id を作る。
	var example: Resource = derived.new()
	example.title = "検証用セクション"
	var example_path := section_dir_path.path_join("example.tres")
	assert(ResourceSaver.save(example, example_path) == OK, "tres を書けない")

	# id を指定した .tres はそちらを使う。
	var custom: Resource = derived.new()
	custom.title = "カスタムIDのセクション"
	custom.section_id = &"custom_id"
	var custom_path := section_dir_path.path_join("custom.tres")
	assert(ResourceSaver.save(custom, custom_path) == OK, "section_id 付きの tres を書けない")

	# 継承していない .tres が同じ置き場に混ざっていても無視する。
	var unrelated_path := section_dir_path.path_join("unrelated.tres")
	assert(ResourceSaver.save(Resource.new(), unrelated_path) == OK, "無関係な tres を書けない")

	# ファイル名順に列挙し、継承していない unrelated.tres は数に入らない。
	var scanned: Array[Resource] = scanner_script.scan()
	assert(scanned.size() == 2, "見つけたセクションが %d 件" % scanned.size())
	assert(scanned[0].title == "カスタムIDのセクション" and scanned[1].title == "検証用セクション",
		"見つけた順が %s" % [scanned.map(func(s: Resource) -> String: return s.title)])
	assert(scanner_script.section_id(scanned[0]) == &"custom_id",
		"section_id を指定したときの id が %s" % scanner_script.section_id(scanned[0]))
	assert(scanner_script.section_id(scanned[1]) == &"example",
		"id を指定していないときの既定が %s" % scanner_script.section_id(scanned[1]))

	var control: Control = scanned[1].create_control()
	assert(control is Label and control.text == "検証用セクション", "tres から作った中身が違う")
	control.queue_free()

	# plugin.gd の _register_tres_sections() 相当（ドックへ実際に足す側）。
	var scan_dock_script: GDScript = load(
		"res://addons/gmorn_debug_menu/gmorn_debug_menu_dock.gd")
	var scan_dock: VBoxContainer = scan_dock_script.new()
	root.add_child(scan_dock)
	scan_dock.setup()
	for section: Resource in scanner_script.scan():
		scan_dock.register_section(
			scanner_script.section_id(section), section.title, section.create_control())
	assert(scan_dock.section_ids() == [&"custom_id", &"example"],
		"tres から足したセクションが %s" % str(scan_dock.section_ids()))
	scan_dock.queue_free()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(example_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(custom_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(unrelated_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(derived_path))

	print("知らせ=%s 数=%f 選び=%d" % [str(toggles), stored[0], chosen[0]])
	print("GMORN DEBUG MENU VERIFY: PASS")
	quit(0)

func _crumbs(path_bar: Control) -> String:
	return "".join(path_bar.get_node("Crumbs").get_children().map(func(c: Control) -> String: return c.text))

func _check_restart_section() -> void:
	var section := preload("res://addons/gmorn_debug_menu/gmorn_restart_section.gd").new()
	assert(section.get_script().is_tool(), "再起動のセクションをEditorで実行できない")
	var control := section.create_control()
	assert(control.action.is_valid() and control.action_text == "プロジェクトを開き直す",
		"プロジェクトを開き直す操作が未設定")
	var playing := [false]
	var calls := [0]
	control.is_playing = func() -> bool: return playing[0]
	control.action = func() -> String:
		calls[0] += 1
		return "検証"
	root.add_child(control)
	control.get_node("Action").pressed.emit()
	assert(calls[0] == 1, "停止中の再起動を受け付けない")
	playing[0] = true
	control._process(0.0)
	assert(control.get_node("Action").disabled, "再生中も再起動ボタンを押せる")
	control.get_node("Action").pressed.emit()
	assert(calls[0] == 1, "再生中の再起動を受け付けた")
	control.free()
