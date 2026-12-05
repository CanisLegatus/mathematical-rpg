extends SceneTree

var _failures := 0


func _initialize() -> void:
	var duration := ProfessorAnimator.IDLE_PERIOD
	var saw_x := false
	var saw_y := false
	var vectors: Array[Vector2] = []
	for x in range(72, 388, 23):
		for y in range(20, 433, 19):
			var point := Vector2(x, y)
			var neutral := ProfessorAnimator._idle_offset(point, 0.0)
			_check(neutral.length() < 0.01, "New idle pose starts from the approved frame")
			_check(ProfessorAnimator._idle_offset(point, duration).distance_to(neutral) < 0.01, "Idle loop closes at the initial pose")
			var samples: Array[Vector2] = []
			for step in range(33):
				var frame := float(step) / 32.0 * duration
				var sample := ProfessorAnimator._idle_offset(point, frame)
				samples.append(sample)
				if y >= 382:
					_check(sample == Vector2.ZERO, "Foot contact remains planted throughout the loop")
				else:
					saw_x = saw_x or absf(sample.x) > 0.35
					saw_y = saw_y or absf(sample.y) > 0.35
				if step > 0:
					_check(sample.distance_to(samples[step - 1]) < 8.0, "Adjacent samples do not jump")
			if y < 360:
				vectors.append(samples[8])
	_check(saw_x and saw_y, "The pose animates along both axes")
	var different := false
	for i in range(1, vectors.size()):
		if vectors[i].distance_to(vectors[0]) > 1.0:
			different = true
			break
	_check(different, "Different upper-body regions move by different amounts")
	if _failures == 0:
		print("PROFESSOR_IDLE_OK")
	quit(int(_failures > 0))


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		if _failures < 10:
			push_error(label)
