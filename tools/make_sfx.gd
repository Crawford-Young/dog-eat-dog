extends SceneTree

## Makes the game's sounds (#11) from sums of sines, and a little seeded noise
## for the stamp: the same bytes every run. `just sfx` writes them all to
## assets/sfx and reimports. To change a sound, change its row here.

const ROOT := "res://assets/sfx"
const RATE := 22050
## Loudness each sound is brought to, and the peak none may pass (-6 dBFS).
const RMS := 0.13
const PEAK := 0.5
const FADE_IN := 0.004
const FADE_OUT := 0.012

## The fanfare_ rows are a promotion's: tunes, not blips, and wry ones.
## A note: `at` and `for` in seconds, `hz` from and to, `parts` the strength of
## each harmonic, `fall` how fast it dies away (0 holds it). `noise` mixes in
## that much dull hiss, dying at `noise_fall`. A row's `level` scales RMS.
const CUES := {
	"hit": {"notes": [
		{"at": 0.0, "for": 0.07, "hz": [784.0, 784.0], "parts": [1.0, 0.25], "fall": 12.0},
		{"at": 0.055, "for": 0.125, "hz": [1174.7, 1174.7], "parts": [1.0, 0.2], "fall": 22.0},
	]},
	"miss": {"level": 1.2, "notes": [
		{"at": 0.0, "for": 0.13, "hz": [370.0, 349.2], "parts": [1.0, 0.35, 0.2], "fall": 6.0},
		{"at": 0.14, "for": 0.26, "hz": [277.2, 207.7], "parts": [1.0, 0.4, 0.25], "fall": 8.0},
	]},
	"stamp": {"notes": [
		{"at": 0.0, "for": 0.2, "hz": [240.0, 105.0], "parts": [1.0, 0.7, 0.5], "fall": 18.0,
				"noise": 1.3, "noise_fall": 70.0},
	]},
	"low_timer": {"level": 0.6, "notes": [
		{"at": 0.0, "for": 0.06, "hz": [880.0, 830.0], "parts": [1.0, 0.0, 0.2], "fall": 60.0},
	]},
	"alarm": {"level": 0.9, "notes": [
		{"at": 0.0, "for": 0.1, "hz": [830.6, 830.6], "parts": [1.0, 0.0, 0.18], "fall": 0.0},
		{"at": 0.16, "for": 0.1, "hz": [830.6, 830.6], "parts": [1.0, 0.0, 0.18], "fall": 0.0},
	]},
	"phone": {"level": 1.15, "notes": [
		{"at": 0.0, "for": 0.17, "hz": [155.0, 155.0], "parts": [0.6, 0.7, 0.8, 0.7, 0.5],
				"fall": 0.0},
		{"at": 0.23, "for": 0.17, "hz": [155.0, 155.0], "parts": [0.6, 0.7, 0.8, 0.7, 0.5],
				"fall": 0.0},
	]},
	# Up the chord one note at a time, the top one left to ring.
	"fanfare_rising": {"notes": [
		{"at": 0.0, "for": 0.14, "hz": [523.3, 523.3], "parts": [1.0, 0.3, 0.1], "fall": 7.0},
		{"at": 0.13, "for": 0.14, "hz": [659.3, 659.3], "parts": [1.0, 0.3, 0.1], "fall": 7.0},
		{"at": 0.26, "for": 0.14, "hz": [784.0, 784.0], "parts": [1.0, 0.3, 0.1], "fall": 7.0},
		{"at": 0.39, "for": 0.46, "hz": [1046.5, 1046.5], "parts": [1.0, 0.3, 0.1], "fall": 4.0},
	]},
	# A small brass "ta-da": a short note, then the chord, both scooped up into.
	"fanfare_tada": {"notes": [
		{"at": 0.0, "for": 0.11, "hz": [377.0, 392.0], "parts": [1.0, 0.8, 0.7, 0.5, 0.35],
				"fall": 3.0},
		{"at": 0.17, "for": 0.58, "hz": [508.0, 523.3], "parts": [1.0, 0.8, 0.7, 0.5, 0.35],
				"fall": 2.5},
		{"at": 0.17, "for": 0.58, "hz": [640.0, 659.3], "parts": [0.8, 0.6, 0.5, 0.3], "fall": 2.5},
		{"at": 0.17, "for": 0.58, "hz": [761.0, 784.0], "parts": [0.7, 0.5, 0.3, 0.2], "fall": 2.5},
	]},
	# Two hopeful notes, then the third sags.
	"fanfare_deflated": {"notes": [
		{"at": 0.0, "for": 0.11, "hz": [392.0, 392.0], "parts": [1.0, 0.6, 0.4, 0.25], "fall": 3.0},
		{"at": 0.13, "for": 0.11, "hz": [523.3, 523.3], "parts": [1.0, 0.6, 0.4, 0.25], "fall": 3.0},
		{"at": 0.26, "for": 0.22, "hz": [659.3, 652.0], "parts": [1.0, 0.6, 0.4, 0.25], "fall": 1.0},
		{"at": 0.47, "for": 0.53, "hz": [622.3, 370.0], "parts": [1.0, 0.6, 0.4, 0.25], "fall": 2.0},
	]},
}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	for cue: String in CUES:
		var bytes := wav(cue)
		var file := FileAccess.open("%s/%s.wav" % [ROOT, cue], FileAccess.WRITE)
		if file == null:
			push_error("could not write %s.wav" % cue)
			quit(1)
			return
		file.store_buffer(bytes)
		file.close()
		print("%s.wav %d bytes" % [cue, bytes.size()])
	quit()


## The whole file: a 44-byte header, then 16-bit mono samples.
static func wav(cue: String) -> PackedByteArray:
	var samples := _levelled(_mixed(CUES[cue].notes), CUES[cue].get("level", 1.0))
	var data := samples.size() * 2
	var bytes := PackedByteArray()
	bytes.resize(44 + data)
	for tag: Array in [[0, "RIFF"], [8, "WAVEfmt "], [36, "data"]]:
		var letters: PackedByteArray = tag[1].to_ascii_buffer()
		for i in letters.size():
			bytes[tag[0] + i] = letters[i]
	bytes.encode_u32(4, 36 + data)
	bytes.encode_u32(16, 16)
	bytes.encode_u16(20, 1)
	bytes.encode_u16(22, 1)
	bytes.encode_u32(24, RATE)
	bytes.encode_u32(28, RATE * 2)
	bytes.encode_u16(32, 2)
	bytes.encode_u16(34, 16)
	bytes.encode_u32(40, data)
	for i in samples.size():
		bytes.encode_s16(44 + i * 2, roundi(samples[i] * 32767.0))
	return bytes


static func _mixed(notes: Array) -> PackedFloat64Array:
	var mix := PackedFloat64Array()
	for note: Dictionary in notes:
		var start := roundi(note.at * RATE)
		var sound := _note(note)
		if mix.size() < start + sound.size():
			mix.resize(start + sound.size())
		for i in sound.size():
			mix[start + i] += sound[i]
	return mix


## One note, eased in and out so neither end clicks.
static func _note(note: Dictionary) -> PackedFloat64Array:
	var sound := PackedFloat64Array()
	sound.resize(roundi(note["for"] * RATE))
	var phase := 0.0
	var seed_value := 1
	var hiss := 0.0
	for i in sound.size():
		var t := float(i) / RATE
		var left := float(sound.size() - 1 - i) / RATE
		var value := 0.0
		for part in note.parts.size():
			value += note.parts[part] * sin(phase * (part + 1))
		value *= exp(-note.fall * t)
		if note.has("noise"):
			# A small LCG, so no engine randomness; the running mean dulls it.
			seed_value = (seed_value * 1103515245 + 12345) % 2147483648
			hiss += (seed_value / 1073741824.0 - 1.0 - hiss) * 0.3
			value += note.noise * hiss * exp(-note.noise_fall * t)
		sound[i] = value * _ease(t / FADE_IN) * _ease(left / FADE_OUT)
		phase += TAU * lerpf(note.hz[0], note.hz[1], float(i) / sound.size()) / RATE
	var offset := 0.0
	var weight := 0.0
	for i in sound.size():
		offset += sound[i]
		weight += _hump(i, sound.size())
	# Takes out any lean off the centre line, itself shaped to leave the ends at 0.
	for i in sound.size():
		sound[i] -= offset / weight * _hump(i, sound.size())
	return sound


static func _ease(share: float) -> float:
	return smoothstep(0.0, 1.0, share)


static func _hump(i: int, size: int) -> float:
	return sin(PI * i / (size - 1))


static func _levelled(sound: PackedFloat64Array, level: float) -> PackedFloat64Array:
	var peak := 0.0
	var power := 0.0
	for value in sound:
		peak = maxf(peak, absf(value))
		power += value * value
	var gain := minf(RMS * level / sqrt(power / sound.size()), PEAK / peak)
	for i in sound.size():
		sound[i] *= gain
	return sound
