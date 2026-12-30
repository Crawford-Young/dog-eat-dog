extends GutTest

## The sounds are made by tools/make_sfx.gd (#11): what is committed is what it
## makes, and each one is short, quiet and free of clicks.

const MakeSfx := preload("res://tools/make_sfx.gd")
const HEADER := 44
const FULL_SCALE := 32768.0


func _samples(wav: PackedByteArray) -> Array[float]:
	var samples: Array[float] = []
	for at in range(HEADER, wav.size(), 2):
		samples.append(wav.decode_s16(at) / FULL_SCALE)
	return samples


func test_the_committed_sounds_are_what_the_generator_makes() -> void:
	assert_eq(MakeSfx.CUES.keys(), SoundCues.names())
	for cue in SoundCues.names():
		var made: PackedByteArray = MakeSfx.wav(cue)
		assert_eq(made, MakeSfx.wav(cue), "%s is the same every run" % cue)
		assert_true(made == FileAccess.get_file_as_bytes(SoundCues.path(cue)),
				"%s.wav is stale: run just sfx" % cue)


func test_the_files_are_16_bit_mono_wavs_under_200_kb_together() -> void:
	var total := 0
	for cue in SoundCues.names():
		var wav: PackedByteArray = MakeSfx.wav(cue)
		total += wav.size()
		assert_eq(wav.slice(0, 4).get_string_from_ascii(), "RIFF", cue)
		assert_eq(wav.decode_u32(4), wav.size() - 8, cue)
		assert_eq(wav.slice(8, 16).get_string_from_ascii(), "WAVEfmt ", cue)
		assert_eq(wav.decode_u16(20), 1, "%s is PCM" % cue)
		assert_eq(wav.decode_u16(22), 1, "%s is mono" % cue)
		assert_eq(wav.decode_u32(24), 22050, cue)
		assert_eq(wav.decode_u16(34), 16, cue)
		assert_eq(wav.decode_u32(40), wav.size() - HEADER, cue)
	assert_lt(total, 200 * 1024)


func test_every_sound_is_short_soft_and_clean() -> void:
	for cue in SoundCues.names():
		var samples := _samples(MakeSfx.wav(cue))
		var peak := 0.0
		var sum := 0.0
		for sample in samples:
			peak = maxf(peak, absf(sample))
			sum += sample
		# A fanfare is a short tune; every other cue is a blip.
		var fanfare := cue.begins_with("fanfare_")
		assert_between(samples.size() / 22050.0, 0.6 if fanfare else 0.05,
				1.2 if fanfare else 0.65, "%s seconds" % cue)
		assert_between(peak, 0.1, 0.502, "%s peaks at or under -6 dBFS" % cue)
		assert_almost_eq(sum / samples.size(), 0.0, 0.002, "%s has no DC" % cue)
		assert_almost_eq(samples[0], 0.0, 0.002, "%s starts at rest" % cue)
		assert_almost_eq(samples[-1], 0.0, 0.002, "%s ends at rest" % cue)
