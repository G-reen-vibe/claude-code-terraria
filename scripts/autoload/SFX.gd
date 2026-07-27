extends Node
## Tiny procedural synth: generates short WAV blips at startup and plays them
## through a pool of AudioStreamPlayers. Works fine (silently) headless.

const RATE := 22050
var _streams := {}
var _pool: Array[AudioStreamPlayer] = []

func _ready() -> void:
	_streams["dig"] = _make(0.06, func(t, p): return _noise(p) * 0.4 * (1.0 - t / 0.06))
	_streams["chop"] = _make(0.08, func(t, p): return _noise(p) * 0.3 * (1.0 - t / 0.08))
	_streams["place"] = _make(0.05, func(t, _p): return _sq(t, 220.0) * 0.25 * (1.0 - t / 0.05))
	_streams["hit"] = _make(0.09, func(t, _p): return _sq(t, 160.0 - t * 600.0) * 0.3 * (1.0 - t / 0.09))
	_streams["hurt"] = _make(0.18, func(t, _p): return _sq(t, 300.0 - t * 900.0) * 0.3 * (1.0 - t / 0.18))
	_streams["pickup"] = _make(0.09, func(t, _p): return _sq(t, 500.0 + t * 3000.0) * 0.2 * (1.0 - t / 0.09))
	_streams["swing"] = _make(0.07, func(t, p): return _noise(p) * 0.15 * (1.0 - t / 0.07))
	_streams["shoot"] = _make(0.1, func(t, p): return (_noise(p) * 0.3 + _sq(t, 800.0 - t * 4000.0) * 0.2) * (1.0 - t / 0.1))
	_streams["explode"] = _make(0.4, func(t, p): return _noise(p) * 0.5 * (1.0 - t / 0.4))
	_streams["roar"] = _make(0.6, func(t, _p): return _sq(t, 90.0 + sin(t * 30.0) * 25.0) * 0.35 * (1.0 - t / 0.6))
	_streams["potion"] = _make(0.2, func(t, _p): return _sq(t, 350.0 + t * 800.0) * 0.2 * (1.0 - t / 0.2))
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)

func _noise(p: int) -> float:
	# deterministic pseudo-noise from sample index
	return float((p * 1103515245 + 12345) % 65536) / 32768.0 - 1.0

func _sq(t: float, freq: float) -> float:
	return 1.0 if fmod(t * freq, 1.0) < 0.5 else -1.0

func _make(dur: float, f: Callable) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v: float = clamp(f.call(float(i) / RATE, i), -1.0, 1.0)
		var s := int(v * 32000.0)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav

func play(name: String, volume_db := 0.0) -> void:
	if not _streams.has(name):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _streams[name]
			p.volume_db = volume_db
			p.play()
			return
