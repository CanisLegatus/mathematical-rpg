extends SceneTree

const Dialogue := preload("res://game/ui/outpost_dialogue.gd")
const Stories := preload("res://game/ui/outpost_stories.gd")
var failures := 0
var trades := 0
var closes := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	var ui := Dialogue.new()
	ui.theme = DungeonStyle.make_theme()
	root.add_child(ui)
	ui.size = Vector2(420, 840)
	ui.closed.connect(func() -> void: closes += 1)
	ui.present("merchant_magic")
	_check(ui._choices.get_child(0).text != "Посмотреть товары", "inert trade option visible")
	ui.trade_requested.connect(func() -> void: trades += 1)
	var answers := {}
	for key: String in Stories.BOOK:
		var story: Dictionary = Stories.BOOK[key]
		var role := "citizen" if key.begins_with("crowd_") else key
		var variant := int(key.right(1)) if role == "citizen" else 1
		ui.present(role, variant)
		var first := ui._line.text
		ui.present(role, variant)
		_check(ui.visible and ui._line.text != first and ui._title.text == story.name, key)
		var offset := 1 if key.begins_with("merchant_") else 0
		if offset:
			ui._choices.get_child(0).pressed.emit()
		await process_frame
		await process_frame
		_check(ui._choices.get_global_rect().end.y <= 840 and ui._choices.size.x <= 396, "layout " + key)
		for index in story.topics.size():
			var topic: Array = story.topics[index]
			_check(topic[2].size() >= 2, key)
			ui._choices.get_child(index + offset).pressed.emit()
			_check(ui._line.text == topic[1], key + " wrong topic")
			for choice in topic[2].size():
				var button := ui._choices.get_child(choice) as Button
				var expected: String = topic[2][button.text]
				button.pressed.emit()
				_check(ui._line.text == expected and not answers.has(expected), key + " branch")
				answers[expected] = true
				ui._choices.get_child(0).pressed.emit()
				_check(ui._line.text == topic[1], key + " revisit")
			ui._choices.get_child(-2).pressed.emit()
			_check(ui._line.text == story.again, key + " back")
		ui._choices.get_child(-1).pressed.emit()
		_check(not ui.visible, key + " exit")
	_check(answers.size() == 104 and closes == 14 and trades == 4, "coverage")
	print("Outpost: %d conversations, %d distinct follow-up answers, %d failures" % [closes, answers.size(), failures])
	quit(1 if failures else 0)
