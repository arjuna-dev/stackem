extends RefCounted

# Single stream Motion JPEG AVI. Reuse the playback JPEGs without transcoding.
static func write(path: String, frames: Array[PackedByteArray], size: Vector2i, fps: float) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	var largest := 0
	for frame in frames:
		largest = maxi(largest, frame.size())
	var rate := roundi(fps * 1000)
	file.store_string("RIFF")
	file.store_32(0)
	file.store_string("AVI LIST")
	file.store_32(192)
	file.store_string("hdrlavih")
	_words(file, [56, roundi(1000000 / fps), ceili(largest * fps), 0, 16,
		frames.size(), 0, 1, largest, size.x, size.y, 0, 0, 0, 0])
	file.store_string("LIST")
	file.store_32(116)
	file.store_string("strlstrh")
	file.store_32(56)
	file.store_string("vidsMJPG")
	_words(file, [0, 0, 0, 1000, rate, 0, frames.size(), largest, 0xffffffff, 0,
		0, size.x | (size.y << 16)])
	file.store_string("strf")
	_words(file, [40, 40, size.x, size.y, 1 | (24 << 16)])
	file.store_string("MJPG")
	_words(file, [size.x * size.y * 3, 0, 0, 0, 0])
	file.store_string("LIST")
	var length_at := file.get_position()
	file.store_32(0)
	file.store_string("movi")
	var offsets := PackedInt32Array()
	for frame in frames:
		offsets.append(file.get_position() - length_at - 4)
		file.store_string("00dc")
		file.store_32(frame.size())
		if not file.store_buffer(frame):
			return ERR_FILE_CANT_WRITE
		if frame.size() % 2:
			file.store_8(0)
	var index_at := file.get_position()
	file.store_string("idx1")
	file.store_32(16 * frames.size())
	for i in frames.size():
		file.store_string("00dc")
		_words(file, [16, offsets[i], frames[i].size()])
	var end := file.get_position()
	file.seek(length_at)
	file.store_32(index_at - length_at - 4)
	file.seek(4)
	file.store_32(end - 8)
	file.flush()
	return file.get_error()


static func _words(file: FileAccess, values: Array) -> void:
	for value in values:
		file.store_32(value)
