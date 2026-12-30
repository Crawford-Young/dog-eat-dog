class_name League
extends RefCounted

## The job's standing (#19): one league table per role, in a pyramid. The dog
## sits among seeded coworkers, ranked by reputation (ranks only; the number is
## never shown). Each day every coworker posts a day of their own, their skill
## give or take league_day_drift, and rolls toward it by the weight a whole work
## day moves the dog, so both sides of the table share one recency. Each title
## word is a rung within the role (evening ride ruling 2026-10-15: "every time
## you are promoted you get a raise even within mailroom"). At a season's end
## the top seats go up a role, the middle earns the next word and its raise,
## and the rung's drop zone loses the newest word and its raise, or, with no
## word to lose, goes down a role. Plain mailroom is the floor: its bottom
## seats earn nothing (re-ride ruling 2026-10-15, "Nothing (Recommended)").
## Pure: its randomness is the RNG handed to start().

## The roles, bottom up, as data (user rulings 2026-10-14 and 2026-10-15).
## GameState.rank indexes it; pay() is the rung's pay. A season's bottom
## `relegate` seats go down a role, and a titled rung's bottom `strip` seats
## lose a word instead. The mailroom relegates nobody (ride ruling 2026-10-15:
## "thats the lowest you can go"), so only its titled rungs have a drop zone;
## plain mailroom's bottom `unrewarded` seats just miss the next word.
const ROLES: Array[Dictionary] = [
	{"name": "mailroom", "seats": 8, "season_days": 1, "promote": 2, "relegate": 0, "strip": 2,
			"unrewarded": 2},
	{"name": "junior", "seats": 6, "season_days": 2, "promote": 1, "relegate": 2, "strip": 2,
			"unrewarded": 0},
	{"name": "associate", "seats": 4, "season_days": 3, "promote": 0, "relegate": 2, "strip": 2,
			"unrewarded": 0},
]
const NAMES: Array[String] = [
	"Biscuit", "Pepper", "Nugget", "Waffles", "Ziggy", "Pickles", "Gus", "Mochi",
	"Bean", "Tofu", "Pretzel", "Noodle", "Rocco", "Luna", "Bruno", "Clover",
	"Juniper", "Taco", "Dumpling", "Scout",
]
## Each mid-table season puts the next word in front of the title, with a raise.
const TITLE_WORDS: Array[String] = ["senior", "lead", "principal", "chief", "global"]
## Seats moved, for the HUD and the summary's table. Plain text (ruled
## 2026-10-15): ▲ and ▼ draw in neither bundled font.
const SEAT_UP := "+%d"
const SEAT_DOWN := "-%d"

## The role this table is for: the dog's GameState.rank at its last close.
var role := 0
## The day of the season being played, 1-based.
var day := 1
## One {name, skill, reputation} per coworker. Skill is where their days centre.
var coworkers: Array[Dictionary] = []
var title_words := 0
## The dog's seat (1 is the top) as of the last close, or of the start, and the
## seats it moved at that close (up is positive).
var seat := 0
var moved := 0
## The last close as close_day returned it, for the summary; empty before one.
var last_close := {}
var _rng: RandomNumberGenerator


static func role_name(role_index: int) -> String:
	return ROLES[role_index].name


## The role's name behind its stacked title words, newest first.
static func title(role_index: int, words: int) -> String:
	var parts: Array[String] = []
	for i in range(mini(words, TITLE_WORDS.size()) - 1, -1, -1):
		parts.append(TITLE_WORDS[i])
	parts.append(role_name(role_index))
	return " ".join(parts)


## Seats moved as text, "" for none.
static func move_text(seats_moved: int) -> String:
	if seats_moved == 0:
		return ""
	return (SEAT_UP if seats_moved > 0 else SEAT_DOWN) % absi(seats_moved)


## The rung's day of pay: the role's salary plus, per word, 1 / (TITLE_WORDS + 1)
## of the gap up to the next role's, so a role promotion still pays more than
## any title. The top role has no next role; its gap is the one below it.
static func pay(role_index: int, words: int, cfg: BalanceConfig) -> int:
	var salaries := cfg.salaries
	var next_up := role_index + 1 if role_index + 1 < salaries.size() else role_index
	var gap: int = salaries[next_up] - salaries[next_up - 1]
	var rungs := mini(words, TITLE_WORDS.size())
	return salaries[role_index] + floori(float(gap * rungs) / (TITLE_WORDS.size() + 1))


## The seats at the bottom of the rung that drop at a season's end: a titled
## rung's strip seats, else the role's relegation seats.
static func drop_zone(role_index: int, words: int) -> int:
	var spec: Dictionary = ROLES[role_index]
	return spec.strip if words > 0 else spec.relegate


## Seats the dog in `role_index`'s league, holding `reputation`.
func start(role_index: int, reputation: float, cfg: BalanceConfig,
		rng: RandomNumberGenerator) -> void:
	_rng = rng
	_seat_in(role_index, reputation, cfg)


## Where the coworkers' stream stands, and a table going on from there: the save
## (RunSave) copies the rest.
func dice() -> Array[int]:
	return RngSource.dice_of(_rng)


func resume(dice_were: Array[int]) -> void:
	_rng = RngSource.stream_at(dice_were)


func seats() -> int:
	return ROLES[role].seats


func season_days() -> int:
	return ROLES[role].season_days


## Every seat, best first, as {name, you}. A tie goes to the coworker.
func table(reputation: float) -> Array[Dictionary]:
	var ranked: Array[Dictionary] = []
	for coworker in coworkers:
		ranked.append({"name": coworker.name, "you": false, "reputation": coworker.reputation})
	ranked.append({"name": "YOU", "you": true, "reputation": reputation})
	ranked.sort_custom(_ahead)
	var rows: Array[Dictionary] = []
	for row in ranked:
		rows.append({"name": row.name, "you": row.you})
	return rows


func seat_of(reputation: float) -> int:
	var rows := table(reputation)
	for i in rows.size():
		if rows[i].you:
			return i + 1
	return rows.size()


## Ends one league day: the coworkers post theirs, the dog's reputation stands
## as today left it (a sick day posts nothing), and the seats are counted. On a
## season's last day the season settles: up a role, a word more or less, or
## down a role. Sets state.warning for tomorrow morning. Returns the close,
## which carries the title the day was played under, from before the settle.
func close_day(state: GameState, cfg: BalanceConfig) -> Dictionary:
	var weight := cfg.reputation_day_weight()
	for coworker in coworkers:
		var posted := clampf(
			coworker.skill + _rng.randf_range(-cfg.league_day_drift, cfg.league_day_drift),
			0.0, 1.0)
		coworker.reputation = lerpf(coworker.reputation, posted, weight)
	var now := seat_of(state.reputation)
	moved = seat - now
	seat = now
	var events: Array[String] = []
	var close := {
		"run_day": state.day,
		"role": role,
		"title_words": title_words,
		"day": day,
		"days": season_days(),
		"rows": table(state.reputation),
		"seat": seat,
		"moved": moved,
		"season_end": day >= season_days(),
		"events": events,
	}
	state.warning = false
	if close.season_end:
		var settled := _settle(state, cfg)
		if settled != "":
			events.append(settled)
	else:
		day += 1
		# The telegraph (ruling 2026-10-15): the morning of a season's last
		# day warns a dog sitting in its rung's drop zone. Plain mailroom has
		# no zone, and the mailroom's one-day season no morning before its last.
		state.warning = day == season_days() and _dropping(seat)
	last_close = close
	return close


## A season's end, from the seat the dog finished in, as its event; "" for a
## mid-table finish under a title already at its last word, or a plain floor
## rung's bottom seats, which change nothing to announce. The drop zone
## strips a word, with its raise, and the dog stays at the table; with no word
## to lose it goes down a role.
func _settle(state: GameState, cfg: BalanceConfig) -> String:
	var spec: Dictionary = ROLES[role]
	if seat <= spec.promote and role < ROLES.size() - 1:
		state.rank = role + 1
		_seat_in(state.rank, state.reputation, cfg)
		return "promoted"
	day = 1
	if _dropping(seat):
		if title_words > 0:
			title_words -= 1
			return "title_stripped"
		state.rank = role - 1
		_seat_in(state.rank, state.reputation, cfg)
		return "relegated"
	if title_words == 0 and seat > seats() - spec.unrewarded:
		return ""
	if title_words == TITLE_WORDS.size():
		return ""
	title_words += 1
	return "title_inflation"


func _dropping(at_seat: int) -> bool:
	return at_seat > seats() - drop_zone(role, title_words)


## A fresh table for `role_index`: new coworkers seeded around the role's
## league_skill_base (higher for each role up, so a promotion lands low), day 1
## of a season, no title words, no movement.
func _seat_in(role_index: int, reputation: float, cfg: BalanceConfig) -> void:
	role = role_index
	day = 1
	title_words = 0
	moved = 0
	coworkers.clear()
	var names := NAMES.duplicate()
	# Fisher-Yates on the league's own RNG: Array.shuffle() would draw on the
	# global one, which no seed reproduces.
	for i in range(names.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap: String = names[i]
		names[i] = names[j]
		names[j] = swap
	var base: float = cfg.league_skill_base[role]
	for i in seats() - 1:
		var skill := clampf(
			base + _rng.randf_range(-cfg.league_skill_spread, cfg.league_skill_spread), 0.0, 1.0)
		coworkers.append({"name": names[i], "skill": skill, "reputation": skill})
	seat = seat_of(reputation)


static func _ahead(a: Dictionary, b: Dictionary) -> bool:
	if a.reputation != b.reputation:
		return a.reputation > b.reputation
	if a.you != b.you:
		return b.you
	return a.name < b.name
