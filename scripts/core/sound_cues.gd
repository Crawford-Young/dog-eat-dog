class_name SoundCues
extends RefCounted

## Every sound in the game and what earns it (#11). Pure table; SoundBox plays
## them and tools/make_sfx.gd makes the files. A cue only ever repeats what is
## already on screen, and "" means no sound. The office's news stamps are silent
## (#19), but for a promotion's fanfare: one of the three below, or none, as
## BalanceConfig.promotion_fanfare says.

const ROOT := "res://assets/sfx"
const HIT := "hit"
const MISS := "miss"
const STAMP := "stamp"
const LOW_TIMER := "low_timer"
const ALARM := "alarm"
const PHONE := "phone"
const FANFARE_RISING := "fanfare_rising"
const FANFARE_TADA := "fanfare_tada"
const FANFARE_DEFLATED := "fanfare_deflated"
## Loaded with the script, so the first one never stalls a frame.
const STREAMS := {
	HIT: preload("res://assets/sfx/hit.wav"),
	MISS: preload("res://assets/sfx/miss.wav"),
	STAMP: preload("res://assets/sfx/stamp.wav"),
	LOW_TIMER: preload("res://assets/sfx/low_timer.wav"),
	ALARM: preload("res://assets/sfx/alarm.wav"),
	PHONE: preload("res://assets/sfx/phone.wav"),
	FANFARE_RISING: preload("res://assets/sfx/fanfare_rising.wav"),
	FANFARE_TADA: preload("res://assets/sfx/fanfare_tada.wav"),
	FANFARE_DEFLATED: preload("res://assets/sfx/fanfare_deflated.wav"),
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
