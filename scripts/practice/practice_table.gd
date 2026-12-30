extends RefCounted

## Everything the practice build offers, as data. A row here is all a new entry
## needs: the list, the ?open= address, the tests and the browser check read it.
##   slot    where the day opens; "" plays whole days from the wake game
##   day     1 brings the lesson cards; any other day has none
##   energy  what the dog has left by then: medians over six 30-day runs of the
##           sharp bot (seeds 1 to 6), 73 at morning work, 35 at the drive home,
##           34 at the pan, 44 at free time, 33 at a fun night, 55 on waking from
##           day 2 on. A dog that plays well, because the question is whether the
##           game is fair and the sloppier bots reach the evening with nothing
##           left. Day 1 keeps the 65 a run starts on
##   clock   true opens the evening clock as late as home_by_minutes, which is
##           about when the sharp bot gets home (a minute earlier)
##   coffee  true means the dog had one, as those 73 did: the words are easier
##   news    true opens on the league close after the slot, not on the slot: no
##           game, only the news stamp. reputation 1 makes it a promotion
##   savings what a first day of work leaves, so day 2 can buy a coffee
##   road    the seed of a drive home that is the same cars every time. Both came
##           from a search over every lane change on 1,000 roads at this energy.
##           38 of them can't be won, by half a second in the middle case, and 92
##           is one of those. On 455 the best line is a quarter of a second early
##           (its three moves are in test_practice).
##           The search isn't kept. If the traffic, the car, the lane rules, the
##           deadline or clock_scale change, drop both entries: their names may no longer be true
##   changes what a version does to a copy of the day's numbers (see config)
## No class_name: the normal pack leaves this folder out, and the class cache
## would still name it there.

const TODAY := {"id": "today", "name": "today's"}
const PLAY := {"id": "today", "name": "play"}
const TYPING_VERSIONS := [
	TODAY,
	{"id": "gentler", "name": "a bit gentler", "changes": {"windows": 1.3}},
	{"id": "gentlest", "name": "gentler still", "changes": {"windows": 1.7}},
]
const DRIVE_VERSIONS := [
	TODAY,
	{"id": "gentler", "name": "a bit gentler", "changes": {"home_later": 1}},
	{"id": "gentlest", "name": "gentler still", "changes": {"home_later": 2}},
]

const FANFARE_VERSIONS := [
	{"id": "today", "name": "rising"},
	{"id": "tada", "name": "ta-da", "changes": {"fanfare": SoundCues.FANFARE_TADA}},
	{"id": "deflated", "name": "deflated", "changes": {"fanfare": SoundCues.FANFARE_DEFLATED}},
	{"id": "none", "name": "none", "changes": {"fanfare": ""}},
]

const ENTRIES: Array[Dictionary] = [
	{"id": "typing_mailroom", "name": "Morning typing, mailroom", "slot": "work_am", "day": 2,
			"energy": 73.0, "rank": 0, "coffee": true,
			"versions": TYPING_VERSIONS,
			"judge": "The first job. Can you read each word and get it typed?"},
	{"id": "typing_junior", "name": "Morning typing, junior", "slot": "work_am", "day": 2,
			"energy": 73.0, "rank": 1, "coffee": true,
			"versions": TYPING_VERSIONS,
			"judge": "One promotion up. Does it feel like a harder job, and a fair one?"},
	{"id": "typing_associate", "name": "Morning typing, associate", "slot": "work_am", "day": 2,
			"energy": 73.0, "rank": 2, "coffee": true,
			"versions": TYPING_VERSIONS,
			"judge": "The top job. Is it as frantic as you want it?"},
	{"id": "drive_home", "name": "The drive home", "slot": "drive_home", "day": 2,
			"energy": 35.0, "versions": DRIVE_VERSIONS,
			"judge": "Does making it home by the deadline feel close but possible?"},
	{"id": "drive_unwinnable", "name": "A drive home nobody can win", "slot": "drive_home", "day": 2,
			"energy": 35.0, "road": 92, "versions": [PLAY],
			"judge": "About 1 tired evening in 25 is like this. Bad luck, or unfair?"},
	{"id": "drive_hard", "name": "A hard drive home you can win", "slot": "drive_home", "day": 2,
			"energy": 35.0, "road": 455, "versions": [PLAY],
			"judge": "Same cars every try. Can you find the way through?"},
	{"id": "pan", "name": "The pan", "slot": "cooking", "day": 2, "energy": 34.0, "clock": true,
			"versions": [PLAY],
			"judge": "Drop, flip, stir, plate. Is it clear what each step wants, and when?"},
	{"id": "free_time", "name": "Free time", "slot": "freetime", "day": 2, "energy": 44.0,
			"clock": true, "versions": [PLAY],
			"judge": "Games, a book, friends, an episode or a scroll. Do they feel different?"},
	{"id": "fun_night", "name": "A mandatory fun night", "slot": "fun_night", "day": 4,
			"energy": 33.0, "versions": [PLAY], "changes": {"fun_night": true},
			"judge": "Three or four quick games. Do you get what each wants in time?"},
	{"id": "lesson_cards", "name": "The day 1 lesson cards", "slot": "", "day": 1,
			"energy": 65.0, "versions": [PLAY],
			"judge": "A normal first day. Does each card tell you enough to play?"},
	{"id": "full_day", "name": "A full day with sound", "slot": "", "day": 2, "energy": 55.0,
			"savings": 15, "versions": [PLAY],
			"judge": "No lessons. Do the sounds help, and does the day hang together?"},
	{"id": "promotion", "name": "A promotion", "slot": "work_pm", "day": 2, "energy": 55.0,
			"news": true, "reputation": 1.0, "versions": FANFARE_VERSIONS,
			"judge": "Which sound suits a promotion, or should it stay silent?"},
]


## The entry called `id`, or {} when there is none.
static func find(id: String) -> Dictionary:
	for entry in ENTRIES:
		if entry.id == id:
			return entry
	return {}


## The version of `entry` called `id`, or its first one.
static func version_of(entry: Dictionary, id: String) -> Dictionary:
	for version: Dictionary in entry.versions:
		if version.id == id:
			return version
	return entry.versions[0]


## [entry id, version id] a page address asks for, or [] for the list.
static func asked_for(query: String) -> Array:
	var asked := {}
	for pair in query.trim_prefix("?").split("&", false):
		asked[pair.get_slice("=", 0)] = pair.get_slice("=", 1).uri_decode()
	var entry := find(asked.get("open", ""))
	return [] if entry.is_empty() else [entry.id, version_of(entry, asked.get("version", "")).id]


## A copy of `shipped` with the entry's and the version's changes made to it.
static func config(entry: Dictionary, version: Dictionary, shipped: BalanceConfig) -> BalanceConfig:
	var cfg := shipped.duplicate() as BalanceConfig
	var changes: Dictionary = entry.get("changes", {}).merged(version.get("changes", {}))
	var windows: Array[float] = []
	for seconds in shipped.burst_word_windows:
		windows.append(seconds * changes.get("windows", 1.0))
	cfg.burst_word_windows = windows
	cfg.promotion_fanfare = changes.get("fanfare", shipped.promotion_fanfare)
	cfg.home_by_minutes += changes.get("home_later", 0)
	if changes.has("fun_night"):
		cfg.fun_night_chance = 1.0
	if entry.slot == "work_am":
		# A try is about the words, so the office stays quiet through it.
		cfg.hazard_chance = 0.0
		cfg.boss_walk_chance = 0.0
		cfg.watched_shift_chance = 0.0
	return cfg


static func new_state(entry: Dictionary, cfg: BalanceConfig) -> GameState:
	var state := GameState.new()
	state.day = maxi(entry.day, cfg.fun_night_first_day) if entry.slot == "fun_night" else entry.day
	state.rank = entry.get("rank", 0)
	state.reputation = entry.get("reputation", state.reputation)
	state.coffee_today = entry.get("coffee", false)
	state.wallet.credit(entry.get("savings", 0))
	return state


## Minutes the evening clock has run by the time the entry opens.
static func start_minutes(entry: Dictionary, cfg: BalanceConfig) -> float:
	return float(cfg.home_budget()) if entry.get("clock", false) else 0.0
