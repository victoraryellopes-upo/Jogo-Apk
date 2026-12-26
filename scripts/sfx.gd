class_name Sfx
extends Node
## Áudio 100% sintetizado: motor, sirene, chuva, cidade, grilos, forró e efeitos.
const RATE := 22050
var shots: Dictionary = {}
var loops: Dictionary = {}
var voices: Array = []
var next := 0
var enabled := true

func _ready() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var noise := func(_t: float) -> float: return r.randf_range(-1, 1)
	shots.shot = _make(0.25, func(t): return noise.call(t) * exp(-t * 22.0) * 0.9 + sin(TAU * 90 * t) * exp(-t * 18.0))
	shots.punch = _make(0.18, func(t): return sin(TAU * (130 - 300 * t) * t) * exp(-t * 20.0) + noise.call(t) * exp(-t * 60.0) * 0.5)
	shots.crash = _make(0.7, func(t): return noise.call(t) * exp(-t * 6.0) * 0.8 + sin(TAU * 55 * t) * exp(-t * 7.0))
	shots.horn = _make(0.45, func(t): return (signf(sin(TAU * 392 * t)) + signf(sin(TAU * 494 * t))) * 0.2 * minf(1.0, (0.45 - t) * 20.0))
	shots.coin = _make(0.3, func(t): return sin(TAU * (988 if t < 0.08 else 1319) * t) * exp(-t * 9.0) * 0.6)
	shots.step = _make(0.08, func(t): return noise.call(t) * exp(-t * 70.0) * 0.5)
	shots.thunder = _make(2.0, func(t): return noise.call(t) * exp(-t * 2.0) * 0.4 + sin(TAU * 40 * t) * exp(-t * 2.0) * 0.6)
	loops.engine = _loop(_make(0.5, func(t): return (fmod(t * 55.0, 1.0) * 2 - 1) * 0.35 + sin(TAU * 110 * t) * 0.25 + noise.call(t) * 0.06))
	loops.siren = _loop(_make(1.0, func(t): return sin(TAU * (750 * t - 40.0 * cos(TAU * t))) * 0.35))
	var last := [0.0]
	loops.rain = _loop(_make(1.0, func(t):
		var x: float = noise.call(t)
		var y: float = x - last[0]
		last[0] = x
		return y * 0.3))
	var lp := [0.0]
	loops.city = _loop(_make(3.0, func(t):
		lp[0] = lp[0] * 0.97 + noise.call(t) * 0.03
		return lp[0] * 2.2 * (1.0 + 0.4 * sin(TAU * t / 3.0))))
	loops.night = _loop(_make(2.0, func(t): return sin(TAU * 4200 * t) * (0.25 if fmod(t * 14.0, 1.0) < 0.4 and fmod(t, 1.0) < 0.5 else 0.0)))
	# forró: zabumba, triângulo e melodia de sanfona (composição própria)
	var notes := [392, 440, 494, 440, 392, 330, 392, 0, 494, 523, 587, 523, 494, 440, 392, 0]
	loops.music = _loop(_make(4.0, func(t):
		var beat: float = fmod(t, 0.5)
		var zab: float = sin(TAU * 70 * beat) * exp(-beat * 16.0) + (sin(TAU * 70 * (beat - 0.375)) * exp(-(beat - 0.375) * 22.0) if beat > 0.375 else 0.0)
		var tri: float = sin(TAU * 3100 * t) * exp(-fmod(t, 0.125) * 45.0) * 0.12
		var f: float = notes[int(t * 4.0) % notes.size()]
		var mel: float = (sin(TAU * f * t) + 0.5 * sin(TAU * f * 2.01 * t) + 0.25 * sin(TAU * f * 3.0 * t)) * 0.16 if f > 0 else 0.0
		return zab * 0.55 + tri + mel))
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		voices.append(p)
	for k in loops:
		var p := AudioStreamPlayer.new()
		p.stream = loops[k]
		p.volume_db = -60
		add_child(p)
		loops[k] = p

func _make(seconds: float, fn: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(fn.call(float(i) / RATE), -1.0, 1.0) * 26000))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = bytes
	return s

func _loop(s: AudioStreamWAV) -> AudioStreamWAV:
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = s.data.size() / 2
	return s

func play(name: String, volume := 1.0, pitch := 1.0) -> void:
	if not enabled or volume <= 0.02: return
	var p: AudioStreamPlayer = voices[next]
	next = (next + 1) % voices.size()
	p.stream = shots[name]
	p.volume_db = linear_to_db(volume * 0.7)
	p.pitch_scale = pitch
	p.play()

func loop(name: String, volume: float, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = loops[name]
	if not enabled: volume = 0.0
	if volume < 0.02:
		if p.playing: p.stop()
		return
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = pitch
	if not p.playing: p.play()
