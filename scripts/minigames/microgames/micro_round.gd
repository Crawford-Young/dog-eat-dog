class_name MicroRound
extends Control

## One microgame and the card after it (issue #27): what fun night plays several
## of and an overlay plays one of. Its scene gives it an OutcomeCard child.

## The card is down. The result is the microgame's own plus seconds, how long it
## was played.
signal finished(result: Dictionary)
## The sound of the microgame's own hit or miss, as its card goes up (#11).
signal cue(sound: String)

const Screen := preload("res://scenes/minigames/microgames/microgame.tscn")

var _game: MicrogameScene

@onready var _card: OutcomeCard = %OutcomeCard


## Opens the microgame `key`. One at a time: wait for finished.
func play(key: String, cfg: BalanceConfig, rng: RandomNumberGenerator) -> void:
	var spec := MicrogameTable.spec(key, cfg)
	_game = Screen.instantiate()
	add_child(_game)
	# Under the card, which stays the last child.
	move_child(_game, 0)
	_game.finished.connect(_on_game_finished.bind(spec, cfg))
	_game.setup({
		"spec": spec,
		"rng": rng,
		"fail_gag_seconds": cfg.micro_gag_seconds,
		"input_grace": cfg.micro_input_grace_seconds,
	})


## The microgame on screen, its card included; null when there is none.
func current_game() -> MicrogameScene:
	return _game


func _on_game_finished(result: Dictionary, spec: MicrogameSpec, cfg: BalanceConfig) -> void:
	var timed := result.merged({"seconds": spec.seconds - _game.time_left()})
	_card.done.connect(_on_card_done.bind(timed), CONNECT_ONE_SHOT)
	_card.show_result(spec, result, cfg)
	cue.emit(SoundCues.MISS if result.failed else SoundCues.HIT)


func _on_card_done(result: Dictionary) -> void:
	_game.queue_free()
	_game = null
	finished.emit(result)
