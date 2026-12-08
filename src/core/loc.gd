extends Node
## Система локализации и языковых пакетов.
##
## Как добавить новый язык:
##   1. Скопируй `res://data/localization/ru.json` в `en.json` (в ту же папку
##      проекта ИЛИ во внешнюю папку пользователя `user://localization/en.json`).
##   2. Поменяй `_meta.code` на `"en"`, `_meta.name` на `"English"` и переведи строки.
##   3. Переключи язык через `Loc.set_locale("en")` или команду `/lang en` в чате.
##
## Работает и как автозагрузка (`Loc.t(...)` + сигнал `Loc.locale_changed`),
## и через статический вызов (`preload("res://src/core/loc.gd").t(...)`) для
## классов без доступа к SceneTree (например, `ItemDB`).

signal locale_changed(new_locale: String)

const BUILTIN_DIR := "res://data/localization"
const USER_DIR := "user://localization"
const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_LOCALE := "ru"
const BUILTIN_FALLBACK_FILES := ["ru.json"]

static var _instance: Node = null
static var _loaded := false
static var _current_locale: String = DEFAULT_LOCALE
## code -> {key -> translated_string}
static var _packs: Dictionary = {}
## code -> {"code": String, "name": String, "author": String}
static var _meta: Dictionary = {}


func _enter_tree() -> void:
	_instance = self
	_ensure_loaded()


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


# ---------------------------------------------------------------------------
# Публичное API (доступно и на автолоаде Loc, и статически)
# ---------------------------------------------------------------------------

## Переводит ключ и подставляет именованные параметры `{name}` из `args`.
## Порядок поиска: текущий язык -> базовый язык (`ru`) -> `fallback` -> сам `key`.
static func t(key: String, args: Dictionary = {}, fallback: String = "") -> String:
	_ensure_loaded()
	var text := _lookup(key)
	if text.is_empty():
		text = fallback if not fallback.is_empty() else key
	if not args.is_empty():
		for param in args:
			text = text.replace("{%s}" % str(param), str(args[param]))
	return text


## Есть ли ключ хотя бы в текущем или базовом языковом пакете.
static func has_key(key: String) -> bool:
	_ensure_loaded()
	var cur: Dictionary = _packs.get(_current_locale, {})
	if cur.has(key):
		return true
	var base: Dictionary = _packs.get(DEFAULT_LOCALE, {})
	return base.has(key)


static func get_locale() -> String:
	_ensure_loaded()
	return _current_locale


static func get_locale_name(code: String = "") -> String:
	_ensure_loaded()
	var target := _current_locale if code.is_empty() else code
	var m: Dictionary = _meta.get(target, {})
	return String(m.get("name", target))


static func available_locales() -> PackedStringArray:
	_ensure_loaded()
	var codes := PackedStringArray()
	for code in _packs.keys():
		codes.append(String(code))
	codes.sort()
	return codes


static func user_packs_global_dir() -> String:
	return ProjectSettings.globalize_path(USER_DIR)


## Переключает язык на лету, сохраняет выбор и оповещает все открытые UI.
static func set_locale(code: String, save_choice: bool = true) -> bool:
	_ensure_loaded()
	var norm := code.strip_edges().to_lower()
	if not _packs.has(norm):
		return false
	var changed := (_current_locale != norm)
	_current_locale = norm
	TranslationServer.set_locale(_current_locale)
	if save_choice:
		_save_locale_setting(_current_locale)
	if changed and _instance != null:
		_instance.locale_changed.emit(_current_locale)
	return true


## Перечитывает встроенные и пользовательские JSON-пакеты с диска без перезапуска игры.
static func reload_packs() -> void:
	_loaded = false
	_ensure_loaded()
	if _instance != null:
		_instance.locale_changed.emit(_current_locale)


# ---------------------------------------------------------------------------
# Загрузка JSON-пакетов и регистрация в TranslationServer
# ---------------------------------------------------------------------------

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_packs.clear()
	_meta.clear()

	# Папка для внешних языковых пакетов пользователя/модов.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(USER_DIR))

	_load_dir(BUILTIN_DIR, BUILTIN_FALLBACK_FILES)
	_load_dir(USER_DIR, [])

	_register_with_translation_server()

	var saved := _load_locale_setting()
	if not saved.is_empty() and _packs.has(saved):
		_current_locale = saved
	elif _packs.has(DEFAULT_LOCALE):
		_current_locale = DEFAULT_LOCALE
	elif not _packs.is_empty():
		_current_locale = String(_packs.keys()[0])
	TranslationServer.set_locale(_current_locale)


static func _load_dir(dir_path: String, fallback_files: Array) -> void:
	var files := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir != null:
		for f in dir.get_files():
			if f.ends_with(".json"):
				files.append("%s/%s" % [dir_path, f])
	for fb in fallback_files:
		var full := "%s/%s" % [dir_path, fb]
		if full not in files and FileAccess.file_exists(full):
			files.append(full)

	for path in files:
		_load_pack_file(path)


static func _load_pack_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("[Loc] Не удалось открыть языковой пакет: %s" % path)
		return
	var raw := file.get_as_text()
	file.close()

	var parsed = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		push_warning("[Loc] Некорректный JSON в языковом пакете: %s" % path)
		return

	var data := parsed as Dictionary
	var file_stem := path.get_file().get_basename().to_lower()
	var meta_dict: Dictionary = data.get("_meta", {}) if data.get("_meta") is Dictionary else {}
	var code := String(meta_dict.get("code", file_stem)).strip_edges().to_lower()
	if code.is_empty():
		code = file_stem

	var flat: Dictionary = _packs.get(code, {})
	_flatten_dict(data, "", flat)
	_packs[code] = flat

	var prev_meta: Dictionary = _meta.get(code, {})
	_meta[code] = {
		"code": code,
		"name": String(meta_dict.get("name", prev_meta.get("name", code.to_upper()))),
		"author": String(meta_dict.get("author", prev_meta.get("author", ""))),
	}


static func _flatten_dict(node: Dictionary, prefix: String, out: Dictionary) -> void:
	for k in node.keys():
		var key_str := String(k)
		if prefix.is_empty() and key_str == "_meta":
			continue
		var full_key := key_str if prefix.is_empty() else "%s.%s" % [prefix, key_str]
		var val = node[k]
		if val is Dictionary:
			_flatten_dict(val as Dictionary, full_key, out)
		else:
			out[full_key] = String(val)


static func _register_with_translation_server() -> void:
	for code in _packs.keys():
		var tr := Translation.new()
		tr.locale = String(code)
		var dict: Dictionary = _packs[code]
		for k in dict.keys():
			tr.add_message(StringName(k), String(dict[k]))
		TranslationServer.add_translation(tr)


static func _lookup(key: String) -> String:
	var cur: Dictionary = _packs.get(_current_locale, {})
	if cur.has(key):
		return String(cur[key])
	if _current_locale != DEFAULT_LOCALE:
		var base: Dictionary = _packs.get(DEFAULT_LOCALE, {})
		if base.has(key):
			return String(base[key])
	return ""


static func _load_locale_setting() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return ""
	return String(cfg.get_value("localization", "locale", "")).strip_edges().to_lower()


static func _save_locale_setting(code: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("localization", "locale", code)
	cfg.save(SETTINGS_PATH)
