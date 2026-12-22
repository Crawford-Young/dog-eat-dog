extends GutTest

## Lunch's active listening (#19 step 3b): the coworker talks in corporate
## buzzwords, and the autoplay bot reads the live session through a public
## accessor. The cue/response rules are test_listening_session.gd; the
## speech-fits-its-window check is test_difficulty.gd.

const ListeningScene := preload("res://scenes/minigames/listening.tscn")
const Listening := preload("res://scripts/minigames/listening_minigame.gd")
## The office's buzzwords; every line of lunch talk carries at least one.
const BUZZWORDS := [
	"synergy", "circle back", "bandwidth", "move the needle", "moved the needle",
	"take this offline", "pivot", "deliverable", "leverage", "touch base",
	"low-hanging fruit", "deep dive", "align", "reply-all", "replied-all",
]
## No firing, no death, anywhere in the copy (CLAUDE.md).
const BANNED := ["fire", "fired", "die", "dead", "death", "kill"]


func _buzzwords_in(line: String) -> Array:
	var found := []
	for word in BUZZWORDS:
		if line.to_lower().contains(word):
			found.append(word)
	return found


func test_every_line_of_lunch_talk_is_buzzword_talk() -> void:
	var used := {}
	for beat in Listening.BEATS:
		var found := _buzzwords_in(beat.text)
		assert_false(found.is_empty(), "no buzzword in \"%s\"" % beat.text)
		for word in found:
			used[word] = true
	assert_gte(used.size(), 4, "the talk uses at least four buzzwords: %s" % [used.keys()])


func test_lunch_talk_never_mentions_firing_or_death() -> void:
	for beat in Listening.BEATS:
		for word in (beat.text as String).to_lower().split(" "):
			assert_false(word.strip_edges().trim_suffix(".").trim_suffix("?") in BANNED,
					"\"%s\" in \"%s\"" % [word, beat.text])


## Text only: the beats keep the timing, the cues and the emoji the game was
## tuned on (the low-tier bubble shows the emoji, not the text).
func test_the_talk_keeps_its_timing_cues_and_emoji() -> void:
	var shape := []
	for beat in Listening.BEATS:
		shape.append([beat.t, beat.cue, beat.emoji])
	assert_eq(shape, [
		[1.5, "nod", "😃 ❗❗"],
		[4.0, "none", "😩 💨"],
		[6.5, "shake", "🤯 ?!"],
		[9.0, "nod", "😊 ..."],
	])


func test_the_session_is_readable_through_its_accessor() -> void:
	var node: Minigame = ListeningScene.instantiate()
	add_child_autofree(node)
	node.setup({"window": 1.2, "tier": 4, "text_speed": 30.0})
	var session: ListeningSession = node.session()
	assert_not_null(session, "the bot reads the live session here")
	assert_true(session.active_beat().is_empty(), "nobody talks before the first beat")
	session.advance(Listening.BEATS[0].t)
	assert_eq(node.session().active_beat().text, Listening.BEATS[0].text,
			"the accessor is the live session, not a copy")
