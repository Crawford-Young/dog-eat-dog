class_name MicrogameTable
extends RefCounted

## Every microgame, as data (issue #27). A row is copy, art slots and the verb
## that plays it; its numbers are BalanceConfig's micro_seconds and
## micro_params, under the same key. A loss is always a career or social
## humiliation, never slapstick (user ruling 2026-10-14), so nobody is dropped
## at the trust fall and nothing falls off the desk.

const FUN_NIGHT := "fun_night"
const HAZARD := "hazard"
const BOSS := "boss"

const ROWS := {
	# --- mandatory fun ---
	"mini_golf": {
		"group": FUN_NIGHT,
		"verb": "hold",
		"prompt": "Putt it gently",
		"stamp": "IN THE COFFEE",
		"win_line": "In the hole. One person clapped, once.",
		"gag": "☕",
		"dumb_way": "Sank the putt in the director's coffee",
		"props": {"ball": "⚪", "hole": "⛳", "golfer": "🏌", "coffee": "☕"},
	},
	"bowling": {
		"group": FUN_NIGHT,
		"verb": "aim",
		"prompt": "Bowl a strike",
		"stamp": "GUTTER BALL",
		"win_line": "A strike. Finance wants it itemized.",
		"gag": "🤦",
		"dumb_way": "Threw the gutter ball that made the company newsletter",
		"props": {"ball": "🎳", "pins": "🧍"},
	},
	"trust_fall": {
		"group": FUN_NIGHT,
		"verb": "hands_off",
		"prompt": "Do not flinch",
		"stamp": "TRUST ISSUES",
		"win_line": "Caught, by procurement of all people.",
		"gag": "😬",
		"dumb_way": "Backed out of the trust fall, citing trust",
		"props": {"faller": "🕴", "team": "👥"},
	},
	"karaoke": {
		"group": FUN_NIGHT,
		"verb": "tap",
		"prompt": "Hit every note",
		"stamp": "WENT FLAT",
		"win_line": "In tune. Now they will ask every year.",
		"gag": "🙉",
		"dumb_way": "Went flat on the boss's favorite power ballad",
		"props": {"note": "🎵", "singer": "🎤"},
	},
	"potluck": {
		"group": FUN_NIGHT,
		"verb": "pick",
		"prompt": "Praise the boss's pie",
		"stamp": "SNUBBED THE PIE",
		"win_line": "The boss nodded. It was the right pie.",
		"gag": "😳",
		"dumb_way": "Praised everything at the potluck but the boss's pie",
		"props": {"right": "🥧", "wrong_a": "🍰", "wrong_b": "🍕", "wrong_c": "🥞"},
	},
	"escape_room": {
		"group": FUN_NIGHT,
		"verb": "mash",
		"prompt": "Get the door open",
		"stamp": "IT SAID PUSH",
		"win_line": "Out. The team is still brainstorming.",
		"gag": "🚪",
		"dumb_way": "Pulled a push door for the whole escape room",
		"props": {"door": "🚪", "lock": "🔒"},
	},
	# --- office hazards ---
	"printer": {
		"group": HAZARD,
		"verb": "mash",
		"prompt": "Unjam the printer",
		"stamp": "PRINTED THE CHAT",
		"win_line": "It prints. It will remember this.",
		"gag": "📠",
		"dumb_way": "Printed the private group chat, in color, for everyone",
		"props": {"printer": "🖨", "paper": "📄"},
	},
	"standing_desk": {
		"group": HAZARD,
		"verb": "hold",
		"prompt": "Raise it, then stop",
		"stamp": "PAJAMA PANTS",
		"win_line": "Standing, visibly. That was the point.",
		"gag": "👖",
		"dumb_way": "Raised the desk past the pajama pants, camera on",
		"props": {"desk": "💻", "dog": "🐶", "pants": "👖"},
	},
	"reply_all": {
		"group": HAZARD,
		"verb": "hands_off",
		"prompt": "Do not reply all",
		"stamp": "REPLIED ALL",
		"win_line": "Silence. Your best work this quarter.",
		"gag": "📧",
		"dumb_way": "Replied all to the reply-all apology",
		"props": {"button": "📧", "storm": "📨"},
	},
	"microwave_fish": {
		"group": HAZARD,
		"verb": "tap",
		"prompt": "Open it just in time",
		"stamp": "IT WAS FISH",
		"win_line": "No ding, no smell, no witnesses.",
		"gag": "🐟",
		"dumb_way": "Microwaved fish on the day of the client visit",
		"props": {"fish": "🐟", "ding": "🔔"},
	},
	"fire_drill": {
		"group": HAZARD,
		"verb": "pick",
		"prompt": "Just take the exit",
		"stamp": "SAVED THE MUFFIN",
		"win_line": "Outside. The headcount says you exist.",
		"gag": "🧁",
		"dumb_way": "Held up the fire drill to go back for a muffin",
		"props": {"right": "🚪", "wrong_a": "🧁", "wrong_b": "💻", "wrong_c": "☕"},
	},
	# --- the boss ---
	"boss_walks_by": {
		"group": BOSS,
		"verb": "tap",
		"prompt": "Hide the game",
		"stamp": "SEEN PLAYING",
		"win_line": "Just you and a spreadsheet. Convincing.",
		"gag": "👀",
		"dumb_way": "Showed the boss a personal best, in the wrong window",
		"props": {"boss": "👔", "game": "🎮", "cover": "📊"},
	},
}


## The keys of `group`'s microgames, in table order.
static func keys(group: String) -> Array[String]:
	var out: Array[String] = []
	for key: String in ROWS:
		if ROWS[key].group == group:
			out.append(key)
	return out


## The row under `key`, tuned by `cfg`; null for a key with no row.
static func spec(key: String, cfg: BalanceConfig) -> MicrogameSpec:
	if not ROWS.has(key):
		return null
	var row: Dictionary = ROWS[key]
	var out := MicrogameSpec.new()
	out.key = key
	out.group = row.group
	out.verb = row.verb
	out.prompt = row.prompt
	out.stamp = row.stamp
	out.win_line = row.win_line
	out.dumb_way = row.dumb_way
	out.gag = row.gag
	out.props = row.props.duplicate()
	out.seconds = cfg.micro_seconds[key]
	out.params = cfg.micro_params[key].duplicate(true)
	return out


## The obituary line for losing `key`; "" for a key with no row.
static func dumb_way(key: String) -> String:
	return ROWS[key].dumb_way if ROWS.has(key) else ""
