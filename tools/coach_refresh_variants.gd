extends SceneTree
## Rebuild authored rematch branches without replacing the first-game graph.
func _initialize() -> void:
	var data := OpponentPolicy.new().graph
	var seeds := OpponentPolicy.seed_graph()
	for variant: String in ["A","B","C","D"]: data.variants[variant] = seeds.variants[variant]
	for key: String in seeds.variants.first.black:
		if not data.variants.first.black.has(key): data.variants.first.black[key] = []
		for entry: Dictionary in seeds.variants.first.black[key]:
			if not data.variants.first.black[key].any(func(v:Dictionary)->bool:return v.line == entry.line):
				data.variants.first.black[key].append(entry)
	var file := FileAccess.open(OpponentPolicy.GRAPH_PATH,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	print("Refreshed A/B/C/D; preserved first-game proofs.")
	quit()
