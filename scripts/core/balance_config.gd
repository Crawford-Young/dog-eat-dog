class_name BalanceConfig
extends Resource

## All wave-1 tunables. Feel iteration edits this (or balance_default.tres), not code.

## The bedtime bands, in order. This is also the key set `sleep_energy` is
## indexed by and the name list `DayClock.set_bands` receives — one vocabulary,
## so a rename cannot desync the refill table from the clock.
const BANDS: PackedStringArray = ["early", "mid", "late"]

@export var wake_mash_base: int = 12
@export var wake_mash_max: int = 40
@export var wake_decay_max: float = 6.0

@export var brush_strokes_base: int = 6
@export var brush_strokes_max: int = 16
@export var brush_amplitude: float = 40.0

@export var listening_window_base: float = 1.2
@export var listening_window_min: float = 0.45
# Speech, not narration: a coworker's line has to land well before its gesture
# window shuts. Fatigue makes the words rush at you — speed lerps base (fresh)
# -> max (empty energy) on deficit, alongside the shrinking window.
@export var listening_text_speed_base: float = 70.0
@export var listening_text_speed_max: float = 120.0

@export var temptation_pull_base: float = 60.0
@export var temptation_pull_max: float = 420.0
@export var temptation_habit_bonus: float = 120.0
@export var temptation_dwell_time: float = 0.25
@export var temptation_pull_growth: float = 90.0
## The game-shaped hole in the evening — what one more round actually costs
## in clock minutes. game.gd spends it when the game's card ends.
@export var freetime_game_minutes: float = 45.0
## How long each free-time activity holds the screen as its title card, in
## real seconds (#19). The cursor, the pull and the clock wait it out.
@export var freetime_card_seconds: float = 1.0
## How long the clock label stays red after an activity's minutes land, in real
## seconds, so the jump reads as the cost it is.
@export var freetime_jump_red_seconds: float = 0.75
# Hard ceiling on the drift, in px/sec. Log off is the one way out the player picks, so an
# uncapped pull eventually outruns any mouse and softlocks the night. 600 is
# under the worst uncapped pull after a single play (pull_max 420 + habit_bonus
# 120 + pull_growth 90 + up to 45 of lean: 657 with the shipped leans, 675 at the
# widest), so the cap can bite from the first play, and it is well under a
# deliberate flick, which clears a few thousand px/sec.
@export var temptation_pull_ceiling: float = 600.0

## Losing a minigame (issue #17): the gag beat before the result reports (keep
## it 1-2 s), and what the loss costs in the slots that pay it — StatEffects
## owns the slot list.
@export var fail_gag_seconds: float = 1.5
## The sound a promotion's news stamp plays, a SoundCues name: up a role, or a
## new title word with its raise. "fanfare_rising" (an arpeggio),
## "fanfare_tada", "fanfare_deflated", or "" for none. The practice list's
## "A promotion" plays each.
@export var promotion_fanfare: String = "fanfare_rising"
## How long a game's HIT/MISS/SKIP stamp holds before the next slot mounts, in
## real seconds. The DayClock holds still through it, as it does for the gag.
@export var stamp_hold_seconds: float = 0.8
## The same for a stamp with a line under it: a MISS that names its dumb way.
@export var stamp_line_hold_seconds: float = 1.8
@export var fail_reputation_cost: float = 0.01
@export var fail_energy_cost: float = 3.0
## Per-game time limits in real seconds, and the score floors that make a game
## a MISS (issue #17). Difficulty hands each one to its game as a param.
##
## Each limit lerps _base (full energy) -> _max (empty) on the same deficit the
## game's difficulty uses (user revision, #17), aiming at ~10% sharp misses at
## any energy. Base = sharp p90 from the #11 baseline. Max = sharp p90 at full
## deficit: autoplay sharp, seeds 1-5 x 30 days (n=137), on 6c6d8bd with
## Difficulty._deficit pinned to 1.0 in a throwaway copy, rounded to 0.1 s.
## Cooking is the exception: its limit is the sloppy bot's p90 (#19 step 5).
@export var wake_time_limit_base: float = 3.7  # sharp p90, #11 baseline
@export var wake_time_limit_max: float = 17.0  # sharp p90 at d=1 (16.98), #17
@export var brush_time_limit_base: float = 2.0  # sharp ~10% misses (2.1 was 0%, 1.9 46%), #18 step 10
@export var brush_time_limit_max: float = 3.3  # sharp p90 at d=1 (3.32), #17
@export var shower_time_limit_base: float = 3.65  # sharp 7-15% misses (3.5 was 19%, 3.7 6%), #18 step 10
@export var shower_time_limit_max: float = 7.0  # sharp p90 at d=1 (7.00), #17
@export var clothes_time_limit_base: float = 4.2  # sharp p90, #11 baseline
@export var clothes_time_limit_max: float = 6.1  # sharp p90 at d=1 (6.10), #17
@export var breakfast_time_limit_base: float = 2.9  # sharp ~9% misses with random beat phases, #18 step 10
## The beat speed does not move with energy, so the duration does not scale.
## The day ramp speeds it up but never moves this limit. Each beat starts at a
## random phase, so the unlimited sharp run is 2.5 s median, p90 3.0 s at ramp
## 1.0 and 2.9 s at the shipped 1.3 (the old fixed start was 2.2 s, p90 2.25).
@export var breakfast_time_limit_max: float = 2.9  # = base, measured, #18 step 10
## The pan's limit is the sloppy bot's p90 on the one-pan recipe, measured with
## no limit (#19 step 5 ruling): a slow player who keeps trying finishes, and
## the spoils grade them. It is the p90 of the sloppy pans that cook through
## (58 of 180 cooks over seeds 1-40, days 10); the rest are lost at the 3rd
## spoil, sooner. An idle dog still times out.
@export var cook_time_limit_base: float = 10.1  # sloppy p90, one pan, #19 step 5
## The verbs run at a fixed speed, so the duration does not scale.
@export var cook_time_limit_max: float = 10.1  # = base, #19 step 5
@export var work_fail_score: float = 0.5  # MISS below it; ruling, #17
## MISS below it, and lunch scores in thirds (hits / 3 cues), so 0.01 misses
## exactly the no-hit lunch with the same "score < floor" rule as work.
@export var lunch_fail_score: float = 0.01  # MISS on no hits; ruling, #17
@export var breakfast_fail_hits: int = 1  # MISS below 1 hit of 3; ruling, #17
@export var cook_spoil_limit: int = 3  # the 3rd spoiled step (of 4) is a MISS; ruling, #17

@export var typewriter_chars_per_sec: float = 30.0
## Text beats (#19): a line shows whole and stays up for its reading time, a
## base plus a time per word, unless a click or SPACE moves on first. The
## grace is how long that input waits, so a press still in flight from the
## screen before (a mash, a last click) cannot swallow the line. The office
## stamp gags (warning, rank news, a late arrival) read for the same time.
@export var read_base_seconds: float = 1.0
@export var read_seconds_per_word: float = 0.2
@export var read_grace_seconds: float = 0.5

@export var work_drain: float = 12.0
@export var selfcare_restore: float = 6.0
@export var lunch_restore: float = 3.0
## About a median cook (lerp of cook_energy_min..max at 0.5; user ruling
## 2026-10-14), so takeout against cook is money against bedtime.
@export var dinner_takeout_energy: float = 8.0
@export var skip_brush_penalty: float = 10.0
@export var sleep_energy: Dictionary = {"early": 90.0, "mid": 65.0, "late": 35.0}
# Wave-2 QA ruling (issue #5): a night's rest is a blend of leftover energy and
# the bedtime target, not a full reset — 0.5 means yesterday's exhaustion
# carries half its weight into tomorrow morning.
@export var energy_carry_weight: float = 0.5

# --- wave 2: ranks + economy ---
@export var salaries: Array[int] = [60, 90, 130]
# QA ruling (issue #8): retirement pacing is a living-costs drain, not a raw
# salary tally — rent + kibble, taken every close_day. The margin over this is
# the only real saving. Margins at defaults: 15 / 45 / 85 per plain role; each
# title word adds a slice of the gap to the next role (League.pay).
@export var daily_living_cost: int = 45
## Reputation (#19) is the one job stat. Each job slot rolls it toward the
## slot's score by the slot's weight, so it is recency-weighted by
## construction: a work day at these weights keeps 0.7 x 0.9 x 0.7 = 44% of
## yesterday's, and a 3-day season has mostly forgotten its first day.
@export var reputation_weight_work_am: float = 0.3
@export var reputation_weight_lunch: float = 0.1
@export var reputation_weight_work_pm: float = 0.3
## The league (#19): the dog's coworkers, one table per role (League.ROLES).
## Each coworker's skill is seeded at the role's base, give or take the
## spread, so each role up is a tougher table and a promotion lands near its
## bottom (ruling 2026-10-15). Each day a coworker posts their skill, give or
## take the drift, and rolls toward it by reputation_day_weight(). First
## values, set for the ride.
@export var league_skill_base: Array[float] = [0.5, 0.65, 0.8]
@export var league_skill_spread: float = 0.15
@export var league_day_drift: float = 0.15
## The coffee cart is a shop (#18): coffee lifts work AM coffee_buff_tiers
## clarity tiers and crashes coffee_crash_drain after it; a snack lifts work PM
## snack_buff_tiers with no crash (user ruling 2026-10-14). "Both" is the two
## prices together (shop_prices()); water is free.
@export var coffee_price: int = 5
@export var coffee_buff_tiers: int = 2
@export var coffee_crash_drain: float = 18.0
@export var snack_price: int = 3
@export var snack_buff_tiers: int = 1
## Dinner is a choice (#18): takeout costs takeout_price and no clock; cook
## hosts the pan, which costs clock and no money (dinner_takeout_energy).
@export var takeout_price: int = 12
@export var retirement_target: int = 4000
@export var sick_energy_threshold: float = 12.0
@export var sick_reset_min: float = 45.0
@export var sick_reset_max: float = 80.0
@export var sick_burrow_target: int = 20
@export var sick_burrow_time: float = 6.0

# --- wave 3a: day clock + morning minigames ---
## The wake, and the morning's tuning lever: the drive and the five chores
## before it decide when the dog arrives, and this is set so a clean sharp
## morning arrives just before 8:00. Sharp bot, seeds 1-5 x 10 days
## (just autoplay prints it): median 4.8 minutes early, late on 3 of 50
## mornings, each one of the three slowest drives (14.0-16.0 s). The ledger
## counts sleep from here, so moving it moves sleep_need_minutes and
## sick_sleep_minutes by the same amount (420 -> 435 moved them 15, #18).
@export var morning_start_minutes: int = 435
## Work starts at 8:00. This is the deadline and stays put; the morning's budget
## is derived from it (morning_budget()), never stored beside it. Tune the
## morning through morning_start_minutes.
@export var work_start_minutes: int = 480
@export var clock_scale: float = 1.5
@export var skip_time_cost: float = 8.0
@export var clock_amber_fraction: float = 0.4
## Red is the slow tail of a clean sharp morning: the bot arrives 6.7 min before
## 8:00 at the median (a quarter under 3.7, a tenth under 2.2; seeds 1-5 x 30
## days, #18 step 10), so 0.05 of the 45-minute morning (2.25 min) is amber at
## the median and red from about the slowest tenth. Evening bands share it.
@export var clock_red_fraction: float = 0.05
@export var lateness_debit_per_min: float = 0.004
@export var lateness_debit_cap: float = 0.12
## In before the boss (#19): arriving with boss_slack_minutes or more to spare
## before 8:00 bumps reputation by boss_bump. A late arrival never earns it.
@export var boss_slack_minutes: float = 2.0
@export var boss_bump: float = 0.02
@export var shower_spots_base: int = 2
@export var shower_spots_max: int = 5
@export var shower_revolutions: float = 2.0
@export var shower_min_radius: float = 12.0
@export var skip_shower_penalty: float = 10.0
@export var dress_fumble_base: float = 0.0
@export var dress_fumble_max: float = 0.9
@export var breakfast_window_base: float = 0.30
@export var breakfast_window_min: float = 0.12
@export var breakfast_beat_speed: float = 1.6
@export var breakfast_beats: int = 3
## Day ramp (#18): per-game play-speed multiplier at the day's last game,
## lerped from 1.0 on day progress; speed only, never a time limit. Each game
## has its own max because the bot finds a different cliff in each (30 days,
## seeds 1-5, step 10):
## - breakfast: with a random beat start there is no cliff; sharp misses fall
##   from ~11% at 1.0 to 3% at 1.3 (a faster beat finishes sooner), so 1.3 is
##   a felt speed-up, not a punishment.
## - burst: sharp work_am misses 0% at 1.5, 4% at 1.7, 34% at 1.8, 76% at 1.9
##   (all of them at rank 2, then a 1.15 s base window); 1.74 was ~11%. The
##   windows were cut after that (burst_word_windows): on rank 2's 0.77 s
##   base, 0.55 s once ramped, sharp now misses every shift (seeds 1-40).
## - triage: sharp misses 0% up to 3.0 and 15-22% only at 4-5 (a mail every
##   0.2 s), while sloppy loses its promotions above ~1.2 (its score is the
##   arrival rate, not the window); held at 1.1.
@export var day_ramp_breakfast_max: float = 1.3
@export var day_ramp_burst_max: float = 1.74
@export var day_ramp_triage_max: float = 1.1
@export var breakfast_energy_min: float = 2.0
@export var breakfast_energy_max: float = 8.0
@export var skip_breakfast_penalty: float = 4.0
## The weave cost (pin_gap + block_margin = 55 units) is fixed, while the room
## between walls is length * 0.65 * (1 - the day roll) / (waves - 1), so the
## route has to stay long enough to leave room around every wall it ships
## (test_weaving_to_the_open_lane_beats_holding_a_lane runs every wave count).
## The time comes from top speed instead: 850 units at 100 is a ~10 s drive
## (sharp bot median 10.1 s, p90 12.3 s). Drive home shares the top speed.
@export var drive_length: float = 850.0
@export var drive_top_speed: float = 100.0
@export var drive_accel: float = 40.0
@export var drive_pin_gap: float = 30.0
@export var drive_block_margin: float = 25.0
@export var drive_switch_lag_base: float = 0.0
@export var drive_switch_lag_max: float = 0.45
## Traffic comes in waves — one car in every lane but one. These are wave
## counts, not car counts: the commute scales by how many walls you weave
## through, from base (a fresh dog) to max (a wrecked one).
##
## 3/4 on the 850-unit route: both counts pass the skill tests in
## test_lane_sim, and the morning keeps one wall more than drive home's 2/3 at
## every energy (test_difficulty), since both round a lerp on the same deficit.
@export var drive_waves_base: int = 3
@export var drive_waves_max: int = 4
## How far behind the car ahead of it a car settles, in its own lane. 20 units
## is 80px — wider than a 72px car, so traffic never overlaps on screen.
@export var drive_car_min_gap: float = 20.0
## Traffic speed as a fraction of the dog's top speed, rolled ONCE per commute.
## This is the "you were just late today" knob: a gridlock roll costs minutes no
## amount of weaving recovers, and the player gets no signal before the drive.
## Note the layout coupling — wall spacing scales with (1 - the roll), so a FAST
## roll packs the walls tighter, not looser. That coupling is also the CEILING on
## this band, and it is geometry rather than taste: the dog closes on traffic at
## (top_speed - v), so fast traffic must spawn nearly on the start line to be met
## at all. Measured on the 400-unit route, a 0.65 max already puts the first wall
## at ~22 units on its worst roll, against the 25-unit readability floor. Raising
## it further needs a LONGER ROUTE, not a bigger number here — and a longer route
## costs real seconds off the morning clock.
@export var drive_day_speed_min: float = 0.55
@export var drive_day_speed_max: float = 0.75
## Symmetric spread around the day roll, per wave, clamped back into the band —
## so one commute is a crawler then a wall you barely notice, not a flat grind.
@export var drive_wave_speed_jitter: float = 0.25
## Symmetric spread around the wave's speed, per car. Load-bearing, and NOT
## small: this is what makes a fully blocked wall SHEAR APART as it rolls down
## the route instead of pinning the dog to the horizon. Do not set it to zero.
##
## Measured 2026-07-29 against the ideal driver: this is the ONLY lever that
## moves how much of the route is spent pinned, and traffic speed moves it not
## at all (raising the band packs the walls tighter by exactly as much as the
## faster cars help). At 0.12 the ideal driver spent 60% of the route pinned; at
## 0.35 it is 44%. The counter-pressure is that the dog pins to the SLOWEST car
## in a wall, which is v * (1 - this), so pushing it much past 0.35 starts
## dragging the pinned speed back down — which is the thing it was raised to fix.
@export var drive_car_speed_jitter: float = 0.35
## Odds that a wave fills all five lanes with no gap at all. No crash — the dog
## pins to the wall until the shear opens a lane. Skill becomes reading the
## stagger early rather than threading a gap that is not there.
@export var drive_blocked_wave_chance: float = 0.25
## Display only. These map the sim's route units to a trip the player can read
## while a bad roll is happening to them (0.01 mile per unit, as on drive home).
@export var drive_route_miles: float = 8.5
@export var drive_display_top_mph: float = 60.0
## Work AM's word burst (#18): words stream for the whole shift, the timer
## ends it (no time_limit), and the score is words typed / words shown. Every
## word gets burst_word_windows[rank] seconds, divided by the day ramp's speed;
## the clarity tier picks the word's length (longer as the dog fades), so the
## rank sets the bar and the dog's state decides how many words clear it.
@export var burst_shift_time: float = 25.0
## Tuned to the human from the ride probes (user ride 2026-10-14): words took
## a median ~0.9 s against a 2.15 s window (3.0 s at ramp 1.4) and 1 of 46
## expired, so every rank is cut to 2/3 of [3.0, 2.0, 1.15]. The sloppy bot's
## promotion is not the bar; the human is.
@export var burst_word_windows: Array[float] = [2.0, 1.33, 0.77]
## Work PM's inbox triage (#18): emails land every triage_arrival_gap seconds
## (each gap rolled within triage_arrival_jitter of it either side), over the
## day ramp's speed; the shift timer ends it (no time_limit), and the score is
## correct sorts / emails shown. The email on top gets
## triage_email_windows[rank] seconds (also over the speed) from reaching the
## top; the inbox holds triage_inbox_capacity emails and buries what lands on
## a full one, so the arrival gap is the pace to keep. The clarity tier is the
## read delay: the email on top is out of focus for triage_read_delays[tier]
## seconds (indexed by tier, 0 to 4) each time a new one reaches it — the dog's
## eyes, so the ramp does not shorten it, and it never shrinks as the tier falls.
@export var triage_shift_time: float = 25.0
@export var triage_email_windows: Array[float] = [2.0, 1.5, 1.1]
@export var triage_arrival_gap: float = 0.75
@export var triage_arrival_jitter: float = 0.5
@export var triage_inbox_capacity: int = 6
@export var triage_read_delays: Array[float] = [0.45, 0.3, 0.2, 0.1, 0.0]

## The evening block's absolute start — the minute the dog leaves the office.
## This is the wave's PRIMARY playtest lever: moving it moves every band's
## effective margin without touching a single band threshold.
@export var evening_start_minutes: int = 1290
## Absolute wall-clock lines the bedtime bands are cut at. Stored absolute for
## the same reason work_start_minutes is — the deadline is the design intent,
## the span is derived.
@export var bed_early_line_minutes: int = 1320
@export var bed_mid_line_minutes: int = 1410
## What a night is supposed to be. Sleep shorter and the difference accrues.
## Counted to the wake (morning_start_minutes), so the two move together: 495
## is the 23:00-to-7:15 night, which keeps 23:00 the square bedtime (#18).
@export var sleep_need_minutes: float = 495.0
## A good week buys one late night, not immunity — this is how far below zero
## the ledger may bank.
@export var sleep_bank_cap_minutes: float = 240.0
## And how far above zero it may rot. Uncapped debt is a death spiral: the
## ceiling bottoms out and no reachable number of good nights climbs back.
##
## T11 round 2 retune, 960 -> 420. This number is not a limit, it is the SLOPE:
## max_energy lerps 100 -> sleep_ceiling_min across it, so the cap alone decides
## how many late nights stand between the dog and the cliff. At 960 a late night
## moved the ceiling ~7 points and the lab's in_debt preset sat 4-11 nights away
## from sick — the spiral was real on paper and unreachable in a ride. At 420 the
## same night moves it ~16, which puts in_debt two late nights from the cliff
## with the wobble night visible in between, and still leaves one bad night from
## square at a ceiling of ~74 — a shrug, not a spiral.
##
## Kept deliberately close to sick_sleep_minutes - sleep_need_minutes (240), the
## credit one sick day banks: a sick day must dent the cap without erasing it,
## or the escape hatch becomes a free reset.
@export var sleep_debt_cap_minutes: float = 420.0
## The energy ceiling at a fully maxed debt. BELOW sick_energy_threshold on
## purpose — chronic lateness has to be able to make the dog sick.
@export var sleep_ceiling_min: float = 8.0
## How long a sick day sleeps. This is the sick loop's ESCAPE HATCH, not
## flavour. A sick day's schedule collapses to the sick beat, so no freetime slot
## records a night and the debt would freeze — and a debt frozen at the cap pins
## energy under sick_energy_threshold, which builds another sick day tomorrow,
## forever. That breaks both "no firing, no death" and "sick day = exactly 1
## day". It must therefore stay comfortably ABOVE sleep_need_minutes, so one
## sick day always pays debt down rather than accruing more. What it banks is
## this minus sleep_need_minutes (240), so it moves with the need (720 -> 735
## when the wake moved to 7:15, #18).
@export var sick_sleep_minutes: float = 735.0
## Cooking's energy payoff, scaled by how few steps got spoiled: the meal is a
## minigame, so its value is earned.
@export var cook_energy_min: float = 2.0
@export var cook_energy_max: float = 14.0
## Per-verb gesture tolerance, 0..1 — widens with the energy deficit so a
## wrecked dog gets more slack per step, not fewer steps.
## Only a half-landed drop (quality 0.5) ever sits between the two, and 0.575 is
## what forgives it for the whole wrecked tier: energy under 20, where
## Difficulty.clarity_tier bottoms out. At 0.55 it took energy under 14, two
## points off a sick morning.
@export var cook_tolerance_base: float = 0.2
@export var cook_tolerance_max: float = 0.575
## The timing axis: the rhythm window narrows when tired, while tolerance
## (above) widens to forgive what the narrower window costs. It is every
## verb's accept width, the beat window and the meter band alike. Bot-tuned
## (#19 step 5) so a sharp cook spoils a step and still beats takeout (median
## score 0.75) while a sloppy cook does not (median 0.25); at 0.12 sharp's
## median was a clean 1.0.
@export var cook_window_base: float = 0.09
@export var cook_window_min: float = 0.045
@export var cook_beat_speed: float = 1.2
## The drive home: the morning's road and car (top speed, accel, traffic
## rolls), shorter and with one wall fewer at every energy (test_difficulty).
## 2/3 is the most walls that stays one under the morning's 3/4 at every
## energy, so length is the only lever left, and it has to stay under
## drive_length: 840 units (0.01 mile each) is a sharp bot median of 9.65 s,
## p90 10.5, over seeds 1-5 x 10 days (450 was 5.9 s). Both lane-sim skill
## tests run it at every wall count it ships.
@export var drive_home_length: float = 840.0
@export var drive_home_route_miles: float = 8.4
@export var drive_home_waves_base: float = 2.0
@export var drive_home_waves_max: float = 3.0
## Home by this, or the drive home is a MISS: the evening's 8:00. Absolute,
## like work_start_minutes; the span from leaving the office is derived
## (home_budget()). Its miss pays no loss cost, only the evening minutes the
## slow drive already spent, which reach the bed minute and the sleep ledger.
## 21:46 is set so a clean sharp drive barely makes it: sharp bot, seeds 1-5 x
## 10 days, median 1.5 minutes to spare, late on 3 of 50, each one of the
## three slowest drives (10.8-12.5 s, the bad traffic rolls). At 21:45 any
## drive over 10.0 s is late (12 of 50).
@export var home_by_minutes: int = 1306
## The play probes (#18 step 12): one JSON line per finished game, appended to
## user://probes.jsonl and printed with a [probe] prefix (ProbeLog). Never
## written under a headless display, whatever this says.
@export var probes_enabled: bool = true
## Day 1's walkthrough (#29): the days that teach (0 turns it off), the beat
## before a lesson can close, one turn of its demo, and how far a swipe or a
## circle has to go to count as done. Free time's push is a glide: it counts only
## after the read seconds, and only for ground gained, not for a wiggle.
@export var walkthrough_days: int = 1
@export var walkthrough_beat_seconds: float = 0.8
@export var walkthrough_demo_seconds: float = 2.0
@export var walkthrough_swipe_pixels: float = 100.0
@export var walkthrough_circle_turns: float = 1.0
@export var walkthrough_read_seconds: float = 2.5
@export var walkthrough_glide_pixels: float = 300.0

## The evening's activities (#20): one couch, five gambles, one way out. Solo
## ones swing tomorrow's bedtime refill (energy points), friends swings the
## job's reputation (0..1), and all of them cost bedtime. Games keep
## freetime_game_minutes and the fight keeps the temptation_* values above.
## First guesses, waiting for the owner's ride.
##
## How hard each activity pulls next to the others, -1 (weakest) to 1
## (strongest). The two ends are exactly one play's temptation_pull_growth
## apart, so whatever was played last always out-pulls the rest at any energy.
@export var evening_pull_lean_games: float = 0.2
@export var evening_pull_lean_doomscroll: float = 0.6
@export var evening_pull_lean_episode: float = 0.0
@export var evening_pull_lean_book: float = -0.8
@export var evening_pull_lean_friends: float = -0.3
## Real seconds the "next episode in" bar takes to run out; 0 turns autoplay
## off. Crossing the couch to cancel takes a flick, so this is a decision, not
## a reflex test.
@export var evening_autoplay_time: float = 4.0
## Real seconds an outcome's line stays up, and how long the dog sleeps on the
## couch before the evening ends when the book wins.
@export var evening_outcome_hold: float = 2.0
## The most a lucky evening can add to the refill, in the same energy points.
## Without it the cheap reliable plus (another episode, once the late band is
## lost anyway) is an income, not a gamble. A won game and a little more, and well
## under the refill any lost band costs, so no streak buys a bedtime back. Bad
## evenings have no floor: volume is doomscroll's whole trap.
@export var evening_energy_gain_cap: float = 12.0
@export var evening_games_win_chance: float = 0.5
@export var evening_games_energy_swing: float = 8.0
@export var evening_doomscroll_minutes: float = 15.0
@export var evening_doomscroll_good_chance: float = 0.25
@export var evening_doomscroll_energy_gain: float = 2.0
@export var evening_doomscroll_energy_loss: float = 4.0
@export var evening_episode_minutes: float = 40.0
@export var evening_episode_energy_min: float = 1.0
@export var evening_episode_energy_max: float = 4.0
@export var evening_book_minutes: float = 20.0
@export var evening_book_energy: float = 3.0
@export var evening_book_asleep_chance: float = 0.35
## A chapter the dog falls asleep in is cut short. A full 20 minutes from the
## home_by line (21:46) already misses the 22:00 early line, so without this the
## book could never win the early band; 8 lands 21:54 plus the seconds it took.
@export var evening_book_asleep_minutes: float = 8.0
## Friends: whole minutes, rolled, and unknown until the bill lands.
@export var evening_friends_minutes_min: int = 30
@export var evening_friends_minutes_max: int = 60
@export var evening_friends_good_chance: float = 0.5
@export var evening_friends_reputation_min: float = 0.03
@export var evening_friends_reputation_max: float = 0.1

# --- issue #27: dumb ways to lose face ---
## How long each microgame runs, in real seconds: its only timer. Fun night's
## are about 3 s, a hazard 2-3 s.
@export var micro_seconds: Dictionary = {
	"mini_golf": 3.0,
	"bowling": 3.0,
	"trust_fall": 3.0,
	"karaoke": 3.0,
	"potluck": 2.8,
	"escape_room": 3.0,
	"printer": 2.5,
	"standing_desk": 2.8,
	"reply_all": 2.5,
	"microwave_fish": 2.5,
	"fire_drill": 2.5,
	"boss_walks_by": 2.2,
}
## Each microgame's difficulty, in its verb's own params (scripts/minigames/
## microgames/*_verb.gd says what each one means). First guesses, set so a hand
## that needs half a second to read the prompt can win every one
## (test_microgame_table plays them all that way); the ride and the bot tune them.
@export var micro_params: Dictionary = {
	"mini_golf": {"speed": 0.6, "center": 0.65, "width": 0.2, "center_jitter": 0.15},
	"bowling": {"speed": 0.3, "width": 0.24, "travel": 0.3},
	"trust_fall": {"grace": 0.6, "wiggle": 0.05},
	"karaoke": {"speed": 1.6, "window": 0.4, "taps": 3},
	"potluck": {},
	"escape_room": {"target": 8, "decay": 1.5},
	"printer": {"target": 8},
	"standing_desk": {"speed": 0.7, "center": 0.75, "width": 0.18, "sag": 0.5},
	"reply_all": {"grace": 0.4},
	"microwave_fish": {"speed": 0.3, "window": 0.12, "one_pass": true},
	"fire_drill": {"shuffle_seconds": 0.9},
	"boss_walks_by": {"speed_min": 0.45, "speed_max": 0.6, "window": 0.7,
			"one_pass": true, "from_start": true},
}
## The first day each event can happen, and its odds: fun night per evening, the
## others per work slot. The bot kept these odds (seeds 1-40 x 20 days, each
## profile): in five work days about 0.8 fun nights, 3 hazards, 2 boss walks and
## 1.6 watched shifts, and 57% of shifts pass with nothing dropped on them.
@export var fun_night_first_day: int = 4
@export var fun_night_chance: float = 0.15
@export var hazard_first_day: int = 2
@export var hazard_chance: float = 0.3
@export var boss_walk_first_day: int = 3
@export var boss_walk_chance: float = 0.2
@export var watched_shift_first_day: int = 5
@export var watched_shift_chance: float = 0.15
## Fun night draws this many microgames, no repeats.
@export var fun_night_games_min: int = 3
@export var fun_night_games_max: int = 4
## Reputation (0..1) at stake. A fun night always moves it by at least the min,
## up or down, and by the max when every game went the same way; the other two
## only ever cost. For scale, lateness_debit_cap is 0.12.
##
## A fun night lands after the league has closed, so unless the next day is a
## sick one, a whole work day rolls over it before a table reads it and 44% is
## left (reputation_day_weight()). The max is set so that share is still a seat
## at every role's table. The min is judged on the night itself: a near thing
## outweighs an ordinary day (the sharp bot's moves about 0.1 net at the median)
## and what a hazard and the boss cost together. Events do not tilt the league:
## on against off, the average close moves by under 0.01, a single seed's by up
## to about 0.06.
@export var fun_night_swing_min: float = 0.12
@export var fun_night_swing_max: float = 0.24
@export var hazard_reputation_cost: float = 0.03
@export var boss_reputation_cost: float = 0.06
## A shift with the boss watching: how much of each word's and email's window is
## left, how much of the gap between emails, and how many shifts it counts as.
## The gap is in because it is triage's pace: a hand quick enough to beat the
## arrivals never meets the email window at all. 0.75 leaves a junior a 1.0 s
## word, about the 0.9 s the ride probes measured; a first guess past that.
@export var watched_window_scale: float = 0.75
@export var watched_gap_scale: float = 0.75
@export var watched_shift_weight: float = 2.0
## When a hazard or the boss may land in a shift, in real seconds of work: not
## before the lead (the hand has found the keys), not in the tail (a last word is
## never cut off), and two in one shift at least the gap apart. Resume is how long
## the work stays stopped after one, for the hand to get back to the keys.
@export var office_event_lead_seconds: float = 4.0
@export var office_event_tail_seconds: float = 4.0
@export var office_event_gap_seconds: float = 5.0
@export var office_resume_seconds: float = 0.6
## Game-minutes each fun night game takes off the evening, charged by game.gd as
## its card ends. From 21:30 the cards alone put bed at 22:45 (three games) or
## 23:10 (four), and the clock also runs while each game is played, so bed is
## later than that: four slow games have ended at 23:27, three minutes short of
## the 23:30 late line. Raising this can push a slow night into the late band.
@export var fun_night_game_minutes: float = 25.0
## The beats around a microgame, in real seconds, and the typing pace of their
## lines (chars per second). Short on purpose: a fun night plays four of them.
## Gag is the pop on a loss, stamp the named one after it, line how long a typed
## win line stays up once it is all there.
## Input grace is how long a microgame ignores the button at its start, so a click
## meant for what was on screen before cannot lose it.
@export var micro_input_grace_seconds: float = 0.3
@export var micro_gag_seconds: float = 0.7
@export var micro_stamp_seconds: float = 1.1
@export var micro_line_hold_seconds: float = 0.8
@export var micro_text_speed: float = 60.0
@export var fun_night_title_seconds: float = 2.0
## How long the boss's shadow takes to cross before the game starts: the warning.
@export var boss_telegraph_seconds: float = 1.4


## The morning's game-minute budget, derived. game.gd builds every DayClock
## from this; nothing stores it.
func morning_budget() -> float:
	return maxf(work_start_minutes - morning_start_minutes, 0.0)


## How far one whole work day rolls reputation toward the day's scores, derived
## from the three slot weights: the share a work day does not keep. A coworker
## rolls by it, so both sides of the league share one recency.
func reputation_day_weight() -> float:
	return 1.0 - (1.0 - reputation_weight_work_am) * (1.0 - reputation_weight_lunch) \
			* (1.0 - reputation_weight_work_pm)


## The reading-time params every text beat takes (TextBeat).
func read_params() -> Dictionary:
	return {
		"read_base": read_base_seconds,
		"read_per_word": read_seconds_per_word,
		"read_grace": read_grace_seconds,
	}


## What each thing on the coffee cart costs, keyed by the card's choice. Both is
## derived, never stored, so it can't drift from the two it bundles. Water is
## free, so it is not here.
func shop_prices() -> Dictionary:
	return {"coffee": coffee_price, "snack": snack_price, "both": coffee_price + snack_price}


## The drive home's game-minute budget, derived from home_by_minutes the way
## morning_budget() is from work_start_minutes.
func home_budget() -> float:
	return maxf(home_by_minutes - evening_start_minutes, 0.0)


## The evening's game-minute budget, derived — same rule as morning_budget().
## The last band line is the stored value; nothing stores this.
func evening_budget() -> float:
	return maxf(bed_mid_line_minutes - evening_start_minutes, 0.0)


## Game-minutes from the evening's start to the next morning's alarm.
func minutes_to_alarm() -> float:
	return maxf(morning_start_minutes + 1440.0 - evening_start_minutes, 0.0)


## The band lines as offsets from the evening's start, which is the form
## DayClock.set_bands takes.
func bed_band_lines() -> PackedFloat32Array:
	return PackedFloat32Array([
		maxf(bed_early_line_minutes - evening_start_minutes, 0.0),
		maxf(bed_mid_line_minutes - evening_start_minutes, 0.0),
	])
