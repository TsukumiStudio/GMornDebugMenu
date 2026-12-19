@tool
extends "gmorn_debug_menu_section.gd"

const ACTION := preload("gmorn_debug_menu_stopped_action.tscn")

func create_control() -> Control:
	var control := ACTION.instantiate()
	control.action_text = "プロジェクトを開き直す"
	control.action = func() -> String:
		EditorInterface.restart_editor.call_deferred(true)
		return "変更を保存してEditorを開き直します"
	return control
