extends Control

## Dev-only lab for the lose-face games (issue #27), none of which the day hosts
## yet: any microgame alone, a fun night, a hazard or the boss over a live inbox,
## and the obituary of everything lost since the lab opened. `just face-lab`.
## Results are shown raw: like the playtest lab, this is no player-facing screen.

const MicrogameScreen := preload("res://scenes/minigames/microgames/microgame.tscn")
const FunNightScreen := preload("res://scenes/minigames/microgames/fun_night.tscn")
const HazardScreen := preload("res://scenes/minigames/microgames/hazard_interrupt.tscn")
const BossScreen := preload("res://scenes/minigames/microgames/boss_walks_by.tscn")
const ObituaryScreen := preload("res://scenes/ui/obituary_panel.tscn")
const HostGame := preload("res://scenes/minigames/triage.tscn")
## How long the host game runs before something lands on it, and its energy.
const HOST_HEAD_START := 1.5
const HOST_ENERGY := 65.0
const BUTTON_SIZE := Vector2(240.0, 56.0)

var cfg: BalanceConfig = preload("res://resources/balance_default.tres")
## Everything lost here, for the obituary button.
var obituary := Obituary.new()
var _rng := RngSource.new()
## Seconds until the overlay lands; 0 when none is on its way.
var _overlay_in: float = 0.0
var _overlay_key: String = ""
var _game: Minigame

@onready var _menu: Control = %Menu
@onready var _buttons: GridContainer = %Buttons
@onready var _result_label: Label = %ResultLabel
@onready var _host: Control = %Host
@onready var _overlays: Control = %Overlays


func _ready() -> void:
	for key: String in MicrogameTable.ROWS:
		_add_button(key, _play_microgame.bind(key))
	_add_button("fun_night", _play_fun_night)
	_add_button("hazard", _play_hazard)
	_add_button("boss_walk", _play_under.bind("boss_walks_by"))
	_add_button("obituary", _show_obituary)


## Back to the menu, dropping whatever was up.
func close() -> void:
	_overlay_in = 0.0
	_game = null
	for child in _host.get_children() + _overlays.get_children():
		child.queue_free()
	_menu.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		close()


func _add_button(label: String, on_pressed: Callable) -> void:
	var button := Button.new()
	button.name = label
	button.text = label.replace("_", " ")
	button.custom_minimum_size = BUTTON_SIZE
	button.pressed.connect(on_pressed)
	_buttons.add_child(button)


func _play_microgame(key: String) -> void:
	_open(MicrogameScreen, {
		"spec": MicrogameTable.spec(key, cfg),
		"fail_gag_seconds": cfg.micro_gag_seconds,
		"input_grace": cfg.micro_input_grace_seconds,
	})


## A fun night on the first day it can happen, however unlikely tonight was.
func _play_fun_night() -> void:
	var sure := cfg.duplicate() as BalanceConfig
	sure.fun_night_chance = 1.0
	var games := OfficeEvents.roll_fun_night(_rng.next_rng(), sure, cfg.fun_night_first_day)
	_open(FunNightScreen, {"games": games, "cfg": cfg})


func _play_hazard() -> void:
	var hazards := MicrogameTable.keys(MicrogameTable.HAZARD)
	_play_under(hazards[_rng.next_rng().randi_range(0, hazards.size() - 1)])


## A live inbox, with `key`'s overlay about to land on it.
func _play_under(key: String) -> void:
	_open(HostGame, Difficulty.triage_params(HOST_ENERGY, cfg))
	_overlay_key = key
	_overlay_in = HOST_HEAD_START


func _show_obituary() -> void:
	_menu.visible = false
	var panel: ObituaryPanel = ObituaryScreen.instantiate()
	_host.add_child(panel)
	panel.setup({"obituary": obituary})


func _open(screen: PackedScene, params: Dictionary) -> void:
	_menu.visible = false
	_game = screen.instantiate()
	_host.add_child(_game)
	_game.finished.connect(_on_game_finished)
	_game.setup(params.merged({"rng": _rng.next_rng()}))


func _process(delta: float) -> void:
	if _overlay_in <= 0.0:
		return
	_overlay_in -= delta
	if _overlay_in <= 0.0:
		_drop_overlay()


## The host stops dead under the overlay: its clock, its keys and its emails.
func _drop_overlay() -> void:
	var screen := BossScreen if _overlay_key == "boss_walks_by" else HazardScreen
	var overlay: OfficeOverlay = screen.instantiate()
	_overlays.add_child(overlay)
	overlay.finished.connect(_on_overlay_finished)
	_game.process_mode = Node.PROCESS_MODE_DISABLED
	overlay.setup({"key": _overlay_key, "cfg": cfg, "rng": _rng.next_rng()})


func _on_overlay_finished(result: Dictionary) -> void:
	_note(result)
	# Esc can close the lab on the overlay's very last frame.
	if _game != null:
		_game.process_mode = Node.PROCESS_MODE_INHERIT


func _on_game_finished(result: Dictionary) -> void:
	_note(result)
	close()


## Shows a result raw and records every loss in it that has a dumb way.
func _note(result: Dictionary) -> void:
	_result_label.text = str(result)
	for one: Dictionary in result.get("games", [result]):
		if one.has("dumb_way"):
			obituary.record(one.key, one.dumb_way, 1, "lab")
