extends RefCounted
## The one writer of the game's settings file (user://quadrillion_corn_settings.cfg).
## Audio (muted, volume) and Loc (locale) both live in it, each in its own section.
## Every write is load -> set one value -> atomic save, so one writer can never erase
## another's keys (a ConfigFile that was only created and saved would).

const DEFAULT_PATH := "user://quadrillion_corn_settings.cfg"
static var path: String = DEFAULT_PATH            # a test points this at a scratch file


static func read(section: String, key: String, default: Variant) -> Variant:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return default
	return cfg.get_value(section, key, default)


## Merge-writes one value; every other section and key already in the file is kept.
static func write(section: String, key: String, value: Variant) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(path)                                  # a missing or unreadable file just starts empty
	cfg.set_value(section, key, value)
	var tmp: String = path + ".tmp"
	if cfg.save(tmp) != OK:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path)) == OK
