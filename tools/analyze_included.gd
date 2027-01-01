extends SceneTree
## Writes the ready-made analysis for each included song, so they start instantly.
## Usage: godot --headless -s tools/analyze_included.gd


func _init() -> void:
	for file in DirAccess.get_files_at("res://music"):
		if file.ends_with(".ogg"):
			var f := FileAccess.open("res://music/%s.json" % file.get_basename(), FileAccess.WRITE)
			f.store_string(JSON.stringify(SongAnalyzer.analyze(load("res://music/" + file))))
			print(file)
	quit()
