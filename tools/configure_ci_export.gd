extends SceneTree

func _find_preset(presets: ConfigFile, preset_name: String) -> String:
	for section in presets.get_sections():
		if section.begins_with("preset.") and not section.ends_with(".options"):
			if str(presets.get_value(section, "name", "")) == preset_name:
				return section
	return ""

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var candidate := args.has("--size-candidate")
	if candidate and args.has("--production"):
		push_error("Size candidates cannot be production exports")
		quit(1)
		return
	var presets := ConfigFile.new()
	var load_err := presets.load("res://export_presets.cfg")
	if load_err != OK:
		push_error("Failed to load res://export_presets.cfg (error %d)" % load_err)
		quit(1)
		return
	var ios_preset := _find_preset(presets, "iOS")
	var android_preset := _find_preset(presets, "Android")
	var aab_preset := _find_preset(presets, "Android AAB")
	if ios_preset == "" or android_preset == "" or aab_preset == "":
		push_error("Missing expected export preset(s) in export_presets.cfg")
		quit(1)
		return
	# Disposable-key candidates must not replace store installs or existing Debug saves.
	var test_package := "macarronesc.invadeio.size" if candidate else "macarronesc.invadeio.debug"
	presets.set_value(android_preset + ".options", "package/unique_name", test_package)
	for preset in [ios_preset, android_preset]:
		presets.set_value(preset, "custom_features", "size_candidate" if candidate else "")
	if not args.has("--production"):
		presets.set_value(ios_preset + ".options", "application/bundle_identifier", test_package)
	# Only the isolated signing job ever receives the production upload key.
	presets.set_value(aab_preset + ".options", "package/signed", false)
	var save_err := presets.save("res://export_presets.cfg")
	if save_err != OK:
		push_error("Failed to save res://export_presets.cfg (error %d)" % save_err)
		quit(1)
		return
	quit()
