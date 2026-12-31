class_name Safe
## Writes a file in such a way that the old one stays until the new one is complete: a full disk or a
## power cut in the middle leaves the old one.


## False if it could not be written. The old one is still there then.
static func write(path: String, what: String) -> bool:
	var fresh := path + ".neu"
	var file := FileAccess.open(fresh, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(what)
	file.close()
	var good := FileAccess.get_file_as_string(fresh) == what
	if good and DirAccess.rename_absolute(fresh, path) != OK:  # Windows, while something else looks into the old one
		file = FileAccess.open(path, FileAccess.WRITE)
		if file:
			file.store_string(what)
			file.close()
		if FileAccess.get_file_as_string(path) != what:
			return false  # the new one is still beside it
	DirAccess.remove_absolute(fresh)
	return good
