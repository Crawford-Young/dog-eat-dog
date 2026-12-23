extends GutTest

## The cue table and what a verdict sounds like (#11).

const CUES: Array[String] = ["hit", "miss", "stamp", "low_timer", "alarm", "phone"]


func test_the_table_has_every_cue_and_its_sound_loads() -> void:
	assert_eq(SoundCues.names(), CUES)
	for cue in CUES:
		assert_eq(SoundCues.path(cue), "res://assets/sfx/%s.wav" % cue)
		assert_not_null(SoundCues.stream(cue), cue)


func test_each_verdict_has_its_own_sound() -> void:
	assert_eq(SoundCues.for_verdict(Verdict.HIT), "hit")
	assert_eq(SoundCues.for_verdict(Verdict.MISS), "miss")
	assert_eq(SoundCues.for_verdict(Verdict.SKIP), "stamp")
	assert_eq(SoundCues.for_verdict(""), "", "a slot that is no game has no verdict")
