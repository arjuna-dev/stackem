extends Node

signal asset_ready(asset_name: String)
signal asset_failed(asset_name: String, message: String)

const BASE_URL = "https://storage.googleapis.com/stackable-objects"
const REQUEST_TIMEOUT_SECONDS = 12.0
const MAX_ERROR_BODY_CHARS = 240

var cache: Dictionary = {}
var pending: Dictionary = {}


func preload_assets(asset_names: Array[String]) -> void:
	for asset_name in asset_names:
		preload_asset(asset_name)


func preload_asset(asset_name: String) -> void:
	if cache.has(asset_name) or pending.has(asset_name):
		return
	pending[asset_name] = true
	var request = HTTPRequest.new()
	request.timeout = REQUEST_TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(
		_on_request_completed.bind(request, asset_name)
	)
	var error = request.request("%s/%s" % [BASE_URL, asset_name])
	if error != OK:
		pending.erase(asset_name)
		request.queue_free()
		asset_failed.emit(asset_name, error_string(error))


func has_asset(asset_name: String) -> bool:
	return cache.has(asset_name)


func instantiate_asset(asset_name: String) -> Node:
	if not cache.has(asset_name):
		return null
	return (cache[asset_name] as PackedScene).instantiate()


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
	request: HTTPRequest,
	asset_name: String
) -> void:
	pending.erase(asset_name)
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		var detail = body.get_string_from_utf8().strip_edges().left(MAX_ERROR_BODY_CHARS)
		if detail.is_empty():
			detail = "Request failed"
		asset_failed.emit(
			asset_name,
			"HTTP %d: %s" % [response_code, detail]
		)
		return

	var scene = _parse_asset(body, asset_name)
	if scene == null:
		asset_failed.emit(asset_name, "Could not parse downloaded asset")
		return
	cache[asset_name] = scene
	asset_ready.emit(asset_name)


func _parse_asset(body: PackedByteArray, asset_name: String) -> PackedScene:
	if asset_name.get_extension().to_lower() != "glb":
		push_error("Background preloader currently supports GLB assets only: %s" % asset_name)
		return null
	var document = GLTFDocument.new()
	var state = GLTFState.new()
	if document.append_from_buffer(body, "", state, 8) != OK:
		return null
	var generated = document.generate_scene(state)
	if generated == null:
		return null
	var packed = PackedScene.new()
	if packed.pack(generated) != OK:
		generated.queue_free()
		return null
	generated.queue_free()
	return packed
