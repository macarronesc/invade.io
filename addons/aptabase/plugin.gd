@tool
extends EditorPlugin
## Registers the `Aptabase` autoload singleton when the plugin is enabled.

const AUTOLOAD_NAME := "Aptabase"
const AUTOLOAD_PATH := "res://addons/aptabase/aptabase.gd"


func _enable_plugin() -> void:
	if not ProjectSettings.has_setting("autoload/" + AUTOLOAD_NAME):
		add_autoload_singleton(AUTOLOAD_NAME, AUTOLOAD_PATH)


func _disable_plugin() -> void:
	remove_autoload_singleton(AUTOLOAD_NAME)
