extends SceneTree

const CHARACTERS := [
	"guard", "captain", "magic", "knowledge", "weapons", "haberdashery",
	"keykeeper", "courier", "baker", "mason", "crowd_1", "crowd_2", "crowd_3", "crowd_4",
]

func _initialize() -> void:
	var seen := {}
	var errors: Array[String] = []
	for character in CHARACTERS:
		for view in ["battle", "portrait", "field"]:
			var path := "res://assets/woodcut/neutrals/%s/%s.png" % [character, view]
			var tex := load(path) as Texture2D
			if not tex:
				errors.append("Missing texture: " + path)
				continue
			var img := tex.get_image()
			var bounds := img.get_used_rect()
			if not bounds.has_area() or bounds.position.x <= 0 or bounds.position.y <= 0 \
					or bounds.end.x >= img.get_width() or bounds.end.y >= img.get_height():
				errors.append("Empty or clipped: " + path)
			if view == "field" and (img.get_size() != Vector2i(128, 128) or bounds.end.y != 121):
				errors.append("Bad tile or foot anchor: " + path)
			var fingerprint := hash(img.get_data())
			if seen.has(fingerprint):
				errors.append("Duplicate art: " + path)
			seen[fingerprint] = true
	for error in errors:
		push_error(error)
	print("Neutral textures: %d unique, %d errors" % [seen.size(), errors.size()])
	quit(0 if errors.is_empty() else 1)
