class_name Lessons

## Day 1's lessons (#29): what each game wants, in a few words. Pure data, one
## row per lesson key. `words` is the input, `more` the one rule worth knowing,
## `demo` a LessonDemo drawing with its `props` ([art slot, placeholder], plus
## the game's art folder when the slot is a game's own, so the card shows the
## picture the game does), and `close` the LessonGesture that ends it. Words
## name only inputs the scene takes: check the scene's input handler before
## editing one. "{home_by}" is a time text() reads from the config.

const ROWS := {
	"wake": {
		"words": "mash space to get up",
		"more": "before the alarm gives up on you",
		"demo": "mash", "close": "space",
	},
	"brush": {
		"words": "swipe the mouse left and right",
		"more": "that is brushing. fill the bar",
		"demo": "swipe", "close": "swipe", "props": [["mouse", "🖱️"]],
	},
	"shower": {
		"words": "circle the mouse on the stink",
		"more": "no clicking. round and round until it is gone",
		"demo": "circle", "close": "circle", "props": [["cloud", "💨", "shower"], ["mouse", "🖱️"]],
	},
	"clothes": {
		"words": "drag the clothes onto the dog",
		"more": "pants before shoes",
		"demo": "drag", "close": "click", "props": [["dog", "🐕", "clothes"], ["shirt", "👕", "clothes"], ["hand", "👆"]],
	},
	"breakfast": {
		"words": "space when the marker is on the plate",
		"more": "or click. once per dish",
		"demo": "beat", "close": "space",
	},
	"drive": {
		"words": "change lanes with A and D",
		"more": "or the arrows. traffic only slows you down",
		"demo": "steer", "close": "steer", "props": [["player", "🚗", "drive"]],
	},
	"drive_home": {
		"words": "be home by {home_by}",
		"more": "steer with A or D. a slow drive means a later bedtime",
		"demo": "steer", "close": "steer", "props": [["player", "🚗", "drive"]],
	},
	"work_am": {
		"words": "type the word",
		"more": "before its bar runs out",
		"demo": "type", "close": "type",
	},
	"lunch": {
		"words": "nod or shake at what you hear",
		"more": "friendly talk gets a nod, an outrage a shake, a sigh nothing",
		"demo": "nod", "close": "nod", "props": [["mouse", "🖱️"], ["mouse", "🖱️"]],
	},
	"work_pm": {
		"words": "A replies, D trashes",
		"more": "or the arrows. reply to work, trash the junk",
		"demo": "sort", "close": "steer",
		"props": [["reply", "📤", "work_pm"], ["trash", "🗑️", "work_pm"],
				["report", "📊", "work_pm"], ["jackpot", "🎰", "work_pm"]],
	},
	"cooking_tap": {
		"words": "press space in the green",
		"more": "or click, as the food falls through it",
		"demo": "beat", "close": "space",
	},
	"cooking_circle": {
		"words": "hold click and circle the mouse",
		"more": "let go in the green",
		"demo": "stir", "close": "click", "props": [["mouse", "🖱️"]],
	},
	"cooking_hold": {
		"words": "hold space, let go in the green",
		"more": "or hold click",
		"demo": "hold", "close": "space",
	},
	"freetime": {
		"words": "the cursor drifts. push the mouse",
		"more": "rest on a tile and it plays. no click needed",
		"demo": "pull", "close": "glide", "props": [["games", "🎮", "freetime"]],
	},
	"evening_logoff": {
		"words": "log off to go to bed",
		"more": "push the cursor there and click",
		"demo": "press", "close": "click", "button": "log off",
	},
	"evening_games": {
		"words": "games: win and wake up brighter",
		"more": "lose and you wake up worse. either way it gets late",
		"demo": "show", "close": "click", "props": [["games", "🎮", "freetime"]],
	},
	"evening_doomscroll": {
		"words": "scrolling: short, and mostly bad",
		"more": "whatever you play last pulls harder",
		"demo": "show", "close": "click", "props": [["doomscroll", "📱", "freetime"]],
	},
	"evening_episode": {
		"words": "the next episode plays itself",
		"more": "click cancel before the bar runs out",
		"demo": "press", "close": "click", "button": "cancel",
	},
	"evening_book": {
		"words": "a book: quick, and good for you",
		"more": "it may put you straight to sleep",
		"demo": "show", "close": "click", "props": [["book", "📖", "freetime"]],
	},
	"evening_friends": {
		"words": "friends: the office hears about it",
		"more": "a good night helps your reputation, a bad one hurts it",
		"demo": "show", "close": "click", "props": [["friends", "🍻", "freetime"]],
	},
}


## The row a slot's game is teaching: its own `lesson` when it names one, else
## the slot itself. "" when there is nothing to teach.
static func key_for(slot: String, lesson: String) -> String:
	var key := lesson if lesson != "" else slot
	return key if ROWS.has(key) else ""


## A row's `words` or `more` as the card shows it, its times filled in.
static func text(key: String, line: String, cfg: BalanceConfig) -> String:
	return (ROWS[key][line] as String).format(
			{"home_by": DayClock.format_minutes(cfg.home_by_minutes)})
