class_name RunKeeper
extends Control

## Picks a run up where it was left (#11). When there is one, game.gd opens on
## this card instead of day 1, and hears carry_on or start_over. It also writes
## the save each new morning, and says so in one line when a run is lost or
## cannot be kept. A game without `saves` (tests, the labs, the practice list,
## the bot) keeps nothing and never sees the card.

signal carry_on
signal start_over

const SCENE := "res://scenes/ui/run_keeper.tscn"
const LEFT_OFF := "you left off on the morning of day %d."
const CARRY_ON := "carry on from day %d"
const START_OVER := "start over"
const CONFIRM := "start over from day 1? the run on day %d will be gone."
const CONFIRM_YES := "yes, start over"
const CONFIRM_NO := "no, keep it"
const NOTES := {
	RunSave.Found.BROKEN: "your last run could not be read, so this is a new one.",
	RunSave.Found.OTHER_VERSION:
		"your last run is from another version of the game, so this is a new one.",
}
const SHUT_NOTE := "nothing can be saved here, so this run ends when you close the game."
const MISSED_NOTE := "today could not be saved."

## Null keeps nothing. Set before open().
var saves: RunSave
var _day := 0
var _confirming := false

@onready var _card: Panel = %Card
@onready var _words: Label = %Words
@onready var _upper: Button = %Upper
@onready var _lower: Button = %Lower
@onready var _note: Label = %Note


func _ready() -> void:
	_card.visible = false
	_note.visible = false
	_upper.pressed.connect(_on_upper)
	_lower.pressed.connect(_on_lower)


## Where this game keeps its runs, null for nowhere: only a game that is itself
## the main scene, on a real screen, has a run to come back to.
static func saves_for(is_main_scene: bool, display_name: String) -> RunSave:
	return RunSave.new() if is_main_scene and display_name != "headless" else null


## True when there is a run to choose about, and the card is up.
func open() -> bool:
	if saves == null:
		return false
	var found := saves.look()
	# A run that is there is offered even where a new one would find no room.
	if found != RunSave.Found.RUN and not saves.lasts():
		saves = null
		_say(SHUT_NOTE)
		return false
	if found != RunSave.Found.RUN:
		_say(NOTES.get(found, ""))
		return false
	_day = saves.run().state.day
	_ask()
	return true


func is_asking() -> bool:
	return _card.visible


## Writes the morning `state` stands on.
func keep(state: GameState, rng: RngSource, taught: Array) -> void:
	if saves != null and not saves.keep(RunSave.pack(state, rng, taught)):
		_say(MISSED_NOTE)


## The run is over: the next game opens on day 1.
func forget() -> void:
	if saves != null:
		saves.clear()


## The note goes with the game it came up over.
func hush() -> void:
	_note.visible = false


func _say(line: String) -> void:
	_note.text = line
	_note.visible = line != ""


func _ask() -> void:
	_confirming = false
	_show_card(LEFT_OFF, CARRY_ON % _day, START_OVER)
	_upper.grab_focus()


## The way back sits where "start over" was, so a double click there, or a
## second ENTER, keeps the run.
func _confirm() -> void:
	_confirming = true
	_show_card(CONFIRM, CONFIRM_YES, CONFIRM_NO)
	_lower.grab_focus()


func _show_card(words: String, upper: String, lower: String) -> void:
	_words.text = words % _day
	_upper.text = upper
	_lower.text = lower
	_card.visible = true


## A button held as its card hides is pressed again (see DaySummary), so only a
## card that is up counts.
func _on_upper() -> void:
	if not _card.is_visible_in_tree():
		return
	_card.visible = false
	if _confirming:
		forget()
		start_over.emit()
	else:
		carry_on.emit()


func _on_lower() -> void:
	if not _card.is_visible_in_tree():
		return
	if _confirming:
		_ask()
	else:
		_confirm()
