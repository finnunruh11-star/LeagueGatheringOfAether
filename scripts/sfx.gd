class_name Sfx
extends RefCounted
## Tiny synthesized retro sound effects (no audio files needed).

const RATE := 22050
const SOUNDS := ["ssk_howl", "boom", "hit", "zap", "pop", "cast", "death", "level", "coin", "buy",
	"error", "swish", "clang", "ping", "chime", "ice", "whoosh", "pling", "slow_in", "slow_out"]

static var _cache := {}
static var _last_played := {}
static var _noise_rng := RandomNumberGenerator.new()


static func stream(sound: String) -> AudioStreamWAV:
	if not _cache.has(sound):
		_cache[sound] = _make(sound)
	return _cache[sound]


## Returns false if the same sound played very recently (avoids noise walls).
static func allow(sound: String, gap_ms := 60) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound, -100000)) < gap_ms:
		return false
	_last_played[sound] = now
	return true


static func _make(sound: String) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	match sound:
		"ssk_howl":
			s = _sweep(180.0, 130.0, 0.65, 2.0, false)
			_mix(s, _sweep(270.0, 195.0, 0.65, 3.0, false), 0.15)
		"boom":
			s = _noise(0.35, 6.0, 0.25)
			_mix(s, _sweep(110.0, 40.0, 0.35, 8.0, false), 0.8)
		"hit":
			s = _noise(0.07, 30.0, 0.5)
		"zap":
			s = _sweep(1400.0, 250.0, 0.16, 10.0, true)
		"pop":
			s = _sweep(500.0, 900.0, 0.08, 20.0, false)
		"cast":
			s = _sweep(300.0, 1000.0, 0.13, 12.0, true)
		"death":
			s = _sweep(420.0, 70.0, 0.55, 4.0, true)
		"level":
			s = _sweep(523.0, 523.0, 0.1, 6.0, true)
			s.append_array(_sweep(659.0, 659.0, 0.1, 6.0, true))
			s.append_array(_sweep(784.0, 784.0, 0.22, 6.0, true))
		"coin":
			s = _sweep(1568.0, 1568.0, 0.05, 25.0, false)
			s.append_array(_sweep(2093.0, 2093.0, 0.12, 14.0, false))
		"buy":
			s = _sweep(880.0, 880.0, 0.06, 12.0, true)
			s.append_array(_sweep(1320.0, 1320.0, 0.14, 10.0, true))
		"error":
			s = _sweep(220.0, 180.0, 0.16, 6.0, true)
		"swish":   # a blade cutting the air
			s = _noise(0.16, 9.0, 0.6)
			_mix(s, _sweep(900.0, 320.0, 0.16, 9.0, false), 0.25)
		"clang":   # a hit stopped by a shield
			s = _sweep(620.0, 560.0, 0.22, 7.0, true)
			_mix(s, _noise(0.08, 25.0, 0.7), 0.7)
		"ping":    # a perfect parry: bright metallic ring
			s = _sweep(1760.0, 1700.0, 0.4, 3.0, false)
			_mix(s, _sweep(2640.0, 2600.0, 0.4, 4.0, false), 0.5)
			_mix(s, _noise(0.05, 30.0, 0.8), 0.6)
		"chime":   # something is ready (sword beams back, full charge)
			s = _sweep(1046.0, 1046.0, 0.09, 8.0, false)
			s.append_array(_sweep(1568.0, 1568.0, 0.18, 6.0, false))
		"ice":     # ice rising or cracking
			s = _noise(0.25, 7.0, 0.9)
			_mix(s, _sweep(2400.0, 1800.0, 0.25, 6.0, false), 0.3)
		"whoosh":  # something thrown or a chain shooting out
			s = _noise(0.3, 5.0, 0.15)
			_mix(s, _sweep(240.0, 620.0, 0.3, 5.0, false), 0.3)
		"fairy":   # a sparkling arpeggio
			s = _sweep(1318.0, 1318.0, 0.07, 10.0, false)
			s.append_array(_sweep(1568.0, 1568.0, 0.07, 10.0, false))
			s.append_array(_sweep(2093.0, 2093.0, 0.07, 10.0, false))
			s.append_array(_sweep(2637.0, 2637.0, 0.2, 6.0, false))
		"click":   # a quick selection tick
			s = _sweep(1400.0, 1200.0, 0.035, 30.0, true)
		"pling":   # a small bright "ready" sparkle (a charge reaching full)
			s = _sweep(2637.0, 2637.0, 0.05, 16.0, false)
			s.append_array(_sweep(3520.0, 3520.0, 0.22, 7.0, false))
			_mix(s, _sweep(5274.0, 5274.0, 0.12, 12.0, false), 0.25)
		"slow_in":   # bullet time: everything sinks and slows
			s = _sweep(320.0, 70.0, 0.6, 1.1, false)
			_mix(s, _reversed(_noise(0.6, 3.0, 0.06)), 0.55)
		"slow_out":  # ...and comes back up to speed
			s = _reversed(_noise(0.42, 4.0, 0.1))
			_mix(s, _sweep(80.0, 300.0, 0.42, 1.6, false), 0.6)
		_:
			s = _sweep(440.0, 440.0, 0.1, 10.0, false)
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i in s.size():
		bytes.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


static func _sweep(f0: float, f1: float, dur: float, decay: float, square: bool) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		phase += lerpf(f0, f1, t) / RATE
		var v := sin(phase * TAU)
		if square:
			v = signf(v) * 0.6
		out[i] = v * exp(-decay * t * dur * 4.0) * minf(1.0, i / 80.0)
	return out


static func _noise(dur: float, decay: float, lowpass: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		prev = lerpf(prev, _noise_rng.randf_range(-1.0, 1.0), lowpass)
		out[i] = prev * exp(-decay * float(i) / RATE * 4.0) * 1.4
	return out


static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, gain: float) -> void:
	for i in mini(a.size(), b.size()):
		a[i] += b[i] * gain


## A sound played backwards (a swell instead of a decay).
static func _reversed(a: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate()
	out.reverse()
	return out
