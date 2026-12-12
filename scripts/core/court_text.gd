class_name CourtText
extends RefCounted
## Loaded once on first use and never mutated by hint or save workers.
const FOLDER := "res://assets/data/text/zh_CN/"
const BOOKS := ["court","scorebook","cases","guide","lessons","menu","rules","death","interface","archive","speakers","tactics","seat","volumes","advice","staging"]
static var catalog: Dictionary = _load_books()

static func _load_books() -> Dictionary:
	var result := {}
	for book: String in BOOKS:
		var values: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOLDER+book+".json"))
		if values is Dictionary:
			for key: String in values: result[book+"."+key] = values[key]
		else: push_error("Missing copy: "+book)
	return result

static func line(key: String) -> String:
	if not catalog.has(key):
		push_error("Unknown text key: "+key)
		return key
	return catalog[key]

static func apply_labels(node: Node) -> void:
	if node is Label or node is Button or node is Label3D:
		if node.text.begins_with("~"): node.text = line(node.text.substr(1))
	for child in node.get_children(): apply_labels(child)
