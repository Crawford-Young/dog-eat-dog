extends Control

## Dev-only rider for the evening's activities (issue #20), until game.gd hosts
## them: the scene on default tunables, with energy, sleep debt and the seed on
## the setup panel, and the evening clock read out as it is spent. Raw swings on
## screen are the point here; the "never shown as a number" rule does not bind
## on a dev surface.
##
## It spends its DayClock the way game.gd spends the real one: seconds at
## clock_scale, each outcome's minutes on top, and nothing while the scene holds
## its closing line. A ride starts at the home_by line, the latest arrival that
## isn't a drive-home MISS.

const EVENING := preload("res://scenes/minigames/evening.tscn")

var cfg: BalanceConfig = preload("res://resources/balance_default.tres")
var _clock: DayClock
var _ride: Minigame

@onready var _host: Control = %Host
@onready var _setup: Control = %Setup
@onready var _readout: Label = %Readout
@onready var _log: Label = %Log
@onready var _energy: HSlider = %EnergySlider
@onready var _debt: HSlider = %DebtSlider
@onready var _seed: SpinBox = %SeedBox
@onready var _result: Label = %Result


## The evening being spent; null before the first ride.
func clock() -> DayClock:
	return _clock


## The hosted evening; null between rides.
func ride() -> Minigame:
	return _ride


func _ready() -> void:
	(%StartButton as Button).pressed.connect(_on_start_pressed)
	_energy.value_changed.connect(_update_labels.unbind(1))
	_debt.value_changed.connect(_update_labels.unbind(1))
	_update_labels()


func _process(delta: float) -> void:
	if _ride == null:
		return
	if not _ride.is_gagging():
		_clock.spend(delta * cfg.clock_scale)
	_update_readout()


func _unhandled_input(event: InputEvent) -> void:
	if _ride != null and event.is_action_pressed("ui_cancel"):
		_end_ride()
		_result.text = ""


func _update_labels() -> void:
	(%EnergyLabel as Label).text = "energy %.0f" % _energy.value
	(%DebtLabel as Label).text = "sleep debt %.0f min" % _debt_minutes()


func _debt_minutes() -> float:
	return _debt.value * cfg.sleep_debt_cap_minutes


func _on_start_pressed() -> void:
	_clock = DayClock.new(cfg.evening_budget())
	_clock.set_bands(BalanceConfig.BANDS, cfg.bed_band_lines())
	_clock.spend(cfg.home_budget())
	_log.text = ""
	_setup.visible = false
	_ride = EVENING.instantiate()
	_host.add_child(_ride)
	# String form: activity_played lives on the evening's script, not Minigame.
	_ride.connect("activity_played", _on_activity_played)
	_ride.finished.connect(_on_finished, CONNECT_ONE_SHOT)
	var params := EveningSession.params_for(_energy.value, cfg, _debt_minutes())
	params["rng"] = RngSource.seeded(int(_seed.value)).next_rng()
	_ride.setup(params)
	_update_readout()


func _on_activity_played(kind: String, outcome: Dictionary) -> void:
	_clock.spend(outcome.minutes)
	_log.text = "%s  %.0f min  energy %+.1f  rep %+.3f%s\n" % [
		kind, outcome.minutes, outcome.energy_swing, outcome.reputation_swing,
		"  ASLEEP" if outcome.ends_night else "",
	] + _log.text


func _on_finished(result: Dictionary) -> void:
	_end_ride()
	_seed.value += 1.0
	var lines := ["bed: %s" % _clock.clock_text(cfg.evening_start_minutes),
			"band: %s" % _clock.band_name()]
	for key in result:
		lines.append("%s: %s" % [key, result[key]])
	_result.text = "\n".join(lines)


func _end_ride() -> void:
	# Freed at frame end, so it could still finish on the frame it was backed out.
	_ride.process_mode = Node.PROCESS_MODE_DISABLED
	_ride.queue_free()
	_ride = null
	_setup.visible = true


func _update_readout() -> void:
	_readout.text = "%s · %s · %s" % [
		_clock.clock_text(cfg.evening_start_minutes), _clock.band_name(),
		_clock.zone(cfg.clock_amber_fraction, cfg.clock_red_fraction),
	]
