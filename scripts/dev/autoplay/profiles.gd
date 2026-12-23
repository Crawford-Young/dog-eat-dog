extends RefCounted

## The three players the bot can be. Every number here is meant to be humanly
## achievable: sharp p90 becomes the minigame time limits (sloppy p90 the
## pan's, #19 step 5), so a superhuman profile would set limits no person can
## meet.
##
## middling is an ordinary player. Every skill knob is the midpoint of sharp's
## and sloppy's (a whole-number half rounds toward sloppy), fixed before any
## run and not tuned to a result. Its policy is a habit, not an optimum: a
## coffee when it can pay, cooks every 2nd day, sets out to try each free-time
## activity but the scroll, two a night, and ducks a chore now and then (skip,
## also the midpoint). Added last: autoplay.gd seeds the bot with a profile's
## position here.
##
## Skill knobs (seconds unless noted):
##   orient           time spent taking in a freshly hosted screen before
##                    its first input (every slot, beats and cards too)
##   react            decision delay range, drawn fresh per decision
##   mash_frames      frames between SPACE presses when mashing (60 fps)
##   travel_frames    frames a deliberate mouse move takes
##   stroke_px        brush swipe length; stroke_frames to cover it
##   short_stroke     chance a swipe falls short of the 40 px a stroke needs
##   circle_rps       scrub / stir circling speed, revolutions per second
##   circle_radius    scrub / stir radius range, px
##   beat_sd          timing error on a beat press (s, gaussian)
##   late_pass        chance of letting the marker go by once before pressing
##   char_frames      mean frames between typed characters in work AM's
##                    burst; char_sd jitter
##   typo             chance a key is wrong: a burst letter (loses the word,
##                    and a reaction to notice) or a triage sort (the other bin, so
##                    the email is filed wrong)
##   hold_sd          release error on a hold meter, in meter units (0..1)
##   gesture_px       nod / shake stroke length; gesture_frames per stroke
##   wrong_gesture    chance of nodding at a shake cue or the other way round
##   drive_zone_out   chance a drive decision is not acted on
##   drive_lookahead  how far up the road (route units) traffic is read
##   flick_px         freetime cursor speed while fighting the pull, px/frame
##   micro_read       time spent on a microgame's prompt before the first input
##   micro_slip       chance of the wrong move in one: touching what must be
##                    left alone, clicking next to the right one
##   aim_sd           aim error on a shot, in stage widths; aim_lead is how far
##                    ahead of the target it aims (s)
##   skip             chance of skipping a skippable chore (brush, shower,
##                    breakfast)
##   misdrop          chance a dragged item is let go short of the dog
##   shoes_first      chance of trying shoes before pants
##
## Policy (deterministic per profile):
##   coffee          the cart's choices in order of preference; the first
##                   one the dog can afford is bought (water is free, so it
##                   ends every list)
##   cook_every      dinner: cook when day % cook_every == 0, else takeout;
##                   1 = always cook. Cooks when takeout is greyed out (not
##                   enough savings)
##   evening         the free-time activity it goes over and starts, one per
##                   night in turn
##   evening_plays   activities before it fights for log off. The rest are
##                   hands off: a queued episode plays, or the habit pulls it
##                   back to what it just did
##   retire          always take the retire offer (ends the run)

const PROFILES := {
	"sharp": {
		"orient": Vector2(0.8, 1.0),
		"react": Vector2(0.20, 0.30),
		"mash_frames": Vector2i(6, 8),
		"travel_frames": Vector2i(12, 18),
		"stroke_px": 60.0,
		"stroke_frames": 8,
		"short_stroke": 0.0,
		"circle_rps": 2.5,
		"circle_radius": Vector2(38.0, 42.0),
		"beat_sd": 0.02,
		"late_pass": 0.0,
		"char_frames": 9.0,
		"char_sd": 1.5,
		"typo": 0.01,
		"hold_sd": 0.02,
		"gesture_px": 45.0,
		"gesture_frames": 4,
		"wrong_gesture": 0.0,
		"drive_zone_out": 0.0,
		"drive_lookahead": 160.0,
		"flick_px": 30.0,
		"micro_read": Vector2(0.40, 0.60),
		"micro_slip": 0.03,
		"aim_sd": 0.03,
		"aim_lead": 0.3,
		"skip": 0.0,
		"misdrop": 0.0,
		"shoes_first": 0.0,
		"coffee": ["both", "coffee", "water"],
		"cook_every": 2,
		"evening": ["book"],
		"evening_plays": 1,
	},
	"sloppy": {
		"orient": Vector2(1.2, 1.6),
		"react": Vector2(0.45, 0.70),
		"mash_frames": Vector2i(8, 12),
		"travel_frames": Vector2i(20, 30),
		"stroke_px": 50.0,
		"stroke_frames": 11,
		"short_stroke": 0.2,
		"circle_rps": 1.6,
		"circle_radius": Vector2(28.0, 55.0),
		"beat_sd": 0.07,
		"late_pass": 0.15,
		"char_frames": 17.0,
		"char_sd": 4.0,
		"typo": 0.06,
		"hold_sd": 0.07,
		"gesture_px": 40.0,
		"gesture_frames": 6,
		"wrong_gesture": 0.1,
		"drive_zone_out": 0.15,
		"drive_lookahead": 80.0,
		"flick_px": 20.0,
		"micro_read": Vector2(0.70, 1.10),
		"micro_slip": 0.25,
		"aim_sd": 0.09,
		"aim_lead": 0.0,
		"skip": 0.15,
		"misdrop": 0.1,
		"shoes_first": 0.25,
		"coffee": ["water"],
		"cook_every": 3,
		"evening": ["games", "episode", "friends", "doomscroll"],
		"evening_plays": 2,
	},
	"middling": {
		"orient": Vector2(1.0, 1.3),
		"react": Vector2(0.325, 0.50),
		"mash_frames": Vector2i(7, 10),
		"travel_frames": Vector2i(16, 24),
		"stroke_px": 55.0,
		"stroke_frames": 10,
		"short_stroke": 0.1,
		"circle_rps": 2.05,
		"circle_radius": Vector2(33.0, 48.5),
		"beat_sd": 0.045,
		"late_pass": 0.075,
		"char_frames": 13.0,
		"char_sd": 2.75,
		"typo": 0.035,
		"hold_sd": 0.045,
		"gesture_px": 42.5,
		"gesture_frames": 5,
		"wrong_gesture": 0.05,
		"drive_zone_out": 0.075,
		"drive_lookahead": 120.0,
		"flick_px": 25.0,
		"micro_read": Vector2(0.55, 0.85),
		"micro_slip": 0.14,
		"aim_sd": 0.06,
		"aim_lead": 0.15,
		"skip": 0.075,
		"misdrop": 0.05,
		"shoes_first": 0.125,
		"coffee": ["coffee", "water"],
		"cook_every": 2,
		"evening": ["book", "games", "episode", "friends"],
		"evening_plays": 2,
	},
}


static func names() -> Array:
	return PROFILES.keys()


## The policy rows the report prints, in a fixed order.
static func policy_rows(profile: Dictionary) -> Array[String]:
	var dinner := "always cook" if profile.cook_every == 1 \
			else "cook every %d days, takeout otherwise" % profile.cook_every
	return [
		"orient: %.1f-%.1f s taking in each new screen before the first input" % [
			profile.orient.x, profile.orient.y,
		],
		"coffee: %s" % ", else ".join(PackedStringArray(profile.coffee)),
		"dinner: %s (cook when takeout is unaffordable)" % dinner,
		"free time: starts %s, logs off after %d" % [
			" / ".join(PackedStringArray(profile.evening)), profile.evening_plays,
		],
		"skippable chores skipped: %d%%" % roundi(profile.skip * 100.0),
		"microgames: %.1f-%.1f s on the prompt, the wrong move %d%% of the time" % [
			profile.micro_read.x, profile.micro_read.y, roundi(profile.micro_slip * 100.0),
		],
		"retire: take the offer the first morning it appears",
	]
