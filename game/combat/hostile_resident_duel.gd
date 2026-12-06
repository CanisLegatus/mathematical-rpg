class_name HostileResidentDuel
extends ProfessorDuel
## Real encounter using a resident's current expedition reserves, not the
## full-health stand-ins used in voluntary practice.

var resident: BattleAlly
var opening_player_hp := 0
var opening_player_stamina := 0
var opening_player_calc := 0


func _init(player: PlayerState, seed: int, opponent: BattleAlly, player_initiated: bool) -> void:
	super(player, seed, 1, 2, 1, opponent)
	resident = opponent
	use_expedition_mana()
	player_hp = player.hp
	player_stamina_max = player.field_stamina_max()
	player_stamina = player.field_stamina()
	professor_hp = opponent.hp
	professor_stamina = opponent.stamina
	professor_calc_max = opponent.calc_max
	professor_calc = clampi(opponent.calc, 0, opponent.calc_max)
	opening_player_hp = player_hp
	opening_player_stamina = player_stamina
	opening_player_calc = player_calc
	last_message = "Вы напали на Жульбэна." if player_initiated else "Жульбэн преграждает проход."
	event_log.assign([last_message])
	wound_hp = player.wound_hp
	enable_combat_medkits(player.inventory)
	if not player_initiated:
		var notes: Array[String] = []
		_enemy_turn(notes)
		_record(notes)


func _check_finished(notes: Array[String]) -> bool:
	if professor_hp <= 0:
		phase = Phase.VICTORY
		notes.append("Жульбэн повержен.")
	elif player_hp <= 0:
		phase = Phase.DEFEAT
		notes.append("Путник пал. Экспедиция окончена.")
	else:
		return false
	player_guarding = false
	return true
