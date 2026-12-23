class_name SoundCues
extends RefCounted

## Every sound in the game and what earns it (#11). Pure table; SoundBox plays
## them and tools/make_sfx.gd makes the files. A cue only ever repeats what is
## already on screen, and "" means no sound. The office's news has none: its
## stamps are silent (#19).

const ROOT := "res://assets/sfx"
const HIT := "hit"
const MISS := "miss"
const STAMP := "stamp"
const LOW_TIMER := "low_timer"
const ALARM := "alarm"
const PHONE := "phone"
## Loaded with the script, so the first one never stalls a frame.
const STREAMS := {
	HIT: preload("res://assets/sfx/hit.wav"),
	MISS: preload("res://assets/sfx/miss.wav"),
	STAMP: preload("res://assets/sfx/stamp.wav"),
	LOW_TIMER: preload("res://assets/sfx/low_timer.wav"),
	ALARM: preload("res://assets/sfx/alarm.wav"),
	PHONE: preload("res://assets/sfx/phone.wav"),
}


static func names() -> Array[String]:
	return Array(STREAMS.keys(), TYPE_STRING, "", null)


static func path(cue: String) -> String:
	return "%s/%s.wav" % [ROOT, cue]


static func stream(cue: String) -> AudioStream:
	return STREAMS[cue]


## A skip gets the dull stamp; a slot with no verdict gets nothing.
static func for_verdict(verdict: String) -> String:
	match verdict:
		Verdict.HIT:
			return HIT
		Verdict.MISS:
			return MISS
		Verdict.SKIP:
			return STAMP
	return ""
