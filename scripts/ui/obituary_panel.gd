class_name ObituaryPanel
extends Control

## The career obituary on the ending screen (issue #27): the headline, typed, and
## every dumb way with its tally. Mouse-transparent, with the bottom of the
## screen left free for the host's own button.
##
## setup(): obituary (an Obituary).

## The most there is room for. Today's games can only lose in 24 different ways,
## so the closing line is for a list that has since grown.
const MAX_LINES := 24
const SEALED := "Further incidents sealed by HR"
## Up to this many read as one centred column in a bigger font.
const ONE_COLUMN := 10
const BIG_FONT := 26
const SMALL_FONT := 18
const INK := Color(0.17, 0.18, 0.22)

@onready var _headline: Label = %HeadlineLabel
@onready var _columns: HBoxContainer = %Columns
@onready var _typewriter: TypewriterLabel = %Typewriter


func _ready() -> void:
	_typewriter.bind(_headline)


func setup(params: Dictionary) -> void:
	var obituary: Obituary = params.obituary
	_typewriter.play(obituary.headline())
	for column in _columns.get_children():
		column.free()
	var lines := obituary.lines()
	if lines.size() > MAX_LINES:
		lines = lines.slice(0, MAX_LINES - 1)
		lines.append(SEALED)
	if lines.size() <= ONE_COLUMN:
		_add_column(lines, BIG_FONT, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var half := ceili(lines.size() / 2.0)
	_add_column(lines.slice(0, half), SMALL_FONT, HORIZONTAL_ALIGNMENT_LEFT)
	_add_column(lines.slice(half), SMALL_FONT, HORIZONTAL_ALIGNMENT_LEFT)


func _add_column(lines: Array[String], font_size: int, align: HorizontalAlignment) -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for line in lines:
		var label := Label.new()
		label.text = line
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = align
		label.add_theme_font_size_override(&"font_size", font_size)
		label.add_theme_color_override(&"font_color", INK)
		column.add_child(label)
	_columns.add_child(column)
