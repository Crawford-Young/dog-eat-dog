class_name DaySummary
extends PanelContainer

## The end-of-day screen (#19): the day's money, the league table its close
## left, and the dog's own lines, with what tomorrow threatens last. The
## numbers and the table are data, so they are up at once; the prose types
## itself out, a line at a time, and never holds the next day back.
##
## setup(): day, pay, cost, sick, close (as League.close_day returns it, or
## empty for no table), dog_state, stink, wobble, text_speed.

signal next_day

const NO_PAY := "no pay today. the blanket understood."
const STINK := "the stink kept its own desk chair today"
const WOBBLE := "the dog can barely lift its head. tomorrow might not happen."
## A settled season's table. The pay and the HUD already carry the title that
## season earned, so its own table has to read as over.
const FINAL := "final table"
## The zones' dividers. A titled rung's bottom seats lose their newest word and
## stay at the table, so only a plain rung's zone is relegation.
const PROMOTION := "promotion"
const RELEGATION := "relegation"
const TITLE_LOSS := "lose a title word"
const UP_COLOR := Color(0.45, 0.9, 0.45)
const DOWN_COLOR := Color(1.0, 0.45, 0.4)
const PLAIN_COLOR := Color(1.0, 1.0, 1.0)
## The dog's row is a light strip with dark ink.
const DOG_FILL := Color(1.0, 0.93, 0.75)
const DOG_INK := Color(0.15, 0.13, 0.1)
const SEAT_WIDTH := 28.0
const ROW_PADDING := 8

## The prose lines, in the order they type.
@onready var _lines: Array[Label] = [%NoPay, %Dog, %Stink, %Wobble]
var _typers := {}
## Typers whose line is still to come, held until the one before is done.
var _waiting: Array[TypewriterLabel] = []


func _ready() -> void:
	for line in _lines:
		var typer := TypewriterLabel.new()
		add_child(typer)
		typer.bind(line, true)
		typer.completed.connect(_type_next)
		_typers[line] = typer
	($NextDayButton as Button).pressed.connect(_on_next_day_pressed)


## Hiding a panel lets go of a mouse button held on it, which presses its button
## again inside the first press. A hidden summary starts no day.
func _on_next_day_pressed() -> void:
	if is_visible_in_tree():
		next_day.emit()


func setup(params: Dictionary) -> void:
	%Title.text = "day %d done" % params.day
	%Pay.visible = not params.sick
	%PayAmount.text = "+%d" % params.pay
	%CostAmount.text = "-%d" % params.cost if params.cost > 0 else "0"
	%Table.visible = not params.close.is_empty()
	if not params.close.is_empty():
		_show_table(params.close)
	_type_lines({
		%NoPay: NO_PAY if params.sick else "",
		%Dog: "dog is %s" % params.dog_state,
		%Stink: STINK if params.stink else "",
		%Wobble: WOBBLE if params.wobble else "",
	}, params.text_speed)


## Lays every line out unread, hides the empty ones, and types the first.
func _type_lines(texts: Dictionary, text_speed: float) -> void:
	_waiting.clear()
	for line in _lines:
		var typer: TypewriterLabel = _typers[line]
		line.visible = texts[line] != ""
		typer.play(texts[line], text_speed)
		typer.set_process(false)
		if line.visible:
			_waiting.append(typer)
	_type_next()


func _type_next() -> void:
	if not _waiting.is_empty():
		_waiting.pop_front().set_process(true)


## The table of the rung the season was played on (ruling 2026-10-15): its
## title from before the settle, then every seat, best first, with no
## reputation number. The seats in a zone share its divider's colour.
func _show_table(close: Dictionary) -> void:
	%League.text = League.title(close.role, close.title_words).to_upper()
	%Season.text = FINAL if close.season_end else "day %d of %d" % [close.day, close.days]
	for row in %Rows.get_children():
		row.free()
	var promote: int = League.ROLES[close.role].promote
	var stay: int = close.rows.size() - League.drop_zone(close.role, close.title_words)
	for i in close.rows.size():
		var color := UP_COLOR if i < promote else DOWN_COLOR if i >= stay else PLAIN_COLOR
		if i == stay:
			_add_divider(TITLE_LOSS if close.title_words > 0 else RELEGATION, DOWN_COLOR)
		_add_row(i + 1, close.rows[i], color, close.moved)
		if i + 1 == promote:
			_add_divider(PROMOTION, UP_COLOR)


## One seat: its number, the name, and, on the dog's own row, the seats moved.
func _add_row(seat: int, row: Dictionary, color: Color, moved: int) -> void:
	var cells := HBoxContainer.new()
	cells.mouse_filter = MOUSE_FILTER_IGNORE
	cells.add_theme_constant_override(&"separation", 14)
	var number := _add_cell(cells, str(seat), DOG_INK if row.you else color)
	number.custom_minimum_size.x = SEAT_WIDTH
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var label := _add_cell(cells, row.name, DOG_INK if row.you else PLAIN_COLOR)
	label.name = "Name"
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	if row.you:
		_add_cell(cells, League.move_text(moved), DOG_INK)
	var strip: Container = PanelContainer.new() if row.you else MarginContainer.new()
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	if row.you:
		var fill := StyleBoxFlat.new()
		fill.bg_color = DOG_FILL
		fill.set_corner_radius_all(4)
		fill.content_margin_left = ROW_PADDING
		fill.content_margin_right = ROW_PADDING
		strip.add_theme_stylebox_override(&"panel", fill)
	else:
		strip.add_theme_constant_override(&"margin_left", ROW_PADDING)
		strip.add_theme_constant_override(&"margin_right", ROW_PADDING)
	strip.add_child(cells)
	%Rows.add_child(strip)


## A zone's edge: its name in the middle of a drawn line. The seats above a
## promotion line go up; the seats below the other one drop.
func _add_divider(text: String, color: Color) -> void:
	var divider := HBoxContainer.new()
	divider.mouse_filter = MOUSE_FILTER_IGNORE
	divider.add_theme_constant_override(&"separation", 10)
	_add_rule(divider, color)
	_add_cell(divider, text, color).add_theme_font_size_override(&"font_size", 13)
	_add_rule(divider, color)
	%Rows.add_child(divider)


func _add_rule(divider: Container, color: Color) -> void:
	var rule := ColorRect.new()
	rule.color = Color(color, 0.5)
	rule.custom_minimum_size.y = 2.0
	rule.size_flags_horizontal = SIZE_EXPAND_FILL
	rule.size_flags_vertical = SIZE_SHRINK_CENTER
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	divider.add_child(rule)


func _add_cell(row: Container, text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", color)
	row.add_child(label)
	return label
