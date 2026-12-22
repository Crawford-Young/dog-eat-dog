class_name FreetimeActivities
extends RefCounted

## What one evening activity costs and pays (issue #20). There is no mood stat:
## the solo kinds gamble on tomorrow's energy, friends on the job's reputation,
## and every one of them costs bedtime. Each kind's trap is in its odds here
## (doomscroll is cheap and leans bad, friends hide the bill) or in
## EveningSession (the pull, the episode autoplay).
##
## A roll only describes what happened. game.gd spends the minutes, and the
## swings land through the day's own energy and reputation paths.

const GAMES := "games"
const DOOMSCROLL := "doomscroll"
const EPISODE := "episode"
const BOOK := "book"
const FRIENDS := "friends"
const KINDS: Array[String] = [GAMES, DOOMSCROLL, EPISODE, BOOK, FRIENDS]

## What the title card says the dog is doing, and with what. No digits: they
## would read as a price or a payout.
const HEADERS := {
	GAMES: "now playing",
	DOOMSCROLL: "now scrolling",
	EPISODE: "now watching",
	BOOK: "now reading",
	FRIENDS: "now out",
}
const TITLES := {
	GAMES: [
		"Bark Souls III",
		"Kibble Kingdoms",
		"Space Fetch: Zero G",
		"Night of the Living Squirrels",
		"Just One More Hand",
		"Clash of Collars",
		"Jurassic Bark",
		"Super Sniffer Bros.",
		"Startup Tycoon: Series B",
		"Fetch League: Ranked",
		"The Wizard of Paws",
		"Spreadsheet Simulator",
	],
	DOOMSCROLL: [
		"everyone's holiday photos",
		"a thread about your industry",
		"strangers, arguing",
		"somebody's promotion post",
		"news, but worse",
	],
	EPISODE: [
		"The Great British Bark Off",
		"Better Call Paul",
		"Law & Odour",
		"Keeping Up With The Corgis",
		"The Office Dog",
	],
	BOOK: [
		"Of Mice and Mutts",
		"The Subtle Art of Fetch",
		"Who Moved My Bone?",
		"War and Fleas",
		"The Great Catsby",
	],
	FRIENDS: [
		"one drink with the pack",
		"trivia night, wrong answers only",
		"karaoke. you did not suggest it",
		"dinner at somebody's new flat",
	],
}

## The outcome in words, by which way it went: the player never sees a swing.
## Every kind has both sides, even the ones that only pay today, so a retune
## below zero cannot run out of copy.
const LINES := {
	GAMES: {
		"good": [
			"you won one. nobody saw it.",
			"a clean win. the lobby said nothing.",
			"top of the table. it resets tomorrow.",
		],
		"bad": [
			"you lost to somebody's nephew.",
			"your team asked if you were new.",
			"the whole lobby heard you sigh.",
		],
	},
	DOOMSCROLL: {
		"good": [
			"a cat in a tie. worth it.",
			"one good post. you even smiled.",
		],
		"bad": [
			"nobody liked your post.",
			"your old intern is a director now.",
			"you read the comments.",
			"everyone is on holiday but you.",
		],
	},
	EPISODE: {
		"good": [
			"that episode was a cliffhanger.",
			"the good one. everyone was right.",
			"they finally kissed. you feel things.",
		],
		"bad": [
			"it was a clip show.",
			"they wrote out the only nice one.",
		],
	},
	BOOK: {
		"good": [
			"a whole chapter. you followed most of it.",
			"you read a page twice. it was nice.",
			"quiet. you had forgotten quiet.",
		],
		"bad": [
			"the chapter was about work.",
			"the hero is younger than you.",
		],
	},
	FRIENDS: {
		"good": [
			"somebody put in a good word for you.",
			"you were funny. the office will hear.",
			"a friend of a friend knows your boss. it went well.",
		],
		"bad": [
			"your boss impression made the group chat.",
			"somebody there works in your building.",
			"you got quoted. out of context.",
		],
	},
}
## The book winning: these replace its own lines when it ends the night.
const ASLEEP_LINES: Array[String] = [
	"you are asleep before the chapter is.",
	"you rest your eyes for one second.",
	"the book closes itself.",
]


## One go at `kind`: {kind, minutes, energy_swing, reputation_swing, line,
## ends_night}. `odds` is Difficulty.evening_odds. Every key is always there, and
## the swing a kind does not gamble on stays 0, so a host never asks which kind it
## got. {} for an unknown kind.
static func roll(kind: String, odds: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if not kind in KINDS:
		return {}
	var o: Dictionary = odds[kind]
	var minutes: float = o.get("minutes", 0.0)
	var energy := 0.0
	var reputation := 0.0
	var asleep := false
	match kind:
		GAMES:
			energy = o.energy_swing if _hits(o.good_chance, rng) else -o.energy_swing
		DOOMSCROLL:
			energy = o.energy_gain if _hits(o.good_chance, rng) else -o.energy_loss
		EPISODE:
			energy = rng.randf_range(o.energy_min, o.energy_max)
		BOOK:
			asleep = _hits(o.asleep_chance, rng)
			if asleep:
				minutes = o.asleep_minutes
			energy = o.energy
		FRIENDS:
			minutes = float(rng.randi_range(o.minutes_min, o.minutes_max))
			reputation = rng.randf_range(o.reputation_min, o.reputation_max)
			if not _hits(o.good_chance, rng):
				reputation = -reputation
	var lines: Array = LINES[kind]["bad" if energy + reputation < 0.0 else "good"]
	if asleep:
		lines = ASLEEP_LINES
	return {
		"kind": kind,
		"minutes": minutes,
		"energy_swing": energy,
		"reputation_swing": reputation,
		"line": lines[rng.randi_range(0, lines.size() - 1)],
		"ends_night": asleep,
	}


static func _hits(chance: float, rng: RandomNumberGenerator) -> bool:
	return rng.randf() < chance
