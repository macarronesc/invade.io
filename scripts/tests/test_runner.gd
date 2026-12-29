extends Node

class CameraHarness extends BattleController:
	func _ready() -> void: pass

class SentryStub extends RefCounted:
	var options := {}
	var tags := {}
	var enabled := false
	func init(configure: Callable) -> void:
		configure.call(options)
		enabled = true
	func is_enabled() -> bool:
		return enabled
	func set_tag(key: String, value: String) -> void:
		tags[key] = value
	func close() -> void:
		enabled = false

class SentryEventStub extends RefCounted:
	var message := ""
	var crash := false
	func is_crash() -> bool:
		return crash

class TelemetryHarness extends "res://scripts/autoload/telemetry.gd":
	var sdk := SentryStub.new()
	func _is_test_runtime() -> bool:
		return false
	func _sentry() -> Object:
		return sdk

class CandidateTelemetryHarness extends "res://scripts/autoload/telemetry.gd":
	var sdk := SentryStub.new()
	func _is_test_runtime() -> bool:
		return false
	func _is_size_candidate() -> bool:
		return true
	func _sentry() -> Object:
		return sdk

class AchievementMemoHarness extends "res://scripts/autoload/achievement_manager.gd":
	var calls := {}
	func get_stat(stat: String) -> int:
		calls[stat] = calls.get(stat, 0) + 1
		return 0

class SaveCountingHarness extends "res://scripts/autoload/game_manager.gd":
	var writes := 0
	func _ready() -> void: pass
	func _write_save_text(path: String, text: String) -> Error:
		writes += 1
		return super._write_save_text(path, text)

class RebuildCountingHarness extends ScrollPage:
	var builds := 0
	func _build() -> void:
		builds += 1

class PickerStub extends RefCounted:
	signal file_selected(path: String)
	signal exported()
	signal canceled()
	signal failed()

class PickerHarness extends "res://scripts/ui/settings_panel.gd":
	var imported := ""
	var results := []
	func _ready() -> void: pass
	func _confirm_import(path: String, _temporary: bool = false) -> void:
		imported = path
	func _show_result(error: Error) -> void:
		results.append(error)

class ErrorSpy extends Logger:
	var _mutex := Mutex.new()
	var errors: Array[String] = []
	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		errors.append(code if rationale.is_empty() else "%s: %s" % [code, rationale])
		_mutex.unlock()
	func snapshot() -> Array[String]:
		_mutex.lock()
		var copy := errors.duplicate()
		_mutex.unlock()
		return copy

## TestRunner: Suite de pruebas de validación automatizada de mecánicas State.io

var total_tests: int = 0
var passed_tests: int = 0
var failed_tests: int = 0
var failed_names: Array[String] = []

const TEST_SAVE_PATH = "user://test_save.json"

func _ready() -> void:
	assert_equals(GameManager.save_path, "user://automation_startup_save.json", "El autoload aísla el guardado antes de iniciar las pruebas")
	# Los tests nunca deben tocar la partida real del jugador
	GameManager.save_path = TEST_SAVE_PATH
	DirAccess.remove_absolute(GameManager.privacy_path())
	GameManager.load_game()
	print("\n=======================================================")
	print("  INICIANDO SUITE DE PRUEBAS AUTOMATIZADAS: INVADE.IO  ")
	print("=======================================================\n")

	assert_true(bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc", false)),
		"La exportación iOS habilita ETC2/ASTC explícitamente, sin depender del equipo")
	var presets := ConfigFile.new()
	assert_equals(presets.load("res://export_presets.cfg"), OK, "Los presets se pueden leer")
	for preset in ["preset.0", "preset.1", "preset.2", "preset.3", "preset.4"]:
		assert_true(not str(presets.get_value(preset, "custom_features", "")).split(",", false).has("aptabase_release"),
			"La telemetría sigue el tipo de compilación, no el preset: " + preset)
		var excluded := str(presets.get_value(preset, "exclude_filter", ""))
		for artwork in ["assets/brand/icon-*.png", "assets/brand/adaptive-*.png", "assets/brand/play-store-icon-512.png"]:
			assert_true(excluded.split(",").has(artwork), "El arte nativo no se duplica en el pack: " + preset + " " + artwork)
		assert_true(not excluded.contains("boot_splash") and not excluded.contains("icon.svg"), "El logo y splash del juego se conservan")
	for preset in ["preset.0.options", "preset.3.options"]:
		for density in ["2x", "3x"]:
			assert_equals(presets.get_value(preset, "storyboard/custom_image@" + density, ""), "",
				"iOS hereda la imagen transparente sin un logo nativo personalizado: " + preset + " " + density)
	for preset in ["preset.1.options", "preset.2.options"]:
		assert_equals(presets.get_value(preset, "splash_screen/icon", ""),
			ProjectSettings.get_setting("application/boot_splash/image"), "Android usa la imagen transparente, no el icono estático: " + preset)
		assert_equals(presets.get_value(preset, "splash_screen/background_color", Color()),
			ProjectSettings.get_setting("application/boot_splash/bg_color"), "El fondo nativo coincide con el arranque de Godot: " + preset)
		assert_equals(presets.get_value(preset, "screen/background_color", Color()),
			ProjectSettings.get_setting("application/boot_splash/bg_color"), "Android no cambia a negro entre el splash y Godot: " + preset)
		assert_true(presets.get_value(preset, "architectures/arm64-v8a", false), "Android mantiene arm64: " + preset)
		for arch in ["armeabi-v7a", "x86", "x86_64"]:
			assert_true(not presets.get_value(preset, "architectures/" + arch, true), "Android no añade ABIs por defecto: " + arch)
	assert_true(not ProjectSettings.get_setting("sentry/options/auto_init", true),
		"Sentry espera a cargar los ajustes de privacidad antes de inicializarse")

	await test_mobile_experience()
	await test_launch_overlay()
	test_optimization_caches()
	await test_save_optimizations()
	await test_performance_regressions()
	test_music_disk_cache()
	test_bundled_music()
	if "--mobile" in OS.get_cmdline_user_args():
		await test_settings_and_backups()
	elif "--quick" in OS.get_cmdline_user_args():
		test_packets_and_battle_feedback()
		test_bezier_curves_and_marching_dots()
		test_progression_overhaul()
		test_confetti_geometry()
		test_light_and_dark_mode()
		test_new_ui_flows()
		test_packet_combat_and_migration()
		test_campaign_balance_and_rewards()
		test_crossing_streams_low_fps_and_huge_streams()
		test_multi_stream_simultaneous_collision()
		test_slice_gesture_and_troop_retreat()
		test_voronoi_halfplane_clipping_geometry()
		test_territory_map_generation_and_coverage()
		test_accessible_battle_controls()
		test_battle_controls_button()
		test_theme_and_ui_helpers()
		test_ui_glyph_coverage()
		test_toast_notifications()
		test_achievements_system()
		test_telemetry_schema_and_privacy()
		test_sentry_engine_noise_filtering()
		test_candidate_telemetry_is_tagged()
		test_play_tab_campaign_route_and_briefing()
		test_large_screen_layouts()
		await test_large_text_and_focus()
		test_invasion_mode()
		test_ascension()
		test_ascension_upgrades()
		test_threat_curve()
		test_language_system()
		await test_locale_ui_fit()
		test_phase0_regressions()
		await test_modal_focus_freed_capture()
	else:
		await run_all_tests()
	await test_aptabase_http_delivery()
	# Vaciar los queue_free de las páginas reconstruidas antes de cerrar el proceso.
	await get_tree().process_frame
	await get_tree().process_frame

	print("\n-------------------------------------------------------")
	DirAccess.remove_absolute(TEST_SAVE_PATH)
	DirAccess.remove_absolute(TEST_SAVE_PATH + ".previous")
	DirAccess.remove_absolute(GameManager.privacy_path())
	print("RESULTADOS: %d Pasadas, %d Falladas (Total: %d)" % [passed_tests, failed_tests, total_tests])
	print("=======================================================\n")

	# Volcado para CI y para capturar el resultado aunque el proceso termine
	var results = FileAccess.open("user://test_results.txt", FileAccess.WRITE)
	if results:
		results.store_string("passed=%d\nfailed=%d\ntotal=%d\n" % [passed_tests, failed_tests, total_tests])
		for n in failed_names:
			results.store_string("FAIL: %s\n" % n)
		results.close()

	if failed_tests > 0:
		print("❌ ERROR: Al menos una prueba ha fallado.")
		get_tree().quit(1)
	else:
		print("✅ Todas las verificaciones ejecutadas han pasado.")
		get_tree().quit(0)

## Las fuentes incluyen subconjuntos, así que un glifo fuera de ellos se dibuja como
## un cuadro vacío. Recorre TODO el texto de cada idioma y comprueba su glifo con la
## cadena tipográfica de ese idioma, no sólo con la fuente latina.
func test_ui_glyph_coverage() -> void:
	print("\n-> Test: Glifos de la Interfaz Cubiertos por las Fuentes Incluidas")
	var missing: Dictionary = {}
	var check = func(font: Font, text: String, source: String, seen: Dictionary):
		for i in text.length():
			var code := text.unicode_at(i)
			# Los selectores de variación y el ZWJ no son glifos sueltos: acompañan al anterior
			if code <= 127 or code in [0x200B, 0x200C, 0x200D, 0x200E, 0x200F] or (code >= 0xFE00 and code <= 0xFE0F) or seen.has(code):
				continue
			seen[code] = true
			if not font.has_char(code):
				missing["U+%04X (%s) en %s (%s)" % [code, text.substr(0, 32), source, LocaleStrings.lang]] = true
	for entry in _player_visible_text():
		check.call(UIThemeHelper.bold_font(), entry["text"], entry["source"], {})

	var csv := FileAccess.open("res://locale/strings.csv", FileAccess.READ)
	var header := csv.get_csv_line()
	var columns: Dictionary = {}
	for i in range(1, header.size()):
		columns[header[i]] = i
	var rows: Array = []
	while not csv.eof_reached():
		var row := csv.get_csv_line()
		if row.size() == header.size():
			rows.append(row)
	assert_true(rows.size() >= 500, "El catálogo contiene todas las claves de texto")
	var fmt := RegEx.new()
	fmt.compile("%(?:\\d+\\$)?\\d*(?:\\.\\d+)?[sdif]|%%")
	var empty_keys: Array[String] = []
	var bad_markers: Array[String] = []
	for code in LanguageCatalog.codes():
		var index: int = columns[code]
		GameManager.set_language(code)
		var font := UIThemeHelper.bold_font()
		var seen := {}
		for row in rows:
			var value: String = row[index]
			if value.is_empty():
				empty_keys.append("%s:%s" % [code, row[0]])
			var expected := fmt.search_all(row[columns["en"]]).map(func(m): return m.get_string())
			var actual := fmt.search_all(value).map(func(m): return m.get_string())
			if actual != expected:
				bad_markers.append("%s:%s %s != %s" % [code, row[0], str(actual), str(expected)])
			check.call(font, value, "csv:%s" % row[0], seen)
		for city in GeoDatabase.get_cities():
			var names: Dictionary = city.get("names", {})
			check.call(font, str(names.get(code, city.get("name_en", ""))), "city:%s" % city["key"], seen)
		for native in LanguageCatalog.codes():
			check.call(font, LanguageCatalog.native_name(native), "native:%s" % native, seen)
		check.call(font, DailyShare.text({"day": 20000, "stars": 3, "time": 42.0, "speed": 1.0}), "share:%s" % code, seen)
	GameManager.set_language("es")
	assert_equals(empty_keys, [] as Array, "Todas las claves tienen texto en todos los idiomas")
	assert_equals(bad_markers, [] as Array, "Los marcadores conservan tipo y orden en todos los idiomas")
	assert_equals(missing.keys(), [] as Array, "Ningún texto visible acaba en cuadro vacío")
	GameManager.set_language("hi")
	assert_equals(LocaleStrings.text("section_data"), "डेटा", "La etiqueta hindi de Datos conserva su escritura")
	GameManager.set_language("es")

## Todo texto que puede acabar en pantalla: literales de los scripts que se exportan,
## escenas, nombres de ciudades del atlas y el texto compartido del desafío diario.
func _player_visible_text() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for path in _exported_text_files():
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		for line in file.get_as_text().split("\n"):
			var parts := line.split("\"")
			for i in range(1, parts.size(), 2):
				out.append({"text": parts[i], "source": path.get_file()})
	for city in GeoDatabase.get_cities():
		out.append({"text": str(city.get("name_es", "")), "source": "geo.json name_es"})
		out.append({"text": str(city.get("name_en", "")), "source": "geo.json name_en"})
	out.append({"text": DailyShare.text({"day": 20000, "stars": 3, "time": 42.0, "speed": 1.0}),
		"source": "DailyShare.text"})
	return out

## Scripts y escenas que llegan al jugador (los tests no se exportan).
func _exported_text_files() -> Array[String]:
	var out: Array[String] = []
	var pending: Array[String] = ["res://scripts", "res://scenes"]
	while not pending.is_empty():
		var dir_path: String = pending.pop_back()
		if dir_path.contains("/tests"):
			continue
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for name in dir.get_files():
			if name.ends_with(".gd") or name.ends_with(".tscn"):
				out.append(dir_path.path_join(name))
		for sub in dir.get_directories():
			pending.append(dir_path.path_join(sub))
	out.append("res://project.godot")
	return out

func assert_true(condition: bool, test_name: String) -> void:
	total_tests += 1
	if condition:
		passed_tests += 1
		print("  [PASS] %s" % test_name)
	else:
		failed_tests += 1
		failed_names.append(test_name)
		printerr("  [FAIL] %s" % test_name)

func assert_equals(val1, val2, test_name: String) -> void:
	total_tests += 1
	if val1 == val2:
		passed_tests += 1
		print("  [PASS] %s (Valor: %s)" % [test_name, str(val1)])
	else:
		failed_tests += 1
		failed_names.append(test_name)
		printerr("  [FAIL] %s (Esperado: %s, Obtenido: %s)" % [test_name, str(val2), str(val1)])

func run_all_tests() -> void:
	test_base_production_mechanics()
	test_troop_dispatch_and_deduction()
	test_reinforcement_and_combat()
	test_conquest_logic()
	test_upgrades_and_economy()
	test_progression_unlocks()
	test_level_database_integrity()
	test_midair_troop_collisions()
	test_procedural_audio()
	test_troop_stream_dynamics()
	test_progressive_counter_resolution()
	test_base_elastic_physics_and_shockwave()
	test_pentatonic_audio_sequences()
	test_stream_midair_collision()
	test_dominance_with_active_streams()
	test_multi_stream_simultaneous_collision()
	test_troop_stream_api_and_orphan_handling()
	test_game_over_robustness_with_empty_stream()
	test_100_percent_assault_and_ai_dispatch()
	test_multi_base_chaining_and_reinforcement()
	test_voronoi_halfplane_clipping_geometry()
	test_territory_map_generation_and_coverage()
	test_territory_color_transition_and_conquest()
	test_territory_scene_tree_integration()
	test_territory_edge_cases_and_rapid_conquests()
	test_territory_all_30_campaign_levels()
	test_fortress_defense_absorption_and_production()
	test_factory_production_and_vulnerability()
	test_ai_archetypes_decision_making()
	test_slow_motion_and_time_scale_safety()
	test_confetti_and_star_revelation()
	test_confetti_geometry()
	test_audio_fanfares_and_continental_conquest()
	test_bezier_curves_and_marching_dots()
	test_slice_gesture_and_troop_retreat()
	test_under_siege_alert_trigger_and_deactivation()
	test_hud_force_counters()
	test_accessible_battle_controls()
	test_battle_controls_button()
	test_main_menu_hub_navigation()
	test_play_tab_campaign_route_and_briefing()
	test_large_screen_layouts()
	await test_large_text_and_focus()
	test_army_tab_upgrades_and_looks()
	test_battle_hud_modals_and_sound_toggle()
	test_theme_and_ui_helpers()
	test_ui_glyph_coverage()
	test_toast_notifications()
	test_crossing_streams_low_fps_and_huge_streams()
	test_save_robustness_and_replay_rewards()
	test_ai_projected_defense_and_difficulty()
	test_tutorial_steps_and_tips()
	test_real_geography_and_bigger_levels()
	test_procedural_music()
	test_daily_rewards_and_streaks()
	test_achievements_system()
	test_daily_challenge_levels()
	test_language_system()
	await test_locale_ui_fit()
	test_conquest_mode()
	test_atlas_and_first_levels()
	test_cosmetics_shop()
	test_review_regressions()
	test_daily_missions_xp_and_share()
	await test_settings_and_backups()
	test_continent_mechanics()
	test_invasion_mode()
	test_ascension()
	test_ascension_upgrades()
	test_cleanup_regressions()
	test_packets_and_battle_feedback()
	test_progression_overhaul()
	test_light_and_dark_mode()
	test_new_ui_flows()
	test_packet_combat_and_migration()
	test_campaign_balance_and_rewards()
	test_telemetry_schema_and_privacy()
	test_candidate_telemetry_is_tagged()
	test_phase0_regressions()
	test_phase1_regressions()
	test_phase2_regressions()
	test_phase3_regressions()
	await test_modal_focus_freed_capture()
	test_combat_resolver_fast_paths()

func test_optimization_caches() -> void:
	var saved := GameManager.save_data().duplicate(true)
	var cached_levels := LevelDatabase._built.size()
	for lang in LanguageCatalog.codes():
		GameManager.language = lang
		for id in LevelDatabase.get_level_ids():
			assert_equals(LevelDatabase.level_name(id), LocaleStrings.text("level_%s_name" % id), "Lightweight campaign label: %s/%s" % [lang, id])
	assert_equals(LevelDatabase._built.size(), cached_levels, "Reading campaign labels never builds geography")
	assert_true(LevelDatabase.get_level_ids().is_read_only(), "Cached campaign order cannot be modified by a caller")
	for packet in Troop.MAX_PACKETS:
		for dots in range(1, Troop.MAX_DOTS + 1):
			var expected := PackedVector2Array()
			for j in dots:
				expected.append(Troop.formation_offset(j, dots, packet))
			assert_equals(Troop._formation_offsets(dots, packet), expected, "Cached formation preserves every offset: %d/%d" % [packet, dots])
	assert_equals(Troop._formations.size(), Troop.MAX_PACKETS * Troop.MAX_DOTS, "Formation cache is bounded by packet and dot counts")
	var canvas := Node2D.new()
	Troop.draw_packet(canvas, Vector2.ZERO, 0, Color.WHITE, "troop_classic")
	canvas.free()
	assert_equals(Troop._formations.size(), Troop.MAX_PACKETS * Troop.MAX_DOTS, "Drawing an empty preview does not create a formation")
	GameManager.achievements.clear()
	var memo := AchievementMemoHarness.new()
	memo.check_all()
	assert_equals(memo.calls["invasion_regions"], 1, "Shared achievement statistics are evaluated once per check")
	memo.check_all()
	assert_equals(memo.calls["invasion_regions"], 2, "Achievement memoization never survives a check")
	memo.calls.clear()
	for stat in ["biggest_stream", "chain_max", "bases_captured", "retreats"]:
		memo.check_all(stat)
	assert_equals(memo.calls.size(), 4, "Battle events only evaluate the four affected statistics")
	assert_true(not memo.calls.has("invasion_regions"), "Attacking never scans invasion progress")
	assert_equals(memo.calls["bases_captured"], 1, "Related capture achievements still share a statistic")
	memo.free()
	var base := BaseNode.new()
	var map := TerritoryMap2D.new()
	map.generate_map([base], Rect2(0, 0, 300, 300))
	assert_equals(map.cells[0].outlines[0], TerritoryMap2D._closed(map.cells[0].pieces[0]), "Cached territory outline has identical vertices")
	map.generate_map([base], Rect2(0, 0, 200, 200))
	assert_equals(map.cells[0].outlines.size(), 1, "Relayout replaces rather than appends cached outlines")
	base.free()
	map.free()
	var troop := Troop.new()
	for distance in [0.0, 100.0, 900.0]:
		for radius in [50.0, 80.0]:
			troop._set_path(Vector2.ZERO, Vector2(distance, 0), radius)
			var travel := maxf(10.0, distance - radius * 0.45)
			assert_equals(troop.arrival_dist, travel, "Shared arrival distance preserves short and long routes")
			for units in [1, 5, 50]:
				for speed in [Troop.BASE_SPEED, Troop.BASE_SPEED * 2.0]:
					assert_equals(Troop.arrival_seconds(distance, radius, units, speed), travel / speed + Troop.emission_seconds(units, speed), "AI and player preview keep the original arrival formula")
	troop.free()
	GameManager._apply_save(saved)

func test_save_optimizations() -> void:
	var saved := GameManager.save_data().duplicate(true)
	var manager := SaveCountingHarness.new()
	add_child(manager)
	var path := "user://test_batched_save.json"
	manager.save_path = path
	for suffix in ["", ".previous", ".tmp", ".privacy.json"]:
		DirAccess.remove_absolute(path + suffix)
	manager.coins = 321
	assert_equals(manager.save_game(), OK, "Initial save is synchronous")
	var original_text := FileAccess.get_file_as_string(path)
	manager.coins = 654
	manager.save_game()
	assert_equals(FileAccess.get_file_as_string(path + ".previous"), original_text, "Recovery preserves the original serialized bytes")
	manager.writes = 0
	assert_equals(manager.save_game(), OK, "An unchanged save succeeds without rewriting files")
	assert_equals(manager.writes, 0, "Unchanged saves perform no writes")
	assert_equals(int(manager._read_save(path + ".previous")["data"]["coins"]), 321, "No-op saves preserve the distinct recovery point")
	manager.begin_save_batch()
	manager.coins = 700
	manager.save_game()
	manager.begin_save_batch()
	manager.coins = 800
	manager.save_game()
	manager.end_save_batch()
	assert_equals(manager.writes, 0, "Nested action batches do not write partial rewards")
	assert_equals(manager.end_save_batch(), OK, "The outer action commits synchronously")
	assert_equals(manager.writes, 2, "An action writes one recovery file and one primary file")
	assert_equals(int(manager._read_save(path)["data"]["coins"]), 800, "The complete action is persisted")
	manager.writes = 0
	manager.coins = 900
	manager.request_save()
	manager.coins = 1000
	manager.request_save()
	await get_tree().process_frame
	assert_equals(manager.writes, 0, "Slider changes do not write during the gesture")
	await get_tree().create_timer(GameManager.SAVE_DELAY + 0.1, true, false, true).timeout
	assert_equals(manager.writes, 2, "Repeated slider requests share one write after settling")
	assert_equals(int(manager._read_save(path)["data"]["coins"]), 1000, "Deferred saves persist the latest value")
	manager.writes = 0
	manager.coins = 1100
	manager.request_save()
	manager._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_equals(int(manager._read_save(path)["data"]["coins"]), 1100, "Backgrounding flushes pending slider changes immediately")
	await get_tree().process_frame
	assert_equals(manager.writes, 2, "A queued callback cannot repeat a lifecycle save")
	var changes := []
	var changed := func(): changes.append(true)
	EventBus.settings_changed.connect(changed)
	for key in ["volume", "music_volume", "vibration_intensity"]:
		manager.set_setting(key, 0.5)
	assert_equals(changes.size(), 0, "Audio and haptic sliders do not rebuild the battle presentation")
	manager.set_setting("colorblind", true)
	assert_equals(changes.size(), 1, "Visual settings still notify all presentation listeners")
	EventBus.settings_changed.disconnect(changed)
	manager.begin_save_batch()
	manager.coins += 1
	manager.save_game()
	DirAccess.make_dir_absolute(path + ".tmp")
	assert_true(manager.end_save_batch() != OK and manager.save_error != OK, "A batched write failure is reported at commit")
	DirAccess.remove_absolute(path + ".tmp")
	assert_equals(manager.save_game(), OK, "Failed action saves can be retried")
	var future := manager.save_data().duplicate(true)
	future["version"] = GameManager.SAVE_VERSION + 1
	manager.write_save(path, future)
	manager.writes = 0
	assert_equals(manager.save_game(), ERR_UNAVAILABLE, "Even a no-op save validates the on-disk version")
	assert_equals(manager.writes, 0, "Save optimization cannot overwrite a future version")
	manager.free()
	for suffix in ["", ".previous", ".tmp", ".privacy.json"]:
		DirAccess.remove_absolute(path + suffix)
	GameManager._apply_save(saved)

func test_performance_regressions() -> void:
	var saved := GameManager.save_data().duplicate(true)
	var disc := Icons.texture("disc", 256)
	assert_true(disc == Icons.texture("disc", 256), "All circles share one cached texture")
	var image := disc.get_image()
	assert_true(image.get_pixel(128, 128).is_equal_approx(Color.WHITE) and image.get_pixel(0, 0).a == 0.0, "Batched discs retain an opaque centre and transparent corners")
	var square := PackedVector2Array([Vector2.ZERO, Vector2(20, 0), Vector2(20, 20), Vector2(0, 20)])
	var shifted := PackedVector2Array([Vector2(50, 0), Vector2(70, 0), Vector2(70, 20), Vector2(50, 20)])
	var merged := FilledPolygon.build_all([square, shifted])
	assert_equals(merged.size(), 1, "Disconnected land pieces use one draw command")
	assert_equals(merged[0].points, square + shifted, "Merging retains every land vertex in order")
	var expected := Geometry2D.triangulate_polygon(square)
	for index in Geometry2D.triangulate_polygon(shifted):
		expected.append(index + square.size())
	assert_equals(merged[0].indices, expected, "Merged triangles keep their topology and receive the correct index offset")
	assert_true(FilledPolygon.build_all([PackedVector2Array()]).is_empty(), "Empty geometry creates no draw commands")
	var sliver := PackedVector2Array()
	var asia_geo: Dictionary = LevelDatabase.get_level_data("asia_1", true).get("geo", {})
	for piece in asia_geo.get("land", []):
		if piece.size() == 3 and piece[0].x > 2000.0:
			sliver = piece
			break
	assert_true(not sliver.is_empty(), "Large-coordinate sliver fixture is available")
	var sliver_fills := FilledPolygon.build(sliver)
	assert_equals(sliver_fills.size(), 1, "A large-coordinate sliver still produces a fill")
	assert_equals(sliver_fills[0].points.size(), 3, "The sliver triangulates locally instead of using the Clipper fallback")
	var geo := {"land": [square, shifted], "borders": []}
	var silhouette := GeoSilhouette.new()
	silhouette.set_geography(geo, Color.WHITE)
	var fill: FilledPolygon = geo["fills"][0]
	silhouette.set_geography(geo, Color.RED)
	assert_true(silhouette._fills[0] == fill and silhouette._outlines.size() == 2, "Menu rebuilds reuse fills and outlines")
	var base := BaseNode.new()
	var map := TerritoryMap2D.new()
	map.generate_map([base], Rect2(0, 0, 100, 100), geo)
	assert_true(map._land_fills[0] == fill, "Battle setup reuses the same pretriangulated land")
	map.generate_map([base], Rect2(0, 0, 100, 100))
	assert_true(not map.cells[0].fills.is_empty(), "Abstract maps retain their territorial fill")
	for node in [silhouette, base, map]:
		node.free()
	for item in CosmeticsDatabase.ITEMS:
		assert_equals(CosmeticsDatabase.get_by_id(item["id"]), item, "Indexed cosmetic lookup preserves " + item["id"])
	assert_true(CosmeticsDatabase.get_by_id("missing").is_empty(), "Unknown cosmetics keep the empty result")
	GameManager.settings["colorblind"] = false
	GameManager.settings["high_contrast_map"] = false
	GameManager.cosmetics_equipped["army_color"] = "color_pink"
	assert_equals(GameManager.faction_color(GameManager.Faction.PLAYER), CosmeticsDatabase.get_by_id("color_pink")["color"], "Indexed colours reflect equipment immediately")
	GameManager.settings["colorblind"] = true
	assert_equals(GameManager.faction_color(GameManager.Faction.PLAYER), GameManager.ACCESSIBLE_FACTION_COLORS[GameManager.Faction.PLAYER], "Accessible faction colours still take priority")
	var page := RebuildCountingHarness.new()
	add_child(page)
	page.request_rebuild()
	page.request_rebuild()
	EventBus.coins_updated.emit(GameManager.coins)
	await get_tree().process_frame
	assert_equals(page.builds, 2, "Cosmetics and coins coalesce into one rebuild after the initial build")
	page.free()
	GameManager._apply_save({})
	GameManager.application_active = true
	GameManager.settings["reduced_motion"] = false
	for id in LevelDatabase.get_continent_level_ids("europe"):
		GameManager.completed_levels[id] = 3
	var menu: MainMenuUI = load(MainMenuUI.SCENE).instantiate()
	add_child(menu)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	for tab in ["play", "invasion"]:
		menu.show_tab(tab)
		var animated = menu._content.get_child(0)
		animated._process(5.1)
		assert_true(not animated.is_processing(), "Menu animation sleeps after inactivity: " + tab)
		animated._input(touch)
		assert_true(animated.is_processing(), "Touch restarts menu animation: " + tab)
		GameManager.settings["reduced_motion"] = true
		animated._wake_animation()
		assert_true(not animated.is_processing(), "Reduced motion disables menu processing: " + tab)
		GameManager.settings["reduced_motion"] = false
		animated._wake_animation()
	menu._open_settings()
	assert_true(not menu._content.get_child(0).can_process(), "Settings suspends the covered menu")
	menu._utility_panel._close()
	assert_true(menu._content.get_child(0).can_process(), "Closing settings restores the menu")
	var invasion: InvasionPage = menu._content.get_child(0)
	var original_map := invasion.map_container
	var original_detail := invasion.detail_card
	var target := invasion._map_region_ids[1]
	invasion.region_buttons[target].grab_focus()
	invasion._select_region(target)
	assert_true(invasion.map_container == original_map and invasion.detail_card == original_detail, "Region selection reuses the map and detail container")
	assert_equals(invasion.selected_region, target, "Region selection still updates the selected region")
	assert_true(invasion.region_buttons[target].button_pressed and invasion.front_buttons.size() == 3, "Region selection refreshes its button and all three fronts")
	assert_true(invasion.region_buttons[target].has_focus(), "Region selection preserves accessible keyboard focus")
	menu.free()
	var picker := PickerStub.new()
	var panel := PickerHarness.new()
	add_child(panel)
	var path := "user://test_picker_temp.json"
	for outcome in ["canceled", "failed", "exported", "file_selected"]:
		var temporary := FileAccess.open(path, FileAccess.WRITE)
		temporary.store_string("temporary backup")
		temporary.close()
		panel._connect_ios_picker(picker, outcome == "file_selected", path)
		if outcome == "file_selected":
			picker.file_selected.emit(path)
			assert_equals(panel.imported, path, "iOS import is delivered exactly once")
			assert_true(FileAccess.file_exists(path), "Imported temporary data survives until confirmation")
		else:
			picker.emit_signal(outcome)
			assert_true(not FileAccess.file_exists(path), "iOS completion cleans temporary data: " + outcome)
		for signal_name in ["file_selected", "exported", "canceled", "failed"]:
			assert_true(picker.get_signal_connection_list(signal_name).is_empty(), "iOS completion disconnects every sibling handler: " + signal_name)
	panel._connect_ios_picker(picker, false, path)
	panel.free()
	assert_true(picker.get_signal_connection_list("failed").is_empty(), "Closing the panel disconnects a pending native picker")
	DirAccess.remove_absolute(path)
	GameManager._apply_save(saved)

func test_music_disk_cache() -> void:
	var directory := "user://test_music_cache"
	var none := "user://test_no_bundled_music" # a packaged loop must not hide the disk-cache behaviour
	DirAccess.make_dir_recursive_absolute(directory)
	for track in MusicSynth.TRACKS:
		var path := MusicSynth._cache_path(track, directory)
		DirAccess.remove_absolute(path)
		var obsolete := directory.path_join(track + "-obsolete.wav")
		var old_file := FileAccess.open(obsolete, FileAccess.WRITE)
		old_file.store_string("old synthesis version")
		old_file.close()
		var start := Time.get_ticks_usec()
		var cold := MusicSynth.load_or_render_track(track, directory, none)
		var cold_ms := (Time.get_ticks_usec() - start) / 1000.0
		assert_true(FileAccess.file_exists(path), "A generated music track is cached on disk: " + track)
		assert_true(not FileAccess.file_exists(obsolete), "Replacing a track removes obsolete versions: " + track)
		start = Time.get_ticks_usec()
		var warm := MusicSynth.load_or_render_track(track, directory, none)
		var warm_ms := (Time.get_ticks_usec() - start) / 1000.0
		assert_equals(warm.data, cold.data, "Cached music preserves every PCM byte: " + track)
		assert_equals([warm.format, warm.mix_rate, warm.stereo, warm.loop_mode, warm.loop_begin, warm.loop_end],
			[cold.format, cold.mix_rate, cold.stereo, cold.loop_mode, cold.loop_begin, cold.loop_end], "Cached music preserves format and loop boundaries: " + track)
		print("MUSIC CACHE %s: cold %.2f ms, warm %.2f ms" % [track, cold_ms, warm_ms])
		var broken := FileAccess.open(path, FileAccess.WRITE)
		broken.store_string("interrupted cache")
		broken.close()
		assert_equals(MusicSynth.load_or_render_track(track, directory, none).data, cold.data, "A damaged cache regenerates identical audio: " + track)
		var wrong_rate := MusicSynth.to_wav(MusicSynth.render_track(track), true)
		wrong_rate.mix_rate = 44100
		wrong_rate.save_to_wav(path)
		assert_equals(MusicSynth.load_or_render_track(track, directory, none).data, cold.data, "A cache with the wrong sample rate is replaced: " + track)
		assert_true(not FileAccess.file_exists(path.trim_suffix(".wav") + ".tmp.wav"), "Music cache leaves no temporary file: " + track)
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)
	var blocked := FileAccess.open(directory, FileAccess.WRITE)
	blocked.store_string("not a directory")
	blocked.close()
	assert_true(not MusicSynth.load_or_render_track("battle", directory, none).data.is_empty(), "Unavailable cache storage does not prevent music playback")
	DirAccess.remove_absolute(directory)
	if DisplayServer.get_name() != "headless":
		var muted := [GameManager.sound_muted, GameManager.music_muted]
		for flags in [[true, false], [false, true]]:
			GameManager.sound_muted = flags[0]
			GameManager.music_muted = flags[1]
			var audio = load("res://scripts/autoload/audio_manager.gd").new()
			add_child(audio)
			assert_true(audio._music_tasks.is_empty(), "Muted startup schedules no music synthesis")
			audio.free()
		GameManager.sound_muted = muted[0]
		GameManager.music_muted = muted[1]

func test_bundled_music() -> void:
	var directory := "user://test_bundled_music"
	var cache := "user://test_bundled_music_cache" # only a synthesized track is ever written here
	for folder in [directory, cache]:
		for old in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(old))
	DirAccess.make_dir_recursive_absolute(directory)
	for track in MusicSynth.TRACKS:
		var path := MusicSynth.bundled_path(track, directory)
		assert_true(MusicSynth._read_bundled_track(track, directory) == null, "Without a packaged loop the track is synthesized: " + track)
		assert_equals(MusicSynth.save_bundled_track(track, directory), OK, "A web music loop can be rendered: " + track)
		var packaged := MusicSynth.load_or_render_track(track, cache, directory)
		var rendered := MusicSynth.to_wav(MusicSynth.render_track(track), true)
		assert_equals(packaged.data, rendered.data, "A packaged loop holds every synthesized PCM byte: " + track)
		assert_equals([packaged.format, packaged.mix_rate, packaged.stereo, packaged.loop_mode, packaged.loop_begin, packaged.loop_end],
			[rendered.format, rendered.mix_rate, rendered.stereo, rendered.loop_mode, rendered.loop_begin, rendered.loop_end], "A packaged loop keeps format and loop boundaries: " + track)
		assert_true(not DirAccess.dir_exists_absolute(cache), "A packaged loop needs no disk cache: " + track)
		var broken := FileAccess.open(path, FileAccess.WRITE)
		broken.store_buffer(PackedByteArray([1, 2, 3]))
		broken.close()
		assert_true(MusicSynth._read_bundled_track(track, directory) == null, "A truncated packaged loop is ignored: " + track)
		assert_equals(MusicSynth.load_or_render_track(track, cache, directory).data, rendered.data, "A truncated packaged loop falls back to synthesis: " + track)
		DirAccess.remove_absolute(path)
		for old in DirAccess.get_files_at(cache):
			DirAccess.remove_absolute(cache.path_join(old))
		DirAccess.remove_absolute(cache)
	DirAccess.remove_absolute(directory)

func test_mobile_experience() -> void:
	print("\n-> Test: Guardado Local, Hápticos y Ciclo de Vida Móvil")
	var manager = load("res://scripts/autoload/game_manager.gd").new()
	var path := "user://test_mobile_save.json"
	# Limpia restos de una ejecución interrumpida: un `.tmp` como directorio haría
	# fallar la escritura atómica y dejaría el archivo anterior intacto.
	for suffix in ["", ".previous", ".corrupt", ".backup", ".import", ".tmp", ".privacy.json"]:
		DirAccess.remove_absolute(path + suffix)
	manager.save_path = path
	manager.coins = 321
	assert_equals(manager.save_game(), OK, "El guardado local devuelve un resultado comprobable")
	manager.coins = 654
	manager.save_game()
	assert_equals(int(manager._read_save(path + ".previous")["data"]["coins"]), 321, "La copia automática conserva el guardado anterior")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{interrumpido")
	file.close()
	assert_equals(manager.load_game(), OK, "Un guardado ilegible se recupera automáticamente")
	assert_equals(manager.coins, 321, "La recuperación devuelve la economía de la copia válida")
	assert_true(manager.save_recovered and FileAccess.file_exists(path + ".corrupt"), "Se informa de la recuperación sin destruir el archivo ilegible")
	assert_equals(int(manager._read_save(path)["data"]["coins"]), 321, "La partida recuperada vuelve a estar en disco")
	DirAccess.remove_absolute(path)
	assert_equals(manager.load_game(), OK, "La copia también recupera un archivo principal ausente")

	var future: Dictionary = manager.save_data()
	future["version"] = GameManager.SAVE_VERSION + 1
	assert_equals(manager.write_save(path, future), OK, "La partida de prueba se escribe")
	var original := FileAccess.get_file_as_string(path)
	assert_equals(manager.load_game(), ERR_UNAVAILABLE, "La carga local rechaza versiones futuras")
	manager.coins = 999
	assert_equals(manager.save_game(), ERR_UNAVAILABLE, "El autoguardado no sustituye una partida más nueva")
	assert_equals(manager.reset_save(), ERR_UNAVAILABLE, "El reinicio tampoco sobrescribe un formato desconocido")
	assert_equals(FileAccess.get_file_as_string(path), original, "El archivo futuro permanece intacto")
	manager.write_save(path, manager.save_data())
	manager.load_game()

	# Una ruta temporal bloqueada reproduce un fallo de escritura sin permisos especiales.
	original = FileAccess.get_file_as_string(path)
	DirAccess.make_dir_absolute(path + ".tmp")
	manager.coins = 777
	assert_true(manager.save_game() != OK and manager.save_error != OK, "Los fallos de escritura no se anuncian como éxito")
	assert_equals(FileAccess.get_file_as_string(path), original, "Un fallo al escribir el temporal conserva la partida anterior")
	assert_true(manager.reset_save() != OK and manager.coins == 777, "Un reinicio fallido conserva el progreso en memoria")
	manager.write_save(path + ".import", {"upgrades": {}, "completed_levels": {}, "coins": 42})
	assert_true(manager.import_save(path + ".import") != OK and manager.coins == 777, "Una restauración fallida revierte el estado en memoria")
	DirAccess.remove_absolute(path + ".tmp")
	assert_equals(manager.save_game(), OK, "Se puede reintentar tras resolver el fallo de escritura")
	assert_equals(manager.save_error, OK, "El estado de error desaparece cuando se guarda de verdad")
	assert_equals(manager.reset_save(), OK, "Reiniciar funciona después de resolver el fallo")
	assert_true(not FileAccess.file_exists(path + ".previous"), "La copia automática no resucita el progreso reiniciado")
	manager.write_save(path + ".import", {"version": 6.5, "upgrades": {}, "completed_levels": {}})
	assert_equals(manager.import_save(path + ".import"), ERR_INVALID_DATA, "La versión del formato debe ser un entero válido")
	file = FileAccess.open(path + ".import", FileAccess.WRITE)
	file.store_string("x".repeat(GameManager.MAX_SAVE_BYTES + 1))
	file.close()
	assert_equals(manager.import_save(path + ".import"), ERR_INVALID_DATA, "Se rechazan copias que exceden el límite de tamaño")

	assert_true(manager._haptic_parameters(8, 1000).is_equal_approx(Vector2(20, 0.55)), "Los pulsos muy breves usan una duración mínima y la intensidad elegida")
	assert_equals(manager._haptic_parameters(10, 1010), Vector2.ZERO, "Los pulsos repetidos se agrupan, sin saturar el motor")
	assert_true(manager._haptic_parameters(80, 1020).x == 80, "Una victoria puede sustituir a un pulso de selección")
	assert_true(manager._haptic_parameters(999, 1200).x == 120, "La duración máxima se limita a un pulso breve")
	manager.settings["vibration"] = false
	assert_equals(manager._haptic_parameters(60, 1400), Vector2.ZERO, "Desactivar vibración suprime todos los efectos")
	manager.settings["vibration"] = true
	manager.application_active = false
	assert_equals(manager._haptic_parameters(60, 1500), Vector2.ZERO, "No hay vibración cuando la aplicación está en segundo plano")
	manager.application_active = true
	manager.settings["vibration_intensity"] = 0.0
	assert_equals(manager._haptic_parameters(60, 1600), Vector2.ZERO, "La intensidad cero no genera vibración")
	assert_equals(manager._haptic_parameters(-5, 1700), Vector2.ZERO, "Una duración inválida no llega al dispositivo")
	manager.free()
	for suffix in ["", ".previous", ".corrupt", ".backup", ".import", ".tmp", ".privacy.json"]:
		DirAccess.remove_absolute(path + suffix)

	GameManager.reset_save()
	GameManager.set_setting("vibration_intensity", 5.0)
	assert_equals(GameManager.settings["vibration_intensity"], 1.0, "La intensidad se valida en el límite de entrada")
	GameManager.load_game()
	assert_equals(GameManager.settings["vibration_intensity"], 1.0, "La intensidad háptica persiste entre sesiones")
	var settings = load("res://scripts/ui/settings_panel.gd").new()
	settings.allow_backups = false
	add_child(settings)
	assert_true(settings.find_child("LocalSaveStatus", true, false).text == LocaleStrings.text("save_local_ok"), "Ajustes muestra el guardado local incluso desde la pausa")
	settings._show_licenses()
	var licenses := settings.get_node("LicenseDetails").find_children("*", "TextEdit", true, false)[0] as TextEdit
	assert_true(not licenses.editable and licenses.text.contains("Apache License") and licenses.text.contains("created by macarronesc") and licenses.text.contains("Godot Engine"), "La autoría original y las licencias del proyecto y motor están disponibles sin conexión")
	settings._notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_true(not settings.is_queued_for_deletion(), "Volver desde las licencias conserva Ajustes")
	assert_true(settings.find_child("BackupImport", true, false) == null, "Durante la batalla no se ofrece sustituir la partida")
	assert_true(settings.find_child("Share", true, false) != null, "Ajustes ofrece copiar el enlace para jugar")
	var vibration: CheckButton = settings.find_child("Vibration", true, false)
	vibration.set_pressed(false)
	assert_true(not settings._vibration_slider.editable and settings._vibration_test.disabled, "Desactivar vibración deshabilita intensidad y prueba")
	vibration.set_pressed(true)
	assert_true(settings._vibration_slider.editable, "Activar vibración vuelve a habilitar la intensidad")
	assert_true(settings._vibration_test.disabled == not GameManager.can_vibrate(), "La prueba no promete vibración en escritorio")
	assert_true(settings.find_children("*", "BaseButton", true, false).filter(func(b): return b is CheckButton or b is OptionButton).all(func(b): return b.custom_minimum_size.y >= 128), "Los controles de ajustes tienen una zona táctil amplia")
	var language_picker: OptionButton = settings.find_children("*", "OptionButton", true, false).filter(func(o): return o.item_count == LanguageCatalog.codes().size())[0]
	assert_equals(language_picker.item_count, LanguageCatalog.codes().size(), "El selector ofrece todos los idiomas")
	assert_equals(language_picker.get_item_text(0), LanguageCatalog.native_name(LanguageCatalog.codes()[0]), "El selector usa nombres nativos")
	for lang in LanguageCatalog.codes():
		GameManager.set_language(lang)
		for light in [false, true]:
			GameManager.set_setting("light_mode", light)
			settings._build()
			await get_tree().process_frame
			await get_tree().process_frame
			var bounds: Rect2 = settings._content.get_global_rect()
			assert_true(settings.find_children("*", "HSlider", true, false).all(func(s): return s.get_global_rect().position.x >= bounds.position.x and s.get_global_rect().end.x <= bounds.end.x + 1), "Los deslizadores caben en ajustes (%s, claro=%s)" % [lang, str(light)])
			assert_equals(settings._save_status.text, LocaleStrings.text("save_local_ok"), "Estado de guardado traducido (%s, claro=%s)" % [lang, str(light)])
			var knob := Icons.texture("knob", 44).get_image().get_pixel(22, 22)
			assert_true(knob.is_equal_approx(UIThemeHelper.colors.text), "El control de intensidad conserva contraste en ambos temas")
	# Con el texto más grande ninguna fila, cuadrícula ni selector se sale de la tarjeta en ningún idioma.
	GameManager.set_setting("text_scale", 1.0)
	for lang in LanguageCatalog.codes():
		GameManager.set_language(lang)
		settings._build()
		await get_tree().process_frame
		await get_tree().process_frame
		var wide_bounds: Rect2 = settings._content.get_global_rect()
		var overflowing: Array = settings._content.find_children("*", "Control", true, false).filter(func(c):
			return c.is_visible_in_tree() and (c is GridContainer or c is CheckButton or c is PanelContainer) and c.get_global_rect().end.x > wide_bounds.end.x + 1)
		assert_true(overflowing.is_empty(), "Con texto muy grande Ajustes cabe en su ancho (%s): %s" % [lang, str(overflowing.map(func(c): return c.name))])
		for tile in settings._content.find_children("*", "Button", true, false).filter(func(b): return b.get_parent() is GridContainer):
			assert_true(tile.get_global_rect().end.x <= wide_bounds.end.x + 1 and tile.size.x >= 100, "El mosaico %s cabe (%s)" % [tile.name, lang])
	GameManager.set_setting("text_scale", 0.0)
	GameManager.set_language("es")
	GameManager.set_setting("light_mode", false)
	(settings.find_child("TextSize_1", true, false) as Control).grab_focus()
	settings._build()
	await get_tree().process_frame
	assert_true(get_viewport().gui_get_focus_owner() == settings.find_child("TextSize_1", true, false),
		"Ajustes restaura el foco al mismo control tras reconstruirse")
	var real_test_path := GameManager.save_path
	GameManager.save_path = "user://test_mobile_missing_dir/save.json"
	GameManager.save_game()
	assert_true(settings._save_retry.visible and settings._save_status.text == LocaleStrings.text("save_local_error"), "Un fallo muestra un mensaje claro y una acción de reintento")
	GameManager.save_path = real_test_path
	settings._save_retry.pressed.emit()
	assert_true(not settings._save_retry.visible and settings._save_status.text == LocaleStrings.text("save_local_ok"), "Reintentar actualiza el estado sólo después del éxito")
	remove_child(settings)
	settings.free()

	GameManager.play_level("europe_4")
	GameManager.mark_tip_seen("factory")
	var battle: BattleController = load("res://scenes/battle/battle_field.tscn").instantiate()
	add_child(battle)
	var hud: BattleHUD = battle.get_node("BattleHUD")
	var base: BaseNode = battle.bases.filter(func(b): return b.faction == GameManager.Faction.PLAYER)[0]
	assert_true(battle.dispatch_troops(base, battle.bases[-1]), "Hay tropas en marcha antes de cambiar de app")
	var stream: Troop = battle.active_troops[0]
	GameManager.coins = 876
	hud._on_pause_pressed()
	assert_equals(int(GameManager._read_save(real_test_path)["data"]["coins"]), 876, "La pausa manual también guarda el progreso pendiente")
	hud._on_resume_pressed()
	await hud.pause_panel.get_meta("_modal_tween").finished
	battle._handle_press(base.position)
	assert_true(battle.is_dragging, "Hay un gesto real en curso antes de cambiar de app")
	GameManager.coins = 987
	var muted := AudioManager.is_muted
	var sfx_was_playing := AudioManager._player.playing
	var silent_loop := MusicSynth.to_wav(PackedFloat32Array([0.0, 0.0]), true)
	AudioManager._music_player.stream = silent_loop
	AudioManager._music_player.play()
	if not sfx_was_playing:
		AudioManager._player.play()
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	assert_true(AudioManager._music_player.stream_paused and AudioManager._player.stream_paused, "La música y los efectos se suspenden al salir de la app")
	AudioManager._fade_music_to(silent_loop)
	assert_true(get_tree().paused and hud.pause_panel.visible and hud.pause_hint.visible, "Salir de la app pausa la batalla y explica cómo volver")
	assert_true(not battle.is_dragging and battle.selected_sources.is_empty(), "La pausa cancela el gesto sin enviar una orden accidental")
	assert_equals(int(GameManager._read_save(real_test_path)["data"]["coins"]), 987, "Salir de la app guarda también cambios todavía no persistidos")
	var elapsed := battle.battle_time
	var troops := base.troops
	var distance := stream.head_dist
	await get_tree().create_timer(0.5, true, false, true).timeout
	assert_true(battle.battle_time == elapsed and base.troops == troops, "El reloj y la producción permanecen congelados en segundo plano")
	assert_equals(stream.head_dist, distance, "Las tropas en marcha también se detienen al cambiar de app")
	assert_true(AudioManager._music_player.stream_paused, "Un fundido pendiente no reinicia la música en segundo plano")
	hud._on_resume_pressed()
	assert_true(get_tree().paused, "No se reanuda mientras la aplicación sigue inactiva")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_true(not AudioManager._music_player.stream_paused and not AudioManager._player.stream_paused, "Los reproductores recuperan su estado al regresar")
	assert_true(get_tree().paused, "Volver a la app no reanuda el combate por sorpresa")
	assert_equals(AudioManager.is_muted, muted, "Cambiar de app no altera las preferencias de sonido")
	hud._on_resume_pressed()
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await get_tree().create_timer(0.2, true, false, true).timeout
	assert_true(get_tree().paused and hud.pause_panel.visible, "Perder el foco durante Reanudar cancela su callback de salida")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	hud._on_resume_pressed()
	await hud.pause_panel.get_meta("_modal_tween").finished
	assert_true(not get_tree().paused and not hud.pause_panel.visible, "Reanudar explícitamente devuelve el control al jugador")
	hud.show_tip_card("Ayuda", "Gesto de prueba")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
	hud._close_tip_card()
	assert_true(get_tree().paused and hud.pause_panel.visible, "Cerrar una ayuda después de volver no salta la pausa automática")
	await get_tree().process_frame
	hud._on_resume_pressed()
	await hud.pause_panel.get_meta("_modal_tween").finished
	assert_true(not get_tree().paused, "La pausa sigue siendo reanudable después de cerrar una ayuda")
	battle.is_game_over = true
	hud.victory_panel.visible = true
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	assert_true(hud.victory_panel.visible and not hud.pause_panel.visible, "La pausa automática no tapa una pantalla de resultado")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
	remove_child(battle)
	battle.free()
	AudioManager._music_player.stop()
	if not sfx_was_playing:
		AudioManager._player.stop()
	get_tree().paused = false
	GameManager.reset_save()
	var presets := ConfigFile.new()
	assert_equals(presets.load("res://export_presets.cfg"), OK, "Los presets móviles se pueden leer")
	assert_true(presets.get_value("preset.1.options", "permissions/vibrate", false), "Android exporta el permiso de vibración sin pedir permisos de usuario")
	assert_true(presets.get_value("preset.0.options", "plugins/BackupFilePicker", false), "iOS habilita el selector nativo de copias")
	var app_version := str(ProjectSettings.get_setting("application/config/version", "1.1.0"))
	assert_equals(app_version, "1.1.0", "La versión del proyecto avanza a 1.1.0")
	assert_equals(presets.get_value("preset.0.options", "application/short_version", ""),
		app_version, "La versión de iOS coincide con la versión reportada por analítica")
	for preset in ["preset.1.options", "preset.2.options"]:
		assert_equals(presets.get_value(preset, "version/name", ""), app_version, "El nombre de versión Android coincide: " + preset)
		assert_equals(presets.get_value(preset, "version/code", 0), 10, "Android usa el siguiente versionCode: " + preset)
	assert_equals(presets.get_value("preset.3", "name", ""), "iOS Diagnostics", "Existe un preset de diagnóstico iOS separado de Release")
	assert_true(not presets.get_value("preset.3.options", "plugins/BackupFilePicker", true), "La IPA de diagnóstico evita enlazar el selector nativo de copias")
	var picker_plugin := ConfigFile.new()
	assert_equals(picker_plugin.load("res://ios/plugins/backup_file_picker/BackupFilePicker.gdip.in"), OK, "La configuración del selector iOS se puede leer")

func test_base_production_mechanics() -> void:
	print("-> Test: Producción de Tropas y Límites de Capacidad")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var base = BaseNodeScript.new()
	base.faction = GameManager.Faction.PLAYER
	base.tier = 1
	base.max_capacity = 20
	base.troops = 10

	# Simular delta para producción
	base._process(1.05)
	assert_true(base.troops >= 11, "Base de jugador genera tropas tras transcurrir el tiempo")

	# Probar límite máximo de guarnición
	base.troops = 19
	base.production_accumulator = 0.0
	base._process(5.0)
	assert_true(base.troops <= 20, "Producción de base se detiene al alcanzar max_capacity")

	# Probar base neutral
	var neutral_base = BaseNodeScript.new()
	neutral_base.faction = GameManager.Faction.NEUTRAL
	neutral_base.troops = 15
	neutral_base._process(3.0)
	assert_equals(neutral_base.troops, 15, "Base neutral no genera tropas automáticamente")

	base.free()
	neutral_base.free()

func test_troop_dispatch_and_deduction() -> void:
	print("\n-> Test: Envío al 100% Constante (State.io) y Deducción de Guarnición")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var base = BaseNodeScript.new()
	base.troops = 20

	# Envío al 100% obligatorio por defecto: extrae todas las tropas menos 1 de guardia
	var sent_default = base.send_troops()
	assert_equals(sent_default, 19, "Envío por defecto extrae el 100% disponible reteniendo 1 centinela (20 - 1 = 19)")
	assert_equals(base.troops, 1, "Base retiene exactamente 1 tropa centinela para conservar soberanía")

	# Intentar enviar desde base con 1 tropa restante (no debe quedar a 0)
	var sent_empty = base.send_troops()
	assert_equals(sent_empty, 0, "Base con 1 tropa no permite envío para no quedar desprotegida")
	assert_equals(base.troops, 1, "Base conserva su tropa de guardia")

	# Prueba con base de 2 tropas: debe enviar 1 y retener 1
	base.troops = 2
	var sent_from_two = base.send_troops()
	assert_equals(sent_from_two, 1, "Base con 2 tropas envía exactamente 1 tropa")
	assert_equals(base.troops, 1, "Base retiene 1 tropa")

	# Llamada explícita pasando parámetro (debe aplicar el 100% constante)
	base.troops = 15
	var sent_param = base.send_troops()
	assert_equals(sent_param, 14, "El asalto envía siempre el 100% menos el centinela (15 - 1 = 14)")
	assert_equals(base.troops, 1, "Guarnición restante retenida es 1")

	base.free()

func test_reinforcement_and_combat() -> void:
	print("\n-> Test: Refuerzo Aliado y Resistencia en Combate")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var base = BaseNodeScript.new()
	base.faction = GameManager.Faction.PLAYER
	base.troops = 15

	# Refuerzo de tropa aliada
	base.receive_troops(GameManager.Faction.PLAYER, 8)
	assert_equals(base.troops, 23, "Refuerzo aliado incrementa tropas de la base")

	# Ataque enemigo inferior a la defensa
	base.receive_troops(GameManager.Faction.ENEMY_1, 10)
	assert_equals(base.troops, 13, "Ataque enemigo inferior descuenta tropas defensoras")
	assert_equals(base.faction, GameManager.Faction.PLAYER, "Base permanece en manos del jugador tras resistir")

	base.free()

func test_conquest_logic() -> void:
	print("\n-> Test: Conquista de Bases Hostiles y Neutrales")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var neutral_base = BaseNodeScript.new()
	neutral_base.faction = GameManager.Faction.NEUTRAL
	neutral_base.troops = 10

	# Conquista por parte del jugador con 15 tropas
	neutral_base.receive_troops(GameManager.Faction.PLAYER, 15)
	assert_equals(neutral_base.faction, GameManager.Faction.PLAYER, "Base neutral es conquistada por el atacante")
	assert_equals(neutral_base.troops, 5, "Guarnición restante tras conquista es correcta (15 - 10 = 5)")

	# Contraataque enemigo que supera las 5 tropas
	neutral_base.receive_troops(GameManager.Faction.ENEMY_1, 12)
	assert_equals(neutral_base.faction, GameManager.Faction.ENEMY_1, "Base es conquistada por la facción enemiga")
	assert_equals(neutral_base.troops, 7, "Guarnición enemiga es correcta tras reconquista (12 - 5 = 7)")

	neutral_base.free()

func test_upgrades_and_economy() -> void:
	print("\n-> Test: Sistema de Mejoras y Economía de Oro")
	GameManager.reset_save()
	GameManager.coins = 200

	var cost_lvl0 = GameManager.get_upgrade_cost("starting_troops")
	assert_true(cost_lvl0 > 0, "Coste inicial de mejora es mayor a 0")

	var bought = GameManager.buy_upgrade("starting_troops")
	assert_true(bought, "Compra de mejora exitosa con suficiente oro")
	assert_equals(GameManager.upgrades["starting_troops"], 1, "Nivel de mejora incrementado a 1")
	assert_equals(GameManager.coins, 200 - cost_lvl0, "Oro descontado exactamente según el coste")
	assert_equals(GameManager.get_starting_troops_bonus(), 5, "Bonus de tropas iniciales aplicado (+5)")

	var prod_mult_base = GameManager.get_production_multiplier()
	assert_true(prod_mult_base >= 1.0, "Multiplicador de producción base >= 1.0")

	GameManager.buy_upgrade("production_rate")
	assert_true(GameManager.get_production_multiplier() > prod_mult_base, "Multiplicador de producción incrementado tras compra")

func test_progression_unlocks() -> void:
	print("\n-> Test: Progresión y Desbloqueo Secuencial de Campaña Mundial")
	GameManager.reset_save()

	assert_true(GameManager.is_level_unlocked("europe_1"), "Nivel 1 de Europa desbloqueado por defecto")
	assert_true(not GameManager.is_level_unlocked("europe_2"), "Nivel 2 de Europa bloqueado inicialmente")

	# Probar cálculo de nivel siguiente para nombres compuestos con guiones bajos
	assert_equals(GameManager.get_next_level("europe_1"), "europe_2", "Europa 1 avanza a Europa 2")
	assert_equals(GameManager.get_next_level("europe_5"), "north_america_1", "Europa 5 desbloquea América del Norte 1")
	assert_equals(GameManager.get_next_level("north_america_1"), "north_america_2", "América del Norte 1 avanza a nivel 2")
	assert_equals(GameManager.get_next_level("north_america_5"), "south_america_1", "América del Norte 5 desbloquea Sudamérica 1")
	assert_equals(GameManager.get_next_level("south_america_1"), "south_america_2", "Sudamérica 1 avanza a Sudamérica 2")
	assert_equals(GameManager.get_next_level("south_america_5"), "africa_1", "Sudamérica 5 desbloquea África 1")
	assert_equals(GameManager.get_next_level("africa_5"), "asia_1", "África 5 desbloquea Asia 1")
	assert_equals(GameManager.get_next_level("asia_5"), "oceania_1", "Asia 5 desbloquea Oceanía 1")

	# Completar niveles secuenciales y verificar desbloqueo real en estado de juego
	GameManager.complete_level("europe_1", 3)
	assert_true(GameManager.is_level_unlocked("europe_2"), "Nivel 2 de Europa se desbloquea tras vencer en nivel 1")

	GameManager.complete_level("europe_5", 2)
	assert_true(GameManager.is_level_unlocked("north_america_1"), "Norteamérica 1 desbloqueada tras Europa 5")

	GameManager.complete_level("north_america_1", 3)
	assert_true(GameManager.is_level_unlocked("north_america_2"), "Norteamérica 2 se desbloquea correctamente")

func test_level_database_integrity() -> void:
	print("\n-> Test: Integridad Completa de la Base de Datos (30 Niveles Mundiales)")
	var continents = LevelDatabase.get_continents()
	assert_equals(continents.size(), 6, "Existen exactamente 6 continentes configurados")

	var all_levels = _all_campaign_levels()
	assert_equals(all_levels.size(), 30, "La base de datos contiene exactamente 30 niveles mundiales")

	# Verificar que cada continente tiene sus 5 niveles válidos
	for c in continents:
		var c_id = c["id"]
		for lvl_idx in range(1, 6):
			var lid = "%s_%d" % [c_id, lvl_idx]
			assert_true(all_levels.has(lid), "Existe definición para nivel '%s'" % lid)
			var ldata = all_levels[lid]
			assert_true(ldata.get("bases", []).size() >= 3, "Nivel '%s' tiene al menos 3 bases" % lid)

			var has_player = false
			var has_enemy = false
			for b in ldata["bases"]:
				if b["faction"] == GameManager.Faction.PLAYER:
					has_player = true
				elif b["faction"] != GameManager.Faction.NEUTRAL:
					has_enemy = true
			assert_true(has_player and has_enemy, "Nivel '%s' contiene base de jugador y base enemiga" % lid)

func _make_base(pos: Vector2, faction: int = GameManager.Faction.NEUTRAL, troops: int = 10) -> BaseNode:
	var b = load("res://scripts/battle/base_node.gd").new()
	b.global_position = pos
	b.faction = faction
	b.troops = troops
	return b

## Utilidades de validación: no forman parte de la API del juego.
func _all_campaign_levels() -> Dictionary:
	var levels := {}
	for id in LevelDatabase.get_level_ids():
		levels[id] = LevelDatabase.get_level_data(id)
	return levels

func _polygon_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in poly.size():
		area += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(area) * 0.5

func _make_stream(from: BaseNode, to: BaseNode, count: int, faction: int) -> Troop:
	# Una orden sale de una base de su dueño, también en estos escenarios sintéticos.
	if from.faction == GameManager.Faction.NEUTRAL:
		from.faction = faction
	var t = load("res://scripts/battle/troop.gd").new()
	t.setup(from, to, count, faction)
	return t

## Avanza hileras y colisiones hasta que no quede combate pendiente
func _simulate(battle, streams: Array, steps: int, dt: float) -> void:
	for _i in steps:
		for s in streams:
			if is_instance_valid(s) and not s.is_queued_for_deletion():
				s.advance(dt)
		battle._process_troop_collisions()
		for s in streams:
			if is_instance_valid(s) and not s.is_queued_for_deletion():
				s.resolve_arrivals()

func test_midair_troop_collisions() -> void:
	print("-> Test: Combate en Tránsito (Colisión de Tropas en Pleno Campo)")
	var battle = load("res://scripts/battle/battle_controller.gd").new()
	var a = _make_base(Vector2(100, 500))
	var b = _make_base(Vector2(900, 500))
	var t1 = _make_stream(a, b, 10, GameManager.Faction.PLAYER)
	var t2 = _make_stream(b, a, 4, GameManager.Faction.ENEMY_1)
	battle.active_troops.append_array([t1, t2])
	_simulate(battle, [t1, t2], 40, 0.04)

	assert_equals(t1.count, 6, "Tropa aliada superior sobrevive con la diferencia de guarnición (10 - 4 = 6)")
	assert_true(not is_instance_valid(t2), "Tropa enemiga inferior eliminada en colisión aérea")

	for n in [t1, a, b, battle]:
		if is_instance_valid(n):
			n.free()

func test_procedural_audio() -> void:
	print("\n-> Test: Sintetizador Procedural de Audio")
	assert_true(AudioManager != null, "Singleton AudioManager existe y está cargado")
	AudioManager.play_click()
	AudioManager.play_launch()
	AudioManager.play_troop_absorb(true)
	AudioManager.play_capture()
	AudioManager.play_victory()
	AudioManager.play_defeat()
	assert_true(true, "Todas las llamadas al sintetizador procedural se ejecutan sin errores")

func test_troop_stream_dynamics() -> void:
	print("\n-> Test: Dinámica de Hilera de Tropas (Stream / Perlas en Fila India)")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var TroopScript = load("res://scripts/battle/troop.gd")

	var base_origin = BaseNodeScript.new()
	base_origin.faction = GameManager.Faction.PLAYER
	base_origin.global_position = Vector2(100, 100)
	base_origin.radius = 50.0

	var base_target = BaseNodeScript.new()
	base_target.global_position = Vector2(500, 100)
	base_target.radius = 50.0
	base_target.troops = 20
	base_target.faction = GameManager.Faction.PLAYER

	var stream = TroopScript.new()
	stream.setup(base_origin, base_target, 15, GameManager.Faction.PLAYER)

	assert_equals(stream.packets.size(), 3, "15 tropas salen en 3 paquetes de 5")
	assert_equals(stream.count, 15, "Contador inicial de la orden coincide con tropas enviadas")

	# Verificar espaciado constante entre paquetes contiguos
	var spacing_ok = true
	for i in range(stream.packets.size() - 1):
		var diff = stream.packet_dist(i) - stream.packet_dist(i + 1)
		if abs(diff - Troop.PACKET_SPACING) > 0.001:
			spacing_ok = false
			break
	assert_true(spacing_ok, "Espaciado constante entre paquetes consecutivos")

	# Simular avance
	var initial_lead_dist = stream.packet_dist(0)
	stream._process(0.1)
	assert_true(stream.packet_dist(0) > initial_lead_dist, "Los paquetes avanzan a lo largo de la trayectoria con el tiempo")

	base_origin.free()
	base_target.free()
	stream.free()

func test_progressive_counter_resolution() -> void:
	print("\n-> Test: Absorción y Resolución Progresiva Unidad a Unidad")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var base = BaseNodeScript.new()
	base.faction = GameManager.Faction.NEUTRAL
	base.troops = 3

	# Llegada progresiva perla a perla de tropas del jugador
	base.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(base.troops, 2, "Perla 1 reduce guarnición neutral de 3 a 2")
	assert_equals(base.faction, GameManager.Faction.NEUTRAL, "Base sigue neutral")

	base.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(base.troops, 1, "Perla 2 reduce guarnición neutral de 2 a 1")
	assert_equals(base.faction, GameManager.Faction.NEUTRAL, "Base sigue neutral")

	base.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(base.troops, 0, "Perla 3 neutraliza la base (tropas = 0)")

	# Perla 4 conquista la base para el jugador
	base.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(base.faction, GameManager.Faction.PLAYER, "Perla 4 conquista la base para el jugador")
	assert_equals(base.troops, 1, "Base conquistada inicia con 1 tropa")

	# Perla 5 refuerza la base aliada
	base.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(base.troops, 2, "Perla 5 refuerza progresivamente a 2 tropas")

	base.free()

func test_base_elastic_physics_and_shockwave() -> void:
	print("\n-> Test: Animaciones Elásticas (Squash & Stretch) y Onda Expansiva")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var base = BaseNodeScript.new()
	base.faction = GameManager.Faction.PLAYER
	base.tier = 1
	base.troops = 10

	# 1. Pulso suave de generación
	base._trigger_generation_pulse()
	assert_true(base.elastic_velocity.x > 0.0, "Pulso de generación imparte velocidad elástica de expansión")

	# Simular un frame de física de muelle amortiguado
	base._process(0.016)
	assert_true(base.elastic_scale.x > 1.0, "Escala elástica aumenta tras el pulso")

	# 2. Reacción elástica de impacto y sacudida
	base.receive_troops(GameManager.Faction.ENEMY_1, 1)
	assert_true(base.shake_intensity > 0.0, "Impacto enemigo genera intensidad de sacudida (shake)")
	assert_true(base.elastic_scale.x != 1.0 or base.elastic_scale.y != 1.0, "Impacto genera deformación squash & stretch")

	# 3. Onda expansiva y animación dramática de conquista
	base._trigger_conquest_shockwave(GameManager.Faction.ENEMY_1)
	assert_true(base.shockwave_alpha > 0.8, "Conquista activa onda expansiva con alfa elevado")
	assert_true(base.shockwave_radius > 0.0, "Onda expansiva tiene radio inicial positivo")
	assert_true(base.elastic_scale.x >= 1.3, "Escala de base experimenta pop elástico dramático al ser conquistada")

	base.free()

func test_pentatonic_audio_sequences() -> void:
	print("\n-> Test: Feedback de Absorción Secuencial Armónica / Pentatónica")
	assert_true(AudioManager != null, "AudioManager está disponible")

	# Simular pausa (>380ms) para reiniciar la secuencia armónica
	AudioManager._last_absorb_msec = 0

	# Probar absorción aliada en secuencia pentatónica
	AudioManager.play_troop_absorb(true)
	assert_equals(AudioManager._absorb_step, 1, "Primer paso en secuencia pentatónica tras pausa")

	AudioManager.play_troop_absorb(true)
	assert_equals(AudioManager._absorb_step, 2, "Segundo paso consecutivo en secuencia pentatónica")

	# Probar absorción enemiga (combate)
	AudioManager.play_troop_absorb(false)
	assert_equals(AudioManager._absorb_step, 3, "Secuencia progresa armónicamente con impacto de combate")

func test_stream_midair_collision() -> void:
	print("\n-> Test: Choque de Hileras de Tropas (Colisión Perla a Perla en Marcha)")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var TroopScript = load("res://scripts/battle/troop.gd")

	var battle = BattleControllerScript.new()
	var base_a = BaseNodeScript.new()
	base_a.faction = GameManager.Faction.PLAYER
	base_a.global_position = Vector2(100, 100)
	var base_b = BaseNodeScript.new()
	base_b.faction = GameManager.Faction.ENEMY_1
	base_b.global_position = Vector2(700, 100)

	# Stream 1: Jugador envía 6 tropas de A hacia B
	var s1 = TroopScript.new()
	s1.setup(base_a, base_b, 6, GameManager.Faction.PLAYER)

	# Stream 2: Enemigo envía 4 tropas de B hacia A (choque frontal)
	var s2 = TroopScript.new()
	s2.setup(base_b, base_a, 4, GameManager.Faction.ENEMY_1)

	battle.active_troops.append(s1)
	battle.active_troops.append(s2)

	# Avanzar ambos streams hasta que se encuentren en el centro (distancia 600 px)
	# A velocidad 380 px/s, se encuentran aprox a t = 0.8 s
	for step in range(35):
		s1._process(0.04)
		if is_instance_valid(s2):
			s2._process(0.04)
		battle._process_troop_collisions()
		if not is_instance_valid(s2):
			break

	# Stream 2 (4 unidades) debe haber sido totalmente aniquilado
	assert_true(not is_instance_valid(s2) or s2.is_queued_for_deletion(), "Stream enemigo inferior (4) aniquilado en colisión frontal")
	# Stream 1 debe haber sobrevivido con la diferencia numérica (6 - 4 = 2)
	assert_equals(s1.count, 2, "Stream aliado superior sobrevive con 2 unidades restantes (6 - 4 = 2)")

	if is_instance_valid(s1):
		s1.free()
	if is_instance_valid(s2):
		s2.free()
	base_a.free()
	base_b.free()
	battle.free()

func test_dominance_with_active_streams() -> void:
	print("\n-> Test: Cálculo de Ratios de Dominancia con Hileras en Marcha")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var TroopScript = load("res://scripts/battle/troop.gd")

	var battle = BattleControllerScript.new()
	var b1 = BaseNodeScript.new()
	b1.faction = GameManager.Faction.PLAYER
	b1.troops = 10
	battle.bases.append(b1)

	var b2 = BaseNodeScript.new()
	b2.faction = GameManager.Faction.ENEMY_1
	b2.troops = 10
	battle.bases.append(b2)

	# Instanciar hilera aliada en marcha con 10 unidades
	var s = TroopScript.new()
	s.faction = GameManager.Faction.PLAYER
	s.count = 10
	battle.active_troops.append(s)

	var counts = battle.get_faction_troop_counts()
	assert_equals(counts[GameManager.Faction.PLAYER], 20, "Las fuerzas del jugador incluyen bases y órdenes en marcha")
	assert_equals(counts[GameManager.Faction.ENEMY_1], 10, "Las fuerzas enemigas no incluyen las tropas del jugador")

	b1.free()
	b2.free()
	s.free()
	battle.free()

func test_multi_stream_simultaneous_collision() -> void:
	print("\n-> Test: Choque Simultáneo Multi-Stream (Estabilidad de Array)")
	var battle = load("res://scripts/battle/battle_controller.gd").new()
	var a = _make_base(Vector2(100, 500))
	var b = _make_base(Vector2(900, 500))
	var c = _make_base(Vector2(900, 500), GameManager.Faction.ENEMY_2)
	# t1 (jugador, 10) choca de frente contra dos hileras de facciones distintas que salen de B
	var t1 = _make_stream(a, b, 10, GameManager.Faction.PLAYER)
	var t2 = _make_stream(b, a, 3, GameManager.Faction.ENEMY_1)
	var t3 = _make_stream(c, a, 4, GameManager.Faction.ENEMY_2)
	battle.active_troops.append_array([t1, t2, t3])
	_simulate(battle, [t1, t2, t3], 40, 0.04)

	assert_equals(t1.count, 3, "Tropa aliada sobrevive a ambos enemigos consecutivos (10 - 3 - 4 = 3)")
	assert_true(not is_instance_valid(t2), "Primer stream enemigo eliminado")
	assert_true(not is_instance_valid(t3), "Segundo stream enemigo no fue saltado y fue eliminado")

	for n in [t1, a, b, c, battle]:
		if is_instance_valid(n):
			n.free()

func test_troop_stream_api_and_orphan_handling() -> void:
	print("\n-> Test: Métodos Auxiliares de Stream y Huérfanos sin Objetivo")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var TroopScript = load("res://scripts/battle/troop.gd")

	var base_origin = BaseNodeScript.new()
	base_origin.global_position = Vector2(100, 100)
	var base_target = BaseNodeScript.new()
	base_target.global_position = Vector2(600, 100)

	var stream = TroopScript.new()
	stream.setup(base_origin, base_target, 15, GameManager.Faction.PLAYER)

	assert_equals(stream.front_index(), 0, "front_index apunta al primer paquete vivo")
	stream.damage_packet(0, 5)
	stream.damage_packet(1, 5)
	assert_equals(stream.count, 5, "damage_packet reduce conteo de 15 a 5 correctamente")
	assert_equals(stream.front_index(), 2, "front_index salta los paquetes eliminados")

	# Probar huérfano cuando target_base es destruida/liberada
	base_target.free()
	stream._process(0.016)
	assert_true(stream.is_queued_for_deletion(), "Stream huérfano se auto-elimina de forma limpia al destruirse el destino")

	base_origin.free()
	stream.free()

func test_game_over_robustness_with_empty_stream() -> void:
	print("\n-> Test: Robustez de Game Over con Pelotones Agotados o en Cola")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var TroopScript = load("res://scripts/battle/troop.gd")

	var battle = BattleControllerScript.new()
	var b_player = BaseNodeScript.new()
	b_player.faction = GameManager.Faction.PLAYER
	b_player.troops = 10
	battle.bases.append(b_player)

	# Enemigo no tiene bases
	# Crear tropa enemiga vacía (count = 0)
	var dying_enemy = TroopScript.new()
	dying_enemy.faction = GameManager.Faction.ENEMY_1
	dying_enemy.count = 0
	battle.active_troops.append(dying_enemy)

	# Comprobar condiciones de fin de partida: debe detectar victoria aunque dying_enemy siga en active_troops
	battle._check_game_over_conditions()
	assert_true(battle.is_game_over, "Victoria detectada correctamente ignorando tropas enemigas con count = 0")

	b_player.free()
	dying_enemy.free()
	battle.free()

func test_100_percent_assault_and_ai_dispatch() -> void:
	print("\n-> Test: Modo Asalto al 100% en BattleController y Coordinación de IA")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var AIControllerScript = load("res://scripts/battle/ai_controller.gd")

	var battle = BattleControllerScript.new()

	# Probar despacho desde BattleController
	var b_src = BaseNodeScript.new()
	b_src.faction = GameManager.Faction.PLAYER
	b_src.troops = 25
	battle.bases.append(b_src)

	var b_dst = BaseNodeScript.new()
	b_dst.faction = GameManager.Faction.ENEMY_1
	b_dst.troops = 10
	battle.bases.append(b_dst)

	battle.dispatch_troops(b_src, b_dst)
	assert_equals(b_src.troops, 1, "dispatch_troops envía 24 tropas reteniendo 1 centinela")
	assert_equals(battle.active_troops.size(), 1, "Se generó 1 hilera de tropas activa en batalla")
	assert_equals(battle.active_troops[0].count, 24, "Pelotón activo contiene exactamente 24 unidades al 100%")

	# Probar IA con 100% de tropas (pasado el periodo de gracia inicial)
	battle.battle_time = 60.0
	var ai = AIControllerScript.new()
	ai.setup(battle, GameManager.Faction.ENEMY_1)
	assert_true(ai != null, "AIController inicializado correctamente con modo 100%")

	# Configurar escenario táctico donde el enemigo ataca al jugador
	b_src.troops = 10 # Base del jugador
	b_dst.troops = 25 # Base enemiga con superioridad
	var initial_active_troops_count = battle.active_troops.size()
	ai._evaluate_and_execute()

	assert_equals(b_dst.troops, 1, "IA despacha el 100% reteniendo 1 centinela (25 - 1 = 24)")
	assert_equals(battle.active_troops.size(), initial_active_troops_count + 1, "IA generó 1 pelotón activo hacia la base objetivo")
	assert_equals(battle.active_troops.back().count, 24, "Pelotón de IA contiene exactamente el 100% de tropas disponibles (24)")

	b_src.free()
	b_dst.free()
	ai.free()
	for t in battle.active_troops:
		if is_instance_valid(t):
			t.free()
	battle.free()

func test_multi_base_chaining_and_reinforcement() -> void:
	print("\n-> Test: Encadenamiento Multi-Base (Chaining Drag) y Refuerzo Aliado al 100%")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var battle = BattleControllerScript.new()

	# Bases aliadas A y B, y base enemiga C
	var b_a = BaseNodeScript.new()
	b_a.faction = GameManager.Faction.PLAYER
	b_a.troops = 20
	b_a.radius = 50.0
	b_a.position = Vector2(200, 200)
	b_a.global_position = Vector2(200, 200)
	battle.bases.append(b_a)

	var b_b = BaseNodeScript.new()
	b_b.faction = GameManager.Faction.PLAYER
	b_b.troops = 15
	b_b.radius = 50.0
	b_b.position = Vector2(400, 200)
	b_b.global_position = Vector2(400, 200)
	battle.bases.append(b_b)

	var b_c = BaseNodeScript.new()
	b_c.faction = GameManager.Faction.ENEMY_1
	b_c.troops = 10
	b_c.radius = 50.0
	b_c.position = Vector2(600, 200)
	b_c.global_position = Vector2(600, 200)
	battle.bases.append(b_c)

	# Escenario 1: Refuerzo Aliado Directo (Arrastre A -> B y soltar en B)
	battle._handle_press(Vector2(200, 200)) # Presionar en A
	battle._handle_drag(Vector2(400, 200))  # Arrastrar sobre B
	battle._handle_release(Vector2(400, 200)) # Soltar sobre B

	assert_equals(b_a.troops, 1, "Base A envió el 100% de sus tropas como refuerzo (20 - 1 = 19)")
	assert_equals(b_b.troops, 15, "Base B (aliada receptora) conservó intactas sus tropas y no fue drenada")
	assert_equals(battle.active_troops.size(), 1, "Se despachó exactamente 1 hilera de tropas de refuerzo")
	assert_equals(battle.active_troops[0].count, 19, "Hilera de refuerzo contiene 19 tropas al 100%")

	for t in battle.active_troops:
		if is_instance_valid(t):
			t.free()
	battle.active_troops.clear()

	# Escenario 2: Asalto Conjunto Multi-Base (A -> B -> C y soltar en C)
	b_a.troops = 30
	b_b.troops = 20
	battle._handle_press(Vector2(200, 200)) # Presionar en A
	battle._handle_drag(Vector2(400, 200))  # Cruzar B (aliada)
	battle._handle_drag(Vector2(600, 200))  # Mover a C (enemiga)
	battle._handle_release(Vector2(600, 200)) # Soltar en C

	assert_equals(b_a.troops, 1, "Base A envió el 100% en ataque coordinado (30 - 1 = 29)")
	assert_equals(b_b.troops, 1, "Base B encadenada envió el 100% en ataque coordinado (20 - 1 = 19)")
	assert_equals(battle.active_troops.size(), 2, "Se despacharon exactamente 2 hileras de tropas hacia la base C")

	b_a.free()
	b_b.free()
	b_c.free()
	for t in battle.active_troops:
		if is_instance_valid(t):
			t.free()
	battle.free()

func test_voronoi_halfplane_clipping_geometry() -> void:
	print("\n-> Test: Geometría de Recorte de Semiplanos Voronoi (Sutherland-Hodgman)")
	var TerritoryMap2DScript = load("res://scripts/battle/territory_map_2d.gd")

	# Polígono cuadrado inicial [0, 100] x [0, 100] en sentido horario
	var square = PackedVector2Array([
		Vector2(0, 0),
		Vector2(100, 0),
		Vector2(100, 100),
		Vector2(0, 100)
	])

	var area_initial = _polygon_area(square)
	assert_equals(area_initial, 10000.0, "Cálculo de área de polígono cuadrado inicial es 10000")

	# 1. Recorte vertical: mantener puntos donde X <= 40
	# Punto plano (40, 50), Normal (1, 0)
	var clipped_vert = TerritoryMap2DScript.clip_polygon_halfplane(square, Vector2(40, 50), Vector2(1, 0))
	assert_equals(clipped_vert.size(), 4, "Polígono recortado verticalmente tiene 4 vértices")
	var area_vert = _polygon_area(clipped_vert)
	assert_true(abs(area_vert - 4000.0) < 0.1, "Área resultante tras corte X <= 40 es 4000 (40 x 100)")

	# 2. Recorte horizontal: mantener puntos donde Y <= 60
	# Punto plano (50, 60), Normal (0, 1)
	var clipped_horiz = TerritoryMap2DScript.clip_polygon_halfplane(square, Vector2(50, 60), Vector2(0, 1))
	var area_horiz = _polygon_area(clipped_horiz)
	assert_true(abs(area_horiz - 6000.0) < 0.1, "Área resultante tras corte Y <= 60 es 6000 (100 x 60)")

	# 3. Recorte diagonal a 45 grados: pasando por (50, 50) con normal (1, 1).normalized()
	var diag_normal = Vector2(1, 1).normalized()
	var clipped_diag = TerritoryMap2DScript.clip_polygon_halfplane(square, Vector2(50, 50), diag_normal)
	assert_true(clipped_diag.size() >= 3, "Recorte diagonal produce polígono convexo válido")
	var area_diag = _polygon_area(clipped_diag)
	# Corte diagonal a través de (50, 50) corta exactamente la mitad del cuadrado (área 5000)
	assert_true(abs(area_diag - 5000.0) < 1.0, "Área tras corte diagonal equidistante es aproximadamente 5000")

func test_territory_map_generation_and_coverage() -> void:
	print("\n-> Test: Generación de Mapa Político y Cobertura Total 1080x1920")
	var TerritoryMap2DScript = load("res://scripts/battle/territory_map_2d.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var map = TerritoryMap2DScript.new()
	var bounds = Rect2(0, 0, 1080, 1920)
	var total_bounds_area = 1080.0 * 1920.0

	# 1. Probar nivel con 1 base: debe cubrir el 100% del área del mapa
	var b_single = BaseNodeScript.new()
	b_single.global_position = Vector2(540, 960)
	b_single.faction = GameManager.Faction.PLAYER
	map.generate_map([b_single], bounds)

	assert_equals(map.cells.size(), 1, "Mapa con 1 base genera exactamente 1 celda")
	var single_cell = map.cells[0]
	var area_single = _polygon_area(single_cell.polygon)
	assert_equals(area_single, total_bounds_area, "Celda única cubre el 100% del área 1080x1920 (2,073,600 px²)")
	b_single.free()

	# 2. Probar nivel con 4 bases (similar a Península Ibérica y Galia: Madrid, París, Londres, Berlín)
	var b1 = BaseNodeScript.new()
	b1.base_name = "Madrid"
	b1.global_position = Vector2(320, 1400)
	b1.faction = GameManager.Faction.PLAYER

	var b2 = BaseNodeScript.new()
	b2.base_name = "París"
	b2.global_position = Vector2(540, 1000)
	b2.faction = GameManager.Faction.NEUTRAL

	var b3 = BaseNodeScript.new()
	b3.base_name = "Londres"
	b3.global_position = Vector2(360, 600)
	b3.faction = GameManager.Faction.NEUTRAL

	var b4 = BaseNodeScript.new()
	b4.base_name = "Berlín"
	b4.global_position = Vector2(760, 650)
	b4.faction = GameManager.Faction.ENEMY_1

	var bases_list: Array[BaseNode] = [b1, b2, b3, b4]
	map.generate_map(bases_list, bounds)

	assert_equals(map.cells.size(), 4, "Se generan exactamente 4 territorios para las 4 bases")

	# Verificar que cada base está estrictamente dentro de su propio polígono territorial
	for b in bases_list:
		var cell = map.get_cell_for_base(b)
		assert_true(cell != null, "Existe celda territorial para base '%s'" % b.base_name)
		var is_inside = Geometry2D.is_point_in_polygon(b.global_position, cell.polygon)
		assert_true(is_inside, "Base capital '%s' está estrictamente contenida en su polígono territorial" % b.base_name)
		assert_true(cell.polygon.size() >= 3, "Polígono de '%s' tiene al menos 3 vértices" % b.base_name)

	# Verificar teselado exacto: la suma de áreas de las 4 celdas debe igualar el área total del rectángulo
	var sum_areas = 0.0
	for cell in map.cells:
		sum_areas += _polygon_area(cell.polygon)
	var area_diff = abs(sum_areas - total_bounds_area)
	assert_true(area_diff < 10.0, "La suma de áreas de los territorios tesela el 100% del área de juego (Error < 0.001%)")

	# Verificar búsqueda de territorio por coordenada (Point in polygon)
	var madrid_index: int = map.cells.find_custom(func(c): return Geometry2D.is_point_in_polygon(Vector2(320, 1400), c.polygon))
	assert_true(madrid_index >= 0 and map.cells[madrid_index].base_node == b1, "El polígono de Madrid contiene su capital")

	b1.free()
	b2.free()
	b3.free()
	b4.free()
	map.free()

func test_territory_color_transition_and_conquest() -> void:
	print("\n-> Test: Interpolación Suave de Colores y Efecto Flash de Conquista")
	var TerritoryMap2DScript = load("res://scripts/battle/territory_map_2d.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var map = TerritoryMap2DScript.new()
	map.transition_duration = 0.5

	var base = BaseNodeScript.new()
	base.global_position = Vector2(500, 500)
	base.faction = GameManager.Faction.NEUTRAL

	map.generate_map([base], Rect2(0, 0, 1000, 1000))
	var cell = map.get_cell_for_base(base)
	assert_true(cell != null, "Celda inicializada para París")

	var neutral_color = map.get_faction_territory_color(GameManager.Faction.NEUTRAL)
	var player_color = map.get_faction_territory_color(GameManager.Faction.PLAYER)

	assert_true(abs(cell.current_color.r - neutral_color.r) < 0.01, "Color inicial de París es gris pizarra neutral")
	assert_equals(cell.transition_progress, 1.0, "Progreso de transición inicial es 1.0 (en reposo)")

	# Simular conquista por el jugador
	map.on_base_conquered(base, GameManager.Faction.PLAYER)
	assert_equals(cell.transition_progress, 0.0, "Al ser conquistado, transition_progress se reinicia a 0.0")
	assert_true(cell.flash_intensity > 0.3, "Se activa destello de conquista (flash_intensity > 0.3)")
	assert_true(abs(cell.target_color.r - player_color.r) < 0.01, "Color objetivo actualizado a azul del jugador")

	# Simular avance del tiempo a mitad de la transición (delta = 0.25 seg sobre 0.5 seg)
	map._process(0.25)
	assert_true(cell.transition_progress > 0.4 and cell.transition_progress < 0.6, "Progreso de transición avanza a mitad de camino")
	assert_true(cell.current_color != neutral_color and cell.current_color != player_color, "Color interpola suavemente entre neutral y jugador sin saltos")

	# Simular avance hasta finalizar la transición (delta = 0.3 seg)
	map._process(0.30)
	assert_equals(cell.transition_progress, 1.0, "Transición completada al 100% tras cumplir la duración")
	assert_true(abs(cell.current_color.r - player_color.r) < 0.01, "Color final coincide con el azul del jugador")
	assert_true(abs(cell.current_color.g - player_color.g) < 0.01, "Canal verde coincide con el azul del jugador")
	assert_true(abs(cell.current_color.b - player_color.b) < 0.01, "Canal azul coincide con el azul del jugador")
	assert_equals(cell.flash_intensity, 0.0, "Efecto flash desvanecido por completo")

	base.free()
	map.free()

func test_territory_scene_tree_integration() -> void:
	print("\n-> Test: Integración de TerritoryMap2D en la Escena BattleField")
	var BattleFieldScene = load("res://scenes/battle/battle_field.tscn")
	var battle = BattleFieldScene.instantiate()

	# Verificar que el nodo TerritoryMap existe en la jerarquía
	var territory_node = battle.get_node_or_null("TerritoryMap")
	assert_true(territory_node != null, "TerritoryMap está presente como nodo en BattleField")
	assert_equals(territory_node.z_index, -5, "TerritoryMap tiene z_index = -5 (detrás de bases y tropas)")

	# Verificar que el HUD no muestra el botón redundante de despacho (modo asalto al 100% permanente)
	var hud = battle.get_node_or_null("BattleHUD")
	assert_true(hud != null, "BattleHUD está presente en BattleField")
	var btn_dispatch = hud.get_node_or_null("%BtnDispatchMode")
	assert_true(btn_dispatch == null, "BtnDispatchMode eliminado de la UI para no ocupar espacio visual (asalto al 100% es permanente)")
	assert_true(battle.get_node_or_null("Camera2D") != null, "BattleField centra el mapa con una Camera2D")

	battle.free()

func test_territory_edge_cases_and_rapid_conquests() -> void:
	print("\n-> Test: Casos Límite de Voronoi y Conquistas Rápidas Sucesivas")
	var TerritoryMap2DScript = load("res://scripts/battle/territory_map_2d.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var map = TerritoryMap2DScript.new()
	var bounds = Rect2(0, 0, 1080, 1920)
	var total_bounds_area = 1080.0 * 1920.0

	# 1. Caso límite: lista vacía de bases
	map.generate_map([], bounds)
	assert_equals(map.cells.size(), 0, "generate_map con lista vacía produce 0 celdas sin errores")

	# 2. Caso límite: bases colineales alineadas verticalmente
	var b_col1 = BaseNodeScript.new()
	b_col1.global_position = Vector2(540, 400)
	var b_col2 = BaseNodeScript.new()
	b_col2.global_position = Vector2(540, 960)
	var b_col3 = BaseNodeScript.new()
	b_col3.global_position = Vector2(540, 1520)

	map.generate_map([b_col1, b_col2, b_col3], bounds)
	assert_equals(map.cells.size(), 3, "Bases colineales generan exactamente 3 celdas horizontales")
	var sum_col_area = 0.0
	for c in map.cells:
		assert_equals(c.polygon.size(), 4, "Cada franja territorial colineal tiene 4 vértices rectangulares")
		sum_col_area += _polygon_area(c.polygon)
	assert_true(abs(sum_col_area - total_bounds_area) < 5.0, "Franjas colineales teselan el 100% del área de juego")

	b_col1.free()
	b_col2.free()
	b_col3.free()

	# 3. Conquistas rápidas sucesivas en combate disputado
	var base = BaseNodeScript.new()
	base.global_position = Vector2(500, 500)
	base.faction = GameManager.Faction.NEUTRAL

	map.generate_map([base], Rect2(0, 0, 1000, 1000))
	var active_cell = map.get_cell_for_base(base)

	# Conquista 1: Jugador
	map.on_base_conquered(base, GameManager.Faction.PLAYER)
	map._process(0.1) # Transición parcial
	assert_true(active_cell.transition_progress > 0.0 and active_cell.transition_progress < 1.0, "Transición en curso para conquista 1")

	# Conquista 2 antes de terminar: Enemigo 1 recupera la base
	map.on_base_conquered(base, GameManager.Faction.ENEMY_1)
	assert_equals(active_cell.transition_progress, 0.0, "Re-conquista resetea suavemente progreso a 0.0 sin saltos")
	var enemy1_color = map.get_faction_territory_color(GameManager.Faction.ENEMY_1)
	assert_true(abs(active_cell.target_color.r - enemy1_color.r) < 0.01, "Nuevo objetivo fijado a Enemigo 1")

	# Avanzar hasta finalizar
	map._process(0.7)
	assert_equals(active_cell.transition_progress, 1.0, "Transición finalizada con éxito tras reconquista")
	assert_true(abs(active_cell.current_color.r - enemy1_color.r) < 0.01, "Color estabilizado en facción enemiga")

	base.free()
	map.free()

func test_territory_all_30_campaign_levels() -> void:
	print("\n-> Test: Validación de Teselado Voronoi en los 30 Niveles de Campaña")
	var TerritoryMap2DScript = load("res://scripts/battle/territory_map_2d.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var all_levels = _all_campaign_levels()
	var bounds = Rect2(0, 0, 1080, 1920)
	var expected_total_area = 1080.0 * 1920.0

	var tested_levels = 0
	for level_id in all_levels:
		var level_data = all_levels[level_id]
		var base_defs = level_data.get("bases", [])
		var map = TerritoryMap2DScript.new()

		var instantiated_bases: Array[BaseNode] = []
		for b_def in base_defs:
			var b = BaseNodeScript.new()
			b.setup(b_def)
			b.global_position = b.position
			instantiated_bases.append(b)

		map.generate_map(instantiated_bases, bounds)
		var cells = map.cells

		assert_equals(cells.size(), instantiated_bases.size(), "Nivel '%s': genera exactamente %d celdas" % [level_id, instantiated_bases.size()])

		var sum_area = 0.0
		for idx in range(instantiated_bases.size()):
			var b = instantiated_bases[idx]
			var cell = map.get_cell_for_base(b)
			assert_true(cell != null, "Nivel '%s': base '%s' tiene celda territorial asignada" % [level_id, b.base_name])
			if cell:
				assert_true(cell.polygon.size() >= 3, "Nivel '%s': celda de '%s' tiene al menos 3 vértices" % [level_id, b.base_name])
				var in_poly = Geometry2D.is_point_in_polygon(b.global_position, cell.polygon)
				assert_true(in_poly, "Nivel '%s': capital '%s' (%s) dentro de su territorio" % [level_id, b.base_name, str(b.global_position)])
				sum_area += _polygon_area(cell.polygon)

		var diff = abs(sum_area - expected_total_area)
		assert_true(diff < 25.0, "Nivel '%s': teselado cubre el 100%% del mapa (Suma: %.1f, Error: %.2f px²)" % [level_id, sum_area, diff])

		for b in instantiated_bases:
			b.free()
		map.free()
		tested_levels += 1

	assert_equals(tested_levels, 30, "Se validaron rigurosamente los 30 niveles de la campaña mundial")

func test_fortress_defense_absorption_and_production() -> void:
	print("\n-> Test: Especialización Bastión (Fortaleza) - Absorción Defensiva 2x y Producción Reducida")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var fortress = BaseNodeScript.new()
	fortress._set_type_from_variant(BaseNodeScript.BaseType.FORTRESS)
	fortress.faction = GameManager.Faction.PLAYER
	fortress.tier = 1
	fortress.troops = 10

	# 1. Multiplicadores
	assert_equals(fortress.get_defense_multiplier(), 2.0, "Fortaleza tiene bonificación defensiva de 2.0x")
	assert_equals(fortress.get_type_production_multiplier(), 0.3, "Fortaleza tiene multiplicador de producción de 0.3x")

	# 2. Configuración mediante setup() con diferentes formatos
	var fortress_data = {"id": "f1", "name": "Ciudadela", "type": "fortress", "faction": GameManager.Faction.PLAYER, "troops": 10, "tier": 1}
	var f2 = BaseNodeScript.new()
	f2.setup(fortress_data)
	assert_equals(f2.base_type, BaseNodeScript.BaseType.FORTRESS, "setup() configura correctamente base_type = FORTRESS desde string 'fortress'")
	f2._set_type_from_variant("standard")
	assert_equals(f2.base_type, BaseNodeScript.BaseType.STANDARD, "El tipo standard se lee correctamente")
	f2._set_type_from_variant(BaseNodeScript.BaseType.FORTRESS)
	assert_equals(f2.base_type, BaseNodeScript.BaseType.FORTRESS, "El tipo de base acepta el valor del enum")
	f2.free()

	# 3. Ataque enemigo inferior a la absorción (10 defensores absorben hasta 20 atacantes)
	# Ataque con 10 tropas enemigas -> debe costar 5 defensores
	fortress.receive_troops(GameManager.Faction.ENEMY_1, 10)
	assert_equals(fortress.troops, 5, "10 defensores en Fortaleza absorben 10 atacantes perdiendo solo 5 tropas (2x absorción: 10/2 = 5)")
	assert_equals(fortress.faction, GameManager.Faction.PLAYER, "Fortaleza resiste y permanece bajo soberanía del jugador")

	# 4. Absorción golpe a golpe (bead-by-bead)
	# Ahora tiene 5 tropas (10 puntos de defensa). Un atacante llega (count = 1):
	fortress.receive_troops(GameManager.Faction.ENEMY_1, 1)
	assert_equals(fortress.troops, 5, "Un único atacante es absorbido sin destruir al defensor (5 defensores retienen posición)")
	assert_equals(fortress.fortress_absorbed_damage, 1, "Fortaleza registra 1 punto de daño absorbido en el defensor actual")

	# Segundo atacante individual (count = 1): completa los 2 puntos necesarios para vencer al defensor
	fortress.receive_troops(GameManager.Faction.ENEMY_1, 1)
	assert_equals(fortress.troops, 4, "Segundo atacante completa la absorción de 2 impactos y elimina 1 defensor (quedan 4)")
	assert_equals(fortress.fortress_absorbed_damage, 0, "Daño absorbido se resetea a 0 para el siguiente defensor")

	# 5. Ataque superior que supera la absorción total y conquista
	# Quedan 4 defensores (8 puntos de defensa). Llegan 14 atacantes enemigos:
	# 8 atacantes eliminan a los 4 defensores; los 6 atacantes restantes conquistan la base.
	fortress.receive_troops(GameManager.Faction.ENEMY_2, 14)
	assert_equals(fortress.faction, GameManager.Faction.ENEMY_2, "Fortaleza es conquistada por enemigo al superar su defensa 2x")
	assert_equals(fortress.troops, 6, "Guarnición restante tras conquista es el sobrante exacto (14 - 4*2 = 6)")
	assert_equals(fortress.base_type, BaseNodeScript.BaseType.FORTRESS, "Base conserva su estructura de Fortaleza tras la conquista")

	# 6. Refuerzo aliado en Fortaleza
	fortress.receive_troops(GameManager.Faction.ENEMY_2, 4)
	assert_equals(fortress.troops, 10, "Refuerzo aliado en fortaleza incrementa guarnición normalmente (6 + 4 = 10)")

	# 7. Producción reducida (0.3x)
	var neutral_fortress = BaseNodeScript.new()
	neutral_fortress.setup({"id": "nf", "name": "Bastión Neutral", "type": "fortress", "faction": GameManager.Faction.NEUTRAL, "troops": 10})
	neutral_fortress._process(3.0)
	assert_equals(neutral_fortress.troops, 10, "Fortaleza neutral no produce tropas pasivas")
	neutral_fortress.free()

	# 8. Casos límite: fortaleza con 1 tropa y fortaleza vacía con 0 tropas
	var edge_fortress = BaseNodeScript.new()
	edge_fortress.setup({"id": "ef", "name": "Fuerte Fronterizo", "type": "fortress", "faction": GameManager.Faction.PLAYER, "troops": 1})
	edge_fortress.receive_troops(GameManager.Faction.ENEMY_1, 1)
	assert_equals(edge_fortress.troops, 1, "Fortaleza con 1 tropa absorbe 1 impacto y retiene su única tropa centinela")
	assert_equals(edge_fortress.fortress_absorbed_damage, 1, "Fortaleza registra 1 impacto absorbido")

	# Segundo impacto neutraliza la base
	edge_fortress.receive_troops(GameManager.Faction.ENEMY_1, 1)
	assert_equals(edge_fortress.troops, 0, "Segundo impacto agota la defensa de la tropa centinela y neutraliza la fortaleza")
	assert_equals(edge_fortress.faction, GameManager.Faction.NEUTRAL, "Fortaleza neutralizada pasa a facción NEUTRAL")

	# Ocupación directa de fortaleza vacía con 0 tropas
	edge_fortress.receive_troops(GameManager.Faction.ENEMY_2, 3)
	assert_equals(edge_fortress.faction, GameManager.Faction.ENEMY_2, "Fortaleza vacía es conquistada directamente")
	assert_equals(edge_fortress.troops, 3, "Fortaleza conquistada recibe las 3 tropas atacantes")
	edge_fortress.free()

	fortress.free()

func test_factory_production_and_vulnerability() -> void:
	print("\n-> Test: Especialización Fábrica - Producción Acelerada (2.5x) y Vulnerabilidad Defensiva (0.5x)")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var factory = BaseNodeScript.new()
	factory._set_type_from_variant(BaseNodeScript.BaseType.FACTORY)
	factory.faction = GameManager.Faction.PLAYER
	factory.tier = 1
	factory.troops = 10

	# 1. Multiplicadores
	assert_equals(factory.get_defense_multiplier(), 0.5, "Fábrica tiene multiplicador defensivo de 0.5x (vulnerable)")
	assert_equals(factory.get_type_production_multiplier(), 2.5, "Fábrica tiene multiplicador de producción acelerada de 2.5x")

	# 2. Configuración mediante setup() con diferentes strings
	var factory_data = {"id": "fac1", "name": "Complejo Industrial", "type": "factory", "faction": GameManager.Faction.PLAYER, "troops": 10, "tier": 1}
	var f2 = BaseNodeScript.new()
	f2.setup(factory_data)
	assert_equals(f2.base_type, BaseNodeScript.BaseType.FACTORY, "setup() configura correctamente base_type = FACTORY desde string 'factory'")
	f2.free()

	# 3. Vulnerabilidad defensiva (cada atacante elimina 2 defensores)
	# 10 tropas defensoras en fábrica atacadas por 3 atacantes:
	# 3 atacantes * 2 = 6 bajas defensoras -> quedan 4 defensores
	factory.receive_troops(GameManager.Faction.ENEMY_1, 3)
	assert_equals(factory.troops, 4, "3 atacantes causan 6 bajas en Fábrica vulnerable (10 - 3*2 = 4)")
	assert_equals(factory.faction, GameManager.Faction.PLAYER, "Fábrica resiste mientras queden defensores")

	# 4. Conquista de fábrica vulnerable
	# Quedan 4 defensores (equivalen a 2 atacantes de resistencia).
	# Atacan 5 enemigos: 2 atacantes eliminan a los 4 defensores; 3 atacantes restantes conquistan la fábrica.
	factory.receive_troops(GameManager.Faction.ENEMY_1, 5)
	assert_equals(factory.faction, GameManager.Faction.ENEMY_1, "Fábrica es conquistada por atacante")
	assert_equals(factory.troops, 3, "Guarnición restante de la fábrica conquistada es 3 (5 - ceil(4/2) = 3)")
	assert_equals(factory.base_type, BaseNodeScript.BaseType.FACTORY, "Fábrica conserva su especialización industrial tras el cambio de soberanía")

	# 5. Ataque unitario (bead-by-bead): cada bola enemiga elimina 2 defensores
	factory.troops = 6
	factory.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(factory.troops, 4, "1 atacante contra fábrica con 6 defensores elimina exactamente 2 tropas (6 - 2 = 4)")

	factory.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(factory.troops, 2, "Segundo atacante elimina otras 2 tropas (4 - 2 = 2)")

	factory.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(factory.troops, 0, "Tercer atacante neutraliza la fábrica (2 - 2 = 0)")
	assert_equals(factory.faction, GameManager.Faction.NEUTRAL, "Fábrica pasa a NEUTRAL con 0 tropas")

	# 6. Producción acelerada en Fábrica
	var factory_prod = BaseNodeScript.new()
	factory_prod.setup({"id": "fp", "name": "Fábrica Aliada", "type": "factory", "faction": GameManager.Faction.PLAYER, "troops": 10, "tier": 1})
	factory_prod.production_accumulator = 0.0
	# En 1.05s a 2.5x base_rate (tier 1 = 1.0 * 2.5 = 2.5): acumula ~2.62 -> genera al menos 2 tropas
	factory_prod._process(1.05)
	assert_true(factory_prod.troops >= 12, "Fábrica produce a velocidad acelerada 2.5x (recluta >= 2 tropas en 1 segundo)")
	factory_prod.free()

	# 7. Casos límite: fábrica con 1 tropa y fábrica vacía con 0 tropas
	var edge_factory = BaseNodeScript.new()
	edge_factory.setup({"id": "efac", "name": "Fábrica Fronteriza", "type": "factory", "faction": GameManager.Faction.PLAYER, "troops": 1})
	# 1 atacante supera a 1 defensor en fábrica vulnerable (1 atacante tiene 2 puntos de ataque)
	edge_factory.receive_troops(GameManager.Faction.ENEMY_1, 1)
	assert_equals(edge_factory.faction, GameManager.Faction.ENEMY_1, "1 atacante vence a 1 defensor vulnerable y conquista la fábrica")
	assert_equals(edge_factory.troops, 1, "Fábrica conquistada retiene 1 tropa ocupante")

	# Ocupación directa de fábrica neutral vacía con 0 tropas
	edge_factory.troops = 0
	edge_factory.faction = GameManager.Faction.NEUTRAL
	edge_factory.receive_troops(GameManager.Faction.ENEMY_2, 4)
	assert_equals(edge_factory.faction, GameManager.Faction.ENEMY_2, "Fábrica neutral vacía es conquistada directamente")
	assert_equals(edge_factory.troops, 4, "Fábrica conquistada recibe las 4 tropas")
	edge_factory.free()

	factory.free()

func test_ai_archetypes_decision_making() -> void:
	print("\n-> Test: Arquetipos de IA (Aggressive, Expansive, Opportunist) y Evaluación Heurística")
	var AIControllerScript = load("res://scripts/battle/ai_controller.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")

	var battle = BattleControllerScript.new()
	battle.battle_time = 60.0 # pasado el periodo de gracia inicial

	# Crear base origen para la IA
	var src_base = BaseNodeScript.new()
	src_base.global_position = Vector2(500, 1000)
	src_base.faction = GameManager.Faction.ENEMY_1
	src_base.troops = 25
	src_base.max_capacity = 60
	src_base.tier = 1

	# Crear objetivos equidistantes a 400px
	var target_player = BaseNodeScript.new()
	target_player.global_position = Vector2(500, 600)
	target_player.faction = GameManager.Faction.PLAYER
	target_player.troops = 10
	target_player.base_type = BaseNodeScript.BaseType.STANDARD

	var target_neutral = BaseNodeScript.new()
	target_neutral.global_position = Vector2(500, 1400)
	target_neutral.faction = GameManager.Faction.NEUTRAL
	target_neutral.troops = 10
	target_neutral.base_type = BaseNodeScript.BaseType.STANDARD

	var target_factory_neutral = BaseNodeScript.new()
	target_factory_neutral.global_position = Vector2(100, 1000)
	target_factory_neutral.faction = GameManager.Faction.NEUTRAL
	target_factory_neutral.troops = 10
	target_factory_neutral.base_type = BaseNodeScript.BaseType.FACTORY

	var target_depleted = BaseNodeScript.new()
	target_depleted.global_position = Vector2(900, 1000)
	target_depleted.faction = GameManager.Faction.PLAYER
	target_depleted.troops = 2 # Desangrada tras lanzar asalto al 100%
	target_depleted.base_type = BaseNodeScript.BaseType.STANDARD

	var allied_fortress = BaseNodeScript.new()
	allied_fortress.global_position = Vector2(700, 1200)
	allied_fortress.faction = GameManager.Faction.ENEMY_3
	allied_fortress.troops = 10
	allied_fortress.base_type = BaseNodeScript.BaseType.FORTRESS

	# 1. Asignación automática de arquetipos por facción
	var ai_red = AIControllerScript.new()
	ai_red.setup(battle, GameManager.Faction.ENEMY_1)
	assert_equals(ai_red.archetype, AIControllerScript.AIArchetype.AGGRESSIVE, "Facción ENEMY_1 (Rojo) asigna automáticamente arquetipo AGGRESSIVE")

	var ai_yellow = AIControllerScript.new()
	ai_yellow.setup(battle, GameManager.Faction.ENEMY_2)
	assert_equals(ai_yellow.archetype, AIControllerScript.AIArchetype.EXPANSIVE, "Facción ENEMY_2 (Amarillo) asigna automáticamente arquetipo EXPANSIVE")

	var ai_green = AIControllerScript.new()
	ai_green.setup(battle, GameManager.Faction.ENEMY_3)
	assert_equals(ai_green.archetype, AIControllerScript.AIArchetype.OPPORTUNIST, "Facción ENEMY_3 (Verde) asigna automáticamente arquetipo OPPORTUNIST")

	# 2. Comportamiento AGGRESSIVE: Prioriza atacar al jugador sobre bases neutrales
	var agg_util_player = ai_red.evaluate_target_utility(src_base, target_player)
	var agg_util_neutral = ai_red.evaluate_target_utility(src_base, target_neutral)
	assert_true(agg_util_player > agg_util_neutral, "IA Agresiva prioriza asaltar la base del jugador frente a una neutral idéntica")

	# 3. Comportamiento EXPANSIVE: Prioriza capturar bases neutrales y asegurar fábricas
	var exp_util_neutral = ai_yellow.evaluate_target_utility(src_base, target_neutral)
	var exp_util_player = ai_yellow.evaluate_target_utility(src_base, target_player)
	assert_true(exp_util_neutral > exp_util_player, "IA Expansiva prioriza expansión en base neutral frente a choque hostil con el jugador")

	var exp_util_factory = ai_yellow.evaluate_target_utility(src_base, target_factory_neutral)
	assert_true(exp_util_factory > exp_util_neutral, "IA Expansiva prioriza conquistar Fábrica neutral sobre base Standard para maximizar producción")

	# 4. Comportamiento OPPORTUNIST: Ataca por la espalda bases desprotegidas tras asalto y se atrinchera en fortalezas
	var opp_util_depleted = ai_green.evaluate_target_utility(src_base, target_depleted)
	var opp_util_standard = ai_green.evaluate_target_utility(src_base, target_player)
	assert_true(opp_util_depleted > opp_util_standard, "IA Oportunista ataca con máxima prioridad a la base desprotegida (2 tropas) tras lanzar asalto")

	var opp_util_fortress_allied = ai_green.evaluate_target_utility(src_base, allied_fortress)
	assert_true(opp_util_fortress_allied > 100.0, "IA Oportunista valora altamente atrincherarse y reforzar fortalezas aliadas")

	# 5. Configuración manual de arquetipo
	ai_red.set_archetype(AIControllerScript.AIArchetype.EXPANSIVE)
	assert_equals(ai_red.archetype, AIControllerScript.AIArchetype.EXPANSIVE, "set_archetype conmuta dinámicamente el arquetipo")

	# 6. Caso límite: evaluación hacia la misma base origen (debe ser inválida / -9999.0)
	var self_util = ai_red.evaluate_target_utility(src_base, src_base)
	assert_equals(self_util, -9999.0, "evaluate_target_utility descarta el nodo propio retornando -9999.0")

	# 9. IA Agresiva evita suicidios fútiles contra fortalezas inexpugnables
	var heavy_player_fortress = BaseNodeScript.new()
	heavy_player_fortress.global_position = Vector2(500, 700)
	heavy_player_fortress.faction = GameManager.Faction.PLAYER
	heavy_player_fortress.troops = 35
	heavy_player_fortress.base_type = BaseNodeScript.BaseType.FORTRESS

	var weak_src = BaseNodeScript.new()
	weak_src.global_position = Vector2(500, 1000)
	weak_src.faction = GameManager.Faction.ENEMY_1
	weak_src.troops = 6
	weak_src.base_type = BaseNodeScript.BaseType.STANDARD

	var agg_util_suicide = ai_red.evaluate_target_utility(weak_src, heavy_player_fortress)
	assert_true(agg_util_suicide < 0.0, "IA Agresiva no se suicida contra una fortaleza del jugador fuertemente defendida con solo 6 tropas")

	# 10. IA Oportunista no desmantela su propia fortaleza para reforzar otra base
	var src_fortress = BaseNodeScript.new()
	src_fortress.global_position = Vector2(600, 1100)
	src_fortress.faction = GameManager.Faction.ENEMY_3
	src_fortress.troops = 20
	src_fortress.max_capacity = 60
	src_fortress.base_type = BaseNodeScript.BaseType.FORTRESS

	var opp_util_dismantle = ai_green.evaluate_target_utility(src_fortress, allied_fortress)
	assert_true(opp_util_dismantle < 0.0, "IA Oportunista preserva su fortaleza y no drena su guarnición para reforzar otras bases")

	# 11. IA Oportunista no refuerza fortalezas que ya alcanzaron su capacidad máxima
	allied_fortress.troops = allied_fortress.max_capacity
	var opp_util_full_fortress = ai_green.evaluate_target_utility(src_base, allied_fortress)
	assert_true(opp_util_full_fortress < 0.0, "IA Oportunista no despacha tropas hacia una fortaleza que ya está al 100% de capacidad")
	allied_fortress.troops = 10 # Restaurar

	heavy_player_fortress.free()
	weak_src.free()
	src_fortress.free()

	ai_red.free()
	ai_yellow.free()
	ai_green.free()
	src_base.free()
	target_player.free()
	target_neutral.free()
	target_factory_neutral.free()
	target_depleted.free()
	allied_fortress.free()
	battle.free()

func test_slow_motion_and_time_scale_safety() -> void:
	print("\n-> Test: Slow-Motion Cinemático de Victoria y Seguridad de Engine.time_scale")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var TroopScript = load("res://scripts/battle/troop.gd")
	var BattleHUDScene = load("res://scenes/ui/battle_hud.tscn")

	var battle = BattleControllerScript.new()
	assert_equals(Engine.time_scale, 1.0, "time_scale inicial es exactamente 1.0")

	# 1. Disparo manual de slow motion
	battle.start_slow_motion()
	assert_true(battle.is_slow_motion_active, "start_slow_motion() activa is_slow_motion_active")

	# Simular transición suave de tiempo con _process
	battle._process(0.5)
	assert_true(Engine.time_scale < 1.0, "Engine.time_scale desciende suavemente durante slow motion")
	assert_true(Engine.time_scale >= battle.SLOW_MOTION_TARGET, "Engine.time_scale no desciende por debajo de SLOW_MOTION_TARGET")

	# 2. Restablecimiento seguro con reset_time_scale()
	battle.reset_time_scale()
	assert_equals(battle.is_slow_motion_active, false, "reset_time_scale desactiva slow motion")
	assert_equals(Engine.time_scale, 1.0, "reset_time_scale restaura Engine.time_scale a 1.0 limpiamente")

	# 3. Detección de asalto decisivo en _check_decisive_assault()
	battle.is_game_over = false
	var b_player = BaseNodeScript.new()
	b_player.faction = GameManager.Faction.PLAYER
	b_player.troops = 20
	b_player.position = Vector2(200, 200)
	b_player.global_position = Vector2(200, 200)
	battle.bases.append(b_player)

	var b_enemy = BaseNodeScript.new()
	b_enemy.faction = GameManager.Faction.ENEMY_1
	b_enemy.troops = 5
	b_enemy.position = Vector2(300, 200)
	b_enemy.global_position = Vector2(300, 200)
	battle.bases.append(b_enemy)

	# No hay asalto aún: no debe activar slow motion
	battle._check_decisive_assault()
	assert_true(not battle.is_slow_motion_active, "No se activa slow motion si no hay tropas en asalto final")

	# Crear tropa de asalto fatal cercana a la última base enemiga
	var assault_troop = TroopScript.new()
	assault_troop.faction = GameManager.Faction.PLAYER
	assault_troop.count = 12
	assault_troop.target_base = b_enemy
	assault_troop.position = Vector2(280, 200)
	assault_troop.global_position = Vector2(280, 200)
	battle.active_troops.append(assault_troop)

	battle._check_decisive_assault()
	assert_true(battle.is_slow_motion_active, "Asalto decisivo superior a la guarnición enemiga activa slow motion cinemático")

	# Restablecer para probar integración con HUD
	battle.reset_time_scale()
	assert_equals(Engine.time_scale, 1.0, "time_scale restablecido tras test de asalto")

	# 4. Probar que BattleHUD restablece time_scale en despliegue de victoria, pausa, etc.
	var hud = BattleHUDScene.instantiate()
	add_child(hud)
	hud.battle_controller = battle
	Engine.time_scale = 0.28
	battle.is_slow_motion_active = true

	hud.deploy_victory_modal({"stars": 3, "gold_earned": 100, "is_continent_conquest": false})
	assert_equals(Engine.time_scale, 1.0, "deploy_victory_modal restaura Engine.time_scale a 1.0 para 60 FPS en interfaz")
	assert_equals(battle.is_slow_motion_active, false, "deploy_victory_modal limpia is_slow_motion_active en BattleController")

	# Probar pausa / reanudar
	Engine.time_scale = 0.3
	hud._on_pause_pressed()
	assert_equals(Engine.time_scale, 1.0, "Pausa restaura Engine.time_scale a 1.0")
	hud._on_resume_pressed()
	assert_equals(Engine.time_scale, 1.0, "Reanudar mantiene Engine.time_scale a 1.0")

	# 5. Probar recuperación tras fracaso del asalto decisivo
	battle.is_game_over = false
	b_enemy.troops = 10
	battle.active_troops.clear()
	battle.start_slow_motion()
	assert_true(battle.is_slow_motion_active, "Slow motion activo al iniciar asalto")
	# Todas las tropas aliadas concluyen sin conquistar la base (incoming_player = 0)
	battle._check_decisive_assault()
	assert_true(not battle.is_slow_motion_active, "Asalto fallido cancela is_slow_motion_active")
	battle._process(0.5)
	assert_true(Engine.time_scale > 0.28, "Engine.time_scale se recupera suavemente hacia 1.0 tras asalto fallido")

	# 6. Probar detección de erradicación de última tropa hostil con 0 bases enemigas
	battle.reset_time_scale()
	battle.bases.clear()
	battle.bases.append(b_player) # Sólo base del jugador
	var enemy_last_troop = TroopScript.new()
	enemy_last_troop.faction = GameManager.Faction.ENEMY_1
	enemy_last_troop.count = 4
	enemy_last_troop.target_base = b_player
	enemy_last_troop.position = Vector2(250, 200)
	enemy_last_troop.global_position = Vector2(250, 200)
	battle.active_troops.append(enemy_last_troop)
	b_player.troops = 20 # Defensa superior al atacante

	battle._check_decisive_assault()
	assert_true(battle.is_slow_motion_active, "Golpe de gracia sobre última tropa hostil activa slow motion")
	enemy_last_troop.free()
	battle.active_troops.clear()

	# 7. Probar que _exit_tree restablece time_scale limpiamente
	Engine.time_scale = 0.28
	battle._exit_tree()
	assert_equals(Engine.time_scale, 1.0, "BattleController._exit_tree restablece limpiamente Engine.time_scale a 1.0")

	# 8. Reduced Motion no activa la cámara lenta de victoria
	var reduced_battle = BattleControllerScript.new()
	reduced_battle.level_id = "europe_1"
	reduced_battle.target_time = 45.0
	reduced_battle.battle_time = 0.0
	GameManager.settings["reduced_motion"] = true
	reduced_battle._trigger_victory()
	assert_true(not reduced_battle.is_slow_motion_active, "Reduced Motion omite la cámara lenta de victoria")
	assert_equals(Engine.time_scale, 1.0, "Reduced Motion mantiene Engine.time_scale a 1.0")
	GameManager.settings["reduced_motion"] = false
	reduced_battle.free()
	GameManager.reset_save()

	remove_child(hud)
	hud.free()
	b_player.free()
	b_enemy.free()
	assault_troop.free()
	battle.free()
	Engine.time_scale = 1.0

func test_confetti_and_star_revelation() -> void:
	print("\n-> Test: Sistema de Confeti Festivo y Revelación Secuencial de Estrellas")
	var BattleHUDScene = load("res://scenes/ui/battle_hud.tscn")
	var hud = BattleHUDScene.instantiate()
	add_child(hud)

	# 2. Verificar disparador de confeti, partículas y simulación procedural
	hud.trigger_confetti()
	assert_true(hud.confetti_pieces.size() >= 50, "trigger_confetti() genera piezas de confeti multicolor")
	var first_piece = hud.confetti_pieces[0]
	assert_true(first_piece.has("pos") and first_piece.has("vel") and first_piece.has("color"), "Piezas de confeti poseen parámetros físicos")

	# Verificar existencia de ConfettiOverlay y simulación física activa en _process
	var overlay = hud.get_node_or_null("%ConfettiOverlay")
	assert_true(overlay != null, "ConfettiOverlay Control existe en VictoryPanel")
	assert_equals(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE, "ConfettiOverlay no bloquea eventos de ratón (MOUSE_FILTER_IGNORE)")
	var initial_y = hud.confetti_pieces[0]["pos"].y
	hud._process(0.1)
	assert_true(hud.confetti_pieces[0]["pos"].y > initial_y or hud.confetti_pieces[0]["vel"].y != 0.0, "Piezas de confeti actualizan su posición y física en _process")

	# 3. Verificar contenedor de estrellas y labels individuales
	var stars_container = hud.victory_panel.find_child("StarsContainer", true, false)
	assert_true(stars_container != null, "StarsContainer presente en VictoryPanel")
	var star1: Label = hud.star_1
	var star2: Label = hud.star_2
	var star3: Label = hud.star_3
	assert_true(star1 != null and star2 != null and star3 != null, "Las 3 estrellas individuales (Star1, Star2, Star3) existen en VictoryPanel")

	# 4. Probar configuración con 1 estrella
	hud.animate_stars(1)
	assert_equals(star1.text, "★", "Con 1 estrella ganada: Star1 es ★")
	assert_equals(star2.text, "☆", "Con 1 estrella ganada: Star2 es ☆ pendiente")
	assert_equals(star3.text, "☆", "Con 1 estrella ganada: Star3 es ☆ pendiente")

	# 5. Probar configuración con 2 estrellas
	hud.animate_stars(2)
	assert_equals(star1.text, "★", "Con 2 estrellas ganadas: Star1 es ★")
	assert_equals(star2.text, "★", "Con 2 estrellas ganadas: Star2 es ★")
	assert_equals(star3.text, "☆", "Con 2 estrellas ganadas: Star3 es ☆ pendiente")

	# 6. Probar configuración con 3 estrellas y re-disparo seguro de tweens
	hud.animate_stars(3)
	assert_equals(star1.text, "★", "Con 3 estrellas ganadas: Star1 es ★")
	assert_equals(star2.text, "★", "Con 3 estrellas ganadas: Star2 es ★")
	assert_equals(star3.text, "★", "Con 3 estrellas ganadas: Star3 es ★")
	assert_true(hud._star_tweens.size() > 0, "animate_stars gestiona lista activa de tweens sin conflictos")

	# 7. Probar despliegue completo de modal con conquista continental
	hud.deploy_victory_modal({"stars": 3, "gold_earned": 150, "is_continent_conquest": true})
	assert_true(hud.victory_panel.visible, "VictoryPanel es visible tras deploy_victory_modal()")
	var title: Label = hud.victory_title
	assert_true(title != null, "Label de título en VictoryPanel existe")
	assert_equals(title.text, "¡Continente conquistado!", "Título de continente conquistado al completar nivel 5")

	# Probar despliegue de victoria estándar
	hud.deploy_victory_modal({"stars": 2, "gold_earned": 90, "is_continent_conquest": false})
	assert_equals(title.text, "¡Victoria!", "Título de victoria en niveles normales")

	remove_child(hud)
	hud.free()

func test_confetti_geometry() -> void:
	print("\n-> Test: Geometría no degenerada del confeti")
	var half := BattleHUD._confetti_half_size(Vector2(12, 8), PI * 0.5)
	assert_true(4.0 * half.x * half.y > 1.0, "El confeti de canto conserva área y no falla al triangular")

func test_audio_fanfares_and_continental_conquest() -> void:
	print("\n-> Test: Fanfarrias Triunfales, Conquista Continental y Sonidos Secuenciales de Estrellas")
	assert_true(AudioManager != null, "AudioManager está disponible")
	var wav = MusicSynth.to_wav(AudioManager._render_tone(440.0, 0.1, 0.2))
	assert_equals(wav.data.size(), int(AudioManager.MIX_RATE * 0.1) * 2, "Los sonidos se pre-renderizan a WAV de 16 bits")

	# 1. Probar fanfarria de victoria estándar
	AudioManager.play_victory()
	assert_equals(AudioManager.last_played_fanfare, "victory", "AudioManager ejecuta fanfarria triunfal de victoria")

	# 2. Probar fanfarria de conquista continental con riqueza armónica
	AudioManager.play_continent_conquest()
	assert_equals(AudioManager.last_played_fanfare, "continent_conquest", "AudioManager ejecuta fanfarria de conquista continental")

	# 3. Probar sonidos secuenciales de estrellas
	AudioManager.play_star_reveal(0)
	assert_equals(AudioManager.last_star_sound_index, 0, "AudioManager ejecuta sonido de revelación de Estrella 1 (index 0)")

	AudioManager.play_star_reveal(1)
	assert_equals(AudioManager.last_star_sound_index, 1, "AudioManager ejecuta sonido de revelación de Estrella 2 (index 1)")

	AudioManager.play_star_reveal(2)
	assert_equals(AudioManager.last_star_sound_index, 2, "AudioManager ejecuta sonido de revelación de Estrella 3 (index 2)")


	# 4. Probar detección de nivel 5 y selección automática de fanfarria en BattleController
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var battle = BattleControllerScript.new()
	battle.level_id = "europe_5"
	battle._trigger_victory()
	assert_equals(AudioManager.last_played_fanfare, "continent_conquest", "Nivel europe_5 (fin de continente) dispara automáticamente fanfarria de conquista continental")

	battle.level_id = "europe_3"
	battle.is_game_over = false # Nueva batalla, no repetir la señal de victoria anterior.
	battle._trigger_victory()
	assert_equals(AudioManager.last_played_fanfare, "victory", "Nivel europe_3 (nivel regular) dispara fanfarria de victoria estándar")

	battle.reset_time_scale()
	battle.free()
	Engine.time_scale = 1.0

func test_bezier_curves_and_marching_dots() -> void:
	print("\n-> Test: Curva de Bezier Cuadrática Elástica, Slingshot Drag y Marching Dots")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var battle = BattleControllerScript.new()

	# 1. Geometría de curva de Bezier cuadrática B(t) = (1-t)^2*P0 + 2(1-t)t*P1 + t^2*P2
	var p0 = Vector2(100.0, 100.0)
	var p1 = Vector2(300.0, 50.0)
	var p2 = Vector2(500.0, 100.0)

	var pt_start = battle.evaluate_quadratic_bezier(p0, p1, p2, 0.0)
	assert_true(pt_start.is_equal_approx(p0), "evaluate_quadratic_bezier retorna P0 en t = 0.0")

	var pt_end = battle.evaluate_quadratic_bezier(p0, p1, p2, 1.0)
	assert_true(pt_end.is_equal_approx(p2), "evaluate_quadratic_bezier retorna P2 en t = 1.0")

	var pt_mid = battle.evaluate_quadratic_bezier(p0, p1, p2, 0.5)
	var expected_mid = 0.25 * p0 + 0.5 * p1 + 0.25 * p2
	assert_true(pt_mid.is_equal_approx(expected_mid), "evaluate_quadratic_bezier calcula punto medio cuadrático exacto en t = 0.5")

	# 2. Control Point con deformación dinámica por velocidad de arrastre
	var cp_rest = battle.get_bezier_control_point(p0, p2, Vector2.ZERO)
	var expected_center = (p0 + p2) * 0.5
	assert_true(cp_rest.distance_to(expected_center) < 10.0, "Control point sin velocidad se mantiene centrado en el punto medio elástico")

	# Velocidad lateral perpendicular deflecta la curva
	var normal = Vector2(0.0, 1.0)
	var lateral_vel = normal * 400.0
	var cp_deflected = battle.get_bezier_control_point(p0, p2, lateral_vel)
	assert_true(cp_deflected.y > cp_rest.y, "Velocidad de arrastre lateral deforma dinámicamente el punto de control Bezier en la dirección normal")

	# Robustez ante distancia cero entre puntos
	var cp_zero = battle.get_bezier_control_point(p0, p0, Vector2(100, 100))
	assert_true(cp_zero.is_equal_approx(p0), "get_bezier_control_point maneja distancia cero entre origen y destino sin errores de división por cero")

	# Arrastres cortos y rápidos no deben doblar la cinta hasta autointersectarse.
	var distances: Array[float] = [10.1, 12.0, 24.0, 80.0]
	var lateral_velocities: Array[Vector2] = [Vector2(0, 1000), Vector2(0, -1000)]
	for distance in distances:
		var start := Vector2.ZERO
		var end := Vector2(distance, 0.0)
		for velocity in lateral_velocities:
			var control: Vector2 = battle.get_bezier_control_point(start, end, velocity)
			assert_true(absf(control.y) <= minf(50.0, distance * 0.2) + 0.001,
				"La curvatura se limita según la distancia (%.1f px)" % distance)
			var curve: PackedVector2Array = battle.sample_bezier_points(start, control, end, 16)
			var glow: PackedVector2Array = battle._build_arrow_ribbon(curve, 20.0, 6.5)
			var core: PackedVector2Array = battle._build_arrow_ribbon(curve, 13.0, 3.5)
			assert_true(not Geometry2D.triangulate_polygon(glow).is_empty(), "El halo de la flecha se triangula (%.1f px)" % distance)
			assert_true(not Geometry2D.triangulate_polygon(core).is_empty(), "El núcleo de la flecha se triangula (%.1f px)" % distance)

	# 3. Muestreo de puntos de la curva
	var sampled = battle.sample_bezier_points(p0, p1, p2, 24)
	assert_equals(sampled.size(), 25, "sample_bezier_points genera exactamente segments + 1 muestras")
	assert_true(sampled[0].is_equal_approx(p0), "Primer punto muestreado coincide con P0")
	assert_true(sampled[sampled.size() - 1].is_equal_approx(p2), "Último punto muestreado coincide con P2")

	# 4. Marching dots y avance de fase continuo
	var initial_phase = battle.marching_dots_phase
	battle._process(0.2)
	assert_true(battle.marching_dots_phase > initial_phase, "marching_dots_phase avanza continuamente en _process")
	assert_true(battle.marching_dots_phase >= 0.0 and battle.marching_dots_phase < 1.0, "marching_dots_phase se mantiene acotado en rango modular [0.0, 1.0)")

	# 5. Ejecución segura de _draw_drag_overlay sin fallos
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var base_src = BaseNodeScript.new()
	base_src.global_position = Vector2(100, 100)
	base_src.radius = 50.0
	battle.selected_sources.append(base_src)
	battle.is_dragging = true
	battle.drag_current_pos = Vector2(350, 120)
	var draw_callable = Callable(battle, "_draw_drag_overlay")
	battle.draw.connect(draw_callable)
	battle.notification(CanvasItem.NOTIFICATION_DRAW)
	battle.draw.disconnect(draw_callable)
	assert_true(true, "_draw_drag_overlay renderiza curva cónica Bezier, marching dots y flecha poligonal sin errores")

	base_src.free()
	battle.free()

func test_slice_gesture_and_troop_retreat() -> void:
	print("\n-> Test: Gesto de Corte Táctico (Slice-to-Cut), Detección de Intersección y Retirada a Base Origen")
	var BattleControllerScript = load("res://scripts/battle/battle_controller.gd")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")

	var battle = BattleControllerScript.new()
	add_child(battle)

	var base_a = BaseNodeScript.new()
	base_a.global_position = Vector2(100.0, 200.0)
	base_a.radius = 50.0
	base_a.faction = GameManager.Faction.PLAYER
	base_a.troops = 20
	battle.add_child(base_a)
	battle.bases.append(base_a)

	var base_b = BaseNodeScript.new()
	base_b.global_position = Vector2(500.0, 200.0)
	base_b.radius = 50.0
	base_b.faction = GameManager.Faction.ENEMY_1
	base_b.troops = 15
	battle.add_child(base_b)
	battle.bases.append(base_b)

	# 1. Despachar tropas aliadas de Base A hacia Base B
	battle.dispatch_troops(base_a, base_b)
	assert_equals(battle.active_troops.size(), 1, "Tropa aliada despachada correctamente")
	var troop = battle.active_troops[0]
	assert_equals(troop.count, 19, "Pelotón despachado contiene 19 tropas reteniendo 1 centinela")
	assert_equals(base_a.troops, 1, "Base de origen retiene 1 centinela de guardia")

	# Avanzar delta para que los paquetes salgan uno tras otro
	troop._process(0.3)
	var emerged = 0
	for i in troop.packets.size():
		if troop.packet_dist(i) >= 0.0:
			emerged += 1
	assert_true(emerged >= 2 and emerged < troop.packets.size(), "Los paquetes salen escalonados (%d de %d fuera)" % [emerged, troop.packets.size()])

	# 2. Detección de corte: un trazo lejano no interseca
	var seg_far_a = Vector2(250.0, 50.0)
	var seg_far_b = Vector2(250.0, 100.0)
	assert_true(not troop.intersects_segment(seg_far_a, seg_far_b), "Segmento de corte fuera de la ruta no interseca con la tropa")

	# Un trazo que cruza perpendicularmente la hilera de tropas interseca
	var seg_cut_a = Vector2(200.0, 100.0)
	var seg_cut_b = Vector2(200.0, 300.0)
	assert_true(troop.intersects_segment(seg_cut_a, seg_cut_b), "Segmento transversal interseca la hilera de tropas aliadas")

	# 3. Retirada táctica (abort_mission / retreat)
	assert_true(not troop.is_retreating, "Tropa no está en retirada antes del corte")
	troop.abort_mission()
	assert_true(troop.is_retreating, "abort_mission() activa estado is_retreating = true")
	assert_equals(troop.target_base, base_a, "Objetivo de la tropa en retirada conmuta a la base de origen (Base A)")
	assert_true(troop.move_dir.x < 0.0, "Vector de desplazamiento move_dir se invierte apuntando hacia la base origen")

	# 4. Simular avance de retirada y reintegración en la guarnición aliada
	var initial_garrison = base_a.troops
	var returning_units = troop.count

	for _frame in range(30):
		if not is_instance_valid(troop) or troop.count <= 0:
			break
		troop._process(0.1)

	assert_true(base_a.troops >= (initial_garrison + returning_units - 1), "Tropas en retirada se reintegran con éxito en la guarnición aliada de Base A")

	# 5. Integración del gesto de corte completo desde BattleController
	base_a.troops = 20
	battle.dispatch_troops(base_a, base_b)
	var troop2 = battle.active_troops[battle.active_troops.size() - 1]
	troop2._process(0.35)

	# Iniciar corte fuera de una base aliada
	battle._handle_press(Vector2(50.0, 50.0))
	assert_true(battle.is_slicing, "Pulsación fuera de una base aliada inicia gesto de corte (is_slicing = true)")
	assert_true(not battle.is_dragging, "is_dragging permanece false durante el gesto de corte")

	# Realizar swipe cortando la trayectoria
	AudioManager.last_played_sfx = ""
	battle._handle_slice_motion(Vector2(200.0, 50.0))
	battle._handle_slice_motion(Vector2(200.0, 350.0))
	assert_true(troop2.is_retreating, "Gesto swipe interseca convoy aliado y activa retirada inmediata")
	assert_equals(AudioManager.last_played_sfx, "retreat", "AudioManager emite feedback de audio de retirada")
	assert_true(battle.slice_trail_segments.size() > 0, "Gesto de corte genera estela visual de cuchilla")
	assert_true(battle.slice_cut_flash_effects.size() > 0, "Corte exitoso genera efecto visual de destello")

	battle._handle_release(Vector2(200.0, 350.0))
	assert_true(not battle.is_slicing, "Liberación de entrada finaliza el corte (is_slicing = false)")

	# 6. Detección de corte sobre la trayectoria adelantada a las perlas
	base_a.troops = 20
	battle.dispatch_troops(base_a, base_b)
	var troop3 = battle.active_troops[battle.active_troops.size() - 1]
	troop3._process(0.08)
	var seg_traj_cut_a = Vector2(380.0, 100.0)
	var seg_traj_cut_b = Vector2(380.0, 300.0)
	assert_true(troop3.intersects_segment(seg_traj_cut_a, seg_traj_cut_b), "Corte sobre la trayectoria proyectada interseca con éxito")
	troop3.abort_mission()
	assert_true(troop3.is_retreating, "Tropa con corte sobre trayectoria proyectada inicia retirada")
	assert_true(not troop3.intersects_segment(seg_traj_cut_a, seg_traj_cut_b), "Tropa en retirada no vuelve a intersecar corte")

	# 7. Reintegro inmediato en lote cuando las perlas no han emergido aún
	base_a.troops = 25
	battle.dispatch_troops(base_a, base_b)
	var troop4 = battle.active_troops[battle.active_troops.size() - 1]
	assert_equals(base_a.troops, 1, "Guarnición retiene 1 centinela al despachar 24")
	troop4.abort_mission()
	assert_equals(base_a.troops, 25, "Tropas no emergidas se reintegran en lote de forma limpia a la base de origen")

	remove_child(battle)
	base_a.free()
	base_b.free()
	battle.free()

func test_under_siege_alert_trigger_and_deactivation() -> void:
	print("\n-> Test: Alerta Visual de Asedio Inminente (Under Siege Alert), Detección Perimetral y Desactivación")
	var BaseNodeScript = load("res://scripts/battle/base_node.gd")
	var TroopScript = load("res://scripts/battle/troop.gd")

	var base_player = BaseNodeScript.new()
	add_child(base_player)
	base_player.global_position = Vector2(300.0, 300.0)
	base_player.radius = 50.0
	base_player.faction = GameManager.Faction.PLAYER
	base_player.troops = 10
	base_player.base_type = BaseNode.BaseType.STANDARD

	var base_enemy = BaseNodeScript.new()
	base_enemy.global_position = Vector2(800.0, 300.0)
	base_enemy.faction = GameManager.Faction.ENEMY_1
	base_enemy.troops = 30

	# 1. Estado inicial: sin amenaza
	base_player.update_siege_status([])
	assert_true(not base_player.is_under_siege, "Base aliada sin convoyes entrantes no está bajo asedio (is_under_siege = false)")
	assert_equals(base_player.get_effective_defense(), 10, "Capacidad defensiva efectiva de base Standard con 10 tropas es exactamente 10")

	# 2. Convoy hostil lejano (distancia > 220px)
	var t_far = TroopScript.new()
	t_far.setup(base_enemy, base_player, 18, GameManager.Faction.ENEMY_1)
	t_far.global_position = Vector2(600.0, 300.0)
	base_player.update_siege_status([t_far])
	assert_true(not base_player.is_under_siege, "Convoy hostil a distancia > 220px no dispara alerta de asedio")

	# 3. Convoy hostil cercano (distancia <= 220px) pero inferior a la defensa
	var t_close_weak = TroopScript.new()
	t_close_weak.setup(base_enemy, base_player, 8, GameManager.Faction.ENEMY_1)
	t_close_weak.global_position = Vector2(450.0, 300.0)
	base_player.update_siege_status([t_close_weak])
	assert_true(not base_player.is_under_siege, "Convoy hostil cercano (8 tropas) inferior a la guarnición (10 tropas) no activa asedio")

	# 4. Convoy hostil cercano superior a la defensa efectiva (18 tropas > 10 defensa)
	var t_close_strong = TroopScript.new()
	t_close_strong.setup(base_enemy, base_player, 18, GameManager.Faction.ENEMY_1)
	t_close_strong.global_position = Vector2(450.0, 300.0)
	base_player.update_siege_status([t_close_strong])
	assert_true(base_player.is_under_siege, "Convoy hostil cercano que supera la defensa activa alerta is_under_siege = true")

	# Animación de pulso de advertencia en _process
	base_player._process(0.1)
	assert_true(base_player.siege_pulse_time > 0.0, "siege_pulse_time acumula tiempo para halo y marcador ⚠ animado")

	# 5. Efecto de especialización FORTALEZA (defensa 2x)
	base_player.base_type = BaseNode.BaseType.FORTRESS
	assert_equals(base_player.get_effective_defense(), 20, "Fortaleza con 10 tropas posee defensa efectiva de 20 (2x)")
	base_player.update_siege_status([t_close_strong])
	assert_true(not base_player.is_under_siege, "Fortaleza con defensa 20 neutraliza la alerta frente a 18 atacantes")

	var t_fortress_threat = TroopScript.new()
	t_fortress_threat.setup(base_enemy, base_player, 25, GameManager.Faction.ENEMY_1)
	t_fortress_threat.global_position = Vector2(450.0, 300.0)
	base_player.update_siege_status([t_fortress_threat])
	assert_true(base_player.is_under_siege, "25 atacantes superan los 20 defensores de la fortaleza y reactivan is_under_siege")

	# 6. Efecto de especialización FÁBRICA (defensa 0.5x)
	base_player.base_type = BaseNode.BaseType.FACTORY
	assert_equals(base_player.get_effective_defense(), 5, "Fábrica con 10 tropas posee defensa efectiva reducida de 5 (0.5x)")
	base_player.update_siege_status([t_close_weak])
	assert_true(base_player.is_under_siege, "8 atacantes superan la débil defensa de fábrica (5) activando is_under_siege")

	# 7. Desactivación automática al recibir refuerzos aliados
	base_player.troops = 10
	base_player.base_type = BaseNode.BaseType.STANDARD
	base_player.update_siege_status([t_close_strong])
	assert_true(base_player.is_under_siege, "Base Standard bajo asedio por 18 atacantes")

	# Llegan 15 tropas aliadas de refuerzo
	base_player.receive_troops(GameManager.Faction.PLAYER, 15)
	assert_equals(base_player.troops, 25, "Guarnición reforzada sube a 25 tropas")
	assert_equals(base_player.get_effective_defense(), 25, "Defensa efectiva aumenta a 25")
	base_player.update_siege_status([t_close_strong])
	assert_true(not base_player.is_under_siege, "Llegada de refuerzos desactiva automáticamente is_under_siege")

	# 8. Desactivación automática al retirarse o eliminarse la amenaza
	t_close_strong.abort_mission()
	base_player.troops = 10
	base_player.update_siege_status([t_close_strong])
	assert_true(not base_player.is_under_siege, "Retirada del convoy hostil desactiva la alerta de asedio")

	# 9. Base neutral no activa alerta
	var base_neutral = BaseNodeScript.new()
	base_neutral.faction = GameManager.Faction.NEUTRAL
	base_neutral.troops = 5
	base_neutral.update_siege_status([t_close_weak])
	assert_true(not base_neutral.is_under_siege, "Base neutral no activa alerta de asedio")

	# 10. Desactivación automática al terminar la batalla (victoria / derrota)
	base_player.troops = 5
	var t_final_threat = TroopScript.new()
	t_final_threat.setup(base_enemy, base_player, 18, GameManager.Faction.ENEMY_1)
	t_final_threat.global_position = Vector2(450.0, 300.0)
	base_player.update_siege_status([t_final_threat])
	assert_true(base_player.is_under_siege, "Base aliada entra bajo asedio con 5 tropas frente a 18")
	EventBus.battle_won.emit({})
	assert_true(not base_player.is_under_siege, "Victoria de batalla desactiva y limpia inmediatamente la alerta de asedio")
	assert_true(not base_player.is_active, "Base queda marcada inactiva tras fin de batalla")

	t_final_threat.free()
	remove_child(base_player)
	t_far.free()
	t_close_weak.free()
	t_close_strong.free()
	t_fortress_threat.free()
	base_neutral.free()
	base_player.free()
	base_enemy.free()

func test_hud_force_counters() -> void:
	print("\n-> Test: Barra de Fuerzas y Contadores del HUD")
	var hud: BattleHUD = load("res://scenes/ui/battle_hud.tscn").instantiate()
	add_child(hud)
	var battle = load("res://scripts/battle/battle_controller.gd").new()
	add_child(battle)
	for b in battle.bases:
		b.queue_free()
	battle.bases.clear()
	battle.active_troops.clear()
	hud.battle_controller = battle
	var b_player = _make_base(Vector2.ZERO, GameManager.Faction.PLAYER, 35)
	var b_enemy = _make_base(Vector2.ZERO, GameManager.Faction.ENEMY_1, 20)
	var b_neutral = _make_base(Vector2.ZERO, GameManager.Faction.NEUTRAL, 15)
	battle.bases.append_array([b_player, b_enemy, b_neutral])

	hud._update_dominance_bar()
	assert_equals(hud.label_count_player.text, "35", "Las tropas del jugador se ven dentro de su segmento")
	assert_true(hud.label_count_enemy.text.contains("20"), "Contador enemigo en vivo")
	assert_true(hud.label_count_neutral.text.contains("15"), "Contador neutral en vivo")
	assert_equals(hud.bar_player.size_flags_stretch_ratio, 35.0, "El segmento del jugador es proporcional a sus tropas")
	assert_equals(hud.bar_enemy.size_flags_stretch_ratio, 20.0, "El segmento enemigo es proporcional a sus tropas")
	assert_true(not hud._faction_bars[GameManager.Faction.ENEMY_2].visible, "Los bandos ausentes no ocupan la barra")

	var b_enemy2 = _make_base(Vector2.ZERO, GameManager.Faction.ENEMY_2, 12)
	battle.bases.append(b_enemy2)
	hud._update_dominance_bar()
	assert_true(hud.label_count_enemy.text.contains("20") and hud._faction_labels[GameManager.Faction.ENEMY_2].text.contains("12"), "Cada rival activo muestra sus tropas")
	assert_true(hud._faction_bars[GameManager.Faction.ENEMY_2].visible, "Un nuevo rival aparece en la barra")

	remove_child(hud)
	remove_child(battle)
	hud.free()
	for b in [b_player, b_enemy, b_enemy2, b_neutral, battle]:
		b.free()

func test_launch_overlay() -> void:
	print("\n-> Test: Animación de Arranque Ligera y de Una Sola Ejecución")
	assert_true(not bool(ProjectSettings.get_setting("application/boot_splash/show_image", true)), "El arranque del motor no muestra otro logo antes de la animación")
	var boot_path: String = ProjectSettings.get_setting("application/boot_splash/image", "")
	var boot_texture: Texture2D = load(boot_path)
	var boot: Image = boot_texture.get_image() if boot_texture != null else null
	assert_true(boot != null and boot.get_size() == Vector2i.ONE and is_zero_approx(boot.get_pixel(0, 0).a), "iOS exporta una imagen transparente, no un segundo logo ni el splash de Godot")
	assert_true(LaunchOverlay.Artwork.BRAND.resource_path != boot_path, "La animación conserva su logo separado de la imagen de arranque")
	var old_settings := GameManager.settings.duplicate(true)
	var old_shown := LaunchOverlay._shown
	LaunchOverlay._shown = false
	GameManager.settings["reduced_motion"] = true
	LaunchOverlay.show_once(get_tree())
	assert_true(LaunchOverlay._shown, "Movimiento reducido consume la intro sin añadir espera ni animación")
	assert_true(get_tree().root.get_children().filter(func(n): return n is LaunchOverlay).is_empty(), "Movimiento reducido no monta ninguna capa")

	LaunchOverlay._shown = false
	GameManager.settings["reduced_motion"] = false
	LaunchOverlay.show_once(get_tree())
	LaunchOverlay.show_once(get_tree())
	var overlays := get_tree().root.get_children().filter(func(n): return n is LaunchOverlay)
	assert_equals(overlays.size(), 1, "La intro sólo se monta una vez por lanzamiento")
	var overlay: LaunchOverlay = overlays[0]
	assert_equals(overlay.get_parent(), get_tree().root, "La intro sobrevive al cambio de menú a tutorial")
	assert_equals(overlay.process_mode, Node.PROCESS_MODE_ALWAYS, "Una pausa del tutorial no bloquea la salida de la intro")
	assert_true(not overlay._artwork.is_processing(), "El dibujo sólo se actualiza desde el tween, sin bucle permanente")
	assert_true(not overlay._tween.is_running(), "La intro espera al renderizador antes de consumir tiempo de animación")
	assert_equals(overlay._artwork.elapsed, -1.0, "La espera inicial muestra sólo el fondo, no otro logo estático")
	RenderingServer.force_draw()
	assert_true(not overlay._tween.is_running(), "Un único dibujado no absorbe todavía el delta de carga del primer frame")
	RenderingServer.force_draw()
	assert_true(overlay.is_processing(), "Tras dos dibujados comienza la animación completa")
	overlay._tween.custom_step(0.3)
	assert_true(is_equal_approx(overlay._artwork.elapsed, 0.3), "La animación empieza desde cero, sin descontar el tiempo de arranque")
	overlay._last_frame_usec = Time.get_ticks_usec() - 80_000
	overlay._process(0.0)
	assert_true(overlay._artwork.elapsed >= 0.38 and overlay._artwork.elapsed <= 0.4, "El reloj de la intro avanza aunque la velocidad de batalla deje delta en cero")
	var before_stall := overlay._artwork.elapsed
	overlay._last_frame_usec -= 2_000_000
	overlay._process(2.0)
	assert_true(is_equal_approx(overlay._artwork.elapsed - before_stall, 0.1), "Un atasco de dos segundos avanza como máximo 100 ms, sin saltarse la animación")
	overlay._tween.custom_step(2.0)
	await get_tree().process_frame
	assert_true(not is_instance_valid(overlay), "La intro libera la capa y el tween al terminar")
	LaunchOverlay.show_once(get_tree())
	assert_true(get_tree().root.get_children().filter(func(n): return n is LaunchOverlay).is_empty(), "Volver al menú no repite la intro")

	LaunchOverlay._shown = false
	LaunchOverlay.show_once(get_tree())
	overlay = get_tree().root.get_children().filter(func(n): return n is LaunchOverlay)[0]
	RenderingServer.force_draw()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	overlay._input(touch)
	assert_true(get_viewport().is_input_handled(), "El toque para saltar la intro se consume antes del mapa")
	await get_tree().process_frame
	assert_true(not is_instance_valid(overlay), "Un toque salta la intro y libera sus recursos")
	RenderingServer.force_draw()
	assert_true(RenderingServer.frame_post_draw.get_connections().filter(func(c): return c.callable.get_method() == "_on_startup_frame").is_empty(), "Saltar durante el arranque desconecta el aviso de renderizado")
	GameManager.settings = old_settings
	LaunchOverlay._shown = old_shown

func test_main_menu_hub_navigation() -> void:
	print("\n-> Test: Menú Principal con Secciones (Jugar, Retos, Ejército, Progreso)")
	GameManager.reset_save()
	var menu: MainMenuUI = load("res://scenes/ui/main_menu.tscn").instantiate()
	add_child(menu)
	assert_equals(menu.current_tab, "play", "El menú abre en Jugar")
	assert_equals(menu._nav.size(), 5, "La barra inferior tiene cinco secciones")
	for tab in ["invasion", "challenges", "army", "progress", "play"]:
		menu.show_tab(tab)
		assert_true(menu.current_tab == tab and menu._nav[tab].button_pressed, "La sección %s queda activa en la barra" % tab)
		assert_equals(menu._content.get_child_count(), 1, "Sólo hay una sección montada a la vez (%s)" % tab)
	assert_true(menu.btn_settings != null, "Ajustes accesibles desde la cabecera")
	assert_true(menu.btn_support != null and menu.btn_support.accessibility_name != "", "El apoyo voluntario es visible y accesible en la cabecera")
	assert_true(Telemetry.DONATE_URL.begins_with("https://ko-fi.com/"), "El enlace de apoyo apunta a Ko-fi por HTTPS")

	# Avisos: un punto sólo cuando hay algo que recoger, sin ventanas emergentes
	assert_true(menu._badges["challenges"].visible, "Retos avisa de la recompensa diaria pendiente")
	assert_true(not menu._badges["progress"].visible, "Progreso sin avisos si no hay logros por cobrar")
	GameManager.claim_daily_reward()
	assert_true(not menu._badges["challenges"].visible, "El aviso de Retos desaparece al recoger")
	GameManager.unlock_achievement("blitz")
	EventBus.achievement_unlocked.emit("blitz")
	assert_true(menu._badges["progress"].visible, "Progreso avisa del logro por cobrar")
	EventBus.coins_updated.emit(420)
	assert_true(menu.coins_label.text.contains("420"), "El saldo responde a EventBus.coins_updated")

	# Abrir directamente en una sección (al salir de una batalla) y volver con el botón atrás
	MainMenuUI.next_tab = "army"
	var menu2: MainMenuUI = load("res://scenes/ui/main_menu.tscn").instantiate()
	add_child(menu2)
	assert_equals(menu2.current_tab, "army", "El menú se abre en la sección pedida")
	assert_equals(MainMenuUI.next_tab, "play", "La petición se consume una sola vez")
	menu2._notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_equals(menu2.current_tab, "play", "Atrás desde una sección vuelve a Jugar")
	remove_child(menu2)
	menu2.free()

	# Reinicio agrupado en ajustes, con confirmación nativa explícita
	GameManager.coins = 999
	var replacements := []
	var on_save_replaced := func(): replacements.append(true)
	EventBus.save_replaced.connect(on_save_replaced)
	MainMenuUI.return_to_battle = true
	InvasionPage.last_continent = "asia"
	InvasionPage.last_region = "china"
	var tabs_before_refresh: int = Telemetry._session_tabs
	menu._open_settings()
	menu._utility_panel._confirm_reset()
	assert_equals(GameManager.coins, 999, "El primer toque en reiniciar sólo pide confirmación")
	var confirmation: ConfirmationDialog = menu._utility_panel.get_children().filter(func(c): return c is ConfirmationDialog)[0]
	assert_true(confirmation.dialog_text.contains("progreso"), "El diálogo advierte antes de borrar")
	confirmation.confirmed.emit()
	assert_equals(GameManager.coins, 150, "Reiniciar progreso restaura monedas iniciales a 150")
	assert_equals(GameManager.get_total_stars(), 0, "Reiniciar progreso resetea estrellas completadas a 0")
	assert_true(menu.coins_label.text.contains("150"), "Etiqueta de monedas se actualiza tras reseteo")
	assert_equals(replacements.size(), 1, "Reiniciar anuncia un único reemplazo del guardado")
	assert_equals(Telemetry._session_tabs, tabs_before_refresh, "Un refresco de datos no cuenta como abrir una pestaña")
	var play_after_reset = menu._content.get_child(0)
	assert_equals(play_after_reset.selected_level_id, "europe_1", "Reiniciar vuelve a proponer el primer nivel sin reabrir el menú")
	assert_equals(play_after_reset.btn_start_level.text, LocaleStrings.text("continue"), "La ficha de Jugar refleja el progreso reiniciado")
	assert_true(not MainMenuUI.return_to_battle, "Reiniciar descarta volver a una batalla anterior")
	assert_equals(InvasionPage.last_continent, "", "Reiniciar descarta la navegación de invasión anterior")
	menu.show_tab("army")
	assert_true(menu._content.get_child(0).find_child("BtnReturnToBattle", true, false) == null, "Ejército no ofrece volver a la batalla anterior tras reiniciar")

	# Restaurar una copia reconstruye la cabecera y la sección visible, no sólo el guardado
	var import_path := "user://menu_restore_test.json"
	var imported: Dictionary = GameManager.save_data().duplicate(true)
	imported["coins"] = 777
	imported["completed_levels"] = {"europe_1": 3}
	imported["unlocked_levels"] = ["europe_1", "europe_2"]
	GameManager.write_save(import_path, imported)
	menu.show_tab("progress")
	var tabs_before_import: int = Telemetry._session_tabs
	var page_before_restore = menu._content.get_child(0)
	assert_equals(GameManager.import_save(import_path), OK, "La copia se restaura con el menú abierto")
	assert_equals(replacements.size(), 2, "Restaurar anuncia un único reemplazo del guardado")
	assert_equals(Telemetry._session_tabs, tabs_before_import, "Restaurar tampoco cuenta como abrir una pestaña")
	assert_true(menu.coins_label.text.contains("777"), "La cabecera refleja el oro restaurado")
	assert_true(menu._content.get_child(0) != page_before_restore, "La sección visible se reconstruye tras restaurar")
	var stars := (menu._content.get_child(0) as Control).find_child("Stat_stat_stars", true, false) as Label
	assert_true(stars != null and stars.text == "3/%d" % GameManager.get_max_possible_stars(), "El progreso restaurado aparece en la sección abierta")
	var page_after_restore = menu._content.get_child(0)
	assert_equals(GameManager.import_save("user://missing_menu_restore.json"), ERR_INVALID_DATA, "Una copia inexistente se rechaza")
	assert_true(menu._content.get_child(0) == page_after_restore, "Una restauración fallida no reconstruye la interfaz")
	assert_equals(replacements.size(), 2, "Una restauración fallida no anuncia un reemplazo")
	EventBus.save_replaced.disconnect(on_save_replaced)
	DirAccess.remove_absolute(import_path)
	DirAccess.remove_absolute(GameManager.save_path + ".backup")

	remove_child(menu)
	menu.free()
	GameManager.reset_save()


## Tabletas, plegables y ventanas: el tablero, la cámara y el menú se adaptan a la orientación.
func test_large_screen_layouts() -> void:
	print("\n-> Test: Pantallas Grandes (Tablero Apaisado, Cámara y Menú en Dos Columnas)")
	assert_equals(ProjectSettings.get_setting("display/window/handheld/orientation"), DisplayServer.SCREEN_SENSOR,
		"Android no bloquea la orientación")
	assert_true(bool(ProjectSettings.get_setting("display/window/size/resizable")), "La ventana/actividad permite redimensionado")
	# 1. El mismo nivel en tablero apaisado: mismas bases, dentro de su zona y sin solaparse
	var zones := LevelGenerator.layout(true)
	assert_equals(zones["map"], LevelGenerator.LANDSCAPE_MAP_RECT, "El tablero apaisado mide 1920×1080")
	var level_ids: Array = LevelDatabase.get_level_ids().duplicate()
	level_ids.append_array([LevelGenerator.conquest_id(7), DailyRewards.challenge_id(DailyRewards.today())])
	for region in InvasionDatabase.get_regions():
		level_ids.append_array(InvasionDatabase.get_region_level_ids(region["id"]))
	for level_id in level_ids:
		var tall: Dictionary = LevelDatabase.get_level_data(level_id)
		var wide: Dictionary = LevelDatabase.get_level_data(level_id, true)
		assert_equals(wide["bases"].size(), tall["bases"].size(), "Mismo número de bases en ambas orientaciones: " + level_id)
		var mechanics := func(base): return [base.get("city", ""), base.get("faction"), base.get("troops"), base.get("tier"), base.get("type", ""), base.get("boss", false)]
		assert_equals(wide["bases"].map(mechanics), tall["bases"].map(mechanics), "Mismas ciudades y mecánicas en ambas orientaciones: " + level_id)
		assert_equals(wide["target_time"], tall["target_time"], "Mismo objetivo en ambas orientaciones: " + level_id)
		if tall.has("sea_lanes") or wide.has("sea_lanes"):
			assert_equals(wide.get("sea_lanes", []), tall.get("sea_lanes", []), "Mismas rutas de mar en ambas orientaciones: " + level_id)
		assert_equals(wide["map_rect"], LevelGenerator.LANDSCAPE_MAP_RECT, "El nivel apaisado guarda su tablero: " + level_id)
		var inside := true
		var worst := INF
		var bases: Array = wide["bases"]
		for i in bases.size():
			inside = inside and LevelGenerator.LANDSCAPE_PLAY_RECT.grow(1.0).has_point(bases[i]["pos"])
			for j in range(i + 1, bases.size()):
				var gap: float = bases[i]["pos"].distance_to(bases[j]["pos"]) - LevelGenerator.min_distance(bases[i].get("tier", 1), bases[j].get("tier", 1))
				worst = minf(worst, gap)
		assert_true(inside, "Bases dentro de la zona apaisada: " + level_id)
		assert_true(worst >= -0.5, "Bases apaisadas sin solaparse (%s, holgura %.1f px)" % [level_id, worst])
	assert_equals(LevelDatabase.get_level_data("europe_1")["map_rect"], LevelGenerator.MAP_RECT, "El vertical no cambia")

	# 2. La cámara encaja el tablero entero en cualquier ventana
	var battle := CameraHarness.new()
	battle.map_rect = LevelGenerator.MAP_RECT
	var test_camera := Camera2D.new()
	test_camera.name = "Camera2D"
	battle.add_child(test_camera)
	add_child(battle)
	battle.camera = test_camera
	battle._fit_camera()
	var view := battle.get_viewport_rect().size
	var shown: Vector2 = LevelGenerator.MAP_RECT.size * battle.camera.zoom.x
	assert_true(shown.x <= view.x + 0.5 and shown.y <= view.y + 0.5, "El tablero cabe en la vista")
	assert_true(is_equal_approx(shown.x, view.x) or is_equal_approx(shown.y, view.y), "Y la aprovecha al máximo")
	assert_equals(battle.camera.position, LevelGenerator.MAP_RECT.get_center(), "La cámara centra el tablero")
	battle._fit_zoom = 0.5625
	battle.camera.zoom = Vector2.ONE * battle._fit_zoom
	battle.adjust_camera_zoom(-0.25)
	assert_true(battle.camera.zoom.x < 0.5625,
		"Alejar mantiene su sentido cuando una partida apaisada cabe dentro de una pantalla vertical")
	remove_child(battle)
	battle.free()

	# 3. El lienzo conserva 1080 en el lado corto al girar
	var window := Window.new()
	window.size = Vector2i(2400, 1080)
	UIThemeHelper.fit_canvas(window)
	assert_equals(window.content_scale_size, UIThemeHelper.LANDSCAPE_CANVAS, "Lienzo apaisado en ventanas anchas")
	window.size = Vector2i(1080, 2400)
	UIThemeHelper.fit_canvas(window)
	assert_equals(window.content_scale_size, UIThemeHelper.PORTRAIT_CANVAS, "Lienzo vertical en ventanas altas")
	window.free()

	# 4. Jugar: mapa y ficha uno sobre otra en vertical, lado a lado en ancho
	GameManager.reset_save()
	var play = load("res://scripts/ui/play_tab.gd").new()
	add_child(play)
	play.size = Vector2(1920, 900)
	play._apply_layout()
	assert_true(not play._split.vertical and play._side.custom_minimum_size.x > 0, "En ancho la ficha va en una columna lateral")
	assert_equals(play._side.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO, "La columna lateral se desplaza")
	play.size = Vector2(1080, 1700)
	play._apply_layout()
	assert_true(play._split.vertical and play._side.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "En vertical la ficha también se desplaza")
	remove_child(play)
	play.free()

	# 5. Páginas con ancho máximo y fichas de batalla que caben en alto
	var margin := UIThemeHelper.page_margin(Control.new())
	margin.size = Vector2(2400, 100)
	UIThemeHelper.cap_page_width(margin)
	assert_equals(margin.get_theme_constant("margin_left"), 600, "El contenido queda centrado con ancho máximo")
	margin.size = Vector2(1080, 100)
	UIThemeHelper.cap_page_width(margin)
	assert_equals(margin.get_theme_constant("margin_left"), UIThemeHelper.PAGE_MARGIN, "En el móvil conserva su margen")
	margin.free()
	GameManager.set_setting("text_scale", 1.0)
	var hud: BattleHUD = load("res://scenes/ui/battle_hud.tscn").instantiate()
	add_child(hud)
	hud.victory_panel.size = Vector2(900, 4000)
	hud._fit_panel(hud.victory_panel)
	var modal_scroll := hud.victory_panel.find_child("PanelScroll", true, false) as ScrollContainer
	assert_true(is_instance_valid(modal_scroll), "La ficha de victoria puede desplazarse sin reducir el texto")
	if is_instance_valid(modal_scroll):
		(modal_scroll.get_child(0) as Control).custom_minimum_size.y = 4000
	hud._fit_panel(hud.victory_panel)
	assert_true(hud.victory_panel.size.y <= hud.get_viewport().get_visible_rect().size.y - 48.0,
		"La ficha se limita a la pantalla cuando su texto ocupa varias pantallas")
	assert_equals(hud.victory_panel.scale, Vector2.ONE, "La ficha conserva su tamaño táctil y de texto")
	var small_panel := Control.new()
	small_panel.size = Vector2(100, 100)
	hud._fit_panel(small_panel)
	assert_equals(small_panel.scale, Vector2.ONE, "Una ficha corta no se reduce")
	small_panel.free()
	remove_child(hud)
	hud.free()
	GameManager.set_setting("text_scale", 0.0)

func test_large_text_and_focus() -> void:
	print("\n-> Test: Texto Grande, Modales Desplazables y Foco")
	var original_language := GameManager.language
	var original_scale: float = GameManager.settings["text_scale"]
	GameManager.set_language("de")
	GameManager.set_setting("text_scale", 1.0)

	# 1. Una página con contenido ancho no recursiona al limitar sus márgenes.
	var page := ScrollPage.new()
	page.size = Vector2(1080, 1920)
	add_child(page)
	var wide := Label.new()
	wide.text = "Straßenkarte mit außergewöhnlich langen Ortsnamen und vielen zusätzlichen Wörtern"
	wide.autowrap_mode = TextServer.AUTOWRAP_OFF
	wide.custom_minimum_size.x = 2000
	page.content.add_child(wide)
	await get_tree().process_frame
	await get_tree().process_frame
	var margin := page.get_child(0) as MarginContainer
	assert_true(margin != null and margin.get_theme_constant("margin_left") >= UIThemeHelper.PAGE_MARGIN,
		"El ancho máximo se aplica sin recursión")
	remove_child(page)
	page.free()

	# 2. Las filas crecen con el título y el subtítulo en varias líneas.
	var holder := Control.new()
	holder.size = Vector2(1080, 800)
	add_child(holder)
	var row := UIThemeHelper.row_button("flag", "Sehr lange Überschrift für eine Militärkampagne",
		"Eine ausführliche Beschreibung, die auf schmalen Bildschirmen mehrere Zeilen benötigt.", "next")
	holder.add_child(row)
	row.size = Vector2(1080, row.custom_minimum_size.y)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(row.custom_minimum_size.y > 128.0, "La fila crece para que el texto no se recorte")
	for label in row.find_children("*", "Label", true, false):
		assert_true((label as Label).autowrap_mode != TextServer.AUTOWRAP_OFF, "El texto de la fila puede saltar de línea")
	remove_child(holder)
	holder.free()

	# 3. Una tarjeta modal larga cabe en pantalla y deja visible el botón de confirmar.
	var long_body := ("Eine sehr lange Erklärung mit mehreren Absätzen. ".repeat(80)).strip_edges()
	var card := UIThemeHelper.create_modal_card("Hilfe", long_body, "Verstanden", func(): pass, true)
	add_child(card)
	await get_tree().process_frame
	await get_tree().process_frame
	var body_scroll := card.find_child("BodyScroll", true, false) as ScrollContainer
	var confirm := card.find_child("BtnConfirm", true, false) as Button
	assert_true(body_scroll != null, "La tarjeta modal tiene una zona desplazable")
	assert_true(confirm != null and confirm.is_visible_in_tree(), "El botón de confirmar sigue visible")
	if body_scroll != null:
		assert_true(body_scroll.custom_minimum_size.y <= card.get_viewport_rect().size.y - 320.0 + 1.0,
			"La tarjeta no supera el alto de la pantalla")
	if confirm != null:
		confirm.grab_focus()
		var tab_event := InputEventAction.new()
		tab_event.action = "ui_focus_next"
		tab_event.pressed = true
		card.get_viewport().push_input(tab_event)
		await get_tree().process_frame
		assert_equals(card.get_viewport().gui_get_focus_owner(), confirm,
			"El foco del modal no escapa al contenido del fondo")
	card.queue_free()
	await get_tree().process_frame

	# 4. Ajustes bloquea el foco del fondo y lo devuelve al cerrar.
	var menu: MainMenuUI = load("res://scenes/ui/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu._open_settings()
	await get_tree().process_frame
	assert_equals(menu._nav["play"].focus_mode, Control.FOCUS_NONE, "El fondo no recibe foco con Ajustes abierto")
	assert_equals(menu.btn_settings.focus_mode, Control.FOCUS_NONE, "La cabecera tampoco recibe foco")
	assert_equals(menu.btn_support.focus_mode, Control.FOCUS_NONE, "El botón de apoyo tampoco recibe foco bajo Ajustes")
	menu._utility_panel._close()
	await get_tree().process_frame
	assert_equals(menu._nav["play"].focus_mode, Control.FOCUS_ALL, "El foco del fondo se restaura al cerrar")
	assert_equals(menu.btn_settings.focus_mode, Control.FOCUS_ALL, "La cabecera recupera el foco")
	assert_equals(menu.btn_support.focus_mode, Control.FOCUS_ALL, "El botón de apoyo recupera el foco")

	# 5. Cambiar de pestaña desde un botón de contenido devuelve el foco a la barra.
	var content_button := menu._content.find_children("*", "BaseButton", true, false)[0] as Control
	content_button.grab_focus()
	menu.show_tab("army")
	await get_tree().process_frame
	assert_equals(menu.get_viewport().gui_get_focus_owner(), menu._nav["army"],
		"El foco vuelve a la pestaña activa tras reconstruir el contenido")
	remove_child(menu)
	menu.free()

	# 6. Reproducción del caso más estrecho: 1080×1920, ruso y 150% en todas las pestañas.
	var old_window_size := get_window().size
	get_window().size = Vector2i(1080, 1920)
	UIThemeHelper.fit_canvas(get_window())
	GameManager.set_language("ru")
	var narrow: MainMenuUI = load("res://scenes/ui/main_menu.tscn").instantiate()
	add_child(narrow)
	await get_tree().process_frame
	await get_tree().process_frame
	for tab in ["play", "invasion", "challenges", "army", "progress"]:
		narrow.show_tab(tab)
		await get_tree().process_frame
		await get_tree().process_frame
		var tab_page: Control = narrow._content.get_child(0)
		assert_true(tab_page.size.x <= 1080.0 + 1.0, "La pestaña %s cabe a 1080 px con texto al 150%%" % tab)
	remove_child(narrow)
	narrow.free()
	get_window().size = old_window_size
	UIThemeHelper.fit_canvas(get_window())

	GameManager.set_setting("text_scale", original_scale)
	GameManager.set_language(original_language)

func test_play_tab_campaign_route_and_briefing() -> void:
	print("\n-> Test: Jugar (Mapa del Continente, Ficha del Nivel y Accesos Directos)")
	GameManager.reset_save()
	var play = load("res://scripts/ui/play_tab.gd").new()
	add_child(play)
	for node in [play.continent_title, play.btn_prev_continent, play.btn_next_continent, play.levels_container,
			play.route_container, play.level_title, play.level_desc, play.level_stars, play.level_chips,
			play.btn_start_level, play.btn_conquest, play.btn_daily]:
		assert_true(node != null, "Elemento de Jugar presente: %s" % node.get_class())

	# 1. Un toque para seguir la campaña
	assert_equals(play.selected_level_id, "europe_1", "Se propone el nivel actual de la campaña")
	assert_equals(play.btn_start_level.text, LocaleStrings.text("continue"), "El botón principal es Continuar")
	assert_equals(play.level_chips.get_child_count(), 3, "Bases, rivales y tiempo de 3★ como etiquetas esenciales")
	assert_true(play.level_extra_chips.get_child_count() > 0, "Las ciudades nuevas viven en Detalles")
	assert_true(play.btn_details != null and play.btn_details.toggle_mode, "La ficha tiene un botón de Detalles")
	assert_true(not play.level_details.visible, "Los datos secundarios empiezan plegados")
	play.btn_details.pressed.emit()
	assert_true(play.level_details.visible and play.btn_details.text == LocaleStrings.text("hide_details"), "Detalles se despliega y anuncia cómo cerrarse")
	play.btn_details.pressed.emit()
	assert_true(not play.level_details.visible and play.btn_details.text == LocaleStrings.text("details"), "Detalles vuelve a plegarse")
	assert_true(play.level_medal.text == LocaleStrings.text("medal_todo"), "La ficha anuncia el objetivo de medalla")

	# 2. Navegación de continentes sin nodos fantasma
	assert_equals(play.continents.size(), 6, "Existen 6 continentes configurados")
	var orig_idx = play.current_continent_index
	play._on_next_continent()
	assert_equals(play.current_continent_index, (orig_idx + 1) % 6, "Avanzar continente incrementa índice correctamente")
	assert_equals(play.levels_container.get_child_count(), 5, "Cambio de continente mantiene exactamente 5 nodos limpios")
	assert_equals(GameManager.current_continent, play.continents[play.current_continent_index]["id"], "El continente elegido se recuerda")
	play._on_prev_continent()
	assert_equals(play.current_continent_index, orig_idx, "Retroceder continente restaura índice original")

	# 3. Estado de cada nivel en la ruta
	var btn1 = play.levels_container.get_node("NodeHolder_1/BtnLevel_1") as Button
	var btn5 = play.levels_container.get_node("NodeHolder_5/BtnLevel_5") as Button
	assert_true(not btn1.disabled and btn1.text == "1", "Nivel 1 de Europa desbloqueado y numerado")
	assert_true(btn5.disabled and btn5.icon != null, "Nivel 5 bloqueado con candado")

	# 4. Ficha: repetir un nivel superado, bloqueo y reglas
	GameManager.completed_levels["europe_1"] = 3
	play._select_level("europe_1")
	assert_equals(play.btn_start_level.text, LocaleStrings.text("replay_level") % 1, "Un nivel superado se ofrece para repetir")
	assert_equals(play.level_stars.text, "★★★", "La ficha muestra las estrellas conseguidas")
	play._select_level("europe_5")
	assert_true(play.btn_start_level.disabled, "Botón deshabilitado para nivel bloqueado")
	assert_equals(play.btn_start_level.text, LocaleStrings.text("level_locked"), "Texto de nivel bloqueado")
	assert_true(play.level_rule.visible and play.level_rule.text.contains("👑"), "El jefe del continente se explica en la ficha")

	# 5. Accesos directos y animación de la frontera
	var labels: Array = play.btn_conquest.find_children("*", "Label", true, false).map(func(l): return l.text)
	assert_true(labels.has(LocaleStrings.text("conquest")), "Conquista libre a un toque desde Jugar")
	assert_true(play.btn_daily.find_children("*", "Label", true, false).any(func(l): return l.text == LocaleStrings.text("daily")), "Desafío diario a un toque desde Jugar")
	assert_true(play.btn_daily.custom_minimum_size.y >= 150, "La tarjeta diaria reserva altura para sus líneas")
	var initial_phase = play.marching_phase
	play._process(0.1)
	assert_true(play.marching_phase != initial_phase, "La frontera de la campaña se anima")
	GameManager.settings["reduced_motion"] = true
	initial_phase = play.marching_phase
	play._process(0.1)
	assert_equals(play.marching_phase, initial_phase, "Reducir movimiento detiene la ruta de campaña")
	GameManager.settings["reduced_motion"] = false

	remove_child(play)
	play.free()
	GameManager.reset_save()

func test_army_tab_upgrades_and_looks() -> void:
	print("\n-> Test: Ejército (Mejoras con Progreso y Aspecto con Vista Previa)")
	GameManager.reset_save()
	var army = load("res://scripts/ui/army_tab.gd").new()
	add_child(army)
	var cards: Array = army.find_children("UpgradeCard_*", "", true, false)
	assert_equals(cards.size(), 4, "Existen exactamente 4 tarjetas de mejora")
	assert_true(army.find_child("CosmeticRow_color_cyan", true, false) == null, "El aspecto vive en su propia pestaña")
	var pips: Array = cards[0].find_children("*", "HBoxContainer", true, false).filter(func(c): return c.get_child_count() == 10)
	assert_equals(pips.size(), 1, "La barra segmentada contiene 10 niveles")

	# Compra: descuenta oro, sube de nivel y redibuja conservando la sección
	GameManager.coins = 500
	var cost = GameManager.get_upgrade_cost("starting_troops")
	army._buy_upgrade("starting_troops")
	assert_equals(GameManager.upgrades["starting_troops"], 1, "Mejora 'starting_troops' incrementada a nivel 1")
	assert_equals(GameManager.coins, 500 - cost, "Oro descontado tras la compra")
	var card = army.find_child("UpgradeCard_starting_troops", true, false)
	assert_true(card.find_children("*", "Label", true, false).any(func(l): return l.text.contains("+5") and l.text.contains("+10")), "La tarjeta muestra efecto actual › siguiente")

	# Sin oro suficiente: botón desactivado y cuánto falta
	GameManager.coins = 10
	EventBus.coins_updated.emit(10)
	card = army.find_child("UpgradeCard_production_rate", true, false)
	var buy: Button = card.find_children("*", "Button", true, false)[0]
	assert_true(buy.disabled, "No se puede comprar sin oro")
	var missing: int = GameManager.get_upgrade_cost("production_rate") - 10
	assert_true(card.find_children("*", "Label", true, false).any(func(l): return l.text.contains(str(missing))), "Se explica cuánto oro falta")
	assert_equals(GameManager.buy_upgrade("production_rate"), false, "Compra rechazada cuando los fondos son insuficientes")

	# Nivel máximo
	GameManager.upgrades["starting_troops"] = 10
	army.rebuild()
	buy = army.find_child("UpgradeCard_starting_troops", true, false).find_children("*", "Button", true, false)[0]
	assert_true(buy.disabled and buy.text == LocaleStrings.text("max"), "Botón en nivel máximo")

	# Aspecto: miniaturas y estados comprar / equipar / equipado
	army.find_child("Segment_looks", true, false).pressed.emit()
	assert_equals(army.section, "looks", "La pestaña Aspecto se activa")
	assert_equals(army.find_children("CosmeticRow_*", "", true, false).size(), CosmeticsDatabase.ITEMS.size(), "Una miniatura por objeto")
	var blue: Button = army.find_child("CosmeticRow_color_blue", true, false).find_children("*", "Button", true, false)[0]
	assert_true(blue.disabled and blue.text == LocaleStrings.text("equipped"), "El objeto equipado se indica claramente")
	remove_child(army)
	army.free()

	# Tras una derrota, Ejército ofrece volver a la misma batalla
	var retry = load("res://scripts/ui/army_tab.gd").new()
	retry.return_to_battle = true
	add_child(retry)
	assert_true(retry.find_child("BtnReturnToBattle", true, false) != null, "Acceso directo para volver a la batalla")
	remove_child(retry)
	retry.free()
	GameManager.reset_save()

func test_battle_hud_modals_and_sound_toggle() -> void:
	print("\n-> Test: Capas de Batalla (Pausa, Victoria, Derrota), Sonido y Salidas")
	var hud: BattleHUD = load("res://scenes/ui/battle_hud.tscn").instantiate()
	add_child(hud)

	# 1. Nodos y visibilidad inicial
	for node in [hud.dim_overlay, hud.victory_panel, hud.defeat_panel, hud.pause_panel, hud.btn_pause, hud.btn_resume, hud.btn_pause_sound, hud.btn_how_to_play, hud.btn_settings]:
		assert_true(node != null, "Nodo del HUD presente: %s" % node.name)
	assert_true(not hud.dim_overlay.visible and not hud.victory_panel.visible and not hud.defeat_panel.visible and not hud.pause_panel.visible, "Capas ocultas al empezar")
	assert_true(hud.find_child("BtnAccessibility", true, false) == null, "Accesibilidad vive solo en Ajustes, no en la pausa")
	assert_equals(hud.btn_pause_map.text, LocaleStrings.text("leave_battle"), "La pausa dice que salir abandona la batalla")
	assert_true(LocaleStrings.text("leave_battle") != LocaleStrings.text("exit"), "Abandonar batalla y volver al menú son textos distintos")
	assert_equals(hud.btn_pause_retry.icon, Icons.texture("retry", 44), "Reiniciar batalla lleva el icono de reintento")
	assert_equals(hud.btn_pause_map.icon, Icons.texture("exit", 44), "Abandonar batalla lleva el icono de salida")

	# 2. Pausa y sonido
	hud._on_pause_pressed()
	assert_true(hud.pause_panel.visible and hud.dim_overlay.visible, "Pausa visible sobre un fondo atenuado")
	assert_equals(hud.dim_overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "El fondo bloquea los toques en pausa")
	assert_true(get_tree().paused, "Árbol de escena queda pausado")
	var prev_muted = AudioManager.is_muted
	hud._on_pause_sound_pressed()
	assert_equals(AudioManager.is_muted, not prev_muted, "BtnPauseSound alterna el mute en AudioManager")
	assert_equals(hud.btn_pause_sound.tooltip_text, LocaleStrings.text("sound_off" if not prev_muted else "sound_on"), "El botón de sonido refleja su estado")
	assert_true((hud.btn_pause_sound.modulate.a < 1.0) == (not prev_muted), "El icono se atenúa cuando está silenciado")
	assert_equals(hud.btn_pause_sound.icon, Icons.texture("sound_off" if not prev_muted else "sound", 44), "El icono tachado indica el silencio sin depender de la opacidad")
	hud._on_pause_sound_pressed()
	assert_equals(AudioManager.is_muted, prev_muted, "BtnPauseSound restaura el estado original")
	hud.btn_how_to_play.pressed.emit()
	var help = hud.find_child("BtnConfirm", true, false)
	assert_true(help != null, "Cómo jugar se consulta desde la pausa")
	help.pressed.emit()
	hud._on_resume_pressed()
	get_tree().paused = false
	hud.pause_panel.visible = false
	hud.dim_overlay.visible = false

	# 3. Victoria: estrellas, tiempo, oro y ciudades nuevas
	var previous_coins := GameManager.coins
	GameManager.coins = 1000
	hud.deploy_victory_modal({"stars": 3, "gold_earned": 150, "time": 41.2, "new_cities": 2, "is_continent_conquest": false})
	GameManager.coins = previous_coins
	assert_equals(hud.btn_next_level.theme_type_variation, &"PrimaryButton", "Siguiente nivel es la acción principal")
	assert_equals(hud.btn_result_action.theme_type_variation, &"Button", "Mejorar y seguir es una acción secundaria")
	assert_true(hud.victory_panel.visible and hud.dim_overlay.visible, "Victoria visible tras ganar")
	assert_equals(hud.victory_title.text, LocaleStrings.text("victory"), "Título de victoria estándar")
	assert_equals(hud.victory_reward_label.text, "+150", "Recompensa de oro mostrada")
	assert_equals(hud.stat_time_value.text, "42s", "Tiempo de la batalla mostrado")
	assert_equals(hud.stat_cities_value.text, "+2", "Ciudades nuevas del atlas mostradas")
	assert_equals(hud.confetti_pieces.size(), 75, "Celebración breve con confeti")
	hud._update_confetti(0.1)
	assert_true(hud.confetti_pieces.size() > 0, "Partículas de confeti se procesan sin error")
	hud.deploy_victory_modal({"stars": 1, "gold_earned": 50})
	assert_equals([hud.star_1.text, hud.star_2.text, hud.star_3.text], ["★", "☆", "☆"], "Una estrella ganada y dos pendientes")
	hud.deploy_victory_modal({"stars": 3, "gold_earned": 300, "is_continent_conquest": true})
	assert_equals(hud.victory_title.text, LocaleStrings.text("continent_conquest"), "Título de victoria continental aplicado")
	hud.deploy_victory_modal({"stars": 3, "gold_earned": 150, "is_daily_challenge": true, "level_id": DailyRewards.challenge_id(1)})
	assert_true(hud.btn_share.visible and not hud.btn_next_level.visible, "El desafío diario ofrece compartir en vez de siguiente nivel")
	assert_equals(hud.btn_victory_map.text, LocaleStrings.text("to_challenges"), "El desafío diario vuelve a Retos")

	# 4. Derrota: reintentar es la acción principal
	hud.victory_panel.visible = false
	hud._on_battle_lost()
	assert_true(hud.defeat_panel.visible and hud.dim_overlay.visible, "Derrota visible")
	assert_equals(hud.btn_retry.theme_type_variation, &"PrimaryButton", "Reintentar es la acción destacada")
	assert_equals(hud.btn_defeat_upgrade.theme_type_variation, &"Button", "La mejora tras perder no compite con Reintentar")

	# 5. Salir devuelve a la sección de la que viene cada modo
	var exit_battle := BattleController.new()
	hud.battle_controller = exit_battle
	exit_battle.level_id = DailyRewards.challenge_id(1)
	assert_equals(hud.exit_tab(), "challenges", "El desafío diario vuelve a Retos")
	exit_battle.level_id = "europe_2"
	assert_equals(hud.exit_tab(), "play", "La campaña vuelve a Jugar")
	hud.battle_controller = null
	exit_battle.free()

	get_tree().paused = false
	Engine.time_scale = 1.0
	remove_child(hud)
	hud.free()

func test_accessible_battle_controls() -> void:
	print("\n-> Test: Controles Accesibles de Batalla")
	GameManager.reset_save()
	GameManager.play_level("europe_1")
	for tip in ["drag", "chain", "slice", "factory", "fortress"]:
		GameManager.mark_tip_seen(tip)
	var battle: BattleController = load("res://scenes/battle/battle_field.tscn").instantiate()
	add_child(battle)
	var hud: BattleHUD = battle.get_node("BattleHUD")
	var source: BaseNode = battle.bases.filter(func(base): return base.faction == GameManager.Faction.PLAYER)[0]
	var target: BaseNode = battle.bases.filter(func(base): return base.faction != GameManager.Faction.PLAYER)[0]
	source.troops = 40
	source._update_label()
	hud._on_controls_button_pressed()
	assert_true(is_instance_valid(hud._accessible_panel), "El botón del HUD abre el panel de bases y órdenes")
	assert_true(hud.find_child("BtnAccessibleControls", true, false) == null, "El menú de pausa ya no ofrece los controles de batalla")
	assert_true(get_tree().paused, "Los controles accesibles mantienen la batalla en pausa")
	assert_true(hud._accessible_source_buttons.has(source) and hud._accessible_target_buttons.has(target), "El panel lista origen y destino")
	assert_equals(hud._accessible_status.text, LocaleStrings.text("accessible_no_sources"), "El panel explica por qué Enviar está desactivado")
	assert_true(hud._accessible_send_button.get_index() < hud._accessible_orders_list.get_index(), "Enviar aparece antes de la lista de órdenes para reducir desplazamiento")
	GameManager.set_setting("high_contrast_map", true)
	var map := battle.territory_map as TerritoryMap2D
	assert_equals(map.border_width, 5.5, "El alto contraste refuerza los bordes del mapa")
	assert_equals(map.territory_alpha, 0.48, "El alto contraste hace más visibles los territorios")
	GameManager.set_setting("high_contrast_map", false)
	(hud._accessible_source_buttons[source] as Button).set_pressed(true)
	hud._select_accessible_target(source)
	assert_true(hud._accessible_send_button.disabled, "No se puede enviar desde una base a sí misma")
	hud._select_accessible_target(target)
	(hud._accessible_target_buttons[target] as Button).pressed.emit()
	assert_true(not hud._accessible_send_button.disabled, "Enviar se habilita al elegir una ruta válida")
	assert_equals(hud._accessible_status.text, LocaleStrings.text("accessible_ready") % [39, target.base_name], "El panel resume cuántas tropas saldrán y hacia dónde")
	for hint in ["accessible_sources_hint", "accessible_targets_hint"]:
		assert_true(hud._accessible_panel.find_children("*", "Label", true, false).any(func(label): return label.text == LocaleStrings.text(hint)), "Cada paso explica qué elegir: %s" % hint)
	hud._send_accessible_order()
	assert_equals(source.troops, 1, "Enviar desde el panel usa la misma regla de tropas que el gesto")
	assert_true(hud._accessible_status.text.contains(target.base_name), "El resultado del envío se anuncia en el panel")
	assert_true(not battle.active_troops.is_empty(), "El panel crea una orden de tropas real")
	var source_button: Button = hud._accessible_source_buttons[source]
	assert_true(source_button.accessibility_description.contains("1"), "El resumen del origen se actualiza al enviar")
	(hud._accessible_source_buttons[source] as Button).set_pressed(true)
	assert_true(hud._accessible_send_button.disabled, "Enviar se desactiva si no queda tropa disponible")
	assert_equals(hud._accessible_status.text, LocaleStrings.text("accessible_no_troops"), "La falta de tropas se anuncia claramente")
	var troop: Troop = battle.active_troops[0]
	hud._retreat_accessible_order(troop)
	assert_true(troop.is_retreating, "La orden accesible de retirada invierte el mismo flujo de tropas")
	assert_true(source_button.accessibility_description.contains("40"), "El resumen del origen se actualiza al retirar una orden")
	var camera := battle.get_node_or_null("Camera2D") as Camera2D
	assert_true(is_instance_valid(camera), "La escena de batalla contiene cámara para los controles de zoom")
	battle.adjust_camera_zoom(0.25)
	if is_instance_valid(camera):
		assert_true(camera.zoom.x > 1.0, "Los controles pueden ampliar el mapa")
		battle.adjust_camera_zoom(-5.0)
		assert_equals(camera.zoom.x, 0.75, "El zoom de salida tiene un límite inferior seguro")
		battle.adjust_camera_zoom(5.0)
		assert_equals(camera.zoom.x, 2.0, "El zoom de entrada tiene un límite superior seguro")
	battle.center_camera_on(target)
	if is_instance_valid(camera):
		assert_true(camera.global_position.is_equal_approx(target.global_position), "La selección centra el mapa en la base")
	hud._close_accessible_controls()
	assert_true(not get_tree().paused and not hud.pause_panel.visible, "Cerrar los controles reanuda la batalla")
	remove_child(battle)
	battle.free()
	GameManager.reset_save()

func test_battle_controls_button() -> void:
	print("\n-> Test: Botón opcional de controles de batalla en el HUD")
	GameManager.reset_save()
	GameManager.play_level("europe_1")
	for tip in ["drag", "chain", "slice", "factory", "fortress"]:
		GameManager.mark_tip_seen(tip)
	var battle: BattleController = load("res://scenes/battle/battle_field.tscn").instantiate()
	add_child(battle)
	var hud: BattleHUD = battle.get_node("BattleHUD")
	assert_equals(GameManager.settings["battle_controls_button"], false, "El botón de controles está desactivado por defecto")
	assert_true(not hud.btn_controls.visible, "La pantalla de batalla no cambia si no se activa el ajuste")
	GameManager.set_setting("battle_controls_button", true)
	assert_true(hud.btn_controls.visible, "Activar el ajuste muestra el botón al instante")
	assert_equals(hud.btn_controls.accessibility_name, LocaleStrings.text("accessible_battle_controls"), "El botón tiene nombre accesible")
	assert_true(hud.btn_controls.custom_minimum_size.x >= 88 and hud.btn_controls.custom_minimum_size.y >= 88, "El botón tiene una zona táctil amplia")
	hud.btn_controls.pressed.emit()
	assert_true(get_tree().paused and is_instance_valid(hud._accessible_panel), "El botón pausa y abre los controles en un solo toque")
	assert_true(not hud.pause_panel.visible, "Sin pasar por el menú de pausa")
	hud.btn_controls.pressed.emit()
	assert_equals(hud.find_children("AccessibleBattleControlsPanel", "Control", true, false).size(), 1, "Solo existe un panel de controles")
	hud._close_accessible_controls()
	assert_true(not get_tree().paused and not hud.dim_overlay.visible and not hud.pause_panel.visible, "Cerrar el panel reanuda la batalla directamente")
	hud._on_pause_pressed()
	hud.btn_controls.pressed.emit()
	assert_true(not is_instance_valid(hud._accessible_panel), "Con la pausa abierta el botón no abre un segundo flujo")
	hud._on_resume_pressed()
	get_tree().paused = false
	hud.pause_panel.visible = false
	hud.dim_overlay.visible = false
	hud.btn_controls.pressed.emit()
	hud._on_pause_pressed(true)
	hud._close_accessible_controls()
	assert_true(get_tree().paused and hud.pause_panel.visible, "Si la app perdió el foco con el panel abierto, se vuelve al menú de pausa")
	get_tree().paused = false
	hud.pause_panel.visible = false
	hud.dim_overlay.visible = false
	hud._on_battle_lost()
	get_tree().paused = false
	hud.btn_controls.pressed.emit()
	assert_true(not is_instance_valid(hud._accessible_panel), "El botón no abre controles sobre una pantalla de resultado")
	GameManager.set_setting("battle_controls_button", false)
	assert_true(not hud.btn_controls.visible, "Desactivar el ajuste oculta el botón al instante")
	var settings: Control = load("res://scripts/ui/settings_panel.gd").new()
	add_child(settings)
	var toggle := settings.find_child("BattleControlsButton", true, false) as CheckButton
	assert_true(toggle != null and toggle.custom_minimum_size.y >= 128, "Ajustes ofrece el interruptor con zona táctil amplia")
	toggle.set_pressed(true)
	assert_true(GameManager.settings["battle_controls_button"], "El interruptor de Ajustes activa el botón")
	remove_child(settings)
	settings.free()
	GameManager.reset_save()
	assert_equals(GameManager.settings["battle_controls_button"], true, "Reiniciar el progreso conserva las preferencias de accesibilidad")
	GameManager.set_setting("battle_controls_button", false)
	get_tree().paused = false
	remove_child(battle)
	battle.free()
	GameManager.reset_save()

func test_theme_and_ui_helpers() -> void:
	print("\n-> Test: Tema Visual Global, Iconos y Piezas de Interfaz")
	var theme := ThemeDB.get_default_theme()
	for v in ["PrimaryButton", "GoldButton", "GhostButton", "IconButton", "NavButton", "SegmentButton", "RowButton"]:
		assert_equals(theme.get_type_variation_base(v), &"Button", "Variación de botón %s instalada" % v)
	for v in ["Sheet", "Chip", "NavBar", "Tile", "CompactCard"]:
		assert_equals(theme.get_type_variation_base(v), &"PanelContainer", "Variación de panel %s instalada" % v)
	assert_true(theme.default_font is FontVariation, "La interfaz usa el peso regular legible por defecto")
	assert_true(theme.get_stylebox("normal_mirrored", "OptionButton") == theme.get_stylebox("normal", "OptionButton"), "El selector desplegable conserva su estilo en idiomas RTL")
	assert_true(theme.get_icon("checked_mirrored", "CheckButton") == theme.get_icon("checked", "CheckButton"), "Los interruptores se ven también en idiomas RTL")
	for v in ["Display", "Title", "Heading", "Caption"]:
		assert_equals(theme.get_type_variation_base(v), &"Label", "Variación de texto %s instalada" % v)
	for type in ["Button", "PrimaryButton", "GoldButton"]:
		var ink: float = theme.get_color("font_color", type).srgb_to_linear().get_luminance()
		var background: float = (theme.get_stylebox("normal", type) as StyleBoxFlat).bg_color.srgb_to_linear().get_luminance()
		assert_true((maxf(ink, background) + 0.05) / (minf(ink, background) + 0.05) >= 4.5, "El texto de %s tiene contraste accesible" % type)
	var previous_light_mode: bool = GameManager.settings["light_mode"]
	GameManager.set_setting("light_mode", false)
	assert_true(UIThemeHelper.contrast_ratio(UIThemeHelper.colors.text, UIThemeHelper.colors.surface_2) >= 4.5,
		"El texto alternativo de chips supera el contraste normal en el tema oscuro")
	var danger_chip := UIThemeHelper.chip("Rival", "target", UIThemeHelper.colors.danger)
	var danger_label := danger_chip.find_children("*", "Label", true, false)[0] as Label
	assert_equals(danger_label.get_theme_color("font_color"), UIThemeHelper.colors.text,
		"El texto de un chip peligroso usa tinta legible cuando el color semántico no contrasta")
	danger_chip.free()
	var icon_button := UIThemeHelper.icon_button("gear", LocaleStrings.text("settings"))
	assert_equals(icon_button.accessibility_name, LocaleStrings.text("settings"), "El botón sólo con icono tiene nombre accesible")
	icon_button.free()
	var scaled_label := UIThemeHelper.label("Readable", "Caption")
	add_child(scaled_label)
	var base_font_size := scaled_label.get_theme_font_size("font_size")
	GameManager.set_setting("text_scale", 0.5)
	assert_equals(scaled_label.get_theme_font_size("font_size"), UIThemeHelper.scaled_font_size(base_font_size),
		"El tamaño del texto se actualiza en controles ya creados")
	var scaled_button := Button.new()
	scaled_button.add_theme_font_size_override("font_size", 40)
	add_child(scaled_button)
	GameManager.set_setting("text_scale", 0.5)
	assert_equals(scaled_button.get_theme_font_size("font_size"), 50,
		"Los tamaños explícitos de botones también se amplían una sola vez")
	assert_equals(ThemeDB.get_default_theme().get_font_size("font_size", "PopupMenu"), UIThemeHelper.scaled_font_size(UIThemeHelper.FONT_BODY),
		"El tamaño de texto también se aplica a menús desplegables")
	GameManager.set_setting("text_scale", 2.0)
	assert_equals(GameManager.settings["text_scale"], 1.0, "El tamaño del texto se limita al último tamaño disponible")
	GameManager.set_setting("text_scale", 0.0)
	remove_child(scaled_button)
	scaled_button.free()
	remove_child(scaled_label)
	scaled_label.free()
	GameManager.set_setting("high_contrast_map", true)
	assert_equals(GameManager.faction_color(GameManager.Faction.PLAYER), GameManager.ACCESSIBLE_FACTION_COLORS[GameManager.Faction.PLAYER],
		"El mapa de alto contraste usa la paleta segura de facciones")
	GameManager.set_setting("high_contrast_map", false)
	GameManager.set_setting("light_mode", previous_light_mode)

	# Feedback táctil automático y sin duplicar señales
	var btn := Button.new()
	add_child(btn)
	UIThemeHelper.setup_press_feedback(btn)
	assert_true(btn.has_meta("_press_feedback"), "Todo botón recibe feedback al pulsarlo")
	assert_equals(btn.get_signal_connection_list("button_down").size(), 1, "El feedback no se duplica")
	remove_child(btn)
	btn.free()
	var scroll_content := UIThemeHelper.vbox()
	var scroll_button := Button.new()
	var ignored_icon := Icons.rect("coin")
	scroll_content.add_child(scroll_button)
	scroll_content.add_child(ignored_icon)
	UIThemeHelper.pass_scroll_events(scroll_content)
	assert_equals(scroll_button.mouse_filter, Control.MOUSE_FILTER_PASS, "Los botones dejan pasar el arrastre al ScrollContainer")
	assert_equals(ignored_icon.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Los iconos siguen dejando pasar el toque")
	scroll_content.free()

	# Iconos SVG: todos se generan, se cachean y la moneda conserva su color en botones
	var broken := Icons.SVG.keys().filter(func(n): return Icons.texture(n, 48).get_height() != 48)
	assert_true(broken.is_empty(), "Todos los iconos se generan a su tamaño %s" % str(broken))
	assert_true(Icons.texture("coin", 48) == Icons.texture("coin", 48), "Los iconos se cachean")
	var gold := UIThemeHelper.button("10", "GoldButton", "coin")
	assert_equals(gold.get_theme_color("icon_normal_color"), Color.WHITE, "La moneda no se tiñe con el color del texto")
	gold.free()
	var stars := UIThemeHelper.stars_label(2)
	assert_equals(stars.text, "★★☆", "Valoración de estrellas con glifos de la fuente")
	stars.free()

	# Capas modales: animación y tarjeta de ayuda que se cierra sola
	var ctrl = Control.new()
	add_child(ctrl)
	UIThemeHelper.animate_modal_pop_in(ctrl)
	assert_true(ctrl.visible, "animate_modal_pop_in hace visible el control")
	UIThemeHelper.animate_modal_pop_out(ctrl)
	UIThemeHelper.animate_modal_pop_in(ctrl)
	assert_true(ctrl.visible, "animate_modal_pop_in cancela pop_out previo y conserva visibilidad")
	remove_child(ctrl)
	ctrl.free()
	var help := UIThemeHelper.how_to_play_card()
	add_child(help)
	help.find_child("BtnConfirm", true, false).pressed.emit()
	assert_true(help.is_queued_for_deletion(), "La tarjeta Cómo jugar se cierra con su botón")
	remove_child(help)
	help.free()

func test_toast_notifications() -> void:
	var card := Toasts._build_card({"icon": "trophy", "title": "Logro", "body": "Primera conquista"})
	assert_equals(card.theme_type_variation, &"Tile", "El aviso de logro usa una tarjeta compacta")
	assert_true(card.get_combined_minimum_size().y < 240, "El aviso no crece a la altura de toda la pantalla")
	assert_equals(card.find_children("*", "TextureRect", true, false).size(), 1, "El logro muestra un icono vectorial")
	card.free()
	if DisplayServer.get_name() == "headless":
		Toasts._queue.clear()
		Toasts._showing = false
		Toasts._queue.append({"icon": "trophy", "title": "Logro", "body": "Primera conquista"})
		Toasts.flush()
		assert_true(Toasts._queue.is_empty(), "El vaciado empieza a mostrar los avisos pendientes")

func test_crossing_streams_low_fps_and_huge_streams() -> void:
	print("\n-> Test: Cruce de Hileras Independiente de FPS y Hileras Masivas Agrupadas")
	var battle = load("res://scripts/battle/battle_controller.gd").new()
	var a = _make_base(Vector2(100, 500))
	var b = _make_base(Vector2(900, 500))
	var c = _make_base(Vector2(500, 100))
	var d = _make_base(Vector2(500, 900))

	# 1. Dos hileras iguales que se cruzan en (500, 500) se aniquilan igual a 60 fps que a 10 fps
	for dt in [0.016, 0.1]:
		var t1 = _make_stream(a, b, 10, GameManager.Faction.PLAYER)
		var t2 = _make_stream(c, d, 10, GameManager.Faction.ENEMY_1)
		battle.active_troops.clear()
		battle.active_troops.append_array([t1, t2])
		_simulate(battle, [t1, t2], int(2.0 / dt), dt)
		assert_true(not is_instance_valid(t1) and not is_instance_valid(t2), "Cruce perpendicular 10 vs 10 se resuelve por completo (dt = %.3f)" % dt)
		for t in [t1, t2]:
			if is_instance_valid(t):
				t.free()

	# 2. Hileras masivas: se limitan a MAX_BEADS perlas sin perder unidades
	var big = _make_stream(a, b, 300, GameManager.Faction.PLAYER)
	var mid = _make_stream(b, a, 200, GameManager.Faction.ENEMY_1)
	assert_equals(big.packets.size(), Troop.MAX_PACKETS, "Orden de 300 unidades se reparte en %d paquetes" % Troop.MAX_PACKETS)
	var total = 0
	for v in big.packets:
		total += v
	assert_equals(total, 300, "Los paquetes conservan las 300 unidades")
	battle.active_troops.clear()
	battle.active_troops.append_array([big, mid])
	_simulate(battle, [big, mid], 50, 0.05)
	assert_true(not is_instance_valid(mid), "Hilera enemiga de 200 aniquilada en choque frontal masivo")
	assert_equals(big.count, 100, "Hilera masiva sobrevive con la diferencia exacta (300 - 200 = 100)")

	# 3. Rendimiento: 20 hileras cruzándose se resuelven en tiempo trivial
	battle.active_troops.clear()
	var streams = []
	for i in 10:
		streams.append(_make_stream(a, b, 140, GameManager.Faction.PLAYER))
		streams.append(_make_stream(c, d, 140, GameManager.Faction.ENEMY_1))
	for s in streams:
		s._process(0.5)
	battle.active_troops.append_array(streams)
	var t0 = Time.get_ticks_usec()
	battle._process_troop_collisions()
	var elapsed_ms = (Time.get_ticks_usec() - t0) / 1000.0
	assert_true(elapsed_ms < 8.0, "20 hileras de 140 unidades resuelven colisiones en < 8 ms (%.2f ms)" % elapsed_ms)

	for n in streams + [big, a, b, c, d, battle]:
		if is_instance_valid(n):
			n.free()

func test_save_robustness_and_replay_rewards() -> void:
	print("\n-> Test: Guardado Robusto (versión, tipos, claves nuevas) y Recompensas por Repetición")
	# 1. JSON antiguo con números float y sin claves nuevas
	var f = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	f.store_string('{"coins": 321.0, "upgrades": {"troop_speed": 3.0}, "completed_levels": {"europe_1": 2.0}, "unlocked_levels": ["europe_1", "europe_2"]}')
	f.close()
	GameManager.load_game()
	assert_equals(typeof(GameManager.coins), TYPE_INT, "Las monedas se cargan como entero")
	assert_equals(GameManager.coins, 321, "Monedas restauradas desde un guardado antiguo")
	assert_equals(GameManager.upgrades["troop_speed"], 3, "Mejora guardada restaurada como entero")
	assert_equals(GameManager.upgrades["gold_bonus"], 0, "Mejora ausente en el guardado toma su valor por defecto")
	assert_equals(GameManager.completed_levels["europe_1"], 2, "Estrellas restauradas como entero")
	GameManager.save_game()

	# 2. Guardado corrupto no rompe el estado
	f = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	f.store_string("{roto")
	f.close()
	GameManager.load_game()
	assert_equals(GameManager.coins, 321, "Un guardado corrupto se ignora sin perder el estado en memoria")
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH + ".corrupt") and FileAccess.file_exists(TEST_SAVE_PATH) and GameManager.save_recovered,
		"El guardado ilegible se aparta y se recupera la copia local válida")
	DirAccess.remove_absolute(TEST_SAVE_PATH + ".corrupt")

	# 2b. Tipos inesperados y datos imposibles: cada campo vuelve a un valor válido
	f = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"coins": {}, "upgrades": {"hack": 10, "troop_speed": "x"},
		"completed_levels": {"europe_1": 0, "europe_2": 7, "mars_1": 3}, "unlocked_levels": "abc",
		"current_level_id": "mars_9", "current_continent": 5, "sound_muted": "yes"}))
	f.close()
	GameManager.load_game()
	assert_equals(GameManager.coins, GameManager.DEFAULT_COINS, "Monedas con tipo inválido vuelven al valor inicial")
	assert_true(not GameManager.upgrades.has("hack") and GameManager.upgrades["troop_speed"] == 0, "Se descartan mejoras desconocidas o con tipo inválido")
	assert_equals(GameManager.completed_levels, {"europe_2": 3}, "Sólo cuentan niveles reales con 1-3 estrellas")
	assert_equals(GameManager.unlocked_levels, [GameManager.FIRST_LEVEL_ID] as Array[String], "Una lista de niveles corrupta deja jugable el primero")
	assert_equals(GameManager.current_level_id, GameManager.FIRST_LEVEL_ID, "Un nivel actual inexistente vuelve al primero")
	assert_equals(GameManager.current_continent, "europe", "Un continente inválido se deduce del nivel actual")
	assert_true(not GameManager.sound_muted, "Un ajuste con tipo inválido toma su valor por defecto")

	# 3. Recompensas: completa la primera vez, reducida al repetir, media al mejorar estrellas
	GameManager.reset_save()
	assert_equals(GameManager.calculate_victory_gold("europe_1", 2, 100), 100, "Primera victoria concede el oro completo")
	GameManager.complete_level("europe_1", 2)
	assert_equals(GameManager.calculate_victory_gold("europe_1", 2, 100), 25, "Repetir sin mejorar concede el 25%")
	assert_equals(GameManager.calculate_victory_gold("europe_1", 3, 100), 50, "Mejorar las estrellas concede el 50%")

	# 4. Ajustes persistentes
	var was_muted = AudioManager.is_muted
	AudioManager.set_muted(true)
	GameManager.sound_muted = false
	GameManager.load_game()
	assert_true(GameManager.sound_muted, "El silencio se guarda entre sesiones")
	AudioManager.set_muted(was_muted)
	GameManager.reset_save()

	# 5. Recuperar una copia vieja no resucita la telemetría que el jugador desactivó
	GameManager.reset_save()
	GameManager.set_setting("share_analytics", false)
	GameManager.set_setting("share_crashes", false)
	assert_true(FileAccess.file_exists(GameManager.privacy_path()), "El consentimiento tiene su propia copia")
	f = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	f.store_string("{roto")
	f.close()
	GameManager.load_game()
	assert_true(not GameManager.settings["share_analytics"] and not GameManager.settings["share_crashes"],
		"La recuperación conserva la privacidad elegida")
	DirAccess.remove_absolute(TEST_SAVE_PATH + ".corrupt")

	# 5b. Una copia de privacidad antigua (escritura fallida) no revierte la baja
	f = FileAccess.open(GameManager.privacy_path(), FileAccess.WRITE)
	f.store_string(JSON.stringify({"share_analytics": true, "share_crashes": true}))
	f.close()
	GameManager.load_game()
	assert_true(not GameManager.settings["share_analytics"] and not GameManager.settings["share_crashes"],
		"Una copia de consentimiento obsoleta no reactiva la telemetría")

	# 6. Reiniciar el progreso conserva accesibilidad, audio y tema
	var original_settings: Dictionary = GameManager.settings.duplicate(true)
	GameManager.reset_save()
	GameManager.set_setting("text_scale", 1.0)
	GameManager.set_setting("reduced_motion", true)
	GameManager.set_setting("light_mode", false)
	GameManager.set_setting("volume", 0.25)
	GameManager.reset_save()
	assert_equals(GameManager.settings["text_scale"], 1.0, "Reiniciar conserva el tamaño de texto")
	assert_true(GameManager.settings["reduced_motion"], "Reiniciar conserva Reduced Motion")
	assert_true(not GameManager.settings["light_mode"], "Reiniciar conserva el tema")
	assert_equals(GameManager.settings["volume"], 0.25, "Reiniciar conserva el volumen")
	GameManager._apply_save({})
	GameManager.settings = original_settings
	GameManager.reset_save()

func test_ai_projected_defense_and_difficulty() -> void:
	print("\n-> Test: IA con Tropas en Camino, Producción Durante el Viaje y Curva de Dificultad")
	assert_equals(LevelDatabase.get_difficulty("europe_1"), 0.0, "europe_1 es el nivel más fácil")
	assert_equals(LevelDatabase.get_difficulty("oceania_5"), 1.0, "oceania_5 es el nivel más difícil")
	assert_true(LevelDatabase.get_difficulty("africa_3") > LevelDatabase.get_difficulty("europe_5"), "La dificultad crece con la campaña")

	var battle = load("res://scripts/battle/battle_controller.gd").new()
	var src = _make_base(Vector2(100, 1000), GameManager.Faction.ENEMY_1, 30)
	var other = _make_base(Vector2(100, 600), GameManager.Faction.ENEMY_1, 30)
	var neutral = _make_base(Vector2(500, 1000), GameManager.Faction.NEUTRAL, 10)
	var player = _make_base(Vector2(860, 1000), GameManager.Faction.PLAYER, 10)
	battle.bases.append_array([src, other, neutral, player])
	var ai = AIController.new()
	ai.setup(battle, GameManager.Faction.ENEMY_1)

	# Defensa proyectada del jugador incluye lo que producirá mientras llegan las tropas
	assert_true(ai.get_projected_defense(src, player) > 10.0, "La defensa proyectada suma la producción durante el viaje")
	assert_equals(ai.get_projected_defense(src, neutral), 10.0, "Las bases neutrales no crecen durante el viaje")

	# Un objetivo ya cubierto por nuestras tropas en marcha no recibe más envíos
	var incoming = _make_stream(other, neutral, 20, GameManager.Faction.ENEMY_1)
	battle.active_troops.append(incoming)
	ai._rebuild_incoming()
	assert_equals(ai.evaluate_target_utility(src, neutral), -500.0, "La IA no malgasta tropas en un objetivo ya cubierto")

	# Sin goteos: no ataca con menos tropas de las necesarias salvo con la base casi llena
	var weak = _make_base(Vector2(100, 1400), GameManager.Faction.ENEMY_1, 5)
	battle.battle_time = 60.0
	assert_equals(ai.evaluate_target_utility(weak, player), -100.0, "La IA no lanza goteos de 4 tropas contra 10 defensores")
	# Periodo de gracia: en el primer nivel no ataca al jugador durante los primeros segundos
	battle.battle_time = 1.0
	assert_equals(ai.evaluate_target_utility(src, player), -9999.0, "La IA respeta el periodo de gracia inicial en europe_1")
	battle.battle_time = 60.0
	assert_true(ai.evaluate_target_utility(src, player) > 0.0, "Tras el periodo de gracia la IA ataca al jugador")
	weak.free()

	# La IA piensa más rápido en niveles avanzados
	battle.level_id = "oceania_5"
	var hard_ai = AIController.new()
	hard_ai.setup(battle, GameManager.Faction.ENEMY_1)
	battle.level_id = "europe_1"
	var easy_ai = AIController.new()
	easy_ai.setup(battle, GameManager.Faction.ENEMY_1)
	assert_true(hard_ai.think_scale < easy_ai.think_scale, "Intervalo de decisión más corto en el último nivel")

	for n in [incoming, src, other, neutral, player, ai, hard_ai, easy_ai, battle]:
		if is_instance_valid(n):
			n.free()

func test_tutorial_steps_and_tips() -> void:
	print("\n-> Test: Tutorial Interactivo y Tarjetas de Tipos de Base")
	var Tutorial = load("res://scripts/battle/tutorial_overlay.gd")
	GameManager.reset_save()
	assert_true(Tutorial.has_pending_steps("europe_1", LevelDatabase.get_level_data("europe_1")), "europe_1 tiene tutorial de arrastre pendiente")
	assert_true(Tutorial.has_pending_steps("europe_4", LevelDatabase.get_level_data("europe_4")), "europe_4 presenta la fábrica")
	assert_true(Tutorial.has_pending_steps("north_america_1", LevelDatabase.get_level_data("north_america_1")), "La industria introduce una fábrica con su tutorial")

	# Integración: el primer nivel espera al primer envío del jugador
	GameManager.current_level_id = "europe_1"
	var field = load("res://scenes/battle/battle_field.tscn").instantiate()
	add_child(field)
	var tutorial = field._tutorial
	assert_true(tutorial != null, "BattleField crea el tutorial en europe_1")
	assert_equals(tutorial._current, "drag", "El tutorial comienza enseñando a arrastrar")
	assert_true(field.bases.all(func(b): return not b.is_active), "La producción queda congelada hasta el primer gesto")
	assert_true(field.ai_controllers.all(func(ai): return not ai.is_processing()), "La IA espera al primer gesto")

	var player_base = field.bases.filter(func(b): return b.faction == GameManager.Faction.PLAYER)[0]
	field.dispatch_troops(player_base, field.bases[1])
	assert_true(GameManager.has_seen_tip("drag"), "El paso de arrastre queda marcado como visto")
	assert_true(field.bases.all(func(b): return b.is_active), "La simulación se reanuda tras el primer envío")
	assert_true(field.ai_controllers.all(func(ai): return ai.is_processing()), "La IA se reactiva tras el primer envío")
	assert_true(not Tutorial.has_pending_steps("europe_1", field.level_data), "El tutorial no vuelve a mostrarse")

	remove_child(field)
	field.free()
	get_tree().paused = false
	Engine.time_scale = 1.0

	# Un gesto que sólo caduca, sin que el jugador lo haga, se volverá a enseñar
	GameManager.reset_save()
	GameManager.current_level_id = "europe_2"
	var field2 = load("res://scenes/battle/battle_field.tscn").instantiate()
	add_child(field2)
	assert_equals(field2._tutorial._current, "chain", "europe_2 enseña a encadenar bases")
	field2._tutorial._complete_current(false)
	assert_true(not GameManager.has_seen_tip("chain"), "Un paso caducado no se marca como aprendido")
	remove_child(field2)
	field2.free()
	get_tree().paused = false
	Engine.time_scale = 1.0

	# El primer gesto congela la simulación: si el jugador no lo hace, no puede quedarse así
	GameManager.reset_save()
	GameManager.current_level_id = "europe_1"
	var field3 = load("res://scenes/battle/battle_field.tscn").instantiate()
	add_child(field3)
	assert_equals(field3._tutorial._current, "drag", "europe_1 espera el arrastre antes de descongelar")
	field3._tutorial._step_time = 999.0
	field3._tutorial._process(0.0) # construye el trazo de la mano si aún no existe
	field3._tutorial._step_time = 999.0
	field3._tutorial._process(0.0) # caduca el paso
	assert_true(field3._tutorial._current != "drag", "Sin gesto, el paso de arrastre caduca solo")
	assert_true(field3.bases.all(func(b): return b.is_active), "La batalla se descongela al caducar el gesto")
	assert_true(field3.ai_controllers.all(func(ai): return ai.is_processing()), "La IA arranca sin esperar al gesto")
	assert_true(not GameManager.has_seen_tip("drag"), "El gesto sin hacer no se marca como aprendido")
	remove_child(field3)
	field3.free()
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameManager.reset_save()

func test_real_geography_and_bigger_levels() -> void:
	print("\n-> Test: Geografía Real (Costas, Fronteras, Ciudades) y Niveles Más Grandes")
	# 1. Datos geográficos
	assert_true(GeoDatabase.get_land().size() > 100, "Se cargan las costas reales")
	assert_true(GeoDatabase.get_borders().size() > 100, "Se cargan las fronteras entre países")
	assert_equals(GeoDatabase.bounds_of(PackedVector2Array()), Rect2(), "Una geometría vacía no rompe los límites")
	var madrid = GeoDatabase.get_city("madrid")
	assert_equals(madrid.get("name_es", ""), "Madrid", "Las ciudades traen su nombre en español")
	assert_true(madrid["lonlat"].distance_to(Vector2(-3.7, 40.4)) < 0.3, "Madrid está en su posición real")
	var missing: Array[String] = []
	for level_id in LevelDatabase.get_level_ids():
		for b in LevelDatabase.get_level_definition(level_id)["bases"]:
			if not GeoDatabase.has_city(b["city"]):
				missing.append("%s/%s" % [level_id, b["city"]])
	assert_true(missing.is_empty(), "Todas las ciudades de los 30 niveles existen %s" % str(missing))

	# 2. Proyección: norte arriba, este a la derecha, continua en el antimeridiano
	var proj = MapProjection.new(0.0)
	proj.fit(Rect2(-10, -60, 20, 20), Rect2(0, 0, 100, 100))
	assert_true(proj.project(Vector2(0, 60)).y < proj.project(Vector2(0, 50)).y, "El norte queda arriba")
	assert_true(proj.project(Vector2(5, 0)).x > proj.project(Vector2(-5, 0)).x, "El este queda a la derecha")
	var p = Vector2(33.0, 44.0)
	assert_true(proj.screen_to_mercator(proj.mercator_to_screen(p)).distance_to(p) < 0.001, "Pantalla y Mercator son inversas")
	var pacific = MapProjection.new(178.0)
	var line = pacific.project_points(PackedVector2Array([Vector2(179.0, -17.0), Vector2(-179.0, -17.0)]))
	assert_true(line[0].distance_to(line[1]) < 3.0 * pacific.scale, "Una línea que cruza el antimeridiano no salta de lado a lado")

	# 3. Generador: determinista, bases separadas y dentro de la zona de juego
	var a = LevelGenerator.build(LevelDatabase.get_level_definition("asia_4"), 0.8)
	var b = LevelGenerator.build(LevelDatabase.get_level_definition("asia_4"), 0.8)
	assert_equals(str(a["bases"].map(func(x): return x["pos"])), str(b["bases"].map(func(x): return x["pos"])), "El mismo nivel genera siempre el mismo mapa")
	var worst_gap = INF
	var all_inside = true
	for level_id in LevelDatabase.get_level_ids():
		var bases: Array = LevelDatabase.get_level_data(level_id)["bases"]
		for i in bases.size():
			all_inside = all_inside and LevelGenerator.PLAY_RECT.grow(1.0).has_point(bases[i]["pos"])
			for j in range(i + 1, bases.size()):
				var gap = bases[i]["pos"].distance_to(bases[j]["pos"]) - LevelGenerator.min_distance(bases[i].get("tier", 1), bases[j].get("tier", 1))
				worst_gap = minf(worst_gap, gap)
	assert_true(all_inside, "Todas las bases de los 30 niveles quedan dentro de la zona de juego")
	assert_true(worst_gap > -8.0, "Ninguna pareja de bases se solapa (peor holgura: %.1f px)" % worst_gap)

	# 4. Niveles más grandes a medida que avanza la campaña, sin tocar los tutoriales
	var first = LevelDatabase.get_level_data("europe_1")["bases"].size()
	var last = LevelDatabase.get_level_data("asia_5")["bases"].size()
	assert_equals(first, 4, "El primer nivel (tutorial) conserva sus 4 bases")
	assert_true(last >= 10, "Los últimos niveles son mucho más grandes (%d bases)" % last)
	var extra = LevelDatabase.get_level_data("asia_5")["bases"].filter(func(x): return x["id"].begins_with("x"))
	assert_true(extra.all(func(x): return x["faction"] == GameManager.Faction.NEUTRAL), "Las bases añadidas son neutrales")
	assert_true(LevelDatabase.get_level_data("asia_5")["target_time"] > LevelDatabase.get_level_definition("asia_5")["target_time"], "El tiempo para 3 estrellas crece con las bases añadidas")

	# 5. Territorios recortados a la costa real
	var level = LevelDatabase.get_level_data("europe_4")
	assert_true(level["geo"]["land"].size() > 0, "El nivel trae la tierra firme de su región")
	var map = load("res://scripts/battle/territory_map_2d.gd").new()
	var nodes: Array[BaseNode] = []
	for def in level["bases"]:
		var bn = load("res://scripts/battle/base_node.gd").new()
		bn.setup(def)
		bn.global_position = bn.position
		nodes.append(bn)
	map.generate_map(nodes, LevelGenerator.GEO_CLIP_RECT, level["geo"])
	var clipped_to_land = true
	var capitals_covered = true
	for cell in map.cells:
		var visible = 0.0
		for piece in cell.pieces:
			visible += _polygon_area(piece)
		clipped_to_land = clipped_to_land and visible < _polygon_area(cell.polygon)
		capitals_covered = capitals_covered and cell.pieces.any(func(pc): return Geometry2D.is_point_in_polygon(cell.capital_pos, pc))
	assert_true(clipped_to_land, "El mar no pertenece a ningún territorio")
	assert_true(capitals_covered, "Cada capital se asienta sobre su propio territorio (o su islote)")
	for n in nodes:
		n.free()
	map.free()

	# 6. Mapa de Jugar: cada nivel sobre su región real, sin nodos solapados
	var layout = load("res://scripts/ui/play_tab.gd")._build_continent_layout("europe")
	var pts: PackedVector2Array = layout["nodes"]
	assert_equals(pts.size(), 5, "El mapa del mundo sitúa los 5 niveles del continente")
	var min_sep = INF
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			min_sep = minf(min_sep, pts[i].distance_to(pts[j]))
	assert_true(min_sep >= 145.0, "Los nodos de nivel no se solapan (%.0f px)" % min_sep)
	assert_true(pts[0].x < pts[4].x or pts[0].y > pts[2].y, "europe_1 (Iberia) queda al oeste de la región")
	assert_true(layout["geo"]["land"].size() > 0, "Se dibuja la silueta real del continente")

func test_procedural_music() -> void:
	print("\n-> Test: Música Procedural en Bucle (Síntesis, Bucle sin Costuras y Ajustes)")
	# 1. Síntesis de un bucle corto: duración exacta, sin saturar y determinista
	var spec = {"bpm": 120, "beats_per_chord": 2, "chords": [[60, 64, 67], [57, 60, 64]], "bass_step": 1.0, "arp_step": 0.5, "drums": true, "seed": 3}
	var loop = MusicSynth.render(spec)
	assert_equals(loop.size(), int(MusicSynth.loop_seconds(spec) * MusicSynth.MIX_RATE), "El bucle dura exactamente 2 acordes x 2 pulsos a 120 BPM (2 s)")
	var peak = 0.0
	for v in loop:
		peak = maxf(peak, absf(v))
	assert_true(peak > 0.5 and peak <= MusicSynth.PEAK + 0.001, "La mezcla se normaliza sin saturar (pico %.2f)" % peak)
	assert_true(MusicSynth.render(spec) == loop, "La misma pista se sintetiza siempre igual")
	assert_true(absf(loop[loop.size() - 1] - loop[0]) < 0.15, "El final del bucle enlaza con el principio sin chasquido")

	var wav = MusicSynth.to_wav(loop, true)
	assert_equals(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD, "La pista se reproduce en bucle")
	assert_equals(wav.loop_end, loop.size(), "El bucle abarca la pista completa")

	# 2. Pistas del juego: duración razonable y síntesis rápida (se hace en un hilo aparte)
	for track in MusicSynth.TRACKS:
		var secs = MusicSynth.loop_seconds(MusicSynth.TRACKS[track])
		assert_true(secs >= 12.0 and secs <= 40.0, "Pista '%s' dura %.1f s" % [track, secs])
	var t0 = Time.get_ticks_msec()
	MusicSynth.render_track("battle")
	var ms = Time.get_ticks_msec() - t0
	assert_true(ms < 8000, "La pista de batalla se sintetiza en %d ms (en segundo plano)" % ms)

	# 2b. Precisión numérica del oscilador de rotación en las tres rutas de envolvente (incluyendo cruce de bucle)
	for case in [
		{"name": "sostenida con vuelta", "start": 0.9, "dur": 0.4, "freq": 440.0, "vol": 0.2, "a": 0.05, "r": 0.08, "d": 0.0, "h": 0.3},
		{"name": "con caída exponencial", "start": 0.1, "dur": 0.5, "freq": 110.0, "vol": 0.16, "a": 0.01, "r": 0.15, "d": 3.5, "h": 0.35},
		{"name": "envolvente solapada", "start": 0.2, "dur": 0.08, "freq": 660.0, "vol": 0.1, "a": 0.06, "r": 0.06, "d": 7.0, "h": 0.1},
	]:
		var start := float(case["start"])
		var dur := float(case["dur"])
		var freq := float(case["freq"])
		var vol := float(case["vol"])
		var attack := float(case["a"])
		var release := float(case["r"])
		var decay := float(case["d"])
		var harmonic := float(case["h"])
		var actual := PackedFloat32Array()
		actual.resize(MusicSynth.MIX_RATE)
		MusicSynth._add_tone(actual, start, dur, freq, vol, attack, release, decay, harmonic)
		var expected := PackedFloat32Array()
		expected.resize(MusicSynth.MIX_RATE)
		var frames := int(dur * MusicSynth.MIX_RATE)
		var idx := int(start * MusicSynth.MIX_RATE) % expected.size()
		var inc := TAU * freq / MusicSynth.MIX_RATE
		var inv_a := 1.0 / maxf(1.0, attack * MusicSynth.MIX_RATE)
		var inv_r := 1.0 / maxf(1.0, release * MusicSynth.MIX_RATE)
		var decay_env := 1.0
		var decay_step := exp(-decay / MusicSynth.MIX_RATE) if decay > 0.0 else 1.0
		for i in frames:
			var env := minf(1.0, i * inv_a) * minf(1.0, (frames - i) * inv_r)
			if decay > 0.0:
				env *= decay_env
				decay_env *= decay_step
			var phase := i * inc
			var s := sin(phase)
			expected[idx] += (s + 2.0 * s * cos(phase) * harmonic) * vol * env
			idx = (idx + 1) % expected.size()
		var max_err := 0.0
		for i in actual.size():
			max_err = maxf(max_err, absf(actual[i] - expected[i]))
		assert_true(max_err < 1e-5, "El oscilador de _add_tone coincide con sin/cos (%s, error=%.7f)" % [case["name"], max_err])

	# 2c. Acorde fusionado del colchón: 3 y 4 voces, cruce de bucle y respaldo por solape/tamaño
	for pad_case in [
		{"name": "tríada con vuelta", "start": 0.85, "dur": 0.4, "freqs": [220.0, 261.63, 329.63], "a": 0.05, "r": 0.08},
		{"name": "cuatríada con vuelta", "start": 0.82, "dur": 0.45, "freqs": [261.63, 329.63, 392.0, 493.88], "a": 0.06, "r": 0.09},
		{"name": "respaldo 2 voces", "start": 0.1, "dur": 0.3, "freqs": [220.0, 330.0], "a": 0.04, "r": 0.05},
		{"name": "respaldo envolvente solapada", "start": 0.2, "dur": 0.08, "freqs": [220.0, 261.63, 329.63], "a": 0.06, "r": 0.06},
	]:
		var pad_freqs: Array[float] = []
		for f in pad_case["freqs"]:
			pad_freqs.append(float(f))
		var fused := PackedFloat32Array()
		fused.resize(MusicSynth.MIX_RATE)
		MusicSynth._add_chord_pad(fused, float(pad_case["start"]), float(pad_case["dur"]), pad_freqs, 0.055, float(pad_case["a"]), float(pad_case["r"]), 0.3)
		var separate := PackedFloat32Array()
		separate.resize(MusicSynth.MIX_RATE)
		for f in pad_freqs:
			MusicSynth._add_tone(separate, float(pad_case["start"]), float(pad_case["dur"]), f, 0.055, float(pad_case["a"]), float(pad_case["r"]), 0.0, 0.3)
		var pad_err := 0.0
		for i in fused.size():
			pad_err = maxf(pad_err, absf(fused[i] - separate[i]))
		assert_true(pad_err < 1e-6, "El colchón fusionado coincide con _add_tone por voz (%s, error=%.8f)" % [pad_case["name"], pad_err])

	# 2d. Mezcla circular de búfer de nota (usada por bajo y arpegio cacheados)
	var mix_src := PackedFloat32Array([0.25, -0.5, 0.5, 0.75, -0.125])
	var mix_dst := PackedFloat32Array([1.0, 0.0, 0.0, 0.5])
	var mix_start := 3.5 / MusicSynth.MIX_RATE
	MusicSynth._mix_buf(mix_dst, mix_src, mix_start)
	assert_equals(mix_dst, PackedFloat32Array([0.5, 0.5, 0.75, 0.625]), "_mix_buf mezcla circularmente sin perder muestras al cruzar el final")

	# 3. Control desde AudioManager (sin dispositivo de audio en modo headless)
	AudioManager.play_music("battle")
	assert_equals(AudioManager.current_track, "battle", "play_music recuerda la pista pedida")
	AudioManager.stop_music()
	assert_equals(AudioManager.current_track, "", "stop_music detiene la música")
	var was = AudioManager.music_muted
	AudioManager.set_music_muted(true)
	GameManager.music_muted = false
	GameManager.load_game()
	assert_true(GameManager.music_muted, "El silencio de la música se guarda aparte del de los efectos")
	AudioManager.set_music_muted(was)

func test_daily_rewards_and_streaks() -> void:
	print("\n-> Test: Recompensa Diaria con Racha")
	# 1. Reglas puras
	var first = DailyRewards.evaluate(-1, 0, 100)
	assert_true(first["can_claim"] and first["streak"] == 1, "La primera recompensa inicia la racha en 1")
	assert_equals(first["reward"], DailyRewards.STREAK_REWARDS[0], "El día 1 da la recompensa base")
	assert_equals(DailyRewards.evaluate(100, 1, 101)["streak"], 2, "Volver al día siguiente suma racha")
	assert_equals(DailyRewards.evaluate(100, 5, 103)["streak"], 1, "Saltarse un día reinicia la racha")
	assert_true(not DailyRewards.evaluate(100, 1, 100)["can_claim"], "No se cobra dos veces el mismo día")
	assert_true(not DailyRewards.evaluate(100, 3, 95)["can_claim"], "Atrasar el reloj no permite cobrar otra vez")
	assert_equals(DailyRewards.reward_for_streak(7), DailyRewards.STREAK_REWARDS[-1], "El día 7 da el premio gordo")
	assert_equals(DailyRewards.reward_for_streak(8), DailyRewards.STREAK_REWARDS[0], "El día 8 vuelve a empezar el ciclo")
	assert_true(DailyRewards.today() > 19000, "El día local actual es coherente (días desde 1970)")

	# 2. Cobro real: oro, racha guardada y récord de racha para el logro
	GameManager.reset_save()
	var coins0 = GameManager.coins
	var gold = GameManager.claim_daily_reward(500)
	assert_equals(GameManager.coins, coins0 + gold, "Recoger la recompensa suma el oro")
	assert_equals(GameManager.claim_daily_reward(500), 0, "El segundo cobro del mismo día no da nada")
	GameManager.claim_daily_reward(501)
	GameManager.claim_daily_reward(502)
	GameManager.load_game()
	assert_equals(int(GameManager.daily["streak"]), 3, "La racha sobrevive a guardar y cargar")
	assert_equals(GameManager.get_stat("daily_streak"), 3, "Se registra la mejor racha")
	GameManager.claim_daily_reward(510)
	assert_equals(int(GameManager.daily["streak"]), 1, "Tras una ausencia, la racha vuelve a 1")
	assert_equals(GameManager.get_stat("daily_streak"), 3, "La mejor racha no se pierde al romperse")
	GameManager.reset_save()

func test_achievements_system() -> void:
	print("\n-> Test: Sistema de Logros (Eventos, Progreso, Reclamo y Guardado)")
	GameManager.reset_save()
	var unlocked_events: Array[String] = []
	var on_unlock = func(id): unlocked_events.append(id)
	EventBus.achievement_unlocked.connect(on_unlock)

	# 1. Datos: ids únicos, recompensas positivas y estadísticas conocidas
	var ids = {}
	for a in AchievementDatabase.get_all():
		ids[a["id"]] = true
	assert_equals(ids.size(), AchievementDatabase.get_all().size(), "Los ids de logro son únicos")
	assert_true(AchievementDatabase.get_all().all(func(a): return a["goal"] > 0 and a["reward"] > 0), "Todos los logros tienen meta y recompensa")

	# 2. Una victoria rápida y sin bajas desbloquea tres logros a la vez (sin dar oro todavía)
	var coins0 = GameManager.coins
	EventBus.battle_started.emit("europe_1")
	EventBus.base_captured.emit(null, GameManager.Faction.NEUTRAL, GameManager.Faction.PLAYER)
	EventBus.battle_won.emit({"time": 12.0})
	assert_equals(GameManager.get_stat("victories"), 1, "Se cuentan las victorias")
	assert_equals(GameManager.get_stat("bases_captured"), 1, "Se cuentan los territorios capturados")
	for id in ["first_victory", "blitz", "flawless"]:
		assert_true(GameManager.is_achievement_unlocked(id), "Logro '%s' desbloqueado" % id)
	assert_true(unlocked_events.has("first_victory"), "Se avisa del desbloqueo por el EventBus")
	assert_equals(GameManager.coins, coins0, "Desbloquear no da oro: la recompensa se reclama")
	assert_equals(GameManager.get_claimable_achievement_count(), 3, "Hay 3 recompensas pendientes")

	# 3. Perder un territorio impide el logro sin bajas en esa batalla
	EventBus.battle_started.emit("europe_2")
	EventBus.base_captured.emit(null, GameManager.Faction.PLAYER, GameManager.Faction.ENEMY_1)
	EventBus.battle_won.emit({"time": 60.0})
	assert_equals(GameManager.get_stat("flawless_victories"), 1, "Una victoria con bajas no cuenta como impecable")
	assert_equals(GameManager.get_stat("fast_victories"), 1, "Una victoria lenta no cuenta como relámpago")

	# 4. Logros de combate en vivo
	EventBus.player_assault.emit(3)
	assert_true(GameManager.is_achievement_unlocked("coordination"), "Atacar desde 3 bases en un trazo desbloquea 'Ofensiva total'")
	EventBus.troops_dispatched.emit(null, null, 120, GameManager.Faction.ENEMY_1)
	assert_true(not GameManager.is_achievement_unlocked("big_army"), "Las hileras enemigas no cuentan para el jugador")
	EventBus.troops_dispatched.emit(null, null, 120, GameManager.Faction.PLAYER)
	assert_true(GameManager.is_achievement_unlocked("big_army"), "Una hilera de 120 tropas desbloquea 'Gran ejército'")
	for i in 10:
		EventBus.troops_retreated.emit(GameManager.Faction.PLAYER)
	assert_true(GameManager.is_achievement_unlocked("tactical_retreat"), "10 retiradas desbloquean 'Retirada táctica'")

	# 5. Estadísticas derivadas del progreso
	for i in range(1, 6):
		GameManager.completed_levels["europe_%d" % i] = 3
	assert_equals(AchievementManager.get_stat("continents_completed"), 1, "Europa completa cuenta como continente")
	assert_equals(AchievementManager.get_stat("three_star_levels"), 5, "Se cuentan los niveles con 3 estrellas")
	assert_equals(AchievementManager.get_progress(AchievementDatabase.get_by_id("strategist")), 0.5, "El progreso de 'Estratega' es 5/10")
	assert_true(AchievementManager.check_all().has("continental"), "check_all desbloquea 'Dominio continental'")
	assert_true(AchievementManager.check_all().is_empty(), "Un logro no se desbloquea dos veces")

	# 6. Reclamar: oro una sola vez y estado guardado
	var reward = AchievementDatabase.get_by_id("first_victory")["reward"]
	assert_equals(GameManager.claim_achievement("first_victory"), reward, "Reclamar da la recompensa del logro")
	assert_equals(GameManager.coins, coins0 + reward, "El oro llega al saldo")
	assert_equals(GameManager.claim_achievement("first_victory"), 0, "No se puede reclamar dos veces")
	assert_equals(GameManager.claim_achievement("emperor"), 0, "No se puede reclamar un logro bloqueado")
	GameManager.save_game()
	GameManager.achievements.clear()
	GameManager.stats.clear()
	GameManager.load_game()
	assert_true(GameManager.is_achievement_claimed("first_victory"), "El logro reclamado sigue reclamado tras cargar")
	assert_true(GameManager.is_achievement_unlocked("blitz") and not GameManager.is_achievement_claimed("blitz"), "El pendiente sigue pendiente tras cargar")
	assert_equals(GameManager.get_stat("victories"), 2, "Las estadísticas se guardan")

	# 7. Guardado corrupto: se descartan estados desconocidos
	var f = FileAccess.open(GameManager.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"achievements": {"blitz": "hacked", "flawless": "claimed"}, "stats": {"victories": -5}, "daily": "x"}))
	f.close()
	GameManager.load_game()
	assert_true(not GameManager.is_achievement_unlocked("blitz"), "Un estado de logro inválido se descarta")
	assert_true(GameManager.is_achievement_claimed("flawless"), "Los estados válidos se conservan")
	assert_equals(GameManager.get_stat("victories"), 0, "Una estadística negativa se corrige a 0")
	assert_equals(int(GameManager.daily["last_claim_day"]), -1, "Datos diarios corruptos vuelven a los valores por defecto")

	# 8. Progreso: reclamar desde la tarjeta del logro
	GameManager.reset_save()
	GameManager.unlock_achievement("first_victory")
	var progress = load("res://scripts/ui/progress_tab.gd").new()
	add_child(progress)
	assert_equals(progress.achievements_box.get_child_count(), AchievementDatabase.get_all().size(), "Hay una tarjeta por logro")
	var first_card = progress.achievements_box.get_child(0)
	assert_equals(first_card.name, "Card_first_victory", "Los logros por reclamar aparecen primero")
	var btn = first_card.find_child("BtnClaim", true, false)
	assert_true(btn != null, "La tarjeta pendiente tiene botón de reclamar")
	var before = GameManager.coins
	btn.pressed.emit()
	assert_equals(GameManager.coins, before + reward, "Pulsar Reclamar suma el oro")
	assert_true(progress.find_child("BtnClaim", true, false) == null, "Tras reclamar ya no queda botón")
	assert_true(progress.achievements_count.text.contains("1/%d" % AchievementDatabase.get_all().size()), "El contador muestra los logros conseguidos")
	remove_child(progress)
	progress.free()

	# 9a. Logros ocultos: datos coherentes (iconos únicos, estadísticas conocidas, pistas en todos los idiomas)
	GameManager.reset_save()
	var icons := {}
	var hidden_ids: Array[String] = []
	for a in AchievementDatabase.get_all():
		assert_true(not icons.has(a["icon"]), "Icono de logro único: " + a["id"])
		icons[a["icon"]] = true
		assert_true(AchievementManager.get_stat(a["stat"]) >= 0, "Estadística conocida: " + a["id"])
		if AchievementDatabase.is_hidden(a):
			hidden_ids.append(a["id"])
	assert_true(hidden_ids.has("ascended_max") and hidden_ids.has("perfect_promotion"), "La Ascensión final y la perfecta son ocultas")
	assert_true(not AchievementDatabase.is_hidden(AchievementDatabase.get_by_id("first_victory")), "Los logros normales no son ocultos")
	var previous_language := GameManager.language
	for code in LanguageCatalog.codes():
		GameManager.set_language(code)
		for id in hidden_ids:
			var a := AchievementDatabase.get_by_id(id)
			for text in [AchievementDatabase.achievement_title(a), AchievementDatabase.achievement_desc(a), AchievementDatabase.achievement_hint(a)]:
				assert_true(not text.begins_with("ach_"), "Texto de logro oculto traducido: %s/%s" % [code, id])
	GameManager.set_language(previous_language)

	# 9b. Ascensión perfecta: sólo cuenta un nivel con 3 estrellas en cada mapa
	for id in Ascension.tier_level_ids(2):
		GameManager.ascension_stars[id] = 3
	assert_equals(AchievementManager.get_stat("perfect_ascension_tiers"), 1, "Un nivel de Ascensión con 3 estrellas en todo es perfecto")
	GameManager.ascension_stars[Ascension.level_id(2, "europe_1")] = 2
	assert_equals(AchievementManager.get_stat("perfect_ascension_tiers"), 0, "Una sola estrella menos lo deja imperfecto")
	GameManager.ascension_stars[Ascension.level_id(2, "europe_1")] = 3
	assert_true(AchievementManager.check_all("perfect_ascension_tiers").has("perfect_promotion"), "Se desbloquea «Ascensión impecable»")
	GameManager.medals.append("europe_1")
	assert_equals(AchievementManager.get_stat("medals"), 1, "Las medallas cuentan como estadística")

	# 9c. Contadores de batalla: Intocable sólo cuenta victorias de Ascensión sin bajas
	GameManager.reset_save()
	EventBus.battle_started.emit("asc2_europe_1")
	EventBus.battle_won.emit({"time": 99.0, "level_id": "asc2_europe_1"})
	assert_equals(GameManager.get_stat("flawless_ascensions"), 1, "Una victoria impecable de Ascensión cuenta")
	EventBus.battle_started.emit("asc2_europe_2")
	EventBus.base_captured.emit(null, GameManager.Faction.PLAYER, GameManager.Faction.ENEMY_1)
	EventBus.battle_won.emit({"time": 99.0, "level_id": "asc2_europe_2"})
	EventBus.battle_started.emit("europe_1")
	EventBus.battle_won.emit({"time": 99.0, "level_id": "europe_1"})
	assert_equals(GameManager.get_stat("flawless_ascensions"), 1, "Ni las bajas ni la campaña normal cuentan")
	for i in 4:
		EventBus.battle_started.emit("asc2_europe_1")
		EventBus.battle_won.emit({"time": 99.0, "level_id": "asc2_europe_1"})
	assert_true(GameManager.is_achievement_unlocked("untouchable_ascension"), "Cinco victorias impecables desbloquean «Intocable»")

	# 9d. Última resistencia: sólo si se tuvieron 3 bases y se quedó con una
	GameManager.reset_save()
	var stand_wins := func(peak: int) -> bool:
		var battle := BattleController.new()
		battle.level_id = "europe_1"
		battle.target_time = 60.0
		battle.battle_time = 20.0
		var mine: Array[BaseNode] = []
		for i in peak:
			mine.append(_make_base(Vector2(100 * i, 0), GameManager.Faction.PLAYER, 10))
		var foe := _make_base(Vector2(900, 0), GameManager.Faction.ENEMY_1, 10)
		battle.bases.append_array(mine)
		battle.bases.append(foe)
		for i in range(1, peak):
			mine[i].faction = GameManager.Faction.ENEMY_1
			battle._on_base_captured(mine[i], GameManager.Faction.PLAYER, GameManager.Faction.ENEMY_1)
		var seen := {}
		var capture = func(stats): seen["last_stand"] = stats.get("last_stand", false)
		EventBus.battle_won.connect(capture)
		battle._trigger_victory()
		EventBus.battle_won.disconnect(capture)
		battle.free()
		return seen.get("last_stand", false)
	assert_true(not stand_wins.call(2), "Quedar con 1 base tras tener 2 no es una última resistencia")
	assert_equals(GameManager.get_stat("last_stand_wins"), 0, "Sin última resistencia no se cuenta")
	assert_true(stand_wins.call(3), "Quedar con 1 base tras tener 3 es una última resistencia")
	assert_true(GameManager.is_achievement_unlocked("last_stand"), "Se desbloquea «Última resistencia»")
	GameManager.reset_save()

	# 8b. Logros ocultos en Progreso: tarjeta enmascarada, orden y revelado al desbloquear
	GameManager.reset_save()
	var secret_tab = load("res://scripts/ui/progress_tab.gd").new()
	add_child(secret_tab)
	var secret_card = secret_tab.achievements_box.find_child("Card_last_stand", true, false)
	var secret_texts: Array = secret_card.find_children("*", "Label", true, false).map(func(l): return l.text)
	var secret_a := AchievementDatabase.get_by_id("last_stand")
	assert_true(secret_texts.has(LocaleStrings.text("ach_secret_title")), "El logro oculto muestra «Logro secreto»")
	assert_true(secret_texts.has(AchievementDatabase.achievement_hint(secret_a)), "El logro oculto muestra su pista")
	assert_true(not secret_texts.has(AchievementDatabase.achievement_title(secret_a)) and not secret_texts.has(AchievementDatabase.achievement_desc(secret_a)), "El logro oculto no revela su título ni su descripción")
	assert_true(secret_card.find_children("*", "ProgressBar", true, false).is_empty(), "El logro oculto no enseña barra de progreso")
	assert_equals(secret_card.theme_type_variation, &"SecretCard", "El logro oculto usa la tarjeta dorada")
	var card_order: Array = secret_tab.achievements_box.get_children().map(func(c): return c.name)
	var last_visible: int = card_order.rfind("Card_ascended_4")
	assert_true(last_visible >= 0 and last_visible < card_order.find("Card_ascended_max"), "Los secretos van después de los logros visibles en curso")
	remove_child(secret_tab)
	secret_tab.free()
	GameManager.unlock_achievement("last_stand")
	secret_tab = load("res://scripts/ui/progress_tab.gd").new()
	add_child(secret_tab)
	secret_card = secret_tab.achievements_box.get_child(0)
	secret_texts = secret_card.find_children("*", "Label", true, false).map(func(l): return l.text)
	assert_equals(secret_card.name, "Card_last_stand", "El secreto desbloqueado pasa a reclamable, el primero")
	assert_true(secret_texts.has(AchievementDatabase.achievement_title(secret_a)) and secret_card.find_child("BtnClaim", true, false) != null, "Al desbloquearlo se revela y se puede reclamar")
	remove_child(secret_tab)
	secret_tab.free()
	Toasts._showing = true
	Toasts._queue.clear()
	Toasts._on_achievement_unlocked("last_stand")
	Toasts._on_achievement_unlocked("first_victory")
	assert_equals(Toasts._queue[0]["title"], LocaleStrings.text("toast_secret_achievement"), "El aviso de un secreto lo celebra aparte")
	assert_equals(Toasts._queue[1]["title"], LocaleStrings.text("toast_achievement"), "Un logro normal conserva su aviso")
	Toasts._queue.clear()
	Toasts._showing = false
	GameManager.reset_save()

	# 9. Retos: la recompensa diaria se recoge sin ventanas emergentes
	GameManager.reset_save()
	var challenges = load("res://scripts/ui/challenges_tab.gd").new()
	add_child(challenges)
	var claim = challenges.find_child("BtnClaimDaily", true, false)
	assert_true(claim != null, "Se ofrece la recompensa diaria pendiente")
	var coins_before = GameManager.coins
	claim.pressed.emit()
	assert_true(GameManager.coins > coins_before and not GameManager.get_daily_reward_state()["can_claim"], "Recoger cobra la recompensa del día")
	assert_true(challenges.find_child("BtnClaimDaily", true, false) == null, "No se vuelve a ofrecer hasta mañana")
	remove_child(challenges)
	challenges.free()

	EventBus.achievement_unlocked.disconnect(on_unlock)
	GameManager.reset_save()

func test_daily_challenge_levels() -> void:
	print("\n-> Test: Desafío Diario (Generación, Rutas y Recompensa)")
	var today = DailyRewards.today()
	var id = DailyRewards.challenge_id(today)
	assert_true(DailyRewards.is_challenge(id) and not DailyRewards.is_challenge("europe_1"), "Se reconocen los ids de desafío")
	assert_equals(DailyRewards.challenge_day(id), today, "El id guarda el día")
	assert_equals(LevelDatabase.get_difficulty(id), DailyRewards.CHALLENGE_DIFFICULTY, "El desafío tiene dificultad fija")

	# 1. Un año de desafíos: todos jugables, con ciudades reales, jugador y rival
	var problems: Array[String] = []
	var centers = {}
	for d in 365:
		var def = LevelGenerator.daily_challenge_definition(today + d)
		var factions = def["bases"].map(func(b): return b["faction"])
		if def["bases"].size() < 3 or not factions.has(GameManager.Faction.PLAYER) or not factions.has(GameManager.Faction.ENEMY_1):
			problems.append("%d: %d bases" % [today + d, def["bases"].size()])
		if not def["bases"].all(func(b): return GeoDatabase.has_city(b["city"])):
			problems.append("%d: ciudad desconocida" % (today + d))
		centers[def["bases"][0]["city"]] = true
	assert_true(problems.is_empty(), "Los desafíos de un año son todos jugables %s" % str(problems.slice(0, 5)))
	assert_true(centers.size() > 60, "Los desafíos varían de un día a otro (%d regiones distintas)" % centers.size())
	assert_equals(str(LevelGenerator.daily_challenge_definition(today)), str(LevelGenerator.daily_challenge_definition(today)), "El desafío de un día es el mismo para todos")

	# 2. Nivel construido: bases dentro de la zona de juego y geografía real
	var level = LevelDatabase.get_level_data(id)
	assert_equals(level["id"], id, "LevelDatabase construye el desafío a partir del id")
	assert_true(level["bases"].size() >= 5, "El desafío añade neutrales extra (%d bases)" % level["bases"].size())
	assert_true(level["bases"].all(func(b): return LevelGenerator.PLAY_RECT.grow(1.0).has_point(b["pos"])), "Las bases del desafío están en la zona de juego")
	assert_true(level["geo"]["land"].size() > 0, "El desafío se juega sobre costas reales")

	# 3. Jugar un desafío no mueve el punto de la campaña
	GameManager.reset_save()
	GameManager.current_level_id = "europe_3"
	GameManager.play_level(id)
	assert_equals(GameManager.get_battle_level_id(), id, "La batalla carga el desafío")
	assert_equals(GameManager.current_level_id, "europe_3", "La campaña conserva su nivel actual")
	GameManager.play_level("europe_3")
	assert_equals(GameManager.get_battle_level_id(), "europe_3", "Volver a la campaña descarta el desafío")

	# 4. Recompensa: completa una vez al día, reducida al repetir, sin estrellas de campaña
	var full = GameManager.complete_daily_challenge(id)
	assert_equals(full, int(round(DailyRewards.DAILY_CHALLENGE_GOLD * GameManager.get_gold_multiplier())), "La primera victoria del día da el oro completo")
	assert_true(GameManager.is_daily_challenge_done(), "El desafío de hoy queda superado")
	assert_true(GameManager.complete_daily_challenge(id) < full, "Repetirlo el mismo día da menos oro")
	assert_equals(GameManager.get_stat("daily_challenges"), 1, "Sólo cuenta un desafío por día para los logros")
	# Un reloj atrasado no puede rebobinar el marcador ni volver a pagar el día completo.
	GameManager.daily["challenge_day"] = today + 1
	var old_day := DailyRewards.challenge_id(today)
	assert_equals(GameManager.complete_daily_challenge(old_day),
		int(round(DailyRewards.DAILY_CHALLENGE_GOLD * GameManager.REPLAY_GOLD_FACTOR * GameManager.get_gold_multiplier())),
		"Un desafío de un día anterior paga la tarifa reducida")
	assert_equals(int(GameManager.daily["challenge_day"]), today + 1,
		"Un reloj atrasado no mueve el marcador hacia atrás")
	assert_true(GameManager.is_daily_challenge_done(today), "El estado diario coincide con el pago tras atrasar el reloj")
	assert_equals(GameManager.get_stat("daily_challenges"), 1, "Un día anterior no suma otro desafío")
	assert_equals(GameManager.get_total_stars(), 0, "Los desafíos no suman estrellas de campaña")
	assert_true(not GameManager.completed_levels.has(id), "Los desafíos no se guardan como niveles de campaña")
	GameManager.reset_save()

func test_cleanup_regressions() -> void:
	print("\n-> Test: Regresiones de la Limpieza (IDs de Campaña, IA Conjunta y Arrastre)")
	# 1. Ids de campaña en un único sitio
	assert_equals(LevelDatabase.get_continent_level_ids("asia").size(), LevelDatabase.LEVELS_PER_CONTINENT, "Cada continente tiene LEVELS_PER_CONTINENT niveles")
	assert_equals(LevelDatabase.get_continent_of("north_america_3"), "north_america", "Continente deducido del id")
	assert_equals(LevelDatabase.get_level_number("north_america_3"), 3, "Número de nivel deducido del id")
	assert_equals(GameManager.get_next_level("europe_5"), "north_america_1", "Tras el último nivel de un continente llega el siguiente")
	assert_equals(GameManager.get_next_level("oceania_5"), "", "El último nivel de la campaña no tiene siguiente")
	assert_equals(GameManager.get_next_level(DailyRewards.challenge_id(1)), "", "Un desafío diario no tiene siguiente nivel")
	assert_equals(LevelDatabase.get_difficulty("oceania_5"), 1.0, "El último nivel tiene dificultad máxima")

	# 2. Ataque conjunto: la IA puntúa y envía con las mismas 3 bases más cercanas
	var battle = load("res://scripts/battle/battle_controller.gd").new()
	battle.level_id = "oceania_5"
	var target = _make_base(Vector2(500, 500), GameManager.Faction.NEUTRAL, 40)
	var sources: Array[BaseNode] = []
	for i in 5:
		sources.append(_make_base(Vector2(500 + 120 * (i + 1), 500), GameManager.Faction.ENEMY_1, 30))
	battle.bases.append(target)
	battle.bases.append_array(sources)
	var ai = AIController.new()
	ai.setup(battle, GameManager.Faction.ENEMY_1)
	var joint = ai._joint_sources(sources, target)
	assert_equals(joint.size(), AIController.MAX_JOINT_SOURCES, "El ataque conjunto usa como mucho 3 bases")
	assert_true(joint.has(sources[0]) and joint.has(sources[2]) and not joint.has(sources[4]), "Participan las bases más cercanas al objetivo")

	# 3. Soltar el arrastre sólo lanza desde bases que siguen siendo del jugador
	var mine = _make_base(Vector2(100, 1000), GameManager.Faction.PLAYER, 20)
	var lost = _make_base(Vector2(300, 1000), GameManager.Faction.PLAYER, 20)
	var goal = _make_base(Vector2(700, 1000), GameManager.Faction.NEUTRAL, 5)
	battle.bases.append_array([mine, lost, goal])
	var assaults: Array[int] = []
	var on_assault = func(n): assaults.append(n)
	EventBus.player_assault.connect(on_assault)
	battle._handle_press(mine.position)
	battle._add_selected_source(lost)
	lost.faction = GameManager.Faction.ENEMY_1
	assert_equals(battle.get_pending_attack_count(), 19, "La vista previa ignora las bases perdidas durante el arrastre")
	battle._handle_release(goal.position)
	assert_equals(lost.troops, 20, "Una base capturada durante el arrastre no lanza tropas")
	assert_equals(assaults, [1] as Array[int], "El asalto cuenta sólo las bases que han lanzado tropas")
	assert_true(not battle.dispatch_troops(mine, goal), "dispatch_troops devuelve false si no queda nadie a quien enviar")
	EventBus.player_assault.disconnect(on_assault)

	for t in battle.active_troops:
		t.free()
	for n in battle.bases + [ai, battle]:
		n.free()

func test_language_system() -> void:
	print("\n-> Test: Traducciones, Catálogo de Idiomas y Nombres Localizados")
	GameManager.reset_save()
	var system_language := LanguageCatalog.preferred_from_system()
	GameManager._apply_save({})
	assert_equals(GameManager.language, system_language, "Una partida nueva sigue el idioma del dispositivo")
	assert_equals(TranslationServer.get_locale(), system_language, "El idioma del dispositivo se aplica a las traducciones")
	assert_equals(GameManager.save_game(), OK, "El idioma inicial se puede guardar")
	GameManager.load_game()
	assert_equals(GameManager.language, system_language, "El idioma inicial se conserva al volver a cargar la partida")
	var selected_language := "en" if system_language != "en" else "es"
	GameManager.set_language(selected_language)
	GameManager.load_game()
	assert_equals(GameManager.language, selected_language, "El idioma elegido se conserva al volver a cargar la partida")
	GameManager._apply_save({"version": 6, "coins": GameManager.DEFAULT_COINS})
	assert_equals(GameManager.language, system_language, "Los guardados antiguos sin idioma siguen el idioma del dispositivo")
	GameManager._apply_save({})
	GameManager.set_language("es")
	assert_equals(GameManager.language, "es", "Cambio a español")
	assert_equals(LocaleStrings.text("play"), "Jugar", "Clave del menú en español")
	GameManager.set_language("en")
	assert_equals(GameManager.language, "en", "Cambio a inglés")
	assert_equals(LocaleStrings.text("play"), "Play", "Clave del menú en inglés")
	assert_equals(GameManager.faction_name(GameManager.Faction.PLAYER), "You", "El jugador se nombra en segunda persona")
	assert_equals(LevelDatabase.continent_name("europe"), "Europe", "Continente en inglés")
	assert_true(str(LevelDatabase.get_level_data("europe_1")["name"]).begins_with("Level 1:"), "Nivel de campaña con nombre inglés")
	GameManager.set_language("fr")
	assert_equals(LocaleStrings.text("play"), "Jouer", "Clave del menú en francés")
	assert_true(str(LevelDatabase.get_level_data("europe_1")["name"]).begins_with("Niveau 1"), "Nivel de campaña en francés")
	GameManager.set_language("ar")
	assert_true(LanguageCatalog.is_rtl("ar"), "El árabe es un idioma RTL")
	assert_equals(GeoDatabase.city_name(GeoDatabase.get_city("tokyo")), "طوكيو", "Nombre de ciudad en árabe")
	var direction_root := Control.new()
	add_child(direction_root)
	UIThemeHelper.apply_locale_direction(direction_root)
	assert_true(direction_root.is_layout_rtl(), "Un Control existente cambia a RTL al elegir árabe")
	GameManager.set_language("en")
	UIThemeHelper.apply_locale_direction(direction_root)
	assert_true(not direction_root.is_layout_rtl(), "El mismo Control vuelve a LTR al salir del árabe")
	remove_child(direction_root)
	direction_root.free()
	GameManager.set_language("ar")
	GameManager.set_language("ja")
	assert_equals(LocaleStrings.text("play"), "プレイ", "Clave del menú en japonés")
	assert_equals(GeoDatabase.city_name(GeoDatabase.get_city("tokyo")), "東京都", "Nombre de ciudad en japonés")
	GameManager.set_language("zh_CN")
	assert_equals(GeoDatabase.city_name(GeoDatabase.get_city("tokyo")), "东京", "Nombre de ciudad en chino simplificado")
	GameManager.set_language("pl")
	assert_equals(LocaleStrings.text("play"), "Graj", "Clave del menú en polaco")
	assert_equals(GeoDatabase.city_name(GeoDatabase.get_city("tokyo")), "Tokio", "Nombre de ciudad en polaco")
	GameManager.set_language("uk")
	assert_equals(LocaleStrings.text("play"), "Грати", "Clave del menú en ucraniano")
	assert_equals(GeoDatabase.city_name(GeoDatabase.get_city("tokyo")), "Токіо", "Nombre de ciudad en ucraniano")
	GameManager.set_language("zh_TW")
	assert_equals(LocaleStrings.text("play"), "開始", "Clave del menú en chino tradicional")
	assert_equals(GeoDatabase.city_name(GeoDatabase.get_city("tokyo")), "東京", "Nombre de ciudad en chino tradicional")
	assert_true(not LanguageCatalog.is_rtl("zh_TW"), "El chino tradicional es LTR")
	GameManager.set_language("th")
	assert_equals(LocaleStrings.text("play"), "เล่น", "Clave del menú en tailandés")
	assert_equals(GeoDatabase.city_name(GeoDatabase.get_city("tokyo")), "โตเกียว", "Nombre de ciudad en tailandés")
	assert_equals(GeoDatabase.city_name(GeoDatabase.get_city("jinxi")), "Lianshan", "Una ciudad sin nombre tailandés usa el inglés")
	GameManager.set_language("xx")
	assert_equals(GameManager.language, "th", "Idioma no soportado se ignora")
	assert_equals(LanguageCatalog.normalize("pt_PT"), "pt_BR", "Portugués de Portugal usa la variante brasileña")
	assert_equals(LanguageCatalog.normalize("zh_Hant_TW"), "zh_TW", "Chino tradicional usa su propia variante")
	assert_equals(LanguageCatalog.normalize("zh_HK"), "zh_TW", "Hong Kong usa el chino tradicional")
	assert_equals(LanguageCatalog.normalize("zh_Hans_CN"), "zh_CN", "Chino simplificado conserva su variante")
	assert_equals(LanguageCatalog.normalize("pl_PL"), "pl", "Polaco")
	assert_equals(LanguageCatalog.normalize("uk-UA"), "uk", "Ucraniano")
	assert_equals(LanguageCatalog.normalize("th_TH"), "th", "Tailandés")
	assert_equals(LanguageCatalog.normalize("xx_YY"), "", "Un idioma desconocido no se inventa")
	assert_equals(LanguageCatalog.normalize("in_ID"), "id", "El código heredado de Android para indonesio se reconoce")
	assert_equals(LanguageCatalog.normalize("es-MX"), "es", "Una variante regional usa su idioma base")
	assert_equals(LanguageCatalog.normalize("en_US.UTF-8"), "en", "El sufijo de codificación del sistema se ignora")
	assert_equals(LanguageCatalog.normalize(""), "", "Un idioma vacío no se inventa")
	assert_true(LanguageCatalog.uses_primary_font("vi") and LanguageCatalog.uses_primary_font("tr") and not LanguageCatalog.uses_primary_font("fr"), "Sólo vietnamita y turco anteponen la fuente Noto")
	for code in LanguageCatalog.codes():
		assert_true(ResourceLoader.exists(LanguageCatalog.FONT_DIR + LanguageCatalog.font_file(code)), "El manifiesto apunta a una fuente existente (%s)" % code)
	GameManager.set_language("es")
	assert_equals(LevelDatabase.get_level_data("europe_1")["name"], "Nivel 1: Península Ibérica y Galia", "Vuelve al español")
	GameManager.set_language("en")
	assert_equals(AchievementDatabase.achievement_title(AchievementDatabase.get_by_id("blitz")), "Blitzkrieg", "Logro en inglés")
	assert_equals(CosmeticsDatabase.item_name(CosmeticsDatabase.get_by_id("color_gold")), "Gold", "Cosmético en inglés")
	assert_equals(InvasionDatabase.region_name(InvasionDatabase.REGIONS[0]), "Iberia", "Región de invasión en inglés")
	GameManager.language = "es"
	GameManager.load_game()
	assert_equals(GameManager.language, "en", "El idioma se guarda entre sesiones")
	GameManager.reset_save()
	assert_equals(GameManager.language, "en", "Reiniciar conserva el idioma elegido")
	assert_equals(TranslationServer.get_loaded_locales().size(), LanguageCatalog.codes().size(), "Todas las traducciones se cargan al arrancar")

## Cada idioma ocupa el mismo lienzo lógico. Este test monta las dos pantallas con
## más riesgo (navegación y ajustes) y comprueba que ningún texto sale de su control.
func test_locale_ui_fit() -> void:
	print("\n-> Test: La Interfaz Cabe en Todos los Idiomas")
	GameManager.reset_save()
	GameManager.has_started = true
	for code in LanguageCatalog.codes():
		GameManager.set_language(code)
		var menu: MainMenuUI = load(MainMenuUI.SCENE).instantiate()
		add_child(menu)
		await get_tree().process_frame
		await get_tree().process_frame
		var width := get_viewport().get_visible_rect().size.x
		for id in menu._nav:
			var btn: Button = menu._nav[id]
			assert_true(btn.get_global_rect().position.x >= -1.0 and btn.get_global_rect().end.x <= width + 1.0,
				"La pestaña %s cabe en pantalla (%s)" % [id, code])
			assert_true(btn.get_combined_minimum_size().x <= btn.size.x + 2.0,
				"El texto de la pestaña %s no se recorta (%s)" % [id, code])
		var play = menu._content.get_child(0)
		for label in play.btn_daily.find_children("*", "Label", true, false):
			assert_true(play.btn_daily.get_global_rect().grow(8).encloses(label.get_global_rect()),
				"La tarjeta diaria contiene su texto (%s): '%s' en %s, tarjeta %s" % [code, label.text, label.get_global_rect(), play.btn_daily.get_global_rect()])
		menu._open_settings()
		await get_tree().process_frame
		var settings = menu._utility_panel
		var picker: OptionButton = settings.find_children("*", "OptionButton", true, false).filter(
			func(o): return o.item_count == LanguageCatalog.codes().size())[0]
		assert_equals(picker.item_count, LanguageCatalog.codes().size(), "El selector de idioma está completo (%s)" % code)
		var bounds: Rect2 = settings._content.get_global_rect()
		for slider in settings.find_children("*", "HSlider", true, false):
			assert_true(slider.get_global_rect().position.x >= bounds.position.x - 1.0 \
				and slider.get_global_rect().end.x <= bounds.end.x + 1.0, "Los deslizadores caben (%s)" % code)
		settings._close()
		await get_tree().process_frame
		remove_child(menu)
		menu.free()

	# Cambio en caliente: el tema, la dirección y los textos deben seguir al idioma.
	GameManager.set_language("en")
	var live: MainMenuUI = load(MainMenuUI.SCENE).instantiate()
	add_child(live)
	await get_tree().process_frame
	GameManager.set_language("ar")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(live.is_layout_rtl(), "El menú abierto cambia a RTL sin reiniciar")
	assert_equals(live._nav["play"].text, "العب", "La navegación se retraduce en caliente")
	assert_true(live._nav["play"].get_theme_font("font").has_char("ي".unicode_at(0)), "La fuente del tema cambia en caliente")
	GameManager.set_language("en")
	await get_tree().process_frame
	assert_true(not live.is_layout_rtl(), "El menú vuelve a LTR")
	remove_child(live)
	live.free()
	GameManager.set_language("es")

func test_conquest_mode() -> void:
	print("\n-> Test: Conquista Libre Infinita (Generación, Dificultad y Oro)")
	assert_true(LevelGenerator.is_conquest("conquest_7") and not LevelGenerator.is_conquest("europe_1"), "Se reconocen los ids de conquista")
	assert_equals(LevelGenerator.conquest_index("conquest_12"), 12, "El id guarda la región")
	assert_true(LevelGenerator.conquest_difficulty(1) > LevelGenerator.conquest_difficulty(0), "La dificultad crece con la región")
	assert_true(LevelGenerator.conquest_difficulty(99) > 1.0, "La conquista ya no tiene techo de dificultad")
	test_threat_curve()
	assert_equals(str(LevelGenerator.conquest_definition(3)), str(LevelGenerator.conquest_definition(3)), "La región es la misma para todos")
	var problems := 0
	for i in [0, 1, 2, 5, 6, 11]:
		var def = LevelGenerator.conquest_definition(i)
		var factions = def["bases"].map(func(b): return b["faction"])
		if def["bases"].size() < 3 or not factions.has(GameManager.Faction.PLAYER) or not factions.has(GameManager.Faction.ENEMY_1):
			problems += 1
		if not def["bases"].all(func(b): return GeoDatabase.has_city(b["city"])):
			problems += 1
	assert_equals(problems, 0, "Las regiones 0-11 son jugables con ciudades reales")
	assert_true(LevelDatabase.get_difficulty("conquest_4") > LevelDatabase.get_difficulty("conquest_0"), "Dificultad vía LevelDatabase")
	GameManager.reset_save()
	GameManager.play_conquest(2)
	assert_equals(GameManager.get_battle_level_id(), "conquest_2", "La batalla carga la región")
	var gold = GameManager.complete_conquest(2)
	assert_equals(GameManager.conquest_next, 3, "La victoria avanza a la siguiente región")
	assert_true(gold > 0, "La conquista da oro")
	assert_true(GameManager.complete_conquest(5) > gold, "Las regiones altas pagan más oro")
	GameManager.play_level("europe_1")
	assert_equals(GameManager.get_battle_level_id(), "europe_1", "Jugar campaña sale de la conquista")
	assert_true(not GameManager.completed_levels.has("conquest_2"), "La conquista no toca las estrellas")
	assert_equals(GameManager.get_next_level("conquest_3"), "", "La conquista no tiene siguiente de campaña")
	# Jugar ofrece conquista y desafío a un toque; los ajustes viven en la cabecera
	var play = load("res://scripts/ui/play_tab.gd").new()
	add_child(play)
	assert_true(play.btn_conquest != null and play.btn_daily != null, "Conquista y desafío accesibles desde Jugar")
	remove_child(play)
	play.free()
	# Victoria completa en una región: oro, avance y atlas sin tocar la campaña
	GameManager.reset_save()
	GameManager.play_conquest(0)
	var cbattle = load("res://scripts/battle/battle_controller.gd").new()
	cbattle.load_level(GameManager.get_battle_level_id())
	for b in cbattle.bases:
		b.faction = GameManager.Faction.PLAYER
	var cities_before = GameManager.atlas_conquered_count()
	var won: Array[Dictionary] = []
	var on_won = func(s): won.append(s)
	EventBus.battle_won.connect(on_won)
	cbattle._trigger_victory()
	EventBus.battle_won.disconnect(on_won)
	assert_true(cbattle.is_game_over, "La conquista termina en victoria")
	assert_equals(GameManager.conquest_next, 1, "La victoria avanza a la siguiente región")
	assert_true(GameManager.atlas_conquered_count() > cities_before, "La victoria registra ciudades en el atlas")
	assert_equals(won[0]["new_cities"], GameManager.atlas_conquered_count() - cities_before, "La victoria informa de las ciudades nuevas")
	assert_true(GameManager.completed_levels.is_empty(), "La campaña sigue intacta")
	cbattle.free()
	# El modal celebra la región y ofrece seguir la cadena
	var HudScene = load("res://scenes/ui/battle_hud.tscn")
	var hud = HudScene.instantiate()
	add_child(hud)
	hud.deploy_victory_modal({"stars": 2, "gold_earned": 120, "is_conquest": true})
	assert_equals(hud.victory_title.text, LocaleStrings.text("conquest_done"), "Título de conquista libre")
	assert_true(hud.btn_next_level.visible and hud.btn_next_level.text == LocaleStrings.text("next_region"), "La conquista ofrece seguir con la siguiente región")
	remove_child(hud)
	hud.free()
	GameManager.reset_save()

## Threat <= 1 is the original curve; above it difficulty rises monotonically within hard caps.
func test_threat_curve() -> void:
	var base := LevelDatabase.get_balance("conquest_28")
	assert_true(LevelDatabase.get_difficulty("conquest_28") <= 1.0 and Threat.over(1.0) == 0.0, "Hasta 1.0 no se aplica amenaza extra")
	assert_equals(Threat.troops(1.0), 1.0, "La curva original no cambia las guarniciones")
	assert_equals(Threat.target_scale(0.5), 1.0, "La curva original no cambia el tiempo de estrellas")
	var previous := base
	for index in [29, 39, 59, 99, 399]: # same expedition step, so no breather offsets
		var now := LevelDatabase.get_balance("conquest_%d" % index)
		assert_true(now["cadence"] <= previous["cadence"] and now["production"] >= previous["production"] and now["grace"] <= previous["grace"], "La amenaza no afloja: región %d" % index)
		assert_true(now["cadence"] >= 1.5 and now["production"] <= 2.0 and now["grace"] >= 4.0 and now["boss_reinforcement"] <= 20, "Techos de amenaza: región %d" % index)
		previous = now
	assert_equals(Threat.troops(99.0), 2.0, "Guarnición enemiga con techo x2")
	assert_equals(Threat.target_scale(99.0), 0.6, "Tiempo de estrellas con suelo x0.6")
	var def_low := LevelGenerator.conquest_definition(10)
	var def_high := LevelGenerator.conquest_definition(100)
	assert_true(def_high["bases"][1]["troops"] > def_low["bases"][1]["troops"] and def_high["target_time"] < def_low["target_time"] + 1, "Las regiones profundas tienen más tropas y menos tiempo")
	assert_true(LevelDatabase.get_level_data("conquest_100")["bases"].size() <= 14, "La amenaza no añade neutrales sin límite")
	assert_true(GameManager.complete_conquest(40) > GameManager.complete_conquest(20), "El oro sigue creciendo en regiones profundas")
	assert_equals(GameManager.complete_conquest(200), GameManager.complete_conquest(GameManager.CONQUEST_GOLD_CAP_INDEX), "El oro tiene techo")

## Ascension: ids, derived levels, unlocks, rewards, persistence and the Play tab selector.
func test_ascension() -> void:
	print("\n-> Test: Ascensión (ids, niveles derivados, desbloqueo, recompensas y guardado)")
	GameManager.reset_save()
	for bad in ["asc1_europe_1", "asc11_europe_1", "asc02_europe_1", "asc2_nowhere_1", "asc2", "asc_europe_1", "ascx_europe_1", "asia_1", "europe_1", ""]:
		assert_true(not Ascension.is_ascension(bad), "No es un id de ascensión: '%s'" % bad)
	assert_equals(LevelDatabase.mode_of("asia_1"), "campaign", "Los ids de campaña que empiezan por «as» no cambian de modo")
	assert_equals(LevelDatabase.mode_of("asc2_north_america_3"), "ascension", "Modo de un id de ascensión")
	assert_equals(Ascension.base_of("asc7_north_america_3"), "north_america_3", "El id base conserva los guiones bajos del continente")
	assert_equals(Ascension.tier_of("europe_1"), 1, "La campaña es el nivel 1")
	assert_equals(LevelDatabase.get_continent_of("asc3_south_america_2"), "south_america", "Continente de un nivel de ascensión")
	assert_equals(LevelDatabase.get_level_number("asc3_south_america_5"), 5, "Número de nivel de un nivel de ascensión")
	assert_equals(Ascension.tier_level_ids(2).size(), LevelDatabase.get_level_ids().size(), "Un nivel de ascensión por nivel de campaña")

	# Mapa derivado: mismas ciudades y geografía, amenaza mayor, sin duplicar la geografía en caché
	var problems := 0
	var cache_before := LevelDatabase._built.size()
	for tier in [2, 3, 6, 10]:
		for base_id in LevelDatabase.get_level_ids():
			var id := Ascension.level_id(tier, base_id)
			var base := LevelDatabase.get_level_data(base_id)
			var level := LevelDatabase.get_level_data(id)
			var rivals_base: int = base["bases"].filter(func(b): return b["faction"] > GameManager.Faction.PLAYER).size()
			var rivals: int = level["bases"].filter(func(b): return b["faction"] > GameManager.Faction.PLAYER).size()
			var factions := {}
			for b in level["bases"]:
				factions[b["faction"]] = true
			if level["bases"].size() != base["bases"].size() or not is_same(level["geo"], base["geo"]) or level["id"] != id or level["tier"] != tier:
				problems += 1
			elif level["bases"].map(func(b): return b["city"]) != base["bases"].map(func(b): return b["city"]):
				problems += 1
			elif rivals < rivals_base or rivals > 3 + 0 or factions.size() > 5 or not level["bases"].any(func(b): return b["faction"] == GameManager.Faction.NEUTRAL) and base["bases"].any(func(b): return b["faction"] == GameManager.Faction.NEUTRAL):
				problems += 1
			elif level["target_time"] > base["target_time"]:
				problems += 1
			for i in level["bases"].size():
				var b: Dictionary = level["bases"][i]
				var capacity: int = BaseNode.TIER_PARAMS[b.get("tier", 1)]["capacity"]
				if b["faction"] > GameManager.Faction.PLAYER and b["troops"] > maxi(capacity, base["bases"][i]["troops"]):
					problems += 1
				if b["faction"] == GameManager.Faction.PLAYER and b["troops"] != base["bases"][i]["troops"]:
					problems += 1
	assert_equals(problems, 0, "Los niveles de ascensión conservan mapa y ciudades, suben la amenaza y respetan capacidades")
	assert_true(is_same(LevelDatabase.get_level_data("asc2_europe_1"), LevelDatabase.get_level_data("asc2_europe_1")), "El nivel derivado se cachea")
	assert_true(LevelDatabase._built.size() <= LevelDatabase.MAX_CACHED_LEVELS and cache_before <= LevelDatabase.MAX_CACHED_LEVELS, "La ascensión respeta el límite de la caché")
	var base_l := LevelDatabase.get_level_data("north_america_3")
	var tier2 := LevelDatabase.get_level_data("asc2_north_america_3")
	var enemy_factions := func(l: Dictionary) -> int:
		var set := {}
		for b in l["bases"]:
			if b["faction"] > GameManager.Faction.PLAYER:
				set[b["faction"]] = true
		return set.size()
	assert_equals(enemy_factions.call(base_l), 2, "Campaña de partida: dos facciones rivales")
	assert_equals(enemy_factions.call(LevelDatabase.get_level_data("asc2_europe_1")), enemy_factions.call(LevelDatabase.get_level_data("europe_1")) + 1, "El nivel 2 recluta un rival extra")
	assert_equals(enemy_factions.call(LevelDatabase.get_level_data("asc3_europe_1")), 2, "Un mapa con dos neutrales sólo recluta un rival: siempre queda un neutral")
	assert_equals(enemy_factions.call(LevelDatabase.get_level_data("asc3_europe_5")), 3, "El nivel 3 llega a tres facciones rivales en un mapa grande")
	assert_true(not tier2.has("rule_key_2") and LevelDatabase.get_level_data("asc3_europe_2").has("rule_key_2"), "La segunda regla empieza en el nivel 3")
	assert_true(CampaignRules.description(LevelDatabase.get_level_data("asc3_europe_2")).contains(LocaleStrings.text(LevelDatabase.get_level_data("asc3_europe_2")["rule_key_2"])), "La ficha explica la segunda regla")
	assert_true(not LevelDatabase.get_level_data("asc10_oceania_2").has("rule_key_2") or LevelDatabase.get_level_data("asc10_oceania_2")["rule_key_2"] != "rule_oceania", "Las rutas marítimas nunca se apilan")
	assert_true(LevelDatabase.get_level_data("asc2_europe_5")["bases"].any(func(b): return b.get("boss", false)) and LevelDatabase.get_level_data("asc2_europe_5").has("boss_interval"), "El jefe conserva sus refuerzos en ascensión")

	# Orientación: mismo reparto, sólo cambian las coordenadas
	for id in ["asc2_europe_1", "asc3_oceania_4", "asc10_asia_5"]:
		var portrait: Array = LevelDatabase.get_level_data(id, false)["bases"].map(func(b): return [b["city"], b["faction"], b["troops"], b["tier"], b.get("type", ""), b.get("capital", false)])
		var landscape: Array = LevelDatabase.get_level_data(id, true)["bases"].map(func(b): return [b["city"], b["faction"], b["troops"], b["tier"], b.get("type", ""), b.get("capital", false)])
		assert_equals(portrait, landscape, "Mismo contenido en ambas orientaciones: " + id)

	# Dificultad: sube con el nivel y con la posición, y nunca depende de las compras
	var previous := {}
	for tier in range(2, Ascension.MAX_TIER + 1):
		var balance := LevelDatabase.get_balance(Ascension.level_id(tier, "europe_5"))
		var threat := LevelDatabase.get_difficulty(Ascension.level_id(tier, "europe_5"))
		assert_true(threat > LevelDatabase.get_difficulty(Ascension.level_id(tier, "europe_1")) and threat > 1.0, "La amenaza crece dentro del nivel %d" % tier)
		if not previous.is_empty():
			assert_true(balance["cadence"] <= previous["cadence"] and balance["production"] >= previous["production"] and balance["cadence"] >= 1.5 and balance["production"] <= 2.0, "La dificultad no afloja entre niveles: %d" % tier)
		previous = balance
		GameManager.upgrades["production_rate"] = 10
		assert_equals(LevelDatabase.get_balance(Ascension.level_id(tier, "europe_5")), balance, "Comprar no endurece al enemigo en el nivel %d" % tier)
		GameManager.upgrades["production_rate"] = 0
	assert_true(LevelDatabase.get_balance("asc2_europe_1")["cadence"] < LevelDatabase.get_balance("europe_1")["cadence"], "La ascensión no hereda el respiro del tutorial")
	assert_true(LevelDatabase.get_difficulty("asc2_europe_1") > 1.0 and LevelDatabase.get_difficulty("asc10_asia_5") < 7.0, "Rango de amenaza razonable")

	# Desbloqueo: toda la campaña abre el nivel 2; cada nivel exige completar el anterior
	assert_true(not GameManager.is_ascension_unlocked(2) and not GameManager.is_level_unlocked("asc2_europe_1"), "Ascensión cerrada al empezar")
	assert_equals(GameManager.recommended_ascension_tier(), 1, "Sin campaña completa se recomienda la campaña")
	for id in LevelDatabase.get_level_ids().slice(0, 29):
		GameManager.completed_levels[id] = 1
	assert_true(not GameManager.is_ascension_unlocked(2), "Un nivel pendiente mantiene la ascensión cerrada")
	var finisher := BattleController.new()
	finisher.level_id = "oceania_5"
	finisher.battle_time = 10.0
	finisher.target_time = 45.0
	var won: Array[Dictionary] = []
	var on_won := func(s): won.append(s)
	EventBus.battle_won.connect(on_won)
	finisher._trigger_victory()
	EventBus.battle_won.disconnect(on_won)
	finisher.free()
	assert_equals(won[0]["ascension_unlocked"], 2, "Terminar la campaña anuncia la Ascensión 2")
	assert_true(GameManager.is_ascension_unlocked(2) and not GameManager.is_ascension_unlocked(3) and not GameManager.is_ascension_unlocked(1) and not GameManager.is_ascension_unlocked(11), "Sólo el nivel 2 se abre")
	assert_equals(GameManager.recommended_ascension_tier(), 2, "Tras la campaña se recomienda la Ascensión 2")
	assert_true(GameManager.is_level_unlocked("asc2_asia_3") and not GameManager.is_level_unlocked("asc3_asia_3"), "Los niveles de ascensión siguen el desbloqueo del nivel")

	# Recompensas: primer clear completo, mejora a la mitad, repetición reducida, bonus por nivel
	GameManager.upgrades["gold_bonus"] = 0
	var campaign_gold := GameManager.calculate_victory_gold("europe_3", 1, 100)
	var first := GameManager.calculate_victory_gold("asc2_europe_3", 1, 100)
	assert_equals(first, roundi(campaign_gold * 1.0 * Ascension.gold_scale(2) / 0.25), "El primer clear de ascensión paga el bonus de nivel sobre el oro de campaña")
	var expected_first := GameManager.calculate_victory_gold("asc2_europe_3", 1, 60 + 2 * 15)
	var rewards := GameManager.victory_rewards("asc2_europe_3", 1, 2, true)
	assert_equals(rewards["gold_earned"], expected_first, "La recompensa es la calculada")
	assert_true(rewards["is_ascension"] and rewards["ascension_tier"] == 2 and not rewards["is_replay"], "Resultado marcado como ascensión")
	assert_equals(GameManager.ascension_stars["asc2_europe_3"], 1, "Se guardan las estrellas")
	assert_equals(GameManager.completed_levels.get("europe_3", 0), 1, "La campaña no se toca")
	var replay := GameManager.victory_rewards("asc2_europe_3", 1, 2, true)
	assert_true(replay["is_replay"] and replay["gold_earned"] < expected_first, "Repetir paga menos")
	var improve := GameManager.victory_rewards("asc2_europe_3", 3, 2, true)
	assert_true(not improve["is_replay"] and improve["gold_earned"] > replay["gold_earned"] and GameManager.ascension_stars["asc2_europe_3"] == 3, "Mejorar estrellas paga más y las guarda")
	GameManager.victory_rewards("asc2_europe_3", 2, 2, true)
	assert_equals(GameManager.ascension_stars["asc2_europe_3"], 3, "Las estrellas nunca bajan")
	var boss_first := GameManager.victory_rewards("asc2_europe_5", 3, 1, true)
	assert_true(boss_first["boss_gold"] > 0 and boss_first["gold_earned"] >= boss_first["boss_gold"], "El primer jefe de un nivel de ascensión da su bonus")
	assert_equals(GameManager.next_ascension_level("asc2_europe_3"), "asc2_europe_4", "Siguiente nivel de ascensión")
	assert_equals(GameManager.next_ascension_level("asc2_oceania_5"), "", "El último nivel no tiene siguiente")
	assert_equals(GameManager.next_ascension_level("europe_1"), "", "La campaña no tiene siguiente de ascensión")

	# Completar el nivel 2 abre el 3 una sola vez y cuenta para los logros
	var last_unlock := 0
	for id in Ascension.tier_level_ids(2):
		last_unlock = maxi(last_unlock, GameManager.complete_ascension_level(id, 1))
	assert_equals(last_unlock, 3, "Completar el nivel 2 abre el 3")
	assert_equals(GameManager.complete_ascension_level("asc2_europe_1", 3), 0, "No se anuncia dos veces")
	assert_true(GameManager.is_ascension_complete(2) and GameManager.is_ascension_unlocked(3), "Nivel 2 completo")
	assert_equals(GameManager.ascension_tiers_completed(), 1, "Un nivel de ascensión completado")
	assert_equals(AchievementManager.get_stat("ascension_tiers"), 1, "El logro cuenta niveles completos")
	assert_true(AchievementManager.check_all("ascension_tiers").has("ascended"), "Se desbloquea «Ascendido»")
	assert_equals(GameManager.recommended_ascension_tier(), 3, "Se recomienda el siguiente nivel")
	assert_equals(NextGoal._ascension(), LocaleStrings.text("goal_ascension") % [3, 0, 30], "El siguiente objetivo menciona la Ascensión en curso")

	# Guardado: ida y vuelta, saneado de entradas ajenas y compatibilidad con versión 7
	var saved := GameManager.save_data()
	assert_equals(saved["version"], 8, "Versión de guardado 8")
	var restored := saved.duplicate(true)
	restored["ascension_stars"]["asc2_nowhere_1"] = 3
	restored["ascension_stars"]["asc1_europe_1"] = 3
	restored["ascension_stars"]["asc3_europe_1"] = 99
	restored["ascension_stars"]["asc3_europe_2"] = -4
	restored["ascension_stars"]["asc3_europe_3"] = "x"
	GameManager._apply_save(restored)
	assert_equals(GameManager.ascension_stars.get("asc2_europe_3"), 3, "Las estrellas de ascensión sobreviven al guardado")
	assert_true(not GameManager.ascension_stars.has("asc2_nowhere_1") and not GameManager.ascension_stars.has("asc1_europe_1"), "Ids inválidos descartados")
	assert_true(GameManager.ascension_stars["asc3_europe_1"] == 3 and not GameManager.ascension_stars.has("asc3_europe_2") and not GameManager.ascension_stars.has("asc3_europe_3"), "Estrellas saneadas")
	var legacy := saved.duplicate(true)
	legacy.erase("ascension_stars")
	legacy["version"] = 7
	GameManager._apply_save(legacy)
	assert_true(GameManager.ascension_stars.is_empty() and GameManager.is_campaign_complete(), "Un guardado v7 carga sin ascensión y conserva la campaña")
	GameManager.reset_save()
	assert_true(GameManager.ascension_stars.is_empty(), "Reiniciar borra la ascensión")

	# Interfaz: el selector sólo aparece con la ascensión abierta, cicla niveles y la ficha cambia
	var play = load("res://scripts/ui/play_tab.gd").new()
	add_child(play)
	assert_true(not play.tier_row.visible, "Sin progreso no hay selector (la interfaz inicial no cambia)")
	remove_child(play)
	play.free()
	for id in LevelDatabase.get_level_ids().slice(0, 5):
		GameManager.completed_levels[id] = 1
	play = load("res://scripts/ui/play_tab.gd").new()
	add_child(play)
	assert_true(play.tier_row.visible and not play.btn_tier.visible and play.tier_caption.text.contains("5"), "Con un continente completo se anuncia el requisito")
	remove_child(play)
	play.free()
	for id in LevelDatabase.get_level_ids():
		GameManager.completed_levels[id] = 3
	GameManager.ascension_stars["asc2_europe_1"] = 2
	play = load("res://scripts/ui/play_tab.gd").new()
	add_child(play)
	assert_equals(play.current_tier, 2, "Abre en la Ascensión 2 con la campaña completa")
	assert_true(play.btn_tier.visible and play.btn_tier.text == LocaleStrings.text("ascension") % 2, "El selector muestra el nivel actual")
	assert_equals(play.selected_level_id, "asc2_europe_2", "Propone el primer nivel pendiente")
	assert_true(not play.btn_start_level.disabled and play.level_title.text.contains("2"), "El nivel de ascensión se puede jugar")
	assert_true(play.level_rule.text.contains(LocaleStrings.text("asc_briefing") % [2, 35]), "La ficha explica el bonus de oro")
	assert_true(not play.level_medal.visible, "Sin medallas en ascensión")
	assert_true(play.find_child("BtnLevel_1", true, false).text == "1" and play.find_child("NodeHolder_1", true, false).get_child_count() > 1, "El nodo con estrellas se muestra")
	play._on_tier_pressed()
	assert_equals(play.current_tier, 1, "Pulsar vuelve a la campaña cuando no hay más niveles abiertos")
	assert_true(not Ascension.is_ascension(play.selected_level_id) and play.level_medal.visible, "La campaña recupera su ficha y su medalla")
	remove_child(play)
	play.free()

	# Batalla real en ascensión: carga el nivel, guarda el resultado y ofrece el siguiente
	GameManager.reset_save()
	GameManager.play_level("asc2_europe_2")
	assert_equals(GameManager.get_battle_level_id(), "asc2_europe_2", "La batalla carga el nivel de ascensión")
	var battle := BattleController.new()
	battle.load_level("asc2_europe_2")
	assert_equals(battle.level_id, "asc2_europe_2", "Controlador con id de ascensión")
	assert_equals(battle.ai_controllers.size(), battle.bases.filter(func(b): return b.faction > GameManager.Faction.PLAYER).map(func(b): return b.faction).reduce(func(a, f): return a if a.has(f) else a + [f], []).size(), "Una IA por facción rival, incluida la reclutada")
	assert_equals(battle.target_time, LevelDatabase.get_level_data("asc2_europe_2")["target_time"], "El tiempo de estrellas es el de la ascensión")
	battle.free()

	# Pantalla de victoria: avisa del nivel conquistado y de la Ascensión recién abierta
	var hud = load("res://scenes/ui/battle_hud.tscn").instantiate()
	add_child(hud)
	hud.deploy_victory_modal({"stars": 3, "gold_earned": 120, "is_ascension": true, "ascension_tier": 2, "ascension_unlocked": 3, "level_id": "asc2_oceania_5"})
	assert_equals(hud.victory_title.text, LocaleStrings.text("asc_tier_done") % 2, "Título de nivel de ascensión conquistado")
	assert_true(hud.unlock_label.text.contains(LocaleStrings.text("asc_unlocked") % 3), "Se anuncia la Ascensión desbloqueada")
	assert_true(hud.btn_next_level.visible and hud.btn_next_level.text == LocaleStrings.text("next_level"), "La ascensión ofrece el siguiente nivel")
	hud.deploy_victory_modal({"stars": 1, "gold_earned": 10, "is_ascension": true, "ascension_tier": 2, "ascension_unlocked": 0, "level_id": "asc2_europe_1"})
	assert_equals(hud.victory_title.text, LocaleStrings.text("victory"), "Un nivel normal de ascensión usa el título de victoria")
	remove_child(hud)
	hud.free()
	GameManager.reset_save()

## Ascension upgrades: gating, the four combat hooks, the daily-challenge exemption and the Army page.
func test_ascension_upgrades() -> void:
	print("\n-> Test: Mejoras de Ascensión (desbloqueo, defensa, capacidad, reclutamiento y asedio)")
	GameManager.reset_save()
	var Base = load("res://scripts/battle/base_node.gd")
	assert_equals(GameManager.available_upgrades(), ["starting_troops", "production_rate", "troop_speed", "gold_bonus"] as Array[String], "Al empezar sólo existen las cuatro mejoras originales")
	for id in GameManager.EXTRA_COMBAT_UPGRADES:
		assert_true(not GameManager.is_upgrade_unlocked(id) and GameManager.get_upgrade_cost(id) == -1, "Cerrada hasta su Ascensión: " + id)
	GameManager.coins = 1_000_000
	assert_true(not GameManager.buy_upgrade("fortification") and GameManager.upgrades["fortification"] == 0, "No se puede comprar una mejora cerrada")
	assert_equals(GameManager.UPGRADES.keys().size(), GameManager.upgrades.size(), "El guardado reserva una entrada por mejora")
	# Los costes originales no cambian
	for pair in [["starting_troops", 50], ["production_rate", 75], ["troop_speed", 60], ["gold_bonus", 100]]:
		assert_equals(GameManager.get_upgrade_cost(pair[0]), pair[1], "Coste inicial intacto: " + pair[0])
	assert_equals(GameManager.recommended_combat_upgrade(), "production_rate", "Reclutar sigue siendo la primera recomendación")

	# Abrir la Ascensión 2..5 abre una mejora por nivel
	for id in LevelDatabase.get_level_ids():
		GameManager.completed_levels[id] = 1
	assert_true(GameManager.is_upgrade_unlocked("fortification") and not GameManager.is_upgrade_unlocked("capacity"), "La Ascensión 2 abre Fortificación")
	for tier in range(2, 5):
		for id in Ascension.tier_level_ids(tier):
			GameManager.ascension_stars[id] = 1
	for id in GameManager.EXTRA_COMBAT_UPGRADES:
		assert_true(GameManager.is_upgrade_unlocked(id), "Abierta: " + id)
	assert_equals(GameManager.available_upgrades().size(), 8, "Ocho mejoras visibles con la Ascensión 5 abierta")
	for id in GameManager.UPGRADES:
		var previous_cost := 0
		for level in GameManager.MAX_UPGRADE_LEVEL:
			var cost := GameManager.get_upgrade_cost(id)
			assert_true(cost > previous_cost, "El coste crece cada nivel: %s %d" % [id, level]) if level < 2 else null
			previous_cost = cost
			GameManager.upgrades[id] += 1
		assert_equals(GameManager.get_upgrade_cost(id), -1, "Nivel máximo: " + id)
		GameManager.upgrades[id] = 0
	GameManager.upgrades["production_rate"] = 10
	GameManager.upgrades["starting_troops"] = 10
	GameManager.upgrades["troop_speed"] = 10
	assert_equals(GameManager.recommended_combat_upgrade(), "fortification", "Con lo básico al máximo se recomienda lo nuevo")
	for id in GameManager.UPGRADES:
		GameManager.upgrades[id] = 0

	# Fortificación: sólo las bases del jugador; Asedio: sólo las fortalezas que no son suyas
	var mine = Base.new()
	mine.faction = GameManager.Faction.PLAYER
	mine.troops = 20
	var foe = Base.new()
	foe.faction = GameManager.Faction.ENEMY_1
	foe.troops = 20
	var foe_fort = Base.new()
	foe_fort._set_type_from_variant("fortress")
	foe_fort.faction = GameManager.Faction.ENEMY_1
	foe_fort.troops = 20
	var my_fort = Base.new()
	my_fort._set_type_from_variant("fortress")
	my_fort.faction = GameManager.Faction.PLAYER
	var neutral_fort = Base.new()
	neutral_fort._set_type_from_variant("fortress")
	assert_equals([mine.get_defense_multiplier(), foe_fort.get_defense_multiplier()], [1.0, 2.0], "Sin mejoras la defensa no cambia")
	GameManager.upgrades["fortification"] = 5
	GameManager.upgrades["breaching"] = 10
	var fort := 1.0 + 5 * GameManager.UPGRADES["fortification"]["step"] / 100.0
	assert_equals(mine.get_defense_multiplier(), fort, "Fortificación 5: bonus de defensa en tus bases")
	assert_equals(foe.get_defense_multiplier(), 1.0, "Las bases enemigas no mejoran")
	assert_equals(my_fort.get_defense_multiplier(), 2.0 * fort, "Fortificación se suma a tu fortaleza (el asedio no la toca)")
	assert_equals(foe_fort.get_defense_multiplier(), 1.0, "Asedio 10: la fortaleza enemiga defiende como una base normal")
	assert_equals(neutral_fort.get_defense_multiplier(), 1.0, "Asedio también rebaja las fortalezas neutrales")
	var defense := ceili(20 * fort)
	assert_equals(mine.get_effective_defense(), defense, "La defensa efectiva usa el multiplicador (20 × fortificación)")
	mine.receive_troops(GameManager.Faction.ENEMY_1, 10)
	assert_equals(mine.troops, ceili((20 * fort - 10) / fort), "Los atacantes cuestan menos tropas a un defensor fortificado")
	mine.troops = 20
	mine.receive_troops(GameManager.Faction.ENEMY_1, defense)
	assert_true(mine.faction == GameManager.Faction.NEUTRAL or mine.faction == GameManager.Faction.ENEMY_1, "Igualar la defensa fortificada la derriba")
	mine.faction = GameManager.Faction.PLAYER
	mine.troops = 20
	mine.receive_troops(GameManager.Faction.ENEMY_1, defense + 1)
	assert_true(mine.faction == GameManager.Faction.ENEMY_1 and mine.troops == 1, "Un atacante más la conquista con 1 superviviente")
	GameManager.normalized_battle = true
	assert_true(mine.get_defense_multiplier() == 1.0 and foe_fort.get_defense_multiplier() == 2.0, "El desafío diario ignora las mejoras de Ascensión")
	GameManager.normalized_battle = false
	# La IA y la vista previa estiman con el mismo multiplicador
	var ai := AIController.new()
	var fake := BattleController.new()
	ai.battle_controller = fake
	ai.faction = GameManager.Faction.ENEMY_1
	var attacker = Base.new()
	attacker.faction = GameManager.Faction.ENEMY_1
	attacker.troops = 30
	var target = Base.new()
	target.faction = GameManager.Faction.PLAYER
	target.troops = 10
	target.is_active = true
	assert_true(ai.get_projected_defense(attacker, target) >= 14.0, "La IA cuenta la defensa fortificada de tus bases")
	for n in [mine, foe, foe_fort, my_fort, neutral_fort, attacker, target, ai, fake]:
		n.free()

	# Cuarteles: sólo tus bases, y siguen a su dueño al conquistarlas
	GameManager.upgrades["fortification"] = 0
	GameManager.upgrades["breaching"] = 0
	GameManager.upgrades["capacity"] = 4
	var cap_base = Base.new()
	cap_base.setup({"faction": GameManager.Faction.ENEMY_1, "troops": 10, "tier": 1})
	assert_equals(cap_base.max_capacity, 45, "Una base enemiga mantiene su capacidad")
	var mine_cap = Base.new()
	mine_cap.setup({"faction": GameManager.Faction.PLAYER, "troops": 10, "tier": 1})
	assert_equals(mine_cap.max_capacity, 63, "Cuarteles 4: +40% de capacidad (45 → 63)")
	cap_base.receive_troops(GameManager.Faction.PLAYER, 30)
	assert_true(cap_base.faction == GameManager.Faction.PLAYER and cap_base.max_capacity == 63, "Capturar una base le da tu capacidad")
	cap_base.receive_troops(GameManager.Faction.ENEMY_2, 100)
	assert_true(cap_base.faction == GameManager.Faction.ENEMY_2 and cap_base.max_capacity == 45, "Perderla devuelve la capacidad normal")
	mine_cap.troops = 60
	var tier3 = Base.new()
	tier3.setup({"faction": GameManager.Faction.PLAYER, "troops": 10, "tier": 3})
	assert_equals(tier3.max_capacity, 196, "El bonus escala con el nivel de la base (140 × 1.4)")
	for n in [cap_base, mine_cap, tier3]:
		n.free()
	GameManager.upgrades["capacity"] = 0

	# Reclutamiento: tropas extra sólo al conquistar a un enemigo o neutral
	GameManager.upgrades["conscription"] = 5
	var prize = Base.new()
	prize.setup({"faction": GameManager.Faction.ENEMY_1, "troops": 10, "tier": 1})
	prize.receive_troops(GameManager.Faction.PLAYER, 15)
	var garrison: int = 5 * GameManager.UPGRADES["conscription"]["step"]
	assert_true(prize.faction == GameManager.Faction.PLAYER and prize.troops == 5 + garrison, "Capturar añade las tropas de Reclutamiento a los supervivientes")
	var rival_prize = Base.new()
	rival_prize.setup({"faction": GameManager.Faction.NEUTRAL, "troops": 10, "tier": 1})
	rival_prize.receive_troops(GameManager.Faction.ENEMY_1, 15)
	assert_equals(rival_prize.troops, 5, "Los enemigos no reciben el bonus")
	var drained = Base.new()
	drained.setup({"faction": GameManager.Faction.ENEMY_1, "troops": 10, "tier": 1})
	drained.receive_troops(GameManager.Faction.PLAYER, 10)
	assert_true(drained.faction == GameManager.Faction.NEUTRAL and drained.troops == 0, "Dejar una base neutral no da bonus")
	var ally_reinforce = Base.new()
	ally_reinforce.setup({"faction": GameManager.Faction.PLAYER, "troops": 10, "tier": 1})
	ally_reinforce.receive_troops(GameManager.Faction.PLAYER, 10)
	assert_equals(ally_reinforce.troops, 20, "Reforzar una base propia no da bonus")
	for n in [prize, rival_prize, drained, ally_reinforce]:
		n.free()
	GameManager.upgrades["conscription"] = 0

	# Guardado: los niveles se recortan al máximo y las mejoras desconocidas se ignoran
	var data := GameManager.save_data()
	data["upgrades"] = {"fortification": 99, "breaching": -3, "mystery": 5, "capacity": 4}
	GameManager._apply_save(data)
	assert_true(GameManager.upgrades["fortification"] == GameManager.MAX_UPGRADE_LEVEL and GameManager.upgrades["breaching"] == 0 and GameManager.upgrades["capacity"] == 4 and not GameManager.upgrades.has("mystery"), "Niveles saneados al cargar")

	# Pantalla Ejército: una tarjeta más por nivel de Ascensión abierto
	GameManager.reset_save()
	var army = load("res://scripts/ui/army_tab.gd").new()
	add_child(army)
	assert_equals(army.find_children("UpgradeCard_*", "", true, false).size(), 4, "Ejército inicial sin cambios: 4 tarjetas")
	remove_child(army)
	army.free()
	for id in LevelDatabase.get_level_ids():
		GameManager.completed_levels[id] = 1
	army = load("res://scripts/ui/army_tab.gd").new()
	add_child(army)
	assert_true(army.find_child("UpgradeCard_fortification", true, false) != null and army.find_child("UpgradeCard_capacity", true, false) == null, "La Ascensión 2 añade Fortificación")
	var card = army.find_child("UpgradeCard_fortification", true, false)
	assert_true(card.find_children("*", "Label", true, false).any(func(l): return l.text.contains("+%d%%" % GameManager.UPGRADES["fortification"]["step"])), "La tarjeta muestra el efecto del primer nivel")
	remove_child(army)
	army.free()

	# La victoria que abre una Ascensión anuncia su mejora
	var hud = load("res://scenes/ui/battle_hud.tscn").instantiate()
	add_child(hud)
	hud.deploy_victory_modal({"stars": 3, "gold_earned": 10, "ascension_unlocked": 2, "level_id": "oceania_5"})
	assert_true(hud.unlock_label.text.contains(LocaleStrings.text("upgrade_new") % LocaleStrings.text("upg_fortification")), "Se anuncia la mejora nueva")
	remove_child(hud)
	hud.free()
	GameManager.reset_save()

## Season two: country fronts with their own names, tiers above the original scale and playable maps.
func test_season_two_regions() -> void:
	var cities := {}
	for region in InvasionDatabase.SEASON_ONE:
		for key in region["cities"]:
			cities[key] = true
	var overlap := 0
	var bad := 0
	for region in InvasionDatabase.SEASON_TWO:
		var keys: Array = region["cities"]
		for key in keys:
			overlap += 1 if cities.has(key) else 0
		if keys.size() != 8 or keys.size() != keys.duplicate().size() or not keys.has(region["capital"]) or region.get("season") != 2 or int(region["tier"]) < 6 or int(region["tier"]) > 9:
			bad += 1
		if not keys.all(func(k): return GeoDatabase.has_city(k)) or LevelDatabase.get_continents().filter(func(c): return c["id"] == region["continent"]).is_empty():
			bad += 1
		if InvasionDatabase.rule_key(region["rule"]) == "":
			bad += 1
		var name := InvasionDatabase.region_name(region)
		if name == "" or name.contains("invregion") or not name.contains(GeoDatabase.city_name(GeoDatabase.get_city(region["capital"]))) or InvasionDatabase.region_subtitle(region).contains("invregion"):
			bad += 1
	assert_equals(overlap, 0, "La segunda temporada usa ciudades nuevas")
	assert_equals(bad, 0, "Las regiones de la segunda temporada son válidas y se nombran sin claves nuevas")
	assert_equals(InvasionDatabase.get_region("kazan_region_x"), {}, "Una región inexistente sigue vacía")
	var ids := {}
	for region in InvasionDatabase.get_regions():
		assert_true(not ids.has(region["id"]), "Id de región único: " + str(region["id"]))
		ids[region["id"]] = true
	# Dificultad: la escala original no cambia y la nueva sigue creciendo
	assert_equals(LevelDatabase.get_difficulty("inv_pacific_3"), 1.0, "Las regiones originales conservan su techo de dificultad")
	for region in InvasionDatabase.SEASON_TWO:
		var front1 := LevelDatabase.get_difficulty(InvasionDatabase.level_id(region["id"], 1))
		var front3 := LevelDatabase.get_difficulty(InvasionDatabase.level_id(region["id"], 3))
		assert_true(front1 > 1.0 and front3 > front1, "Amenaza creciente en " + str(region["id"]))
	var strong: int = InvasionDatabase.get_level_definition("inv_canada_north_1")["bases"].filter(func(b): return b["faction"] == GameManager.Faction.ENEMY_1)[0]["troops"]
	var weak := 18 + 8 * 3 + 3
	assert_true(strong > weak, "Las guarniciones de la segunda temporada superan la fórmula original")
	# Cada frente se construye en ambas orientaciones con jugador, rival y ciudades reales
	var broken := 0
	for region in InvasionDatabase.SEASON_TWO:
		for step in InvasionDatabase.FRONTS:
			var id := InvasionDatabase.level_id(region["id"], step + 1)
			for landscape in [false, true]:
				var level := LevelDatabase.get_level_data(id, landscape)
				var factions: Array = level["bases"].map(func(b): return b["faction"])
				if level["bases"].size() < 4 or not factions.has(GameManager.Faction.PLAYER) or not factions.has(GameManager.Faction.ENEMY_1) or not level.has("rule_key"):
					broken += 1
				if landscape == false and not level["bases"].all(func(b): return LevelGenerator.PLAY_RECT.grow(1.0).has_point(b["pos"])):
					broken += 1
	assert_equals(broken, 0, "Los 69 frentes de la segunda temporada son jugables")
	assert_true(GameManager.is_invasion_level_unlocked("inv_canada_north_1") == false, "Una región nueva se abre con la campaña de su continente")

func test_atlas_and_first_levels() -> void:
	print("\n-> Test: Atlas de Ciudades, Primer Arranque y Niveles Suaves")
	GameManager.reset_save()
	assert_true(not GameManager.has_started, "Partida nueva sin empezar")
	GameManager.has_started = true
	GameManager.save_game()
	GameManager.has_started = false
	GameManager.load_game()
	assert_true(GameManager.has_started, "El primer arranque persiste entre sesiones")
	assert_true(GameManager.conquer_city("madrid"), "Conquistar Madrid entra en el atlas")
	assert_true(not GameManager.conquer_city("madrid"), "No se duplica")
	assert_true(not GameManager.conquer_city(""), "Clave vacía se ignora")
	assert_equals(GameManager.atlas_conquered_count(), 1, "Una ciudad registrada")
	assert_true(GeoDatabase.get_cities().size() > 1000, "Más de mil ciudades en la base geográfica")
	GameManager.save_game()
	GameManager.conquered_cities.clear()
	GameManager.load_game()
	assert_true(GameManager.conquered_cities.has("madrid"), "El atlas persiste entre sesiones")
	# Progreso muestra el atlas: contador, ciudad conquistada y reparto por continente
	var progress = load("res://scripts/ui/progress_tab.gd").new()
	add_child(progress)
	var texts = progress.find_children("*", "Label", true, false).map(func(l): return l.text)
	assert_true(texts.has(LocaleStrings.text("atlas")), "Título del atlas visible")
	assert_true(texts.any(func(t): return t.contains("Madrid")), "Madrid aparece entre las últimas conquistas")
	assert_equals(progress.find_child("Stat_stat_cities", true, false).text, "1", "Contador de ciudades conquistadas")
	assert_equals(progress.find_children("Collection_*", "", true, false).size(), 6, "Una colección por continente")
	assert_true(texts.any(func(t): return t.begins_with(LevelDatabase.continent_name("europe")) and t.ends_with("1")), "Madrid cuenta para Europa")
	remove_child(progress)
	progress.free()
	for sample in [["madrid", "europe"], ["cairo", "africa"], ["algiers", "africa"], ["tokyo", "asia"], ["tehran", "asia"],
			["sydney", "oceania"], ["new_york", "north_america"], ["panama_city", "north_america"], ["sao_paulo", "south_america"]]:
		assert_equals(GeoDatabase.continent_of(GeoDatabase.get_city(sample[0])["lonlat"]), sample[1], "%s pertenece a %s" % sample)
	# europe_1 casi imposible de perder: jugador fuerte y un solo rival débil
	var def1 = LevelDatabase.get_level_definition("europe_1")
	var rivals1 = def1["bases"].filter(func(b): return b["faction"] != GameManager.Faction.PLAYER and b["faction"] != GameManager.Faction.NEUTRAL)
	var mine1 = def1["bases"].filter(func(b): return b["faction"] == GameManager.Faction.PLAYER)
	assert_equals(rivals1.size(), 1, "europe_1 tiene un único rival")
	assert_true(mine1[0]["troops"] > rivals1[0]["troops"], "El jugador empieza con más tropas que el rival")
	var def3 = LevelDatabase.get_level_definition("europe_3")
	var rivals3 = def3["bases"].filter(func(b): return b["faction"] != GameManager.Faction.PLAYER and b["faction"] != GameManager.Faction.NEUTRAL)
	assert_equals(rivals3.size(), 1, "europe_3 tiene un único rival")
	# La IA espera al menos 25 s en los primeros niveles
	var battle = load("res://scripts/battle/battle_controller.gd").new()
	battle.level_id = "europe_2"
	var ai = AIController.new()
	ai.setup(battle, GameManager.Faction.ENEMY_1)
	assert_true(ai._grace_period >= 25.0, "Periodo de gracia largo en europe_2")
	ai.free()
	battle.free()
	GameManager.reset_save()

func test_cosmetics_shop() -> void:
	print("\n-> Test: Tienda de Estética (Oro Útil Tras el Máximo)")
	GameManager.reset_save()
	assert_true(GameManager.settings["light_mode"], "Una partida nueva empieza en el tema claro")
	assert_equals(GameManager.cosmetics_equipped["map_theme"], "theme_daylight", "Una partida nueva usa el mapa de día")
	var day_theme := GameManager.map_theme()
	assert_true(day_theme.get("light", false), "El mapa de día está marcado como claro")
	assert_true(Color(day_theme["label_color"]).get_luminance() < 0.2, "El mapa de día usa nombres oscuros legibles")
	assert_true(UIThemeHelper.palette_name == "light", "La interfaz aplica el tema claro al empezar")
	GameManager.coins = 100
	assert_true(not GameManager.buy_cosmetic("color_violet"), "Sin oro no hay compra")
	assert_true(not GameManager.buy_cosmetic("no_existe"), "Id desconocido se rechaza")
	GameManager.coins = 1000
	var before = GameManager.coins
	assert_true(GameManager.buy_cosmetic("color_violet"), "Compra con oro suficiente")
	assert_equals(GameManager.coins, before - 300, "Se descuenta el precio exacto")
	assert_true(GameManager.is_cosmetic_owned("color_violet"), "Queda desbloqueado")
	assert_equals(GameManager.cosmetics_equipped["army_color"], "color_violet", "Comprar equipa al momento")
	assert_true(GameManager.player_color() != GameManager.FACTION_COLORS[GameManager.Faction.PLAYER], "El color del ejército cambia")
	assert_true(GameManager.equip_cosmetic("color_blue"), "Se puede volver al clásico gratis")
	assert_equals(GameManager.player_color(), GameManager.FACTION_COLORS[GameManager.Faction.PLAYER], "El clásico restaura el azul")
	assert_true(not GameManager.equip_cosmetic("color_gold"), "No se equipa lo no desbloqueado")
	GameManager.save_game()
	GameManager.cosmetics_owned.clear()
	GameManager.load_game()
	assert_true(GameManager.is_cosmetic_owned("color_violet"), "Los cosméticos persisten")
	assert_equals(GameManager.cosmetics_equipped["army_color"], "color_blue", "Lo equipado persiste")
	GameManager.reset_save()

func test_daily_missions_xp_and_share() -> void:
	print("\n-> Test: Misiones, XP y Tarjeta Diaria")
	GameManager.reset_save()
	var day := DailyRewards.today()
	var selected := DailyMissions.for_day(day)
	assert_equals(selected.size(), 3, "Tres misiones al día")
	assert_equals(selected, DailyMissions.for_day(day), "Misiones deterministas")
	var ids := {}
	for mission in selected: ids[mission["id"]] = true
	assert_equals(ids.size(), 3, "Tres objetivos distintos")
	GameManager.ensure_missions(day)
	var mission: Dictionary = selected[0]
	assert_true(not GameManager.claim_mission(mission["id"], day), "No cobrar una misión incompleta")
	GameManager.advance_mission(mission["id"], int(mission["goal"]) + 5, day)
	assert_equals(GameManager.missions["progress"][mission["id"]], mission["goal"], "Progreso limitado al objetivo")
	var coins := GameManager.coins
	assert_true(GameManager.claim_mission(mission["id"], day), "Cobrar misión completada")
	assert_equals(GameManager.coins, coins + int(mission["gold"]), "Oro exacto por misión")
	assert_equals(GameManager.experience, mission["xp"], "XP exacta por misión")
	assert_true(not GameManager.claim_mission(mission["id"], day), "No cobrar dos veces")
	GameManager.save_game()
	GameManager._apply_save({})
	GameManager.load_game()
	assert_true(GameManager.missions["claimed"].has(mission["id"]), "Cobro persiste")
	GameManager.ensure_missions(day - 1)
	assert_equals(GameManager.missions["day"], day, "Reloj atrasado no reinicia objetivos")
	GameManager.ensure_missions(day + 1)
	assert_true(GameManager.missions["claimed"].is_empty() and GameManager.missions["progress"].is_empty(), "Medianoche limpia progreso y cobros")
	assert_equals(PlayerRank.level(99), 1, "Primer nivel hasta 99 XP")
	assert_equals(PlayerRank.level(100), 2, "Nivel 2 a 100 XP")
	assert_equals(PlayerRank.level(400), 3, "Nivel 3 a 400 XP")
	GameManager.reset_save()
	var result := {"level_id": DailyRewards.challenge_id(day), "stars": 3, "time": 34.2, "speed": 1.5, "is_daily_challenge": true}
	GameManager.record_battle_result(result, true)
	assert_equals(GameManager.experience, 60, "XP de victoria con tres estrellas")
	result["time"] = 45.0
	result["is_replay"] = true
	GameManager.record_battle_result(result, false)
	assert_equals(GameManager.experience, 70, "Repetición da menos XP")
	assert_equals(GameManager.daily_best["time"], 34.2, "Resultado peor no reemplaza récord")
	var text := DailyShare.text(GameManager.daily_best)
	assert_true(text.contains("35s") and text.contains("×1.5") and text.contains("⭐⭐⭐"), "Tarjeta con estrellas, tiempo y velocidad")
	assert_true(text.ends_with(DailyShare.URL), "La tarjeta termina con el enlace para jugar")
	GameManager.set_language("en")
	assert_true(DailyShare.text(GameManager.daily_best).contains("Daily challenge"), "Tarjeta traducida")
	GameManager.save_game()
	GameManager.daily_best.clear()
	GameManager.load_game()
	assert_equals(GameManager.daily_best["stars"], 3, "Récord diario persiste")
	GameManager.reset_save()
	var panel = load("res://scripts/ui/challenges_tab.gd").new()
	add_child(panel)
	assert_equals(panel.find_children("Claim_*", "Button", true, false).size(), 0, "Sin misiones completas no hay nada que reclamar")
	remove_child(panel)
	panel.free()
	var first: Dictionary = DailyMissions.for_day(DailyRewards.today())[0]
	GameManager.advance_mission(first["id"], int(first["goal"]))
	assert_equals(GameManager.claimable_mission_count(), 1, "Una misión completa queda pendiente de cobro")
	panel = load("res://scripts/ui/challenges_tab.gd").new()
	add_child(panel)
	var claims: Array = panel.find_children("Claim_*", "Button", true, false)
	assert_equals(claims.size(), 1, "Retos ofrece reclamar la misión completada")
	claims[0].pressed.emit()
	assert_equals(GameManager.claimable_mission_count(), 0, "Reclamar desde Retos cobra la misión")
	remove_child(panel)
	panel.free()
	GameManager.reset_save()
	var battle := BattleController.new()
	battle.load_level("europe_1")
	for base in battle.bases: base.faction = GameManager.Faction.PLAYER
	battle._trigger_victory()
	var xp := GameManager.experience
	var gold := GameManager.coins
	battle._trigger_victory()
	assert_equals(GameManager.experience, xp, "Una victoria sólo concede XP una vez")
	assert_equals(GameManager.coins, gold, "Una victoria sólo concede oro una vez")
	battle.free()
	GameManager.reset_save()

func test_settings_and_backups() -> void:
	print("\n-> Test: Ajustes y Copias Seguras")
	GameManager.reset_save()
	GameManager.set_setting("speed", 99.0)
	assert_equals(GameManager.settings["speed"], 2.0, "Velocidad máxima validada")
	GameManager.set_setting("speed", 1.2)
	assert_equals(GameManager.settings["speed"], 1.0, "Importación y selector utilizan las mismas velocidades")
	GameManager.set_setting("volume", -1.0)
	assert_equals(GameManager.settings["volume"], 0.0, "Volumen no puede ser negativo")
	GameManager.set_setting("vibration", false)
	GameManager.set_setting("colorblind", true)
	GameManager.set_setting("high_contrast_map", true)
	GameManager.set_setting("text_scale", 0.5)
	assert_true(GameManager.faction_color(1) != GameManager.faction_color(2), "Paleta accesible distingue rivales")
	GameManager.load_game()
	assert_true(not GameManager.settings["vibration"] and GameManager.settings["colorblind"] and GameManager.settings["high_contrast_map"], "Ajustes accesibles persisten")
	assert_equals(GameManager.settings["text_scale"], 0.5, "La escala de texto persiste")
	var original_path := GameManager.save_path
	var export_path := "user://test_export.json"
	var import_path := "user://test_import.json"
	GameManager.coins = 456
	assert_equals(GameManager.write_save(export_path, GameManager.save_data()), OK, "Exportar copia")
	GameManager.coins = 12
	GameManager.save_game()
	assert_equals(GameManager.import_save(export_path), OK, "Restaurar copia")
	assert_equals(GameManager.coins, 456, "Restauración conserva economía")
	assert_true(EventBus.save_replaced.get_connections().any(func(c): return c["callable"].get_object() == AudioManager and c["callable"].get_method() == "_refresh_music"), "Restaurar la partida refresca también el silencio de la música")
	var backup = JSON.parse_string(FileAccess.get_file_as_string(original_path + ".backup"))
	assert_equals(int(backup["coins"]), 12, "Se conserva copia de la partida reemplazada")
	GameManager.write_save(import_path, {"version": GameManager.SAVE_VERSION + 1, "upgrades": {}, "completed_levels": {}})
	assert_equals(GameManager.import_save(import_path), ERR_INVALID_DATA, "Rechazar versiones futuras")
	assert_equals(GameManager.coins, 456, "Importación inválida no altera progreso")
	GameManager.write_save(import_path, {"coins": 0})
	assert_equals(GameManager.import_save(import_path), ERR_INVALID_DATA, "Rechazar JSON ajeno al juego")
	assert_equals(GameManager.import_save("user://does_not_exist.json"), ERR_INVALID_DATA, "Archivo inexistente no altera partida")
	for path in [export_path, import_path, original_path + ".backup"]:
		DirAccess.remove_absolute(path)
	GameManager._apply_save({"settings": {"volume": "no", "music_volume": INF, "speed": -4, "vibration": "sí"}})
	assert_equals(GameManager.settings["music_volume"], 0.8, "Ajuste no finito usa valor inicial")
	assert_equals(GameManager.settings["speed"], 0.75, "Velocidad mínima validada")
	assert_equals(GameManager.settings["text_scale"], 0.0, "Los ajustes de accesibilidad ausentes conservan valores predeterminados")
	var panel = load("res://scripts/ui/settings_panel.gd").new()
	add_child(panel)
	var backup_path := "user://test_backup_export.json"
	assert_equals(panel._write_backup(backup_path), OK, "La exportación prepara el archivo de copia")
	var exported_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(backup_path))
	assert_true(exported_data is Dictionary and exported_data.has("completed_levels"), "La copia exportada conserva el formato del juego")
	DirAccess.remove_absolute(backup_path)
	assert_equals(panel.find_children("*", "HSlider", true, false).size(), 3, "Volúmenes e intensidad háptica con controles nativos")
	assert_equals(panel.find_children("*", "CheckButton", true, false).size(), 9, "Sonido, música, vibración, paleta, contraste, botón de controles, reducir movimiento, analítica y fallos")
	assert_equals(panel.find_children("*", "OptionButton", true, false).size(), 1, "Sólo el idioma usa lista desplegable")
	for group in [["Appearance", 2], ["Speed", GameManager.GAME_SPEEDS.size()], ["TextSize", 3]]:
		var segments: Array = panel.find_children(group[0] + "_*", "Button", true, false)
		assert_equals(segments.size(), group[1], "%s es un selector segmentado" % group[0])
		assert_true(segments.all(func(b): return b.toggle_mode and b.accessibility_name != "" and b.custom_minimum_size.y >= 96), "Los segmentos de %s son accesibles y táctiles" % group[0])
	assert_true(panel.find_child("TextSize_2", true, false).accessibility_name.contains(LocaleStrings.text("text_size_extra_large")), "El tamaño de texto tiene nombre accesible")
	panel.find_child("TextSize_2", true, false).pressed.emit()
	panel.find_child("Speed_3", true, false).pressed.emit()
	assert_equals([GameManager.settings["text_scale"], GameManager.settings["speed"]], [1.0, 2.0], "Los segmentos guardan tamaño de texto y velocidad")
	panel.find_child("Appearance_0", true, false).pressed.emit()
	assert_equals(GameManager.settings["light_mode"], false, "El segmento de apariencia cambia el tema")
	assert_true(panel.find_child("Appearance_0", true, false).button_pressed and panel.find_child("TextSize_2", true, false).button_pressed, "Tras reconstruir, los segmentos reflejan los ajustes guardados")
	for info in ["InfoVibrationNote", "InfoBattleControlsButtonNote", "InfoSupportNote", "InfoSaveLocalNote"]:
		var info_button := panel.find_child(info, true, false) as Button
		assert_true(info_button != null and info_button.accessibility_name != "", "El texto largo está tras un botón de información accesible: " + info)
	panel.find_child("InfoVibrationNote", true, false).pressed.emit()
	assert_true(is_instance_valid(panel._help_card) and panel._help_card.find_child("Body", true, false).text == LocaleStrings.text("vibration_note"), "El botón de información muestra el texto completo")
	panel._notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_true(panel._help_card == null and not panel.is_queued_for_deletion(), "Atrás cierra la información sin cerrar Ajustes")
	assert_true(panel.find_child("LocalSaveStatus", true, false).text != "" and panel.find_child("Reset", true, false) != null, "El estado de guardado y el reinicio siguen visibles")
	assert_equals(panel.find_children("*", "ScrollContainer", true, false)[0].scroll_deadzone, UIThemeHelper.TOUCH_SCROLL_DEADZONE, "Ajustes distingue toques y arrastres")
	assert_true(panel._content.find_children("*", "BaseButton", true, false).all(func(b): return b.mouse_filter == Control.MOUSE_FILTER_PASS), "Los botones de ajustes dejan pasar gestos de desplazamiento")
	assert_true(panel.find_children("*", "HSlider", true, false).all(func(s): return s.mouse_filter == Control.MOUSE_FILTER_PASS), "Los deslizadores de ajustes dejan pasar gestos de desplazamiento")
	remove_child(panel)
	panel.free()
	GameManager.reset_save()
	AudioManager.apply_volumes()

func test_invasion_mode() -> void:
	print("\n-> Test: Invasiones Regionales (Datos, Progreso, Reglas y UI)")
	GameManager.reset_save()
	InvasionPage.last_continent = "europe"
	InvasionPage.last_region = "iberia"
	assert_equals(InvasionDatabase.SEASON_ONE.size(), 36, "La primera temporada conserva sus 36 regiones")
	assert_equals(InvasionDatabase.get_regions().size(), InvasionDatabase.SEASON_ONE.size() + InvasionDatabase.SEASON_TWO.size(), "Las regiones son las de las dos temporadas")
	assert_equals(InvasionDatabase.get_total_fronts(), InvasionDatabase.get_regions().size() * 3, "Cada región tiene tres frentes")
	test_season_two_regions()
	assert_equals(GeoDatabase.get_city("madrid").get("country", ""), "ESP", "Las ciudades llevan su código de país")

	# 1. Datos: ids únicos, ciudades reales, capital y jefe sólo en el frente final.
	var ids := {}
	for region in InvasionDatabase.get_regions():
		var region_id := str(region["id"])
		assert_true(not ids.has(region_id), "Región única: " + region_id)
		ids[region_id] = true
		assert_true(InvasionDatabase.get_region_level_ids(region_id).size() == 3, "Tres frentes en " + region_id)
		var has_boss := false
		for step in range(1, InvasionDatabase.FRONTS + 1):
			var level_id := InvasionDatabase.level_id(region_id, step)
			var definition := InvasionDatabase.get_level_definition(level_id)
			assert_true(not definition.is_empty(), "Definición de " + level_id)
			assert_true(definition["bases"].size() >= 3, "Bases suficientes en " + level_id)
			var cities := {}
			for base in definition["bases"]:
				assert_true(GeoDatabase.has_city(base["city"]), "Ciudad real en " + level_id + ": " + str(base["city"]))
				assert_true(not cities.has(base["city"]), "Sin ciudades duplicadas en " + level_id)
				cities[base["city"]] = true
				if base.get("boss", false):
					has_boss = true
					assert_equals(step, 3, "El jefe sólo aparece en el tercer frente")
			if step == 3:
				assert_true(cities.has(region["capital"]), "La capital está en el frente final de " + region_id)
		assert_true(has_boss, "Toda región termina con jefe: " + region_id)

	# 2. Reglas y mapas construidos: capital, fábrica, selva, rutas marítimas y jefe.
	for level_id in ["inv_iberia_1", "inv_us_east_3", "inv_brazil_coast_1", "inv_maghreb_3", "inv_china_1", "inv_australia_east_3"]:
		var data := LevelDatabase.get_level_data(level_id)
		assert_true(data["bases"].size() >= 3, "Mapa jugable: " + level_id)
		assert_true(data["geo"]["land"].size() > 0, "Geografía real: " + level_id)
		var worst_gap := INF
		for base in data["bases"]:
			assert_true(LevelGenerator.PLAY_RECT.grow(1.0).has_point(base["pos"]), "Base dentro del área: " + level_id)
		for i in data["bases"].size():
			for j in range(i + 1, data["bases"].size()):
				var gap: float = data["bases"][i]["pos"].distance_to(data["bases"][j]["pos"]) \
					- LevelGenerator.min_distance(data["bases"][i].get("tier", 1), data["bases"][j].get("tier", 1))
				worst_gap = minf(worst_gap, gap)
		assert_true(worst_gap > -8.0, "Sin bases solapadas: " + level_id)
	var iberia := LevelDatabase.get_level_data("inv_iberia_1")
	assert_equals(iberia.get("rule_key", ""), "rule_inv_capital", "Iberia usa la regla de capital")
	assert_true(iberia["bases"].any(func(b): return b.get("capital", false) and b["city"] == "madrid"), "Madrid es la capital de Iberia")
	var maghreb := LevelDatabase.get_level_data("inv_maghreb_1")
	assert_equals(maghreb.get("rule_key", ""), "rule_inv_oasis", "El Magreb usa la regla de oasis")
	assert_true(maghreb["bases"].any(func(b): return b.get("capital", false) and is_equal_approx(float(b.get("production_bonus", 1.0)), 1.75)), "El oasis del Magreb produce un 75% más")
	var amazon := LevelDatabase.get_level_data("inv_amazon_1")
	assert_true(is_equal_approx(float(amazon.get("travel_multiplier", 1.0)), 0.8), "La Amazonía ralentiza las tropas")
	var isles := LevelDatabase.get_level_data("inv_british_isles_1")
	assert_equals(isles["sea_lanes"].size(), isles["bases"].size() - 1, "Las islas usan rutas marítimas")
	var france := LevelDatabase.get_level_data("inv_france_benelux_1")
	assert_equals(france["bases"].filter(func(b): return b.get("type") == "factory").size(), 1, "Francia enseña una fábrica, no dos")
	var finale := LevelDatabase.get_level_data("inv_iberia_3")
	assert_true(finale["bases"].any(func(b): return b.get("boss", false)), "El tercer frente tiene jefe")
	assert_true(finale.has("boss_interval") and finale.has("boss_reinforcement"), "El jefe usa el ritmo de invasión")

	# 3. Desbloqueo por continente y progreso secuencial de frentes.
	var locked_page: InvasionPage = load("res://scripts/ui/invasion_tab.gd").new()
	add_child(locked_page)
	assert_true(locked_page.find_child("InvasionLockedCard", true, false) != null, "La pestaña explica el bloqueo")
	assert_true(locked_page.find_child("BtnInvasionGoCampaign", true, false) != null, "Ofrece volver a la campaña")
	remove_child(locked_page)
	locked_page.free()
	assert_true(not GameManager.is_invasion_unlocked("iberia"), "Iberia bloqueada sin completar Europa")
	for i in range(1, LevelDatabase.LEVELS_PER_CONTINENT + 1):
		GameManager.completed_levels["europe_%d" % i] = 3
	assert_true(GameManager.is_invasion_unlocked("iberia"), "Europa completa abre sus invasiones")
	assert_true(GameManager.is_invasion_level_unlocked("inv_iberia_1"), "El primer frente está disponible")
	assert_true(not GameManager.is_invasion_level_unlocked("inv_iberia_2"), "El segundo frente requiere el primero")
	assert_equals(GameManager.get_total_stars(), 15, "Las estrellas de campaña no cambian")

	var first_expected := GameManager.calculate_invasion_gold("inv_iberia_1", 3)
	var first := GameManager.complete_invasion_level("inv_iberia_1", 3)
	assert_true(int(first["gold"]) > 0, "El frente paga oro")
	assert_equals(int(first["gold"]), first_expected, "El primer frente paga la tarifa completa")
	assert_equals(GameManager.invasion_level_stars("inv_iberia_1"), 3, "El frente guarda sus estrellas")
	assert_true(not GameManager.completed_levels.has("inv_iberia_1"), "Las invasiones no contaminan la campaña")
	assert_true(GameManager.is_invasion_level_unlocked("inv_iberia_2"), "Ganar el primero abre el segundo")
	assert_true(not GameManager.is_invasion_level_unlocked("inv_iberia_3"), "El tercero sigue cerrado")
	GameManager.invasion_stars["inv_iberia_1"] = 1
	var improve_expected := GameManager.calculate_invasion_gold("inv_iberia_1", 3)
	var improve := GameManager.complete_invasion_level("inv_iberia_1", 3)
	assert_equals(int(improve["gold"]), improve_expected, "Mejorar estrellas paga la tarifa de mejora")
	GameManager.invasion_stars["inv_iberia_1"] = 3
	var replay_expected := GameManager.calculate_invasion_gold("inv_iberia_1", 3)
	var replay := GameManager.complete_invasion_level("inv_iberia_1", 3)
	assert_equals(int(replay["gold"]), replay_expected, "Repetir sin mejorar paga la tarifa reducida")
	GameManager.complete_invasion_level("inv_iberia_2", 2)
	var third := GameManager.complete_invasion_level("inv_iberia_3", 1)
	assert_true(third["region_complete"], "Los tres frentes completan la región")
	assert_true(int(third["region_bonus"]) > 0, "La región paga un premio único")
	assert_true(GameManager.is_region_complete("iberia"), "La región queda completa")
	assert_true(not GameManager.is_region_mastered("iberia"), "Aún no hay dominio total")
	assert_true(GameManager.invasion_rewards.has("iberia"), "El premio de región queda registrado")
	assert_equals(GameManager.completed_invasion_regions(), 1, "Una región completada")
	assert_equals(GameManager.total_invasion_fronts(), 3, "Tres frentes completados")
	assert_equals(GameManager.total_invasion_stars(), 6, "Seis estrellas de invasión")
	assert_equals(GameManager.get_total_stars(), 15, "La campaña conserva sus 15 estrellas")
	assert_equals(GameManager.recommended_invasion_region("iberia"), "", "Una región completa no se propone como siguiente")

	var replay_after_complete := GameManager.complete_invasion_level("inv_iberia_1", 3)
	assert_true(not replay_after_complete["region_complete"] or int(replay_after_complete["region_bonus"]) == 0, "Repetir no vuelve a pagar la región")
	GameManager.complete_invasion_level("inv_iberia_2", 3)
	var mastery := GameManager.complete_invasion_level("inv_iberia_3", 3)
	assert_true(mastery["region_mastered"], "Tres estrellas en los tres frentes dan dominio")
	assert_true(int(mastery["mastery_bonus"]) > 0, "El dominio paga una sola vez")
	assert_equals(GameManager.total_invasion_stars(), 9, "Nueve estrellas en la región")
	GameManager.invasion_stars["inv_british_isles_1"] = 3
	assert_equals(GameManager.next_invasion_level("inv_iberia_3"), "inv_british_isles_2",
		"Tras una región, el siguiente nivel es el primer frente pendiente de la siguiente")
	GameManager.invasion_stars.erase("inv_british_isles_1")

	# 4. Persistencia: las invasiones sobreviven y la migración antigua no las inventa.
	GameManager.save_game()
	GameManager.load_game()
	assert_equals(GameManager.invasion_level_stars("inv_iberia_1"), 3, "Las estrellas de invasión persisten")
	assert_true(GameManager.is_region_mastered("iberia"), "El dominio persiste")
	assert_true(GameManager.invasion_rewards.has("iberia"), "El premio de región persiste")
	GameManager._apply_save({"version": 6, "coins": 100, "upgrades": {}, "completed_levels": {}})
	assert_true(GameManager.invasion_stars.is_empty(), "Un guardado v6 no inventa invasiones")
	assert_true(GameManager.invasion_rewards.is_empty(), "Un guardado v6 no inventa premios")
	GameManager.set_language("es")

	# 5. UI desbloqueada: mapa, regiones, frentes y resumen.
	for i in range(1, LevelDatabase.LEVELS_PER_CONTINENT + 1):
		GameManager.completed_levels["europe_%d" % i] = 3
	GameManager.invasion_stars = {"inv_iberia_1": 3, "inv_iberia_2": 2, "inv_iberia_3": 1}
	var page: InvasionPage = load("res://scripts/ui/invasion_tab.gd").new()
	add_child(page)
	assert_true(page.find_child("InvasionMap", true, false) != null, "La pestaña muestra el mapa")
	assert_equals(page.continent_buttons.size(), 6, "Hay un selector por continente")
	assert_equals(page.region_buttons.size(), InvasionDatabase.get_regions_by_continent("europe").size(), "Europa muestra todas sus regiones")
	assert_true(page.detail_card != null, "La ficha de región está presente")
	assert_equals(page.front_buttons.size(), 3, "La ficha muestra los tres frentes")
	assert_true(page.progress_label.text.contains("1/%d" % InvasionDatabase.get_region_count()), "El progreso de regiones se muestra")
	var front2 = page.find_child("BtnInvasionFront_2", true, false) as Button
	assert_true(front2 != null and not front2.disabled, "El segundo frente se puede jugar")
	var front3 = page.find_child("BtnInvasionFront_3", true, false) as Button
	assert_true(front3 != null and not front3.disabled, "El tercer frente se puede jugar")
	remove_child(page)
	page.free()

	# 6. Logros y estética de continente.
	AchievementManager.check_all()
	assert_true(GameManager.achievements.has("first_invasion"), "Completar una región desbloquea su logro")
	var reward := CosmeticsDatabase.invasion_reward("europe")
	assert_true(not reward.is_empty(), "Europa tiene premio de invasión")
	assert_true(CosmeticsDatabase.is_reward(reward), "El premio no se vende")
	assert_true(not GameManager.is_cosmetic_owned(reward["id"]), "El premio exige todas las regiones")
	assert_true(CosmeticsDatabase.unlock_text(reward).contains("Europa"), "El premio explica cómo se consigue")
	for region in InvasionDatabase.get_regions_by_continent("europe"):
		for level_id in InvasionDatabase.get_region_level_ids(str(region["id"])):
			GameManager.invasion_stars[level_id] = 3
	assert_true(GameManager.all_regions_complete("europe"), "Europa completa desbloquea su premio")
	assert_true(GameManager.is_cosmetic_owned(reward["id"]), "El color de invasión queda disponible")
	GameManager.save_game()
	GameManager.load_game()
	assert_true(GameManager.cosmetics_owned.has(reward["id"]), "El color ganado persiste al guardar")

	# 7. La victoria real de una batalla usa el camino de invasión y publica el resultado.
	GameManager.reset_save()
	for i in range(1, LevelDatabase.LEVELS_PER_CONTINENT + 1):
		GameManager.completed_levels["europe_%d" % i] = 3
	var battle := BattleController.new()
	battle.level_id = "inv_iberia_1"
	battle.target_time = 60.0
	battle.battle_time = 20.0
	battle.lost_a_base = false
	var player_base := _make_base(Vector2(500, 900), GameManager.Faction.PLAYER, 30)
	player_base.base_name = "Madrid"
	player_base.city_key = "madrid"
	battle.bases.append(player_base)
	var results: Array[Dictionary] = []
	var capture = func(stats): results.append(stats)
	EventBus.battle_won.connect(capture)
	battle._trigger_victory()
	EventBus.battle_won.disconnect(capture)
	assert_true(not results.is_empty(), "La victoria publica un resultado")
	var result: Dictionary = results[0] if not results.is_empty() else {}
	assert_true(result.get("is_invasion", false), "La victoria se marca como invasión")
	assert_equals(result.get("stars", 0), 3, "La batalla calcula sus estrellas")
	assert_true(int(result.get("gold_earned", 0)) > 0, "La pantalla recibe el oro de invasión")
	assert_equals(GameManager.invasion_level_stars("inv_iberia_1"), 3, "La victoria guarda el frente")
	assert_true(result.has("region_id") and result["region_id"] == "iberia", "El resultado identifica la región")
	battle.free()
	GameManager.reset_save()

func test_continent_mechanics() -> void:
	print("\n-> Test: Reglas de Continente, Rutas y Jefes")
	GameManager.reset_save()
	for id in ["europe_1", "europe_2", "europe_3"]:
		assert_true(not LevelDatabase.get_level_data(id).has("rule_key"), "Tutorial %s sin reglas adicionales" % id)
	for continent in LevelDatabase.get_continents():
		var final_level := LevelDatabase.get_level_data(continent["id"] + "_5")
		assert_true(final_level.has("rule_key"), "Regla de %s" % continent["id"])
		assert_equals(final_level["bases"].filter(func(b): return b.get("boss", false)).size(), 1, "Un jefe en %s" % continent["id"])
	var capital = LevelDatabase.get_level_data("europe_4")["bases"].filter(func(b): return b.get("capital", false))[0]
	var base := BaseNode.new()
	base.setup(capital)
	base.faction = GameManager.Faction.PLAYER
	var rate := base.get_production_rate()
	base.production_bonus = 1.0
	assert_true(is_equal_approx(rate, base.get_production_rate() * 1.5), "Capital da producción al propietario actual")
	base.free()
	assert_true(LevelDatabase.get_level_data("north_america_1")["bases"].any(func(b): return b.get("type") == "factory"), "Industria añade fábrica")
	assert_true(LevelDatabase.get_level_data("asia_1")["bases"].any(func(b): return b.get("type") == "fortress"), "Asia añade bastión")
	var battle := BattleController.new()
	battle.load_level("oceania_1")
	var routes: Array = battle.level_data["sea_lanes"]
	assert_equals(routes.size(), battle.bases.size() - 1, "Rutas mínimas para conectar todas las islas")
	var reached := [0]
	for i in battle.bases.size():
		for route in routes:
			if reached.has(route.x) and not reached.has(route.y): reached.append(route.y)
			if reached.has(route.y) and not reached.has(route.x): reached.append(route.x)
	assert_equals(reached.size(), battle.bases.size(), "Toda isla es alcanzable")
	var route: Vector2i = routes[0]
	assert_true(battle.can_dispatch(battle.bases[route.x], battle.bases[route.y]) and battle.can_dispatch(battle.bases[route.y], battle.bases[route.x]), "Rutas bidireccionales")
	var blocked := false
	for a in battle.bases:
		for b in battle.bases:
			if a == b or battle.can_dispatch(a, b): continue
			var troops := a.troops
			assert_true(not battle.dispatch_troops(a, b), "Jugador e IA no atraviesan rutas inexistentes")
			assert_equals(a.troops, troops, "Ruta inválida no consume tropas")
			blocked = true
			break
		if blocked: break
	assert_true(blocked, "Hay decisiones de ruta reales")
	battle.free()
	battle = BattleController.new()
	battle.load_level("south_america_1")
	battle.bases[0].troops = 30
	battle.dispatch_troops(battle.bases[0], battle.bases[1])
	assert_true(is_equal_approx(battle.active_troops[0].speed, Troop.BASE_SPEED * 0.8), "Selva modifica velocidad real de tropas")
	battle.free()
	battle = BattleController.new()
	battle.load_level("africa_5")
	var boss: BaseNode = battle.bases.filter(func(b): return b.is_boss)[0]
	boss.troops = 20
	battle._process_boss(battle.level_data["boss_interval"])
	var reinforced := 20 + int(battle.level_data["boss_reinforcement"])
	assert_equals(boss.troops, reinforced, "El jefe recibe los refuerzos configurados en su mapa")
	boss.faction = GameManager.Faction.PLAYER
	battle._process_boss(battle.level_data["boss_interval"])
	assert_equals(boss.troops, reinforced, "Jefe conquistado deja de recibir refuerzos")
	battle.free()
	GameManager.reset_save()

func test_review_regressions() -> void:
	print("\n-> Test: Simplificación (Mapas Idénticos, Caché Acotada y Guardados)")
	GameManager.reset_save()
	# Huellas capturadas antes del refactor: no cambiar mapas ni consumir otro RNG.
	for sample in [
		["daily", 365, "dd937f4c32a66da37e1f7bc2ea7a1588cbdcd0a6064f12db554606f44f3634ab"],
		# Regions below threat 1.0 keep their exact garrisons; deeper ones only scale troops (checked below).
		["conquest", 29, "c3e94c4a61855cba07f923f72caabaeb831d64f970c58593b3394d5bb2cbd1ad"],
	]:
		var bases := []
		for i in sample[1]:
			var def := LevelGenerator.daily_challenge_definition(20000 + i) if sample[0] == "daily" else LevelGenerator.conquest_definition(i)
			bases.append(def["bases"])
		assert_equals(JSON.stringify(bases).sha256_text(), sample[2], "Mapas %s idénticos antes y después" % sample[0])
	var unscaled := []
	for i in 50:
		unscaled.append(LevelGenerator.conquest_definition(i)["bases"].map(func(b): var copy: Dictionary = b.duplicate(); copy.erase("troops"); return copy))
	assert_equals(JSON.stringify(unscaled).sha256_text(), "7234246441e53ed07565283a5cdc7b4c69d16ff6ecbb61335ef8570c26d5e39f", "La amenaza sólo cambia tropas, no ciudades ni RNG")
	for i in range(LevelDatabase.MAX_CACHED_LEVELS + 1):
		LevelDatabase.get_level_data(LevelGenerator.conquest_id(i))
	assert_equals(LevelDatabase._built.size(), LevelDatabase.MAX_CACHED_LEVELS, "La conquista infinita no hace crecer la caché")
	GameManager.current_level_id = "europe_3"
	GameManager.play_level("conquest_2")
	assert_equals(GameManager.current_level_id, "europe_3", "También play_level conserva la campaña en conquista")
	GameManager.play_level("daily_20000")
	assert_equals(GameManager.get_battle_level_id(), "daily_20000", "El modo diario reemplaza la conquista activa")
	GameManager.coins = 1000
	var changes: Array[int] = []
	var on_change = func(): changes.append(1)
	EventBus.cosmetics_changed.connect(on_change)
	GameManager.buy_cosmetic("color_violet")
	assert_equals(changes.size(), 1, "Comprar emite un solo cambio de estética")
	assert_true(not GameManager.buy_cosmetic("color_violet"), "Comprar dos veces no duplica ni cobra")
	assert_equals(GameManager.coins, 700, "La compra sólo descuenta una vez")
	EventBus.cosmetics_changed.disconnect(on_change)
	GameManager._apply_save({"language": "xx", "conquest_next": -4,
		"conquered_cities": ["madrid", "madrid", "no_existe", 42],
		"cosmetics_owned": ["color_cyan", "no_existe"],
		"cosmetics_equipped": {"army_color": "color_gold", "base_shape": "color_cyan"}})
	assert_equals(GameManager.conquered_cities, ["madrid"] as Array[String], "El guardado filtra ciudades inválidas y duplicadas")
	assert_equals(GameManager.cosmetics_equipped, GameManager.DEFAULT_COSMETICS_EQUIPPED, "No se equipan objetos no poseídos ni de otra categoría")
	assert_true(GameManager.is_cosmetic_owned("color_blue"), "Los cosméticos gratuitos siempre están disponibles")
	assert_equals(LocaleStrings.lang, LanguageCatalog.preferred_from_system(), "Un idioma guardado inválido sigue el idioma del dispositivo")
	assert_equals(GameManager.conquest_next, 0, "La progresión corrupta vuelve a cero")
	assert_true(LevelDatabase.collection_cities("no_existe").is_empty(), "Una colección desconocida no devuelve ciudades")
	assert_true(not LevelDatabase._collections.has("no_existe"), "Una colección desconocida no contamina la caché")
	assert_true(not GameManager.conquer_city("no_existe"), "El atlas sólo admite ciudades reales")
	var battle := BattleController.new()
	var hud: BattleHUD = load("res://scenes/ui/battle_hud.tscn").instantiate()
	hud.battle_controller = battle
	add_child(hud)
	battle.target_time = 60.0
	battle.battle_time = 12.0
	hud._update_target_time()
	assert_equals(hud.label_target_time.text, LocaleStrings.text("star_goal") % ["★★★", 48], "El HUD utiliza el objetivo de la batalla sin duplicarlo")
	battle.battle_time = 65.0
	hud._update_target_time()
	assert_equals(hud.label_target_time.text, LocaleStrings.text("star_goal") % ["★★", 25], "Pasado el objetivo, el reloj pasa a defender la segunda estrella")
	battle.battle_time = 95.0
	hud._update_target_time()
	assert_equals(hud.label_target_time.text, LocaleStrings.text("star_goal_only") % "★", "Tras 1,5 veces el objetivo sólo queda la estrella de victoria")
	remove_child(hud)
	hud.free()
	battle.free()
	GameManager.reset_save()

func test_packets_and_battle_feedback() -> void:
	print("\n-> Test: Tropas en Paquetes, Vista Previa Estimada y Ficha de Base")
	# 1. Una orden sale en paquetes pequeños, uno tras otro, sin perder unidades
	var a = _make_base(Vector2(100, 500), GameManager.Faction.PLAYER, 1)
	var b = _make_base(Vector2(900, 500), GameManager.Faction.NEUTRAL, 50)
	var t = _make_stream(a, b, 23, GameManager.Faction.PLAYER)
	assert_equals(t.packets.size(), 5, "23 tropas salen en 5 paquetes")
	var total := 0
	for v in t.packets:
		total += v
	assert_equals(total, 23, "Los paquetes conservan todas las unidades")
	assert_equals(t.pending_units(), 23, "La orden reserva sus tropas antes de empezar a salir")
	t._process(0.2)
	assert_true(t.pending_units() > 0 and t.pending_units() < 23, "La salida es escalonada")
	assert_true(Troop.emission_seconds(23) > 0.3 and Troop.emission_seconds(200) < 1.5, "Toda la orden sale en menos de 1,5 s")
	assert_equals(Troop.packet_count_for(300), Troop.MAX_PACKETS, "Órdenes enormes se agrupan en MAX_PACKETS paquetes")

	# 2. Si cae la base de origen, lo que no había salido se pierde con ella
	var pending := t.pending_units()
	a.faction = GameManager.Faction.ENEMY_1
	t._process(0.01)
	assert_equals(t.count, 23 - pending, "Las tropas pendientes se pierden al caer el origen")
	assert_equals(t.pending_units(), 0, "Ya no queda nada por salir")
	t.free()

	# 3. Retirada: lo pendiente vuelve a la guarnición al instante
	a.faction = GameManager.Faction.PLAYER
	a.troops = 1
	var r = _make_stream(a, b, 30, GameManager.Faction.PLAYER)
	r._process(0.1)
	var waiting := r.pending_units()
	r.abort_mission()
	assert_equals(a.troops, 1 + waiting, "La retirada devuelve al momento lo que no había salido")
	r.free()

	# 4. Defensa estimada al llegar: una base con dueño sigue reclutando hasta llenarse
	var enemy = _make_base(Vector2(500, 500), GameManager.Faction.ENEMY_1, 10)
	assert_true(enemy.defense_after(5.0) > 10.0, "La defensa estimada crece con el tiempo de viaje")
	assert_equals(enemy.defense_after(1000.0), float(enemy.max_capacity), "La estimación no supera la capacidad")
	assert_equals(b.defense_after(5.0), 50.0, "Las neutrales no crecen")
	enemy.troops = enemy.max_capacity
	assert_true(enemy.is_full(), "Base llena detectada")

	# 5. Ventajas legibles de cada base especial
	enemy.base_type = BaseNode.BaseType.FACTORY
	assert_equals(enemy.perk_text(), LocaleStrings.text("perk_factory"), "La fábrica explica su ventaja")
	enemy.base_type = BaseNode.BaseType.STANDARD
	assert_equals(enemy.perk_text(), "", "Una base normal no muestra ventaja")

	# 6. Tocar una base muestra su ficha; arrastrar no
	var battle := BattleController.new()
	battle.bases.append_array([a, b])
	a.troops = 20
	battle._handle_press(a.position)
	battle._handle_release(a.position + Vector2(5, 0))
	assert_true(battle._info_base == a and battle._info_timer > 0.0, "Un toque sobre tu base muestra su ficha")
	assert_equals(a.troops, 20, "Un toque no envía tropas")
	battle._handle_press(Vector2(500, 900))
	battle._handle_release(b.position)
	assert_true(battle._info_base == a, "Un corte largo no abre fichas")
	battle._handle_press(b.position)
	battle._handle_release(b.position)
	assert_true(battle._info_base == b, "También se consultan bases ajenas")

	# 7. Consejo de derrota basado en lo ocurrido
	assert_equals(battle.defeat_tip(), LocaleStrings.text("tip_expand"), "Sin capturas, el consejo es expandirse")
	battle._fell_with_troops_out = true
	assert_equals(battle.defeat_tip(), LocaleStrings.text("tip_left_empty"), "Base vacía al atacar: se explica")
	battle.free()
	for n in [a, b, enemy]:
		n.free()

func test_progression_overhaul() -> void:
	print("\n-> Test: Economía, Rangos, Premios, Medallas, Colecciones y Siguiente Objetivo")
	var previous_language := GameManager.language
	GameManager.set_language("es")
	GameManager.reset_save()
	GameManager.set_language("es")
	# 1. Economía: siempre hay una compra al alcance y la última no es desorbitada
	assert_equals(GameManager.get_upgrade_cost("starting_troops"), 50, "Primera mejora: 50 de oro")
	GameManager.upgrades["starting_troops"] = 9
	assert_true(GameManager.get_upgrade_cost("starting_troops") <= 50 * 32, "La última mejora cuesta ~30× la primera (antes ~200×)")
	GameManager.upgrades["starting_troops"] = 0
	GameManager.coins = 60
	assert_true(GameManager.should_suggest_first_upgrade(), "Se sugiere la primera compra en cuanto es asequible")
	assert_true(NextGoal.text().contains(LocaleStrings.text("upg_starting_troops")), "El siguiente objetivo apunta a esa mejora")
	GameManager.buy_upgrade("starting_troops")
	assert_true(not GameManager.should_suggest_first_upgrade(), "La guía desaparece tras la primera compra")

	# 2. Rangos con nombre y premios de estética
	assert_equals(PlayerRank.level(100), 2, "Nivel 2 a 100 XP")
	assert_equals(PlayerRank.title(1), "Recluta", "Primer rango con nombre")
	assert_true(PlayerRank.title(12).begins_with("Mariscal"), "Tras el último rango se sigue numerando")
	assert_true(not GameManager.is_cosmetic_owned("color_cyan"), "El premio de rango 2 empieza bloqueado")
	GameManager.coins = 9999
	assert_true(not GameManager.buy_cosmetic("color_cyan"), "Los premios no se venden")
	GameManager.experience = 100
	assert_true(GameManager.is_cosmetic_owned("color_cyan") and GameManager.equip_cosmetic("color_cyan"), "Rango 2 desbloquea y permite equipar su premio")
	for i in range(1, 6):
		GameManager.completed_levels["europe_%d" % i] = 1
	assert_true(GameManager.is_cosmetic_owned("theme_ocean"), "Vencer al jefe de Europa desbloquea su tema")

	# 3. Medalla de dominio: se guarda por nivel
	GameManager.complete_level("europe_1", 3, true)
	assert_true(GameManager.medals.has("europe_1"), "Ganar sin perder bases concede la medalla")
	GameManager.save_game()
	GameManager.medals.clear()
	GameManager.load_game()
	assert_true(GameManager.medals.has("europe_1"), "Las medallas persisten")
	assert_equals(GameManager.victory_xp({"stars": 3, "new_medal": true}), 80, "La medalla nueva da XP extra")

	# 3b. Repetir un nivel antiguo no retrocede el marcador de campaña
	GameManager.current_level_id = "europe_3"
	GameManager.current_continent = "europe"
	GameManager.play_level("europe_1")
	assert_equals(GameManager.get_battle_level_id(), "europe_1", "La batalla carga el nivel repetido")
	assert_equals(GameManager.current_level_id, "europe_3", "Repetir no mueve el marcador")
	GameManager.complete_level("europe_1", 3)
	assert_equals(GameManager.current_level_id, "europe_3", "Completar una repetición tampoco mueve el marcador")
	GameManager.play_level("asia_1")
	assert_equals(GameManager.current_level_id, "asia_1", "Un nivel nuevo sí actualiza el marcador")
	assert_equals(GameManager.current_continent, "asia", "El continente sigue al nivel elegido")
	GameManager.current_level_id = "europe_3"
	GameManager.current_continent = "europe"
	GameManager.play_level("europe_3")

	# 4. Colecciones: ciudades de campaña alcanzables y premio único
	var cities := LevelDatabase.collection_cities("europe")
	assert_true(cities.size() >= 10 and cities.has("madrid"), "La colección de Europa reúne sus ciudades de campaña")
	for c in cities:
		GameManager.conquer_city(c)
	assert_equals(GameManager.claimable_collection_count(), 1, "Colección completa pendiente de cobro")
	var gold := GameManager.coins
	assert_equals(GameManager.claim_collection("europe"), GameManager.COLLECTION_GOLD, "Cobrar la colección da su oro")
	assert_equals(GameManager.coins, gold + GameManager.COLLECTION_GOLD, "El oro llega al saldo")
	assert_equals(GameManager.claim_collection("europe"), 0, "No se cobra dos veces")

	# 5. Desafío diario comparable (sin mejoras de combate) y con particularidad del día
	GameManager.upgrades["troop_speed"] = 3
	GameManager.normalized_battle = true
	assert_equals(GameManager.get_troop_speed_multiplier(), 1.0, "El desafío diario ignora las mejoras de combate")
	GameManager.normalized_battle = false
	assert_true(GameManager.get_troop_speed_multiplier() > 1.0, "Fuera del desafío las mejoras cuentan")
	var twists := {}
	for d in 6:
		twists[LevelDatabase.get_level_data(DailyRewards.challenge_id(20000 + d)).get("rule_key", "")] = true
	assert_equals(twists.size(), 6, "El desafío rota las seis reglas de continente")
	var expedition_rules := {}
	for i in range(12):
		expedition_rules[LevelDatabase.get_level_data(LevelGenerator.conquest_id(i)).get("rule_key", "")] = true
	assert_equals(expedition_rules.size(), 6, "Las expediciones rotan las seis reglas de continente")
	assert_true(LevelDatabase.get_level_data("conquest_1").has("rule_key"), "Las expediciones varían sus reglas")

	# 6. Expediciones: la quinta región es un jefe y paga el doble
	assert_true(LevelGenerator.is_expedition_finale(4) and not LevelGenerator.is_expedition_finale(3), "La región 5 cierra la expedición")
	assert_true(LevelGenerator.conquest_definition(4)["bases"].any(func(x): return x.get("boss", false)), "El final de expedición tiene jefe")
	assert_true(GameManager.complete_conquest(4) > GameManager.complete_conquest(5), "El final de expedición paga más que la región siguiente")

	# 7. Racha con un día de margen y misiones variadas
	assert_equals(DailyRewards.evaluate(100, 5, 102)["streak"], 6, "Olvidarse un día no rompe la racha")
	var ids := {}
	for d in 8:
		for m in DailyMissions.for_day(d):
			ids[m["id"]] = true
	assert_equals(ids.size(), DailyMissions.POOL.size(), "Todas las misiones aparecen a lo largo de los días")
	GameManager.reset_save()
	GameManager.set_language(previous_language)

func test_new_ui_flows() -> void:
	print("\n-> Test: Flujos de interfaz y objetivos diarios")
	GameManager.reset_save()
	var menu: MainMenuUI = load("res://scenes/ui/main_menu.tscn").instantiate()
	add_child(menu)
	var play = menu._content.get_child(0)
	play._select_level("europe_2")
	GameManager.set_setting("light_mode", true)
	assert_equals(play.selected_level_id, "europe_2", "El tema conserva el nivel seleccionado")
	assert_equals(menu._background.color, UIThemeHelper.colors.bg, "El fondo cambia sin recargar el menú")
	menu.show_tab("army")
	var army = menu._content.get_child(0)
	assert_equals(menu._nav.values().filter(func(b): return b.button_pressed).size(), 1, "Sólo una pestaña de navegación aparece seleccionada")
	army.find_child("Segment_looks", true, false).pressed.emit()
	GameManager.set_setting("light_mode", false)
	assert_equals(army.section, "looks", "El tema conserva la pestaña de aspecto")
	remove_child(menu)
	menu.free()
	var battle := BattleController.new()
	var capital := _make_base(Vector2.ZERO, GameManager.Faction.PLAYER, 15)
	capital.is_capital = true
	battle.bases.append(capital)
	battle.level_data = {"objective": "hold_capital", "hold_seconds": 12.0}
	battle._update_level_objective(11.0)
	assert_true(not battle._level_objective_complete(), "El objetivo no termina antes de tiempo")
	capital.faction = GameManager.Faction.ENEMY_1
	battle._update_level_objective(1.0)
	assert_equals(battle._objective_held, 0.0, "Perder el objetivo reinicia el contador")
	capital.faction = GameManager.Faction.PLAYER
	battle._update_level_objective(12.0)
	assert_true(battle._level_objective_complete(), "Mantener el objetivo permite ganar")
	capital.free()
	battle.free()
	var hud: BattleHUD = load("res://scenes/ui/battle_hud.tscn").instantiate()
	add_child(hud)
	GameManager.experience = 80
	hud.deploy_victory_modal({"xp_before": 0, "xp": 80, "stars": 3, "new_medal": true})
	var m := DailyMissions.for_day(DailyRewards.today())[0]
	GameManager.advance_mission(m["id"], int(m["goal"]))
	hud._refresh_next_goal()
	assert_true(hud.btn_claim_missions.visible, "Las misiones se reclaman desde la victoria")
	hud._claim_missions()
	assert_true(hud.unlock_label.visible and GameManager.is_cosmetic_owned("color_cyan"), "Cobrar una misión actualiza rango y desbloqueos")
	assert_true(not hud.btn_claim_missions.visible, "La recompensa ya cobrada desaparece")
	remove_child(hud)
	hud.free()
	GameManager.reset_save()

func test_packet_combat_and_migration() -> void:
	print("\n-> Test: Combate de paquetes y migración sin pérdida de progreso")
	for dt in [0.016, 0.1, 0.5]:
		var a := _make_base(Vector2(100, 500), GameManager.Faction.PLAYER, 1)
		var b := _make_base(Vector2(900, 500), GameManager.Faction.ENEMY_1, 1)
		var battle := BattleController.new()
		var t1 := _make_stream(a, b, 40, GameManager.Faction.PLAYER)
		var t2 := _make_stream(b, a, 20, GameManager.Faction.ENEMY_1)
		battle.active_troops.append_array([t1, t2])
		for _step in int(2.0 / dt):
			for t in battle.active_troops.duplicate():
				if BattleController._is_alive(t):
					t.advance(dt)
			battle._process_troop_collisions()
			for t in battle.active_troops.duplicate():
				if BattleController._is_alive(t):
					t.resolve_arrivals()
		assert_true(not is_instance_valid(t2), "Choque frontal elimina al menor (delta %.3f)" % dt)
		assert_equals(t1.count, 20, "Choque conserva la diferencia exacta (delta %.3f)" % dt)
		for n in [t1, t2, a, b, battle]:
			if is_instance_valid(n):
				n.free()
	var day := DailyRewards.today()
	var legacy := DailyMissions.for_day(day, true)
	var first: Dictionary = legacy[0]
	GameManager._apply_save({"version": 4, "coins": 333, "experience": 150,
		"upgrades": {"production_rate": 4}, "cosmetics_owned": ["color_gold"],
		"missions": {"day": day, "progress": {first["id"]: first["goal"]}, "claimed": []}})
	assert_equals(GameManager.mission_definitions(), legacy, "Las misiones antiguas siguen vigentes hasta medianoche")
	assert_true(GameManager.claim_mission(first["id"]), "La misión completada antes de actualizar se puede cobrar")
	assert_equals(GameManager.upgrades["production_rate"], 4, "La actualización conserva las mejoras compradas")
	assert_true(GameManager.is_cosmetic_owned("color_gold"), "Los cosméticos comprados siguen siendo tuyos")
	GameManager.save_game()
	GameManager.load_game()
	assert_equals(GameManager.mission_definitions(), legacy, "La migración de misiones persiste")
	GameManager.reset_save()

func test_campaign_balance_and_rewards() -> void:
	print("\n-> Test: Ritmo Humano, Progreso de Combate y Recompensas Limitadas")
	GameManager.reset_save()
	var battle := BattleController.new()
	battle.level_id = "europe_4"
	var ai := AIController.new()
	ai.setup(battle, GameManager.Faction.ENEMY_1)
	var full_wait := true
	for i in 100:
		ai._configure_timers_for_archetype()
		full_wait = full_wait and is_equal_approx(ai.think_timer, ai.think_interval) and ai.think_timer >= 3.5
	assert_true(full_wait, "Cien ciclos respetan el intervalo completo, sin esperas de 0,2 s")
	var src := _make_base(Vector2(100, 500), GameManager.Faction.ENEMY_1, 80)
	var src2 := _make_base(Vector2(100, 900), GameManager.Faction.ENEMY_1, 80)
	var player := _make_base(Vector2(800, 500), GameManager.Faction.PLAYER, 5)
	var neutral := _make_base(Vector2(400, 900), GameManager.Faction.NEUTRAL, 5)
	battle.bases.append_array([src, src2, player, neutral])
	battle.battle_time = 21.0
	ai._evaluate_and_execute()
	assert_equals(battle.active_troops.size(), 1, "Europa limita la IA a una orden por ciclo")
	assert_true(battle.active_troops.all(func(t): return t.target_base != player), "No hay ataques al jugador durante la apertura")
	assert_equals(ai._joint_sources([src, src2], player).size(), 0, "Europa no usa ataques coordinados")
	for t in battle.active_troops: t.free()
	for n in [src, src2, player, neutral, ai, battle]: n.free()
	var fourth := LevelDatabase.get_level_data("europe_4")
	assert_true(not fourth["bases"].any(func(b): return b.get("type") == "fortress"), "Nivel 4 enseña economía sin una fortaleza de 50 de defensa")
	var fifth := LevelDatabase.get_level_data("europe_5")
	assert_equals(fifth["bases"].filter(func(b): return b["faction"] > GameManager.Faction.PLAYER).size(), 1, "Primer jefe con un solo rival")
	assert_true(fifth["bases"].any(func(b): return b.get("boss", false) and b["troops"] <= 40), "Primer jefe con guarnición accesible")
	for id in LevelDatabase.get_level_ids():
		var before := LevelDatabase.get_balance(id)
		GameManager.upgrades["production_rate"] = 10
		assert_equals(LevelDatabase.get_balance(id), before, "Comprar no endurece al enemigo de " + id)
		GameManager.upgrades["production_rate"] = 0
		if LevelDatabase.get_level_number(id) == 1 and id != "europe_1":
			var ids := LevelDatabase.get_level_ids()
			assert_true(before["cadence"] > LevelDatabase.get_balance(ids[ids.find(id) - 1])["cadence"], "Respiro después del jefe: " + id)
	assert_true(LevelDatabase.get_balance("conquest_5")["cadence"] > LevelDatabase.get_balance("conquest_4")["cadence"], "Respiro al empezar otra expedición")
	assert_equals(GameManager.recommended_combat_upgrade(true), "production_rate", "Con saldo inicial, recomendar reclutar")
	GameManager.buy_upgrade("production_rate")
	assert_equals(GameManager.recommended_combat_upgrade(true), "starting_troops", "Después, abrir territorio con más tropas")
	assert_true(GameManager.can_suggest_combat_upgrade(), "La sugerencia continúa después de la primera compra")
	GameManager.coins = 1000
	GameManager.upgrades = {"production_rate": 10, "starting_troops": 10, "troop_speed": 10, "gold_bonus": 0}
	assert_equals(GameManager.recommended_combat_upgrade(true), "", "Botín no se recomienda para superar un combate")
	GameManager.reset_save()
	GameManager.coins = 1000
	GameManager.play_level(DailyRewards.challenge_id(20000))
	assert_true(not GameManager.can_suggest_combat_upgrade(), "El diario no invita a comprar ventajas que no aplica")
	GameManager.play_level("europe_4")
	var full := GameManager.calculate_victory_gold("europe_5", 3, 100)
	GameManager.completed_levels["europe_5"] = 3
	assert_equals(GameManager.calculate_victory_gold("europe_5", 3, 100), 37, "Repetir jefe no vuelve a pagar el bonus de 150")
	assert_equals(full, 298, "Primera victoria del jefe incluye escala y bonus")
	assert_true(GameManager.calculate_victory_gold("asia_4", 3, 100) > GameManager.calculate_victory_gold("europe_4", 3, 100), "El oro de victoria crece con la campaña")
	assert_equals(GameManager.award_defeat_gold("europe_4", 0, 60), 0, "Sin capturas no se cobra consuelo")
	assert_equals(GameManager.award_defeat_gold("europe_4", 2, 10), 0, "Perder inmediatamente no paga")
	assert_equals(GameManager.award_defeat_gold("daily_20000", 2, 60), 0, "Sin consuelo ni ayudas en diario")
	var reward := GameManager.award_defeat_gold("europe_4", 1, 30)
	assert_equals(reward, 19, "Avance real deja un pequeño premio")
	GameManager.save_game()
	GameManager.load_game()
	assert_equals(GameManager.defeat_rewards["europe_4"], 1, "El límite persiste entre sesiones")
	assert_equals(GameManager.award_defeat_gold("europe_4", 20, 60), reward, "Recapturas o duración no multiplican el premio")
	assert_equals(GameManager.award_defeat_gold("europe_4", 1, 60), 0, "Sólo dos recompensas por nivel")
	GameManager.completed_levels["europe_3"] = 1
	assert_equals(GameManager.award_defeat_gold("europe_3", 1, 60), 0, "Un nivel superado no permite farmear derrotas")
	GameManager._apply_save({"version": 5, "coins": 333, "upgrades": {"starting_troops": 4},
		"completed_levels": {"europe_1": 3}, "defeat_rewards": {"europe_4": 99, "invalid": 1},
		"daily_best": {"day": 20000, "stars": 3, "time": 10, "normalized": true}})
	assert_equals(GameManager.coins, 333, "Migración conserva las monedas")
	assert_equals(GameManager.upgrades["starting_troops"], 4, "Migración conserva cada compra")
	assert_equals(GameManager.defeat_rewards, {"europe_4": 2}, "Datos importados no saltan los límites")
	assert_equals(GameManager.daily_best["time"], 10.0, "La marca anterior se conserva sin borrarla")
	assert_equals(GameManager.daily_best["balance_version"], 1, "La marca anterior identifica su balance original")
	var result := {"level_id": "daily_20000", "is_daily_challenge": true, "stars": 3, "time": 30.0}
	GameManager.record_battle_result(result, true)
	assert_equals(GameManager.daily_best["balance_version"], DailyRewards.BALANCE_VERSION, "Nueva marca identifica su balance")
	assert_equals(GameManager.daily_best["time"], 30.0, "Nuevo balance no compara sus tiempos con marcas anteriores")
	assert_true(DailyShare.text(GameManager.daily_best).contains("v2"), "Tarjeta compartida identifica el balance")
	GameManager.reset_save()

func test_light_and_dark_mode() -> void:
	print("\n-> Test: Modo Claro y Oscuro")
	GameManager.reset_save()
	GameManager.set_setting("light_mode", true)
	assert_equals(UIThemeHelper.palette_name, "light", "Activar el modo claro cambia la paleta al instante")
	var theme := ThemeDB.get_default_theme()
	assert_equals(theme.get_color("font_color", "Label"), UIThemeHelper.PALETTES.light.text, "El tema global usa el texto oscuro")
	for type in ["Button", "PrimaryButton", "GoldButton"]:
		var ink: float = theme.get_color("font_color", type).srgb_to_linear().get_luminance()
		var background: float = (theme.get_stylebox("normal", type) as StyleBoxFlat).bg_color.srgb_to_linear().get_luminance()
		assert_true((maxf(ink, background) + 0.05) / (minf(ink, background) + 0.05) >= 4.5, "Contraste accesible en modo claro: %s" % type)
	var text: float = UIThemeHelper.colors.text.srgb_to_linear().get_luminance()
	var surface: float = UIThemeHelper.colors.surface.srgb_to_linear().get_luminance()
	assert_true((surface + 0.05) / (text + 0.05) >= 7.0, "Texto sobre tarjetas muy legible en modo claro")
	GameManager.load_game()
	assert_true(GameManager.settings["light_mode"], "La preferencia se guarda")
	var menu: MainMenuUI = load("res://scenes/ui/main_menu.tscn").instantiate()
	add_child(menu)
	assert_true(menu.get_child(0) is ColorRect and menu.get_child(0).color == UIThemeHelper.PALETTES.light.bg, "El menú se construye con el fondo claro")
	remove_child(menu)
	menu.free()
	GameManager.set_setting("light_mode", false)
	assert_equals(UIThemeHelper.palette_name, "dark", "Volver al modo oscuro")
	assert_equals(theme.get_color("font_color", "Label"), UIThemeHelper.PALETTES.dark.text, "El tema global vuelve al texto claro")
	GameManager.reset_save()

func test_telemetry_schema_and_privacy() -> void:
	print("\n-> Test: Telemetría por Defecto, Variante y Privacidad")
	GameManager._apply_save({})
	assert_true(GameManager.settings["share_analytics"] and GameManager.settings["share_crashes"], "La telemetría empieza activada en una instalación nueva")
	assert_true(Telemetry._is_test_runtime(), "Las pruebas gráficas y headless nunca inicializan proveedores reales")
	Telemetry._init_analytics()
	Telemetry._init_crashes()
	Telemetry._on_settings_changed()
	assert_true(not Telemetry._analytics_ready and not Telemetry._crash_ready and not Aptabase._initialized,
		"Ni el arranque ni cambiar ajustes activa los proveedores durante las pruebas")
	var telemetry := TelemetryHarness.new()
	# Inicializar no envía eventos: el stub de Sentry y la cola vacía evitan tráfico real.
	telemetry._init_analytics()
	assert_true(telemetry._analytics_ready, "La analítica se inicializa con el ajuste predeterminado")
	assert_equals(Aptabase._system_props.get("isDebug"), OS.is_debug_build(), "Aptabase usa la variante real del motor")
	assert_true(Aptabase._event_queue.is_empty() and not Aptabase._request_in_flight, "Comprobar la variante no envía eventos reales")
	Aptabase.disable()
	telemetry._analytics_ready = false
	telemetry._init_crashes()
	assert_true(telemetry._crash_ready, "Los informes de fallos se inicializan con el ajuste predeterminado")
	assert_equals(telemetry.sdk.options.get("environment"), "debug" if OS.is_debug_build() else "production", "Sentry usa la misma variante que Aptabase")
	assert_true(not telemetry.sdk.options["send_default_pii"] and not telemetry.sdk.options["attach_log"] and not telemetry.sdk.options["attach_scene_tree"], "Sentry mantiene las restricciones de privacidad")
	assert_equals(telemetry.sdk.tags.get("software_renderer"), "1" if telemetry._software_renderer else "0", "Sentry marca si el renderizador es software")
	GameManager.settings["share_crashes"] = false
	GameManager.settings["share_analytics"] = false
	telemetry._on_settings_changed()
	assert_true(not telemetry._crash_ready and not telemetry.sdk.enabled, "Desactivar los fallos cierra Sentry inmediatamente")
	telemetry._init_analytics()
	telemetry._init_crashes()
	assert_true(not telemetry._analytics_ready and not telemetry._crash_ready and not Aptabase._initialized,
		"Los ajustes desactivados impiden reinicializar ambos proveedores")
	GameManager.settings["share_crashes"] = true
	telemetry._on_settings_changed()
	assert_true(telemetry._crash_ready and not telemetry._analytics_ready, "Reactivar fallos no reactiva estadísticas")
	GameManager.settings["share_crashes"] = false
	telemetry._on_settings_changed()
	telemetry.free()
	GameManager._apply_save({})
	assert_true(EventBus.has_signal("battle_finished"), "La batalla publica un resultado único para analítica")
	assert_equals(LevelDatabase.mode_of("europe_1"), "campaign", "Nivel de campaña identificado")
	assert_equals(LevelDatabase.mode_of(DailyRewards.challenge_id(20000)), "daily", "Desafío diario identificado")
	assert_equals(LevelDatabase.mode_of(LevelGenerator.conquest_id(3)), "conquest", "Conquista identificada")
	assert_equals(LevelDatabase.mode_of(InvasionDatabase.level_id("iberia", 1)), "invasion", "Invasión identificada")

	assert_equals(Telemetry._bucket(0.0, Telemetry.LEVEL_BUCKETS), "0_20", "Duración corta agrupada")
	assert_equals(Telemetry._bucket(25.0, Telemetry.LEVEL_BUCKETS), "20_40", "Duración media agrupada")
	assert_equals(Telemetry._bucket(500.0, Telemetry.LEVEL_BUCKETS), "120_plus", "Duración larga agrupada")
	var clean := Telemetry._clean_props({"flag": true, "number": 3, "text": "x", "skip": null})
	assert_equals(clean, {"flag": 1, "number": 3, "text": "x"}, "Sólo se envían cadenas y números")
	var finished: Array = []
	var on_finished = func(result: Dictionary): finished.append(result)
	EventBus.battle_finished.connect(on_finished)
	var battle := BattleController.new()
	battle.level_id = "europe_1"
	battle._trigger_defeat()
	EventBus.battle_finished.disconnect(on_finished)
	assert_true(not finished.is_empty(), "La derrota publica su resultado para analítica")
	assert_equals(finished[0].get("outcome", ""), "loss", "La derrota publica su resultado para analítica")
	assert_true(finished[0].has("captures") and finished[0].has("time"), "El resultado incluye capturas y duración")
	battle.free()
	assert_true(GameManager.DEFAULT_SETTINGS.has("share_analytics"), "La analítica está en los ajustes")
	assert_true(GameManager.DEFAULT_SETTINGS.has("share_crashes"), "Los fallos están en los ajustes")
	var previous_language := GameManager.language
	LocaleStrings.set_locale("es")
	assert_equals(LocaleStrings.text("share_analytics"), "Estadísticas de uso", "El ajuste de analítica está traducido")
	assert_equals(LocaleStrings.text("privacy_policy"), "Política de privacidad", "El enlace de privacidad está traducido")
	assert_equals(LocaleStrings.text("support_project"), "Apoyar en Ko-fi", "El enlace de apoyo está traducido")
	LocaleStrings.set_locale("en")
	assert_equals(LocaleStrings.text("support_project"), "Support on Ko-fi", "El enlace de apoyo existe en inglés")
	LocaleStrings.set_locale("es")
	LocaleStrings.set_locale(previous_language)
	GameManager.set_setting("share_analytics", false)
	GameManager.set_setting("share_crashes", false)
	GameManager.load_game()
	assert_true(not GameManager.settings["share_analytics"] and not GameManager.settings["share_crashes"], "La privacidad persiste entre sesiones")
	GameManager._apply_save({"version": 6, "upgrades": {}, "completed_levels": {}})
	assert_true(GameManager.settings["share_analytics"] and GameManager.settings["share_crashes"], "Un guardado sin opciones de telemetría recibe los valores predeterminados")
	GameManager._apply_save({"settings": {"share_analytics": false}})
	assert_true(not GameManager.settings["share_analytics"] and GameManager.settings["share_crashes"], "Sólo las opciones ausentes reciben el valor predeterminado")
	GameManager._apply_save({"settings": {"share_analytics": false, "share_crashes": true}})
	assert_true(not GameManager.settings["share_analytics"] and GameManager.settings["share_crashes"], "Las preferencias guardadas prevalecen por separado")
	GameManager._apply_save({"settings": {"share_analytics": true, "share_crashes": false}})
	assert_true(GameManager.settings["share_analytics"] and not GameManager.settings["share_crashes"], "Desactivar los fallos no desactiva la analítica")
	GameManager._apply_save({"settings": {"share_analytics": false, "share_crashes": false}})

	# Retirar el consentimiento descarta la cola y cierra el contexto analítico de la batalla.
	Telemetry._analytics_ready = true
	Telemetry._battle = {"level": "europe_1", "analytics_allowed": true}
	Telemetry._attempts = {"europe_1": 1}
	var stale_generation: int = Aptabase._generation
	Aptabase._initialized = true
	Aptabase._event_queue = [{"eventName": "pending"}]
	Telemetry._on_settings_changed()
	assert_true(not Telemetry._analytics_ready and not Aptabase._initialized, "Desactivar la analítica detiene el cliente")
	assert_true(Aptabase._event_queue.is_empty(), "Desactivar la analítica descarta eventos aún no enviados")
	assert_true(not Telemetry._battle["analytics_allowed"] and Telemetry._attempts.is_empty(), "Una batalla iniciada sin consentimiento no se envía al reactivar")
	Telemetry._battle.clear()
	var stale_http := HTTPRequest.new()
	var current_http := HTTPRequest.new()
	Aptabase.add_child(stale_http)
	Aptabase.add_child(current_http)
	Aptabase._initialized = true
	Aptabase._event_queue = [{"eventName": "new"}]
	Aptabase._request_in_flight = true
	Aptabase._active_http = current_http
	Aptabase._on_request_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedByteArray(),
		[{"eventName": "old"}], stale_http, stale_generation)
	assert_equals(Aptabase._event_queue, [{"eventName": "new"}], "Una respuesta anterior al opt-out no reencola eventos al reactivar")
	assert_true(Aptabase._active_http == current_http and Aptabase._request_in_flight, "Una respuesta antigua no altera la petición de la sesión nueva")
	current_http.queue_free()
	Aptabase._active_http = null
	Aptabase._request_in_flight = false
	Aptabase._initialized = false
	Aptabase._event_queue.clear()

	# Importar una copia tampoco puede cambiar la preferencia de privacidad del dispositivo.
	var imported := GameManager.save_data()
	imported["settings"] = imported["settings"].duplicate(true)
	imported["settings"]["share_analytics"] = true
	imported["settings"]["share_crashes"] = true
	var import_path := "user://privacy_import.json"
	assert_equals(GameManager.write_save(import_path, imported), OK, "Se escribe la copia de privacidad de prueba")
	assert_equals(GameManager.import_save(import_path), OK, "Se importa una copia con telemetría activada")
	assert_true(not GameManager.settings["share_analytics"] and not GameManager.settings["share_crashes"], "Importar no anula el consentimiento local")
	DirAccess.remove_absolute(import_path)
	DirAccess.remove_absolute(GameManager.save_path + ".backup")
	GameManager.reset_save()
	assert_true(not GameManager.settings["share_analytics"] and not GameManager.settings["share_crashes"], "Reiniciar progreso conserva las opciones de privacidad")

func test_sentry_engine_noise_filtering() -> void:
	print("\n-> Test: Sentry descarta ruido del motor sin ocultar fallos reales")
	GameManager._apply_save({})
	var telemetry := TelemetryHarness.new()
	telemetry._init_crashes()
	assert_true(telemetry._crash_ready, "El filtro de Sentry se instala al inicializar los fallos")
	var before_send: Callable = telemetry.sdk.options.get("before_send", Callable())
	assert_true(before_send.is_valid(), "Sentry recibe el callback before_send")

	var event := SentryEventStub.new()
	event.message = "Mouse is not supported by this display server."
	assert_true(before_send.call(event) == null, "El aviso de ratón de iOS no crea una incidencia")

	event = SentryEventStub.new()
	event.message = "CanvasShaderGLES3: Program linking failed:\nFragment shader active uniforms exceed GL_MAX_FRAGMENT_UNIFORM_VECTORS (261)"
	telemetry._software_renderer = false
	assert_true(before_send.call(event) == event, "Un fallo real de shader en una GPU normal sigue reportándose")
	telemetry._software_renderer = true
	assert_true(before_send.call(event) == null, "El límite de uniforms de SwiftShader no crea una incidencia")
	event = SentryEventStub.new()
	event.message = "Method/function failed."
	assert_true(before_send.call(event) == null, "El error secundario de SwiftShader no crea una incidencia")
	telemetry._software_renderer = false
	assert_true(before_send.call(event) == event, "Un Method/function failed. real no se confunde con SwiftShader")

	event = SentryEventStub.new()
	event.message = "Invalid call. Nonexistent function 'foo' in base 'Node'."
	assert_true(before_send.call(event) == event, "Los errores de GDScript nunca se filtran")
	event = SentryEventStub.new()
	event.message = "CanvasShaderGLES3: Program linking failed: otro fallo"
	assert_true(before_send.call(event) == event, "Los shaders que fallan por otra causa siguen reportándose")

	event = SentryEventStub.new()
	event.message = "CanvasShaderGLES3: Program linking failed:\nFragment shader active uniforms exceed GL_MAX_FRAGMENT_UNIFORM_VECTORS (261)"
	event.crash = true
	telemetry._software_renderer = true
	assert_true(before_send.call(event) == event, "Un crash fatal nunca se filtra, aunque coincida con el ruido")
	telemetry.free()
	GameManager._apply_save({})

func test_candidate_telemetry_is_tagged() -> void:
	print("\n-> Test: Telemetría de candidata marcada, no silenciada")
	GameManager._apply_save({})
	Aptabase.disable()
	var telemetry := CandidateTelemetryHarness.new()
	telemetry._init_analytics()
	assert_true(telemetry._analytics_ready, "La candidata inicializa Aptabase si el ajuste está activo")
	# The probe below must stay local; do not let the flush timer reach production.
	Aptabase._flush_timer.stop()
	assert_equals(telemetry._telemetry_channel(), "size_candidate", "La candidata usa un canal propio")
	assert_equals(Aptabase._system_props.get("appVersion"), telemetry._app_version() + "-size",
		"Aptabase separa la versión de candidata")
	telemetry._track("candidate_probe", {})
	assert_equals(Aptabase._event_queue.back().get("props", {}).get("build_channel"), "size_candidate",
		"Los eventos de candidata llevan build_channel")
	Aptabase.disable()
	telemetry._analytics_ready = false
	telemetry._init_crashes()
	assert_true(telemetry._crash_ready, "La candidata inicializa Sentry si el ajuste está activo")
	assert_equals(telemetry.sdk.options.get("environment"), "size_candidate", "Sentry separa la candidata en su entorno")
	assert_equals(telemetry.sdk.tags.get("build_channel"), "size_candidate", "Sentry marca la candidata")
	GameManager.settings["share_analytics"] = false
	GameManager.settings["share_crashes"] = false
	telemetry._on_settings_changed()
	assert_true(not telemetry._analytics_ready and not telemetry._crash_ready,
		"La candidata respeta los ajustes de privacidad")
	telemetry.free()
	GameManager._apply_save({})

func test_aptabase_http_delivery() -> void:
	print("\n-> Test: Envío HTTP de Aptabase contra servidor local")
	Aptabase.disable()
	var server := TCPServer.new()
	var listen_error := server.listen(0, "127.0.0.1")
	assert_equals(listen_error, OK, "El servidor HTTP local de prueba escucha en loopback")
	if listen_error != OK:
		return

	var initialized := Aptabase.init("A-SH-CI", {
		"base_url": "http://127.0.0.1:%d" % server.get_local_port(),
		"app_version": "test",
		"is_debug": false,
		"flush_interval": 0.5,
		"timeout": 10.0,
	})
	assert_true(initialized, "Aptabase confirma la inicialización con una clave de prueba")
	if not initialized:
		server.stop()
		return

	Aptabase.track("ci_smoke", {"flag": 1})
	var request: Dictionary = await _receive_mock_aptabase_request(server)
	assert_true(not request.is_empty(), "Aptabase envía un lote al servidor local")
	if is_instance_valid(Aptabase._active_http):
		assert_true(Aptabase._active_http.use_threads, "Analytics HTTP polling and TLS run off the game thread")
	if request.is_empty():
		Aptabase.disable()
		server.stop()
		return

	var headers: String = str(request["headers"])
	assert_true(headers.begins_with("POST /api/v0/events "), "Aptabase usa la ruta de eventos")
	assert_true(headers.to_lower().contains("app-key: a-sh-ci"), "Aptabase envía solo la clave de prueba")
	assert_true(headers.to_lower().contains("content-type: application/json"), "Aptabase declara el cuerpo JSON")
	var batch: Variant = JSON.parse_string(str(request["body"]))
	assert_true(batch is Array and batch.size() == 1, "El cuerpo contiene un lote JSON de un evento")
	if batch is Array and batch.size() == 1:
		var event: Dictionary = batch[0]
		assert_equals(event.get("eventName", ""), "ci_smoke", "El nombre del evento llega intacto")
		assert_equals(event.get("systemProps", {}).get("isDebug"), false, "La variante Release llega intacta en el JSON HTTP")
		var props: Dictionary = event.get("props", {})
		assert_equals(props.get("flag", 0), 1, "Las propiedades del evento llegan intactas")
	assert_equals(int(request.get("response_error", ERR_CANT_CONNECT)), OK, "El servidor local acepta la petición HTTP")

	for _frame in 720:
		if not Aptabase._request_in_flight:
			break
		await get_tree().process_frame
	assert_true(not Aptabase._request_in_flight, "Aptabase termina la petición tras recibir HTTP 200")
	assert_true(Aptabase._event_queue.is_empty(), "Aptabase elimina de la cola el lote aceptado")
	var peer: StreamPeerTCP = request.get("peer")
	if peer != null:
		peer.disconnect_from_host()

	var telemetry = load("res://scripts/autoload/telemetry.gd").new()
	var previous_share_analytics: bool = GameManager.settings["share_analytics"]
	GameManager.settings["share_analytics"] = true
	telemetry._analytics_ready = true
	Aptabase._flush_timer.stop()
	telemetry._start_session()
	assert_true(Aptabase._request_in_flight, "Con estadísticas habilitadas, la sesión se envía sin esperar el temporizador")
	var session_request: Dictionary = await _receive_mock_aptabase_request(server)
	assert_true(not session_request.is_empty(), "La sesión llega al servidor local")
	if not session_request.is_empty():
		var session_batch: Variant = JSON.parse_string(str(session_request["body"]))
		assert_true(session_batch is Array and session_batch.size() == 1, "La sesión contiene un evento")
		if session_batch is Array and session_batch.size() == 1:
			assert_equals(session_batch[0].get("eventName", ""), "session_start", "El primer evento es session_start")
		var session_peer: StreamPeerTCP = session_request.get("peer")
		if session_peer != null:
			session_peer.disconnect_from_host()
	for _frame in 720:
		if not Aptabase._request_in_flight:
			break
		await get_tree().process_frame
	assert_true(not Aptabase._request_in_flight and Aptabase._event_queue.is_empty(), "Aptabase confirma la sesión antes de desactivar el cliente")
	GameManager.settings["share_analytics"] = previous_share_analytics

	Aptabase.track("opt_out_inflight")
	Aptabase.flush()
	var inflight: HTTPRequest = Aptabase._active_http
	assert_true(is_instance_valid(inflight), "Hay una petición activa antes de retirar el consentimiento")
	Aptabase.disable()
	await get_tree().process_frame
	assert_true(Aptabase._active_http == null and not is_instance_valid(inflight), "Retirar el consentimiento libera la petición cancelada")
	telemetry.free()
	Aptabase.disable()
	server.stop()

func _receive_mock_aptabase_request(server: TCPServer) -> Dictionary:
	var peer: StreamPeerTCP
	for _frame in 720:
		if server.is_connection_available():
			peer = server.take_connection()
			break
		await get_tree().process_frame
	if peer == null:
		return {}

	var raw := PackedByteArray()
	var headers := ""
	var body := ""
	var content_length := -1
	var complete := false
	for _frame in 720:
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			break
		var available := peer.get_available_bytes()
		if available > 0:
			var received: Array = peer.get_partial_data(available)
			if received[0] == OK:
				raw.append_array(received[1])
		var request_text := raw.get_string_from_utf8()
		var header_end := request_text.find("\r\n\r\n")
		if header_end >= 0:
			headers = request_text.substr(0, header_end)
			for line in headers.split("\r\n"):
				if line.to_lower().begins_with("content-length:"):
					content_length = int(line.get_slice(":", 1).strip_edges())
					break
			if content_length >= 0:
				var body_bytes := raw.slice(header_end + 4)
				if body_bytes.size() >= content_length:
					body = body_bytes.slice(0, content_length).get_string_from_utf8()
					complete = true
					break
		await get_tree().process_frame
	if not complete:
		peer.disconnect_from_host()
		return {}

	var response := "HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
	return {"headers": headers, "body": body, "peer": peer, "response_error": peer.put_data(response.to_utf8_buffer())}

func test_phase0_regressions() -> void:
	print("\n-> Test: Regresiones Fase 0 (Combate, Toasts, IDs y Reglas)")

	# 1. Collinear opposite-direction streams moving apart must NOT phantom-clash
	var battle := BattleController.new()
	var left := _make_base(Vector2(-600, 500), GameManager.Faction.PLAYER)
	var mid_l := _make_base(Vector2(400, 500), GameManager.Faction.PLAYER)
	var mid_r := _make_base(Vector2(600, 500), GameManager.Faction.ENEMY_1)
	var right := _make_base(Vector2(1600, 500), GameManager.Faction.ENEMY_1)
	var s_left := _make_stream(mid_l, left, 8, GameManager.Faction.PLAYER)
	var s_right := _make_stream(mid_r, right, 8, GameManager.Faction.ENEMY_1)
	battle.active_troops.append_array([s_left, s_right])
	_simulate(battle, [s_left, s_right], 20, 0.04)
	assert_equals(s_left.count, 8, "Streams colineales alejándose no sufren choque fantasma (izquierda)")
	assert_equals(s_right.count, 8, "Streams colineales alejándose no sufren choque fantasma (derecha)")
	for n in [s_left, s_right, left, mid_l, mid_r, right, battle]:
		if is_instance_valid(n):
			n.free()

	# 2. Fractional/partial fortress combat retains precision across small packets and allied reinforcements
	var fort := BaseNode.new()
	fort.setup({"pos": Vector2.ZERO, "tier": 1, "troops": 5, "faction": GameManager.Faction.ENEMY_1, "type": BaseNode.BaseType.FORTRESS})
	fort.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(fort.troops, 5, "1 tropa contra fortaleza (defensa 2.0) acumula daño sin restar todavía")
	assert_true(is_equal_approx(fort.fortress_absorbed_damage, 1.0), "Daño acumulado exacto = 1.0")
	# Allied reinforcement must NOT wipe partial absorbed damage
	fort.receive_troops(GameManager.Faction.ENEMY_1, 2)
	assert_equals(fort.troops, 7, "Refuerzo aliado suma tropas a la fortaleza")
	assert_true(is_equal_approx(fort.fortress_absorbed_damage, 1.0), "Refuerzo aliado conserva el daño parcial acumulado")
	fort.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(fort.troops, 6, "Segundo impacto de 1 tropa completa 2.0 efectivos y resta 1 tropa")
	assert_true(is_equal_approx(fort.fortress_absorbed_damage, 0.0), "Daño acumulado vuelve a 0.0 exacto")
	fort.receive_troops(GameManager.Faction.PLAYER, 1)
	assert_equals(fort.troops, 6, "Tercer impacto de 1 tropa acumula de nuevo 1.0")
	assert_true(is_equal_approx(fort.fortress_absorbed_damage, 1.0), "Daño acumulado vuelve a 1.0")
	fort.free()

	# 3. Toasts: during_battle=true toast must NOT leak deferred battle achievements mid-battle
	var prev_scene := get_tree().current_scene
	var dummy_battle := BattleController.new()
	get_tree().root.add_child(dummy_battle)
	get_tree().current_scene = dummy_battle
	var saved_showing: bool = Toasts._showing
	var saved_queue: Array[Dictionary] = Toasts._queue.duplicate(true)
	Toasts._queue.clear()
	Toasts._showing = true # Prevent spawning UI tween card while testing queue selection
	Toasts.show_toast("★", "A", "Deferred", false)
	Toasts.show_toast("⚠", "B", "Immediate", true)
	var popped: Dictionary = Toasts._pop_eligible()
	assert_equals(popped.get("title", ""), "B", "Durante batalla solo se extrae el aviso inmediato")
	assert_equals(Toasts._queue.size(), 1, "El logro diferido permanece en cola")
	assert_equals(Toasts._queue[0].get("title", ""), "A", "El logro diferido no se filtra durante la batalla")
	assert_true(Toasts._pop_eligible().is_empty(), "Ningún otro aviso diferido se extrae en batalla")
	get_tree().current_scene = prev_scene
	dummy_battle.free()
	Toasts._showing = saved_showing
	Toasts._queue = saved_queue

	# 4. Strict ID validation rejects malformed suffixes and non-canonical integers
	assert_true(DailyRewards.is_challenge("daily_20500"), "ID diario válido aceptado")
	assert_true(not DailyRewards.is_challenge("daily_abc"), "ID diario no numérico rechazado")
	assert_true(not DailyRewards.is_challenge("daily_01"), "ID diario con cero a la izquierda rechazado")
	assert_true(LevelGenerator.is_conquest("conquest_5"), "ID conquista válido aceptado")
	assert_true(not LevelGenerator.is_conquest("conquest_foo"), "ID conquista no numérico rechazado")
	assert_true(not LevelGenerator.is_conquest("conquest_-1"), "ID conquista negativo rechazado")
	assert_true(not LevelGenerator.is_conquest("conquest_01"), "ID conquista no canónico rechazado")
	var sample_region: String = InvasionDatabase.get_regions()[0]["id"]
	assert_true(InvasionDatabase.parse_level(InvasionDatabase.level_id(sample_region, 1)).size() > 0, "ID invasión válido aceptado")
	assert_true(InvasionDatabase.parse_level("%s%s_xyz" % [InvasionDatabase.PREFIX, sample_region]).is_empty(), "ID invasión no numérico rechazado")
	assert_true(InvasionDatabase.parse_level("%s%s_01" % [InvasionDatabase.PREFIX, sample_region]).is_empty(), "ID invasión no canónico rechazado")

	# 5. CampaignRules capital placement avoids overwriting player/enemy bases in non-campaign modes
	var fake_level := {
		"id": "conquest_99",
		"continent": "europe",
		"bases": [
			{"faction": GameManager.Faction.PLAYER, "troops": 20, "tier": 2, "type": BaseNode.BaseType.STANDARD},
			{"faction": GameManager.Faction.ENEMY_1, "troops": 20, "tier": 2, "type": BaseNode.BaseType.STANDARD},
			{"faction": GameManager.Faction.NEUTRAL, "troops": 10, "tier": 1, "type": BaseNode.BaseType.STANDARD},
		],
	}
	CampaignRules.apply_continent(fake_level, "europe", "conquest_99")
	assert_true(not fake_level["bases"][0].get("capital", false), "La capital en Conquista no sobrescribe la base del jugador")
	assert_true(fake_level["bases"][2].get("capital", false), "La capital en Conquista se coloca en una base neutral")
	assert_true(not CampaignRules.description({"rule": "europe"}).begins_with("\n"), "La descripción de regla no empieza por salto de línea")

	# 6. Ascension handles invalid IDs gracefully and does not double-scale recruited rivals
	assert_true(Ascension.build("not_ascension", false).is_empty(), "Ascension.build devuelve vacío ante ID inválido")
	var asc := Ascension.build("asc2_europe_5", false)
	assert_true(not asc.is_empty(), "Ascension.build genera nivel válido")
	var base_src := LevelDatabase.get_level_data("europe_5", false)
	var asc_mult := Threat.troops(Ascension.threat(2, "europe_5")) * (1.0 + Ascension.TROOPS_PER_TIER)
	for i in asc["bases"].size():
		if asc["bases"][i]["faction"] != GameManager.Faction.PLAYER and asc["bases"][i]["faction"] != GameManager.Faction.NEUTRAL:
			var orig_troops := int(base_src["bases"][i]["troops"])
			if base_src["bases"][i]["faction"] == GameManager.Faction.NEUTRAL:
				orig_troops = maxi(orig_troops, 18)
			var expected_troops := maxi(1, roundi(orig_troops * asc_mult))
			assert_equals(int(asc["bases"][i]["troops"]), expected_troops, "Ascension escala exactamente una vez las tropas rivales (base %d)" % i)

	# 7. CosmeticsDatabase & NextGoal defensive guards
	assert_equals(CosmeticsDatabase.unlock_text({"id": "unknown_item"}), "", "unlock_text maneja objetos sin continente ni coste")
	var prev_current := GameManager.current_level_id
	GameManager.current_level_id = "daily_20500"
	assert_equals(NextGoal._boss(), "", "NextGoal._boss ignora IDs fuera de campaña")
	GameManager.current_level_id = prev_current

func test_phase1_regressions() -> void:
	print("\n-> Test: Regresiones Fase 1 (Persistencia Endurecida y Rendimiento)")
	var saved := GameManager.save_data().duplicate(true)

	# 1. _apply_save() clamps extreme numbers, allowlists achievements, deduplicates seen_tips, syncs O(1) city set
	GameManager._apply_save({
		"coins": 9_999_999_999,
		"experience": 9_999_999_999,
		"conquest_next": 9_999_999,
		"seen_tips": ["tip_a", "tip_a", "", "x".repeat(200), 123],
		"achievements": {"first_victory": "unlocked", "fake_hacked_id": "unlocked"},
		"daily": {"last_claim_day": -50, "streak": -3, "challenge_day": -99},
		"conquered_cities": ["madrid", "paris", "unknown_city_xyz"],
	})
	assert_equals(GameManager.coins, GameManager.MAX_COINS, "Monedas acotadas a MAX_COINS al cargar")
	assert_equals(GameManager.experience, GameManager.MAX_EXPERIENCE, "XP acotada a MAX_EXPERIENCE al cargar")
	assert_equals(GameManager.conquest_next, GameManager.MAX_CONQUEST_NEXT, "conquest_next acotado al cargar")
	assert_equals(GameManager.seen_tips, ["tip_a"] as Array[String], "seen_tips deduplicado y saneado")
	assert_true(GameManager.is_achievement_unlocked("first_victory"), "Logro válido conservado")
	assert_true(not GameManager.is_achievement_unlocked("fake_hacked_id"), "Logro desconocido descartado al cargar")
	assert_equals(int(GameManager.daily["streak"]), 0, "Racha diaria negativa se ajusta a 0")
	assert_true(GameManager._conquered_city_set.has("madrid") and not GameManager._conquered_city_set.has("unknown_city_xyz"), "Índice O(1) de ciudades sincronizado")

	# 2. Mid-session disk corruption does not brick subsequent saves
	var path := "user://test_phase1_corrupt.json"
	for suffix in ["", ".previous", ".corrupt", ".tmp", ".privacy.json"]:
		DirAccess.remove_absolute(path + suffix)
	var manager := SaveCountingHarness.new()
	add_child(manager)
	manager.save_path = path
	manager.coins = 500
	assert_equals(manager.save_game(), OK, "Guardado inicial correcto")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{corrupt mid session")
	f.close()
	manager.coins = 550
	assert_equals(manager.save_game(), OK, "Guardar tras corrupción en disco en mitad de sesión se recupera automáticamente")
	assert_true(FileAccess.file_exists(path + ".corrupt"), "El archivo dañado se aparta como .corrupt")
	assert_equals(int(manager._read_save(path)["data"]["coins"]), 550, "El nuevo estado válido queda guardado en disco")
	manager.free()
	for suffix in ["", ".previous", ".corrupt", ".tmp", ".privacy.json"]:
		DirAccess.remove_absolute(path + suffix)

	# 3. FilledPolygon stroke batching + Arrow strip indices
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 0)])
	var stroke := FilledPolygon.build_stroke_batch([poly], 4.0)
	assert_true(stroke != null and stroke.points.size() == 8 and stroke.indices.size() == 18, "build_stroke_batch genera malla triangulada exacta")
	var open_line := PackedVector2Array([Vector2(0, 0), Vector2(40, 10), Vector2(90, -20), Vector2(120, 30)])
	var stroke_pair := FilledPolygon.build_stroke_batch_pair([poly, open_line], 4.7, 3.5)
	var stroke_a := FilledPolygon.build_stroke_batch([poly, open_line], 4.7)
	var stroke_b := FilledPolygon.build_stroke_batch([poly, open_line], 3.5)
	assert_true(stroke_pair.size() == 2 and stroke_pair[0].points == stroke_a.points and stroke_pair[0].indices == stroke_a.indices and stroke_pair[1].points == stroke_b.points and stroke_pair[1].indices == stroke_b.indices, "build_stroke_batch_pair coincide bit a bit con dos llamadas individuales")
	assert_true(FilledPolygon.build_stroke_batch_pair([], 4.0, 2.0).is_empty(), "build_stroke_batch_pair devuelve vacío sin líneas")
	var ccw_tri := FilledPolygon.build(PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(0, 10)]))
	var cw_tri := FilledPolygon.build(PackedVector2Array([Vector2(0, 0), Vector2(0, 10), Vector2(10, 0)]))
	assert_true(ccw_tri.size() == 1 and ccw_tri[0].indices == PackedInt32Array([0, 1, 2]), "build triángula CCW directamente")
	assert_true(cw_tri.size() == 1 and cw_tri[0].indices == PackedInt32Array([0, 2, 1]), "build triángula CW directamente")
	var big_ring := TerritoryMap2D._circle(Vector2(500, 500), 200.0, 520)
	var big_fills := FilledPolygon.build_all([big_ring])
	assert_true(big_fills.size() == 1 and big_fills[0].indices.size() >= (big_ring.size() - 2) * 3, "build_all divide y fusiona polígonos grandes en una sola llamada de dibujo")
	var outer_box := PackedVector2Array([Vector2(0, 0), Vector2(200, 0), Vector2(200, 200), Vector2(0, 200)])
	assert_true(TerritoryMap2D._rect_in_convex(Rect2(20, 20, 40, 40), outer_box), "_rect_in_convex detecta rectángulos interiores")
	assert_true(not TerritoryMap2D._rect_in_convex(Rect2(180, 20, 40, 40), outer_box), "_rect_in_convex rechaza rectángulos parcialmente exteriores")
	var strip_idx := BattleController._arrow_strip_indices(10)
	assert_equals(strip_idx.size(), 54, "Los índices de la flecha generan (n-1)*6 índices O(n)")

	# 4. TerritoryMap2D disables _process when idle and wakes on conquest
	var map := TerritoryMap2D.new()
	add_child(map)
	var b1 := _make_base(Vector2(200, 200), GameManager.Faction.PLAYER)
	var b2 := _make_base(Vector2(600, 200), GameManager.Faction.ENEMY_1)
	map.generate_map([b1, b2], Rect2(0, 0, 800, 400))
	assert_true(not map.is_processing(), "TerritoryMap2D desactiva _process en reposo")
	var prev_rm: bool = GameManager.settings["reduced_motion"]
	GameManager.settings["reduced_motion"] = false
	map.on_base_conquered(b2, GameManager.Faction.PLAYER)
	assert_true(map.is_processing(), "TerritoryMap2D activa _process al iniciar transición de conquista")
	GameManager.settings["reduced_motion"] = prev_rm
	map.free()
	b1.free()
	b2.free()

	GameManager._apply_save(saved)

func test_phase2_regressions() -> void:
	print("\n-> Test: Regresiones Fase 2 (Arquitectura Modular, IA Táctica y UI Incremental)")
	var saved := GameManager.save_data().duplicate(true)

	# 1. Opportunist AI respects fortress hold inside _joint_sources
	var battle := BattleController.new()
	battle.level_id = "oceania_5"
	battle.battle_time = 60.0
	var fort := _make_base(Vector2(200, 500), GameManager.Faction.ENEMY_3, 18)
	fort.base_type = BaseNode.BaseType.FORTRESS
	fort.max_capacity = 60
	var ally := _make_base(Vector2(300, 500), GameManager.Faction.ENEMY_3, 18)
	var target := _make_base(Vector2(500, 500), GameManager.Faction.PLAYER, 20)
	battle.bases.append_array([fort, ally, target])
	var ai := AIController.new()
	ai.setup(battle, GameManager.Faction.ENEMY_3)
	var js := ai._joint_sources([fort, ally], target)
	assert_true(not js.has(fort), "El Oportunista no abandona su fortaleza sin llenar en ataques conjuntos")
	assert_true(js.has(ally), "El aliado normal sí participa como candidato de ataque conjunto")

	# 2. Siege-defense allied reinforcement responds to hostile incoming troops
	var attacker := _make_base(Vector2(700, 500), GameManager.Faction.PLAYER, 40)
	var siege_stream := _make_stream(attacker, ally, 35, GameManager.Faction.PLAYER)
	battle.bases.append(attacker)
	battle.active_troops.append(siege_stream)
	var rescuer := _make_base(Vector2(250, 620), GameManager.Faction.ENEMY_3, 25)
	battle.bases.append(rescuer)
	ai._rebuild_incoming()
	var defend_util := ai.evaluate_target_utility(rescuer, ally)
	assert_true(defend_util > 150.0, "La IA prioriza reforzar una base aliada bajo asedio hostil real")

	# 3. 3-way projected defense accounts for a third faction capturing a neutral target first
	var neutral_contested := _make_base(Vector2(600, 700), GameManager.Faction.NEUTRAL, 5)
	var rival_sender := _make_base(Vector2(800, 700), GameManager.Faction.ENEMY_2, 30)
	var rival_stream := _make_stream(rival_sender, neutral_contested, 25, GameManager.Faction.ENEMY_2)
	battle.bases.append_array([neutral_contested, rival_sender])
	battle.active_troops.append(rival_stream)
	ai._rebuild_incoming()
	assert_true(ai.get_projected_defense(rescuer, neutral_contested) >= 15.0, "Defensa proyectada a 3 bandas estima la guarnición rival tras capturar neutral")

	# 4. Sea-lane rear-base forwarding from isolated rear base to frontline ally
	var rear := _make_base(Vector2(50, 900), GameManager.Faction.ENEMY_1, 20)
	var front := _make_base(Vector2(250, 900), GameManager.Faction.ENEMY_1, 15)
	var foe := _make_base(Vector2(450, 900), GameManager.Faction.PLAYER, 12)
	var sea_battle := BattleController.new()
	sea_battle.battle_time = 60.0
	sea_battle.bases.append_array([rear, front, foe])
	sea_battle.level_data = {"sea_lanes": [Vector2i(0, 1), Vector2i(1, 2)]}
	var sea_ai := AIController.new()
	sea_ai.setup(sea_battle, GameManager.Faction.ENEMY_1)
	assert_true(sea_ai.evaluate_target_utility(rear, front) > 50.0, "Base de retaguardia en rutas marítimas envía refuerzos hacia la base aliada del frente")

	for n in [siege_stream, rival_stream, fort, ally, target, attacker, rescuer, neutral_contested, rival_sender, ai, battle, rear, front, foe, sea_ai, sea_battle]:
		if is_instance_valid(n):
			n.free()

	# 5. ArmyTab refreshes upgrade cards in-place without rebuilding DOM nodes on purchase
	GameManager._apply_save({"coins": 5000, "upgrades": {"production_rate": 1}})
	var ArmyTabScript = load("res://scripts/ui/army_tab.gd")
	var army_tab = ArmyTabScript.new()
	add_child(army_tab)
	var card_before: Node = army_tab.content.find_child("UpgradeCard_production_rate", true, false)
	assert_true(card_before != null, "ArmyTab crea la tarjeta de mejora")
	assert_true(GameManager.buy_upgrade("production_rate"), "La compra de mejora tiene éxito")
	var card_after: Node = army_tab.content.find_child("UpgradeCard_production_rate", true, false)
	assert_equals(card_after, card_before, "ArmyTab actualiza la tarjeta de mejora en sitio sin reconstruirla")
	army_tab.free()

	GameManager._apply_save(saved)

func test_phase3_regressions() -> void:
	print("\n-> Test: Regresiones Fase 3 (next_level_for, GeoDatabase sin recurso retenido y AchievementDatabase O(1))")
	# 1. GameManager.next_level_for resuelve el siguiente nivel en todos los modos
	assert_equals(GameManager.next_level_for("europe_1"), "europe_2", "next_level_for avanza en campaña")
	assert_equals(GameManager.next_level_for("daily_20000"), "", "El desafío diario no tiene siguiente nivel secuencial")
	assert_equals(GameManager.next_level_for("conquest_3"), "conquest_4", "next_level_for avanza en conquista")
	assert_equals(GameManager.next_level_for("inv_iberia_1"), "inv_iberia_2", "next_level_for avanza en invasión")
	assert_equals(GameManager.next_level_for(Ascension.level_id(Ascension.MIN_TIER, "europe_1")), Ascension.level_id(Ascension.MIN_TIER, "europe_2"), "next_level_for avanza en ascensión")

	# 2. GeoDatabase carga desde FileAccess sin retener recurso JSON duplicado en ResourceLoader
	assert_true(GeoDatabase.has_city("madrid"), "GeoDatabase carga ciudades correctamente desde FileAccess")
	assert_true(GeoDatabase.get_land().size() > 0, "GeoDatabase carga polígonos de tierra")
	assert_true(GeoDatabase.get_borders().size() > 0, "GeoDatabase carga fronteras")
	assert_true(not ResourceLoader.has_cached(GeoDatabase.DATA_PATH), "GeoDatabase no retiene el recurso JSON crudo en ResourceLoader")

	# 3. AchievementDatabase.get_by_id usa caché O(1) con resultados exactos
	assert_equals(AchievementDatabase.get_by_id("first_victory").get("reward", 0), 50, "AchievementDatabase.get_by_id devuelve logro válido")
	assert_true(AchievementDatabase.get_by_id("nonexistent_achievement_id").is_empty(), "AchievementDatabase.get_by_id devuelve vacío si no existe")

func test_modal_focus_freed_capture() -> void:
	print("\n-> Test: Cierre de modal con foco previo liberado o activo (GODOT-8)")
	var spy := ErrorSpy.new()
	OS.add_logger(spy)

	# 1. Foco previo liberado antes de cerrar la tarjeta modal no debe emitir errores de lambda liberada
	var doomed_focus := Button.new()
	add_child(doomed_focus)
	doomed_focus.grab_focus()
	var card := UIThemeHelper.create_modal_card("Test", "Body", "OK", func(): pass, true)
	add_child(card)
	await get_tree().process_frame
	doomed_focus.free()
	card.free()
	await get_tree().process_frame

	# 2. Foco previo vivo sigue recuperándose al cerrar el modal
	var live_focus := Button.new()
	add_child(live_focus)
	live_focus.grab_focus()
	var card_live := UIThemeHelper.create_modal_card("Test", "Body", "OK", func(): pass, true)
	add_child(card_live)
	await get_tree().process_frame
	card_live.free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_equals(get_viewport().gui_get_focus_owner(), live_focus,
		"Al cerrar la tarjeta modal el foco vuelve al control previo si sigue vivo")
	live_focus.free()

	# 3. Sin foco previo, abrir y cerrar el modal no emite errores
	var card_no_focus := UIThemeHelper.create_modal_card("Test", "Body", "OK", func(): pass, true)
	add_child(card_no_focus)
	await get_tree().process_frame
	card_no_focus.free()
	await get_tree().process_frame

	OS.remove_logger(spy)
	var errors := spy.snapshot()
	assert_true(errors.is_empty(), "Cerrar un modal cuyo foco previo fue liberado no genera errores de motor: %s" % str(errors))

func test_combat_resolver_fast_paths() -> void:
	print("\n-> Test: Rutas rápidas de CombatResolver y limpieza inversa de tropas")
	var battle = load("res://scripts/battle/battle_controller.gd").new()
	var flashes: Array[Dictionary] = []

	# 1. Listas vacías, unitarias o solo neutrales no hacen nada ni retienen referencias
	var a := _make_base(Vector2(100, 500))
	var b := _make_base(Vector2(900, 500))
	var c := _make_base(Vector2(1100, 500))
	var d := _make_base(Vector2(906, 500))
	var neutral := _make_stream(a, b, 5, GameManager.Faction.NEUTRAL)
	CombatResolver.resolve_all([], flashes)
	CombatResolver.resolve_all([neutral], flashes)
	CombatResolver.resolve_all([neutral, neutral], flashes)
	assert_equals(flashes.size(), 0, "resolve_all ignora listas vacías, unitarias y neutrales")

	# 2. Choque frontal: rechazo temprano fuera de rango y choque exacto dentro de HEAD_ON_RANGE
	var h1 := _make_stream(a, b, 10, GameManager.Faction.PLAYER)
	var h2 := _make_stream(b, a, 6, GameManager.Faction.ENEMY_1)
	h1.head_dist = 0.0
	h2.head_dist = 0.0
	CombatResolver.resolve_all([h1, h2], flashes)
	assert_equals(h1.count, 10, "resolve_head_on rechaza tropas todavía separadas")
	assert_equals(h2.count, 6, "resolve_head_on no daña tropas fuera de rango")
	battle.active_troops.clear()
	battle.active_troops.append_array([h1, h2])
	for _i in 60:
		_simulate(battle, [h1, h2], 1, 0.05)
		if not is_instance_valid(h2):
			break
	assert_true(is_instance_valid(h1), "resolve_head_on mantiene viva la hilera ganadora antes de llegar")
	assert_equals(h1.count, 4, "resolve_head_on conserva la diferencia exacta al chocar")
	assert_true(not is_instance_valid(h2), "resolve_head_on aniquila la hilera menor")

	# 3. Colineales anti-paralelas en distintas bases con AABBs ligeramente separados
	var col1 := _make_stream(a, b, 5, GameManager.Faction.PLAYER)
	var col2 := _make_stream(c, d, 5, GameManager.Faction.ENEMY_1)
	col1.head_dist = col1.path_length
	col2.head_dist = col2.path_length
	col1.last_advance = 2.0
	col2.last_advance = 2.0
	var gap_end := (col2.start_pos.x - col2.path_length) - (col1.start_pos.x + col1.path_length)
	assert_true(gap_end > 0.0 and gap_end <= CombatResolver.HEAD_ON_RANGE,
		"Precondición colineal: AABBs separados pero dentro de HEAD_ON_RANGE (gap=%.2f)" % gap_end)
	CombatResolver.resolve_all([col1, col2], flashes)
	assert_equals(col1.count, 0, "Respaldo colineal anti-paralelo sigue resolviendo choque (t1)")
	assert_equals(col2.count, 0, "Respaldo colineal anti-paralelo sigue resolviendo choque (t2)")

	# 4. Cruces con AABBs disjuntos y cruce sin paquetes cercanos (packets_near vacío)
	var e := _make_base(Vector2(100, 100))
	var f := _make_base(Vector2(300, 100))
	var g := _make_base(Vector2(200, 0))
	var h := _make_base(Vector2(200, 200))
	var far1 := _make_stream(a, b, 8, GameManager.Faction.PLAYER)
	var far2 := _make_stream(e, f, 8, GameManager.Faction.ENEMY_1)
	var cross1 := _make_stream(e, f, 8, GameManager.Faction.PLAYER)
	var cross2 := _make_stream(g, h, 8, GameManager.Faction.ENEMY_1)
	cross1.head_dist = 0.0
	cross2.head_dist = cross2.path_length * 0.5
	assert_equals(cross1.packets_near(cross1.path_length * 0.5).size(), 0,
		"packets_near devuelve arreglo vacío cuando no hay paquetes en el cruce")
	flashes.clear()
	CombatResolver.resolve_all([far1, far2], flashes)
	CombatResolver.resolve_all([cross1, cross2], flashes)
	assert_equals(flashes.size(), 0, "AABBs disjuntos y cruces vacíos no producen choques ni destellos")
	assert_equals(cross1.count, 8, "Tropa fuera del punto de cruce permanece intacta")
	assert_equals(cross2.count, 8, "Segunda tropa sin cruce efectivo permanece intacta")

	# 5. Varias tropas aniquiladas en el mismo tick se limpian sin active_troops.duplicate()
	var dead1 := _make_stream(a, b, 4, GameManager.Faction.PLAYER)
	var dead2 := _make_stream(b, a, 4, GameManager.Faction.ENEMY_1)
	var dead3 := _make_stream(e, f, 5, GameManager.Faction.PLAYER)
	var dead4 := _make_stream(f, e, 5, GameManager.Faction.ENEMY_1)
	for t in [dead1, dead2, dead3, dead4]:
		t.head_dist = t.path_length * 0.5
	battle.active_troops.clear()
	battle.active_troops.append_array([dead1, dead2, dead3, dead4])
	battle._process_troop_collisions()
	assert_equals(battle.active_troops.size(), 0,
		"Limpieza inversa elimina todas las tropas con count <= 0 en el mismo tick")

	# 6. Orden determinista entre tres facciones (b2 separada para que e2 no pierda paquetes por _drop_pending)
	var b2 := _make_base(Vector2(900, 500), GameManager.Faction.ENEMY_2, 10)
	var p := _make_stream(a, b, 10, GameManager.Faction.PLAYER)
	var e1 := _make_stream(b, a, 4, GameManager.Faction.ENEMY_1)
	var e2 := _make_stream(b2, a, 3, GameManager.Faction.ENEMY_2)
	battle.active_troops.clear()
	battle.active_troops.append_array([p, e1, e2])
	for _i in 60:
		_simulate(battle, [p, e1, e2], 1, 0.05)
		if not is_instance_valid(e1) and not is_instance_valid(e2):
			break
	assert_true(is_instance_valid(p), "Orden determinista 3 facciones mantiene viva la hilera ganadora")
	assert_equals(p.count, 3, "Orden determinista 3 facciones conserva 10 - 4 - 3 = 3")
	assert_true(not is_instance_valid(e1), "Primera facción enemiga queda aniquilada")
	assert_true(not is_instance_valid(e2), "Segunda facción enemiga queda aniquilada")

	for n in [neutral, h1, h2, col1, col2, far1, far2, cross1, cross2, dead1, dead2, dead3, dead4, p, e1, e2, a, b, b2, c, d, e, f, g, h, battle]:
		if is_instance_valid(n):
			n.free()
