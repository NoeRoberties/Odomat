## Trouve toutes les fiches de modules présentes sous res://modules/,
## sauf celles réservées à un ultime (in_menu décoché).
class_name ModuleCatalog
extends RefCounted

const ROOT := "res://modules"

static var _cache: Array[ModuleData] = []


static func all() -> Array[ModuleData]:
	if _cache.is_empty():
		_scan(ROOT)
	return _cache


static func for_slot(slot: ModuleData.Slot) -> Array[ModuleData]:
	var found: Array[ModuleData] = []
	for data in all():
		if data.fits(slot):
			found.append(data)
	return found


static func default_for(slot: ModuleData.Slot) -> ModuleData:
	for data in for_slot(slot):
		if data.is_default:
			return data
	return null


static func _scan(path: String) -> void:
	for directory in DirAccess.get_directories_at(path):
		_scan(path.path_join(directory))
	for file in DirAccess.get_files_at(path):
		# Dans un jeu exporté, les ressources portent le suffixe .remap.
		var file_name := file.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var data := load(path.path_join(file_name)) as ModuleData
		if data == null or not data.in_menu:
			continue
		if data.scene == null:
			push_warning("Module sans scène ignoré : %s" % path.path_join(file_name))
			continue
		_cache.append(data)
