class_name BossWalksBy
extends OfficeOverlay

## The boss walks by: a shadow crosses the desk and the footsteps are heard, then
## the game on the monitor has to go. Always warned first, like every other
## thing that costs standing. setup()'s key is "boss_walks_by".

const FOOTSTEPS := "Footsteps. The expensive kind."
## The shadow's art slot, drawn as a black silhouette.
const SHADOW := "🕴"
const SHADOW_FONT_SIZE := 440
const SHADOW_TINT := Color(0.0, 0.0, 0.0, 0.7)

var _telegraph_left: float = 0.0

@onready var _telegraph: Control = %Telegraph
@onready var _shadow: Control = %Shadow
@onready var _typewriter: TypewriterLabel = %Typewriter


func _ready() -> void:
	super()
	_telegraph.visible = false
	_typewriter.bind(%FootstepsLabel)
	var art := PropArt.make("boss_walks_by", "shadow", SHADOW)
	if art is Label:
		art.add_theme_font_size_override(&"font_size", SHADOW_FONT_SIZE)
	art.modulate = SHADOW_TINT
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shadow.add_child(art)


func _begin() -> void:
	_telegraph_left = _cfg.boss_telegraph_seconds
	_telegraph.visible = true
	_typewriter.play(FOOTSTEPS, _cfg.micro_text_speed)
	_place_shadow()


func _process(delta: float) -> void:
	if _telegraph_left <= 0.0:
		return
	_telegraph_left -= delta
	_place_shadow()
	if _telegraph_left <= 0.0:
		_telegraph.visible = false
		_play()


## From just off the left edge to just off the right one.
func _place_shadow() -> void:
	var crossed := 1.0 - _telegraph_left / _cfg.boss_telegraph_seconds
	_shadow.position.x = lerpf(-_shadow.size.x, size.x, crossed)


func _swing(result: Dictionary) -> float:
	return OfficeEvents.boss_swing(result, _cfg)
